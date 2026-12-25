import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: TaskStore

    var onClose: () -> Void

    @State private var apiKey = Keychain.load() ?? ""
    @State private var justSaved = false
    @AppStorage("speechLanguageCode") private var languageCode = "en-IN"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Settings")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Palette.ghost)
                }
                .buttonStyle(.plain)
            }

            Text("Sarvam API key")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textDim)
            HStack(spacing: 8) {
                SecureField("paste your key", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                Button {
                    Keychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                    justSaved = true
                } label: {
                    Text("Save")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accent)
                .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if justSaved {
                Text("Saved to macOS Keychain ✓")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.green)
            }

            Text("Default voice language")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textDim)
            Picker("", selection: $languageCode) {
                ForEach(SpeechLanguage.all) { lang in
                    Text(lang.displayName).tag(lang.code)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("Create a key at indus.sarvam.ai → Key Management.\nThe hackathon gives 1,000 free credits.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.faint)

            Spacer()

            Button {
                store.openFolder()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text("Open notes folder")
                }
                .font(.system(size: 12))
            }
            .buttonStyle(.bordered)

            Text("Your key stays in the Keychain. Audio is sent to Sarvam only while transcribing. Notes stay on this Mac.")
                .font(.system(size: 9))
                .foregroundStyle(Palette.ghost)
        }
        .padding(16)
    }
}
