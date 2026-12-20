import UIKit

/// Emoji in place of the letter keys: recent ones first, then the Unicode groups (Resources/emoji.txt, made from
/// Unicode's emoji-test.txt 17.0, base forms without skin tones). A keyboard can't open the system emoji keyboard.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var onPick: ((String) -> Void)?
    var onLetters: (() -> Void)?
    var onBackspace: (() -> Void)?
    var onSearch: (() -> Void)?

    private struct Group { let icon: String; var items: [String] }
    private var groups: [Group] = []
    private let grid: UICollectionView
    private let tabs = UIStackView()
    private static let recentKey = "emojiRecent"

    /// SF Symbols for the Unicode groups, in the file's order.
    private static let icons = ["face.smiling", "hand.raised", "pawprint", "fork.knife", "car", "soccerball",
                                "lightbulb", "heart", "flag"]

    private static let all: [[String]] = {
        guard let url = Bundle.main.url(forResource: "emoji", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").filter { !$0.hasPrefix("#") }.compactMap { line in
            line.split(separator: "\t").last.map { $0.split(separator: " ").map(String.init) }
        }
    }()

    init(letters: String) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        backgroundColor = UIColor.black.withAlphaComponent(0.02)      // every point touchable (see applyGapFill)
        let recent = KLog.defaults.stringArray(forKey: Self.recentKey) ?? []
        groups = [Group(icon: "clock", items: recent)]
            + zip(Self.icons, Self.all).map { Group(icon: $0.0, items: $0.1) }
        grid.backgroundColor = .clear
        grid.dataSource = self
        grid.delegate = self
        grid.showsHorizontalScrollIndicator = false
        grid.register(Cell.self, forCellWithReuseIdentifier: "e")
        addSubview(grid)

        tabs.axis = .horizontal
        tabs.distribution = .fillEqually
        let abc = UIButton(type: .system)
        abc.setTitle(letters, for: .normal)
        abc.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        abc.setTitleColor(.label, for: .normal)
        abc.addAction(UIAction { [weak self] _ in self?.onLetters?() }, for: .touchUpInside)
        tabs.addArrangedSubview(abc)
        let find = UIButton(type: .system)
        find.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
        find.tintColor = .label
        find.addAction(UIAction { [weak self] _ in self?.onSearch?() }, for: .touchUpInside)
        tabs.addArrangedSubview(find)
        for (i, g) in groups.enumerated() {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: g.icon), for: .normal)
            b.tintColor = .secondaryLabel
            b.addAction(UIAction { [weak self] _ in self?.jump(to: i) }, for: .touchUpInside)
            tabs.addArrangedSubview(b)
        }
        let del = UIButton(type: .system)
        del.setImage(UIImage(systemName: "delete.left"), for: .normal)
        del.tintColor = .label
        del.addAction(UIAction { [weak self] _ in self?.onBackspace?() }, for: .touchUpInside)
        tabs.addArrangedSubview(del)
        addSubview(tabs)
        // opens on the recent ones, or on the faces when there are none yet
        DispatchQueue.main.async { if recent.isEmpty { self.jump(to: 1, animated: false) } }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let tabH: CGFloat = 34
        tabs.frame = CGRect(x: 4, y: bounds.height - tabH, width: bounds.width - 8, height: tabH)
        grid.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - tabH)
        grid.collectionViewLayout.invalidateLayout()
    }

    private func jump(to section: Int, animated: Bool = true) {
        guard groups.indices.contains(section), !groups[section].items.isEmpty else { return }
        grid.scrollToItem(at: IndexPath(item: 0, section: section), at: .left, animated: animated)
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { groups.count }
    func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int { groups[s].items.count }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "e", for: ip) as! Cell
        c.label.text = groups[ip.section].items[ip.item]
        return c
    }

    /// As many rows as fit at about 44 pt (4–5 on a phone); cells square-ish.
    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let rows = max(2, (cv.bounds.height / 44).rounded(.down))
        let h = floor(cv.bounds.height / rows)
        return CGSize(width: max(36, h * 1.05), height: h)
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, insetForSectionAt s: Int) -> UIEdgeInsets {
        UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 8)
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        let e = groups[ip.section].items[ip.item]
        onPick?(e)
        Self.remember(e)
    }

    /// Recent: newest first, 40 at most (the panel shows them next time it opens).
    static func remember(_ e: String) {
        var r = KLog.defaults.stringArray(forKey: recentKey) ?? []
        r.removeAll { $0 == e }
        r.insert(e, at: 0)
        KLog.defaults.set(Array(r.prefix(40)), forKey: recentKey)
    }

    private final class Cell: UICollectionViewCell {
        let label = UILabel()
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 30)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            contentView.addSubview(label)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() { super.layoutSubviews(); label.frame = contentView.bounds }
        override var isHighlighted: Bool { didSet { contentView.backgroundColor = isHighlighted ? .systemGray4 : .clear; contentView.layer.cornerRadius = 8 } }
    }
}

