import Foundation

/// 단계 도전의 하트. 실패하면 1개를 잃고, 가득 차 있지 않으면 일정 시간마다 1개씩 찬다.
public struct Hearts: Equatable, Sendable {
    public static let maximum = 5
    public static let refillInterval: TimeInterval = 20 * 60

    public private(set) var count: Int
    /// 다음 하트를 세기 시작한 시각. 가득 차 있으면 nil.
    public private(set) var refillAnchor: Date?

    public init(count: Int = Hearts.maximum, refillAnchor: Date? = nil) {
        self.count = min(max(count, 0), Hearts.maximum)
        self.refillAnchor = self.count >= Hearts.maximum ? nil : refillAnchor
    }

    public var isFull: Bool { count >= Hearts.maximum }

    /// 흐른 시간만큼 채운 상태
    public func refreshed(now: Date) -> Hearts {
        var copy = self
        copy.refresh(now: now)
        return copy
    }

    public mutating func refresh(now: Date) {
        guard !isFull else {
            refillAnchor = nil
            return
        }
        guard let anchor = refillAnchor else {
            refillAnchor = now
            return
        }
        // 기기 시계를 되돌렸다면 지금부터 다시 센다
        guard now >= anchor else {
            refillAnchor = now
            return
        }
        let gained = Int(now.timeIntervalSince(anchor) / Hearts.refillInterval)
        guard gained > 0 else { return }
        count = min(Hearts.maximum, count + gained)
        refillAnchor = isFull ? nil : anchor.addingTimeInterval(Double(gained) * Hearts.refillInterval)
    }

    /// 하트 1개를 쓴다. 없으면 false.
    @discardableResult
    public mutating func consume(now: Date) -> Bool {
        refresh(now: now)
        guard count > 0 else { return false }
        if isFull { refillAnchor = now }
        count -= 1
        return true
    }

    /// 광고 보상 등으로 하트를 더한다 (최대치까지)
    public mutating func add(_ amount: Int = 1, now: Date) {
        refresh(now: now)
        count = min(Hearts.maximum, count + amount)
        if isFull { refillAnchor = nil }
    }

    /// 다음 하트가 차는 시각 (가득 차 있으면 nil)
    public func nextRefill(now: Date) -> Date? {
        let current = refreshed(now: now)
        guard !current.isFull, let anchor = current.refillAnchor else { return nil }
        return anchor.addingTimeInterval(Hearts.refillInterval)
    }

    /// 하트가 모두 차는 시각 (이미 가득 차 있으면 nil)
    public func fullDate(now: Date) -> Date? {
        let current = refreshed(now: now)
        guard let next = current.nextRefill(now: now) else { return nil }
        return next.addingTimeInterval(Double(Hearts.maximum - current.count - 1) * Hearts.refillInterval)
    }
}
