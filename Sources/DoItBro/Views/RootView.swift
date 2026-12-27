import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject private var store: TaskStore

    private enum Overlay { case none, voice, settings, stats, capabilities }
    @State private var overlay: Overlay = .none

    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var showMonthPicker = false
    @State private var monthCursor = Date()
    @State private var newTask = ""

    // bull head-bob celebration
    @State private var bobAngle: Double = 0

    // only one task card expanded at a time
    @State private var expandedTaskID: UUID?

    // ✦ run flow (approval-first execution overlay)
    private struct RunTarget: Equatable {
        let taskID: UUID
        let subtaskID: UUID?   // nil = run the whole task
    }
    @State private var runTarget: RunTarget?

    // in-window "ggg" hotkey → start speaking
    @State private var gTaps: [Date] = []
    @State private var keyMonitor: Any?

    private let cal = Calendar.current

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            switch overlay {
            case .none: main
            case .voice: VoiceView { withAnimation(.easeInOut(duration: 0.18)) { overlay = .none } }
            case .settings: SettingsView { withAnimation(.easeInOut(duration: 0.18)) { overlay = .none } }
            case .stats: StatsView { withAnimation(.easeInOut(duration: 0.18)) { overlay = .none } }
            case .capabilities: CapabilitiesView { withAnimation(.easeInOut(duration: 0.18)) { overlay = .none } }
            }
        }
        .fontDesign(.rounded)
        .frame(width: 400, height: 620)
        .background(depthBackground)
        .overlay(depthBorder)
        .overlay {
            if let target = runTarget,
               let runTask = store.task(with: target.taskID) {
                RunView(task: runTask,
                        subtask: target.subtaskID.flatMap { id in
                            runTask.subtasks.first { $0.id == id }
                        },
                        onClose: { withAnimation(.easeInOut(duration: 0.18)) { runTarget = nil } },
                        onCelebrate: bullBob)
                    .transition(.opacity)
                    .zIndex(20)
            }
        }
        .onAppear {
            store.intakeDay = selectedDate
            monthCursor = selectedDate
            installHotkeyMonitor()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            // Never auto-focus the text field when the popover opens:
            // no blinking caret, and "ggg" reaches the hotkey monitor.
            // Clicking the field still focuses it for normal typing.
            DispatchQueue.main.async {
                if !(NSApp.keyWindow?.firstResponder is NSTextView) {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                }
            }
        }
        .onDisappear { if let m = keyMonitor { NSEvent.removeMonitor(m) } }
        .onChange(of: selectedDate) { _, newDay in
            store.intakeDay = newDay
            expandedTaskID = nil // different day, different cards
        }
    }

    // MARK: - Depth: ambient glows + tinted gradient border (mockup v0.4)

    private var depthBackground: some View {
        DepthBackground()
    }

    private var depthBorder: some View {
        RoundedRectangle(cornerRadius: 14)
            .strokeBorder(
                LinearGradient(colors: [Palette.blue.opacity(0.28),
                                        Palette.edge.opacity(0.35),
                                        Palette.accent.opacity(0.28)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
    }

    // MARK: - Main layout

    private var main: some View {
        VStack(spacing: 0) {
            header
            weekStrip
            sectionHead
            taskList
            bottomBar
        }
        .overlay {
            if showMonthPicker { monthPickerDimmer }
        }
        .overlay(alignment: .topTrailing) {
            if showMonthPicker { monthPicker.offset(x: -12, y: 88) }
        }
    }

    // MARK: - Header: bull + title + stats + gear

    private var header: some View {
        HStack(spacing: 6) {
            Mascot(size: 42)
                .rotationEffect(.degrees(bobAngle), anchor: .bottom)
            (Text("do-it-").foregroundStyle(Palette.text)
             + Text("bro").foregroundStyle(Palette.accentSoft))
                .font(.system(size: 16, weight: .heavy))
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { overlay = .stats }
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textDim)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("your stats")
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { overlay = .settings }
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textDim)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("settings")
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { overlay = .capabilities }
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textDim)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("what bro can do")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    /// Bull head-bob — fires on every completed task.
    private func bullBob() {
        withAnimation(.spring(response: 0.18, dampingFraction: 0.55)) { bobAngle = -14 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { bobAngle = 9 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { bobAngle = 0 }
        }
    }

    // MARK: - Week strip + calendar button

    private var weekDays: [Date] {
        // Monday-first week containing the selected date (matches the mockup)
        let dow = cal.component(.weekday, from: selectedDate) // 1 = Sun … 7 = Sat
        let sinceMonday = (dow + 5) % 7
        let monday = cal.date(byAdding: .day, value: -sinceMonday,
                              to: cal.startOfDay(for: selectedDate)) ?? selectedDate
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    private var weekStrip: some View {
        HStack(spacing: 4) {
            ForEach(weekDays, id: \.self) { d in dayCell(d) }
            calendarButton
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func dayCell(_ d: Date) -> some View {
        let isSelected = cal.isDate(d, inSameDayAs: selectedDate)
        let isToday = cal.isDateInToday(d)
        let hasTasks = !store.tasks(on: d).isEmpty
        return VStack(spacing: 3) {
            Text(weekdayLetter(d))
                .font(.system(size: 9, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(isSelected ? Palette.blueSoft : Palette.faint)
            Text("\(cal.component(.day, from: d))")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isSelected ? Palette.text : Palette.textDim)
            Circle()
                .fill(isToday && hasTasks ? Palette.accent : Palette.accent.opacity(0))
                .frame(width: 3, height: 3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? Palette.blueDeep : Palette.blue.opacity(0)))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Palette.blue : Palette.blue.opacity(0), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedDate = cal.startOfDay(for: d)
            showMonthPicker = false
        }
    }

    private func weekdayLetter(_ d: Date) -> String {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let idx = cal.component(.weekday, from: d) - 1
        return symbols[idx].prefix(1).uppercased()
    }

    private var calendarButton: some View {
        Button {
            monthCursor = selectedDate
            withAnimation(.easeInOut(duration: 0.15)) { showMonthPicker.toggle() }
        } label: {
            Image(systemName: "calendar")
                .font(.system(size: 12))
                .foregroundStyle(showMonthPicker ? Palette.blueSoft : Palette.textDim)
                .frame(width: 30, height: 42)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(showMonthPicker ? Palette.blue : Palette.edge, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help("pick a date")
    }

    // MARK: - Month picker popup

    private var monthPickerDimmer: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { showMonthPicker = false }
    }

    private var monthPicker: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "chevron.left")
                    .frame(width: 22, height: 22)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.edge, lineWidth: 1))
                    .contentShape(Rectangle())
                    .onTapGesture { shiftMonth(-1) }
                Spacer()
                Text(monthCursor.formatted(.dateTime.month().year()))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .frame(width: 22, height: 22)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.edge, lineWidth: 1))
                    .contentShape(Rectangle())
                    .onTapGesture { shiftMonth(1) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"], id: \.self) { letter in
                    Text(letter)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.faint)
                        .frame(height: 16)
                }
                let first = cal.date(from: cal.dateComponents([.year, .month], from: monthCursor)) ?? monthCursor
                let offset = (cal.component(.weekday, from: first) + 5) % 7 // Monday-first
                ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 22) }
                let days = cal.range(of: .day, in: .month, for: monthCursor)?.count ?? 30
                ForEach(1...days, id: \.self) { n in
                    if let d = cal.date(byAdding: .day, value: n - 1, to: first) {
                        monthDayCell(d, n)
                    }
                }
            }
        }
        .padding(10)
        .frame(width: 232)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.edge, lineWidth: 1))
        .shadow(color: .black.opacity(0.55), radius: 16, y: 6)
        .zIndex(10)
    }

    private func monthDayCell(_ d: Date, _ n: Int) -> some View {
        let isToday = cal.isDateInToday(d)
        let isSelected = cal.isDate(d, inSameDayAs: selectedDate)
        return Text("\(n)")
            .font(.system(size: 11, weight: isToday ? .heavy : .regular))
            .foregroundStyle(isSelected ? Palette.text : (isToday ? Palette.accentSoft : Palette.textDim))
            .frame(height: 22)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Palette.blueDeep : Palette.blue.opacity(0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? Palette.blue : Palette.blue.opacity(0), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                selectedDate = cal.startOfDay(for: d)
                showMonthPicker = false
            }
    }

    private func shiftMonth(_ delta: Int) {
        monthCursor = cal.date(byAdding: .month, value: delta, to: monthCursor) ?? monthCursor
    }

    // MARK: - Section head

    private var dayLabel: String {
        if cal.isDateInToday(selectedDate) { return "today's hits" }
        if cal.isDateInYesterday(selectedDate) { return "yesterday's hits" }
        if cal.isDateInTomorrow(selectedDate) { return "tomorrow's hits" }
        return selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private var dayTasks: [TaskItem] { store.tasks(on: selectedDate) }
    private var openCount: Int { dayTasks.filter { $0.status != .done }.count }
    private var firstOpenID: UUID? { dayTasks.first { $0.status != .done }?.id }

    private var sectionHead: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(dayLabel)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Palette.text)
            Text(openCount == 0 ? "all done, champ ✦" : "\(openCount) left")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.faint)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Task list

    private var taskList: some View {
        ScrollView {
            VStack(spacing: 8) {
                if dayTasks.isEmpty {
                    emptyState
                } else {
                    ForEach(dayTasks) { task in
                        TaskRow(task: task,
                                isFirstOpen: task.id == firstOpenID,
                                isExpanded: expandedTaskID == task.id,
                                onToggleExpand: {
                                    expandedTaskID = (expandedTaskID == task.id) ? nil : task.id
                                },
                                onCelebrate: bullBob,
                                onRun: {
                                    expandedTaskID = nil
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        runTarget = RunTarget(taskID: task.id, subtaskID: nil)
                                    }
                                },
                                onRunSubtask: { sub in
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        runTarget = RunTarget(taskID: task.id, subtaskID: sub.id)
                                    }
                                })
                    }
                    if openCount == 0 { cheer }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Mascot(size: 72)
            Text("Dump your brain, bro ✦")
                .font(.system(size: 15, weight: .heavy))
            Text("Type below or tap the mic and just talk.\nNew tasks land on \(selectedDate.formatted(.dateTime.month(.abbreviated).day())).")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textDim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }

    private var cheer: some View {
        VStack(spacing: 8) {
            Mascot(size: 56)
            Text("nothing pending, champ.")
                .font(.system(size: 13, weight: .heavy))
            Text("go touch grass ✦")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textDim)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    // MARK: - Bottom bar: input + ggg chip + mic

    private var bottomBar: some View {
        HStack(spacing: 8) {
            TextField("what's bugging you, bro?", text: $newTask)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Palette.text)
                .onSubmit(addTyped)
            Text("Press: 'ggg'")
                .font(.system(size: 10))
                .foregroundStyle(Palette.textDim)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.hover, lineWidth: 1))
                .help("press g g g to start speaking")
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { overlay = .voice }
            } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Palette.accent))
            }
            .buttonStyle(.plain)
            .help("speak your tasks")
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(Palette.edge, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(Palette.deep)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.stroke).frame(height: 1)
        }
    }

    private func addTyped() {
        let title = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        store.add(title: title, source: .typed)
        newTask = ""
        // Typed tasks bypass the extraction prompt — classify silently right
        // after adding so the ✦ sparkle appears on executable ones. Never
        // blocks the UI; on failure the task simply stays non-executable.
        guard let added = store.tasks.last, added.source == .typed, added.title == title else { return }
        let id = added.id
        Task {
            let (exe, kind) = await TaskParser.classifyTyped(title: title)
            store.setExecutable(exe, kind: kind, for: id)
        }
    }

    // MARK: - "ggg" hotkey (in-app window only, no third-party code)

    /// Local NSEvent monitor: fires only while our window is key (i.e. inside
    /// the app). Three "g" taps within 0.9s open the voice flow — unless the
    /// user is typing in a text field, so "ggg" in a task title never triggers.
    private func installHotkeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let chars = event.characters, !chars.isEmpty else { return event }
            let isTyping = NSApp.keyWindow?.firstResponder is NSTextView
            guard !isTyping, chars.lowercased() == "g" else {
                gTaps.removeAll()
                return event
            }
            let now = Date()
            gTaps = gTaps.filter { now.timeIntervalSince($0) < 0.9 }
            gTaps.append(now)
            if gTaps.count >= 3 {
                gTaps.removeAll()
                withAnimation(.easeInOut(duration: 0.18)) { overlay = .voice }
                return nil // swallow the third g
            }
            return event
        }
    }
}
