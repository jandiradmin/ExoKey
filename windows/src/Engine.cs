namespace ExoKey;

/// Decides when the current word was typed in the wrong layout and fixes it. Port of the Mac Engine
/// (same rules and thresholds: mid-word fix on a common beginning, end-of-word fix on a real word, undo, exceptions).
sealed class Engine
{
    public static readonly Engine Shared = new();

    readonly LayoutManager layouts = LayoutManager.Shared;
    readonly UserStore store = UserStore.Shared;
    public readonly Dictionary<Lang, WordDictionary> Dicts = new();
    public event Action? StateChanged;

    // Tunables (same as the Mac version)
    const int minMidPrefix = 2000;   // a mid-word switch needs a common beginning in the other language
    const int midRatio = 100;        // alternative must beat the original prefix by this factor
    const int finalRatio = 1000;     // ...and an existing original word by this factor
    const int ambiguityRatio = 4;    // best vs second-best alternative

    record Correction(Lang From, Lang To, bool Manual);
    record Finished(List<KeyStroke> Keys, Lang Lang, Correction? Correction);

    // Current word
    List<KeyStroke> keys = new();
    Lang? screenLang;
    bool disabled;
    /// The user fought a correction (switched by hand, erased the fixed word, undid it): nothing until a space.
    bool holdUntilSpace;
    int corrections;
    HashSet<Lang> visited = new();
    Correction? correction;
    List<KeyStroke> correctionKeys = new();
    Finished? last;
    Lang? prevWordLang;
    char? lastBoundary;
    bool erasedSinceSpace;
    bool startedAfterErase;
    bool ShortPieceAfterErase => startedAfterErase && keys.Count < 4;
    IntPtr lastWindow;
    bool excludedApp;
    string? lastApp;

    Engine()
    {
        var dir = Path.Combine(AppContext.BaseDirectory, "dict");
        foreach (var l in LangExt.All)
            if (WordDictionary.Load(Path.Combine(dir, l.Code() + ".exd")) is WordDictionary d) Dicts[l] = d;
        Log.Write("dictionaries: " + string.Join(", ", Dicts.Select(p => $"{p.Key.Code()}={p.Value.Count}")));
        layouts.Changed += external =>
        {
            if (external)
            {
                if (correction != null || last?.Correction != null || erasedSinceSpace) holdUntilSpace = true;
                if (keys.Count > 0) { disabled = true; correction = null; }
                Log.Write($"layout -> {layouts.CurrentLang?.Code() ?? "?"} by the user/system midWord={keys.Count > 0}");
            }
            StateChanged?.Invoke();
        };
    }

    IEnumerable<KeyLayout> Active => LangExt.All.Where(Settings.ActiveLangs.Contains)
        .Select(l => layouts.Layouts.GetValueOrDefault(l)).OfType<KeyLayout>();

    KeyLayout? Lay(Lang l) => layouts.Layouts.GetValueOrDefault(l);

    // MARK: reset

    public void Reset()
    {
        lastBoundary = null;
        ResetWord();
        last = null;
        erasedSinceSpace = false;
    }

    void ResetWord()
    {
        startedAfterErase = false;
        keys = new();
        screenLang = null;
        disabled = false;
        corrections = 0;
        visited = new();
        correction = null;
    }

    // MARK: entry point

    const uint VK_BACK = 0x08, VK_TAB = 0x09, VK_RETURN = 0x0D, VK_SPACE = 0x20;
    static readonly HashSet<uint> navKeys = new()
    {
        0x1B, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x2D, 0x2E,   // Esc, PgUp/Dn, End, Home, arrows, Ins, Del
    };

    public readonly struct Mods
    {
        public readonly bool Shift, Ctrl, Alt, Win, Caps;
        public Mods(bool shift, bool ctrl, bool alt, bool win, bool caps) { Shift = shift; Ctrl = ctrl; Alt = alt; Win = win; Caps = caps; }
    }

