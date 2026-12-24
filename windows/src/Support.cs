using System.Diagnostics;
using System.Globalization;
using System.Text.Json;

namespace ExoKey;

static class Paths
{
    public static string Dir
    {
        get
        {
            var d = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ExoKey");
            Directory.CreateDirectory(d);
            return d;
        }
    }
}

/// Log without typed text: %LOCALAPPDATA%\ExoKey\ExoKey.log
static class Log
{
    static readonly object gate = new();
    public static string FilePath => Path.Combine(Paths.Dir, "ExoKey.log");

    public static void Write(string s)
    {
        lock (gate)
        {
            try
            {
                var fi = new FileInfo(FilePath);
                if (fi.Exists && fi.Length > 2_000_000) File.Move(FilePath, FilePath + ".old", true);
                File.AppendAllText(FilePath, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff} {s}\n");
            }
            catch { }
        }
    }
}

/// UI strings in RU / UK / EN (system language).
static class L
{
    static readonly Dictionary<string, (string ru, string uk, string en)> s = new()
    {
        ["enabled"] = ("Включено", "Увімкнено", "Enabled"),
        ["undo"] = ("Отменить исправление", "Скасувати виправлення", "Undo the fix"),
        ["convert"] = ("Сменить раскладку слова", "Змінити розкладку слова", "Convert the word"),
        ["pause"] = ("Пауза", "Пауза", "Pause"),
        ["abbrev"] = ("Сокращения…", "Скорочення…", "Shortcuts…"),
        ["donate"] = ("☕ Поддержать ExoKey", "☕ Підтримати ExoKey", "☕ Support ExoKey"),
        ["site"] = ("Сайт exokey.top", "Сайт exokey.top", "Website: exokey.top"),
        ["openLog"] = ("Открыть лог", "Відкрити лог", "Open log"),
        ["quit"] = ("Выход", "Вихід", "Quit"),
        ["paused"] = ("ExoKey на паузе", "ExoKey на паузі", "ExoKey paused"),
        ["resumed"] = ("ExoKey работает", "ExoKey працює", "ExoKey is on"),
        ["exception"] = ("«{0}» больше не исправляется", "«{0}» більше не виправляється", "\"{0}\" won't be fixed again"),
        ["noLayouts"] = ("Добавьте раскладки EN и RU/UK в настройках Windows", "Додайте розкладки EN і RU/UK у налаштуваннях Windows", "Add EN and RU/UK layouts in Windows settings"),
        ["hotkeys"] = ("Ctrl+Alt+Z — отменить · Ctrl+Alt+X — сменить раскладку слова · Ctrl+Alt+P — пауза", "Ctrl+Alt+Z — скасувати · Ctrl+Alt+X — змінити розкладку слова · Ctrl+Alt+P — пауза", "Ctrl+Alt+Z undo · Ctrl+Alt+X convert word · Ctrl+Alt+P pause"),
    };

    static readonly string ui = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;

    public static string T(string key, params object[] args)
    {
        if (!s.TryGetValue(key, out var v)) return key;
        var t = ui == "ru" ? v.ru : ui == "uk" ? v.uk : v.en;
        return args.Length > 0 ? string.Format(t, args) : t;
    }
}

/// The user's exceptions (words never fixed again) and undo counts. %LOCALAPPDATA%\ExoKey\user.json
sealed class UserStore
{
    public static readonly UserStore Shared = new();

    sealed class Data
    {
        public HashSet<string> Exceptions { get; set; } = new();
        public Dictionary<string, int> Undos { get; set; } = new();
    }

    Data d = new();
    static string FilePath => Path.Combine(Paths.Dir, "user.json");

    UserStore()
    {
        try { if (File.Exists(FilePath)) d = JsonSerializer.Deserialize<Data>(File.ReadAllText(FilePath)) ?? new(); }
        catch (Exception e) { Log.Write("user store: " + e.Message); }
    }

    void Save()
    {
        try { File.WriteAllText(FilePath, JsonSerializer.Serialize(d)); } catch { }
    }

    static string K(Lang l, string w) => l.Code() + ":" + w;
    public bool IsException(string w, Lang l) => d.Exceptions.Contains(K(l, w));

    /// Returns true when the word became an exception.
    public bool RecordUndo(string w, Lang l, int limit)
    {
        var k = K(l, w);
        d.Undos[k] = d.Undos.GetValueOrDefault(k) + 1;
        bool ex = d.Undos[k] >= limit;
        if (ex) { d.Exceptions.Add(k); d.Undos.Remove(k); }
        Save();
        return ex;
    }
}

static class Settings
{
    public static bool Enabled = true;
    public static int MinLetters = 3;
    public static bool SkipAllCaps = true;
    public static int UndosToException = 2;
    public static readonly HashSet<Lang> ActiveLangs = new(LangExt.All);
    /// Apps where ExoKey does nothing (process names, lowercase).
    public static readonly HashSet<string> ExcludedApps = new()
    {
        "windowsterminal", "cmd", "powershell", "pwsh", "conhost", "openconsole", "keepass", "keepassxc", "1password", "bitwarden",
        "mstsc", "vmconnect",
    };
}

/// Process name of a window, cached per pid.
static class Apps
{
    static readonly Dictionary<uint, string> names = new();
    public static string NameOf(IntPtr hwnd)
    {
        Native.GetWindowThreadProcessId(hwnd, out uint pid);
        if (names.TryGetValue(pid, out var n)) return n;
        try { n = Process.GetProcessById((int)pid).ProcessName.ToLowerInvariant(); } catch { n = ""; }
        if (names.Count > 500) names.Clear();
        names[pid] = n;
        return n;
    }
}
