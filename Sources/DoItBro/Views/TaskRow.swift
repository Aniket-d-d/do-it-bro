import SwiftUI

/// Task card — matches Rough/ui-mockup.html v0.4 + expansion feature:
/// - Collapsed: checkbox · single-line title · "do this first" chip · ✦ run button
/// - Click card → expands: full title/note text, Progress pills,
///   small edit/delete buttons top-right. One card expanded at a time (parent-owned).
struct TaskRow: View {
    @EnvironmentObject private var store: TaskStore
    let task: TaskItem
    var isFirstOpen: Bool = false
    var isExpanded: Bool = false
    var onToggleExpand: () -> Void = {}
    var onCelebrate: () -> Void = {}
    /// ✦ pressed — opens the approval-first run flow (executable tasks only).
    var onRun: () -> Void = {}
    /// ✦ pressed on a SUBTASK — runs that step (executable steps only).
    var onRunSubtask: (Subtask) -> Void = { _ in }

    @State private var hovering = false
    @State private var burstActive = false
    @State private var burst: [Particle] = []
    @State private var editing = false
    @State private var editTitle = ""
    @State private var editNote = ""
    @State private var editingSubtaskID: UUID?
    @State private var editSubtaskTitle = ""
    @State private var showNote = false

    private struct Particle {
        let dx: CGFloat
        let dy: CGFloat
        let color: Color
    }

