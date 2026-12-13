using System.Drawing;
using System.Windows.Forms;

namespace ExoKey;

/// The user's shortcuts ("те = т.е. | то есть", one a line in abbreviations.txt, tray menu → Shortcuts):
/// after the word and a space a plaque shows the expansion, Tab puts it in, Tab again the next one, Esc hides it.
/// Same format and rules as the Mac (Sources/ExoKey/Abbreviations.swift).
sealed class Abbrev
{
    public static readonly Abbrev Shared = new();
    public static string FilePath => Path.Combine(Paths.Dir, "abbreviations.txt");
    const string DefaultText = "те = т.е. | то есть\nкд = как дела?\nи тд = и так далее\nтд = т.д. | так далее\n";

    record Entry(string[] Words, string[] Expansions);
    Dictionary<string, List<Entry>> table = new();
    DateTime loadedAt;

    // the offer on screen: what is erased (the shortcut + boundary + letters typed after), what is typed instead
    (string Orig, string Boundary, string[] Expansions, int Index)? offer;
    string? typedAfter, lastTypedAfter;
    readonly List<(string Word, string Boundary)> recent = new();
    readonly Plaque plaque = new();

    public bool Offering => offer != null;

    void Load()
    {
        try
        {
            if (!File.Exists(FilePath)) File.WriteAllText(FilePath, DefaultText);
            var t = File.GetLastWriteTimeUtc(FilePath);
            if (t == loadedAt) return;
            loadedAt = t;
            var d = new Dictionary<string, List<Entry>>();
            foreach (var line in File.ReadAllLines(FilePath))
            {
                int eq = line.IndexOf('=');
                if (eq < 0) continue;
                var words = line[..eq].ToLowerInvariant().Split(' ', StringSplitOptions.RemoveEmptyEntries);
                var exps = line[(eq + 1)..].Split('|').Select(s => s.Trim()).Where(s => s.Length > 0).ToArray();
                if (words.Length == 0 || exps.Length == 0) continue;
                if (!d.TryGetValue(words[^1], out var l)) d[words[^1]] = l = new();
                l.Add(new Entry(words, exps));
            }
            foreach (var l in d.Values) l.Sort((a, b) => b.Words.Length - a.Words.Length);
            table = d;
            Log.Write($"abbrev: {d.Values.Sum(l => l.Count)} shortcuts loaded");
        }
        catch (Exception e) { Log.Write("abbrev: " + e.Message); }
    }

