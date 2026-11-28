using System.Runtime.InteropServices;

namespace ExoKey;

/// Synthetic keyboard input. Every event carries a tag so ExoKey's own hook ignores it.
///
/// The hook queues the events, a sender thread sends them right after (the hook must answer at once). Real keys that
/// come while the queue is not empty are queued behind it (App.KeyboardHook), so the order on screen stays.
///
/// A fixed word is typed again with the same physical keys after the layout switch (TypeKeys), not as Unicode text:
/// several Unicode characters in a row come out as the last one repeated in some apps ("два" → "ааа" in Windows 11
/// Notepad — checked without ExoKey too). Unicode is the fallback, one character at a time.
static class Injector
{
    public static readonly IntPtr Tag = (IntPtr)0x4558_4F4B;   // "EXOK"
    static readonly int size = Marshal.SizeOf<Native.INPUT>();
    static readonly object gate = new();
    static readonly Queue<object> queue = new();   // Native.INPUT[] or Action
    static readonly AutoResetEvent signal = new(false);
    static int pending;

    static Injector()
    {
        new Thread(Run) { IsBackground = true, Name = "ExoKey sender", Priority = ThreadPriority.AboveNormal }.Start();
    }

    public static bool IsOwn(IntPtr extra) => extra == Tag;
    /// Events are waiting to be sent.
    public static bool Busy => Volatile.Read(ref pending) > 0;

    static void Enqueue(object o)
    {
        lock (gate) { queue.Enqueue(o); pending++; }
        signal.Set();
    }

    static void Run()
    {
        while (true)
        {
            signal.WaitOne();
            while (true)
            {
                object o;
                lock (gate)
                {
                    if (queue.Count == 0) break;
                    o = queue.Dequeue();
                }
                try
                {
                    if (o is Native.INPUT[] a) Native.SendInput((uint)a.Length, a, size);
                    else if (o is Action f) f();
                }
                catch (Exception e) { Log.Write("sender: " + e.Message); }
                lock (gate) pending--;
            }
        }
    }

    static Native.INPUT Key(ushort vk, ushort scan, uint flags) => new()
    {
        type = Native.INPUT_KEYBOARD,
        U = new Native.InputUnion { ki = new Native.KEYBDINPUT { wVk = vk, wScan = scan, dwFlags = flags, dwExtraInfo = Tag } },
    };

    public static void Backspaces(int n)
    {
        for (int i = 0; i < n; i++) Enqueue(new[] { Key(0x08, 0x0E, 0), Key(0x08, 0x0E, Native.KEYEVENTF_KEYUP) });
    }

    public static void Type(string s) => Enqueue((Action)(() => SendText(s)));

    /// Unicode text, one character at a time, waiting until the window has taken each one.
    static void SendText(string s)
    {
        var fg = Native.GetForegroundWindow();
        foreach (char c in s)
        {
            if (c == '\n') Native.SendInput(2, new[] { Key(0x0D, 0x1C, 0), Key(0x0D, 0x1C, Native.KEYEVENTF_KEYUP) }, size);
            else Native.SendInput(2, new[] { Key(0, c, Native.KEYEVENTF_UNICODE), Key(0, c, Native.KEYEVENTF_UNICODE | Native.KEYEVENTF_KEYUP) }, size);
            Native.SendMessageTimeout(fg, 0, IntPtr.Zero, IntPtr.Zero, 2, 50, out _);   // WM_NULL round trip
            Thread.Sleep(2);
        }
    }

    /// Set by the layout switch (LayoutManager.Select): the window confirmed the new layout.
    public static volatile bool SwitchConfirmed = true;

    /// The word's physical keys again — in the layout just switched to they type the fixed word.
    /// If the window didn't confirm the switch, the text goes as Unicode.
    public static void TypeKeys(IReadOnlyList<KeyStroke> keys, string text)
    {
        var copy = keys.ToArray();
        Enqueue((Action)(() =>
        {
            if (!SwitchConfirmed) { SendText(text); return; }
            var l = new List<Native.INPUT>();
            foreach (var k in copy)
            {
                if (k.Shift) l.Add(Key(0xA0, 0x2A, 0));
                l.Add(Key(0, (ushort)k.Scan, KEYEVENTF_SCANCODE));
                l.Add(Key(0, (ushort)k.Scan, KEYEVENTF_SCANCODE | Native.KEYEVENTF_KEYUP));
                if (k.Shift) l.Add(Key(0xA0, 0x2A, Native.KEYEVENTF_KEYUP));
            }
            Native.SendInput((uint)l.Count, l.ToArray(), size);
        }));
    }

    const uint KEYEVENTF_SCANCODE = 8;

    /// A key press (down + up) — e.g. the space that was held back while the word was fixed.
    public static void Press(uint vk, uint scan, bool extended)
    {
        uint ext = extended ? Native.KEYEVENTF_EXTENDEDKEY : 0;
        Enqueue(new[] { Key((ushort)vk, (ushort)scan, ext), Key((ushort)vk, (ushort)scan, ext | Native.KEYEVENTF_KEYUP) });
    }

    /// A real key event that came while the queue was busy: sent after what is queued.
    public static void Replay(uint vk, uint scan, bool extended, bool up)
    {
        uint f = (extended ? Native.KEYEVENTF_EXTENDEDKEY : 0) | (up ? Native.KEYEVENTF_KEYUP : 0);
        Enqueue(new[] { Key((ushort)vk, (ushort)scan, f) });
    }

    /// Runs after everything queued so far has been sent (the layout switch goes after the fixed word).
    public static void After(Action a) => Enqueue(a);
}
