import AppKit

/// Keep the same left-to-right order as the hardware menu. Pack from the
/// trailing edge so the clock and its neighbours stay together on the right.
enum BarStrip {
    static let editorWidth: CGFloat = 684
    static func shelfX(_ panel: CGRect, inside visible: CGRect) -> CGFloat {
        let margin: CGFloat = 8
        let left = visible.minX + margin
        let right = visible.maxX - panel.width - margin
        if left > right { return visible.midX - panel.width / 2 }
        return min(max(panel.minX, left), right)
    }

    static func width(_ item: BarItem) -> CGFloat {
        min(256, max(item.isCharge ? 86 : 32, ceil(item.frame.width) - 1))
    }

    static func rows(_ items: [BarItem], fitting available: CGFloat = editorWidth - 16) -> [[BarItem]] {
        var lines: [[BarItem]] = [[]]
        var space = available
        for item in items.reversed() {
            let w = width(item)
            if w > space, !lines[lines.count - 1].isEmpty {
                lines.append([])
                space = available
            }
            lines[lines.count - 1].append(item)
            space -= w
        }
        return lines.reversed().map { Array($0.reversed()) }
    }

    struct Insertion: Equatable {
        var hidden: Bool
        var before: CGWindowID?
        var marker: CGPoint
    }

    /// Choose a row by Y, then use the pointer's half of each button. A
    /// drop on the far right of a wrapped row precedes the following row.
    static func insertion(at p: CGPoint, hidden: Bool, items: [BarItem], frames: [String: CGRect]) -> Insertion? {
        guard let band = frames[hidden ? "hide" : "show"], band.insetBy(dx: -6, dy: -8).contains(p) else { return nil }
        guard !items.isEmpty else {
            return Insertion(hidden: hidden, before: nil, marker: CGPoint(x: band.maxX - 15, y: band.midY))
        }
        let rects = items.compactMap { frames[String($0.id)] }
        guard items.count == rects.count, let nearest = rects.min(by: {
            abs(p.y - $0.midY) < abs(p.y - $1.midY)
        }) else { return nil }
        let row = rects.indices.filter { abs(rects[$0].midY - nearest.midY) < 2 }
        guard let end = row.last else { return nil }
        var index = row.first { p.x < rects[$0].midX } ?? (end + 1)
        // Dropping on a system-fixed tail should move to the final legal
        // slot, rather than display a marker beyond the clock.
        if !hidden, let last = items.lastIndex(where: \.movable) {
            index = min(index, last + 1)
        }
        if items.indices.contains(index), index <= end {
            let r = rects[index]
            return .init(hidden: hidden, before: items[index].id, marker: .init(x:r.minX,y:r.midY))
        }
        return .init(hidden: hidden, before: items.indices.contains(index) ? items[index].id : nil,
                     marker: .init(x:rects[end].maxX,y:nearest.midY))
    }
}

extension BarLayout {
    var overflow: [BarItem] { visible.filter { !$0.onScreen } }
    var leadingOverflow: [BarItem] { Array(visible.prefix { !$0.onScreen && $0.movable }) }
    var shelfItems: [BarItem] { (hidden + overflow).filter { !$0.isHandle && !$0.isBadge } }
}
