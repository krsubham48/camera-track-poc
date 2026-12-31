import AppKit
import HandCore
import RealityKit
import SwiftUI
import simd

/// The physics playground. The camera is placed so the z = 0 plane fills the stage exactly.
@MainActor
final class ShapesWorld {
    enum Gravity: String { case earth = "Earth", moon = "Moon", zero = "Zero-G"
        var value: Float { switch self { case .earth: -9.81; case .moon: -1.62; case .zero: 0 } }
    }

    private struct Grab {
        var entity: ModelEntity
        var offset: SIMD3<Float>
        var handSize: Double
        var baseZ: Float
        var last: (position: SIMD3<Float>, time: Double)
        var velocity: SIMD3<Float> = .zero
        var point: Point
        var partner: Partner?
    }

    /// The second hand, and how things stood when it joined.
    private struct Partner {
        var hand: Int
        var point, startA, startB: Point
        var scale: Float
        var orientation: simd_quatf
        var position: SIMD3<Float>
    }

    static let height = 4.0
    static let halfDepth: Float = 0.8
    private static let fov: Float = 35

    let view = ARView(frame: .zero)
    private(set) var gravity = Gravity.earth
    private let root = AnchorEntity(world: .zero)
    private var bodies: [ModelEntity] = []
    private var walls: [Entity] = []
    private var colliders: [ModelEntity] = []
    private var grabs: [Int: Grab] = [:]
    /// Hands whose solid was let go by the other hand; they must open before acting again.
    private var spent: Set<Int> = []

    var aspect = 16.0 / 9 {
        didSet { if oldValue != aspect { buildWalls() } }
    }
    var count: Int { bodies.count }
    var holders: [Int] { Array(grabs.keys) + grabs.values.compactMap(\.partner?.hand) + spent }
    private var mapping: WorldMapping { WorldMapping(aspect: aspect, height: Self.height) }
    private var cameraDistance: Float { Float(Self.height) / 2 / tan(Self.fov * .pi / 360) }

    init() {
        view.environment.background = .color(.clear)
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.scene.addAnchor(root)

        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = Self.fov
        camera.position = [0, 0, cameraDistance]
        root.addChild(camera)

        for (direction, intensity) in [(SIMD3<Float>(-1, -1.5, -1), Float(3500)), ([1, -0.3, -0.6], 1500)] {
            let light = DirectionalLight()
            light.light.intensity = intensity
            light.look(at: direction, from: .zero, relativeTo: nil)
            root.addChild(light)
        }
        applyGravity()
        buildWalls()
    }

    private func applyGravity() {
        var simulation = PhysicsSimulationComponent()
        simulation.gravity = [0, gravity.value, 0]
        root.components.set(simulation)
    }

    func cycleGravity() {
        gravity = switch gravity { case .earth: .moon; case .moon: .zero; case .zero: .earth }
        applyGravity()
        for body in bodies { body.physicsMotion?.linearVelocity.y += 0.3 } // wake resting bodies
    }

    private func buildWalls() {
        walls.forEach { $0.removeFromParent() }
        // The box stops short of the stage edges: perspective enlarges near faces, and the
        // controls along the top and bottom must not cover resting solids.
        let w = Float(aspect * Self.height) * 0.93, d = Self.halfDepth * 2, t: Float = 1
        let top = Float(mapping.world(Point(0, 0.11)).y), bottom = Float(mapping.world(Point(0, 0.86)).y)
        let h = top - bottom, middle = (top + bottom) / 2
        let layout: [(size: SIMD3<Float>, position: SIMD3<Float>)] = [
            ([w + 2, t, d + 2], [0, bottom - t / 2, 0]),
            ([w + 2, t, d + 2], [0, top + t / 2, 0]),
            ([t, h + 2, d + 2], [-w / 2 - t / 2, middle, 0]),
            ([t, h + 2, d + 2], [w / 2 + t / 2, middle, 0]),
            ([w + 2, h + 2, t], [0, middle, -Self.halfDepth - t / 2]),
            ([w + 2, h + 2, t], [0, middle, Self.halfDepth + t / 2]),
        ]
        walls = layout.map { wall in
            let entity = Entity()
            entity.components.set(CollisionComponent(shapes: [.generateBox(size: wall.size)]))
            entity.components.set(PhysicsBodyComponent(massProperties: .default,
                                                       material: .generate(friction: 0.6, restitution: 0.4), mode: .static))
            entity.position = wall.position
            root.addChild(entity)
            return entity
        }
    }

    // MARK: Solids

