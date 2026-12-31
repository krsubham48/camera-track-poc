import Foundation

/// One Euro filter: heavy smoothing when still, little lag when moving fast.
public struct OneEuroFilter: Sendable {
    var minCutoff: Double
    var beta: Double
    private var value: Double?
    private var derivative = 0.0
    private var time = 0.0

    public init(minCutoff: Double = 1.5, beta: Double = 8) {
        self.minCutoff = minCutoff
        self.beta = beta
    }

    private func alpha(_ cutoff: Double, _ dt: Double) -> Double {
        1 / (1 + 1 / (2 * .pi * cutoff * dt))
    }

    public mutating func filter(_ x: Double, at t: Double) -> Double {
        guard let last = value else {
            value = x
            time = t
            return x
        }
        let dt = max(t - time, 1.0 / 240)
        time = t
        derivative += alpha(1, dt) * ((x - last) / dt - derivative)
        let next = last + alpha(minCutoff + beta * abs(derivative), dt) * (x - last)
        value = next
        return next
    }
}
