import AppKit
import Carbon.HIToolbox
import SwiftUI
import NexusCore

/// System-wide ⌃⌥Space. Carbon hot keys need no accessibility permission.
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) { self.action = action }

    /// False when another app already owns the shortcut.
    @discardableResult
    func register() -> Bool {
        unregister()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, pointer in
            let hotKey = Unmanaged<HotKey>.fromOpaque(pointer!).takeUnretainedValue()
            DispatchQueue.main.async { hotKey.action() }
            return noErr
        }, 1, &spec, me, &handler)
        let id = EventHotKeyID(signature: OSType(0x4E58_4453), id: 1)
        return RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        ref = nil
        handler = nil
    }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// A small floating window that works while other apps are in front.
@MainActor
final class QuickCaptureController: NSObject, NSWindowDelegate {
    private var panel: NSPanel?

    func show(model: AppModel) {
        close()
        let panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 130),
                             styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        // Panels hide when their app is inactive by default, which is exactly when this one is needed.
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: QuickCaptureView(onDone: { [weak self] in self?.close() }).environment(model))
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - 280, y: screen.minY + screen.height * 0.65))
        }
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func windowDidResignKey(_ notification: Notification) { close() }
}

struct QuickCaptureView: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @FocusState private var focused: Bool
    var onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Theme.accent)
                TextField("Capture a task…  e.g. Finish English essay Thursday", text: $text)
                    .textFieldStyle(.plain).font(.title3).focused($focused)
                    .onSubmit(save)
                    .onExitCommand(perform: onDone)
            }
            CapturePreview(text: text)
            Text("↩ save  ·  esc close  ·  !high  #project  @course  every monday  at 5pm").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(18)
        .frame(width: 560, height: 130, alignment: .topLeading)
        .onAppear { focused = true }
    }

    private func save() {
        model.capture(text)
        onDone()
    }
}

struct CapturePreview: View {
    @Environment(AppModel.self) private var model
    var text: String
    var body: some View {
        let parsed = QuickCaptureParser.parse(text)
        HStack(spacing: 8) {
            if !text.isEmpty {
                Text(parsed.title).lineLimit(1)
                if let due = parsed.due { Chip(Format.due(due, hasTime: parsed.hasTime), color: Theme.accent) }
                if let r = parsed.repeats { Chip(r.words, color: Theme.accent) }
                if let c = QuickCaptureParser.course(of: parsed, in: model.data) { Chip(c.nickname ?? c.name, color: Color(hex: c.colorHex)) }
                if parsed.priority != .none { Chip(parsed.priority.label, color: Theme.priority(parsed.priority)) }
                if let p = parsed.projectName { Chip(p, color: .secondary) }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(height: 20, alignment: .leading)
    }
}
