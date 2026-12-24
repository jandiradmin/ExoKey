using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ExoKey;

static class Program
{
    [STAThread]
    static void Main()
    {
        using var single = new Mutex(true, "Local\\ExoKey.Windows", out bool first);
        if (!first) return;   // only one instance
        Log.Write($"start {Application.ProductVersion} {RuntimeInformation.OSDescription} {RuntimeInformation.ProcessArchitecture}");
        ApplicationConfiguration.Initialize();
        Application.Run(new App());
    }
}

/// Tray icon (shows the current layout), keyboard and mouse hooks.
sealed class App : ApplicationContext
{
    static App? shared;
    readonly NotifyIcon tray;
    readonly ToolStripMenuItem enabledItem;
    readonly System.Windows.Forms.Timer timer;
    readonly Native.HookProc kbProc, mouseProc;   // kept alive: the hooks call them
    IntPtr kbHook, mouseHook;
    bool shift, lshift, rshift, lctrl, rctrl, lalt, ralt, lwin, rwin, caps, capsDown;
    string iconKey = "";

    public App()
    {
        shared = this;
        var menu = new ContextMenuStrip();
        enabledItem = new ToolStripMenuItem(L.T("enabled"), null, (_, _) => { Settings.Enabled = !Settings.Enabled; Engine.Shared.Reset(); Refresh(); }) { Checked = true };
        menu.Items.Add(enabledItem);
        menu.Items.Add(new ToolStripMenuItem(L.T("hotkeys")) { Enabled = false });
        menu.Items.Add(new ToolStripMenuItem(L.T("abbrev"), null, (_, _) => Abbrev.OpenFile()));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(new ToolStripMenuItem(L.T("openLog"), null, (_, _) => Process.Start(new ProcessStartInfo(Log.FilePath) { UseShellExecute = true })));
        menu.Items.Add(new ToolStripMenuItem(L.T("donate"), null, (_, _) => Process.Start(new ProcessStartInfo("https://buymeacoffee.com/exokey") { UseShellExecute = true })));
        menu.Items.Add(new ToolStripMenuItem(L.T("site"), null, (_, _) => Process.Start(new ProcessStartInfo("https://exokey.top") { UseShellExecute = true })));
        menu.Items.Add(new ToolStripMenuItem(L.T("quit"), null, (_, _) => Quit()));
        tray = new NotifyIcon { ContextMenuStrip = menu, Visible = true, Text = "ExoKey" };

        _ = Engine.Shared;   // loads the dictionaries
        FieldGuard.WarmUp();
        if (LayoutManager.Shared.Layouts.Count < 2) Notify(L.T("noLayouts"));
        Engine.Shared.StateChanged += Refresh;

        caps = (Native.GetKeyState(0x14) & 1) != 0;
        kbProc = KeyboardHook;
        mouseProc = MouseHook;
        var mod = Native.GetModuleHandle(null);
        kbHook = Native.SetWindowsHookEx(Native.WH_KEYBOARD_LL, kbProc, mod, 0);
        mouseHook = Native.SetWindowsHookEx(Native.WH_MOUSE_LL, mouseProc, mod, 0);
        Log.Write($"hooks: keyboard={(kbHook != IntPtr.Zero)} mouse={(mouseHook != IntPtr.Zero)}");

        timer = new System.Windows.Forms.Timer { Interval = 300 };
        timer.Tick += (_, _) => { LayoutManager.Shared.Poll(); Refresh(); };
        timer.Start();
        Refresh();
    }

    public static void Notify(string text)
    {
        if (shared == null) return;
        shared.tray.BalloonTipTitle = "ExoKey";
        shared.tray.BalloonTipText = text;
        shared.tray.ShowBalloonTip(2000);
    }

    void Quit()
    {
        Native.UnhookWindowsHookEx(kbHook);
        Native.UnhookWindowsHookEx(mouseHook);
        tray.Visible = false;
        Log.Write("quit");
        ExitThread();
    }

    // MARK: hooks

