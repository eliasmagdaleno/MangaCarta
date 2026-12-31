//
//  CoverBookModel.swift
//  Etoki
//
//  The rotating cover's book: loads the volume built by `scripts/cover-model/build_book.py`,
//  fits it to a cover's shape, and prints a jacket on it. `CoverViewer` shows it.
//

import SceneKit
import simd

/// One book in a scene of its own. Its front, facing the reader, lies on z = 0 and is centered.
/// The book is always `height` tall.
@MainActor
final class CoverBookModel {
    static let height: CGFloat = 1.5
    /// How far the reader's eye is from the front, which sets how strong the perspective is.
    static let eye: CGFloat = 4.5
    static let partNames = ["Front", "Spine", "Back", "Paper", "Board", "Pages", "Gaps"]

    /// What is printed on the jacket. Drawn upright for a book bound on the right.
    struct Printing {
        var front: CGImage
        var spine: CGImage
        var back: CGImage
    }

    let scene = SCNScene()
    let camera = SCNNode()
    /// Turns about the middle of its own thickness.
    private let pivot = SCNNode()
    private let parts: [String: SCNNode]
    private let materials: [String: SCNMaterial]
    /// As the file has them, one unit wide.
    private let originals: [String: SCNGeometry]
    private let depth: CGFloat
    private(set) var aspect: CGFloat = 0

    /// The file as read, which no book changes, so every viewer can share it.
    struct File: @unchecked Sendable {
        let scene: SCNScene
    }

    /// Read once, away from the main thread: the first read takes about a tenth of a second.
    private static let file = Task.detached(priority: .userInitiated) { () -> File? in
        guard let url = Bundle.main.url(forResource: "CoverBook", withExtension: "usdz"),
              let scene = try? SCNScene(url: url) else { return nil }
        return File(scene: scene)
    }

    static func load() async -> CoverBookModel? {
        guard let file = await file.value else { return nil }
        return CoverBookModel(file)
    }

    /// Nil only if the file is not the book this code knows.
    init?(_ file: File) {
        var parts: [String: SCNNode] = [:]
        var originals: [String: SCNGeometry] = [:]
        file.scene.rootNode.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            // The file names a part and, inside it, the part's mesh.
            let names = sequence(first: node, next: \.parent).compactMap(\.name)
            guard let name = names.first(where: Self.partNames.contains) else { return }
            let part = SCNNode()
            part.name = name
            part.transform = node.worldTransform
            parts[name] = part
            originals[name] = geometry
        }
        guard parts.count == Self.partNames.count, let front = parts["Front"], let box = originals["Front"]?.boundingBox else { return nil }
        self.parts = parts
        self.originals = originals
        materials = Self.paper()
        // Measured where the part stands: the file's own points are in Blender's axes.
        depth = CGFloat(max(front.convertPosition(box.min, to: nil).z, front.convertPosition(box.max, to: nil).z)) * 2

