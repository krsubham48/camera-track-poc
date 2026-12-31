import simd

/// Pop rising bubbles with your fingertips; leave the bombs alone.
public struct PopGame: Sendable {
    public struct Bubble: Sendable, Identifiable {
        public var id: Int
        public var position: Point
        public var radius, speed: Double
        public var isBomb: Bool

        public init(id: Int, position: Point, radius: Double, speed: Double, isBomb: Bool) {
            (self.id, self.position, self.radius, self.speed, self.isBomb) = (id, position, radius, speed, isBomb)
        }
    }

    public static let duration = 45.0
    public var aspect: Double
    public var score = 0
    public var bubbles: [Bubble] = []
    public private(set) var isRunning = false
    public private(set) var timeLeft = PopGame.duration
    private var random: UInt64
    private var startTime = 0.0, lastTime = 0.0, nextSpawn = 0.0
    private var nextID = 0

    public init(aspect: Double, seed: UInt64) {
        self.aspect = aspect
        random = seed | 1
    }

    public mutating func start(at time: Double) {
        (startTime, lastTime, nextSpawn) = (time, time, time)
        (score, bubbles, isRunning, timeLeft) = (0, [], true, Self.duration)
    }

    public mutating func stop() {
        (isRunning, bubbles) = (false, [])
    }

    /// Advances the round and returns the bubbles popped by `tips`.
    public mutating func update(at time: Double, tips: [Point]) -> [Bubble] {
        guard isRunning else { return [] }
        timeLeft = max(Self.duration - (time - startTime), 0)
        guard timeLeft > 0 else {
            stop()
            return []
        }
        let dt = min(max(time - lastTime, 0), 0.1)
        lastTime = time
        for i in bubbles.indices { bubbles[i].position.y -= bubbles[i].speed * dt }
        bubbles.removeAll { $0.position.y < -$0.radius }

        if time >= nextSpawn {
            // The pace picks up as the round goes on.
            nextSpawn = time + 0.35 + 0.45 * timeLeft / Self.duration
            nextID += 1
            let radius = 0.05 + 0.035 * roll()
            bubbles.append(Bubble(id: nextID, position: Point(0.1 + (aspect - 0.2) * roll(), 1 + radius),
                                  radius: radius, speed: 0.18 + 0.2 * roll(), isBomb: roll() < 0.18))
        }

        let popped = bubbles.filter { bubble in
            tips.contains { simd_distance($0, bubble.position) <= bubble.radius }
        }
        for bubble in popped { score = max(score + (bubble.isBomb ? -5 : 1), 0) }
        bubbles.removeAll { bubble in popped.contains { $0.id == bubble.id } }
        return popped
    }

    /// 0..<1, repeatable for a given seed (xorshift).
    private mutating func roll() -> Double {
        random ^= random << 13
        random ^= random >> 7
        random ^= random << 17
        return Double(random % 100_000) / 100_000
    }
}