    var body: some View {
        HStack(alignment: isExpanded ? .top : .center, spacing: 10) {
            checkbox
                .padding(.top, isExpanded ? 2 : 0)

            VStack(alignment: .leading, spacing: 6) {
                if editing {
                    editFields
                } else if isExpanded {
                    expandedContent
                } else {
                    collapsedContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingControls
        }
        .padding(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 12))
        .frame(minHeight: 48)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Palette.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(hovering && task.status != .done
                              ? Palette.blue.opacity(0.05)
                              : Palette.blue.opacity(0.0))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isExpanded ? Palette.blue.opacity(0.5)
                                   : (hovering ? Palette.hover : Palette.stroke),
                        lineWidth: 1)
        )
        .overlay(burstLayer)
        .contentShape(Rectangle())
        .onTapGesture { onToggleExpand() } // buttons below swallow their own taps
        .onHover { hovering = $0 }
        .contextMenu {
            ForEach(TaskStatus.allCases) { status in
                Button {
                    store.setStatus(status, for: task.id)
                } label: {
                    Label(status.label, systemImage: status.icon)
                }
            }
            Divider()
            Button(role: .destructive) {
                store.remove(task.id)
            } label: {
                Label("Delete task", systemImage: "trash")
            }
        }
        .onChange(of: isExpanded) { _, open in
            if !open {
                editing = false // collapse without save = discard edits
                showNote = false
            }
        }
    }

    // MARK: - Collapsed content (single line + chip)

    @ViewBuilder
    private var collapsedContent: some View {
        Text(task.title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(task.status == .done ? Palette.faint : Palette.text)
            .strikethrough(task.status == .done)
            .lineLimit(1)
        subRow
    }

    // MARK: - Expanded content (full text + progress pills)

    @ViewBuilder
    private var expandedContent: some View {
        Text(task.title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(task.status == .done ? Palette.faint : Palette.text)
            .strikethrough(task.status == .done)
            .fixedSize(horizontal: false, vertical: true)
        if !task.note.isEmpty {
            // note hidden behind a small dropdown — click "note" to reveal it
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { showNote.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text("note")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                    Image(systemName: showNote ? "chevron.up" : "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Palette.faint)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.hover, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("dictated details \(showNote ? "(click to hide)" : "(click to show)")")
            if showNote {
                Text(task.note)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        if task.isPending {
            Text("⏳ pending 2+ days")
                .font(.system(size: 8, weight: .heavy))
                .tracking(0.6)
                .textCase(.uppercase)
                .foregroundStyle(Palette.accentSoft)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Palette.accentDeep))
        }
        progressRow
        if !task.subtasks.isEmpty {
            subtaskChecklist
        }
    }

    // MARK: - Subtask checklist (visible only in the expanded card)

    private var subtaskChecklist: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Subtasks")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.faint)
                Text("\(task.subtasks.filter(\.isDone).count)/\(task.subtasks.count)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.blueSoft)
            }
            ForEach(Array(task.subtasks.enumerated()), id: \.element.id) { idx, sub in
                subtaskRow(sub, index: idx)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.chip.opacity(0.4)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.stroke, lineWidth: 1))
    }

    private func subtaskRow(_ sub: Subtask, index: Int) -> some View {
        // a step's ✦ stays locked until every EARLIER step is finished
        let locked = task.subtasks.prefix(index).contains { !$0.isDone }
        return HStack(spacing: 7) {
            // mini checkbox
            Button {
                let wasParentDone = task.status == .done
                store.toggleSubtask(taskID: task.id, subtaskID: sub.id)
                if !wasParentDone,
                   let updated = store.tasks.first(where: { $0.id == task.id }),
                   updated.status == .done {
                    fireBurst()   // last subtask ticked → parent auto-Done → celebrate
                    onCelebrate()
                }
            } label: {
                ZStack {
                    Circle()
                        .strokeBorder(sub.isDone ? Palette.accent : Palette.hover, lineWidth: 1.2)
                        .frame(width: 12, height: 12)
                    if sub.isDone {
                        Circle()
                            .fill(Palette.accent)
                            .frame(width: 12, height: 12)
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .heavy))
                            .foregroundStyle(Palette.onAccent)
                    }
                }
                .frame(width: 16, height: 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if editingSubtaskID == sub.id {
                TextField("Step", text: $editSubtaskTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.text)
                    .onSubmit {
                        store.updateSubtask(taskID: task.id, subtaskID: sub.id, title: editSubtaskTitle)
                        editingSubtaskID = nil
                    }
            } else {
                Text(sub.title)
                    .font(.system(size: 11))
                    .foregroundStyle(sub.isDone ? Palette.faint : Palette.textDim)
                    .strikethrough(sub.isDone)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            // ✦ run-this-step (executable steps only; locked until earlier steps done)
            if sub.executable {
                Button {
                    onRunSubtask(sub)
                } label: {
                    Image(systemName: "sparkle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(locked ? Palette.ghost : Palette.accentSoft)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6)
                            .fill(locked ? Palette.chip.opacity(0.5) : Palette.accentDeep))
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .stroke(locked ? Palette.chip.opacity(0.5) : Palette.accentDeep, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(locked)
                .opacity(locked ? 0.6 : 1)
                .help(locked ? "finish the earlier steps first"
                             : "bro's got this step ✦")
            }

            // per-subtask edit + delete
            HStack(spacing: 3) {
                smallButton(icon: editingSubtaskID == sub.id ? "checkmark" : "pencil",
                            tint: Palette.textDim,
                            help: editingSubtaskID == sub.id ? "Save step" : "Edit step") {
                    if editingSubtaskID == sub.id {
                        store.updateSubtask(taskID: task.id, subtaskID: sub.id, title: editSubtaskTitle)
                        editingSubtaskID = nil
                    } else {
                        editSubtaskTitle = sub.title
                        editingSubtaskID = sub.id
                    }
                }
                smallButton(icon: "trash",
                            tint: Palette.accentSoft,
                            help: "Delete step") {
                    if editingSubtaskID == sub.id { editingSubtaskID = nil }
                    store.removeSubtask(taskID: task.id, subtaskID: sub.id)
                }
            }
            .opacity(hovering || editingSubtaskID == sub.id ? 1 : 0)
        }
    }

    private var progressRow: some View {
        HStack(spacing: 6) {
            Text("Progress")
                .font(.system(size: 9, weight: .bold))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Palette.faint)
            Menu {
                ForEach([TaskStatus.notStarted, .inProgress, .done]) { s in
                    Button {
                        store.setStatus(s, for: task.id)
                    } label: {
                        Label(s.label, systemImage: s.icon)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(task.status.label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(pillFg(task.status))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Palette.faint)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(pillBg(task.status)))
                .overlay(Capsule().stroke(pillBg(task.status), lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private func pillBg(_ s: TaskStatus) -> Color {
        switch s {
        case .notStarted: return Palette.hover
        case .inProgress: return Palette.blueDeep
        case .done: return Palette.accentDeep
        }
    }

    private func pillFg(_ s: TaskStatus) -> Color {
        switch s {
        case .notStarted: return Palette.text
        case .inProgress: return Palette.blueSoft
        case .done: return Palette.accentSoft
        }
    }

    // MARK: - Inline edit fields

    private var editFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Task title", text: $editTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.text)
            TextEditor(text: $editNote)
                .scrollContentBackground(.hidden)
                .font(.system(size: 11))
                .foregroundStyle(Palette.textDim)
                .frame(minHeight: 36, maxHeight: 80)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 8).fill(Palette.chip))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            Text("editing — press ✓ to save, click outside the card to discard")
                .font(.system(size: 9))
                .foregroundStyle(Palette.ghost)
        }
    }

    private func saveEdits() {
        store.update(title: editTitle, note: editNote, for: task.id)
        editing = false
    }

    // MARK: - Checkbox (click to toggle completed)

    private var checkbox: some View {
        Button {
            let wasDone = task.status == .done
            store.toggleDone(for: task.id)
            if !wasDone {
                fireBurst()
                onCelebrate()
            }
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(ringColor, lineWidth: 1.5)
                    .frame(width: 16, height: 16)
                if task.status == .inProgress {
                    Circle()
                        .fill(Palette.blue)
                        .frame(width: 8, height: 8)
                }
                if task.status == .done {
                    Circle()
                        .fill(Palette.accent)
                        .frame(width: 16, height: 16)
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Palette.onAccent)
                }
            }
            .frame(width: 20, height: 20) // roomier tap target
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var ringColor: Color {
        switch task.status {
        case .notStarted: return hovering ? Palette.blueSoft : Palette.hover
        case .inProgress: return Palette.blue
        case .done: return Palette.accent
        }
    }

    // MARK: - Chips under the title (collapsed)

    private var subtaskBadge: some View {
        Text("✓ \(task.subtasks.filter(\.isDone).count)/\(task.subtasks.count)")
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(Palette.blueSoft)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(Palette.blueDeep))
    }

    @ViewBuilder
    private var subRow: some View {
        HStack(spacing: 6) {
            if !task.note.isEmpty {
                Text(task.note)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.faint)
                    .lineLimit(1)
            } else if task.status != .done, isFirstOpen {
                Text("do this first")
                    .font(.system(size: 8, weight: .heavy))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Palette.accentDeep))
            } else if task.isPending {
                Text("⏳ pending")
                    .font(.system(size: 8, weight: .heavy))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Palette.accentDeep))
            }
            if !task.subtasks.isEmpty {
                subtaskBadge
            }
        }
    }

    // MARK: - Trailing controls: ✦ run button + expanded edit/delete

    @ViewBuilder
    private var trailingControls: some View {
        if isExpanded {
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 4) {
                    smallButton(icon: editing ? "checkmark" : "pencil",
                                tint: Palette.textDim,
                                help: editing ? "Save changes" : "Edit task") {
                        if editing {
                            saveEdits()
                        } else {
                            editTitle = task.title
                            editNote = task.note
                            editing = true
                        }
                    }
                    smallButton(icon: "trash",
                                tint: Palette.accentSoft,
                                help: "Delete task") {
                        store.remove(task.id)
                    }
                }
                Spacer(minLength: 0)
                if task.executable && task.status != .done {
                    runButton
                }
            }
        } else {
            if task.executable && task.status != .done {
                runButton
            }
        }
    }

    private func smallButton(icon: String, tint: Color, help: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(Palette.chip))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.edge, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - ✦ "bro's got this" run button (executable tasks only)

    /// When the task has AI-doable STEPS, the parent's sparkle just opens the
    /// card — the actual sparkles live on those steps.
    private var hasExecutableSteps: Bool {
        !task.subtasks.isEmpty && task.subtasks.contains { $0.executable }
    }

    private var runButton: some View {
        Button {
            if hasExecutableSteps {
                onToggleExpand() // reveal the per-step sparkles
            } else {
                onRun() // no steps — run the whole task
            }
        } label: {
            Image(systemName: "sparkle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(hovering ? Palette.onAccent : Palette.accentSoft)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(hovering ? Palette.accent : Palette.accentDeep)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(hovering ? Palette.accent : Palette.accentDeep, lineWidth: 1)
                )
                .shadow(color: hovering ? Palette.accent.opacity(0.35) : .clear,
                        radius: 10, y: 0)
        }
        .buttonStyle(.plain)
        .help(hasExecutableSteps
              ? "open to see which steps bro can do ✦"
              : "bro's got this ✦ — shows what it'll do, then does it")
        .modifier(Twinkle(disabled: false))
    }

    /// Idle twinkle so the button feels alive and invites a click.
    private struct Twinkle: ViewModifier {
        let disabled: Bool
        @State private var on = false
        func body(content: Content) -> some View {
            content
                .scaleEffect(on ? 1.1 : 0.9)
                .opacity(on ? 1 : 0.55)
                .animation(disabled ? nil : .easeInOut(duration: 1.3).repeatForever(autoreverses: true),
                           value: on)
                .onAppear { on = true }
        }
    }

    // MARK: - Sparkle burst on completion

    private var burstLayer: some View {
        ZStack {
            ForEach(Array(burst.enumerated()), id: \.offset) { _, p in
                Text("✦")
                    .font(.system(size: 11))
                    .foregroundStyle(p.color)
                    .offset(x: burstActive ? p.dx : 0, y: burstActive ? p.dy : 0)
                    .opacity(burstActive ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.75), value: burstActive)
    }

    private func fireBurst() {
        var particles: [Particle] = []
        for _ in 0..<8 {
            particles.append(Particle(
                dx: .random(in: -26...26),
                dy: .random(in: (-48)...(-8)),
                color: Bool.random() ? Palette.accentSoft : Palette.blueSoft
            ))
        }
        burst = particles
        burstActive = false
        withAnimation(.easeOut(duration: 0.75)) { burstActive = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            burst = []
            burstActive = false
        }
    }
}
