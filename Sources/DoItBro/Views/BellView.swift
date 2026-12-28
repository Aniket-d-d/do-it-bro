import SwiftUI

/// Bell overlay — every open task (not Done), one sequential list ordered by
/// date (the task's day: dueDate, falling back to createdAt). Sortable
/// ascending / descending; tapping a row jumps to that task's day in the
/// main view with its card expanded.
struct BellView: View {
    @EnvironmentObject private var store: TaskStore
    var onClose: () -> Void
    var onJump: (TaskItem) -> Void

    @State private var newestFirst = false

    private let cal = Calendar.current

    /// Open tasks (option a: everything not Done), sorted by day.
    private var pending: [TaskItem] {
        store.tasks
            .filter { $0.status != .done }
            .sorted { a, b in
                if a.day == b.day {
                    return newestFirst ? a.createdAt > b.createdAt : a.createdAt < b.createdAt
                }
                return newestFirst ? a.day > b.day : a.day < b.day
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("pending, bro")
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

            if pending.isEmpty {
                emptyState
            } else {
                sortRow
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(pending) { task in
                            row(task)
                        }
                    }
                }
            }
        }
        .padding(16)
    }

    // MARK: - Sort toggle (ascending / descending by date)

    private var sortRow: some View {
        HStack(spacing: 6) {
            sortChip("soonest first", icon: "arrow.up", active: !newestFirst) { newestFirst = false }
            sortChip("latest first", icon: "arrow.down", active: newestFirst) { newestFirst = true }
            Spacer()
            Text("\(pending.count) open")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.faint)
        }
    }

    private func sortChip(_ label: String, icon: String, active: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                Text(label)
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(active ? Palette.text : Palette.textDim)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8).fill(active ? Palette.blue : Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(active ? Palette.blue : Palette.edge, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - One pending task row

    private func row(_ task: TaskItem) -> some View {
        let overdue = task.day < cal.startOfDay(for: Date())
        return Button { onJump(task) } label: {
            HStack(spacing: 10) {
                Text(dayLabel(task.day))
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(overdue ? Palette.accentSoft : Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 66, alignment: .leading)
                Image(systemName: task.status.icon)
                    .font(.system(size: 12))
                    .foregroundStyle(task.status == .inProgress ? Palette.blueSoft : Palette.textDim)
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !task.subtasks.isEmpty {
                        let done = task.subtasks.filter { $0.isDone }.count
                        Text("✓ \(done)/\(task.subtasks.count) steps")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(done == task.subtasks.count ? Palette.accentSoft : Palette.blueSoft)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.right.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.ghost)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Short date chip: today / tomorrow / yesterday, else "tue, jan 7"
    /// (year added when the task lives in another year).
    private func dayLabel(_ d: Date) -> String {
        if cal.isDateInToday(d) { return "today" }
        if cal.isDateInTomorrow(d) { return "tomorrow" }
        if cal.isDateInYesterday(d) { return "yesterday" }
        if cal.component(.year, from: d) == cal.component(.year, from: Date()) {
            return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        return d.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell.slash")
                .font(.system(size: 26))
                .foregroundStyle(Palette.faint)
            Text("nothing pending, champ ✦")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.textDim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
