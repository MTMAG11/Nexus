import SwiftUI
import AppKit
import NexusCore

extension Theme {
    /// Text on an accent-coloured fill: white on the deep teal, near-black on the bright one, so both read clearly.
    static let onAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0.03, green: 0.10, blue: 0.09, alpha: 1) : .white
    })
}

/// A choice you can see at a glance: selected is filled with a tick, not selected is outlined. Never relies on colour alone.
struct ChipToggleStyle: ToggleStyle {
    @Environment(\.desk) private var desk
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 4) {
                if configuration.isOn { Image(systemName: "checkmark").deskFont(size: 10, weight: .bold) }
                configuration.label
            }
            .deskFont(.callout, weight: .medium)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .foregroundStyle(configuration.isOn ? desk.onAccent : Color.primary)
            .background(configuration.isOn ? desk.accent : Color.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(configuration.isOn ? desk.accent : Color.primary.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
        .accessibilityValue(configuration.isOn ? "selected" : "not selected")
    }
}

/// Days of the week as chips, Monday first.
struct WeekdayChips: View {
    @Binding var selection: [Int]
    var body: some View {
        HStack(spacing: 6) {
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                Toggle(Calendar.current.shortWeekdaySymbols[weekday - 1], isOn: Binding(
                    get: { selection.contains(weekday) },
                    set: { on in selection = on ? Array(Set(selection + [weekday])).sorted() : selection.filter { $0 != weekday } }))
                    .toggleStyle(ChipToggleStyle())
                    .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
            }
        }
    }
}

/// A time of day as minutes after midnight.
struct MinutePicker: View {
    var title: String
    @Binding var minutes: Int
    var body: some View {
        DatePicker(title, selection: Binding(
            get: { Calendar.current.date(bySettingHour: min(23, minutes / 60), minute: min(59, minutes % 60), second: 0, of: Date()) ?? Date() },
            set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0) }),
            displayedComponents: .hourAndMinute)
            .accessibilityLabel(title)
    }
}

/// A text field that looks like one: a visible border on every background, in both appearances.
struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content.textFieldStyle(.roundedBorder)
    }
}
extension View { func scheduleField() -> some View { modifier(FieldStyle()) } }

/// A titled group used by every schedule editor, so the sections look the same everywhere.
struct EditorSection<Content: View>: View {
    var title: String
    var help: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).deskFont(.headline)
            if let help { Text(help).deskFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Color.primary.opacity(0.18)))
    }
}

func clockText(_ minute: Int) -> String {
    let date = Calendar.current.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
    return date.formatted(date: .omitted, time: .shortened)
}

/// Two-finger horizontal swipe on the trackpad moves to the previous or next day (or week), like a calendar.
struct HorizontalSwipe: NSViewRepresentable {
    var onSwipe: (Int) -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.install(view: view)
        context.coordinator.onSwipe = onSwipe
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { context.coordinator.onSwipe = onSwipe }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.remove() }

    final class Coordinator {
        var onSwipe: (Int) -> Void = { _ in }
        private var monitor: Any?
        private var travelled: CGFloat = 0
        private var fired = false
        func install(view: NSView) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                guard let self, let view, let window = view.window, event.window === window else { return event }
                let point = view.convert(event.locationInWindow, from: nil)
                guard view.bounds.contains(point) else { return event }
                if event.phase == .began { self.travelled = 0; self.fired = false }
                guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return event }
                self.travelled += event.scrollingDeltaX
                if !self.fired, abs(self.travelled) > 60 {
                    self.fired = true
                    // Dragging content to the right reveals what came before.
                    self.onSwipe(self.travelled > 0 ? -1 : 1)
                }
                return nil
            }
        }
        func remove() { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