    IntPtr KeyboardHook(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0)
        {
            var k = Marshal.PtrToStructure<Native.KBDLLHOOKSTRUCT>(lParam);
            bool down = wParam == Native.WM_KEYDOWN || wParam == Native.WM_SYSKEYDOWN;
            bool own = (k.flags & Native.LLKHF_INJECTED) != 0 && Injector.IsOwn(k.dwExtraInfo);
            if (!own && down && (k.flags & Native.LLKHF_INJECTED) != 0 && k.vkCode == 0xE7)
                Log.Write($"foreign injected packet extra={(long)k.dwExtraInfo:X}");
            if (!own && k.vkCode != 0xE7)   // VK_PACKET: text typed by some program, not a key
            {
                TrackModifiers(k.vkCode, down);
                if (down && !IsModifier(k.vkCode))
                {
                    bool swallow;
                    try
                    {
                        var m = new Engine.Mods(shift, lctrl || rctrl, lalt || ralt, lwin || rwin, caps);
                        var sw = Stopwatch.StartNew();
                        swallow = Engine.Shared.KeyDown(k.vkCode, k.scanCode, (k.flags & Native.LLKHF_EXTENDED) != 0, m);
                        if (sw.ElapsedMilliseconds > 30) Log.Write($"slow key: {sw.ElapsedMilliseconds} ms swallow={swallow}");
                    }
                    catch (Exception e) { Log.Write("engine error: " + e); swallow = false; }
                    if (swallow) return (IntPtr)1;
                }
                // ExoKey's own text is still being sent: this key goes after it
                if (!IsModifier(k.vkCode) && Injector.Busy)
                {
                    Injector.Replay(k.vkCode, k.scanCode, (k.flags & Native.LLKHF_EXTENDED) != 0, !down);
                    return (IntPtr)1;
                }
            }
        }
        return Native.CallNextHookEx(kbHook, nCode, wParam, lParam);
    }

    IntPtr MouseHook(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0)
        {
            int msg = (int)wParam;
            if (msg is Native.WM_LBUTTONDOWN or Native.WM_RBUTTONDOWN or Native.WM_MBUTTONDOWN or Native.WM_XBUTTONDOWN)
                Engine.Shared.Click();
        }
        return Native.CallNextHookEx(mouseHook, nCode, wParam, lParam);
    }

    static bool IsModifier(uint vk) => vk is 0x10 or 0x11 or 0x12 or 0xA0 or 0xA1 or 0xA2 or 0xA3 or 0xA4 or 0xA5 or 0x5B or 0x5C or 0x14;

    void TrackModifiers(uint vk, bool down)
    {
        switch (vk)
        {
            case 0xA0: lshift = down; break;
            case 0xA1: rshift = down; break;
            case 0x10: lshift = down; break;
            case 0xA2: case 0x11: lctrl = down; break;
            case 0xA3: rctrl = down; break;
            case 0xA4: case 0x12: lalt = down; break;
            case 0xA5: ralt = down; break;
            case 0x5B: lwin = down; break;
            case 0x5C: rwin = down; break;
            case 0x14:
                if (down && !capsDown) caps = !caps;
                capsDown = down;
                break;
        }
        shift = lshift || rshift;
    }

    // MARK: tray icon

    void Refresh()
    {
        enabledItem.Checked = Settings.Enabled;
        var lang = LayoutManager.Shared.CurrentLang;
        var text = lang?.Short() ?? "··";
        var key = text + Settings.Enabled;
        if (key == iconKey) return;
        iconKey = key;
        var old = tray.Icon;
        tray.Icon = MakeIcon(text, Settings.Enabled);
        tray.Text = "ExoKey — " + text + (Settings.Enabled ? "" : " (" + L.T("pause") + ")");
        if (old != null) { Native.DestroyIcon(old.Handle); old.Dispose(); }
    }

    static Icon MakeIcon(string text, bool on)
    {
        int size = Math.Max(16, SystemInformation.SmallIconSize.Width);
        using var bmp = new Bitmap(size, size);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            var bg = on ? Color.FromArgb(255, 37, 99, 235) : Color.FromArgb(255, 120, 120, 120);
            using (var b = new SolidBrush(bg))
            using (var path = Rounded(new RectangleF(0, 0, size - 1, size - 1), size / 4f))
                g.FillPath(b, path);
            using var font = new Font("Segoe UI", size * 0.42f, FontStyle.Bold, GraphicsUnit.Pixel);
            var fmt = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
            g.DrawString(text, font, Brushes.White, new RectangleF(0, 0, size, size + 1), fmt);
        }
        return Icon.FromHandle(bmp.GetHicon());
    }

    static GraphicsPath Rounded(RectangleF r, float rad)
    {
        var p = new GraphicsPath();
        float d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }
}
