import SwiftUI
import SceneKit
import AppKit

/// First-person memory palace: a Kowloon Walled City cyberpunk alley.
/// Every app is a shopfront with a neon sign, always in the same place.
/// Every profile is a door under its app's sign. Walk up, click the door,
/// recall the password there. The location is the mnemonic.
struct PalaceView: NSViewRepresentable {
    @EnvironmentObject var store: Store
    var onSelect: (UUID, UUID) -> Void

    func makeNSView(context: Context) -> PalaceSCNView {
        let view = PalaceSCNView(frame: .zero)
        view.setup()
        view.onSelect = onSelect
        view.rebuild(apps: store.vault.apps)
        return view
    }

    func updateNSView(_ view: PalaceSCNView, context: Context) {
        view.onSelect = onSelect
        view.rebuildIfChanged(apps: store.vault.apps)
    }

    static func dismantleNSView(_ view: PalaceSCNView, coordinator: ()) {
        view.stop()
    }
}

final class PalaceSCNView: SCNView {
    var onSelect: ((UUID, UUID) -> Void)?

    private var cameraNode = SCNNode()
    private var yaw: CGFloat = 0
    private var pitch: CGFloat = 0
    private var keys: Set<String> = []
    private var timer: Timer?
    private var signature = ""
    private var alleyLength: CGFloat = 40
    private var dragDistance: CGFloat = 0
    private var bobPhase: CGFloat = 0

    override var acceptsFirstResponder: Bool { true }

