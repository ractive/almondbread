/// The control center during a tour (kb: decisions/controls "Guided tours"): starting a tour
/// closes it, so the picture the cards talk about is free; a step's `control-center:` opens or
/// closes it; at the end it is back as before the tour, unless the user has changed it since.
struct TourPanel {
    /// Shown before the tour (nil: no tour). A "Next tour" keeps the first one's.
    private var before: Bool?
    /// What the tour last set.
    private var set = false

    /// A step was entered: whether the control center shows now. `control` is the step's
    /// "open", "closed" or "" (as it is).
    mutating func entered(newTour: Bool, control: String, shown: Bool) -> Bool {
        if before == nil { before = shown }
        guard newTour || !control.isEmpty else { return shown }
        set = control == "open"
        return set
    }

    /// The tour is over: whether the control center shows now.
    mutating func ended(shown: Bool) -> Bool {
        defer { before = nil }
        guard let before, shown == set else { return shown }
        return before
    }
}
