// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

/// 原生空状态与恢复操作。
struct EmptyStateCard: View {
    let icon: Icon
    let title: String
    var detail: String?
    var actionTitle: String?
    var action: (() -> Void)?

    private var symbol: String {
        switch icon {
        case .cloud: "icloud"
        case .folder: "folder"
        case .magnet: "link"
        case .search: "magnifyingglass"
        case .star: "star"
        case .tag: "tag"
        case .warning: "exclamationmark.triangle"
        default: "doc"
        }
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            if let detail, !detail.isEmpty { Text(detail) }
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.bordered)
            }
        }
    }

    /// 放进 List / Form 时去掉行底色与内边距
    func inList() -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .listRowSeparator(.hidden)
    }
}

/// Follow the system appearance, animation and accessibility preferences.
struct Spinner: View {
    var size: CGFloat = 20
    var usesForeground = false

    var body: some View {
        ProgressView()
            .controlSize(size >= 26 ? .regular : .small)
            .tint(usesForeground ? Color.primary : Color.accentColor)
            .frame(width: size, height: size)
            .accessibilityLabel("加载中")
    }
}
