using System.Text;

namespace ExoKey;

public enum Lang { En, Ru, Uk }

static class LangExt
{
    public static readonly Lang[] All = { Lang.En, Lang.Ru, Lang.Uk };
    public static string Code(this Lang l) => l switch { Lang.En => "en", Lang.Ru => "ru", _ => "uk" };
    public static string Short(this Lang l) => l.Code().ToUpperInvariant();
    public static bool IsCyrillic(this Lang l) => l != Lang.En;
}

/// Text normalization shared with tools/build_dicts.py (same as the Mac TextNorm).
static class TextNorm
{
    public static string Normalize(string s, Lang lang)
    {
        var r = s.ToLowerInvariant().Replace('’', '\'').Replace('ʼ', '\'').Replace('`', '\'');
        if (lang == Lang.Ru) r = r.Replace('ё', 'е');
        return r;
    }

    static readonly Dictionary<Lang, HashSet<char>> letters = new()
    {
        [Lang.En] = new HashSet<char>("abcdefghijklmnopqrstuvwxyz"),
        [Lang.Ru] = new HashSet<char>("абвгдеёжзийклмнопрстуфхцчшщъыьэюя"),
        [Lang.Uk] = new HashSet<char>("абвгґдеєжзиіїйклмнопрстуфхцчшщьюя"),
    };

    public static bool IsLetter(char c, Lang lang) => letters[lang].Contains(char.ToLowerInvariant(c));

    public static bool IsInner(char c, Lang lang)
    {
        if (c == '-') return true;
        if (c == '\'' || c == '’' || c == 'ʼ') return lang != Lang.Ru;
        return false;
    }
}

/// EXD2 dictionary (tools/build_dicts.py): front-coded sorted word list with cumulative frequencies.
sealed class WordDictionary
{
    readonly byte[] b;
    public readonly int Count;
    readonly int nBlocks, blockSize, offsetsPos, cumPos, dataPos;
    readonly byte[] buf = new byte[256];

    WordDictionary(byte[] data)
    {
        b = data;
        Count = (int)U32(4);
        nBlocks = (int)U32(8);
        blockSize = (int)U32(12);
        offsetsPos = 20;
        cumPos = offsetsPos + nBlocks * 4;
        dataPos = cumPos + (nBlocks + 1) * 4;
    }

    public static WordDictionary? Load(string path)
    {
        if (!File.Exists(path)) return null;
        var d = File.ReadAllBytes(path);
        if (d.Length < 20 || BitConverter.ToUInt32(d, 0) != 0x3244_5845) return null;   // "EXD2"
        return new WordDictionary(d);
    }

    uint U32(int pos) => BitConverter.ToUInt32(b, pos);

    int Varint(ref int pos)
    {
        int r = 0, shift = 0;
        while (true)
        {
            byte x = b[pos++];
            r |= (x & 0x7F) << shift;
            if ((x & 0x80) == 0) return r;
            shift += 7;
        }
    }

    static int Compare(ReadOnlySpan<byte> a, ReadOnlySpan<byte> k)
    {
        int c = a.SequenceCompareTo(k);
        return c < 0 ? -1 : c > 0 ? 1 : 0;
    }

    int FirstWordCompare(int block, ReadOnlySpan<byte> key)
    {
        int pos = dataPos + (int)U32(offsetsPos + block * 4);
        int len = Varint(ref pos);
        return Compare(b.AsSpan(pos, len), key);
    }

    /// (cumulative freq before the first word >= key, freq of that word if it equals key)
    (long cum, int exact) LowerBound(ReadOnlySpan<byte> key)
    {
        if (nBlocks == 0) return (0, 0);
        int lo = 0, hi = nBlocks - 1, blk = -1;
        while (lo <= hi)
        {
            int mid = (lo + hi) / 2;
            if (FirstWordCompare(mid, key) <= 0) { blk = mid; lo = mid + 1; } else hi = mid - 1;
        }
        if (blk < 0) return (0, 0);
        long cum = U32(cumPos + blk * 4);
        int pos = dataPos + (int)U32(offsetsPos + blk * 4);
        int inBlock = Math.Min(blockSize, Count - blk * blockSize);
        int curLen = 0;
        for (int i = 0; i < inBlock; i++)
        {
            if (i == 0)
            {
                curLen = Varint(ref pos);
                Array.Copy(b, pos, buf, 0, curLen);
                pos += curLen;
            }
            else
            {
                int shared = b[pos++];
                int suf = Varint(ref pos);
                Array.Copy(b, pos, buf, shared, suf);
                pos += suf;
                curLen = shared + suf;
            }
            int fr = Varint(ref pos);
            int c = Compare(buf.AsSpan(0, curLen), key);
            if (c >= 0) return (cum, c == 0 ? fr : 0);
            cum += fr;
        }
        return (U32(cumPos + (blk + 1) * 4), 0);
    }

    public int Freq(string word)
    {
        var k = Encoding.UTF8.GetBytes(word);
        if (k.Length == 0 || k.Length >= 200) return 0;
        lock (buf) return LowerBound(k).exact;
    }

    /// Sum of frequencies of all words starting with prefix.
    public long PrefixFreq(string prefix)
    {
        var k = Encoding.UTF8.GetBytes(prefix);
        if (k.Length == 0 || k.Length >= 200) return 0;
        var k2 = new byte[k.Length + 1];
        k.CopyTo(k2, 0);
        k2[^1] = 0xFF;
        lock (buf) return Math.Max(0, LowerBound(k2).cum - LowerBound(k).cum);
    }
}
