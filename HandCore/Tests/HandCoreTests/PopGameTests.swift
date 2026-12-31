import Testing
@testable import HandCore

@Suite struct PopGameTests {
    func running() -> PopGame {
        var g = PopGame(aspect: 1.6, seed: 1)
        g.start(at: 0)
        return g
    }
    func advance(_ g: inout PopGame, to end: Double, from start: Double = 0) {
        for t in stride(from: start, through: end, by: 1.0 / 30) { _ = g.update(at: t, tips: []) }
    }
    @Test func idleUntilStarted() {
        var g = PopGame(aspect: 1.6, seed: 1)
        _ = g.update(at: 5, tips: [])
        #expect(!g.isRunning && g.bubbles.isEmpty)
    }
    @Test func bubblesAppearInsideTheStageAndRise() {
        var g = running()
        advance(&g, to: 2)
        let first = g.bubbles.first!
        #expect(g.bubbles.allSatisfy { $0.position.x > 0 && $0.position.x < 1.6 })
        advance(&g, to: 2.5, from: 2.03)
        #expect(g.bubbles.first { $0.id == first.id }!.position.y < first.position.y)
    }
    @Test func touchingABubblePopsItAndScores() {
        var g = running()
        advance(&g, to: 2)
        let target = g.bubbles.first!
        let popped = g.update(at: 2.01, tips: [target.position])
        #expect(popped.map(\.id).contains(target.id))
        #expect(g.score >= 1 || target.isBomb)
        #expect(!g.bubbles.contains { $0.id == target.id })
    }
    @Test func bombsCostPoints() {
        var g = running()
        g.score = 10
        g.bubbles = [PopGame.Bubble(id: 99, position: Point(0.5, 0.5), radius: 0.07, speed: 0, isBomb: true)]
        _ = g.update(at: 0.01, tips: [Point(0.5, 0.5)])
        #expect(g.score == 5)
    }
    @Test func roundEndsAfterItsDurationAndKeepsTheScore() {
        var g = running()
        g.score = 7
        _ = g.update(at: PopGame.duration + 0.1, tips: [])
        #expect(!g.isRunning && g.score == 7 && g.bubbles.isEmpty && g.timeLeft == 0)
    }
}
