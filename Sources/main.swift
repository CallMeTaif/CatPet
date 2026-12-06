// CatPet: two little pixel cats that live on your Mac's desktop.
// They walk, run, jump, sit, nap, stretch, play, chase your mouse,
// visit each other, and react when you click or pick them up.

import AppKit
import ServiceManagement

// ---------- Settings you can change ----------

/// Names shown in the menu bar menu. Change these to your cats' real names.
let CAT_NAMES: [String: String] = ["eva": "Eva", "enel": "Enel"]

/// How big the cats are (each sprite pixel becomes this many screen points).
let SCALE: CGFloat = 3

// ---------- Sprites ----------

let FW: CGFloat = 40          // sprite frame width in pixels
let FH: CGFloat = 30          // sprite frame height in pixels
let FOOT_PAD: CGFloat = 2     // empty rows under the paws in each frame
let HEADROOM: CGFloat = 26    // space above the sprite for hearts

enum Anim: String, CaseIterable { case idle, walk, run, sit, sleep, jump, stretch, play }

struct SpriteSet {
    var frames: [Anim: [NSImage]] = [:]
    init(cat: String) {
        let base = Bundle.main.resourceURL!.appendingPathComponent("sprites")
        for a in Anim.allCases {
            var list: [NSImage] = []
            var i = 0
            while let img = NSImage(contentsOf: base.appendingPathComponent("\(cat)_\(a.rawValue)_\(i).png")) {
                list.append(img)
                i += 1
            }
            frames[a] = list
        }
    }
    func image(_ a: Anim, _ i: Int) -> NSImage? {
        guard let list = frames[a], !list.isEmpty else { return nil }
        return list[i % list.count]
    }
}

// ---------- The view that draws one cat ----------

@MainActor
final class CatView: NSView {
    weak var cat: Cat?
    var image: NSImage?
    var facingLeft = false
    var heartTicks = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current else { return }
        ctx.imageInterpolation = .none
        let r = NSRect(x: 0, y: 0, width: FW * SCALE, height: FH * SCALE)
        if let img = image {
            ctx.saveGraphicsState()
            if facingLeft {
                let t = NSAffineTransform()
                t.translateX(by: r.width, yBy: 0)
                t.scaleX(by: -1, yBy: 1)
                t.concat()
            }
            img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
            ctx.restoreGraphicsState()
        }
        if heartTicks > 0 {
            let rise = CGFloat(40 - heartTicks) * 0.6
            let alpha = min(1, CGFloat(heartTicks) / 12)
            let heart = NSAttributedString(string: "♥", attributes: [
                .font: NSFont.systemFont(ofSize: 20, weight: .bold),
                .foregroundColor: NSColor.systemPink.withAlphaComponent(alpha),
            ])
            let y = min(r.height - 30 + rise, bounds.height - 24)
            heart.draw(at: NSPoint(x: r.width / 2 + (facingLeft ? -18 : 6), y: y))
        }
    }

    override func mouseDown(with e: NSEvent) { cat?.mouseDown(e) }
    override func mouseDragged(with e: NSEvent) { cat?.mouseDragged(e) }
    override func mouseUp(with e: NSEvent) { cat?.mouseUp(e) }
}

// ---------- One cat ----------

enum Mode { case idle, walk, run, sit, sleep, stretch, play, chaseMouse, visitFriend, crouch, air, held }

@MainActor
final class Cat {
    let key: String
    let sprites: SpriteSet
    let window: NSPanel
    let view: CatView
    weak var friend: Cat?

    var x: CGFloat
    var y: CGFloat = 0
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var mode: Mode = .idle
    var modeTicks = 60
    var clock = 0
    var facingLeft = false
    let speed: CGFloat      // 1 = normal
    let sleepy: Int         // extra weight for naps

    // dragging
    var dragOffset = NSPoint.zero
    var dragMoved = false
    var lastMouse = NSPoint.zero
    var throwV = NSPoint.zero
    var pendingJumpVX: CGFloat = 0

