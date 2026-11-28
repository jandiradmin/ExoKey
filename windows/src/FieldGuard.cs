using System.Windows.Automation;

namespace ExoKey;

/// Password fields: checked through UI Automation in the background when a word starts (UIA can be slow,
/// and the keyboard hook must answer at once). Until the answer comes the word is not touched.
static class FieldGuard
{
    static int generation;
    static int slowLogged;

    /// The first UI Automation call takes long (COM, the provider of the app): make it at start.
    public static void WarmUp() => Task.Run(() => { try { _ = AutomationElement.FocusedElement; } catch { } });
    static volatile int answeredGen = -1;
    static volatile bool answer;
    static readonly string[] markers =
    {
        "password", "passwd", "passcode", "passphrase", "pin", "secret", "otp", "2fa", "one-time", "verification code",
        "пароль", "парол", "пин-код", "пін-код", "пин", "пін", "код подтверждения", "код підтвердження", "секрет",
    };

    /// A new word starts: ask about the focused field.
    public static void Start()
    {
        int g = ++generation;
        answered.Reset();
        Task.Run(() =>
        {
            bool sensitive = false;
            var sw = System.Diagnostics.Stopwatch.StartNew();
            try
            {
                var e = AutomationElement.FocusedElement;
                if (e != null)
                {
                    var c = e.Current;
                    sensitive = c.IsPassword;
                    if (!sensitive)
                    {
                        var text = ((c.Name ?? "") + " " + (c.AutomationId ?? "") + " " + (c.HelpText ?? "")).ToLowerInvariant();
                        sensitive = markers.Any(m => ContainsWord(text, m));
                    }
                }
            }
            catch { }
            if (g == generation) { answer = sensitive; answeredGen = g; answered.Set(); }
            if (sw.ElapsedMilliseconds > 150 || slowLogged < 3) { slowLogged++; Log.Write($"field guard: {sw.ElapsedMilliseconds} ms"); }
            if (sensitive) Log.Write("field guard: password-like field skipped");
        });
    }

    static bool ContainsWord(string text, string m)
    {
        int i = text.IndexOf(m, StringComparison.Ordinal);
        while (i >= 0)
        {
            bool okL = i == 0 || !char.IsLetter(text[i - 1]);
            bool okR = i + m.Length >= text.Length || !char.IsLetter(text[i + m.Length]);
            if (okL && okR) return true;
            i = text.IndexOf(m, i + 1, StringComparison.Ordinal);
        }
        return false;
    }

    /// May the current word be changed? false while the answer hasn't come or the field is a password field.
    public static bool Safe => answeredGen == generation && !answer;

    /// The first UIA question to a freshly opened window can take a while: wait a little for the answer.
    public static bool WaitSafe(int ms)
    {
        if (answeredGen != generation) answered.Wait(ms);
        return Safe;
    }

    static readonly ManualResetEventSlim answered = new(false);
}
