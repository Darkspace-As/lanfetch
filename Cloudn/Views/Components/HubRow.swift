// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

struct HubRow: View {
    let symbol: String
    let title: String
    let subtitle: String
    @Environment(AppModel.self) private var app

    init(_ symbol: String, _ title: String, _ subtitle: String) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                .foregroundStyle(app.settings.accentColor)
                .frame(width: 38, height: 38)
                .background(app.settings.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Color.ink)
                Text(subtitle).font(.footnote).foregroundStyle(Color.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Color.ink3)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