    func add(_ shape: SolidShape, color: NSColor) {
        let unit = Self.height
        func clamp(_ v: Double) -> Float { Float(min(max(v * unit, 0.14), 1.4)) }
        let mesh: MeshResource
        let collision: ShapeResource?
        let center: Point
        var orientation = simd_quatf(angle: 0, axis: [0, 0, 1])

        switch shape {
        case let .sphere(c, radius):
            let r = min(clamp(radius), Self.halfDepth * 0.9)
            (center, mesh, collision) = (c, .generateSphere(radius: r), .generateSphere(radius: r))
        case let .box(c, width, height):
            let w = clamp(width), h = clamp(height)
            let size = SIMD3<Float>(w, h, min(w, h, Self.halfDepth * 1.6))
            (center, mesh) = (c, .generateBox(size: size, cornerRadius: min(size.min() * 0.08, 0.04)))
            collision = .generateBox(size: size)
        case let .cone(c, width, height):
            let m = MeshResource.generateCone(height: clamp(height), radius: min(clamp(width) / 2, Self.halfDepth * 0.9))
            (center, mesh, collision) = (c, m, nil)
        case let .rod(c, length, angle):
            let h = min(Float(length * unit), 3), r: Float = 0.07
            // Stage y points down, and a cylinder stands along y.
            orientation = simd_quatf(angle: Float(-angle) - .pi / 2, axis: [0, 0, 1])
            (center, mesh, collision) = (c, .generateCylinder(height: h, radius: r), nil)
        case let .prism(c, outline):
            var path = SwiftUI.Path()
            path.addLines(outline.map { CGPoint(x: $0.x * unit, y: -$0.y * unit) })
            path.closeSubpath()
            var options = MeshResource.ShapeExtrusionOptions()
            options.extrusionMethod = .linear(depth: 0.35)
            guard let m = try? MeshResource(extruding: path, extrusionOptions: options) else { return }
            (center, mesh, collision) = (c, m, nil)
        }

        let entity = ModelEntity(mesh: mesh, materials: [SimpleMaterial(color: color, roughness: 0.35, isMetallic: false)])
        let resource = collision ?? ShapeResource.generateConvex(from: mesh.hull)
        entity.components.set(CollisionComponent(shapes: [resource]))
        var body = PhysicsBodyComponent(massProperties: .init(shape: resource, mass: 1),
                                        material: .generate(friction: 0.5, restitution: 0.55), mode: .dynamic)
        body.isContinuousCollisionDetectionEnabled = true
        entity.components.set(body)
        entity.components.set(PhysicsMotionComponent())
        let p = mapping.world(center)
        entity.position = [Float(p.x), Float(p.y), 0]
        entity.orientation = orientation
        root.addChild(entity)
        bodies.append(entity)
        if bodies.count > 40 { bodies.removeFirst().removeFromParent() }
    }

    func clear() {
        bodies.forEach { $0.removeFromParent() }
        bodies = []
        grabs = [:]
        spent = []
    }

    // MARK: Grabbing

    private func world(_ p: Point, z: Float) -> SIMD3<Float> {
        let flat = mapping.world(p)
        let scale = (cameraDistance - z) / cameraDistance // undo perspective at this depth
        return [Float(flat.x) * scale, Float(flat.y) * scale, z]
    }

    func isHolding(_ hand: Int) -> Bool { holders.contains(hand) }

    /// Adds a second hand to a one-handed hold, to resize and turn the solid.
    func join(hand: Int, at point: Point) -> Bool {
        guard let (owner, grab) = grabs.first(where: { $0.value.partner == nil && $0.key != hand }) else { return false }
        grabs[owner]?.partner = Partner(hand: hand, point: point, startA: grab.point, startB: point,
                                        scale: grab.entity.scale.x, orientation: grab.entity.orientation,
                                        position: grab.entity.position)
        return true
    }

    func grab(hand: Int, at point: Point, handSize: Double, time: Double) -> Bool {
        let held = Set(grabs.values.map { ObjectIdentifier($0.entity) })
        let candidates = bodies.compactMap { body -> (ModelEntity, Double)? in
            let z = body.position.z
            let target = world(point, z: z)
            let half = body.visualBounds(relativeTo: nil).extents / 2
            let offset = SIMD2(Double(target.x - body.position.x), Double(target.y - body.position.y))
            let touching = Reach.touches(offset, halfExtents: SIMD2(Double(half.x), Double(half.y)))
            return touching && !held.contains(ObjectIdentifier(body)) ? (body, simd_length(offset)) : nil
        }
        guard let entity = candidates.min(by: { $0.1 < $1.1 })?.0 else { return false }
        entity.physicsBody?.mode = .kinematic
        entity.physicsBody?.isContinuousCollisionDetectionEnabled = false // unsupported while kinematic
        let offset = entity.position - world(point, z: entity.position.z)
        grabs[hand] = Grab(entity: entity, offset: offset, handSize: handSize, baseZ: entity.position.z,
                           last: (entity.position, time), point: point)
        return true
    }

