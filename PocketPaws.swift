import AppKit
import AVFoundation

// Animation frames are numbered from zero, and stored with the top row first.
enum Pose: String, CaseIterable {
    case sit, walk, run, leap, sleep, stretch, play, love, swat, reach, scoop, clasp, hunt, caught, miss, doze, wake
    case knead, tuck, loaf, rise, groom, tilt, climb, perch, meow, purr, blink
    case look, shake, yarn, spin, flop, belly, righted
    var period: Double {
        switch self {
        case .sit: return 2.4
        case .walk: return 1
        case .run: return 0.56
        case .leap: return 0.72
        case .sleep: return 3.2
        case .doze: return 1.44
        case .wake: return 0.56
        case .knead: return 1.4
        case .tuck: return 0.8
        case .loaf: return 4
        case .rise: return 0.4
        case .groom: return 1.8
        case .tilt: return 1.55
        case .climb: return 0.8
        case .perch: return 3.2
        case .meow: return 0.88
        case .purr: return Voice.cycle
        case .blink: return 1.6
        case .stretch: return 1.6
        case .play: return 1.2
        case .love: return 1.36
        case .hunt: return 0.60
        case .caught: return 1.0
        case .miss: return 0.84
        case .swat, .reach, .scoop, .clasp: return 0.64
        case .look: return 2.8
        case .yarn, .belly: return 1.2
        case .shake, .spin, .flop: return 0.8
        case .righted: return 0.6
        }
    }
    // How many times she goes through the motions.
    var rounds: Double {
        switch self {
        case .knead, .yarn: return 4
        case .loaf, .play, .spin, .belly: return 3
        case .groom: return 2
        default: return 1
        }
    }
    var length: Double { rounds * period }
    // Exact contact points in frame four, measured from the lower left.
    var pad: CGPoint? {
        switch self {
        case .swat: return CGPoint(x: 99.5, y: 43.5)
        case .reach: return CGPoint(x: 84.5, y: 72.5)
        case .scoop: return CGPoint(x: 88.5, y: 13.5)
        case .clasp: return CGPoint(x: 56, y: 9.5)
        default: return nil
        }
    }
    var batting: Bool { pad != nil }
    var reacting: Bool { self == .caught || self == .miss }
    var settling: Bool { self == .knead || self == .tuck || self == .loaf }
    // A happy hop, eyes closed for the purr, then a slow blink as it fades.
    var purring: Bool { self == .love || self == .purr || self == .blink }
    // Over she goes, a wriggle on her back, and up again.
    var rolling: Bool { self == .flop || self == .belly || self == .righted }
    var playful: Bool {
        rolling || [.look, .shake, .tilt, .stretch, .play, .yarn, .spin].contains(self)
    }
    var moving: Bool { self == .walk || self == .run || self == .leap || self == .hunt || self == .climb || batting }
    func frame(_ t: Double) -> Int {
        let phase = t.truncatingRemainder(dividingBy: period) / period
        return min(7, Int(8 * phase))
    }
}

let tile = CGSize(width: 112, height: 88)

struct Look: Equatable {
    let x: Int
    let y: Int
    static let center = Look(x: 0, y: 0)
    var index: Int { (y + 1) * 5 + x + 2 }
}

struct Eye {
    let box: CGRect
    let directions: [CGImage]
}

// Each frame supplies eye anchors, so the gaze stays on the face during
// head turns and never covers a blink or a paw passing over an eye.
struct EyeAtlas {
    let positions: [String: [[Int]]]
    let rows: [[CGImage]]

    init(_ directory: URL) throws {
        let data = try Data(contentsOf: directory.appendingPathComponent("Gaze.json"))
        positions = try JSONDecoder().decode([String: [[Int]]].self, from: data)
        guard let provider = CGDataProvider(url: directory.appendingPathComponent("Gaze.png") as CFURL),
              let sheet = CGImage(pngDataProviderSource: provider, decode: nil,
                                  shouldInterpolate: false, intent: .defaultIntent),
              sheet.width == 65, sheet.height % 33 == 0 else { throw Failure("Invalid gaze sheet") }
        rows = try (0..<(sheet.height / 33)).map { row in
            try (0..<15).map { i in
                let r = CGRect(x: i % 5 * 13, y: (row * 3 + i / 5) * 11, width: 13, height: 11)
                guard let patch = sheet.cropping(to: r) else { throw Failure("Missing eye patch") }
                return patch
            }
        }
    }

    func eyes(for stem: String) throws -> [Eye] {
        guard let anchors = positions[stem], anchors.count <= 2 else { throw Failure("Missing gaze data for \(stem)") }
        return try anchors.map { p in
            guard p.count == 3, (0...99).contains(p[0]), (0...77).contains(p[1]),
                  rows.indices.contains(p[2]) else { throw Failure("Invalid eye location") }
            let box = CGRect(x: p[0], y: 88 - p[1] - 11, width: 13, height: 11)
            return Eye(box: box, directions: rows[p[2]])
        }
    }
}

struct Cel {
    let image: CGImage
    let mask: [UInt8]
    let eyes: [Eye]

