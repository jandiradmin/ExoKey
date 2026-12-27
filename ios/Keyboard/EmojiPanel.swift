import UIKit

/// Emoji in place of the letter keys: the ones for the typed text, the recent ones, then the Unicode groups (Resources/emoji.txt, made from
/// Unicode's emoji-test.txt 17.0, base forms without skin tones). A keyboard can't open the system emoji keyboard.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var onPick: ((String) -> Void)?
    var onBackspace: (() -> Void)?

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

    static func preload() { _ = all }
    static var recent: [String] { KLog.defaults.stringArray(forKey: recentKey) ?? [] }
    private var current = -1
    private var tabButtons: [UIButton] = []
    private var eraser: Timer?

    /// `fitting`: the emoji that go with the text already typed, shown before everything else.
    init(fitting: [String]) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 8)
        grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        backgroundColor = UIColor.black.withAlphaComponent(0.02)      // every point touchable (see applyGapFill)
        groups = ([Group(icon: "sparkles", items: fitting), Group(icon: "clock", items: Self.recent)]
            + zip(Self.icons, Self.all).map { Group(icon: $0.0, items: $0.1) }).filter { !$0.items.isEmpty }
        grid.backgroundColor = .clear
        grid.dataSource = self
        grid.delegate = self
        grid.showsHorizontalScrollIndicator = false
        grid.register(Cell.self, forCellWithReuseIdentifier: "e")
        addSubview(grid)

        tabs.axis = .horizontal
        tabs.distribution = .fillEqually
        for (i, g) in groups.enumerated() {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: g.icon), for: .normal)
            b.layer.cornerRadius = 8
            b.addAction(UIAction { [weak self] _ in self?.jump(to: i) }, for: .touchUpInside)
            tabs.addArrangedSubview(b)
            tabButtons.append(b)
        }
        let del = UIButton(type: .system)
        del.setImage(UIImage(systemName: "delete.left"), for: .normal)
        del.tintColor = .label
        // held: goes on erasing
        del.addAction(UIAction { [weak self] _ in
            self?.onBackspace?()
            self?.eraser?.invalidate()
            self?.eraser = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { _ in
                self?.eraser = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in self?.onBackspace?() }
            }
        }, for: .touchDown)
        del.addAction(UIAction { [weak self] _ in self?.eraser?.invalidate() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        tabs.addArrangedSubview(del)
        addSubview(tabs)
        mark(0)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func willMove(toWindow w: UIWindow?) {
        super.willMove(toWindow: w)
        if w == nil { eraser?.invalidate() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let tabH: CGFloat = 38
        tabs.frame = CGRect(x: 4, y: bounds.height - tabH, width: bounds.width - 8, height: tabH)
        let f = CGRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - tabH))
        guard f != grid.frame, f.height > 0, let layout = grid.collectionViewLayout as? UICollectionViewFlowLayout else { return }
        grid.frame = f
        // as many rows as fit at about 44 pt (4 on a phone); one size for all: nothing to work out for 1900 cells
        let h = floor(f.height / max(2, (f.height / 44).rounded(.down)))
        layout.itemSize = CGSize(width: max(36, floor(h * 1.05)), height: h)
    }

    private func jump(to section: Int) {
        guard groups.indices.contains(section),
              let a = grid.layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else { return }
        // at once: an animation through a thousand emoji is slow
        let x = min(a.frame.minX - 4, max(0, grid.contentSize.width - grid.bounds.width))
        grid.setContentOffset(CGPoint(x: x, y: 0), animated: false)
        mark(section)
    }

    /// The tab of the group on screen is lit.
    private func mark(_ section: Int) {
        guard section != current else { return }
        current = section
        for (i, b) in tabButtons.enumerated() {
            b.tintColor = i == section ? .label : .secondaryLabel
            b.backgroundColor = i == section ? UIColor.systemOrange.withAlphaComponent(0.35) : .clear
        }
    }

    func scrollViewDidScroll(_ v: UIScrollView) {
        guard v.isDragging || v.isDecelerating,
              let ip = grid.indexPathForItem(at: CGPoint(x: v.contentOffset.x + 30, y: 10)) else { return }
        mark(ip.section)
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { groups.count }
    func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int { groups[s].items.count }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "e", for: ip) as! Cell
        c.label.text = groups[ip.section].items[ip.item]
        return c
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

/// The search field of the emoji page, in the place of the suggestion bar. A tap on it brings the letter keys to type
/// the query; the matches then stand in a row under it, over the digits.
final class EmojiSearchStrip: UIView {
    var onPick: ((String) -> Void)?
    var onStart: (() -> Void)?
    var onClose: (() -> Void)?
    static let fieldHeight: CGFloat = 46
    /// What to show while nothing is typed yet.
    var idle: [String] = []
    private(set) var typing = false
    private let field = UIButton(type: .custom)
    private let scroll = UIScrollView()
    private let close = UIButton(type: .system)
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.17, alpha: 1) : UIColor(red: 0.86, green: 0.87, blue: 0.89, alpha: 1) }
        field.backgroundColor = KeyboardView.keyColor
        field.layer.cornerRadius = 10
        field.contentHorizontalAlignment = .leading
        field.titleLabel?.font = .systemFont(ofSize: 17)
        field.titleLabel?.lineBreakMode = .byTruncatingHead
        field.configuration = nil
        field.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
        field.tintColor = .secondaryLabel
        field.accessibilityIdentifier = "emojiSearch"
        field.addAction(UIAction { [weak self] _ in self?.onStart?() }, for: .touchUpInside)
        addSubview(field)
        scroll.showsHorizontalScrollIndicator = false
        addSubview(scroll)
        close.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        close.tintColor = .secondaryLabel
        close.isHidden = true
        close.accessibilityLabel = tr("Отмена", "Скасувати", "Cancel")
        close.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        addSubview(close)
        title("")
    }
    required init?(coder: NSCoder) { fatalError() }

    private func title(_ q: String) {
        field.setTitle("  " + (q.isEmpty && !typing ? tr("Поиск эмодзи", "Пошук емодзі", "Search emoji") : q + "▏"), for: .normal)
        field.setTitleColor(q.isEmpty && !typing ? .secondaryLabel : .label, for: .normal)
    }

    func begin() { typing = true; close.isHidden = false; update("") }

    func update(_ q: String) {
        title(q)
        buttons.forEach { $0.removeFromSuperview() }
        buttons = (q.isEmpty ? idle : EmojiNames.search(q)).map { e in
            let b = UIButton(type: .system)
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 30)
            b.addAction(UIAction { [weak self] _ in self?.onPick?(e) }, for: .touchUpInside)
            scroll.addSubview(b)
            return b
        }
        scroll.contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, fh = Self.fieldHeight
        field.frame = CGRect(x: 6, y: 5, width: w - (typing ? 52 : 12), height: fh - 10)
        field.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        close.frame = CGRect(x: w - 46, y: 0, width: 46, height: fh)
        let h = max(0, bounds.height - fh)
        scroll.frame = CGRect(x: 0, y: fh, width: w, height: h)
        for (i, b) in buttons.enumerated() { b.frame = CGRect(x: 4 + CGFloat(i) * 46, y: 0, width: 46, height: h) }
        scroll.contentSize = CGSize(width: 8 + CGFloat(buttons.count) * 46, height: h)
    }
}
