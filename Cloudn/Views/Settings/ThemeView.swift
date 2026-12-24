// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

struct ThemeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.horizontalSizeClass) private var width

    private var columns: [GridItem] {
        let count = width == .regular ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: size.isAccessibilitySize ? count / 2 : count)
    }

    var body: some View {
        @Bindable var settings = app.settings
        Form {
            Section("外观") {
                Picker("外观", selection: $settings.appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
            }
            Section("主题 · \(settings.palette.name)") {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AppPalette.all) { swatch($0) }
                }
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            Section {
                ColorPicker("自选颜色", selection: Binding(
                    get: { Color(hex: settings.accentHex) ?? settings.accentColor },
                    set: { settings.accentHex = $0.hexString }
                ), supportsOpacity: false)
                LabeledContent {
                    Text(settings.accentHex.isEmpty ? "主题默认" : "#\(settings.accentHex)").monospaced()
                } label: {
                    Button("恢复主题色") { settings.accentHex = settings.palette.accent }
                        .disabled(settings.accentHex == settings.palette.accent)
                }
            } header: {
                Text("主色")
            } footer: {
                Text("主色用于按钮、选中项和进度，随深浅模式调整明暗。切换主题会恢复该主题的默认颜色。")
            }
        }
        .nativePage("主题", inline: true)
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
                }.accessibilityHidden(true)
                HStack {
                    Text(option.name).font(.subheadline.weight(.medium)).foregroundStyle(option.ink)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? accent : option.ink.opacity(0.3))
                }
            }
            .padding(12)
            .background(option.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
