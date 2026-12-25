import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: TaskStore

    @State private var showVoice = false
    @State private var showSettings = false
    @State private var newTask = ""

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Rectangle().fill(Palette.stroke).frame(height: 1)
                if showVoice {
                    VoiceView {
                        withAnimation(.easeInOut(duration: 0.18)) { showVoice = false }
                    }
                } else if showSettings {
                    SettingsView {
                        withAnimation(.easeInOut(duration: 0.18)) { showSettings = false }
                    }
                } else {
                    mainContent
                }
            }
        }
        .frame(width: 360, height: 540)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Mascot(size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("do-it-bro")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Text("your daily wingman")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.faint)
            }
            Spacer()
            let openCount = store.tasks.filter { $0.status != .done }.count
            Text("\(openCount) left")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(openCount == 0 ? Palette.green : Palette.textDim)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Palette.chip))
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showSettings.toggle()
                    showVoice = false
                }
            } label: {
                Image(systemName: showSettings ? "xmark" : "gearshape.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textDim)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Main content

    private var mainContent: some View {
        VStack(spacing: 0) {
            micBar
            ScrollView {
                VStack(spacing: 8) { sections }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }
            addBar
            footer
        }
    }

    private var micBar: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { showVoice = true }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 15, weight: .semibold))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Speak your tasks")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Hindi · English · Marathi +7 more")
                        .font(.system(size: 10))
                        .opacity(0.75)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Palette.accent))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.top, 12)
    }

    @ViewBuilder
    private var sections: some View {
        if store.tasks.isEmpty {
            emptyState
        } else {
            let today = store.tasks
                .filter { Calendar.current.isDateInToday($0.createdAt) }
                .sorted(by: Self.order)
            let earlier = store.tasks
                .filter { !Calendar.current.isDateInToday($0.createdAt) }
                .sorted(by: Self.order)
            if !today.isEmpty {
                sectionHeader("Today", count: today.count)
                ForEach(today) { TaskRow(task: $0) }
            }
            if !earlier.isEmpty {
                sectionHeader("Earlier", count: earlier.count)
                ForEach(earlier) { TaskRow(task: $0) }
            }
        }
    }

    /// Unfinished first, then done; newest first within each group.
    private static func order(_ a: TaskItem, _ b: TaskItem) -> Bool {
        if (a.status == .done) != (b.status == .done) { return b.status == .done }
        return a.createdAt > b.createdAt
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Palette.faint)
            Spacer()
            Text("\(count)")
                .font(.system(size: 10))
                .foregroundStyle(Palette.faint)
        }
        .padding(.top, 4)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Mascot(size: 84)
            Text("Dump your brain, bro 🐂")
                .font(.system(size: 15, weight: .semibold))
            Text("Tap the mic and just talk.\nI'll write it all down.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textDim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var addBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .foregroundStyle(Palette.accent)
            TextField("Type a task, bro…", text: $newTask)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .onSubmit(addTyped)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke))
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private var footer: some View {
        Text("notes → ~/Documents/do-it-bro")
            .font(.system(size: 9))
            .foregroundStyle(Palette.ghost)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
    }

    private func addTyped() {
        let title = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        store.add(title: title, source: .typed)
        newTask = ""
    }
}
