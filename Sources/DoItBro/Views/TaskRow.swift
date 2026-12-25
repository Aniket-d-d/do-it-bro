import SwiftUI

struct TaskRow: View {
    @EnvironmentObject private var store: TaskStore
    let task: TaskItem

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                statusMenu
                if task.isPending { pendingBadge }
                Spacer()
                sourceBadge
                if hovering {
                    Button {
                        store.remove(task.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.danger.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(task.title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(task.status == .done ? Palette.textDim : .white)
                .strikethrough(task.status == .done)
            if !task.note.isEmpty {
                Text(task.note)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.faint)
                    .lineLimit(2)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke))
        .onHover { hovering = $0 }
    }

    // MARK: - Status menu

    private var statusMenu: some View {
        Menu {
            ForEach(TaskStatus.allCases) { status in
                Button {
                    store.setStatus(status, for: task.id)
                } label: {
                    Label(status.label, systemImage: status.icon)
                }
            }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(color(for: task.status))
                    .frame(width: 8, height: 8)
                Text(task.status.label)
                    .font(.system(size: 11, weight: .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8))
            }
            .foregroundStyle(Palette.textDim)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Palette.chip))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func color(for status: TaskStatus) -> Color {
        switch status {
        case .notStarted: return Palette.faint
        case .inProgress: return Palette.blue
        case .done: return Palette.green
        }
    }

    // MARK: - Badges

    private var pendingBadge: some View {
        Text("⏳ pending")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Palette.pending)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Palette.pending.opacity(0.15)))
    }

    private var sourceBadge: some View {
        Image(systemName: task.source == .voice ? "mic.fill" : "keyboard")
            .font(.system(size: 9))
            .foregroundStyle(Palette.ghost)
    }
}
