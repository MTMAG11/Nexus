import SwiftUI
import NexusCore

/// Choose which Dashboard sections show and in what order. Nothing is forced: the standard layout is only a start.
struct DashboardCustomizer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let prefs = model.data.preferences
        let order = DashboardLayout.order(prefs)
        let hidden = DashboardLayout.hidden(prefs)
        VStack(alignment: .leading, spacing: 10) {
            Text("Dashboard").deskFont(.headline)
            Text("Order the sections and hide the ones you don't want. Sections with nothing to show stay out of the way.")
                .deskFont(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 2) {
                ForEach(Array(order.enumerated()), id: \.element) { index, section in
                    HStack(spacing: 6) {
                        Toggle("", isOn: Binding(get: { !hidden.contains(section) },
                                                 set: { on in model.edit { DashboardLayout.setHidden(&$0.preferences, section, !on) } }))
                            .labelsHidden().toggleStyle(.checkbox).help(hidden.contains(section) ? "Show" : "Hide")
                        Text(section.title).foregroundStyle(hidden.contains(section) ? .secondary : .primary)
                        Spacer()
                        Button { model.edit { DashboardLayout.moveToTop(&$0.preferences, section) } } label: { Image(systemName: "arrow.up.to.line") }
                            .help("Move to the top").disabled(index == 0)
                        Button { model.edit { DashboardLayout.moving(&$0.preferences, section, by: -1) } } label: { Image(systemName: "chevron.up") }
                            .help("Move up").disabled(index == 0)
                        Button { model.edit { DashboardLayout.moving(&$0.preferences, section, by: 1) } } label: { Image(systemName: "chevron.down") }
                            .help("Move down").disabled(index == order.count - 1)
                    }
                    .buttonStyle(.borderless)
                    .padding(.vertical, 3)
                }
            }
            Divider()
            Toggle("One column", isOn: Binding(get: { prefs.dashboardOneColumn ?? false },
                                               set: { on in model.edit { $0.preferences.dashboardOneColumn = on ? true : nil } }))
            HStack {
                Text(prefs.dashboardOneColumn == true ? "Sections run top to bottom in this order." : "Sections fill two columns left to right, top to bottom.")
                    .deskFont(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Reset") { model.edit { DashboardLayout.reset(&$0.preferences) } }
                    .disabled(prefs.dashboardOrder == nil && prefs.dashboardHidden == nil && prefs.dashboardOneColumn == nil)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}
