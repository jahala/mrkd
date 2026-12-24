import AppKit

/// A pop-up button that picks one of some values.
@MainActor
final class ChoicePopUp<Value: Equatable>: NSPopUpButton {

    private let titleFor: (Value) -> NSAttributedString
    private let onChoose: (Value) -> Void
    private var values: [Value] = []

    init(
        _ values: [Value],
        selected: Value,
        title: @escaping (Value) -> NSAttributedString,
        onChoose: @escaping (Value) -> Void
    ) {
        self.titleFor = title
        self.onChoose = onChoose
        super.init(frame: .zero, pullsDown: false)
        values.forEach(add)
        target = self
        action = #selector(choose)
        select(selected)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    /// Shows `value` as the current one. A value that is not on the list, such
    /// as a font size reached by zooming, is added so it can be seen.
    func select(_ value: Value) {
        if !values.contains(value) { add(value) }
        selectItem(at: values.firstIndex(of: value) ?? 0)
    }

    private func add(_ value: Value) {
        let item = NSMenuItem()
        item.attributedTitle = titleFor(value)
        menu?.addItem(item)
        values.append(value)
    }

    @objc private func choose() {
        guard values.indices.contains(indexOfSelectedItem) else { return }
        onChoose(values[indexOfSelectedItem])
    }
}