    init(_ url: URL, atlas: EyeAtlas) throws {
        eyes = try atlas.eyes(for: url.deletingPathExtension().lastPathComponent)
        guard let provider = CGDataProvider(url: url as CFURL),
              let png = CGImage(pngDataProviderSource: provider, decode: nil,
                                shouldInterpolate: false, intent: .defaultIntent),
              png.width == Int(tile.width), png.height == Int(tile.height) else {
            throw Failure("Missing or invalid 112 × 88 sprite: \(url.lastPathComponent)")
        }
        image = png
        var bytes = [UInt8](repeating: 0, count: 4 * png.width * png.height)
        try bytes.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: png.width, height: png.height,
                                      bitsPerComponent: 8, bytesPerRow: 4 * png.width, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
                throw Failure("Could not read the alpha channel.")
            }
            ctx.draw(png, in: CGRect(origin: .zero, size: tile))
        }
        mask = stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
        guard mask.contains(0), mask.contains(where: { $0 > 128 }) else {
            throw Failure("Expected a transparent sprite in \(url.lastPathComponent)")
        }
    }

    func look(_ pet: Pet) -> Look {
        guard pet.eyeTracking, let focus = pet.focus, !eyes.isEmpty else { return .center }
        let eyeX = eyes.reduce(CGFloat.zero) { $0 + $1.box.midX } / CGFloat(eyes.count)
        let eyeY = eyes.reduce(CGFloat.zero) { $0 + $1.box.midY } / CGFloat(eyes.count)
        let local = (focus.x - pet.rect.minX) / pet.scale
        let dx = (pet.mirrored ? tile.width - local : local) - eyeX
        let dy = (focus.y - pet.rect.minY) / pet.scale - eyeY
        let length = max(24, hypot(dx, dy))
        return Look(x: Int((2 * dx / length).rounded()), y: Int((1.2 * dy / length).rounded()))
    }

    func draw(in ctx: CGContext, bounds: CGRect, mirrored: Bool, look: Look?) {
        ctx.saveGState()
        ctx.clear(bounds)
        ctx.interpolationQuality = .none
        ctx.setShouldAntialias(false)
        ctx.translateBy(x: mirrored ? bounds.maxX : bounds.minX, y: bounds.minY)
        ctx.scaleBy(x: (mirrored ? -1 : 1) * bounds.width / tile.width, y: bounds.height / tile.height)
        ctx.draw(image, in: CGRect(origin: .zero, size: tile))
        if let look {
            for eye in eyes { ctx.draw(eye.directions[look.index], in: eye.box) }
        }
        ctx.restoreGState()
    }

    func covers(_ point: CGPoint, scale: CGFloat, mirrored: Bool) -> Bool {
        let x = Int(floor(point.x / scale)), y = Int(floor(point.y / scale))
        guard x >= 0 && y >= 0 && x < image.width && y < image.height else { return false }
        let column = mirrored ? image.width - x - 1 : x
        return mask[(image.height - y - 1) * image.width + column] > 32
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

struct Atlas {
    private var frames = [Pose: [Outfit: [Cel]]]()
    init(directory: URL) throws {
        let eyes = try EyeAtlas(directory.deletingLastPathComponent())
        for pose in Pose.allCases {
            for outfit in Outfit.allCases {
                frames[pose, default: [:]][outfit] = try (0..<8).map { i in
                    let name = "\(pose.rawValue)-\(i)\(outfit.suffix).png"
                    return try Cel(directory.appendingPathComponent(name), atlas: eyes)
                }
            }
        }
    }

    func sprite(_ pet: Pet) -> Cel {
        frames[pet.pose]![pet.outfit]![pet.pose.frame(pet.elapsed)]
    }
}

enum Roaming { case wander, stay, follow, chase }

// Ribbons and bells are drawn into the frames. Suffixes match draw_pet.py.
enum Ribbon: Int, CaseIterable {
    case none, pink, blue, white
    var title: String {
        switch self {
        case .none: return "No Ribbon"
        case .pink: return "Pink Ribbon"
        case .blue: return "Blue Ribbon"
        case .white: return "White Ribbon"
        }
    }
    var suffix: String {
        switch self {
        case .none: return ""
        case .pink: return "-bow"
        case .blue: return "-blue"
        case .white: return "-white"
        }
    }
}

enum Bell: Int, CaseIterable {
    case none, gold, white
    var title: String {
        switch self {
        case .none: return "No Bell"
        case .gold: return "Gold Bell"
        case .white: return "White Bell"
        }
    }
    var suffix: String {
        switch self {
        case .none: return ""
        case .gold: return "-bell"
        case .white: return "-whitebell"
        }
    }
}

struct Outfit: Hashable, CaseIterable {
    var ribbon: Ribbon
    var bell: Bell
    var suffix: String { ribbon.suffix + bell.suffix }
    static let allCases = Ribbon.allCases.flatMap { ribbon in Bell.allCases.map { Outfit(ribbon: ribbon, bell: $0) } }
}

enum SleepDelay: Int, CaseIterable {
    case halfMinute = 30, minute = 60, twoMinutes = 120, fiveMinutes = 300, tenMinutes = 600, never = 0
    var title: String {
        switch self {
        case .halfMinute: return "30 Seconds"
        case .minute: return "1 Minute"
        case .never: return "Never"
        default: return "\(rawValue / 60) Minutes"
        }
    }
}

// Keep just enough recent motion to recognize a small loop in either direction.
// A return trip along a straight line or a zigzag has too little signed area.
struct CircleGesture {
    private var samples: [(TimeInterval, CGPoint)] = []
    private var readyAt: TimeInterval = 0

    mutating func add(_ mouse: CGPoint, at now: TimeInterval) -> Bool {
        guard now >= readyAt else { return false }
        samples.removeAll { now - $0.0 > 1.8 }
        if let p = samples.last?.1, hypot(mouse.x - p.x, mouse.y - p.y) < 3 { return false }
        samples.append((now, mouse))
        if samples.count > 110 { samples.removeFirst() }
        guard samples.count >= 8 else { return false }
        var last = CGPoint.zero
        var length: CGFloat = 0, twiceArea: CGFloat = 0
        for (time, p) in samples.dropLast().reversed() {
            let v = CGPoint(x: p.x - mouse.x, y: p.y - mouse.y)
            length += hypot(v.x - last.x, v.y - last.y)
            twiceArea += last.x * v.y - last.y * v.x
            last = v
            let gap = hypot(v.x, v.y)
            let perimeter = length + gap
            if perimeter > 1850 { break }
            guard now - time >= 0.22, perimeter > 94, gap < 0.105 * perimeter else { continue }
            let roundness = 2 * CGFloat.pi * abs(twiceArea) / (perimeter * perimeter)
            if roundness > 0.73 {
                samples.removeAll(keepingCapacity: true)
                readyAt = now + 3
                return true
            }
        }
        return false
    }
}

struct WindowEdge: Equatable {
    let id: CGWindowID
    let bounds: CGRect
}

struct Climb {
    let window: WindowEdge?
    let start: CGPoint
    let end: CGPoint
    let direction: CGFloat
    let ledge: CGPoint?

    // Window bounds and all path endpoints are in global AppKit points.
    // Try exposed outer edges with headroom first. If a window fills the
    // display, climb along the inside and spring back instead of clipping.
    static func choose(_ windows: [WindowEdge], area: CGRect, scale s: CGFloat, x: CGFloat) -> Climb? {
        let left = area.minX + 56*s, right = area.maxX - 56*s
        let ceiling = area.maxY - 88*s
        guard left <= right, ceiling - area.minY >= 20*s else { return nil }
        var best: (Int, Climb)?
        var inFront = [CGRect]()
        let candidates: [WindowEdge?] = windows.map { $0 } + [nil]
        for window in candidates {
            let frame = (window?.bounds ?? area).intersection(area)
            guard !frame.isNull else { continue }
            defer { inFront.append(frame) }
            guard frame.width >= 96*s, frame.height >= 90*s else { continue }
            let high = min(ceiling, frame.maxY - 68*s)
            let low = max(area.minY, max(frame.minY - 12*s, high - 134*s))
            guard high - low >= 18*s else { continue }
            let nearLeft = x <= frame.midX
            for onLeft in [nearLeft, !nearLeft] {
                let wall = onLeft ? frame.minX : frame.maxX
                let inward: CGFloat = onLeft ? 1 : -1
                let outside = (left...right).contains(wall - inward*48*s)
                let sign = outside ? inward : -inward
                let grip = min(right, max(left, wall - sign*48*s))
                let strip = CGRect(x: wall - 3, y: low + 34*s, width: 6, height: high-low+32*s)
                if window != nil && inFront.contains(where: { $0.intersects(strip) }) { continue }
                let perch = CGPoint(x: min(right, max(left, wall + inward*50*s)), y: frame.maxY - 13*s)
                let top = CGRect(x: perch.x-40*s, y: frame.maxY-3, width: 80*s, height: 70*s)
                let canPerch = window != nil && perch.y <= ceiling && !inFront.contains { $0.intersects(top) }
                let plan = Climb(window: window, start: CGPoint(x: grip, y: low), end: CGPoint(x: grip, y: high),
                                 direction: sign, ledge: canPerch ? perch : nil)
                let rank = (canPerch ? 4 : 0) + (window != nil ? 2 : 0) + (outside ? 1 : 0)
                if rank > (best?.0 ?? -1) { best = (rank, plan) }
                if rank == 7 { return plan }
            }
        }
        return best?.1
    }
}

struct Leg {
    let pose: Pose
    let end: CGPoint
    let seconds: Double
    var height: CGFloat = 0
    var direction: CGFloat? = nil
}

struct Trip {
    let home: CGPoint
    var from: CGPoint
    var steps: [Leg]
    var window: WindowEdge?
    var time = 0.0
}

struct Pet {
    static let name = "Lana Crisco"
    var area: CGRect
    var scale: CGFloat = 2
    var x: CGFloat
    var base: CGFloat
    var facing: CGFloat = 1
    var pose: Pose = .sit
    var elapsed: Double = 0
    var duration: Double = 8
    var outfit = Outfit(ribbon: .white, bell: .white)
    var behavior: Roaming = .chase
    var manualNap = false
    var sleepDelay: SleepDelay = .twoMinutes
    var resting: Bool { pose == .doze || pose == .sleep }
    private var lastPosition: CGPoint?
    private var inactiveSince: TimeInterval?
    private var kneadAt: TimeInterval?
    private var manualSettle = false
    private var groomAt: TimeInterval?
    private var gesture = CircleGesture()
    private var pendingTilt = false
    // Her own ideas, unlike the ones you choose, give way to the cursor.
    private(set) var onAWhim = false
    private var stillSince: TimeInterval?
    private var recent = [Pose]()
    private var whims = 0
    private var whimGap = 1.5
    // She's liveliest at first. The longer you're busy, the longer she sits
    // between one idea and the next.
    private var patience: Double { 1 + min(1, Double(whims) / 24) }
    private var catches = 0
    private var streakTime = 0.0
    private var zoomCooldown = 0.0
    private var purrsNext = false
    // Seconds of purr left. While there's sound, the app sets this from the
    // recording, so her face can't run ahead of it or fall behind.
    var purrLeft = 0.0
    private var breath: Double { (Voice.purrLength - purrLeft).truncatingRemainder(dividingBy: Voice.cycle) }
    private(set) var trip: Trip?
    var eyeTracking = true
    var hunting = true
    private(set) var focus: CGPoint?
    private var trackingLead: Double = 0
    private var madeContact = false
    private var chaseSpeed: CGFloat = 0
    private var previousPointer: CGPoint?
    private var lastAttempt: CGPoint?
    private var cooldown: Double = 0
    private var reachOffset: CGPoint = .zero
    private var jumpHeight: CGFloat = 0
    private var jumpStart: CGFloat = 0
    private var jumpEnd: CGFloat = 0

    init(area: CGRect) {
        self.area = area
        x = area.minX + area.width * 0.78
        base = area.minY
        constrain()
    }

    var size: CGSize { CGSize(width: tile.width * scale, height: tile.height * scale) }
    var left: CGFloat { min(area.midX, area.minX + size.width / 2) }
    var right: CGFloat { max(area.midX, area.maxX - size.width / 2) }
    var ceiling: CGFloat { max(area.minY, area.maxY - size.height) }
    var mirrored: Bool {
        // Her tail stays on the side she came from until she gets up again.
        let seated = behavior == .chase && facing > 0
        switch pose {
        case .sit, .meow, .groom, .tilt, .rise, .look, .shake, .yarn, .spin, .play: return seated
        case _ where pose.purring || pose.settling || pose.rolling: return seated
        // Keep the sleeping Zs readable while matching the seated silhouette.
        case .doze where elapsed < pose.period/2, .wake where elapsed >= pose.period/2: return seated
        // Drawn from the side, with her tail at the other end.
        case .stretch: return !seated
        default: break
        }
        if pose == .caught { return facing < 0 }
        return facing < 0 && pose.moving && pose != .clasp
    }
    var jumping: Bool { pose == .leap }
    var chasing: Bool { trip == nil && behavior == .chase && !manualNap && (pose == .sit || pose == .walk || pose == .run || pose == .hunt || pose.batting || pose.reacting) }
    var passesClicks: Bool { trip != nil || pose.batting || pose.reacting || (chasing && pose.moving) }
    var clearance: CGFloat { (hunting && behavior == .chase ? 70 : 52) * scale + 12 }
    var lift: CGFloat {
        guard jumping && trip == nil else { return 0 }
        // Reserve one frame for compression and one for landing.
        let phase = min(1, max(0, (elapsed / pose.period - 0.125) / 0.75))
        return jumpHeight * 4 * phase * (1 - phase)
    }
    var rect: CGRect {
        // Keep the resting position fixed. Crouch, dart forward, briefly
        // close the paw at the target, and ease back onto the haunches.
        var amount: CGFloat = 0
        var arc: CGFloat = 0
        if pose.batting {
            let t = elapsed / pose.period
            let advance = hunting ? t / 0.50 : (t - 0.12) / 0.38
            let u = min(1, max(0, min(advance, (0.98 - t) / 0.355)))
            amount = u * u * (3 - 2 * u)
            if hunting && t < 0.50 {
                let room = max(0, ceiling - base - max(0,reachOffset.y))
                arc = min(room, 14 * scale) * 4 * amount * (1 - amount)
            }
        }
        return CGRect(origin: CGPoint(x: (x - size.width / 2 + amount * reachOffset.x).rounded(),
                                      y: (base + lift + arc + amount * reachOffset.y).rounded()), size: size)
    }

    mutating func constrain() {
        x = min(right, max(left, x))
        base = min(ceiling, max(area.minY, base))
    }

    mutating func setArea(_ newArea: CGRect, centered: Bool = false) {
        if trip != nil { start(.sit) }
        let grounded = abs(base - area.minY) <= 1
        area = newArea
        if centered {
            x = area.midX
            base = area.minY
        } else if grounded {
            base = area.minY
        }
        if jumping || pose.batting || pose == .hunt { start(.sit) }
        lastAttempt = nil
        constrain()
    }

    mutating func park(_ origin: CGPoint, in display: CGRect) {
        trip = nil
        area = display
        x = origin.x + size.width / 2
        base = origin.y
        behavior = .stay
        manualNap = false
        inactiveSince = nil
        whims = 0
        // Picking her up doesn't stop her purring.
        if !pose.purring { start(.sit) }
        constrain()
    }

    mutating func start(_ action: Pose) {
        if let home = trip?.home {
            trip = nil
            x = home.x
            base = home.y
            constrain()
        }
        if !action.batting && !action.reacting { pendingTilt = false }
        if !action.settling { manualSettle = false }
        onAWhim = false
        if action != .meow { purrsNext = false }
        if !action.purring { purrLeft = 0 }
        if action != .walk && action != .run { chaseSpeed = 0 }
        if !action.batting { reachOffset = .zero }
        trackingLead = 0
        elapsed = 0
        pose = action
        switch action {
        case .sit: duration = Double.random(in: 3...8) * patience
        case .walk: duration = Double.random(in: 2...5)
        case .run: duration = Double.random(in: 1...2.5)
        case .sleep: duration = .infinity
        case .purr:
            duration = .infinity
            elapsed = breath
        case .leap:
            duration = action.period
            jumpHeight = min(49 * scale, ceiling - base)
            jumpStart = x
            if behavior == .stay {
                jumpEnd = x
            } else {
                if facing > 0 && right - x < 44 * scale { facing = -1 }
                if facing < 0 && x - left < 44 * scale { facing = 1 }
                jumpEnd = min(right, max(left, x + 74 * scale * facing))
            }
        default: duration = action.length
        }
    }

    mutating func decide() {
        // One thing can lead to another. It's still her own idea if it does.
        let hers = onAWhim
        defer { onAWhim = hers && pose != .sit }
        switch pose {
        case .knead: start(.tuck)
        case .tuck: start(.loaf)
        case .loaf: start(.rise)
        case .flop: start(.belly)
        case .belly: start(.righted)
        case .spin: start(.shake)
        case .doze: start(.sleep)
        case .sleep: break
        case .meow where purrsNext:
            purrLeft = Voice.purrLength
            start(.love)
        case .love: start(.purr)
        case .sit:
            let choice = Int.random(in: 0..<100)
            if behavior == .wander && choice < 55 {
                facing = Bool.random() ? 1 : -1
                if right - x < 44 * scale { facing = -1 }
                if x - left < 44 * scale { facing = 1 }
                start(choice < 9 ? .leap : choice < 22 ? .run : .walk)
            } else { amuse() }
        default: start(.sit)
        }
    }

    // Pick something she hasn't done lately that fits in the time she has.
    // She only leaves her spot if there's a cursor she can wander around.
    private mutating func amuse(within seconds: Double = .infinity, near cursor: CGPoint? = nil) {
        var ideas: [Pose] = [.look, .shake, .tilt, .stretch, .play, .yarn, .spin, .flop]
        var outing = CGPoint(x: x, y: base)
        if let cursor {
            // Wander away from the cursor, never across it.
            let edge = x >= cursor.x ? right : left
            let distance = min(abs(edge - x), CGFloat.random(in: 60...110) * scale)
            outing.x += edge > x ? distance : -distance
            if distance > 50 * scale { ideas.append(.walk) }
            if chasing && canReach(cursor) { ideas.append(.hunt) }
            if zoomCooldown <= 0 && Int.random(in: 0..<3) == 0 { ideas.append(.run) }
        }
        ideas.removeAll { recent.contains($0) || length(of: $0) > seconds }
        guard let idea = ideas.randomElement() else { return }
        remember(idea)
        // She finishes a spin with a shake, so that's two things done.
        if idea == .spin { remember(.shake) }
        whims += 1
        whimGap = Double.random(in: 2.5...5) * patience
        switch idea {
        case .run: zoomies()
        // She still has her eye on the cursor. Let her have another go.
        case .hunt: lastAttempt = nil
        case .walk:
            let seconds = Double(abs(outing.x - x) / (36 * scale))
            beginTrip([Leg(pose: .walk, end: outing, seconds: seconds),
                       Leg(pose: .look, end: outing, seconds: Pose.look.length),
                       Leg(pose: .walk, end: CGPoint(x: x, y: base), seconds: seconds)])
            onAWhim = true
        default:
            start(idea)
            onAWhim = true
        }
    }

    private mutating func remember(_ idea: Pose) {
        recent = Array((recent.filter { $0 != idea } + [idea]).suffix(4))
    }

    // How long an idea takes, along with whatever it leads to.
    private func length(of idea: Pose) -> Double {
        switch idea {
        case .flop: return Pose.flop.length + Pose.belly.length + Pose.righted.length
        case .spin: return Pose.spin.length + Pose.shake.length
        case .walk: return 2 * 110 / 36 + Pose.look.length
        case .hunt, .run: return 2.4
        default: return idea.length
        }
    }

    // The first stroke gets a meow and then a purr. While she's purring, each
    // new one gets another heart and keeps her going a little longer.
    mutating func stroke() {
        manualNap = false
        whims = 0
        if pose.purring {
            purrLeft = purrLeft > 0 ? Voice.prolong(purrLeft) : Voice.purrLength
            start(.love)
            // Her eyes are already closed. Skip to where the lids flutter.
            elapsed = duration / 8
        } else {
            if pose != .meow { start(.meow) }
            purrsNext = true
        }
    }

    mutating func meow() {
        manualNap = false
        start(.meow)
    }

    mutating func settle(knead: Bool, fromMenu: Bool) {
        manualNap = false
        manualSettle = fromMenu
        kneadAt = nil
        if fromMenu { inactiveSince = nil }
        start(knead ? .knead : .tuck)
    }

    mutating func groom(fromMenu: Bool) {
        manualNap = false
        start(.groom)
        manualSettle = fromMenu
        groomAt = nil
        if fromMenu { inactiveSince = nil }
    }

    private mutating func resumePlay() {
        // She's out for a stroll, so carry on from here instead of going back.
        if onAWhim { trip = nil }
        switch pose {
        case .tuck, .flop:
            // Unfold only as far as she has tucked, without jumping to a full loaf.
            let reverseFrame = 7 - pose.frame(elapsed)
            start(pose == .tuck ? .rise : .righted)
            elapsed = Double(reverseFrame) * duration / 8
        case .loaf: start(.rise)
        case .belly: start(.righted)
        case .righted: break
        default: start(.sit)
        }
    }

    mutating func zoomies() {
        // Three quick changes of direction with a bound across the middle.
        let home = CGPoint(x: x, y: base)
        let sign: CGFloat = x <= area.midX ? 1 : -1
        let reach = min(0.44 * area.width, 310 * scale)
        let far = min(right, max(left, x + reach*sign))
        let near = min(right, max(left, x - 0.65*reach*sign))
        let span = far - near
        let middle = near + span * 0.54
        let steps = [
            Leg(pose: .run, end: CGPoint(x: far, y: base), seconds: 0.48),
            Leg(pose: .run, end: CGPoint(x: middle, y: base), seconds: 0.32),
            Leg(pose: .leap, end: CGPoint(x: near, y: base), seconds: 0.48, height: 53*scale),
            Leg(pose: .run, end: CGPoint(x: far - 0.12*span, y: base), seconds: 0.57),
            Leg(pose: .run, end: home, seconds: 0.42)
        ]
        catches = 0
        zoomCooldown = 60
        beginTrip(steps)
    }

    mutating func climb(_ windows: [WindowEdge]) {
        guard let plan = Climb.choose(windows, area: area, scale: scale, x: x) else { return }
        var steps = [
            Leg(pose: .leap, end: plan.start, seconds: 0.72, height: 38*scale),
            Leg(pose: .climb, end: plan.end, seconds: (plan.end.y - plan.start.y)/(60*scale),
                direction: plan.direction)
        ]
        if let ledge = plan.ledge {
            steps.append(Leg(pose: .leap, end: ledge, seconds: 0.55, height: 21*scale))
            steps.append(Leg(pose: .perch, end: ledge, seconds: Pose.perch.period))
        }
        steps.append(Leg(pose: .leap, end: CGPoint(x: x, y: base), seconds: 0.76, height: 32*scale))
        beginTrip(steps, window: plan.window)
    }

    private mutating func beginTrip(_ steps: [Leg], window: WindowEdge? = nil) {
        let home = trip?.home ?? CGPoint(x: x, y: base)
        var route = steps
        if trip != nil, let last = route.popLast() {
            route.append(Leg(pose: last.pose, end: home, seconds: last.seconds, height: last.height))
        }
        manualNap = false
        // A return to the same cursor after zoomies isn't a new catch.
        previousPointer = nil
        trip = nil
        start(.sit)
        trip = Trip(home: home, from: CGPoint(x:x,y:base), steps: route, window: window)
        advanceTrip(0)
    }

    // Stop tracking a moved, hidden or closed window. Return with a short
    // hop, keeping the user's original parking position and movement mode.
    mutating func comeDown() {
        guard let home = trip?.home else { return }
        beginTrip([Leg(pose: .leap, end: home, seconds: 0.66, height: 26*scale)])
    }

    private mutating func advanceTrip(_ dt: Double) {
        guard var route = trip else { return }
        route.time += dt
        while let leg = route.steps.first, route.time >= leg.seconds {
            route.time -= leg.seconds
            route.from = leg.end
            if route.steps.count == 2 { route.window = nil }
            route.steps.removeFirst()
        }
        guard let leg = route.steps.first else {
            x = route.home.x
            base = route.home.y
            start(.sit)
            cooldown = 0.32
            return
        }
        trip = route
        pose = leg.pose
        duration = leg.seconds
        let dx = leg.end.x - route.from.x, dy = leg.end.y - route.from.y
        if let sign = leg.direction { facing = sign }
        else if abs(dx) > 1 { facing = dx > 0 ? 1 : -1 }
        let t = route.time / duration
        var u = t
        var lift: CGFloat = 0
        switch pose {
        case .leap:
            u = min(1, max(0, (t - 0.10)/0.80))
            let room = max(0, ceiling - max(route.from.y, leg.end.y))
            lift = 4 * u * (1-u) * min(room, leg.height)
            elapsed = t * pose.period
        case .run:
            // Ease the stops and drive the gait from the distance travelled.
            u = t * t * (3 - 2*t)
            elapsed = u * min(2.4, max(0.38, abs(dx)/(115*scale)))
        case .walk: elapsed = t * abs(dx)/(24*scale)
        default: elapsed = route.time
        }
        x = route.from.x + dx*u
        base = route.from.y + dy*u + lift
        constrain()
    }

    mutating func goToSleep(manual: Bool) {
        manualNap = manual
        catches = 0
        gesture = CircleGesture()
        lastAttempt = nil
        previousPointer = nil
        focus = nil
        start(.doze)
    }

    mutating func wakeUp() {
        manualNap = false
        inactiveSince = nil
        whims = 0
        cooldown = Pose.wake.period + 0.24
        // A nudge during the yawn should not make her jump into a curled pose.
        if pose == .doze && elapsed < Pose.doze.period * 0.5 { start(.sit) }
        else { start(.wake) }
    }

    mutating func setSleepDelay(_ delay: SleepDelay) {
        sleepDelay = delay
        inactiveSince = nil
        if resting && !manualNap { wakeUp() }
    }

    // Use the real uptime, not the animation step (which is deliberately capped).
    // The Quartz idle duration is sampled only when she's about to do something.
    mutating func observeActivity(at now: TimeInterval, mouse: CGPoint, idleTime: () -> TimeInterval) {
        let moved = lastPosition != nil && lastPosition != mouse
        lastPosition = mouse
        if moved || inactiveSince == nil {
            inactiveSince = now
            if moved && resting && !manualNap { wakeUp() }
            if moved && !manualSettle && (pose.settling || pose == .groom || onAWhim) { resumePlay() }
            if !resting && trip == nil && (chasing || pose == .sit || pose == .walk || pose == .run),
               gesture.add(mouse, at: now) {
                if pose.batting || pose.reacting { pendingTilt = true }
                else { start(.tilt) }
            }
            kneadAt = (manualSettle || resting) ? nil : now + 10
            groomAt = resting ? nil : now + 42
            stillSince = now
            whimGap = 1.5
            if behavior == .chase || behavior == .follow { whims = 0 }
            return
        }
        // Biscuits first, then a wash, and the same again later. These timers
        // follow just the cursor, so she can keep you company while you type,
        // even with sleep disabled.
        if let deadline = kneadAt, now >= deadline, pose == .sit {
            settle(knead: true, fromMenu: false)
            kneadAt = now + 150
        }
        if let deadline = groomAt, now >= deadline, pose == .sit {
            groom(fromMenu: false)
            groomAt = now + 150
        }
        passTime(at: now, mouse: mouse, idleTime: idleTime)
        guard sleepDelay != .never, !resting, !manualNap, let since = inactiveSince else { return }
        let delay = TimeInterval(sleepDelay.rawValue)
        guard now - since >= delay else { return }
        let quiet = idleTime()
        if quiet.isFinite && quiet >= 0 && quiet < delay {
            // Typing, scrolling or clicking keeps her up even with a still cursor.
            inactiveSince = now - quiet
            return
        }
        // Settle on the ground instead of snapping out of a leap or pounce,
        // and let her put the yarn away first.
        if trip == nil && !jumping && !pose.batting && pose != .hunt && !pose.reacting && !pose.playful {
            goToSleep(manual: false)
        }
    }

    // With nothing to chase, she finds things to do in between. Leave enough
    // time for what's next, so she never drops one thing to begin another.
    private mutating func passTime(at now: TimeInterval, mouse: CGPoint, idleTime: () -> TimeInterval) {
        guard behavior == .chase || behavior == .follow, pose == .sit, !manualNap, elapsed >= whimGap,
              let still = stillSince, now - still >= 5 else { return }
        var free = min(kneadAt ?? .infinity, groomAt ?? .infinity) - 0.8 - now
        if sleepDelay != .never, let since = inactiveSince {
            free = min(free, since + TimeInterval(sleepDelay.rawValue) - 5 - now)
        }
        guard free > Pose.shake.length else { return }
        // Never walk across your work while you're typing, clicking or scrolling.
        amuse(within: free, near: idleTime() < 3 ? nil : mouse)
    }

    private func canReach(_ point: CGPoint) -> Bool {
        let distance = hypot(point.x - x, point.y - (base + size.height / 2))
        return cooldown <= 0 && area.contains(point) && distance >= 27 * scale && distance <= max(clearance + 12, 72 * scale)
    }

    // The crouch follows small corrections. Once the pounce begins, its
    // landing point is fixed, so pulling the cursor away can fool her.
    private mutating func tryCatch(_ point: CGPoint) {
        guard canReach(point) else { return }
        if let previous = lastAttempt,
           hypot(point.x - previous.x, point.y - previous.y) < 14 * scale { return }
        if abs(point.x - x) > 1 { facing = point.x > x ? 1 : -1 }
        if hunting {
            lastAttempt = point
            start(.hunt)
        } else {
            strike(at: point)
        }
    }

    private mutating func strike(at point: CGPoint) {
        let dx = point.x - x, dy = point.y - (base + size.height / 2)
        if abs(dx) > 1 { facing = dx > 0 ? 1 : -1 }
        let action: Pose
        if dy > 0.42 * abs(dx) { action = .reach }
        else if dy < -1.65 * abs(dx) { action = .clasp }
        else if dy < -0.42 * abs(dx) { action = .scoop }
        else { action = .swat }
        start(action)
        remember(.hunt)
        madeContact = false
        lastAttempt = point
        cooldown = action.period + 0.38
        guard let pad = action.pad else { return }
        let localX = (mirrored ? tile.width - pad.x : pad.x) * scale
        let contactX = point.x - localX + size.width / 2
        let contactBase = point.y - pad.y * scale
        reachOffset = CGPoint(x: min(right, max(left, contactX)) - x,
                              y: min(ceiling, max(area.minY, contactBase)) - base)
    }

    // Resolve the result against the real pad position after edge clamping,
    // never against the direction she originally chose to aim.
    private func touches(_ point: CGPoint) -> Bool {
        guard let pad = pose.pad else { return false }
        let localX = (point.x - rect.minX) / scale
        let dx = (mirrored ? tile.width - localX : localX) - pad.x
        let dy = (point.y - rect.minY) / scale - pad.y
        let nearest = pose == .clasp ? abs(dx) - 6 : dx
        return hypot(nearest, dy) <= 7.5
    }

    // Leave a little room to click, with a small dead band so fine mouse
    // adjustments don't restart a run.
    private mutating func chase(_ dt: Double, _ pointer: CGPoint?) {
        defer { previousPointer = pointer }
        let centerY = base + size.height / 2
        let target = pointer ?? CGPoint(x: x, y: centerY)
        let gap = hypot(target.x - x, target.y - centerY) - clearance
        let dx = min(right, max(left, target.x)) - x
        let dy = min(ceiling, max(area.minY, target.y - size.height / 2)) - base
        let distance = hypot(dx, dy)
        let remaining = min(gap, distance)
        guard remaining > (pose == .sit ? 10 : 0.5) else {
            if pose != .sit { start(.sit) }
            trackingLead = 0
            elapsed += dt
            if let pointer {
                // Keep running after a fast pass instead of swinging at a
                // point the cursor has already crossed.
                let last = previousPointer ?? pointer
                if hypot(last.x - pointer.x, last.y - pointer.y) <= max(3, dt * 165) {
                    tryCatch(pointer)
                }
            }
            return
        }
        // Her gaze leads the first step. Turning during a run stays immediate.
        if pose == .sit && eyeTracking {
            trackingLead += dt
            if trackingLead < 0.11 { elapsed += dt; return }
        }
        // Accelerate on long runs. Limit each stride to the remaining safe
        // distance, even on a slow frame or an abrupt change of direction.
        let maxSpeed = min(1150, max(620, area.width * 0.55))
        if remaining > 20 * scale { lastAttempt = nil }
        let acceleration = maxSpeed * 4.5
        chaseSpeed = min(maxSpeed, chaseSpeed + dt * acceleration, sqrt(2 * acceleration * remaining))
        let step = min(remaining, chaseSpeed * dt)
        x += step * dx / distance
        base += step * dy / distance
        constrain()
        if abs(dx) > 5 { facing = dx > 0 ? 1 : -1 }
        let next: Pose = chaseSpeed > (pose == .run ? 170 : 245) ? .run : .walk
        if pose != next { start(next) }
        let stride: CGFloat = next == .walk ? 24 : 82
        elapsed += dt * min(1.75, max(0.8, chaseSpeed / (scale * stride)))
    }

    mutating func tick(_ dt: Double, pointer: CGPoint?) {
        if let pointer, eyeTracking && pose != .sleep {
            let old = focus ?? pointer
            let factor = 1 - exp(-dt * 24)
            focus = CGPoint(x: old.x + factor * (pointer.x - old.x),
                            y: old.y + factor * (pointer.y - old.y))
        } else { focus = nil }
        cooldown = max(0, cooldown - dt)
        zoomCooldown = max(0, zoomCooldown - dt)
        streakTime = max(0, streakTime - dt)
        purrLeft = max(0, purrLeft - dt)
        if trip != nil {
            advanceTrip(dt)
            return
        }
        if pose == .hunt {
            guard let aim = lastAttempt else { start(.sit); return }
            elapsed += dt
            if elapsed < 0.36, let pointer, area.contains(pointer),
               hypot(pointer.x - aim.x, pointer.y - aim.y) < 10 * scale,
               hypot(pointer.x - x, pointer.y - (base + size.height/2)) <= clearance + 18 {
                lastAttempt = pointer
            }
            if elapsed >= duration { strike(at: lastAttempt ?? aim) }
            return
        }
        if pose.batting {
            elapsed += dt
            if elapsed >= duration * 0.5 && elapsed < duration * 0.625,
               let point = pointer, touches(point) {
                madeContact = true
            }
            if elapsed >= duration {
                start(madeContact ? .caught : .miss)
                cooldown = duration + 0.16
            }
            return
        }
        if pose.reacting {
            elapsed += dt
            if let point = pointer, hypot(point.x - x,point.y - rect.midY) > clearance * 1.6 {
                elapsed += 0.60 * dt
            }
            if elapsed >= duration {
                if pose == .caught && zoomCooldown <= 0 {
                    catches = streakTime > 0 ? catches + 1 : 1
                    streakTime = 18
                } else { catches = 0 }
                if pendingTilt { start(.tilt) }
                else if catches >= 3 { zoomies() }
                else { start(.sit) }
            }
            return
        }
        if chasing {
            chase(dt, pointer)
            return
        }
        if behavior == .follow && !manualNap && (pose == .walk || pose == .run || pose == .sit) {
            let dx = (pointer?.x ?? x) - x
            let canMove = (dx > 0 && x < right) || (dx < 0 && x > left)
            let gap = (pose == .sit ? 46.0 : 38.0) * scale
            var next = Pose.sit
            if abs(dx) > gap && canMove {
                facing = dx > 0 ? 1 : -1
                next = abs(dx) > 148 * scale ? .run : .walk
            }
            if next != pose { start(next) }
            duration = .infinity
        }
        if pose == .purr {
            // Breathe in time with the sound until its last full breath.
            elapsed = breath
            if purrLeft <= Voice.ending { start(.blink) }
            return
        }
        elapsed += dt
        if jumping {
            let phase = min(1, max(0, (elapsed / duration - 0.125) / 0.75))
            x = jumpStart + (jumpEnd - jumpStart) * phase
        } else if pose == .walk || pose == .run {
            let stride: CGFloat = pose == .walk ? 24 : 82
            x += stride * scale * dt * facing
            if x <= left || x >= right {
                constrain()
                start(.sit)
            }
        }
        if elapsed >= duration { decide() }
    }
}

// Her voice is worked out from scratch, like her sprites: no recordings and
// nothing downloaded. Each sound is made once, the first time she needs it.
@MainActor
final class Voice {
    private static var calls = [Int: Data]()
    private static let purring = purr()
    private var current: AVAudioPlayer?
    private var lastCall = -1
    var isPurring: Bool { current?.isPlaying == true && lastCall < 0 }
    // Seconds of purr still to hear, or nil if this one is silent.
    var purrLeft: Double? {
        guard lastCall < 0, let current else { return nil }
        return current.isPlaying ? current.duration - current.currentTime : 0
    }

    func meow() {
        // Four slightly different calls, never the same one twice in a row.
        let choices = Self.meows.indices.filter { $0 != lastCall }
        let next = choices.randomElement() ?? 0
        let sound = Self.calls[next] ?? Self.meow(next)
        Self.calls[next] = sound
        play(sound)
        lastCall = next
    }

    func purr() {
        // Another stroke while she's purring keeps her going. If she was
        // already trailing off, the purr swells again instead of jumping.
        if isPurring, let current {
            let left = current.duration - current.currentTime
            let longer = Self.prolong(left)
            guard longer > left else { return }
            current.volume = Float(Self.ease(left / Self.fade, 0, 1))
            current.currentTime = current.duration - longer
            current.setVolume(1, fadeDuration: 0.3)
            return
        }
        play(Self.purring)
        lastCall = -1
    }

    private func play(_ sound: Data) {
        stop()
        current = try? AVAudioPlayer(data: sound)
        current?.play()
    }

    func stop(fade: Double = 0.07) {
        guard let old = current else { return }
        current = nil
        guard old.isPlaying else { return }
        old.setVolume(0, fadeDuration: fade)
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.02) { old.stop() }
    }

    nonisolated static let rate = 44_100.0

    // MARK: Meow

    struct Meow {
        let length, start, top, end, peak, breath: Double
    }
    nonisolated static let meows = [
        Meow(length: 0.68, start: 640, top: 828, end: 600, peak: 0.49, breath: 0.08),
        Meow(length: 0.84, start: 560, top: 770, end: 500, peak: 0.40, breath: 0.08),
        Meow(length: 0.50, start: 690, top: 850, end: 690, peak: 0.42, breath: 0.07),
        Meow(length: 0.72, start: 600, top: 760, end: 540, peak: 0.36, breath: 0.10),
    ]

    // Her pitch rises and falls while the mouth moves through m, ee, a and ow.
    // Each mouth shape is four resonances in Hz that brighten nearby overtones.
    nonisolated static func meow(_ index: Int) -> Data {
        let m = meows[index], count = Int(m.length * rate)
        let shapes: [(at: Double, hz: [Double])] = [
            (0.04, [437, 1495, 3335, 5980]), (0.18, [592, 3773, 5060, 7130]),
            (0.51, [1839, 2465, 5175, 7360]), (0.81, [1035, 1343, 4485, 6900]),
            (1.00, [952, 1236, 4126, 6348]),
        ]
        let widths = [184.0, 248, 367, 518]
        var dice = Dice(UInt32(index) &* 7 &+ 5)
        var phase = 0.0, drift = 0.0, wander = 0.0
        var hiss = [Resonance(), Resonance()]
        var voice = [Double](), breath = [Double]()
        var gains = [Double](), step = [Double](), hz = shapes[0].hz
        let block = 32
        for i in 0..<count {
            let u = Double(i) / Double(count), t = Double(i) / rate
            if i % 900 == 0 { wander = dice.roll() }
            drift += 0.0012 * (wander - drift)
            let bend = u < m.peak ? ease(u / m.peak, m.start, m.top)
                                  : ease((u - m.peak) / (1 - m.peak), m.top, m.end)
            let pitch = bend * (1 + 0.012 * drift + 0.01 * u * sin(2 * .pi * 6.5 * t))
            phase += pitch / rate
            // Reshape the overtones every 32 samples and glide between them.
            if i % block == 0 {
                let next = shapes.firstIndex { $0.at > u } ?? shapes.count - 1
                if next == 0 { hz = shapes[0].hz } else {
                    let a = shapes[next - 1], b = shapes[next]
                    hz = zip(a.hz, b.hz).map { ease((u - a.at) / (b.at - a.at), $0, $1) }
                }
                let target = (1...24).map { k -> Double in
                    let f = Double(k) * pitch
                    guard f < 15_000 else { return 0 }
                    return zip(hz, widths).reduce(pow(Double(k), -0.9)) { gain, r in
                        let b = r.1 / 2
                        return gain * (r.0 * r.0 + b * b) / (hypot(b, f - r.0) * hypot(b, f + r.0))
                    }
                }
                if gains.isEmpty { gains = target }
                step = zip(gains, target).map { ($1 - $0) / Double(block) }
            }
            var sample = 0.0
            for k in gains.indices {
                gains[k] += step[k]
                sample += gains[k] * sin(2 * .pi * (Double(k + 1) * phase).truncatingRemainder(dividingBy: 1))
            }
            // A trace of rasp, as neighbouring throat pulses differ a little.
            voice.append(sample * (1 + 0.1 * sin(.pi * phase.truncatingRemainder(dividingBy: 2))))
            let air = dice.roll()
            breath.append(hiss[0].next(air, hz[1], 546) + hiss[1].next(air, hz[2], 807))
        }
        level(&voice)
        level(&breath)
        return clip((0..<count).map { i in
            let u = Double(i) / Double(count), t = Double(i) / rate
            let open = u < 0.05 ? ease(u / 0.05, 0.10, 0.14) : u < 0.20 ? ease((u - 0.05) / 0.15, 0.14, 0.75)
                : u < 0.51 ? ease((u - 0.20) / 0.31, 0.75, 1) : u < 0.81 ? ease((u - 0.51) / 0.30, 1, 0.5)
                : ease((u - 0.81) / 0.19, 0.5, 0.10)
            let fade = min(1, t / 0.025) * pow(min(1, (m.length - t) / 0.11), 1.4)
            return fade * (voice[i] * open + m.breath * breath[i] * open.squareRoot())
        }, peak: 0.17)
    }

    // MARK: Purr

    // Follows the rhythm and tone of a real cat purring gently, at a smaller size.
    // A fuller breath and a quieter one take turns. Each beat is a rounded thump
    // inside a wider puff of air, with a trace of steady breath underneath.
    typealias Cavity = (hz: Double, width: Double, level: Double)
    struct Breath {
        // Seconds, beats a second, then how long each thump and puff lasts.
        let length, pace, thump, puff, steady: Double
        // When each beat echoes, as a share of the beat, and how loudly.
        let echo, thumpEcho, puffEcho: Double
        // Resonances of her throat for the thumps and for the air.
        let body, air: [Cavity]
    }
    nonisolated static let breaths = [
        Breath(length: 0.58, pace: 26.8, thump: 0.0041, puff: 0.0294, steady: 0.155,
               echo: 0.26, thumpEcho: 0.22, puffEcho: 0.48,
               body: [(113, 58, 0.336), (206, 78, 0.725), (323, 101, 0.322), (590, 233, 0.251)],
               air: [(369, 195, 0.086), (618, 199, 0.139)]),
        Breath(length: 0.78, pace: 25.8, thump: 0.0044, puff: 0.0139, steady: 0.2,
               echo: 0.25, thumpEcho: 0.2, puffEcho: 0.89,
               body: [(200, 80, 0.504), (325, 136, 0.135), (566, 126, 0.079)],
               air: [(373, 226, 0.133), (575, 143, 0.138)]),
    ]
    nonisolated static let hush: [Cavity] = [(1219, 1538, 0.036), (4938, 5688, 0.04)]
    nonisolated static let cycle = breaths.reduce(0) { $0 + $1.length }
    nonisolated static let purrLength = 4.9
    nonisolated static let fade = 0.9
    // What's left after the last full breath, while the purr fades.
    nonisolated static let ending = purrLength.truncatingRemainder(dividingBy: cycle)

    // Repeat whole breaths, so the rhythm carries on without a hitch.
    nonisolated static func prolong(_ left: Double) -> Double {
        var left = left
        while left < 2.5 { left += cycle }
        return left
    }

    nonisolated static func purr() -> Data {
        let count = Int(purrLength * rate), silence = [Double](repeating: 0, count: count)
        let full = breaths[0].length, quiet = breaths[1].length
        // Loudness through both breaths, as points to glide between.
        let swell: [(at: Double, level: Double)] = [
            (0, 0.24), (0.32 * full, 1), (0.6 * full, 1),
            (full + 0.1 * quiet, 0.56), (full + 0.62 * quiet, 0.56), (cycle, 0.24),
        ]
        var dice = Dice(20)
        var thumps = [silence, silence], puffs = [silence, silence], breathing = silence
        // Every beat differs a little in length, strength, roundness and breathiness.
        // Without that it sounds like a machine.
        var kind = 0, beat = 1.0, period = 1.0, strength = 1.0, round = 1.0, airy = 1.0
        for i in 0..<count {
            let t = (Double(i) / rate).truncatingRemainder(dividingBy: cycle)
            if beat >= period {
                beat -= period
                kind = t < full ? 0 : 1
                period = (1 + 0.028 * dice.bell()) / breaths[kind].pace
                strength = exp(0.24 * dice.bell())
                round = exp(0.12 * dice.bell())
                airy = exp(0.192 * dice.bell())
            }
            let b = breaths[kind], next = swell.indices.dropFirst().first { t <= swell[$0].at } ?? 5
            let from = swell[next - 1], to = swell[next]
            let loud = ease((t - from.at) / (to.at - from.at), from.level, to.level)
            func hit(_ length: Double, _ echo: Double) -> Double {
                let late = beat - b.echo * period
                return (beat < length ? pow(sin(.pi * beat / length), 2) : 0)
                    + (late > 0 && late < length ? echo * pow(sin(.pi * late / length), 2) : 0)
            }
            thumps[kind][i] = loud * strength / round * hit(b.thump * round, b.thumpEcho)
            puffs[kind][i] = loud * (strength * airy * hit(b.puff, b.puffEcho) + b.steady) * dice.bell()
            breathing[i] = loud * dice.bell()
            beat += 1 / rate
        }
        var sound = silence
        func add(_ source: [Double], _ cavities: [Cavity]) {
            for (hz, width, gain) in cavities {
                var cavity = Resonance()
                var ring = source.map { cavity.next($0, hz, width) }
                level(&ring)
                for i in sound.indices { sound[i] += gain * ring[i] }
            }
        }
        for (kind, b) in breaths.enumerated() {
            add(thumps[kind], b.body)
            add(puffs[kind], b.air)
        }
        add(breathing, hush)
        return clip(sound.indices.map { i in
            let t = Double(i) / rate
            return sound[i] * ease(t / 0.5, 0, 1) * ease((purrLength - t) / fade, 0, 1)
        }, peak: 0.86)
    }

    // MARK: Building blocks

    struct Dice {
        private var seed: UInt32
        init(_ seed: UInt32) { self.seed = seed }
        mutating func roll() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed) / 2_147_483_648 - 1
        }
        // Mostly small steps with the odd larger one, with a spread near 1.
        mutating func bell() -> Double { roll() + roll() + roll() }
    }

    struct Resonance {
        private var one = 0.0, two = 0.0
        mutating func next(_ x: Double, _ hz: Double, _ width: Double) -> Double {
            let r = exp(-.pi * width / rate)
            let y = (1 - r) * x + 2 * r * cos(2 * .pi * hz / rate) * one - r * r * two
            two = one
            one = y
            return y
        }
    }

    nonisolated static func ease(_ u: Double, _ a: Double, _ b: Double) -> Double {
        a + (b - a) * (1 - cos(.pi * min(1, max(0, u)))) / 2
    }

    nonisolated static func level(_ x: inout [Double]) {
        let power = (x.reduce(0) { $0 + $1 * $1 } / Double(x.count)).squareRoot()
        if power > 0 { x = x.map { $0 / power } }
    }

    // A short mono sound file, held in memory.
    nonisolated static func clip(_ x: [Double], peak: Double) -> Data {
        var data = Data(capacity: 44 + x.count * 2)
        func write<T: FixedWidthInteger>(_ n: T) {
            withUnsafeBytes(of: n.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        write(UInt32(36 + x.count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        write(UInt32(16))
        write(UInt16(1))
        write(UInt16(1))
        write(UInt32(rate))
        write(UInt32(rate * 2))
        write(UInt16(2))
        write(UInt16(16))
        data.append(contentsOf: "data".utf8)
        write(UInt32(x.count * 2))
        let loudest = x.reduce(0) { max($0, abs($1)) }
        let scale = loudest > 0 ? peak * 32_767 / loudest : 0
        for sample in x { write(Int16(clamping: Int(sample * scale))) }
        return data
    }
}

@MainActor
final class PetView: NSView {
    weak var controller: Companion?
    var cel: Cel?
    var mirrored = false
    var look: Look?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        cel?.draw(in: ctx, bounds: bounds, mirrored: mirrored, look: look)
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event) }
        else { controller?.beginDrag() }
    }
    override func mouseDragged(with event: NSEvent) { controller?.drag() }
    override func mouseUp(with event: NSEvent) { controller?.releaseCat() }
    override func rightMouseDown(with event: NSEvent) {
        guard let controller else { return }
        NSMenu.popUpContextMenu(controller.makeMenu(), with: event, for: self)
    }
}

