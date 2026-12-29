import SwiftUI

/// One side of a panel whose text keeps changing: it grows at once and shrinks only to what was
/// needed during the last `SteadySize.hold` seconds (kb: decisions/controls "Render progress").
struct SteadyLength: Equatable {
    /// The length to keep at least.
    private(set) var held: CGFloat = 0
    /// The largest length since the last `expire`.
    private var recent: CGFloat = 0
    private var current: CGFloat = 0

    /// The content now needs `length`; true: longer than needed is held, call `expire` later.
    mutating func measured(_ length: CGFloat) -> Bool {
        current = length
        recent = max(recent, length)
        held = max(held, length)
        return held > length
    }

    /// The hold time is over: back to the largest length during it. True: call it again later.
    mutating func expire() -> Bool {
        held = recent
        recent = current
        return held > current
    }
}

/// Keeps the status overlay from jumping while its lines change several times a second.
struct SteadySize: ViewModifier {
    static let hold = 2.0

    /// Not observed: only a change of the kept size lays the panel out again.
    @MainActor private final class Lengths {
        var width = SteadyLength()
        var height = SteadyLength()
        var waiting = false
    }

    @State private var lengths = Lengths()
    @State private var kept = CGSize.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                let w = lengths.width.measured(size.width), h = lengths.height.measured(size.height)
                if w || h { wait() }
                keep()
            }
            .frame(minWidth: kept.width, minHeight: kept.height, alignment: .topLeading)
    }

    private func keep() {
        let size = CGSize(width: lengths.width.held, height: lengths.height.held)
        if kept != size { kept = size }
    }

    private func wait() {
        guard !lengths.waiting else { return }
        lengths.waiting = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.hold))
            lengths.waiting = false
            let w = lengths.width.expire(), h = lengths.height.expire()
            keep()
            if w || h { wait() }
        }
    }
}
