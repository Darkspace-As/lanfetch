// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

/// NavigationLink owns the disclosure indicator. Text scales without a fixed row height.
struct HubRow: View {
    let symbol: String
    let title: String
    let subtitle: String
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 26

    init(_ symbol: String, _ title: String, _ subtitle: String = "") {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body).foregroundStyle(Color.ink)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } icon: {
            Image(systemName: symbol).font(.body.weight(.medium)).frame(width: iconWidth)
                .foregroundStyle(.tint).accessibilityHidden(true)
        }
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct NativeEdges: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        Group {
            if opaque {
                content.toolbarBackground(Color.paper, for: .navigationBar, .tabBar)
                    .toolbarBackground(.visible, for: .navigationBar, .tabBar)
            } else if #available(iOS 26.0, *) {
                content.scrollEdgeEffectStyle(.soft, for: .top)
            } else {
                content.toolbarBackground(.regularMaterial, for: .navigationBar)
            }
        }
        .transaction { if reduceMotion { $0.animation = nil } }
    }
}

extension View {
    func nativePage(_ title: String, inline: Bool = false) -> some View {
        self.paperList()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(inline ? .inline : .automatic)
            .environment(\.defaultMinListRowHeight, 48)
    }
}