    public static void OpenFile()
    {
        Shared.Load();
        System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("notepad.exe", $"\"{FilePath}\"") { UseShellExecute = true });
    }

    /// Every real key before the engine sees it. True = swallowed (Tab / Esc on an offer).
    public bool KeyDown(uint vk, string ch, bool plainMods)
    {
        if (offer != null && plainMods)
        {
            if (vk == 0x09) { Accept(); return true; }
            if (vk == 0x1B) { Hide(); return true; }
        }
        if (typedAfter != null && plainMods && ch.Length == 1 && (char.IsLetter(ch[0]) || ch[0] == '\'' || ch[0] == '-'))
        {
            typedAfter += ch;            // the next word: the offer stays
            return false;
        }
        if (typedAfter is { Length: > 0 } && plainMods && vk == 0x08) { typedAfter = typedAfter[..^1]; return false; }
        lastTypedAfter = typedAfter;
        Hide();
        return false;
    }

    /// A word finished with a space or punctuation, as it is on screen now.
    public void WordFinished(string word, string boundary)
    {
        if (!string.Equals(lastTypedAfter, word, StringComparison.OrdinalIgnoreCase)) recent.Clear();
        lastTypedAfter = null;
        typedAfter = "";
        Load();
        var m = Match(word);
        recent.Add((word, boundary));
        if (recent.Count > 3) recent.RemoveAt(0);
        if (m == null) return;
        var before = recent.Take(recent.Count - 1).TakeLast(m.Value.Words - 1);
        var orig = string.Concat(before.Select(r => r.Word + r.Boundary)) + word;
        offer = (orig, boundary, m.Value.Expansions, 0);
        Show();
        Log.Write($"abbrev: offered words={m.Value.Words} variants={m.Value.Expansions.Length}");
    }

    (int Words, string[] Expansions)? Match(string word)
    {
        if (!table.TryGetValue(word.ToLowerInvariant(), out var entries)) return null;
        var prev = recent.Select(r => r.Word).ToList();
        foreach (var e in entries)
        {
            int n = e.Words.Length - 1;
            if (n > prev.Count) continue;
            bool ok = true;
            for (int i = 0; i < n; i++) ok &= e.Words[i] == prev[prev.Count - n + i].ToLowerInvariant();
            if (!ok) continue;
            var first = n > 0 ? prev[prev.Count - n] : word;
            // "Те" → "Т.е." (all caps stays as written in the list)
            bool cap = char.IsUpper(first[0]) && (first.Length == 1 || first.Skip(1).Any(char.IsLower));
            return (e.Words.Length, e.Expansions.Select(x => cap ? char.ToUpper(x[0]) + x[1..] : x).ToArray());
        }
        return null;
    }

    void Accept()
    {
        if (offer is not { } o) return;
        var after = typedAfter ?? "";
        var fix = o.Expansions[o.Index];
        Injector.Backspaces(o.Orig.Length + o.Boundary.Length + after.Length);
        Injector.Type(fix + o.Boundary + after);
        Log.Write($"abbrev: accepted #{o.Index + 1}");
        // more expansions: Tab again puts the next one in place of this one
        if (o.Expansions.Length > 1)
        {
            offer = (fix, o.Boundary, o.Expansions, (o.Index + 1) % o.Expansions.Length);
            Show();
        }
        else Hide();
    }

    void Show()
    {
        if (offer is not { } o) return;
        var more = o.Expansions.Where((_, i) => i != o.Index).Take(o.Index == 0 ? 3 : 0).ToArray();
        var text = o.Expansions[o.Index] + "  ⇥" + (more.Length > 0 ? "     ⇥⇥  " + string.Join(" · ", more) : "");
        plaque.ShowAt(text, CaretPoint());
    }

    void Hide()
    {
        offer = null;
        typedAfter = null;
        plaque.Hide();
    }

    /// Under the caret of the focused window; the mouse if the app has no system caret.
    static Point CaretPoint()
    {
        var fg = Native.GetForegroundWindow();
        uint tid = Native.GetWindowThreadProcessId(fg, out _);
        var gi = new Native.GUITHREADINFO { cbSize = System.Runtime.InteropServices.Marshal.SizeOf<Native.GUITHREADINFO>() };
        if (Native.GetGUIThreadInfo(tid, ref gi) && gi.hwndCaret != IntPtr.Zero && gi.rcCaret.bottom > 0)
        {
            var p = new Point(gi.rcCaret.left, gi.rcCaret.bottom);
            return Control.FromHandle(gi.hwndCaret) is { } c ? c.PointToScreen(p) : ToScreen(gi.hwndCaret, p);
        }
        var m = Cursor.Position;
        return new Point(m.X + 12, m.Y + 14);
    }

    static Point ToScreen(IntPtr hwnd, Point p)
    {
        var pt = new Native.POINT { x = p.X, y = p.Y };
        Native.ClientToScreen(hwnd, ref pt);
        return new Point(pt.x, pt.y + 4);
    }

    /// A small dark label that never takes the focus.
    sealed class Plaque : Form
    {
        readonly Label label = new() { AutoSize = true, ForeColor = Color.FromArgb(242, 242, 242), Font = new Font("Segoe UI", 10f, FontStyle.Bold), Location = new Point(8, 4) };
        public Plaque()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            TopMost = true;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.FromArgb(40, 40, 44);
            Controls.Add(label);
        }
        protected override bool ShowWithoutActivation => true;
        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.ExStyle |= 0x08000000 | 0x00000080 | 0x00000008 | 0x00000020;   // NOACTIVATE, TOOLWINDOW, TOPMOST, TRANSPARENT
                return cp;
            }
        }
        public void ShowAt(string text, Point p)
        {
            label.Text = text;
            var s = label.PreferredSize;
            Bounds = new Rectangle(p.X, p.Y + 4, s.Width + 16, s.Height + 8);
            if (!Visible) Show();
        }
    }
}