@MainActor
final class Companion: NSObject, NSApplicationDelegate {
    private let atlas: Atlas
    private var pet: Pet
    private let view = PetView()
    private let panel: NSPanel
    private var status: NSStatusItem!
    private var pulse: Timer?
    private var previous = ProcessInfo.processInfo.systemUptime
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var dragging = false
    private var lastFrame: CGRect = .null
    private var passThrough = true
    private var nextWindowCheck: TimeInterval = 0
    private let voice = Voice()
    private var sounds = true

    // Only consulted for a window climb. Ignore the cat, desktop, menu
    // and floating panels. No window titles or screen images are used.
    private func windowEdges() -> [WindowEdge] {
        guard let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                     kCGNullWindowID) as? [[String:Any]] else { return [] }
        return list.compactMap { item in
            guard let id = item[kCGWindowNumber as String] as? CGWindowID,
                  let pid = item[kCGWindowOwnerPID as String] as? pid_t,
                  pid != ProcessInfo.processInfo.processIdentifier,
                  item[kCGWindowLayer as String] as? Int == 0,
                  (item[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let dict = item[kCGWindowBounds as String] as? [String: Any],
                  let q = CGRect(dictionaryRepresentation: dict as CFDictionary),
                  q.width > 0, q.height > 0 else { return nil }
            let frame = CGRect(x: q.minX, y: primary.frame.maxY - q.maxY, width: q.width, height: q.height)
            return WindowEdge(id: id, bounds: frame)
        }
    }

    init(_ atlas: Atlas, on screen: NSScreen) {
        self.atlas = atlas
        pet = Pet(area: screen.visibleFrame)
        panel = NSPanel(contentRect: pet.rect, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.title = Pet.name
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.contentView = view
        view.controller = self
        view.setAccessibilityLabel("\(Pet.name) the cat. Click to pet, drag to park, or right-click for controls.")
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let paw = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: Pet.name) {
            paw.isTemplate = true
            status.button?.image = paw
        } else {
            status.button?.title = "Paws"
        }
        status.button?.toolTip = "\(Pet.name) — Pet her, try Tricks, or change how she follows you"
        status.menu = makeMenu()
        display(NSEvent.mouseLocation)
        panel.orderFrontRegardless()
        scheduleTimer()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        let center = CGPoint(x: pet.x, y: pet.rect.midY)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            pet.setArea(screen.visibleFrame)
        } else if let main = NSScreen.main {
            pet.setArea(main.visibleFrame, centered: true)
        }
        display(NSEvent.mouseLocation)
    }

