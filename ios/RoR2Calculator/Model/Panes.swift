import CoreGraphics

/// Where a wide screen divides between the page you're on and the results.
nonisolated struct Panes: Equatable {
    var page: CGFloat
    var gap: CGFloat = 1
    var results: CGFloat

    /// Anything narrower reads better as one column, such as an upright open iPhone Duo.
    static let minimumWidth: CGFloat = 700
    private static let minimumPane: CGFloat = 320

    /// `fold` is an iPhone Duo's hinge. A side-by-side fold becomes the dividing line, so nothing sits across it.
    init(width: CGFloat, fold: CGRect? = nil, isFolded: Bool = false) {
        if let fold, fold.height > fold.width {
            let edges = isFolded ? (fold.minX, fold.maxX) : (fold.midX - 0.5, fold.midX + 0.5)
            if edges.0 >= Self.minimumPane, width - edges.1 >= Self.minimumPane {
                self.init(page: edges.0, gap: edges.1 - edges.0, results: width - edges.1)
                return
            }
        }
        let results = min(max(width * 0.42, Self.minimumPane), 420)
        self.init(page: max(0, width - results - 1), results: results)
    }

    private init(page: CGFloat, gap: CGFloat = 1, results: CGFloat) {
        self.page = page
        self.gap = gap
        self.results = results
    }
}