    /// A real key press. Returns true if ExoKey swallowed it.
    public bool KeyDown(uint vk, uint scan, bool extended, Mods m)
    {
        // another window: a new context
        var fg = Native.GetForegroundWindow();
        if (fg != lastWindow)
        {
            lastWindow = fg;
            var app = Apps.NameOf(fg);
            excludedApp = Settings.ExcludedApps.Contains(app);
            if (app != lastApp) { lastApp = app; Log.Write($"window: {app}{(excludedApp ? " (excluded)" : "")}"); }
            Reset();
        }
        layouts.Poll();

        // hotkeys: Ctrl+Alt+Z / X / P
        if (m.Ctrl && m.Alt && !m.Win && !m.Shift)
        {
            if (vk == 0x50) { Settings.Enabled = !Settings.Enabled; Reset(); App.Notify(L.T(Settings.Enabled ? "resumed" : "paused")); StateChanged?.Invoke(); return true; }
            if (vk == 0x5A) { if (Settings.Enabled) Undo(); return true; }
            if (vk == 0x58) { if (Settings.Enabled && !excludedApp) Convert(); return true; }
        }
        convertCycle = new();
        if (!Settings.Enabled || excludedApp) { Reset(); return false; }
        if (m.Ctrl || m.Alt || m.Win)
        {
            // Ctrl+Backspace right after a fix: the user erased our word
            if (vk == VK_BACK && (correction is { Manual: false } || (keys.Count == 0 && last?.Correction is { Manual: false })))
                holdUntilSpace = true;
            Abbrev.Shared.KeyDown(vk, "", false);
            Reset();
            return false;
        }
        var cur0 = layouts.Current;
        if (Abbrev.Shared.KeyDown(vk, cur0?.Char(new KeyStroke(scan, m.Shift, m.Caps)) ?? "", true)) { Reset(); return true; }
        if (vk == VK_BACK) { Backspace(); return false; }
        if (navKeys.Contains(vk) || (vk >= 0x70 && vk <= 0x87)) { Reset(); return false; }   // navigation, F-keys
        var cur = layouts.Current;
        if (cur == null || !Settings.ActiveLangs.Contains(cur.Lang)) { Reset(); return false; }

        var ks = new KeyStroke(scan, m.Shift, m.Caps);
        if (vk == VK_SPACE || vk == VK_RETURN || vk == VK_TAB)
            return Boundary(vk, scan, extended, ks, cur, vk == VK_SPACE ? BoundaryKind.Space : BoundaryKind.Control);

        if (keys.Count == 0)
        {
            screenLang = cur.Lang;
            visited = new() { cur.Lang };
            startedAfterErase = lastBoundary == null && erasedSinceSpace;
            // after "@", ".", "/", ":" — probably an address or a path: leave it as typed
            if (lastBoundary is char b && "@./:\\".Contains(b)) disabled = true;
            FieldGuard.Start();
        }
        var screen = screenLang ?? cur.Lang;

        if (cur.IsWordChar(ks))
        {
            if (keys.Count == 0 && !cur.IsLetter(ks))
            {
                // leading ' in English is "э"/"є" in Cyrillic layouts — keep it as a possible letter
                if (Active.Any(l => l.Lang != cur.Lang && l.IsLetter(ks))) return AppendLetter(ks);
                return false;
            }
            return AppendLetter(ks);
        }
        if (Active.Any(l => l.Lang != cur.Lang && l.IsLetter(ks)))
        {
            // punctuation here, a letter in another layout (";" = "ж", "," = "б", "[" = "х")
            if (keys.Count > 0)
            {
                long finished = WordScore(Core(keys, screen), screen);
                long continued = 0;
                foreach (var l in Active.Where(l => l.Lang != screen))
                    if (Candidate(keys.Append(ks).ToList(), l) is string t) continued = Math.Max(continued, PrefixScore(t, l.Lang));
                if ((finished > 0 && continued < finished * 10) || (finished == 0 && continued == 0))
                    return Boundary(vk, scan, extended, ks, cur, BoundaryKind.Symbol);
            }
            return AppendLetter(ks);
        }
        var ch = cur.Char(ks);
        if (ch.Length > 0 && ch.All(char.IsDigit))
        {
            // words with digits are never corrected
            if (keys.Count == 0) screenLang = cur.Lang;
            disabled = true;
            keys.Add(ks);
            return false;
        }
        return Boundary(vk, scan, extended, ks, cur, BoundaryKind.Symbol);
    }

    /// Mouse click: the caret may be anywhere now.
    public void Click() => Reset();

    bool AppendLetter(KeyStroke ks)
    {
        keys.Add(ks);
        if (keys.Count > 40) disabled = true;
        if (disabled || holdUntilSpace || corrections >= 2 || keys.Count < Settings.MinLetters || startedAfterErase) return false;
        if (DecideMidWord() is Lang d && FieldGuard.WaitSafe(30))
        {
            Apply(d, excludingLast: true, manual: false);
            Log.Write($"mid fix len={keys.Count} -> {d.Code()}");
            return true;
        }
        return false;
    }

