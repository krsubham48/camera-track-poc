import Foundation

/// The values that depend on your hands, camera and lighting.
struct Tuning: Codable, Equatable {
    var pinch = 0.35      // thumb-to-index gap, in hand sizes, that counts as a pinch
    var smoothing = 1.5   // One Euro minimum cutoff: lower is steadier, higher is quicker
    var drumSpeed = 0.9   // stage heights per second needed to sound a drum
    var drumLead = 0.04   // seconds of prediction

    static func load() -> Tuning {
        UserDefaults.standard.data(forKey: "tuning").flatMap { try? JSONDecoder().decode(Tuning.self, from: $0) } ?? Tuning()
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "tuning")
    }
}
