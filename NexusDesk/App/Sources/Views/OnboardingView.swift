import SwiftUI
import NexusCore
import NexusArt

/// The first thing a student sees, the same choices as on the phone, Windows and Android, over the pictures their courses will wear.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    private static let art = ["hanami", "lily-pond", "meadow", "cloud-sea", "ringed-giant", "cathedral-wood"]
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                NexusMark(size: 52).padding(.bottom, 18)
                Text("Welcome to Nexus").font(TypeFaces.font("display", size: 32, weight: 700) ?? .system(size: 32, weight: .bold))
                Text("All your school stuff in one place, and it looks the way you want.").font(.system(size: 14.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                Spacer(minLength: 22)
                VStack(spacing: 10) {
                    way("Sign in to Schoology", "Nexus reads your courses, work and grades right here on your Mac.", "graduationcap", main: true) { finish(.dashboard); model.school.isSigningIn = true }
                    way("I have Nexus on another device", "Your iPhone, another computer or an Android phone.", "laptopcomputer.and.iphone") { settings(.devices) }
                    way("I use Nexus in Chrome", "Desk takes what the extension already knows.", "globe") { settings(.browser) }
                }
                Spacer(minLength: 18)
                Button("Skip this and look around") { finish(.dashboard) }.buttonStyle(.link).font(.system(size: 13))
                Text("Your Schoology password only ever goes to your school’s own page.").font(.system(size: 11.5)).foregroundStyle(.secondary).padding(.top, 10)
            }.padding(34).frame(width: 430, alignment: .leading)
            VStack(spacing: 10) { ForEach(0..<3, id: \.self) { r in HStack(spacing: 10) { ForEach(0..<2, id: \.self) { c in if let a = ArtLibrary.find(ArtItem.id(Self.art[r * 2 + c])) { ArtPicture(a, plays: true).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) } } } } }
                .padding(.vertical, 14).padding(.trailing, 14).frame(width: 340)
        }.frame(height: 560).interactiveDismissDisabled()
    }
    private func way(_ title: String, _ words: String, _ icon: String, main: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 13) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: 26); VStack(alignment: .leading, spacing: 2) { Text(title).font(.system(size: 14, weight: .semibold)); Text(words).font(.system(size: 12)).opacity(0.75).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0) }
                .multilineTextAlignment(.leading).padding(.horizontal, 15).padding(.vertical, 12).foregroundStyle(main ? Color.white : .primary)
                .background(main ? AnyShapeStyle(Color(hex: "#5550d6")) : AnyShapeStyle(.quaternary.opacity(0.6)), in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func finish(_ s: Section) { model.section = s; model.edit { $0.preferences.onboardingDone = true } }
    private func settings(_ t: SettingsView.Tab) { UserDefaults.standard.set(t.rawValue, forKey: "settingsTab"); finish(.dashboard); openSettings() }
}