    void Backspace()
    {
        erasedSinceSpace = true;
        if (keys.Count == 0)
        {
            lastBoundary = null;
            if (last?.Correction is { Manual: false }) holdUntilSpace = true;   // erasing a fixed word
            last = null;
            return;
        }
        if (correction is { Manual: false }) holdUntilSpace = true;
        if (keys.Count == 1 && correction is { Manual: false } c && Lay(c.From) is KeyLayout fromL && correctionKeys.Count > 0)
        {
            // the user erased the word we corrected — treat as undo
            RecordUndo(c, TextNorm.Normalize(fromL.Text(correctionKeys), c.From));
            Log.Write("implicit undo");
        }
        keys.RemoveAt(keys.Count - 1);
        if (keys.Count == 0) ResetWord();
    }

    // MARK: word end

    enum BoundaryKind { Space, Control, Symbol }

    bool Boundary(uint vk, uint scan, bool extended, KeyStroke ks, KeyLayout cur, BoundaryKind kind)
    {
        var ch = cur.Char(ks);
        lastBoundary = kind switch
        {
            BoundaryKind.Space => ' ',
            BoundaryKind.Control => vk == VK_TAB ? '\t' : '\n',
            _ => ch.Length > 0 ? ch[0] : null,
        };
        bool swallowed = false;
        try
        {
            if (keys.Count == 0 || screenLang == null) { ResetWord(); last = null; return false; }
            Lang? target = null;
            string why = disabled ? "disabled" : holdUntilSpace ? "hold" : ShortPieceAfterErase ? "short piece after erase"
                : (target = DecideFinal()) == null ? "no better layout" : !FieldGuard.WaitSafe(40) ? "field not checked / password" : "";
            if (why != "") Log.Write($"word end len={keys.Count} {screenLang?.Code()}: {why}");
            if (why == "" && target != null)
            {
                Apply(target.Value, excludingLast: false, manual: false);
                Log.Write($"final fix len={keys.Count} -> {target.Value.Code()}");
                if (kind == BoundaryKind.Symbol) Injector.Type(ch); else Injector.Press(vk, scan, extended);
                swallowed = true;
            }
            // the user's shortcuts ("те" → "т.е."): offered on a plaque, Tab takes it
            if (kind != BoundaryKind.Control && !disabled && Lay(target ?? screenLang.Value) is KeyLayout fl)
                Abbrev.Shared.WordFinished(fl.Text(keys), kind == BoundaryKind.Space ? " " : ch);
            FinishWord(kind == BoundaryKind.Space);
            return swallowed;
        }
        finally
        {
            if (kind != BoundaryKind.Symbol) { holdUntilSpace = false; erasedSinceSpace = false; }
        }
    }

    void FinishWord(bool endedWithSpace)
    {
        if (screenLang is Lang lang)
        {
            prevWordLang = lang;
            last = endedWithSpace ? new Finished(keys, lang, correction) : null;
        }
        ResetWord();
    }

    // MARK: decisions

    /// Normalized text of keys in a layout, null if it contains non-word characters.
    static string? Candidate(List<KeyStroke> keys, KeyLayout l)
    {
        var t = l.Text(keys);
        if (t.Length == 0) return null;
        foreach (var c in t) if (!(TextNorm.IsLetter(c, l.Lang) || TextNorm.IsInner(c, l.Lang))) return null;
        char f = t[0], e = t[^1];
        if (!TextNorm.IsLetter(f, l.Lang) || (!TextNorm.IsLetter(e, l.Lang) && keys.Count > 1 && !TextNorm.IsInner(e, l.Lang))) return null;
        return TextNorm.Normalize(t, l.Lang);
    }

    /// Text of keys in a layout, normalized, non-letters trimmed at the edges.
    string Core(List<KeyStroke> keys, Lang lang)
    {
        if (Lay(lang) is not KeyLayout l) return "";
        var t = TextNorm.Normalize(l.Text(keys), lang);
        int a = 0, b = t.Length;
        while (a < b && !TextNorm.IsLetter(t[a], lang)) a++;
        while (b > a && !TextNorm.IsLetter(t[b - 1], lang)) b--;
        return t[a..b];
    }