    func move(hand: Int, to point: Point, handSize: Double, time: Double) {
        if let owner = grabs.first(where: { $0.value.partner?.hand == hand })?.key {
            grabs[owner]?.partner?.point = point
            return
        }
        guard var grab = grabs[hand] else { return }
        grab.point = point
        var position: SIMD3<Float>
        if let partner = grab.partner {
            let change = TwoHandTransform(startA: partner.startA, startB: partner.startB, a: point, b: partner.point)
            grab.entity.scale = SIMD3(repeating: min(max(partner.scale * Float(change.scale), 0.4), 2.5))
            grab.entity.orientation = simd_quatf(angle: Float(-change.rotation), axis: [0, 0, 1]) * partner.orientation
            let z = partner.position.z
            let midNow = world((point + partner.point) / 2, z: z), midThen = world((partner.startA + partner.startB) / 2, z: z)
            position = partner.position + midNow - midThen
        } else {
            // A hand that looks bigger has come closer to the camera.
            let z = min(max(grab.baseZ + Float(handSize / grab.handSize - 1) * 2, -Self.halfDepth + 0.1), Self.halfDepth - 0.1)
            position = world(point, z: z) + SIMD3(grab.offset.x, grab.offset.y, 0)
        }
        let dt = Float(max(time - grab.last.time, 1.0 / 240))
        grab.velocity = simd_mix(grab.velocity, (position - grab.last.position) / dt, SIMD3(repeating: 0.5))
        grab.last = (position, time)
        grab.entity.position = position
        grab.entity.physicsMotion = PhysicsMotionComponent()
        grabs[hand] = grab
    }

    func release(hand: Int) {
        spent.remove(hand)
        if let owner = grabs.first(where: { $0.value.partner?.hand == hand })?.key, var grab = grabs[owner] {
            // Back to one hand, keeping hold of the solid where it is now.
            grab.partner = nil
            grab.offset = grab.entity.position - world(grab.point, z: grab.entity.position.z)
            grab.baseZ = grab.entity.position.z
            grabs[owner] = grab
            return
        }
        guard let grab = grabs.removeValue(forKey: hand) else { return }
        if let partner = grab.partner { spent.insert(partner.hand) }
        grab.entity.physicsBody?.mode = .dynamic
        grab.entity.physicsBody?.isContinuousCollisionDetectionEnabled = true
        let speed = simd_length(grab.velocity)
        let velocity = speed > 12 ? grab.velocity * (12 / speed) : grab.velocity
        grab.entity.physicsMotion = PhysicsMotionComponent(linearVelocity: velocity)
    }

    /// Invisible kinematic balls where the hands poke or punch. Radius is in stage units.
    func setColliders(_ wanted: [(Point, Double)]) {
        while colliders.count < wanted.count {
            let ball = ModelEntity()
            ball.components.set(PhysicsMotionComponent())
            root.addChild(ball)
            colliders.append(ball)
        }
        for (i, ball) in colliders.enumerated() {
            guard i < wanted.count else {
                ball.isEnabled = false
                continue
            }
            let (point, radius) = wanted[i]
            let target = world(point, z: 0)
            // A ball that just appeared has no motion yet; inheriting its old spot would fling things.
            let velocity = ball.isEnabled && ball.collision != nil ? (target - ball.position) * 30 : .zero
            let shape = ShapeResource.generateSphere(radius: Float(radius * Self.height))
            ball.components.set(CollisionComponent(shapes: [shape]))
            ball.components.set(PhysicsBodyComponent(massProperties: .default, material: nil, mode: .kinematic))
            ball.position = target
            ball.physicsMotion = PhysicsMotionComponent(linearVelocity: simd_length(velocity) < 20 ? velocity : .zero)
            ball.isEnabled = true
        }
    }
}

private extension MeshResource {
    /// Every vertex of the mesh, for a convex collision hull.
    var hull: [SIMD3<Float>] {
        contents.models.flatMap { model in model.parts.flatMap { Array($0.positions) } }
    }
}

struct ShapesView: NSViewRepresentable {
    let world: ShapesWorld
    func makeNSView(context: Context) -> ARView { world.view }
    func updateNSView(_ view: ARView, context: Context) {}
}
