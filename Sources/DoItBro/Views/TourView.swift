import SwiftUI

/// One stop of the guided tour. Anchored steps spotlight a real UI element
/// (reported via tourAnchor); welcome is a center card. The final stop
/// (.capabilities) isn't rendered here — RootView swaps in the capabilities
/// grid itself as the last page of the tour.
enum TourStep: Int, CaseIterable, Hashable {
    case welcome, header, bell, weekStrip, taskCards, bottomBar, capabilities

    var title: String {
        switch self {
        case .welcome: return "meet do-it-bro ✦"
        case .header: return "your bull, always up there"
        case .bell: return "nothing slips"
        case .weekStrip: return "plan by day"
        case .taskCards: return "tasks, your way"
        case .bottomBar: return "talk or type"
        case .capabilities: return "everything bro can do ✦"
        }
    }

    var message: String {
        switch self {
        case .welcome:
            return "dump your brain — type it, say it, or press g g g. bro turns it into tasks and does the ones he can."
        case .header:
            return "stats, settings — and this tour, any time you want it again."
        case .bell:
            return "everything you haven't finished, one list, sorted by date."
        case .weekStrip:
            return "pick any day to plan it — and every day gets its own folder on your Mac for files."
        case .taskCards:
            return "click a card to expand and edit it, tick to finish, and big goals come with small steps."
        case .bottomBar:
            return "type in the box, press g g g, or dictate in English + 10 Indian languages."
        case .capabilities:
            return "the ✦ on your cards is bro's agent — documents, git, email. this last page shows it all:"
        }
    }
}

/// Collects the on-screen frames of the views the tour spotlights.
struct TourFrameKey: PreferenceKey {
    static var defaultValue: [TourStep: CGRect] { [:] }
    static func reduce(value: inout [TourStep: CGRect], nextValue: () -> [TourStep: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Marks a view as a tour spotlight target — reports its frame in the
    /// "tourSpace" coordinate space.
    func tourAnchor(_ step: TourStep) -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(key: TourFrameKey.self,
                                       value: [step: geo.frame(in: .named("tourSpace"))])
            }
        )
    }
}

/// The guided tour overlay: dims everything except the spotlighted element
/// and floats a callout card next to it. The capabilities grid is the final
/// stop, rendered by RootView after the bottom-bar step.
struct TourView: View {
    let step: TourStep
    let frames: [TourStep: CGRect]
    var onNext: () -> Void
    var onBack: () -> Void
    var onSkip: () -> Void

    var body: some View {
        GeometryReader { geo in
            if let hole = spotlightFrame(in: geo.size) {
                ZStack {
                    dim(except: hole, size: geo.size)
                    spotlightRing(around: hole)
                    tapBlocker(size: geo.size)
                    callout(hole: hole, size: geo.size)
                }
            } else {
                ZStack {
                    Color.black.opacity(0.55)
                    tapBlocker(size: geo.size)
                    centerCard(size: geo.size)
                }
            }
        }
        .transition(.opacity)
    }

    // MARK: - Spotlight

    /// The expanded hole rect for anchored steps; nil for the center card
    /// (or until the anchor has reported its frame).
    private func spotlightFrame(in size: CGSize) -> CGRect? {
        guard step != .welcome, let frame = frames[step] else { return nil }
        return frame.insetBy(dx: -8, dy: -8)
    }

    /// The dimming is built from four rectangles around the hole — the
    /// spotlighted element itself stays fully visible.
    private func dim(except hole: CGRect, size: CGSize) -> some View {
        let dimColor = Color.black.opacity(0.55)
        let top = CGRect(x: 0, y: 0, width: size.width, height: max(0, hole.minY))
        let bottom = CGRect(x: 0, y: hole.maxY, width: size.width,
                            height: max(0, size.height - hole.maxY))
        let left = CGRect(x: 0, y: hole.minY, width: max(0, hole.minX), height: hole.height)
        let right = CGRect(x: hole.maxX, y: hole.minY,
                           width: max(0, size.width - hole.maxX), height: hole.height)
        return ZStack {
            Path(top).fill(dimColor)
            Path(bottom).fill(dimColor)
            Path(left).fill(dimColor)
            Path(right).fill(dimColor)
        }
    }

    private func spotlightRing(around hole: CGRect) -> some View {
        RoundedRectangle(cornerRadius: 12)
            .stroke(Palette.accent, lineWidth: 1.5)
            .frame(width: hole.width, height: hole.height)
            .position(x: hole.midX, y: hole.midY)
            .shadow(color: Palette.accent.opacity(0.5), radius: 8)
    }

    /// The tour is modal — clicks anywhere that isn't a tour button are
    /// swallowed so the app can't be driven mid-tour.
    private func tapBlocker(size: CGSize) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: size.width, height: size.height)
            .onTapGesture { } // no-op
    }

    // MARK: - Callout (anchored steps)

    private func callout(hole: CGRect, size: CGSize) -> some View {
        let placeBelow = hole.maxY < size.height * 0.6
        let cardHeight: CGFloat = 160
        let y: CGFloat = placeBelow
            ? min(hole.maxY + 12 + cardHeight / 2, size.height - 85)
            : max(hole.minY - 12 - cardHeight / 2, 95)
        return tourCard(width: min(size.width - 48, 320))
            .position(x: size.width / 2, y: y)
    }

    // MARK: - Center card (welcome)

    private func centerCard(size: CGSize) -> some View {
        tourCard(width: min(size.width - 48, 320), centered: true)
            .position(x: size.width / 2, y: size.height / 2)
    }

    // MARK: - The card itself

    private func tourCard(width: CGFloat, centered: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if centered {
                Mascot(size: 52)
                    .frame(maxWidth: .infinity)
            }

            Text(step.title)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(Palette.text)
            Text(step.message)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.textDim)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                ForEach(TourStep.allCases, id: \.self) { s in
                    Circle()
                        .fill(s == step ? Palette.accent : Palette.chip)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if step != .welcome {
                    Button(action: onBack) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text("back")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Palette.deep))
                        .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onSkip) {
                    Text("skip tour")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Palette.deep))
                        .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onNext) {
                    Text("next ✦")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.onAccent)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Palette.accent))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.edge, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 14, y: 5)
    }
}
