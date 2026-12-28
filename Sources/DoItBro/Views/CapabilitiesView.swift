import SwiftUI

/// The "?" overlay — what bro can actually DO (capabilities, not a manual).
/// Layout: 2 rows × 3 compact boxes (icon left of title). Clicking a box
/// expands it to the FULL WIDTH of its row (the other two boxes of that row
/// tuck away) revealing detail + example; clicking again collapses it.
/// Only one card expanded at a time.
struct CapabilitiesView: View {
    var onClose: () -> Void

    @State private var expandedID: UUID?

    private struct Cap: Identifiable {
        let id = UUID()
        let icon: String
        let tint: Color
        let short: String   // collapsed box label
        let title: String   // expanded headline
        let detail: String
        let example: String
    }

    private let capabilities: [Cap] = [
        .init(icon: "doc.text",
              tint: Palette.accentSoft,
              short: "summarize documents",
              title: "summarize any document",
              detail: "PDFs (even scanned or handwritten), TXT, MD, CSV, RTF, EML — in any Indic language.",
              example: "“summarize this invoice” → key points, amounts, due dates, action items"),
        .init(icon: "arrow.left.arrow.right",
              tint: Palette.blueSoft,
              short: "compare files",
              title: "compare multiple files at once",
              detail: "Pick 2+ documents and get one combined verdict, not separate summaries.",
              example: "“compare my two resumes — which is better for DevOps?”"),
        .init(icon: "envelope.fill",
              tint: Palette.accentSoft,
              short: "draft emails",
              title: "draft your emails — you send them",
              detail: "Bro writes the subject and body (replies too — attach the original .eml), you edit every word and press send in Mail or Gmail.",
              example: "“write an email asking for a deadline extension” → a ready draft, opened for you"),
        .init(icon: "arrow.triangle.branch",
              tint: Palette.blueSoft,
              short: "commit & push code",
              title: "commit & push your code",
              detail: "Bro reads the diff, writes a conventional commit, and hands it over — always on the bro-bot branch, never main. One click per git action.",
              example: "“commit and push my changes” → review → commit → push"),
        .init(icon: "list.number",
              tint: Palette.blueSoft,
              short: "break down goals",
              title: "break big vague goals into steps",
              detail: "One messy sentence becomes concrete, doable steps — as many as it truly needs, max 5.",
              example: "“plan the hackathon demo” → a step-by-step checklist"),
        .init(icon: "sparkle",
              tint: Palette.accentSoft,
              short: "do steps for you",
              title: "do the steps for you",
              detail: "Bro reads the files and writes the result; steps run in order, one ✦ at a time.",
              example: "tick, tick, ✦ → a saved summary without opening a single file"),
        .init(icon: "mic.fill",
              tint: Palette.accentSoft,
              short: "voice intake",
              title: "take tasks by voice — 10 Indian languages",
              detail: "Speak, type, or press g g g. You always review before anything is added.",
              example: "speak in Hindi, Marathi, Tamil… → clean task cards"),
        .init(icon: "checkmark.seal",
              tint: Palette.blueSoft,
              short: "your approval",
              title: "nothing happens without your OK",
              detail: "Every ✦ shows what it will do first, then the result. Copy, save, or discard.",
              example: "approval-first, always"),
    ]

    /// Rows of up to 3 boxes (currently 3 + 3 + 2).
    private var rows: [[Cap]] {
        var grouped: [[Cap]] = []
        var index = 0
        while index < capabilities.count {
            let end = min(index + 3, capabilities.count)
            grouped.append(Array(capabilities[index..<end]))
            index = end
        }
        return grouped
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(rows.indices, id: \.self) { r in
                        rowView(rows[r])
                    }
                }
                .padding(.bottom, 2)
            }
            footer
        }
        .padding(16)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            (Text("meet ").foregroundStyle(Palette.text)
             + Text("bro").foregroundStyle(Palette.accentSoft))
                .font(.system(size: 16, weight: .heavy))
            Spacer()
            Text("what he can do ✦")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.faint)
                .padding(.top, 4)
            Spacer()
            Button {
                onClose()
            } label: {
                Text("got it ✦")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.accent))
            }
            .buttonStyle(.plain)
            .help("done")
        }
    }

    // MARK: - Row: 3 boxes, or one expanded card owning the row

    @ViewBuilder
    private func rowView(_ caps: [Cap]) -> some View {
        if let expandedID,
           let cap = caps.first(where: { $0.id == expandedID }) {
            expandedCard(cap)
        } else {
            HStack(spacing: 8) {
                ForEach(caps) { cap in
                    compactBox(cap)
                }
            }
        }
    }

    // MARK: - Compact box (icon left of title)

    private func compactBox(_ cap: Cap) -> some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                expandedID = cap.id
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: cap.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(cap.tint)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Palette.chip))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Palette.edge, lineWidth: 1))
                Text(cap.short)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(cap.title)
    }

    // MARK: - Expanded card (owns the whole row; click again to collapse)

    private func expandedCard(_ cap: Cap) -> some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                expandedID = nil
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: cap.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(cap.tint)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.chip))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .top) {
                        Text(cap.title)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.faint)
                            .padding(.top, 3)
                    }
                    Text(cap.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(cap.example)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.blueSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.edge, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("click to collapse")
    }

    // MARK: - Footer (how-it-fits, one line each)

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            footerLine("calendar", "plan by day — week strip + month picker")
            footerLine("folder", "your outputs are yours — saved to ~/Documents/do-it-bro/<today>/")
            footerLine("chart.bar", "honest progress — streaks + step tracker, no shame counters")
        }
        .padding(.top, 2)
    }

    private func footerLine(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9))
                .foregroundStyle(Palette.faint)
                .frame(width: 12)
            Text(text)
                .font(.system(size: 10))
                .foregroundStyle(Palette.faint)
            Spacer(minLength: 0)
        }
    }
}
