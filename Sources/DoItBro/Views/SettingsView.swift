import SwiftUI

/// Settings — restyled to the mockup v0.4 design language:
/// card sections, edge strokes, orange capsule CTA, chip-style pickers.
struct SettingsView: View {
    @EnvironmentObject private var store: TaskStore

    var onClose: () -> Void

    @State private var apiKey = Keychain.load() ?? ""
    @State private var justSaved = false
    @AppStorage("speechLanguageCode") private var languageCode = "en-IN"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            apiKeyCard

            languageCard

            Spacer()

            folderButton

            Text("your key lives in the macOS Keychain · audio goes to Sarvam only while transcribing · notes stay on this Mac ✦")
                .font(.system(size: 9))
                .foregroundStyle(Palette.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            (Text("set it ").foregroundStyle(Palette.text)
             + Text("up").foregroundStyle(Palette.accentSoft))
                .font(.system(size: 16, weight: .heavy))
            Spacer()
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("close")
        }
    }

    // MARK: - API key card

    private var apiKeyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SARVAM API KEY")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Palette.faint)

            HStack(spacing: 8) {
                SecureField("paste your key", text: $apiKey)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))

                Button {
                    Keychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                    justSaved = true
                } label: {
                    Text("save")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(keyNotEmpty ? Palette.onAccent : Palette.faint)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(keyNotEmpty ? Palette.accent : Palette.chip))
                }
                .buttonStyle(.plain)
                .disabled(!keyNotEmpty)
            }

            if justSaved {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 9))
                    Text("saved to the Keychain ✓")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Palette.blueSoft)
            }

            Text("create a key at indus.sarvam.ai → Key Management · the hackathon gives 1,000 free credits")
                .font(.system(size: 10))
                .foregroundStyle(Palette.faint)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    private var keyNotEmpty: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Voice language card

    private var languageCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("DEFAULT VOICE LANGUAGE")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Palette.faint)

            Menu {
                ForEach(SpeechLanguage.all) { lang in
                    Button {
                        languageCode = lang.code
                    } label: {
                        if lang.code == languageCode {
                            Label(lang.displayName, systemImage: "checkmark")
                        } else {
                            Text(lang.displayName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "globe")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.blueSoft)
                    Text(SpeechLanguage.by(code: languageCode).displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Palette.faint)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(maxWidth: .infinity)

            Text("10 languages · hindi, english & marathi always in the list")
                .font(.system(size: 10))
                .foregroundStyle(Palette.faint)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    // MARK: - Notes folder

    private var folderButton: some View {
        Button {
            store.openFolder()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.accentSoft)
                Text("open notes folder")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.edge, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("your daily notes live in ~/Documents/do-it-bro")
    }
}