    long PrefixScore(string s, Lang l) => s.Length == 0 ? 0 : Dicts.GetValueOrDefault(l)?.PrefixFreq(s) ?? 0;
    long WordScore(string s, Lang l) => s.Length == 0 ? 0 : Dicts.GetValueOrDefault(l)?.Freq(s) ?? 0;

    /// Case patterns never touched: CamelCase like "iPhone", short all-caps abbreviations.
    bool UntouchableCase(List<KeyStroke> keys, bool final)
    {
        var ups = keys.Select(k => k.Shift != k.Caps).ToList();
        if (Settings.SkipAllCaps && keys.Count >= 2 && ups.All(u => u)) return true;
        if (ups.Skip(1).Any(u => u))
        {
            if (ups.All(u => u)) return final && keys.Count <= 4;
            return true;
        }
        return false;
    }

    record Alt(Lang Lang, string Text, long Score);

    List<Alt> Alternatives(List<KeyStroke> keys, Lang o, Func<string, Lang, long> score, long minScore)
    {
        var o2 = new List<Alt>();
        foreach (var l in Active)
        {
            if (l.Lang == o || visited.Contains(l.Lang)) continue;
            if (Candidate(keys, l) is not string t) continue;
            long s = score(t, l.Lang);
            if (s >= minScore) o2.Add(new Alt(l.Lang, t, s));
        }
        return o2.OrderByDescending(a => a.Score).ToList();
    }

    Lang? Pick(List<Alt> alts)
    {
        if (alts.Count == 0) return null;
        var best = alts[0];
        if (alts.Count == 1) return best.Lang;
        var second = alts[1];
        if (second.Text == best.Text)
        {
            // same text in Russian and Ukrainian — choose by context
            if (prevWordLang is Lang p && (p == best.Lang || p == second.Lang)) return p;
            if (screenLang is Lang c && (c == best.Lang || c == second.Lang)) return c;
            return best.Lang;
        }
        return best.Score >= second.Score * ambiguityRatio ? best.Lang : null;
    }

    /// Only punctuation on screen ("..", ",,,"): an ellipsis, not a word in another layout.
    bool OnlyPunctuation(Lang o) => Lay(o) is KeyLayout l && !l.Text(keys).Any(char.IsLetter);

    Lang? DecideMidWord()
    {
        if (screenLang is not Lang o || UntouchableCase(keys, false) || OnlyPunctuation(o)) return null;
        // a capital first letter is usually a name: decide only from the third letter on
        if (keys[0].Shift != keys[0].Caps && keys.Count < 3) return null;
        var oText = Core(keys, o);
        if (keys.Count < Settings.MinLetters || store.IsException(oText, o)) return null;
        long pO = PrefixScore(oText, o);
        // the previous word is in this language: a few letters are no evidence against it (decide at the end)
        if (prevWordLang == o) return null;
        var alts = Alternatives(keys, o, PrefixScore, minMidPrefix);
        if (alts.Count == 0) return null;
        if (pO > 0 && alts[0].Score < pO * midRatio) return null;
        return Pick(alts);
    }

    Lang? DecideFinal()
    {
        if (screenLang is not Lang o || UntouchableCase(keys, true)) return null;
        var oText = Core(keys, o);
        if (oText.Length == 0 || store.IsException(oText, o)) return null;
        long fO = WordScore(oText, o), pO = PrefixScore(oText, o);
        long minScore = (fO == 0 && pO == 0) ? 1 : 50;
        var alts = Alternatives(keys, o, WordScore, minScore);
        if (alts.Count == 0) return null;
        var best = alts[0];
        if (fO > 0 && best.Score < fO * finalRatio) return null;
        if (OnlyPunctuation(o) && (keys.Select(k => k.Scan).Distinct().Count() == 1 || best.Score < 1000)) return null;
        if (keys.Count < Settings.MinLetters)
        {
            // short words ("yf" → "на"): a very common word instead of junk, or the previous word in the same script
            bool strong = best.Score >= 2000 && best.Score >= Math.Max(fO, pO / 10) * 1000;
            bool ctx = prevWordLang is Lang p && (p == best.Lang || p.IsCyrillic() == best.Lang.IsCyrillic());
            if (!(keys.Count >= 2 && (strong || (ctx && fO == 0 && best.Score >= 500)))) return null;
        }
        return Pick(alts);
    }

    // MARK: applying

