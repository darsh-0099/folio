import UIKit

/// Reading controls stay outside the book's viewport, including at large text sizes.
@MainActor final class ReaderChrome {
    let header = UIView()
    let footer = UIView()
    let title = UILabel()
    let chapter = UILabel()
    let percentage = UILabel()
    let progress = UIProgressView(progressViewStyle: .default)
    let close = UIButton(type: .system)
    let options = UIButton(type: .system)
    let bookmark = UIButton(type: .system)
    let reveal = UIButton(type: .system)
    private var controls: [UIButton] = []
    private(set) var headerHeight: NSLayoutConstraint!
    private(set) var footerHeight: NSLayoutConstraint!
    private(set) var focused = false

    func install(in view: UIView, title text: String, close: @escaping () -> Void,
                 contents: @escaping () -> Void, appearance: @escaping () -> Void,
                 search: @escaping () -> Void, bookmark save: @escaping () -> Void,
                 previous: @escaping () -> Void, next: @escaping () -> Void,
                 focus: @escaping () -> Void) {
        self.title.text = text
        title.font = .preferredFont(forTextStyle: .subheadline); title.adjustsFontForContentSizeCategory = true
        title.textAlignment = .center; title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        configure(self.close, symbol: "chevron.down", label: "Close book", action: close)
        self.close.accessibilityIdentifier = "reader.close"
        self.close.widthAnchor.constraint(equalToConstant: 44).isActive = true
        configure(options, symbol: "ellipsis", label: "Reader options", action: {})
        options.showsMenuAsPrimaryAction = true
        options.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let top = UIStackView(arrangedSubviews: [self.close, title, options]); top.alignment = .center; top.spacing = 12
        header.addSubview(top); top.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([top.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16), top.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16), top.centerYAnchor.constraint(equalTo: header.centerYAnchor)])
        let back = UIButton(type: .system), forward = UIButton(type: .system)
        configure(back, symbol: "chevron.left", label: "Previous page", action: previous)
        configure(forward, symbol: "chevron.right", label: "Next page", action: next)
        chapter.font = .preferredFont(forTextStyle: .caption1); chapter.adjustsFontForContentSizeCategory = true; chapter.lineBreakMode = .byTruncatingTail
        chapter.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        percentage.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        percentage.accessibilityIdentifier = "reader.progress"
        percentage.textAlignment = .right
        percentage.setContentHuggingPriority(.required, for: .horizontal)
        chapter.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let labels = UIStackView(arrangedSubviews: [chapter, percentage]); labels.spacing = 8
        let status = UIStackView(arrangedSubviews: [labels, progress]); status.axis = .vertical; status.spacing = 6
        let position = status
        let toc = UIButton(type: .system), style = UIButton(type: .system), find = UIButton(type: .system)
        configure(toc, symbol: "list.bullet", label: "Chapters, search and annotations", action: contents)
        configure(style, symbol: "textformat.size", label: "Reader appearance", action: appearance)
        configure(find, symbol: "magnifyingglass", label: "Search in book", action: search)
        configure(bookmark, symbol: "bookmark", label: "Bookmark this position", action: save)
        let tools = UIStackView(arrangedSubviews: [back, toc, style, find, bookmark, forward]); tools.distribution = .fillEqually
        let material = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial)); material.layer.cornerRadius = 24; material.clipsToBounds = true
        material.contentView.addSubview(tools); tools.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([tools.leadingAnchor.constraint(equalTo: material.contentView.leadingAnchor, constant: 8), tools.trailingAnchor.constraint(equalTo: material.contentView.trailingAnchor, constant: -8), tools.topAnchor.constraint(equalTo: material.contentView.topAnchor, constant: 2), tools.bottomAnchor.constraint(equalTo: material.contentView.bottomAnchor, constant: -2)])
        let bottom = UIStackView(arrangedSubviews: [position, material]); bottom.axis = .vertical; bottom.spacing = 6
        footer.addSubview(bottom); bottom.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([bottom.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 20), bottom.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -20), bottom.topAnchor.constraint(equalTo: footer.topAnchor), bottom.heightAnchor.constraint(equalToConstant: 76)])
        for part in [header, footer, reveal] { part.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(part) }
        header.clipsToBounds = true; footer.clipsToBounds = true
        headerHeight = header.heightAnchor.constraint(equalToConstant: 48)
        footerHeight = footer.heightAnchor.constraint(equalToConstant: 76)
        configure(reveal, symbol: "slider.horizontal.3", label: "Show reading controls", action: focus)
        reveal.backgroundColor = .secondarySystemBackground; reveal.layer.cornerRadius = 22; reveal.isHidden = true
        NSLayoutConstraint.activate([header.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), header.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4), headerHeight,
                                     footer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), footer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), footer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -4), footerHeight,
                                     reveal.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16), reveal.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8)])
    }
    private func configure(_ button: UIButton, symbol: String, label: String, action: @escaping () -> Void) {
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)), for: .normal)
        button.accessibilityLabel = label
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        controls.append(button)
    }
    func update(chapter title: String, progress value: Double) {
        chapter.text = title; percentage.text = "\(Int(min(1, max(0, value)) * 100))%"
        progress.progress = Float(min(1, max(0, value)))
        progress.accessibilityLabel = "Book progress"; progress.accessibilityValue = percentage.text
    }
    func apply(background: UIColor, ink: UIColor, dark: Bool) {
        header.backgroundColor = background; footer.backgroundColor = background
        title.textColor = ink; chapter.textColor = ink.withAlphaComponent(0.65); percentage.textColor = chapter.textColor
        controls.forEach { $0.tintColor = ink }
        progress.progressTintColor = ink.withAlphaComponent(0.65); progress.trackTintColor = ink.withAlphaComponent(0.1)
        header.overrideUserInterfaceStyle = dark ? .dark : .light; footer.overrideUserInterfaceStyle = dark ? .dark : .light
    }
    func toggleFocus(in view: UIView) {
        focused.toggle(); headerHeight.constant = focused ? 0 : 48; footerHeight.constant = focused ? 0 : 76
        header.isHidden = focused; footer.isHidden = focused; reveal.isHidden = !focused
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2) { view.layoutIfNeeded() }
    }
}
