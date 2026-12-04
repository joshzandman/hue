import SwiftUI

struct DragSession: Equatable {
    var id: String
    var origin: CGRect
    var translation: CGSize
    var hold: Bool
    var expectedCenter: CGPoint?
}

struct ReorderDragState {
    var frames: [String: CGRect] = [:]
    var session: DragSession?

    func offset(for id: String) -> CGSize {
        guard let session, session.id == id else { return .zero }
        let current = frames[id] ?? session.origin
        return CGSize(
            width: session.translation.width - (current.minX - session.origin.minX),
            height: session.translation.height - (current.minY - session.origin.minY)
        )
    }

    func isDragging(_ id: String) -> Bool {
        session?.id == id
    }

    /// Updates the floating item and returns a destination index when it should swap.
    mutating func update(id: String, translation: CGSize, location: CGPoint, ids: [String]) -> Int? {
        if session?.id != id {
            session = DragSession(
                id: id,
                origin: frames[id] ?? .zero,
                translation: translation,
                hold: false,
                expectedCenter: nil
            )
        }
        guard var session else { return nil }
        session.translation = translation
        if session.hold, let expected = session.expectedCenter, let mine = frames[id] {
            let caughtUp = hypot(mine.midX - expected.x, mine.midY - expected.y) < 16
            if caughtUp {
                session.hold = false
                session.expectedCenter = nil
            } else {
                self.session = session
                return nil
            }
        }
        let hit = frames
            .filter { $0.key != id && $0.value.insetBy(dx: -8, dy: -6).contains(location) }
            .min { lhs, rhs in
                hypot(lhs.value.midX - location.x, lhs.value.midY - location.y)
                    < hypot(rhs.value.midX - location.x, rhs.value.midY - location.y)
            }
        guard let hit, let destination = ids.firstIndex(of: hit.key) else {
            self.session = session
            return nil
        }
        session.hold = true
        session.expectedCenter = CGPoint(x: hit.value.midX, y: hit.value.midY)
        self.session = session
        return destination
    }
}

struct RoomFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct SceneFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

func framesChanged(_ current: [String: CGRect], _ next: [String: CGRect]) -> Bool {
    guard current.count == next.count else { return true }
    for (id, rect) in next {
        guard let previous = current[id] else { return true }
        if abs(previous.minX - rect.minX) > 0.6
            || abs(previous.minY - rect.minY) > 0.6
            || abs(previous.width - rect.width) > 0.6
            || abs(previous.height - rect.height) > 0.6 {
            return true
        }
    }
    return false
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 14
    var rowSpacing: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 800
        let rows = rows(in: width, subviews: subviews)
        let height = rows.reduce(CGFloat(0)) { partial, row in
            partial + (row.map(\.height).max() ?? 0)
        } + rowSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(in: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            let rowHeight = row.map(\.height).max() ?? 0
            let rowWidth = row.map(\.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1))
            var x = bounds.minX + max(0, (bounds.width - rowWidth) / 2)
            for item in row {
                item.subview.place(
                    at: CGPoint(x: x, y: y + (rowHeight - item.height) / 2),
                    proposal: ProposedViewSize(width: item.width, height: item.height)
                )
                x += item.width + spacing
            }
            y += rowHeight + rowSpacing
        }
    }

    private struct Item {
        var subview: LayoutSubview
        var width: CGFloat
        var height: CGFloat
    }

    private func rows(in width: CGFloat, subviews: Subviews) -> [[Item]] {
        var rows: [[Item]] = []
        var current: [Item] = []
        var used: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let nextWidth = current.isEmpty ? size.width : used + spacing + size.width
            if nextWidth > width, !current.isEmpty {
                rows.append(current)
                current = []
                used = 0
            }
            current.append(Item(subview: subview, width: size.width, height: size.height))
            used = current.count == 1 ? size.width : used + spacing + size.width
        }
        if !current.isEmpty {
            rows.append(current)
        }
        return rows
    }
}