    void Apply(Lang target, bool excludingLast, bool manual)
    {
        if (screenLang is not Lang from || Lay(from) is not KeyLayout fromL || Lay(target) is not KeyLayout toL) return;
        var onScreen = excludingLast ? keys.Take(keys.Count - 1).ToList() : keys;
        layouts.Select(target);
        int erase = fromL.Text(onScreen).Length;
        var typed = toL.Text(keys);
        Injector.Backspaces(erase);
        Injector.TypeKeys(keys, typed);
        Log.Write($"apply: erase={erase} type={typed.Length} keys={keys.Count}");
        correctionKeys = keys.ToList();
        correction = new Correction(correction?.From ?? from, target, manual);
        screenLang = target;
        visited.Add(target);
        corrections++;
        StateChanged?.Invoke();
    }

    // MARK: undo / convert

    void Undo()
    {
        if (keys.Count > 0 && correction is Correction c && screenLang is Lang cur && Lay(cur) is KeyLayout curL && Lay(c.From) is KeyLayout fromL)
        {
            layouts.Select(c.From);
            Injector.Backspaces(curL.Text(keys).Length);
            Injector.TypeKeys(keys, fromL.Text(keys));
            screenLang = c.From;
            disabled = true;
            holdUntilSpace = true;
            correction = null;
            RecordUndo(c, TextNorm.Normalize(fromL.Text(keys), c.From));
            return;
        }
        if (keys.Count == 0 && last is Finished f && f.Correction is Correction lc && Lay(f.Lang) is KeyLayout lL && Lay(lc.From) is KeyLayout lFrom)
        {
            layouts.Select(lc.From);
            Injector.Backspaces(lL.Text(f.Keys).Length + 1);
            Injector.TypeKeys(f.Keys, lFrom.Text(f.Keys));
            Injector.Type(" ");
            prevWordLang = lc.From;
            last = new Finished(f.Keys, lc.From, null);
            RecordUndo(lc, TextNorm.Normalize(lFrom.Text(f.Keys), lc.From));
        }
    }

    void RecordUndo(Correction c, string original)
    {
        if (c.Manual || original.Length == 0) return;
        if (store.RecordUndo(original, c.From, Settings.UndosToException)) App.Notify(L.T("exception", original));
    }

    /// Ctrl+Alt+X: the current (or the last) word in another layout; pressed again — the next one (Mac convertWord).
    List<Lang> convertCycle = new();

    void Convert()
    {
        Log.Write($"convert: word={keys.Count} last={(last?.Keys.Count ?? -1)}");
        if (keys.Count > 0 && screenLang is Lang from)
        {
            if (ChooseTarget(keys, from) is not Lang target) return;
            disabled = true;
            visited = new();
            Apply(target, excludingLast: false, manual: true);
            return;
        }
        if (last is Finished f && Lay(f.Lang) is KeyLayout curL)
        {
            if (ChooseTarget(f.Keys, f.Lang) is not Lang target || Lay(target) is not KeyLayout toL) return;
            layouts.Select(target);
            Injector.Backspaces(curL.Text(f.Keys).Length + 1);
            Injector.TypeKeys(f.Keys, toL.Text(f.Keys));
            Injector.Type(" ");
            last = new Finished(f.Keys, target, new Correction(f.Correction?.From ?? f.Lang, target, true));
            prevWordLang = target;
            StateChanged?.Invoke();
        }
    }

    Lang? ChooseTarget(List<KeyStroke> keys, Lang from)
    {
        var langs = Active.Select(l => l.Lang).ToList();
        if (langs.Count < 2) return null;
        if (convertCycle.Count == 0)
        {
            var saved = visited;
            visited = new();
            var alts = Alternatives(keys, from, WordScore, 1);
            if (alts.Count == 0) alts = Alternatives(keys, from, PrefixScore, 1);
            visited = saved;
            var order = alts.Select(a => a.Lang).ToList();
            foreach (var l in langs) if (l != from && !order.Contains(l)) order.Add(l);
            // a layout that gives the same text changes nothing on screen ("привет" is the same in RU and UK)
            var fromText = Lay(from)?.Text(keys);
            order.RemoveAll(l => l != from && Lay(l)?.Text(keys) == fromText);
            order.Add(from);
            convertCycle = order;
        }
        var t = convertCycle[0];
        convertCycle.RemoveAt(0);
        convertCycle.Add(t);
        return t == from && convertCycle.Count > 1 ? convertCycle[0] : t;
    }
}