    var w: CGFloat { FW * SCALE }

    init(key: String, startX: CGFloat, speed: CGFloat, sleepy: Int) {
        self.key = key
        self.sprites = SpriteSet(cat: key)
        self.x = startX
        self.speed = speed
        self.sleepy = sleepy
        let size = NSSize(width: FW * SCALE, height: FH * SCALE + HEADROOM)
        window = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isMovable = false
        view = CatView(frame: NSRect(origin: .zero, size: size))
        window.contentView = view
        view.cat = self
        facingLeft = Bool.random()
        y = currentScreen().visibleFrame.minY - FOOT_PAD * SCALE
        window.setFrameOrigin(NSPoint(x: x, y: y))
        window.orderFrontRegardless()
    }

    func currentScreen() -> NSScreen {
        let mid = NSPoint(x: x + w / 2, y: y + 10)
        return NSScreen.screens.first { $0.frame.contains(mid) } ?? NSScreen.screens.first!
    }

    var busy: Bool { mode == .held || mode == .air || mode == .crouch }

    func setMode(_ m: Mode, _ ticks: Int) {
        mode = m
        modeTicks = ticks
        clock = 0
    }

    // ----- main loop, 30 times a second -----
    func tick(mouse: NSPoint) {
        clock += 1
        if view.heartTicks > 0 { view.heartTicks -= 1 }

        if mode != .held {
            let vf = currentScreen().visibleFrame
            let ground = vf.minY - FOOT_PAD * SCALE
            let minX = vf.minX - 12, maxX = vf.maxX - w + 12

            if mode == .air || y > ground + 0.5 {
                if mode != .air { setMode(.air, 0) }
                vy -= 0.9
                x += vx
                y += vy
                if x < minX || x > maxX { vx = -vx * 0.5 }
                if vx != 0 { facingLeft = vx < 0 }
                if y <= ground {
                    y = ground; vy = 0; vx = 0
                    Bool.random() ? setMode(.sit, Int.random(in: 40...90)) : setMode(.idle, Int.random(in: 20...60))
                }
            } else {
                y = ground
                think(mouse: mouse, minX: minX, maxX: maxX)
                x += vx
            }
            x = min(max(x, minX), maxX)
            window.setFrameOrigin(NSPoint(x: x, y: y))
        }
        draw()
    }

    func think(mouse: NSPoint, minX: CGFloat, maxX: CGFloat) {
        modeTicks -= 1
        switch mode {
        case .walk, .run:
            let v: CGFloat = (mode == .walk ? 1.3 : 3.4) * speed
            vx = facingLeft ? -v : v
            if (x <= minX && facingLeft) || (x >= maxX && !facingLeft) { facingLeft.toggle() }
            if modeTicks <= 0 { pickNext(mouse: mouse) }

        case .chaseMouse:
            let dx = (mouse.x - w / 2) - x
            if abs(dx) < 14 {
                vx = 0
                setMode(.play, Int.random(in: 50...100))
            } else {
                facingLeft = dx < 0
                vx = (dx < 0 ? -1 : 1) * min(3.8 * speed, abs(dx))
                // pounce at the cursor if it's just above
                if abs(dx) < 70 && mouse.y > y + 80 && mouse.y < y + 280 && Int.random(in: 0..<25) == 0 {
                    jump(vx: dx < 0 ? -2.5 : 2.5)
                }
            }
            if modeTicks <= 0 { pickNext(mouse: mouse) }

        case .visitFriend:
            guard let f = friend, !f.busy else { pickNext(mouse: mouse); return }
            let side: CGFloat = x < f.x ? -1 : 1
            let target = f.x + side * w * 0.7
            let dx = target - x
            if abs(dx) < 8 {
                vx = 0
                facingLeft = f.x < x
                if f.mode == .sleep {
                    setMode(.sleep, Int.random(in: 300...700))       // nap together
                } else {
                    setMode(.play, Int.random(in: 60...120))
                    f.setMode(.play, Int.random(in: 60...120))      // play together
                    f.vx = 0
                    f.facingLeft = x < f.x
                }
            } else {
                facingLeft = dx < 0
                let v: CGFloat = abs(dx) > 250 ? 3.2 : 1.4
                vx = (dx < 0 ? -1 : 1) * min(v * speed, abs(dx))
            }
            if modeTicks <= 0 { pickNext(mouse: mouse) }

        case .crouch:
            vx = 0
            if modeTicks <= 0 {
                vy = 12
                vx = pendingJumpVX
                setMode(.air, 0)
            }

        default:
            vx = 0
            // a cursor wiggling nearby can catch an awake cat's attention
            if mode != .sleep && abs(mouse.x - (x + w / 2)) < 220 && mouse.y < y + 220
                && Int.random(in: 0..<90) == 0 {
                setMode(.chaseMouse, Int.random(in: 120...240))
                return
            }
            if modeTicks <= 0 { pickNext(mouse: mouse) }
        }
    }

