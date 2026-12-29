import SwiftUI

/// Covers every grade in Nexus on this phone until it is pressed again. For who can see the screen: what is read, kept and shared stays as it is.
struct GradeEye: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        Button { withAnimation(.snappy(duration: 0.2)) { model.gradesHidden.toggle() } } label: { Image(systemName: model.gradesHidden ? "eye.slash" : "eye").frame(minWidth: 32, minHeight: 44).contentShape(Rectangle()) }
            .accessibilityLabel(model.gradesHidden ? "Show grades" : "Hide grades").accessibilityIdentifier("grade-eye")
    }
}
/// In the place of a page of grades while they are covered.
struct GradesCovered: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "eye.slash").font(.title).foregroundStyle(look.quiet).accessibilityHidden(true)
            Text("Grades are hidden").font(.headline)
            Button("Show grades") { withAnimation { model.gradesHidden = false } }.buttonStyle(.bordered).tint(look.accent).accessibilityIdentifier("show-grades")
        }.frame(maxWidth: .infinity).padding(.vertical, 36)
    }
}
