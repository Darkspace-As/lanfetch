// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

struct ThemeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        @Bindable var settings = app.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("外观", selection: $settings.appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel(title: "主题", trailing: "当前 · \(settings.palette.name)")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 260 : 142), spacing: 12)], spacing: 12) {
                        ForEach(AppPalette.all) { option in
                            swatch(option)
                        }
                    }
                }

                VStack(spacing: 10) {
                    ColorPicker("自选颜色", selection: Binding(
                        get: { Color(hex: settings.accentHex) ?? settings.accentColor },
                        set: { settings.accentHex = $0.hexString }
                    ), supportsOpacity: false)
                    RowDivider(leading: 0)
                    HStack {
                        Text(settings.accentHex.isEmpty ? "主题默认" : "#\(settings.accentHex)")
                            .font(.mono).foregroundStyle(Color.ink2)
                        Spacer()
                        Button("恢复主题色") { settings.accentHex = settings.palette.accent }
                            .disabled(settings.accentHex == settings.palette.accent)
                    }
                }.card(padding: 16)
                Text("自选颜色用于按钮、选中项和进度。深浅模式下会自动调整明暗，切换主题会应用该主题的默认颜色。")
                    .font(.footnote).foregroundStyle(Color.ink2)
            }.padding(16).readableWidth()
        }
        .navigationTitle("主题")
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.paper)
        .sensoryFeedback(.selection, trigger: settings.palette.id)
    }

    private func swatch(_ option: AppPalette) -> some View {
        let selected = option == app.settings.palette
        let accent = Color(uiColor: AppSettings.accentUIColor(hex: option.accent) ?? UIColor(named: "AccentColor") ?? .systemOrange)
        return Button { app.settings.palette = option } label: {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(option.ink).frame(width: 48, height: 5)
                        Capsule().fill(accent.opacity(0.45)).frame(width: 32, height: 4)
                    }
                    Spacer(minLength: 0)
                }.padding(10).background(option.surface, in: RoundedRectangle(cornerRadius: 11))
                HStack {
                    Text(option.name).font(.subheadline.weight(.medium)).foregroundStyle(option.ink)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? accent : option.ink.opacity(0.3))
                }
            }
            .padding(12)
            .background(option.paper, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(selected ? accent : option.tone(0.16, 0.2), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
