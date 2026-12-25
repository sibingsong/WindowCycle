public struct Cycle<ID: Hashable> {
    public private(set) var order: [ID]
    public private(set) var index: Int
    public var target: ID { order[index] }

    public init?(_ candidates: [ID], current: ID, history: [ID], reverse: Bool) {
        var remaining = Set(candidates)
        guard remaining.count > 1, remaining.remove(current) != nil else { return nil }
        order = [current] + (history + candidates).filter { remaining.remove($0) != nil }
        index = reverse ? order.count - 1 : 1
    }

    public mutating func advance(reverse: Bool) {
        index = (index + (reverse ? -1 : 1) + order.count) % order.count
    }
}

public struct Recency<ID: Hashable> {
    public private(set) var history: [ID] = []
    public init() {}
    public mutating func focus(_ id: ID) {
        guard history.first != id else { return }
        history.removeAll { $0 == id }
        history.insert(id, at: 0)
        if history.count > 512 { history.removeLast() }
    }
}
