// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit

struct PasteLinkLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { Text("粘贴链接") }
}

struct RuleConflict {
    let address: String
    let entries: [RuleLibrary.Entry]
    let nativeName: String?
}
struct RuleRun: Identifiable {
    let id = UUID()
    let entry: RuleLibrary.Entry
    let plugin: RulePlugin
    let url: String
}
struct RuleSelection: Identifiable {
    let id = UUID()
    let entry: RuleLibrary.Entry
    let plans: [DownloadPlan]
}

struct RulePresentation: ViewModifier {
    @Binding var conflict: RuleConflict?
    @Binding var run: RuleRun?
    @Binding var choices: RuleSelection?
    let resolve: (RuleLibrary.Entry, String) -> Void
    let native: () -> Void
    let submit: (RuleLibrary.Entry, [DownloadPlan]) -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog("选择匹配的下载来源", isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } }),
                                titleVisibility: .visible, presenting: conflict) { value in
                ForEach(value.entries) { item in
                    Button("\(item.current.name) · \(item.id)") { resolve(item, value.address) }
                }
                if let name = value.nativeName { Button(name, action: native) }
            }
            .sheet(item: $run) { value in
                NavigationStack {
                    RunRuleView(rule: value.plugin, entry: value.entry, input: value.url)
                        .toolbar { Button("取消") { run = nil } }
                }
            }
            .sheet(item: $choices) { value in
                NavigationStack {
                    PlanPicker(plans: value.plans) { plans in
                        choices = nil
                        submit(value.entry, plans)
                    }.toolbar { Button("取消") { choices = nil } }
                }
            }
    }
}

struct PlanPicker: View {
    let plans: [DownloadPlan]
    let submit: ([DownloadPlan]) -> Void
    @State private var selected = Set<String>()
    var body: some View {
        List {
            Button(selected.count == plans.count ? "取消全选" : "全选") {
                selected = selected.count == plans.count ? [] : Set(plans.map(\.id))
            }
            ForEach(plans) { plan in
                Button {
                    if !selected.insert(plan.id).inserted { selected.remove(plan.id) }
                } label: {
                    HubRow(selected.contains(plan.id) ? "checkmark.circle.fill" : "circle", plan.request.fileName,
                           plan.request.expectedSize >= 0 ? ByteFormat.string(plan.request.expectedSize) : "大小未知")
                }
            }
        }.nativePage("选择资源", inline: true)
            .safeAreaInset(edge: .bottom) {
                Button("下载所选（\(selected.count)）") { submit(plans.filter { selected.contains($0.id) }) }
                    .buttonStyle(.borderedProminent).disabled(selected.isEmpty).padding()
            }
    }
}