    private func scheduleTimer() {
        let interval = pet.pose.moving ? 1.0 / 60 : 1.0 / 20
        guard pulse?.timeInterval != interval else { return }
        pulse?.invalidate()
        let timer = Timer.scheduledTimer(timeInterval: interval, target: self, selector: #selector(step),
                                         userInfo: nil, repeats: true)
        timer.tolerance = interval * 0.12
        pulse = timer
    }

    @objc private func step() {
        let now = ProcessInfo.processInfo.systemUptime
        let delta = min(0.08, max(0, now - previous))
        previous = now
        let pointer = NSEvent.mouseLocation
        // Her face follows the purr she's making. If something else catches
        // her attention, the purr fades away with it.
        if pet.pose.purring {
            if let left = voice.purrLeft { pet.purrLeft = left }
        } else if voice.isPurring {
            voice.stop(fade: 0.3)
        }
        if dragStart == nil {
            let wasSleeping = pet.resting
            if let ledge = pet.trip?.window, now >= nextWindowCheck {
                nextWindowCheck = now + 0.25
                if !windowEdges().contains(ledge) { pet.comeDown() }
            }
            // Global coordinates also see movement into the Dock or another display.
            pet.observeActivity(at: now, mouse: pointer) {
                guard let anyInput = CGEventType(rawValue: UInt32.max) else { return .infinity }
                return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
            }
            if pet.chasing && !pet.area.contains(pointer),
               let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }),
               screen.visibleFrame != pet.area {
                // Enter a new display from the nearest edge in global coordinates.
                pet.setArea(screen.visibleFrame)
            }
            let meowing = pet.pose == .meow
            pet.tick(delta, pointer: (pet.chasing || pet.area.contains(pointer)) ? pointer : nil)
            // After a stroke, the purr begins as soon as she closes her mouth.
            if meowing && pet.pose == .love && sounds { voice.purr() }
            if wasSleeping != pet.resting { status.menu = makeMenu() }
        } else if NSEvent.pressedMouseButtons & 1 == 0 {
            // Restore normal hit testing if the release happened in another Space.
            dragStart = nil
            dragging = false
        } else if pet.pose.purring {
            pet.tick(delta, pointer: nil)
        }
        display(pointer)
        scheduleTimer()
    }

    private func display(_ pointer: CGPoint) {
        let frame = pet.rect
        if frame != lastFrame {
            if frame.size == lastFrame.size { panel.setFrameOrigin(frame.origin) }
            else { panel.setFrame(frame, display: false) }
            lastFrame = frame
        }
        let sprite = atlas.sprite(pet)
        let look = pet.eyeTracking && !sprite.eyes.isEmpty ? sprite.look(pet) : nil
        if view.cel?.image !== sprite.image || view.mirrored != pet.mirrored || view.look != look {
            view.look = look
            view.mirrored = pet.mirrored
            view.cel = sprite
            view.needsDisplay = true
        }
        // Let transparent pixels pass clicks through to the underlying app.
        let local = CGPoint(x: pointer.x - frame.minX, y: pointer.y - frame.minY)
        let ignore = dragStart == nil && (pet.passesClicks || !sprite.covers(local, scale: pet.scale, mirrored: pet.mirrored))
        if passThrough != ignore {
            panel.ignoresMouseEvents = ignore
            passThrough = ignore
        }
    }

    func beginDrag() {
        dragStart = (NSEvent.mouseLocation, panel.frame.origin)
        dragging = false
    }

    func drag() {
        guard let start = dragStart else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        guard dragging || dx * dx + dy * dy > 16 else { return }
        dragging = true
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
        pet.park(CGPoint(x: start.origin.x + dx, y: start.origin.y + dy),
                 in: screen?.visibleFrame ?? pet.area)
        display(mouse)
    }

    func releaseCat() {
        guard dragStart != nil else { return }
        dragStart = nil
        if !dragging { petCat() }
        dragging = false
        status.menu = makeMenu()
        display(NSEvent.mouseLocation)
    }

    private func petCat() {
        let meowing = pet.pose == .meow
        pet.stroke()
        guard sounds && !meowing else { return }
        if pet.pose == .love { voice.purr() } else { voice.meow() }
    }

    enum Command: Int {
        case petCat, play, leap, biscuits, loaf, nap, stay, chase, follow, home, eyes, hunting, small, medium, large, quit
        case groom, tilt, zoomies, climb, meow, sounds, roll, spin, yarn
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "Pocket Paws")
        menu.autoenablesItems = false
        func add(_ title: String, _ command: Command, checked: Bool = false, to target: NSMenu? = nil) {
            let item = NSMenuItem(title: title, action: #selector(performAction(_:)),
                                  keyEquivalent: command == .quit ? "q" : "")
            item.target = self
            item.tag = command.rawValue
            item.state = checked ? .on : .off
            (target ?? menu).addItem(item)
        }
        let heading = NSMenuItem(title: Pet.name, action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        add("Pet Lana", .petCat)
        add("Meow", .meow)
        add("Play", .play)
        add("Pounce", .leap)
        add("Make Biscuits", .biscuits)
        add("Loaf", .loaf)
        let tricks = NSMenu(title: "Tricks")
        tricks.autoenablesItems = false
        add("Groom", .groom, to: tricks)
        add("Tilt Head", .tilt, to: tricks)
        add("Zoomies", .zoomies, to: tricks)
        add("Climb a Window", .climb, to: tricks)
        add("Roll Over", .roll, to: tricks)
        add("Chase Her Tail", .spin, to: tricks)
        add("Play with Yarn", .yarn, to: tricks)
        menu.addItem(withTitle: tricks.title, action: nil, keyEquivalent: "").submenu = tricks
        add(pet.resting ? "Wake Up" : "Take a Nap", .nap)
        let idle = NSMenu(title: "Sleep After")
        for delay in SleepDelay.allCases {
            let item = idle.addItem(withTitle: delay.title, action: #selector(changeSleepDelay(_:)), keyEquivalent: "")
            item.tag = delay.rawValue
            item.target = self
            item.state = pet.sleepDelay == delay ? .on : .off
        }
        menu.addItem(withTitle: idle.title, action: nil, keyEquivalent: "").submenu = idle
        menu.addItem(.separator())
        add("Chase Cursor", .chase, checked: pet.behavior == .chase)
        add("Stay Here", .stay, checked: pet.behavior == .stay)
        add("Follow Along Bottom", .follow, checked: pet.behavior == .follow)
        add("Return to Screen Bottom", .home)
        menu.addItem(.separator())
        add("Eye Tracking", .eyes, checked: pet.eyeTracking)
        add("Hunting Mode", .hunting, checked: pet.hunting && pet.behavior == .chase)
        add("Sounds", .sounds, checked: sounds)
        let accessories = NSMenu(title: "Accessories")
        accessories.autoenablesItems = false
        for ribbon in [Ribbon.pink, .blue, .white, .none] {
            let item = accessories.addItem(withTitle: ribbon.title, action: #selector(changeRibbon(_:)), keyEquivalent: "")
            item.tag = ribbon.rawValue
            item.target = self
            item.state = pet.outfit.ribbon == ribbon ? .on : .off
        }
        accessories.addItem(.separator())
        for bell in [Bell.gold, .white, .none] {
            let item = accessories.addItem(withTitle: bell.title, action: #selector(changeBell(_:)), keyEquivalent: "")
            item.tag = bell.rawValue
            item.target = self
            item.state = pet.outfit.bell == bell ? .on : .off
        }
        menu.addItem(withTitle: accessories.title, action: nil, keyEquivalent: "").submenu = accessories
        let size = NSMenu(title: "Size")
        size.autoenablesItems = false
        add("Small", .small, checked: pet.scale == 1, to: size)
        add("Medium", .medium, checked: pet.scale == 2, to: size)
        add("Large", .large, checked: pet.scale == 3, to: size)
        menu.addItem(withTitle: "Size", action: nil, keyEquivalent: "").submenu = size
        menu.addItem(.separator())
        add("Quit Pocket Paws", .quit)
        return menu
    }

    @objc private func changeSleepDelay(_ sender: NSMenuItem) {
        guard let delay = SleepDelay(rawValue: sender.tag) else { return }
        pet.setSleepDelay(delay)
        status.menu = makeMenu()
        display(NSEvent.mouseLocation)
    }

    @objc private func changeRibbon(_ sender: NSMenuItem) {
        guard let ribbon = Ribbon(rawValue: sender.tag) else { return }
        pet.outfit.ribbon = ribbon
        status.menu = makeMenu()
        display(NSEvent.mouseLocation)
    }

    @objc private func changeBell(_ sender: NSMenuItem) {
        guard let bell = Bell(rawValue: sender.tag) else { return }
        pet.outfit.bell = bell
        status.menu = makeMenu()
        display(NSEvent.mouseLocation)
    }

    @objc private func performAction(_ sender: NSMenuItem) {
        guard let command = Command(rawValue: sender.tag) else { return }
        switch command {
        case .quit:
            NSApp.terminate(nil)
            return
        case .eyes:
            pet.eyeTracking.toggle()
        case .sounds:
            sounds.toggle()
            if !sounds { voice.stop() }
        case .meow:
            pet.meow()
            if sounds { voice.meow() }
        case .climb:
            pet.climb(windowEdges())
        case .zoomies:
            pet.zoomies()
        case .groom:
            pet.groom(fromMenu: true)
        case .tilt, .roll, .spin, .yarn:
            pet.manualNap = false
            pet.start(command == .tilt ? .tilt : command == .roll ? .flop : command == .spin ? .spin : .yarn)
        case .hunting:
            pet.hunting = !(pet.hunting && pet.behavior == .chase)
            pet.behavior = .chase
            pet.manualNap = false
            pet.start(.sit)
        case .small, .medium, .large:
            pet.scale = command == .small ? 1 : command == .medium ? 2 : 3
            if pet.trip != nil || pet.jumping || pet.pose.batting || pet.pose == .hunt { pet.start(.sit) }
            pet.constrain()
        case .nap:
            if pet.resting { pet.wakeUp() }
            else { pet.goToSleep(manual: true) }
        case .biscuits, .loaf:
            pet.settle(knead: command == .biscuits, fromMenu: true)
        case .petCat: petCat()
        case .play, .leap:
            pet.manualNap = false
            pet.start(command == .play ? .play : .leap)
        case .stay, .chase, .follow, .home:
            pet.manualNap = false
            pet.start(.sit)
            if command == .home || command == .follow {
                let mouse = NSEvent.mouseLocation
                let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
                pet.setArea(screen?.visibleFrame ?? pet.area, centered: command == .home)
                pet.base = pet.area.minY
                pet.behavior = command == .follow && pet.behavior != .follow ? .follow : .wander
            } else {
                let next: Roaming = command == .chase ? .chase : .stay
                pet.behavior = pet.behavior == next ? (next == .chase ? .stay : .chase) : next
            }
        }
        display(NSEvent.mouseLocation)
        status.menu = makeMenu()
    }
}

// This path intentionally avoids starting NSApplication so it can run headless.
func selfTest(_ atlas: Atlas) throws {
    func check(_ pass: Bool, _ message: String) throws {
        if !pass { throw Failure(message) }
    }
    let screen = CGRect(x: 0, y: 70, width: 1440, height: 810)
    let other = CGRect(x: -1220, y: -200, width: 1220, height: 720)
    var pet = Pet(area: screen)
    for pose in Pose.allCases {
        for outfit in Outfit.allCases {
            pet.outfit = outfit
            pet.start(pose)
            for frame in 0..<8 {
                pet.elapsed = (Double(frame) + 0.5) * pose.period / 8
                try check(pose.frame(pet.elapsed) == frame, "Incorrect frame selection for \(pose)")
                let cel = atlas.sprite(pet)
                if pose == .sleep || pose == .caught || pose == .knead || (pose == .sit && frame == 6)
                    || (pose == .groom && (1...6).contains(frame)) || (pose == .perch && frame == 6)
                    || (pose == .loaf && frame == 5) || (pose == .tuck && (2...5).contains(frame))
                    || pose == .purr || (pose == .love && frame > 0) || (pose == .blink && frame < 7)
                    || pose == .yarn || pose == .spin || pose == .belly || (pose == .look && (1...6).contains(frame))
                    || (pose == .flop && frame > 0) || ((pose == .shake || pose == .righted) && frame < 7) {
                    try check(cel.eyes.isEmpty, "Closed eyes were overwritten")
                } else if pose == .hunt || pose == .miss || pose == .sit || pose.settling || pose == .rise
                            || pose == .perch || pose == .climb || pose == .tilt || pose == .groom || pose == .meow
                            || pose.purring || pose.rolling || pose == .look || pose == .shake {
                    try check(cel.eyes.count == 2 && cel.eyes.allSatisfy { $0.directions.count == 15 },
                              "Missing eye locations")
                }
                try check(!cel.covers(.zero, scale: 2, mirrored: false), "Opaque corner in \(pose)")
                guard let i = cel.mask.firstIndex(where: { $0 > 128 }) else { throw Failure("Empty sprite") }
                let p = CGPoint(x: (i % 112) * 2 + 1, y: (87 - i / 112) * 2 + 1)
                try check(cel.covers(p, scale: 2, mirrored: false) &&
                          cel.covers(CGPoint(x: 224 - p.x, y: p.y), scale: 2, mirrored: true),
                          "Hit test failed for \(pose)")
            }
        }
    }
    pet = Pet(area: screen)
    try check(pet.outfit == Outfit(ribbon: .white, bell: .white), "She doesn't start in her white ribbon and white bell")
    let looks = Outfit.allCases.map { outfit -> Data? in
        pet.outfit = outfit
        return atlas.sprite(pet).image.dataProvider?.data as Data?
    }
    try check(!looks.contains(nil) && Set(looks).count == Outfit.allCases.count, "Two accessory choices look the same")
    for scale in 1...3 {
        pet = Pet(area: screen)
        pet.scale = CGFloat(scale)
        try check(pet.chasing && pet.hunting && pet.eyeTracking, "Hunting defaults missing")
        for sign: CGFloat in [1,-1] {
            var watcher = Pet(area: screen)
            watcher.facing = sign
            watcher.x = screen.midX
            watcher.base = screen.midY - watcher.size.height/2
            let rest = watcher.rect
            let rightward = CGPoint(x: screen.maxX - 1, y: rest.midY)
            watcher.tick(0.05, pointer: rightward)
            let look = atlas.sprite(watcher).look(watcher)
            try check(look.x == (watcher.mirrored ? -2 : 2) && watcher.rect == rest && watcher.pose == .sit,
                      "Eyes failed to lead movement")
            watcher.behavior = .stay
            for y in [screen.maxY - 1,screen.minY + 1] {
                for _ in 0..<7 { watcher.tick(0.03, pointer: CGPoint(x: rest.midX, y: y)) }
                try check(atlas.sprite(watcher).look(watcher).y == (y > screen.midY ? 1 : -1),
                          "Vertical eye tracking failed")
            }
            watcher.eyeTracking = false
            watcher.tick(0.05, pointer: rightward)
            try check(watcher.focus == nil && watcher.rect == rest, "Gaze toggle or parked position failed")
        }
        for display in [screen, other] {
            pet.setArea(display, centered: true)
            let vertical = CGPoint(x: display.midX, y: display.maxY - 15)
            let diagonal = CGPoint(x: display.minX + 24, y: display.minY + 12)
            for target in [vertical, diagonal, CGPoint(x: display.midX, y: display.midY)] {
                let origin = pet.rect
                var ran = false
                // Leave time for the bonus lap following three successful catches.
                for n in 0..<300 {
                    pet.tick(n % 5 == 0 ? 0.075 : 1.0/60, pointer: target)
                    ran = ran || pet.pose == .run
                    try check(display.contains(pet.rect), "Chase left the visible area")
                    if pet.pose.batting || pet.trip != nil {
                        try check(pet.passesClicks, "Paw or sprint blocked a click")
                    } else {
                        try check(hypot(pet.rect.midX - target.x, pet.rect.midY - target.y) >= pet.clearance - 1,
                                  "Cursor clearance failed")
                    }
                }
                try check(ran && pet.pose == .sit, "Did not run and settle")
                if target == vertical {
                    try check(pet.rect.midX == origin.midX && pet.rect.midY > origin.midY, "Vertical tracking failed")
                } else if target == diagonal {
                    try check(pet.rect.midX < origin.midX && pet.rect.midY < origin.midY, "Diagonal tracking failed")
                }
                let parked = pet.rect
                for i in 0..<60 {
                    pet.tick(0.05, pointer: CGPoint(x: target.x + CGFloat(i % 4), y: target.y))
                }
                try check(parked == pet.rect && pet.pose == .sit, "Jitter at rest")
            }
        }
        // Check the rendered wrist location independently for each angle,
        // including reflected artwork and the two-paw catch.
        let angles: [(CGFloat, CGFloat, Pose)] = [
            (1,0,.swat), (-1,0,.swat), (0,1,.reach), (1,1,.reach),
            (-1,1,.reach), (1,-1,.scoop), (-1,-1,.scoop), (0,-1,.clasp)
        ]
        for (ax,ay,action) in angles {
            var hunter = Pet(area: screen)
            hunter.scale = CGFloat(scale)
            hunter.x = screen.midX
            hunter.base = screen.midY - hunter.size.height / 2
            let rest = hunter.rect
            let r = hunter.clearance / hypot(ax,ay)
            let cursor = CGPoint(x: rest.midX + ax*r, y: rest.midY + ay*r)
            hunter.tick(0.02, pointer: cursor)
            try check(hunter.pose == .hunt && hunter.passesClicks, "Crouch did not start")
            for _ in 0..<30 { hunter.tick(0.02, pointer: cursor) }
            try check(hunter.pose == action, "Incorrect paw selection")
            var nearMiss = hunter
            let missPoint = CGPoint(x: cursor.x + 20 * hunter.scale, y: cursor.y)
            for _ in 0..<34 { nearMiss.tick(0.02, pointer: missPoint) }
            try check(nearMiss.pose == .miss && nearMiss.passesClicks, "Near miss reported as a catch")
            for _ in 0..<17 {
                hunter.tick(0.02, pointer: cursor)
                try check(hunter.passesClicks && screen.contains(hunter.rect), "Unsafe swipe")
            }
            let tip = action.pad!
            let pad = CGPoint(x: hunter.rect.minX + (hunter.mirrored ? tile.width - tip.x : tip.x) * hunter.scale,
                              y: hunter.rect.minY + tip.y * hunter.scale)
            try check(hunter.pose.frame(hunter.elapsed) == 4 && hypot(pad.x-cursor.x, pad.y-cursor.y) < 1,
                      "Paw missed the target")
            let local = CGPoint(x: pad.x-hunter.rect.minX, y: pad.y-hunter.rect.minY)
            try check(atlas.sprite(hunter).covers(local, scale: hunter.scale, mirrored: hunter.mirrored),
                      "Empty pixel at paw contact")
            for _ in 0..<17 { hunter.tick(0.02, pointer: cursor) }
            try check(hunter.pose == .caught && hunter.passesClicks, "Catch reaction missing")
            for _ in 0..<100 { hunter.tick(0.02, pointer: cursor) }
            try check(hunter.pose == .sit && hunter.rect == rest && !hunter.passesClicks, "Repeated swipe or drifting")
            for _ in 0..<2 { hunter.tick(0.02, pointer: CGPoint(x: rest.midX - ax*r, y: rest.midY - ay*r)) }
            try check(hunter.pose == .hunt, "Hunt did not rearm")
            for _ in 0..<66 { hunter.tick(0.02, pointer: CGPoint(x: 20, y: 100)) }
            try check(hunter.pose == .miss, "Escaping cursor counted as a hit")
            for _ in 0..<40 { hunter.tick(0.02, pointer: CGPoint(x: 20, y: 100)) }
            try check(hunter.pose == .run, "Did not chase an escaping cursor")
        }
        var edge = Pet(area: screen)
        edge.scale = CGFloat(scale)
        edge.x = edge.left
        let corner = CGPoint(x: screen.minX + 1, y: screen.minY + 1)
        for _ in 0..<65 {
            edge.tick(0.02, pointer: corner)
            try check(screen.contains(edge.rect), "Crouch or pounce clipped at corner")
        }
        try check(edge.pose == .miss, "Unreachable cursor at display edge counted as caught")
        var simple = Pet(area: screen)
        simple.hunting = false
        simple.tick(0.02, pointer: CGPoint(x: simple.x - simple.clearance, y: simple.rect.midY))
        try check(simple.pose == .swat, "Disabling the crouch should keep basic swipes")
        pet.setArea(screen, centered: true)
        for x in [screen.maxX, screen.minX, screen.maxX] {
            let initialX = pet.x
            for _ in 0..<9 { pet.tick(0.02, pointer: CGPoint(x: x, y: screen.midY)) }
            try check((pet.x - initialX) * (x - initialX) > 0, "Direction reversal failed")
        }
        pet.manualNap = true
        pet.start(.sleep)
        let bed = pet.rect
        pet.tick(2, pointer: .zero)
        try check(pet.pose == .sleep && pet.rect == bed, "Cursor interrupted manual nap")
        pet.manualNap = false
        pet.start(.sit)
        pet.setArea(screen, centered: true)
        pet.start(.leap)
        pet.tick(Pose.leap.period / 2, pointer: nil)
        try check(pet.lift == CGFloat(49 * scale), "Jump height check failed")
        pet.tick(Pose.leap.period / 2, pointer: nil)
        try check(pet.lift == 0 && pet.pose == .sit, "Landing check failed")
        pet.park(CGPoint(x: -510, y: -70), in: other)
        let parked = pet.rect
        for _ in 0..<4000 {
            pet.tick(0.05, pointer: CGPoint(x: other.maxX, y: other.maxY))
            try check(pet.rect == parked && other.contains(pet.rect), "Cat moved after drop")
        }
        pet.manualNap = true
        pet.start(.sleep)
        pet.tick(60, pointer: nil)
        try check(pet.pose == .sleep, "Cat woke during a requested nap")
        pet.manualNap = false
        pet.behavior = .follow
        pet.start(.sit)
        for _ in 0..<1100 { pet.tick(0.025, pointer: CGPoint(x: other.minX, y: 0)) }
        try check(pet.x == pet.left && pet.pose == .sit, "Follow check failed")
        pet.behavior = .wander
        pet.setArea(screen, centered: true)
        pet.start(.sit)
        for _ in 0..<20000 {
            pet.tick(0.04, pointer: nil)
            try check(screen.contains(pet.rect), "Cat left the display during \(pet.pose)")
        }
    }
    // A circle works in both directions and at both timer rates. Ordinary
    // back-and-forth pointer motion must not be mistaken for a circle.
    for sign: CGFloat in [1,-1] {
        for frequency in [20,60] {
            var curious = Pet(area: screen)
            curious.behavior = .stay
            var tilted = false
            for i in 0...frequency {
                let t = Double(i) / Double(frequency)
                let angle = sign * t * 2 * .pi
                let p = CGPoint(x: 375 + 60*cos(angle), y: 410 + 49*sin(angle))
                curious.observeActivity(at: t, mouse: p) { 0 }
                curious.tick(1.0/Double(frequency), pointer: p)
                tilted = tilted || curious.pose == .tilt
            }
            try check(tilted && curious.behavior == .stay, "Circle did not trigger curiosity")
            curious.tick(2, pointer: nil)
            try check(curious.pose == .sit, "Stuck in head tilt")
        }
    }
    var line = CircleGesture()
    for i in 0..<250 {
        let p = CGPoint(x: 100 + 75*cos(Double(i)*0.18), y: 400 + Double(i%4))
        try check(!line.add(p, at: Double(i)/60), "Back and forth mistaken for a circle")
    }
    var washer = Pet(area: screen)
    washer.setSleepDelay(.never)
    let anchor = CGPoint(x: washer.rect.midX, y: washer.rect.midY)
    var washing = false
    for i in 0...850 {
        washer.observeActivity(at: Double(i)/20, mouse: anchor) { 0 }
        washer.tick(0.05, pointer: anchor)
        washing = washing || washer.pose == .groom
    }
    try check(washing && washer.pose == .groom, "Idle grooming did not follow biscuits")
    washer.observeActivity(at: 43, mouse: .zero) { 0 }
    try check(washer.pose == .sit, "Couldn't interrupt idle grooming")
    washer.groom(fromMenu: true)
    washer.observeActivity(at: 44, mouse: anchor) { 0 }
    washer.tick(2, pointer: anchor)
    try check(washer.pose == .groom, "Couldn't finish a requested wash")
    washer.tick(1.62, pointer: anchor)
    try check(washer.pose == .sit, "Grooming didn't finish")

    var streak = Pet(area: screen)
    let home = streak.rect
    for i in 0...2 {
        let cursor = CGPoint(x: home.midX + (i == 1 ? streak.clearance : -streak.clearance), y: home.midY)
        for _ in 0..<130 { streak.tick(0.02, pointer: cursor) }
        try check((streak.trip != nil) == (i == 2), "Zoomies triggered at wrong catch count")
    }
    for _ in 0..<130 { streak.tick(0.02, pointer: nil) }
    try check(streak.trip == nil && streak.rect == home && streak.chasing, "Failed to resume after zoomies")

    for area in [screen, other] {
        for size: CGFloat in [1,2,3] {
            let w = WindowEdge(id: 12, bounds: CGRect(x: area.midX - 175, y: area.minY + 10,
                                                    width: 350, height: 365))
            for side: CGFloat in [-1,1] {
                var climber = Pet(area: area)
                climber.behavior = .stay
                climber.scale = size
                climber.x = area.midX + side * area.width/4
                climber.constrain()
                let home = climber.rect
                climber.climb([w])
                var sawClimb = false, sawPerch = false
                for _ in 0..<240 {
                    if climber.trip == nil { break }
                    try check(area.contains(climber.rect) && climber.passesClicks, "Unsafe climb")
                    if climber.pose == .climb {
                        sawClimb = true
                        let gripX = climber.x + (climber.mirrored ? -48 : 48)*size
                        try check(abs(gripX - (side < 0 ? w.bounds.minX : w.bounds.maxX)) < 1,
                                  "Climbing against the wrong edge")
                        var interrupted = climber
                        interrupted.comeDown()
                        interrupted.tick(0.7, pointer: nil)
                        try check(interrupted.rect == home && interrupted.trip == nil, "Lost window stranded the cat")
                    }
                    if climber.pose == .perch {
                        sawPerch = true
                        try check(abs(climber.base + 13*size - w.bounds.maxY) < 1, "Perch slipped off sill")
                        var interrupted = climber
                        interrupted.behavior = .follow
                        interrupted.groom(fromMenu: true)
                        try check(interrupted.trip == nil && interrupted.rect == home,
                                  "New activity stranded the cat on a window")
                    }
                    climber.tick(0.04,pointer: nil)
                }
                try check(sawClimb && sawPerch && climber.rect == home && climber.trip == nil,
                          "Climb or return failed")
                for windows in [[], [WindowEdge(id: 13, bounds: area)]] {
                    climber.climb(windows)
                    var scaledSide = false
                    for _ in 0..<160 {
                        if climber.trip == nil { break }
                        scaledSide = scaledSide || climber.pose == .climb
                        try check(area.contains(climber.rect) && climber.pose != .perch, "Perched beyond a full screen")
                        climber.tick(0.05,pointer: nil)
                    }
                    try check(scaledSide && climber.rect == home, "Screen-edge fallback failed")
                }
                climber.zoomies()
                var turns = 0, wasFacing = climber.facing
                for _ in 0..<80 {
                    if climber.trip == nil { break }
                    if wasFacing != climber.facing { turns += 1 }
                    wasFacing = climber.facing
                    try check(area.contains(climber.rect) && climber.passesClicks, "Unsafe zoomies")
                    climber.tick(0.04, pointer: nil)
                }
                try check(turns >= 3 && climber.trip == nil && climber.rect == home && climber.behavior == .stay, "Zoomie path failed")
            }
        }
    }
    let ledge = WindowEdge(id: 1, bounds: CGRect(x: 450,y: 130,width: 520,height: 420))
    let dialog = WindowEdge(id: 2, bounds: CGRect(x: 420,y: 470,width: 110,height: 140))
    let freeEdge = Climb.choose([dialog, ledge], area: screen, scale: 2, x: 380)
    try check(freeEdge?.direction == -1 && freeEdge?.window == ledge, "Climbed behind a dialog")
    for i in Voice.meows.indices {
        let call = try AVAudioPlayer(data: Voice.meow(i))
        try check(abs(call.duration - Voice.meows[i].length) < 0.01 && call.duration < Pose.meow.period,
                  "A meow lasts longer than her mouth moves")
    }
    let purr = try AVAudioPlayer(data: Voice.purr())
    try check(abs(purr.duration - Voice.purrLength) < 0.01 && purr.numberOfChannels == 1, "Purr failed to decode")
    var friend = Pet(area: screen)
    friend.behavior = .stay
    let spot = friend.rect
    friend.stroke()
    friend.tick(0.5, pointer: nil)
    friend.stroke()
    try check(friend.pose == .meow && friend.elapsed == 0.5, "A second click restarted the meow")
    friend.tick(0.4, pointer: nil)
    try check(friend.pose == .love, "Purr did not follow the meow")
    // Her face has to last as long as her purr, however she's petted.
    func listen(to cat: inout Pet, pointer: CGPoint?) throws {
        let place = cat.rect
        var stages = [Pose]()
        while cat.purrLeft > 0 {
            if stages.last != cat.pose { stages.append(cat.pose) }
            try check(cat.pose.purring && cat.rect == place, "Her face went blank halfway through a purr")
            try check(atlas.sprite(cat).eyes.isEmpty || (cat.pose == .love && cat.elapsed < 0.2),
                      "She stared through her purr")
            cat.tick(0.05, pointer: pointer)
        }
        try check(stages == [.love, .purr, .blink] && cat.pose == .blink, "Purred out of order: \(stages)")
        cat.tick(Pose.blink.period, pointer: pointer)
        try check(cat.pose == .sit && cat.rect == place, "Didn't settle after purring")
    }
    var petted = friend
    try listen(to: &petted, pointer: nil)
    petted.stroke()
    try check(petted.pose == .meow, "She forgot to meow the next time")
    for wait in [0.2, 1.9, 3.1, 4.4, 5.2] {
        petted = friend
        for _ in 0..<Int((wait * 20).rounded()) { petted.tick(0.05, pointer: nil) }
        let before = petted.purrLeft
        petted.stroke()
        let breaths = (petted.purrLeft - before) / Voice.cycle
        try check(petted.pose == .love && petted.purrLeft >= 2.5, "Petting a purring cat didn't keep her going")
        try check(before == 0 || abs(breaths - breaths.rounded()) < 0.001, "The purr lost its rhythm")
        try listen(to: &petted, pointer: nil)
    }
    petted = friend
    petted.tick(2, pointer: nil)
    petted.park(petted.rect.offsetBy(dx: -200, dy: 90).origin, in: screen)
    try check(petted.pose == .purr && petted.purrLeft > 0, "Picking her up stopped the purr")
    petted.start(.play)
    try check(petted.purrLeft == 0, "Kept purring while doing something else")
    // A cursor that wanders off has to wait until she's finished.
    var basking = Pet(area: screen)
    basking.stroke()
    basking.tick(0.9, pointer: nil)
    let away = CGPoint(x: screen.minX + 40, y: screen.maxY - 40)
    try listen(to: &basking, pointer: away)
    for _ in 0..<10 { basking.tick(0.04, pointer: away) }
    try check(basking.pose.moving, "Forgot about the cursor after purring")
    friend.start(.sit)
    friend.meow()
    friend.tick(0.9, pointer: nil)
    try check(friend.pose == .sit && friend.rect == spot, "Meow from the menu changed more than her mouth")

    // A simulated monotonic clock can cross long quiet intervals without
    // running a timer or sending any input to the user's desktop.
    let stationary = CGPoint(x: screen.midX, y: screen.midY)
    let moved = CGPoint(x: stationary.x + 1, y: stationary.y)
    for behavior: Roaming in [.chase, .stay, .follow, .wander] {
        var baker = Pet(area: screen)
        baker.behavior = behavior
        baker.setSleepDelay(.halfMinute)
        let start = baker.rect
        baker.observeActivity(at: 0, mouse: stationary) { 0 }
        baker.observeActivity(at: 9.99, mouse: stationary) { 0 }
        try check(baker.pose == .sit, "Started kneading too soon")
        baker.observeActivity(at: 10, mouse: stationary) { 0 }
        for stage: Pose in [.knead, .tuck, .loaf] {
            try check(baker.pose == stage && baker.rect == start && !baker.resting,
                      "Unexpected idle pose, location or sleep state during \(stage)")
            var interrupted = baker
            interrupted.tick(interrupted.duration * 0.6, pointer: stationary)
            interrupted.observeActivity(at: 20, mouse: moved) { 0 }
            if interrupted.pose == .rise { interrupted.tick(0.41, pointer: moved) }
            try check(interrupted.pose == .sit && interrupted.behavior == behavior,
                      "Pointer did not interrupt automatic \(stage)")
            if behavior == .chase {
                for _ in 0..<10 { interrupted.tick(0.04, pointer: moved) }
                try check(interrupted.x < start.midX, "Failed to resume the chase")
            }
            baker.tick(baker.duration, pointer: stationary)
        }
        try check(baker.pose == .rise && baker.rect == start, "Did not untuck in place")
        baker.tick(0.41, pointer: stationary)
        baker.observeActivity(at: 29.99, mouse: stationary) { 29.99 }
        try check(baker.pose == .sit, "Repeated kneading during one pause")
        baker.observeActivity(at: 30, mouse: stationary) { 30 }
        try check(baker.pose == .doze, "Biscuits delayed automatic sleep")

        for knead in [false, true] {
            baker.goToSleep(manual: true)
            baker.settle(knead: knead, fromMenu: true)
            for n in 0..<200 {
                let cursor = n % 2 == 0 ? moved : stationary
                baker.observeActivity(at: 31 + Double(n)*0.04, mouse: cursor) { 0 }
                baker.tick(0.04, pointer: cursor)
                if n == 0 { try check(baker.pose == (knead ? .knead : .tuck), "Wrong menu action") }
            }
            try check(baker.pose == .loaf && !baker.manualNap && baker.behavior == behavior &&
                      baker.rect == start, "Cursor interrupted a requested loaf")
            baker.tick(baker.duration, pointer: moved)
            baker.tick(0.41, pointer: moved)
            try check(baker.pose == .sit && baker.behavior == behavior, "Menu pose held indefinitely")
        }

        var sleeper = Pet(area: screen)
        sleeper.behavior = behavior
        sleeper.eyeTracking = false
        let origin = sleeper.rect
        sleeper.observeActivity(at: 0, mouse: stationary) { 500 }
        sleeper.observeActivity(at: 119.99, mouse: stationary) { 500 }
        try check(!sleeper.resting, "Fell asleep before two minutes")
        sleeper.observeActivity(at: 120, mouse: stationary) { 8 }
        sleeper.observeActivity(at: 231.99, mouse: stationary) { 119.99 }
        try check(!sleeper.resting, "Recent non-pointer input didn't postpone sleep")
        sleeper.observeActivity(at: 232, mouse: stationary) { 120 }
        try check(sleeper.pose == .doze && !sleeper.manualNap, "Missing automatic yawn")
        sleeper.tick(1.5, pointer: stationary)
        try check(sleeper.pose == .sleep && sleeper.rect == origin, "Failed to curl up in place")
        for i in 1...360 {
            sleeper.observeActivity(at: 234 + Double(i), mouse: stationary) { 500 }
            sleeper.tick(1, pointer: stationary)
        }
        try check(sleeper.pose == .sleep && sleeper.elapsed > 350 && sleeper.rect == origin,
                  "Unprompted wake or frozen sleeping animation")
        let wakeAt = behavior == .stay ? CGPoint(x: -1, y: 0) : moved
        sleeper.observeActivity(at: 595, mouse: wakeAt) { 800 }
        try check(sleeper.pose == .wake && atlas.sprite(sleeper).eyes.count == 2,
                  "First cursor movement did not open both eyes")
        sleeper.tick(0.6, pointer: wakeAt)
        try check(sleeper.pose == .sit && sleeper.behavior == behavior && sleeper.rect == origin,
                  "Wake changed position or roaming mode")
        sleeper.goToSleep(manual: true)
        sleeper.tick(2, pointer: stationary)
        sleeper.observeActivity(at: 596, mouse: .zero) { 0 }
        sleeper.tick(800, pointer: .zero)
        try check(sleeper.pose == .sleep && sleeper.manualNap, "Mouse disturbed deliberate nap")
        sleeper.wakeUp()
        try check(!sleeper.manualNap && sleeper.pose == .wake, "Manual wake failed")
    }
    // Left alone, she keeps busy without ever getting in your way.
    for behavior: Roaming in [.chase, .follow] {
        for typing in [true, false] {
            let label = "\(behavior), \(typing ? "typing" : "hands off")"
            var lana = Pet(area: screen)
            lana.behavior = behavior
            lana.setSleepDelay(.never)
            let cursor = CGPoint(x: 620, y: 500)
            let elsewhere = CGPoint(x: 200, y: 760)
            var spot: CGRect?, seen = [Pose: Int](), last = lana.pose, ideas = [Pose](), satSince = 0.0, strolls = 0
            for n in 0..<12_000 {
                let now = Double(n) / 20
                let before = lana
                lana.observeActivity(at: now, mouse: cursor) { typing ? 0.5 : now }
                if lana.onAWhim && !before.onAWhim {
                    ideas.append(lana.pose)
                    if lana.trip != nil { strolls += 1 }
                    // Catch her at any point. She stops where she is and goes after the cursor.
                    var called = lana
                    var later = now
                    for _ in 0..<Int.random(in: 1...90) where called.onAWhim {
                        later += 0.05
                        called.observeActivity(at: later, mouse: cursor) { typing ? 0.5 : later }
                        called.tick(0.05, pointer: cursor)
                    }
                    if called.onAWhim {
                        let place = called.rect
                        called.observeActivity(at: later + 0.05, mouse: elsewhere) { 0 }
                        try check(called.trip == nil && called.rect == place, "She jumped when interrupted (\(label))")
                        for _ in 0..<18 { called.tick(0.05, pointer: elsewhere) }
                        try check(called.pose.moving && called.x < place.midX, "Ignored the cursor for too long (\(label))")
                    }
                }
                lana.tick(0.05, pointer: cursor)
                try check(screen.contains(lana.rect) && !lana.resting, "Left the screen or fell asleep (\(label))")
                if let trip = lana.trip, lana.pose == .walk || lana.pose == .look {
                    try check(abs(lana.x - cursor.x) >= abs(trip.home.x - cursor.x) - 1, "Walked across the cursor")
                }
                if lana.pose != last { seen[lana.pose, default: 0] += 1; last = lana.pose; satSince = now }
                if lana.pose == .sit {
                    if now > 10 { spot = spot ?? lana.rect }
                    try check(now - satSince < 17, "Sat around for too long (\(label))")
                }
                if let spot, typing || lana.pose == .sit {
                    try check(lana.rect == spot, "Didn't stay in her spot (\(label))")
                }
            }
            for idea: Pose in [.look, .shake, .tilt, .stretch, .play, .yarn, .spin, .flop, .belly, .righted, .knead, .groom] {
                try check(seen[idea, default: 0] > 0, "Never thought of \(idea) (\(label))")
            }
            try check((strolls > 0) == !typing, "Strolls happened at the wrong time (\(label))")
            try check(zip(ideas, ideas.dropFirst()).allSatisfy { $0 != $1 }, "Did the same thing twice in a row")
            try check((3...4).contains(seen[.knead, default: 0]), "Biscuits weren't a few minutes apart")
        }
        for _ in 0..<20 {
            var tired = Pet(area: screen)
            tired.behavior = behavior
            for n in 0..<2_400 {
                tired.observeActivity(at: Double(n) / 20, mouse: stationary) { Double(n) / 20 }
                tired.tick(0.05, pointer: stationary)
            }
            try check(!tired.resting && tired.trip == nil, "She was busy at bedtime")
            tired.observeActivity(at: 120, mouse: stationary) { 120 }
            try check(tired.pose == .doze, "Missed her bedtime")
        }
    }
    // Parked or wandering, she amuses herself and the cursor doesn't stop her.
    for behavior: Roaming in [.stay, .wander] {
        var parked = Pet(area: screen)
        parked.behavior = behavior
        let spot = parked.rect
        var seen = Set<Pose>()
        for n in 0..<24_000 {
            parked.observeActivity(at: Double(n) / 20, mouse: n % 2 == 0 ? stationary : moved) { 0 }
            parked.tick(0.05, pointer: stationary)
            seen.insert(parked.pose)
            try check(screen.contains(parked.rect) && (behavior == .wander || parked.rect == spot), "Moved after she was parked")
        }
        try check(seen.isSuperset(of: [.look, .shake, .tilt, .stretch, .play, .yarn, .spin, .flop, .belly, .righted]),
                  "Bored while \(behavior)")
    }
    // Tricks you ask for run to the end, however much the cursor moves.
    for (trick, stages) in [(Pose.flop, [Pose.flop, .belly, .righted]), (.spin, [.spin, .shake]), (.yarn, [.yarn]), (.play, [.play])] {
        for behavior: Roaming in [.chase, .stay, .follow, .wander] {
            var performer = Pet(area: screen)
            performer.behavior = behavior
            performer.start(trick)
            var done = [Pose](), n = 0
            while performer.pose != .sit {
                if done.last != performer.pose { done.append(performer.pose) }
                n += 1
                performer.observeActivity(at: Double(n) / 20, mouse: n % 2 == 0 ? stationary : moved) { 0 }
                performer.tick(0.05, pointer: stationary)
            }
            try check(done == stages, "\(trick) was cut short: \(done)")
        }
    }
    // Her tail mustn't swap sides when she starts or finishes something.
    for behavior: Roaming in [.chase, .stay, .follow, .wander] {
        for sign: CGFloat in [1, -1] {
            var poser = Pet(area: screen)
            poser.behavior = behavior
            poser.facing = sign
            let seated = poser.mirrored
            for pose: Pose in [.look, .shake, .tilt, .play, .yarn, .spin, .flop, .belly, .righted, .knead, .tuck, .loaf, .rise, .groom, .meow, .love, .purr, .blink] {
                poser.start(pose)
                try check(poser.mirrored == seated, "Her tail swapped sides for \(pose)")
            }
            poser.start(.stretch)
            try check(poser.mirrored != seated, "Her tail swapped sides for a stretch")
        }
    }
    for delay in SleepDelay.allCases {
        var sleeper = Pet(area: screen)
        sleeper.setSleepDelay(delay)
        sleeper.observeActivity(at: 0, mouse: stationary) { 0 }
        let threshold = delay == .never ? 3600.0 : TimeInterval(delay.rawValue)
        sleeper.observeActivity(at: threshold, mouse: moved) { threshold }
        try check(!sleeper.resting, "Cursor movement lost to idle timeout")
        sleeper.observeActivity(at: threshold * 2, mouse: moved) { threshold }
        try check(sleeper.resting == (delay != .never), "Incorrect delay choice")
        sleeper.tick(0.1, pointer: moved)
        sleeper.observeActivity(at: threshold * 2 + 0.1, mouse: stationary) { 0 }
        try check(!sleeper.resting, "Unable to interrupt a yawn")
    }
    print("Pocket Paws OK • \(Pose.allCases.count * 8 * Outfit.allCases.count) sprites • 3 ribbons and 2 bells, grooming, circle gestures, zoomies, ledges, yarn, tail chasing, rolling over, strolls, 4 meows, purring, biscuits, loaf, idle timing, 4 modes, input deferral, cursor wake, manual naps, 15 gaze directions, 3 sizes, 2 displays, hunting and contact")
}

do {
    let args = CommandLine.arguments
    let test = args.dropFirst().first == "--self-test"
    let directory = test && args.count > 2 ? URL(fileURLWithPath: args[2], isDirectory: true)
        : (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("Frames")
    let atlas = try Atlas(directory: directory)
    if test {
        try selfTest(atlas)
    } else {
        try MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            guard let screen = NSScreen.main ?? NSScreen.screens.first else {
                throw Failure("No display is available.")
            }
            let companion = Companion(atlas, on: screen)
            app.delegate = companion
            withExtendedLifetime(companion) { app.run() }
        }
    }
} catch {
    FileHandle.standardError.write(Data("Pocket Paws: \(error)\n".utf8))
    exit(1)
}
