import SceneKit

/// A Raspberry Pi 5 out of simple shapes, in millimeters: x to the USB ports, y up, z to the HDMI ports.
@MainActor enum Board {
    static func scene() -> (SCNScene, board: SCNNode) {
        let scene = SCNScene(), board = SCNNode()
        scene.background.contents = NSColor(red: 0.96, green: 0.95, blue: 0.93, alpha: 1)
        scene.rootNode.addChildNode(board)

        func box(_ x: Double, _ z: Double, _ width: Double, _ height: Double, _ length: Double, _ color: NSColor, metal: Bool = false, bottom: Double = 0.8) {
            let shape = SCNBox(width: width, height: height, length: length, chamferRadius: min(0.6, height / 4))
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.diffuse.contents = color
            material.specular.contents = NSColor(white: metal ? 0.9 : 0.25, alpha: 1)
            material.shininess = metal ? 0.6 : 0.2
            shape.materials = [material]
            let node = SCNNode(geometry: shape)
            // Positions count from the upper left corner of the board, which is 85 x 56 mm.
            node.position = SCNVector3(x + width / 2 - 42.5, bottom + height / 2, z + length / 2 - 28)
            board.addChildNode(node)
        }
        let silver = NSColor(white: 0.78, alpha: 1), black = NSColor(white: 0.12, alpha: 1), gold = NSColor(red: 0.95, green: 0.78, blue: 0.35, alpha: 1)
        box(0, 0, 85, 1.6, 56, NSColor(red: 0.05, green: 0.45, blue: 0.25, alpha: 1), bottom: -0.8)
        box(7, 1, 51, 2.5, 5, black)
        for column in 0..<20 { for row in 0..<2 { box(7.95 + Double(column) * 2.54, 1.9 + Double(row) * 2.54, 0.7, 8, 0.7, gold, metal: true) } }
        box(23, 21, 17, 2.2, 17, silver, metal: true)                       // processor
        box(44, 23, 14, 1.2, 12, black)                                     // memory
        box(59, 29, 9, 1, 9, black)                                         // RP1
        box(7, 17, 11, 1.6, 12, silver, metal: true)                        // Wi-Fi
        for z in [2.5, 20.5] { box(69, z, 18, 15.5, 14, silver, metal: true); box(86.6, z + 1.3, 0.6, 5, 11.4, NSColor(red: 0.1, green: 0.3, blue: 0.8, alpha: 1), bottom: 2.5); box(86.6, z + 1.3, 0.6, 5, 11.4, black, bottom: 9.5) }
        box(66, 38, 21, 13.5, 16, silver, metal: true)                      // Ethernet
        box(86.6, 40.5, 0.6, 9, 11, black, bottom: 2.5)
        box(6.5, 50, 9, 3.2, 7.5, silver, metal: true)                      // USB-C
        for x in [22.0, 35.5] { box(x, 50, 7, 3.2, 7.5, silver, metal: true) } // HDMI
        for x in [44.0, 50.0] { box(x, 42, 2.5, 5, 12, black) }              // camera and display

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera!.fieldOfView = 34
        camera.camera!.zFar = 1000
        camera.position = SCNVector3(0, 115, 165)
        camera.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camera)
        for (kind, intensity, position) in [(SCNLight.LightType.ambient, 450.0, SCNVector3(0, 0, 0)), (.directional, 800, SCNVector3(-60, 140, 60))] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light!.type = kind
            light.light!.intensity = intensity
            light.position = position
            light.look(at: SCNVector3(0, 0, 0))
            scene.rootNode.addChildNode(light)
        }
        return (scene, board)
    }

    /// The table's axes are x right, y away, z up. SceneKit's are x right, y up, z toward you.
    nonisolated static func orientation(_ q: simd_quatd) -> simd_quatf {
        simd_quatf(ix: Float(q.imag.x), iy: Float(q.imag.z), iz: Float(-q.imag.y), r: Float(q.real))
    }
}