    func setup() {
        allowsCameraControl = false
        autoenablesDefaultLighting = false
        backgroundColor = NSColor(red: 0.03, green: 0.04, blue: 0.08, alpha: 1)
        antialiasingMode = .multisampling4X
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.step()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    // MARK: - Input

    override func keyDown(with event: NSEvent) {
        if let chars = event.charactersIgnoringModifiers?.lowercased() {
            keys.insert(chars)
        }
    }

    override func keyUp(with event: NSEvent) {
        if let chars = event.charactersIgnoringModifiers?.lowercased() {
            keys.remove(chars)
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        dragDistance = 0
    }

    override func mouseDragged(with event: NSEvent) {
        dragDistance += abs(event.deltaX) + abs(event.deltaY)
        yaw -= event.deltaX * 0.004
        pitch -= event.deltaY * 0.004
        pitch = max(-1.1, min(1.1, pitch))
        applyCameraRotation()
    }

    override func mouseUp(with event: NSEvent) {
        guard dragDistance < 6 else { return }
        let point = convert(event.locationInWindow, from: nil)
        let hits = hitTest(point, options: nil)
        for hit in hits {
            var node: SCNNode? = hit.node
            while let current = node {
                if let name = current.name, name.hasPrefix("profile:") {
                    let parts = name.split(separator: ":")
                    if parts.count == 3,
                       let appID = UUID(uuidString: String(parts[1])),
                       let profileID = UUID(uuidString: String(parts[2])) {
                        onSelect?(appID, profileID)
                        return
                    }
                }
                node = current.parent
            }
        }
    }

    private func applyCameraRotation() {
        cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)
    }

    private func step() {
        guard !keys.isEmpty else { return }
        let speed: CGFloat = keys.contains("shift") ? 9 : 4.5
        let dt: CGFloat = 1.0 / 60.0
        let forward = SCNVector3(-sin(yaw), 0, -cos(yaw))
        let right = SCNVector3(cos(yaw), 0, -sin(yaw))
        var move = SCNVector3(0, 0, 0)
        if keys.contains("w") { move = add(move, scale(forward, speed * dt)) }
        if keys.contains("s") { move = add(move, scale(forward, -speed * dt)) }
        if keys.contains("d") { move = add(move, scale(right, speed * dt)) }
        if keys.contains("a") { move = add(move, scale(right, -speed * dt)) }
        var pos = add(cameraNode.position, move)
        pos.x = max(-3.1, min(3.1, pos.x))
        bobPhase += dt * (keys.contains("shift") ? 13 : 9)
        pos.y = 1.7 + sin(bobPhase) * 0.045
        pos.z = max(-alleyLength, min(9, pos.z))
        cameraNode.position = pos
    }

    private func add(_ a: SCNVector3, _ b: SCNVector3) -> SCNVector3 {
        SCNVector3(a.x + b.x, a.y + b.y, a.z + b.z)
    }

    private func scale(_ v: SCNVector3, _ s: CGFloat) -> SCNVector3 {
        SCNVector3(v.x * s, v.y * s, v.z * s)
    }

    // MARK: - Scene building

    func rebuildIfChanged(apps: [AppEntry]) {
        let sig = apps.map { app in
            app.id.uuidString + app.name + app.profiles.map { $0.id.uuidString + $0.name }.joined()
        }.joined(separator: "|")
        guard sig != signature else { return }
        signature = sig
        rebuild(apps: apps)
    }

    func rebuild(apps: [AppEntry]) {
        signature = apps.map { $0.id.uuidString }.joined()
        let scene = SCNScene()
        scene.background.contents = NSColor(red: 0.03, green: 0.04, blue: 0.08, alpha: 1)
        scene.fogColor = NSColor(red: 0.05, green: 0.06, blue: 0.12, alpha: 1)
        scene.fogStartDistance = 18
        scene.fogEndDistance = 55

        let keepPosition = cameraNode.position
        cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.05
        cameraNode.camera?.zFar = 120
        cameraNode.camera?.fieldOfView = 72
        cameraNode.position = keepPosition.y == 0 ? SCNVector3(0, 1.7, 7) : keepPosition
        applyCameraRotation()
        scene.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = NSColor(red: 0.35, green: 0.4, blue: 0.6, alpha: 1)
        ambient.light?.intensity = 260
        scene.rootNode.addChildNode(ambient)

        alleyLength = CGFloat(max(apps.count, 3)) * 13 + 16
        addGround(to: scene)
        addRain(to: scene)
        addLanterns(to: scene)
        addBackdropBuildings(to: scene)

        if apps.isEmpty {
            let sign = makeSign(text: "Add an app in Classic", color: .cyan, width: 6, height: 1.4)
            sign.position = SCNVector3(0, 3.2, -8)
            scene.rootNode.addChildNode(sign)
        }

        for (index, app) in apps.enumerated() {
            addShopfront(app: app, index: index, to: scene)
        }

        self.scene = scene
    }

    private func addGround(to scene: SCNScene) {
        let ground = SCNNode(geometry: SCNPlane(width: 9, height: alleyLength + 30))
        ground.eulerAngles.x = -.pi / 2
        ground.position = SCNVector3(0, 0, -alleyLength / 2 + 8)
        let mat = SCNMaterial()
        mat.diffuse.contents = NSColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)
        mat.roughness.contents = 0.35
        mat.metalness.contents = 0.4
        ground.geometry?.materials = [mat]
        scene.rootNode.addChildNode(ground)

        // Wet-alley center line of light.
        let strip = SCNNode(geometry: SCNPlane(width: 0.18, height: alleyLength + 24))
        strip.eulerAngles.x = -.pi / 2
        strip.position = SCNVector3(0, 0.01, -alleyLength / 2 + 8)
        let stripMat = SCNMaterial()
        stripMat.diffuse.contents = NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1)
        stripMat.emission.contents = NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1)
        stripMat.emission.intensity = 0.7
        strip.geometry?.materials = [stripMat]
        scene.rootNode.addChildNode(strip)
    }

    private func addBackdropBuildings(to scene: SCNScene) {
        let shades: [NSColor] = [
            NSColor(red: 0.10, green: 0.11, blue: 0.16, alpha: 1),
            NSColor(red: 0.13, green: 0.10, blue: 0.15, alpha: 1),
            NSColor(red: 0.09, green: 0.13, blue: 0.14, alpha: 1),
            NSColor(red: 0.14, green: 0.12, blue: 0.10, alpha: 1)
        ]
        var z: CGFloat = 10
        var i = 0
        while z > -alleyLength - 14 {
            for side in [-1, 1] as [CGFloat] {
                let height = 9 + CGFloat((i * 37 + (side > 0 ? 13 : 0)) % 9)
                let building = SCNNode(geometry: SCNBox(width: 5, height: height, length: 7.6, chamferRadius: 0))
                building.position = SCNVector3(side * 7.2, height / 2, z)
                let mat = SCNMaterial()
                mat.diffuse.contents = shades[(i + (side > 0 ? 1 : 0)) % shades.count]
                mat.roughness.contents = 0.9
                building.geometry?.materials = [mat]
                scene.rootNode.addChildNode(building)
                addWindows(to: scene, side: side, z: z, height: height, seed: i)
            }
            z -= 8
            i += 1
        }
        // End wall so the alley terminates somewhere.
        let end = SCNNode(geometry: SCNBox(width: 16, height: 18, length: 2, chamferRadius: 0))
        end.position = SCNVector3(0, 9, -alleyLength - 4)
        let endMat = SCNMaterial()
        endMat.diffuse.contents = NSColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
        end.geometry?.materials = [endMat]
        scene.rootNode.addChildNode(end)
        let endSign = makeSign(text: "MEMORIATUS", color: NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1), width: 7, height: 1.5)
        endSign.position = SCNVector3(0, 6, -alleyLength - 2.8)
        scene.rootNode.addChildNode(endSign)
    }

    private func addWindows(to scene: SCNScene, side: CGFloat, z: CGFloat, height: CGFloat, seed: Int) {
        let warm = NSColor(red: 1.0, green: 0.75, blue: 0.4, alpha: 1)
        let cool = NSColor(red: 0.55, green: 0.85, blue: 1.0, alpha: 1)
        for row in 0..<Int(height / 2.2) {
            for col in 0..<3 {
                if (seed * 31 + row * 7 + col * 13) % 3 == 0 { continue }
                let win = SCNNode(geometry: SCNPlane(width: 0.8, height: 1.0))
                win.position = SCNVector3(side * 4.68, 2.4 + CGFloat(row) * 2.2, z - 2.4 + CGFloat(col) * 2.4)
                win.eulerAngles.y = side < 0 ? .pi / 2 : -.pi / 2
                let mat = SCNMaterial()
                let color = (row + col + seed) % 3 == 0 ? cool : warm
                mat.diffuse.contents = color
                mat.emission.contents = color
                mat.emission.intensity = 0.55
                win.geometry?.materials = [mat]
                scene.rootNode.addChildNode(win)
            }
        }
    }

    private func addShopfront(app: AppEntry, index: Int, to scene: SCNScene) {
        let side: CGFloat = index % 2 == 0 ? -1 : 1
        let z = -CGFloat(index) * 13 - 6
        let neon = neonColor(app.colorIndex)

        let sign = makeSign(text: app.name, color: neon, width: 5.6, height: 1.25)
        sign.position = SCNVector3(side * 4.55, 4.1, z)
        sign.eulerAngles.y = side < 0 ? .pi / 2 : -.pi / 2
        scene.rootNode.addChildNode(sign)

        let eave = SCNNode(geometry: SCNBox(width: 6.4, height: 0.16, length: 1.5, chamferRadius: 0.04))
        eave.position = SCNVector3(side * 4.35, 5.05, z)
        eave.eulerAngles.z = side * 0.22
        let eaveMat = SCNMaterial()
        eaveMat.diffuse.contents = NSColor(red: 0.55, green: 0.10, blue: 0.09, alpha: 1)
        eaveMat.emission.contents = NSColor(red: 0.92, green: 0.16, blue: 0.14, alpha: 1)
        eaveMat.emission.intensity = 0.22
        eave.geometry?.materials = [eaveMat]
        scene.rootNode.addChildNode(eave)
        for tipSide in [-1, 1] as [CGFloat] {
            let tip = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.16, height: 0.85))
            tip.position = SCNVector3(side * 4.35, 5.35, z + tipSide * 3.15)
            tip.eulerAngles.x = tipSide * 0.7
            let tipMat = SCNMaterial()
            tipMat.diffuse.contents = NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1)
            tipMat.emission.contents = NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1)
            tipMat.emission.intensity = 0.7
            tip.geometry?.materials = [tipMat]
            scene.rootNode.addChildNode(tip)
        }

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.color = neon
        light.light?.intensity = 420
        light.light?.attenuationStartDistance = 1
        light.light?.attenuationEndDistance = 13
        light.position = SCNVector3(side * 3.4, 3.4, z)
        scene.rootNode.addChildNode(light)

        if app.profiles.isEmpty {
            let hint = makeSign(text: "no profiles yet", color: .gray, width: 3.4, height: 0.8)
            hint.position = SCNVector3(side * 4.55, 2.2, z)
            hint.eulerAngles.y = side < 0 ? .pi / 2 : -.pi / 2
            scene.rootNode.addChildNode(hint)
        }

        for (pIndex, profile) in app.profiles.enumerated() {
            let doorZ = z + CGFloat(pIndex) * 2.6 - CGFloat(max(app.profiles.count - 1, 0)) * 1.3
            let door = SCNNode()
            door.name = "profile:\(app.id.uuidString):\(profile.id.uuidString)"
            door.position = SCNVector3(side * 4.62, 0, doorZ)
            door.eulerAngles.y = side < 0 ? .pi / 2 : -.pi / 2

            let slab = SCNNode(geometry: SCNBox(width: 1.5, height: 2.7, length: 0.12, chamferRadius: 0.03))
            slab.position = SCNVector3(0, 1.35, 0)
            let slabMat = SCNMaterial()
            slabMat.diffuse.contents = NSColor(red: 0.42, green: 0.07, blue: 0.07, alpha: 1)
            slabMat.emission.contents = neon
            slabMat.emission.intensity = profile.isDue ? 0.34 : 0.10
            slab.geometry?.materials = [slabMat]
            door.addChildNode(slab)

            let frame = SCNNode(geometry: SCNBox(width: 1.72, height: 0.14, length: 0.16, chamferRadius: 0))
            frame.position = SCNVector3(0, 2.78, 0)
            let frameMat = SCNMaterial()
            frameMat.diffuse.contents = NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1)
            frameMat.emission.contents = NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1)
            frameMat.emission.intensity = 0.9
            frame.geometry?.materials = [frameMat]
            door.addChildNode(frame)

            let nameSign = makeSign(text: profile.name, color: neon, width: 1.9, height: 0.55)
            nameSign.position = SCNVector3(0, 3.25, 0.08)
            door.addChildNode(nameSign)

            let knob = SCNNode(geometry: SCNSphere(radius: 0.06))
            knob.position = SCNVector3(0.55, 1.3, 0.12)
            let knobMat = SCNMaterial()
            knobMat.diffuse.contents = NSColor.white
            knobMat.emission.contents = neon
            knobMat.emission.intensity = 0.8
            knob.geometry?.materials = [knobMat]
            door.addChildNode(knob)

            scene.rootNode.addChildNode(door)
        }
    }

    private func addRain(to scene: SCNScene) {
        let rain = SCNParticleSystem()
        rain.birthRate = 900
        rain.particleLifeSpan = 0.9
        rain.particleVelocity = 11
        rain.particleVelocityVariation = 2
        rain.emissionDirection = SCNVector3(0.12, -1, 0)
        rain.spreadingAngle = 4
        rain.particleSize = 0.012
        rain.particleColor = NSColor(red: 0.65, green: 0.85, blue: 1.0, alpha: 0.55)
        rain.emitterShape = SCNBox(width: 11, height: 0.5, length: alleyLength + 26, chamferRadius: 0)
        rain.isAffectedByGravity = false
        let node = SCNNode()
        node.position = SCNVector3(0, 11, -alleyLength / 2 + 8)
        node.addParticleSystem(rain)
        scene.rootNode.addChildNode(node)
    }

    private func addLanterns(to scene: SCNScene) {
        let colors: [NSColor] = [NSColor(red: 0.92, green: 0.16, blue: 0.14, alpha: 1), NSColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 1), NSColor(red: 0.92, green: 0.16, blue: 0.14, alpha: 1), NSColor(red: 0.98, green: 0.50, blue: 0.12, alpha: 1)]
        var z: CGFloat = 4
        var row = 0
        while z > -alleyLength - 6 {
            for i in 0..<7 {
                let t = CGFloat(i) / 6
                let x = -4.4 + t * 8.8
                let sag = sin(t * .pi) * 0.85
                let lantern = SCNNode(geometry: SCNSphere(radius: 0.17))
                lantern.position = SCNVector3(x, 6.4 - sag, z)
                let color = colors[(row + i) % colors.count]
                let mat = SCNMaterial()
                mat.diffuse.contents = color
                mat.emission.contents = color
                mat.emission.intensity = 1.15
                lantern.geometry?.materials = [mat]
                let sway = SCNAction.sequence([
                    SCNAction.moveBy(x: 0.07, y: 0, z: 0, duration: 1.6 + Double(i) * 0.13),
                    SCNAction.moveBy(x: -0.07, y: 0, z: 0, duration: 1.6 + Double(i) * 0.13)
                ])
                sway.timingMode = .easeInEaseOut
                lantern.runAction(SCNAction.repeatForever(sway))
                scene.rootNode.addChildNode(lantern)
            }
            z -= 9
            row += 1
        }
    }

    private func neonColor(_ index: Int) -> NSColor {
        let colors: [NSColor] = [.systemPink, .systemOrange, .systemGreen, .cyan,
                                 .systemPurple, .magenta, .systemTeal, .yellow]
        return colors[((index % colors.count) + colors.count) % colors.count]
    }

    private func makeSign(text: String, color: NSColor, width: CGFloat, height: CGFloat) -> SCNNode {
        let image = signImage(text: text, color: color)
        let node = SCNNode(geometry: SCNPlane(width: width, height: height))
        let mat = SCNMaterial()
        mat.diffuse.contents = image
        mat.emission.contents = image
        mat.emission.intensity = 0.85
        mat.isDoubleSided = true
        node.geometry?.materials = [mat]
        if text.count % 3 == 0 {
            let flicker = SCNAction.sequence([
                SCNAction.fadeOpacity(to: 0.72, duration: 0.05),
                SCNAction.fadeOpacity(to: 1.0, duration: 0.07),
                SCNAction.wait(duration: 2.8),
                SCNAction.fadeOpacity(to: 0.85, duration: 0.04),
                SCNAction.fadeOpacity(to: 1.0, duration: 0.05),
                SCNAction.wait(duration: 4.1)
            ])
            node.runAction(SCNAction.repeatForever(flicker))
        }
        return node
    }

    private func signImage(text: String, color: NSColor) -> NSImage {
        let size = NSSize(width: 1024, height: 256)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor(red: 0.02, green: 0.02, blue: 0.05, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        color.setStroke()
        let border = NSBezierPath(rect: NSRect(x: 14, y: 14, width: size.width - 28, height: size.height - 28))
        border.lineWidth = 10
        border.stroke()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: text.count > 14 ? 72 : (text.count > 9 ? 92 : 118), weight: .black),
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let rect = NSRect(x: 30, y: 58, width: size.width - 60, height: 150)
        (text as NSString).draw(in: rect, withAttributes: attrs)
        image.unlockFocus()
        return image
    }
}