        for part in parts.values { pivot.addChildNode(part) }
        pivot.position = SCNVector3(0, 0, -Float(depth) / 2)
        scene.rootNode.addChildNode(pivot)
        addLights()
        camera.camera = SCNCamera()
        camera.camera?.zNear = 1
        camera.camera?.zFar = 10
        camera.camera?.projectionDirection = .vertical
        camera.position = SCNVector3(0, 0, Float(Self.eye))
        scene.rootNode.addChildNode(camera)
        fit(aspect: 2 / 3)
    }

    /// Points the camera so that the book, facing forward, is `share` of the picture's height.
    func frame(bookHeightShare share: CGFloat) {
        camera.camera?.fieldOfView = 2 * atan(Self.height / share / 2 / Self.eye) * 180 / .pi
    }

    /// `angle` is in degrees; turning right is positive.
    func turn(to angle: Double) {
        pivot.eulerAngles.y = Float(angle * .pi / 180)
    }

    /// Gives the book a cover of another shape. Only the flat middle stretches: the spine, the
    /// crease and the thickness keep their proportions.
    func fit(aspect: CGFloat) {
        guard aspect != self.aspect else { return }
        self.aspect = aspect
        let width = Float(Self.height * aspect)
        for (name, original) in originals {
            guard let fitted = Self.stretched(original, to: width, printed: name == "Front" ? 1 : name == "Back" ? -1 : nil)
            else { continue }
            fitted.materials = [materials[name]].compactMap { $0 }
            parts[name]?.geometry = fitted
        }
    }

    /// Fits and prints the book for a cover. On failure it keeps the jacket it had.
    func dress(in jacket: CoverJacket) {
        guard let printing = jacket.printed(spineSize: spineSize) else { return }
        fit(aspect: jacket.aspect)
        print(printing, spineOnRight: jacket.spineOnRight)
    }

    /// The flat size of the spine's printing.
    var spineSize: CGSize { CGSize(width: depth, height: Self.height) }

    /// A left-bound book is the same one rolled half a turn, with its printing rolled back.
    func print(_ jacket: Printing, spineOnRight: Bool) {
        let unrolled = spineOnRight ? SCNMatrix4Identity
            : SCNMatrix4Mult(SCNMatrix4MakeScale(-1, -1, 1), SCNMatrix4MakeTranslation(1, 1, 0))
        for part in parts.values { part.eulerAngles.z = spineOnRight ? 0 : .pi }
        for (name, contents) in [("Front", jacket.front), ("Spine", jacket.spine), ("Back", jacket.back)] {
            guard let property = materials[name]?.diffuse else { continue }
            property.contents = contents
            property.contentsTransform = unrolled
            property.mipFilter = .linear
            property.maxAnisotropy = 8
            property.wrapS = .clamp
            property.wrapT = .clamp
        }
    }

    // MARK: - Building

    /// Matte paper under soft light, as `DESIGN.md` asks: no gloss and no reflections.
    private static func paper() -> [String: SCNMaterial] {
        let colors: [String: (CGFloat, CGFloat, CGFloat)] = [
            "Paper": (0.955, 0.945, 0.92), "Board": (0.90, 0.88, 0.84),
            "Pages": (0.985, 0.965, 0.915), "Gaps": (0.76, 0.71, 0.62),
        ]
        return Dictionary(uniqueKeysWithValues: partNames.map { name in
            let material = SCNMaterial()
            material.name = name
            material.lightingModel = .lambert
            let (red, green, blue) = colors[name] ?? (0.95, 0.93, 0.91)
            material.diffuse.contents = CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
            return (name, material)
        })
    }

    /// Together they leave the front of a book facing the reader the color of its cover.
    private func addLights() {
        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, from place: SCNVector3 = SCNVector3Zero) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = intensity
            node.position = place
            node.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(node)
        }
        light(.ambient, 560)
        light(.directional, 500, from: SCNVector3(-0.35, 0.45, 1))
    }

    /// `printed` is 1 for a part mapped straight on from the front, -1 from behind.
    private static func stretched(_ geometry: SCNGeometry, to width: Float, printed: Float?) -> SCNGeometry? {
        guard let points = geometry.sources(for: .vertex).first.map(vectors) else { return nil }
        let grown = (width - 1) / 2
        let moved = points.map { SCNVector3($0.x + ($0.x < 0 ? -grown : grown), $0.y, $0.z) }
        var sources = [SCNGeometrySource(vertices: moved)] + geometry.sources(for: .normal)
        let mapping = geometry.sources(for: .texcoord)
        if let printed, let old = mapping.first.map(vectors) {
            sources.append(SCNGeometrySource(textureCoordinates: zip(moved, old).map { point, uv in
                CGPoint(x: CGFloat(0.5 + printed * Float(point.x) / width), y: CGFloat(uv.y))
            }))
        } else {
            sources += mapping
        }
        return SCNGeometry(sources: sources, elements: geometry.elements)
    }

    private static func vectors(_ source: SCNGeometrySource) -> [SIMD3<Float>] {
        source.data.withUnsafeBytes { bytes in
            (0..<source.vectorCount).map { index in
                let start = source.dataOffset + index * source.dataStride
                func component(_ number: Int) -> Float {
                    guard number < source.componentsPerVector else { return 0 }
                    let place = start + number * source.bytesPerComponent
                    return source.bytesPerComponent == 8
                        ? Float(bytes.loadUnaligned(fromByteOffset: place, as: Double.self))
                        : bytes.loadUnaligned(fromByteOffset: place, as: Float.self)
                }
                return SIMD3(component(0), component(1), component(2))
            }
        }
    }
}
