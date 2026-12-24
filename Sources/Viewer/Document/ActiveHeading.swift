import CoreGraphics

/// Which heading the reader is under. The sidebar's highlight and the reading
/// position kept across a reload both use this, so they agree.
enum ActiveHeading {

    /// How far into the viewport a heading can sit and still count as the one
    /// the reader is under. A little more than where a jump to a heading
    /// puts it, so the entry the reader clicked is the one that lights up.
    static let bandFraction: CGFloat = 0.25
    static let jumpFraction: CGFloat = 0.2

    /// The active heading is the last one above this line.
    ///
    /// The line slides from the band down to the bottom of the viewport over
    /// the last screenful. Short sections at the end of a document can never
    /// scroll up to the band, and would otherwise never become active.
    static func line(viewportTop: CGFloat, viewportHeight: CGFloat, maxScroll: CGFloat) -> CGFloat {
        let remaining = max(0, maxScroll - viewportTop)
        let slide = max(0, min(1, 1 - remaining / max(1, viewportHeight)))
        let band = viewportHeight * bandFraction
        return viewportTop + band + (viewportHeight - band) * slide
    }
}
