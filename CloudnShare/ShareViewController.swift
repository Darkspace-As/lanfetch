// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import UIKit
import UniformTypeIdentifiers

/// 只向本应用组写入待解析文本。没有组权限时由用户决定是否复制。
final class ShareViewController: UIViewController {
    private var handled = false
    private var fallbackText = ""
    private let card = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        buildCard()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !handled else { return }
        handled = true
        Task { await handle() }
    }

    private func handle() async {
        let text = await sharedText()
        guard !text.isEmpty else {
            show(title: "没有识别到链接", detail: "这条分享里没有可解析的链接或口令。", canRetry: false)
            return
        }
        guard text.utf8.count <= 65536 else {
            show(title: "分享内容过长", detail: "请仅分享链接和提取码。", canRetry: false)
            return
        }
        do {
            guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.io.github.darkspace-as.lanfetch") else {
                throw CocoaError(.fileWriteNoPermission)
            }
            var inbox = root.appendingPathComponent("Inbox", isDirectory: true)
            try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try inbox.setResourceValues(flags)
            let file = inbox.appendingPathComponent(UUID().uuidString + ".txt")
            try Data(text.utf8).write(to: file, options: [.atomic, .completeFileProtection])
            show(title: "已交给澜取", detail: "请在 24 小时内打开澜取，在首页确认解析。", canRetry: false)
        } catch {
            fallbackText = text
            show(title: "共享目录不可用", detail: "可手动复制，打开澜取后粘贴。剪贴板内容 2 分钟后过期。", canRetry: true)
        }
    }

    // MARK: 界面

    /// 与主应用「纸与陶土」一致的几种颜色（扩展拿不到主应用的设计令牌，这里各写一份）
    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? Self.hex(dark) : Self.hex(light) }
    }

    private static func hex(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    private static let paper = dynamic(0xF7F5EF, 0x161513)
    private static let ink = dynamic(0x1F1E1B, 0xEDEAE3)
    private static let ink2 = dynamic(0x66625A, 0xA8A397)
    private static let clay = dynamic(0xB4532F, 0xE08A66)
    /// 陶土底上的字：浅色白字，深色（提亮的陶土）用深墨字
    private static let onClay = dynamic(0xFFFFFF, 0x161513)

    private func buildCard() {
        view.backgroundColor = Self.paper
        titleLabel.font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: .systemFont(ofSize: 17, weight: .semibold))
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = Self.ink
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        detailLabel.font = .preferredFont(forTextStyle: .subheadline)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = Self.ink2
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0
        spinner.color = Self.clay

        var primary = UIButton.Configuration.filled()
        primary.title = "复制到本机"
        primary.baseBackgroundColor = Self.clay
        primary.baseForegroundColor = Self.onClay
        primary.cornerStyle = .capsule
        primary.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24)
        openButton.configuration = primary
        openButton.addAction(UIAction { [weak self] _ in self?.copyText() }, for: .primaryActionTriggered)

        var plain = UIButton.Configuration.plain()
        plain.title = "完成"
        plain.baseForegroundColor = Self.ink2
        doneButton.configuration = plain
        doneButton.addAction(UIAction { [weak self] _ in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }, for: .primaryActionTriggered)

        card.axis = .vertical
        card.alignment = .center
        card.spacing = 12
        for item in [spinner, titleLabel, detailLabel, openButton, doneButton] as [UIView] { card.addArrangedSubview(item) }
        card.setCustomSpacing(20, after: detailLabel)
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: view.layoutMarginsGuide.leadingAnchor, constant: 8),
            card.trailingAnchor.constraint(lessThanOrEqualTo: view.layoutMarginsGuide.trailingAnchor, constant: -8),
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
        ])
        setOpening()
    }

    /// 正在接收：只有转圈和一句话
    private func setOpening() {
        spinner.startAnimating()
        spinner.isHidden = false
        titleLabel.text = "正在接收分享…"
        detailLabel.isHidden = true
        openButton.isHidden = true
        doneButton.isHidden = true
    }

    /// 没跳过去 / 没有内容：说明情况，给下一步
    private func show(title: String, detail: String, canRetry: Bool) {
        spinner.stopAnimating()
        spinner.isHidden = true
        titleLabel.text = title
        detailLabel.text = detail
        detailLabel.isHidden = false
        openButton.isHidden = !canRetry
        doneButton.isHidden = false
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    private func copyText() {
        UIPasteboard.general.setItems([[UTType.plainText.identifier: fallbackText]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        show(title: "已复制", detail: "打开澜取后粘贴解析。", canRetry: false)
    }

    /// 拼出分享内容：网页链接优先，其次文本（分享文案里常带提取码，一并保留）
    private func sharedText() async -> String {
        var parts: [String] = []
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !url.isFileURL {
                parts.append(url.absoluteString)
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                      let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                parts.append(text)
            }
        }
        // 文案里已经含有链接时不重复拼接
        var seen = Set<String>()
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .reduce(into: [String]()) { acc, part in
                if !acc.contains(where: { $0.contains(part) }) { acc.append(part) }
            }
            .joined(separator: " ")
    }
}
