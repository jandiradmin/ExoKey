using System.Text;

namespace ExoKey;

/// A physical key press: scan code + Shift / Caps Lock. Its character depends on the layout.
public readonly record struct KeyStroke(uint Scan, bool Shift, bool Caps);

/// One installed keyboard layout (HKL): key → character via ToUnicodeEx.
sealed class KeyLayout
{
    public readonly Lang Lang;
    public readonly IntPtr Hkl;
    readonly Dictionary<KeyStroke, string> cache = new();
    readonly StringBuilder sb = new(8);
    readonly byte[] state = new byte[256];

    public KeyLayout(Lang lang, IntPtr hkl) { Lang = lang; Hkl = hkl; }

    public string Char(KeyStroke k)
    {
        if (cache.TryGetValue(k, out var s)) return s;
        uint vk = Native.MapVirtualKeyEx(k.Scan, Native.MAPVK_VSC_TO_VK_EX, Hkl);
        s = "";
        if (vk != 0)
        {
            Array.Clear(state);
            if (k.Shift) state[0x10] = 0x80;
            if (k.Caps) state[0x14] = 0x01;
            sb.Clear();
            // flag 4: don't touch the keyboard state of the system (dead keys), Windows 10 1607+
            int n = Native.ToUnicodeEx(vk, k.Scan, state, sb, 8, 4, Hkl);
            if (n > 0) s = sb.ToString(0, Math.Min(n, sb.Length));
            if (s.Length == 1 && char.IsControl(s[0])) s = "";
        }
        cache[k] = s;
        return s;
    }

    public string Text(IEnumerable<KeyStroke> keys)
    {
        var o = new StringBuilder();
        foreach (var k in keys) o.Append(Char(k));
        return o.ToString();
    }

    public bool IsLetter(KeyStroke k) { var s = Char(k); return s.Length == 1 && TextNorm.IsLetter(s[0], Lang); }
    public bool IsWordChar(KeyStroke k)
    {
        var s = Char(k);
        return s.Length == 1 && (TextNorm.IsLetter(s[0], Lang) || TextNorm.IsInner(s[0], Lang));
    }
}

/// Installed layouts (one per language: EN / RU / UK) and the layout of the window being typed in.
sealed class LayoutManager
{
    public static readonly LayoutManager Shared = new();
    public Dictionary<Lang, KeyLayout> Layouts { get; private set; } = new();

    /// ExoKey asked for a switch a moment ago: the target window may not have applied it yet.
    IntPtr expected;
    DateTime expectedUntil = DateTime.MinValue;
    IntPtr lastSeen;
    int layoutCount;

    /// ExoKey asked for a layout the window doesn't have yet.
    public bool SwitchPending => DateTime.UtcNow < expectedUntil && Native.GetKeyboardLayout(ForegroundThread(out _)) != expected;
    public KeyLayout? Expected => Layouts.Values.FirstOrDefault(l => l.Hkl == expected);
    public event Action<bool>? Changed;   // true = by the user / the system

    LayoutManager() { Reload(); }

    public static Lang? LangOf(IntPtr hkl)
    {
        int primary = (int)((long)hkl & 0x3FF);
        return primary switch { 0x09 => Lang.En, 0x19 => Lang.Ru, 0x22 => Lang.Uk, _ => null };
    }

    public void Reload()
    {
        int n = Native.GetKeyboardLayoutList(0, null);
        var list = new IntPtr[Math.Max(n, 1)];
        Native.GetKeyboardLayoutList(list.Length, list);
        var d = new Dictionary<Lang, KeyLayout>();
        foreach (var h in list)
            if (LangOf(h) is Lang l && !d.ContainsKey(l)) d[l] = new KeyLayout(l, h);
        Layouts = d;
        layoutCount = n;
        Log.Write("layouts: " + string.Join(", ", d.Select(p => $"{p.Key.Code()}={(long)p.Value.Hkl:X}")));
    }

    /// The thread that gets the typed keys: the one of the focused window, not of the top-level window —
    /// Windows 11 Notepad runs each tab in its own thread, and the top-level window's thread kept the old layout
    /// (ExoKey read "ru" while the tab typed Latin letters).
    static uint ForegroundThread(out IntPtr hwnd)
    {
        var top = Native.GetForegroundWindow();
        uint tid = Native.GetWindowThreadProcessId(top, out _);
        hwnd = top;
        var gti = new Native.GUITHREADINFO { cbSize = System.Runtime.InteropServices.Marshal.SizeOf<Native.GUITHREADINFO>() };
        if (Native.GetGUIThreadInfo(tid, ref gti) && gti.hwndFocus != IntPtr.Zero)
        {
            hwnd = gti.hwndFocus;
            uint t = Native.GetWindowThreadProcessId(hwnd, out _);
            if (t != 0) tid = t;
        }
        return tid;
    }

    public IntPtr CurrentHkl
    {
        get
        {
            var h = Native.GetKeyboardLayout(ForegroundThread(out _));
            if (DateTime.UtcNow < expectedUntil)
            {
                if (h == expected) expectedUntil = DateTime.MinValue;
                else return expected;
            }
            return h;
        }
    }

    public KeyLayout? Current
    {
        get
        {
            var h = CurrentHkl;
            if (LangOf(h) is Lang l)
            {
                if (Layouts.TryGetValue(l, out var k) && k.Hkl == h) return k;
                // a layout added after start
                Reload();
                return Layouts.GetValueOrDefault(l);
            }
            return null;
        }
    }

    public Lang? CurrentLang => LangOf(CurrentHkl);

    /// Called on every key and by a timer: reports switches nobody asked ExoKey for.
    public void Poll()
    {
        // layouts added or removed in Windows settings
        if (Native.GetKeyboardLayoutList(0, null) != layoutCount) Reload();
        var h = CurrentHkl;
        if (h == lastSeen) return;
        bool external = h != expected;
        lastSeen = h;
        Changed?.Invoke(external);
    }

    public void Select(Lang l)
    {
        if (!Layouts.TryGetValue(l, out var k)) return;
        uint tid = ForegroundThread(out var target);
        expected = k.Hkl;
        expectedUntil = DateTime.UtcNow.AddMilliseconds(600);
        lastSeen = k.Hkl;
        // Switch first and wait until the window has it, then the text (queued after this by the caller):
        // text that was still in the queue while an app switched its layout came out as the last letter repeated
        // ("два" → "ааа", the first switch in a Windows 11 Notepad window)
        var hkl = k.Hkl;
        Injector.After(() =>
        {
            Native.PostMessage(target, Native.WM_INPUTLANGCHANGEREQUEST, IntPtr.Zero, hkl);
            var sw = System.Diagnostics.Stopwatch.StartNew();
            while (Native.GetKeyboardLayout(tid) != hkl && sw.ElapsedMilliseconds < 300) Thread.Sleep(3);
            Injector.SwitchConfirmed = Native.GetKeyboardLayout(tid) == hkl;
            if (!Injector.SwitchConfirmed) Log.Write("layout switch: the window did not confirm in 300 ms");
        });
        Changed?.Invoke(false);
    }
}