    func jump(vx jvx: CGFloat) {
        pendingJumpVX = jvx
        setMode(.crouch, 7)
    }

    func pickNext(mouse: NSPoint) {
        if mode == .sleep { setMode(.stretch, 60); return }   // always stretch after a nap
        let mouseLow = mouse.y < currentScreen().visibleFrame.minY + 350
        let options: [(Mode, Int)] = [
            (.idle, 18), (.walk, 26), (.run, 7), (.sit, 16), (.sleep, 8 + sleepy),
            (.play, 5), (.chaseMouse, mouseLow ? 10 : 3), (.visitFriend, friend == nil ? 0 : 7),
            (.crouch, 5),
        ]
        var roll = Int.random(in: 0..<options.reduce(0) { $0 + $1.1 })
        var next = Mode.idle
        for (m, wgt) in options { if roll < wgt { next = m; break }; roll -= wgt }
        if next == .walk || next == .run { facingLeft = Bool.random() }
        switch next {
        case .idle: setMode(.idle, Int.random(in: 60...150))
        case .walk: setMode(.walk, Int.random(in: 90...260))
        case .run: setMode(.run, Int.random(in: 40...110))
        case .sit: setMode(.sit, Int.random(in: 120...320))
        case .sleep: setMode(.sleep, Int.random(in: 400...1200))
        case .play: setMode(.play, Int.random(in: 60...120))
        case .chaseMouse: setMode(.chaseMouse, Int.random(in: 150...300))
        case .visitFriend: setMode(.visitFriend, 400)
        case .crouch: jump(vx: (facingLeft ? -1 : 1) * CGFloat.random(in: 1.5...3.5))
        default: setMode(.idle, 60)
        }
    }

    // ----- picking the frame to show -----
    func draw() {
        var anim = Anim.idle
        var f = 0
        switch mode {
        case .idle: anim = .idle; f = (clock % 100 < 6) ? 1 : 0                // blink now and then
        case .sit: anim = .sit; f = (clock % 120 < 6) ? 1 : 0
        case .walk: anim = .walk; f = clock / 6
        case .run, .chaseMouse: anim = .run; f = clock / 3
        case .visitFriend: anim = abs(vx) > 2 ? .run : .walk; f = clock / (abs(vx) > 2 ? 3 : 6)
        case .sleep: anim = .sleep; f = clock / 40
        case .stretch: anim = .stretch; f = clock < 45 ? 0 : 1
        case .play: anim = .play; f = clock / 8
        case .crouch: anim = .jump; f = 0
        case .air, .held: anim = .jump; f = 1
        }
        let img = sprites.image(anim, f)
        if img !== view.image || view.facingLeft != facingLeft || view.heartTicks > 0 {
            view.image = img
            view.facingLeft = facingLeft
            view.needsDisplay = true
        }
    }

    // ----- mouse: click for love, drag to pick up and throw -----
    func mouseDown(_ e: NSEvent) {
        dragOffset = e.locationInWindow
        dragMoved = false
        lastMouse = NSEvent.mouseLocation
        throwV = .zero
    }