/// Emoji names and keywords in Russian, Ukrainian and English (Resources/emoji-names.txt, made from Unicode CLDR
/// annotations): "кот", "кіт", "cat" → 🐱. The spoken name comes first in each language, so it ranks first.
enum EmojiNames {
    /// emoji, popularity rank (the most used first, 999 = not among them), name words
    private static let table: [(emoji: String, rank: Int, words: [String])] = {
        guard let url = Bundle.main.url(forResource: "emoji-names", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let f = line.split(separator: "\t")
            guard !line.hasPrefix("#"), f.count == 3 else { return nil }
            return (String(f[0]), Int(f[1]) ?? 999, f[2].split(separator: " ").map(String.init))
        }
    }()
    /// word → emoji: the popular ones first, then the closer the word is to the emoji's name
    private static let exact: [String: [String]] = {
        var d: [String: [(String, Int, Int)]] = [:]
        for (e, r, ws) in table { for (i, w) in ws.enumerated() { d[w, default: []].append((e, r, i)) } }
        return d.mapValues { $0.sorted { ($0.1, $0.2) < ($1.1, $1.2) }.map(\.0) }
    }()

    static func load() { _ = exact }

    /// The emoji for a word being typed: only an exact name or keyword ("кот" → 🐱), never a guess.
    static func best(for word: String) -> String? {
        let w = word.lowercased().replacingOccurrences(of: "ё", with: "е")
        guard w.count >= 3 else { return nil }
        return exact[w]?.first
    }

    /// Search: every word of the query starts a name word ("смею сл" → 😂). Best first.
    static func search(_ query: String, limit: Int = 40) -> [String] {
        let q = query.lowercased().replacingOccurrences(of: "ё", with: "е").split(separator: " ").map(String.init)
        guard !q.isEmpty else { return [] }
        var hits: [(String, Int)] = []
        for (e, rank, ws) in table {
            var score = rank == 999 ? 0 : -20 + rank / 10      // the much-used ones first
            var all = true
            for part in q {
                guard let i = ws.firstIndex(where: { $0.hasPrefix(part) }) else { all = false; break }
                score += i + (ws[i] == part ? 0 : 3)
            }
            if all { hits.append((e, score)) }
        }
        return Array(hits.enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }.prefix(limit).map { $0.element.0 })
    }
}

/// Emoji search over the suggestion bar: the query typed with the letter keys, the matches beside it.
final class EmojiSearchStrip: UIView {
    var onPick: ((String) -> Void)?
    var onClose: (() -> Void)?
    private let query = UILabel()
    private let scroll = UIScrollView()
    private let close = UIButton(type: .system)
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.secondarySystemBackground
        query.font = .systemFont(ofSize: 16)
        query.lineBreakMode = .byTruncatingHead
        addSubview(query)
        scroll.showsHorizontalScrollIndicator = false
        addSubview(scroll)
        close.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        close.tintColor = .secondaryLabel
        close.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        addSubview(close)
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(_ q: String) {
        query.text = "🔍 " + (q.isEmpty ? tr("поиск эмодзи", "пошук емодзі", "search emoji") : q) + "▏"
        query.textColor = q.isEmpty ? .secondaryLabel : .label
        buttons.forEach { $0.removeFromSuperview() }
        buttons = EmojiNames.search(q).map { e in
            let b = UIButton(type: .system)
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 28)
            b.addAction(UIAction { [weak self] _ in self?.onPick?(e) }, for: .touchUpInside)
            scroll.addSubview(b)
            return b
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        let qw = min(bounds.width * 0.38, max(110, query.sizeThatFits(bounds.size).width))
        query.frame = CGRect(x: 10, y: 0, width: qw, height: h)
        close.frame = CGRect(x: bounds.width - 40, y: 0, width: 40, height: h)
        scroll.frame = CGRect(x: query.frame.maxX + 4, y: 0, width: close.frame.minX - query.frame.maxX - 4, height: h)
        for (i, b) in buttons.enumerated() { b.frame = CGRect(x: CGFloat(i) * 44, y: 0, width: 44, height: h) }
        scroll.contentSize = CGSize(width: CGFloat(buttons.count) * 44, height: h)
        scroll.contentOffset = .zero
    }
}
