import SwiftUI

/// Stats overlay — real progress numbers from TaskStore, no fluff.
/// One motivational line generated from the actual data.
struct StatsView: View {
    @EnvironmentObject private var store: TaskStore
    var onClose: () -> Void

    private var stats: TaskStore.DayStats { store.stats() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("your stats, bro")
                    .font(.system(size: 15, weight: .heavy))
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

            Text(motivationLine)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.accentSoft)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                statCard(value: "\(stats.doneToday)", label: "done today")
                statCard(value: "\(stats.openToday)", label: "left today")
                statCard(value: "\(stats.totalDone)", label: "all-time done")
            }
            HStack(spacing: 8) {
                statCard(value: "\(stats.currentStreak)🔥", label: "day streak")
                statCard(value: "\(stats.bestStreak)", label: "best streak")
                statCard(value: "\(stats.totalTasks)", label: "total tasks")
            }

            Text("subtask breakdown")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .textCase(.uppercase)
                .foregroundStyle(Palette.faint)
                .padding(.top, 2)
            HStack(spacing: 8) {
                statCard(value: "\(stats.subtasksDoneToday)", label: "steps today")
                statCard(value: "\(stats.subtasksDoneTotal)", label: "steps all-time")
                statCard(value: "\(stats.subtasksOpen)", label: "steps open")
            }

            Spacer()

            Text("streaks count parent tasks only — subtask steps are tracked separately below and never inflate your streak.")
                .font(.system(size: 9))
                .foregroundStyle(Palette.ghost)
        }
        .padding(16)
    }

    private func statCard(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(Palette.text)
            Text(label.uppercased())
                .font(.system(size: 8, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Palette.faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    /// Motivational line from real progress (goal-gradient, no shame).
    private var motivationLine: String {
        switch (stats.doneToday, stats.openToday) {
        case (0, 0):
            return "nothing pending, champ. go touch grass ✦"
        case (0, let open):
            return "\(open) task\(open == 1 ? "" : "s") waiting — one small start is all it takes."
        case (let done, 0):
            return "\(done) done today and the list is clear. you're on fire 🔥"
        case (let done, let open):
            return "\(done) done, \(open) to go — you're \(done * 100 / (done + open))% through today."
        }
    }
}