    func mouseDragged(_ e: NSEvent) {
        let m = NSEvent.mouseLocation
        if !dragMoved && hypot(m.x - lastMouse.x, m.y - lastMouse.y) < 3 { return }
        dragMoved = true
        throwV = NSPoint(x: m.x - lastMouse.x, y: m.y - lastMouse.y)
        lastMouse = m
        if mode != .held { setMode(.held, 0) }
        x = m.x - dragOffset.x
        y = m.y - dragOffset.y
        if throwV.x != 0 { facingLeft = throwV.x < 0 }
        window.setFrameOrigin(NSPoint(x: x, y: y))
        draw()
    }

    func mouseUp(_ e: NSEvent) {
        if dragMoved {
            vx = max(-14, min(14, throwV.x * 0.6))
            vy = max(-10, min(14, throwV.y * 0.6))
            setMode(.air, 0)
            return
        }
        view.heartTicks = 40
        if mode == .sleep {
            setMode(.stretch, 60)                        // woken up: big stretch
        } else if busy {
            return
        } else if Bool.random() {
            jump(vx: 0)                                  // happy hop
        } else {
            vx = 0
            setMode(.play, 70)
        }
    }
}

// ---------- App ----------

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var cats: [Cat] = []
    var timer: Timer?
    var statusItem: NSStatusItem?
    var hidden = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let vf = NSScreen.screens.first!.visibleFrame
        let eva = Cat(key: "eva", startX: vf.minX + vf.width * 0.3, speed: 1.0, sleepy: 0)
        let enel = Cat(key: "enel", startX: vf.minX + vf.width * 0.6, speed: 0.75, sleepy: 10) // Persians love naps
        eva.friend = enel
        enel.friend = eva
        cats = [eva, enel]

        let t = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "🐾"
        let menu = NSMenu()
        menu.addItem(withTitle: "Call the cats to the mouse", action: #selector(callCats), keyEquivalent: "")
        menu.addItem(withTitle: "Nap time", action: #selector(napTime), keyEquivalent: "")
        menu.addItem(withTitle: "Hide / show cats", action: #selector(toggleHidden), keyEquivalent: "")
        let login = NSMenuItem(title: "Start when I log in", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem = login
        menu.addItem(login)
        menu.addItem(.separator())
        let names = ["eva", "enel"].compactMap { CAT_NAMES[$0] }.joined(separator: " & ")
        let about = NSMenuItem(title: names, action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q")
        for i in menu.items { i.target = self }
        item.menu = menu
        statusItem = item

        // So the cats are always there: turn on "start at login" the first time the app runs.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didSetUpLogin") {
            defaults.set(true, forKey: "didSetUpLogin")
            setLogin(true)
        }
        refreshLoginItem()
    }

    @objc func tick() {
        if hidden { return }
        let mouse = NSEvent.mouseLocation
        for c in cats { c.tick(mouse: mouse) }
    }

    @objc func callCats() {
        for c in cats where !c.busy { c.setMode(.chaseMouse, 300) }
    }

    @objc func napTime() {
        for c in cats where !c.busy { c.vx = 0; c.setMode(.sleep, Int.random(in: 600...1200)) }
    }

    @objc func toggleHidden() {
        hidden.toggle()
        for c in cats { hidden ? c.window.orderOut(nil) : c.window.orderFrontRegardless() }
    }

    var loginItem: NSMenuItem?

    func loginEnabled() -> Bool {
        if #available(macOS 13.0, *) { return SMAppService.mainApp.status == .enabled }
        return false
    }

    func setLogin(_ on: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("CatPet: could not change login item: \(error)")
        }
    }

    func refreshLoginItem() {
        loginItem?.state = loginEnabled() ? .on : .off
    }

    @objc func toggleLogin() {
        setLogin(!loginEnabled())
        refreshLoginItem()
    }

    @objc func quit() { NSApp.terminate(nil) }
}

@main
struct CatPetMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
