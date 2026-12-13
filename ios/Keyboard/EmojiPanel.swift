import UIKit

/// Emoji in place of the letter keys: recent ones first, then the Unicode groups (Resources/emoji.txt, made from
/// Unicode's emoji-test.txt 17.0, base forms without skin tones). A keyboard can't open the system emoji keyboard.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var onPick: ((String) -> Void)?
    var onLetters: (() -> Void)?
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
        let tabH: CGFloat = 40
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

    /// 5 rows in the height; cells square-ish.
    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let h = floor(cv.bounds.height / 5)
        return CGSize(width: max(36, h * 1.05), height: h)
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, insetForSectionAt s: Int) -> UIEdgeInsets {
        UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 8)
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        let e = groups[ip.section].items[ip.item]
        onPick?(e)
        // recent: newest first, 40 at most (the panel shows them next time it opens)
        var r = KLog.defaults.stringArray(forKey: Self.recentKey) ?? []
        r.removeAll { $0 == e }
        r.insert(e, at: 0)
        KLog.defaults.set(Array(r.prefix(40)), forKey: Self.recentKey)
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
