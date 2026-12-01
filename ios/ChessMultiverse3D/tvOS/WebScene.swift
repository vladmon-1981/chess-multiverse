import SceneKit
import UIKit

/// 3D-сцена веб-версии для Apple TV: фигуры, доска, декор и свет каждой вселенной — ровно те, что рисует
/// three.js на iPhone. Файлы `webscene/<тема>.scene` выгружает `tools/export_tv_scene.html`
/// (сырой deflate: [u32 длина JSON][JSON][буферы]); перевыгружать после правок `js/three/*.js`.
final class WebSceneLibrary {
    static let shared = WebSceneLibrary()

    struct Light {
        let hemiSky: UIColor, hemiGround: UIColor, hemi: Float
        let sun: UIColor, sunI: Float, env: Float, exposure: Float
    }

    final class ThemeData {
        let pieces: [String: (node: SCNNode, height: Float)]
        let board: SCNNode
        let light: Light
        let elevation: Float      // градусы, как CM.Themes3D[тема].elevation
        let fitHeight: Float
        let motion: String
        /// Сова «Магов» (makeOwl в js/three/magic.js), крылья — узлы wingL / wingR.
        let owl: SCNNode?
        init(pieces: [String: (node: SCNNode, height: Float)], board: SCNNode, light: Light, elevation: Float, fitHeight: Float, motion: String, owl: SCNNode?) {
            self.pieces = pieces; self.board = board; self.light = light
            self.elevation = elevation; self.fitHeight = fitHeight; self.motion = motion; self.owl = owl
        }
    }

    private var cache: [ThemeKey: ThemeData] = [:]
    private let lock = NSLock()

    /// Загрузить все вселенные заранее в фоне: первая партия и смена темы без задержки.
    func preload() {
        DispatchQueue.global(qos: .userInitiated).async {
            for key in ThemeKey.allCases { _ = self.theme(key) }
        }
    }

    func theme(_ key: ThemeKey) -> ThemeData? {
        lock.lock(); defer { lock.unlock() }
        if let c = cache[key] { return c }
        guard let data = Self.load(key) else { return nil }
        cache[key] = data
        return data
    }

    /// Клон фигуры (геометрия и материалы общие) и её высота — для значка над головой.
    func piece(_ piece: Piece, theme key: ThemeKey) -> (node: SCNNode, height: Float)? {
        guard let t = theme(key), let p = t.pieces[piece.color.letter + piece.kind.letter] else { return nil }
        return (p.node.clone(), p.height)
    }

    // MARK: Чтение файла

    private static func load(_ key: ThemeKey) -> ThemeData? {
        guard let url = Bundle.main.url(forResource: key.rawValue, withExtension: "scene", subdirectory: "webscene")
                ?? Bundle.main.url(forResource: key.rawValue, withExtension: "scene"),
              let packed = try? Data(contentsOf: url),
              let raw = try? (packed as NSData).decompressed(using: .zlib) as Data,
              raw.count > 4 else { return nil }
        let jsonLen = Int(raw.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self) })
        guard raw.count >= 4 + jsonLen,
              let json = try? JSONSerialization.jsonObject(with: raw.subdata(in: 4..<(4 + jsonLen))) as? [String: Any] else { return nil }
        let blob = raw.subdata(in: (4 + jsonLen)..<raw.count)
        let r = Reader(json: json, blob: blob)

        var pieces: [String: (node: SCNNode, height: Float)] = [:]
        for (k, v) in json["pieces"] as? [String: [String: Any]] ?? [:] {
            guard let n = v["node"] as? [String: Any] else { continue }
            let holder = r.node(n)
            pieces[k] = (holder, (v["height"] as? NSNumber)?.floatValue ?? 1)
        }
        let board = r.node(json["board"] as? [String: Any] ?? [:])
        let L = json["light"] as? [String: Any] ?? [:]
        func color(_ k: String, _ d: UInt32) -> UIColor { (L[k] as? String).flatMap { UIColor(hex: $0) } ?? UIColor(hex: d) }
        func num(_ k: String, _ d: Float) -> Float { (L[k] as? NSNumber)?.floatValue ?? d }
        let light = Light(hemiSky: color("hemiSky", 0xFFFFFF), hemiGround: color("hemiGround", 0x444444), hemi: num("hemi", 0.6),
                          sun: color("sun", 0xFFFFFF), sunI: num("sunI", 2.4), env: num("env", 0.6), exposure: num("exposure", 1))
        let cam = json["camera"] as? [String: Any] ?? [:]
        return ThemeData(pieces: pieces, board: board, light: light,
                         elevation: (cam["elevation"] as? NSNumber)?.floatValue ?? 54,
                         fitHeight: (cam["fitHeight"] as? NSNumber)?.floatValue ?? 1.2,
                         motion: cam["motion"] as? String ?? "glide",
                         owl: (json["owl"] as? [String: Any]).map { r.node($0) })
    }

    private final class Reader {
        let blob: Data
        let texturesJSON: [[String: Any]]
        let materialsJSON: [[String: Any]]
        let geometriesJSON: [[String: Any]]
        var textures: [Int: UIImage] = [:]
        var materials: [Int: SCNMaterial] = [:]
        var geometries: [Int: (geo: SCNGeometry, groups: [Int])] = [:]

        init(json: [String: Any], blob: Data) {
            self.blob = blob
            texturesJSON = json["textures"] as? [[String: Any]] ?? []
            materialsJSON = json["materials"] as? [[String: Any]] ?? []
            geometriesJSON = json["geometries"] as? [[String: Any]] ?? []
        }

        func slice(_ ref: Any?) -> Data? {
            guard let a = ref as? [NSNumber], a.count == 2 else { return nil }
            let off = a[0].intValue, len = a[1].intValue
            guard off >= 0, off + len <= blob.count else { return nil }
            return blob.subdata(in: off..<(off + len))
        }

        func texture(_ i: Int) -> UIImage? {
            if let t = textures[i] { return t }
            guard i < texturesJSON.count, let d = slice(texturesJSON[i]["data"]), let img = UIImage(data: d) else { return nil }
            textures[i] = img
            return img
        }

        func applyTexture(_ i: Int, to prop: SCNMaterialProperty) {
            prop.contents = texture(i)
            prop.mipFilter = .linear
            prop.maxAnisotropy = 8
            if let rep = texturesJSON[i]["repeat"] as? [NSNumber], rep.count == 2 {
                prop.wrapS = .repeat; prop.wrapT = .repeat
                prop.contentsTransform = SCNMatrix4MakeScale(rep[0].floatValue, rep[1].floatValue, 1)
            }
        }

        func material(_ i: Int) -> SCNMaterial {
            if let m = materials[i] { return m }
            let j = i < materialsJSON.count ? materialsJSON[i] : [:]
            let m = SCNMaterial()
            let c = (j["color"] as? [NSNumber])?.map { CGFloat($0.doubleValue) } ?? [1, 1, 1]
            let color = UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
            let type = j["type"] as? String ?? "standard"
            m.lightingModel = type == "basic" ? .constant : .physicallyBased
            if let map = (j["map"] as? NSNumber)?.intValue {
                applyTexture(map, to: m.diffuse)
                if c != [1, 1, 1] { m.multiply.contents = color }
            } else {
                m.diffuse.contents = color
            }
            if type != "basic" {
                m.roughness.contents = NSNumber(value: (j["roughness"] as? NSNumber)?.floatValue ?? 1)
                m.metalness.contents = NSNumber(value: (j["metalness"] as? NSNumber)?.floatValue ?? 0)
                if let e = j["emissive"] as? [NSNumber], e.count == 3 {
                    let k = CGFloat((j["emissiveIntensity"] as? NSNumber)?.doubleValue ?? 1)
                    m.emission.contents = UIColor(red: min(1, CGFloat(e[0].doubleValue) * k), green: min(1, CGFloat(e[1].doubleValue) * k),
                                                  blue: min(1, CGFloat(e[2].doubleValue) * k), alpha: 1)
                }
                if let em = (j["emissiveMap"] as? NSNumber)?.intValue { applyTexture(em, to: m.emission) }
                if let cc = j["clearcoat"] as? NSNumber, cc.floatValue > 0 {
                    m.clearCoat.contents = cc
                    m.clearCoatRoughness.contents = j["clearcoatRoughness"] as? NSNumber ?? 0.1
                }
            }
            if (j["transparent"] as? Bool) == true {
                m.transparency = CGFloat((j["opacity"] as? NSNumber)?.doubleValue ?? 1)
                m.blendMode = .alpha
            }
            if (j["additive"] as? Bool) == true { m.blendMode = .add }
            if (j["double"] as? Bool) == true { m.isDoubleSided = true }
            if (j["back"] as? Bool) == true { m.cullMode = .front }
            if (j["noDepthWrite"] as? Bool) == true { m.writesToDepthBuffer = false }
            if (j["noDepthTest"] as? Bool) == true { m.readsFromDepthBuffer = false }
            materials[i] = m
            return m
        }

        func geometry(_ i: Int) -> (geo: SCNGeometry, groups: [Int])? {
            if let g = geometries[i] { return g }
            guard i < geometriesJSON.count else { return nil }
            let j = geometriesJSON[i]
            let n = (j["n"] as? NSNumber)?.intValue ?? 0
            guard n > 0, let pos = slice(j["pos"]), let nrm = slice(j["nrm"]), let idx = slice(j["idx"]) else { return nil }
            var sources = [
                SCNGeometrySource(data: pos, semantic: .vertex, vectorCount: n, usesFloatComponents: true,
                                  componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: nrm, semantic: .normal, vectorCount: n, usesFloatComponents: true,
                                  componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
            ]
            if var uv = slice(j["uv"]) {
                // three.js: v = 0 внизу картинки; SceneKit (Metal): вверху
                uv.withUnsafeMutableBytes { raw in
                    let f = raw.bindMemory(to: Float.self)
                    var k = 1
                    while k < f.count { f[k] = 1 - f[k]; k += 2 }
                }
                sources.append(SCNGeometrySource(data: uv, semantic: .texcoord, vectorCount: n, usesFloatComponents: true,
                                                 componentsPerVector: 2, bytesPerComponent: 4, dataOffset: 0, dataStride: 8))
            }
            if let col = slice(j["col"]) {
                sources.append(SCNGeometrySource(data: col, semantic: .color, vectorCount: n, usesFloatComponents: true,
                                                 componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12))
            }
            let i16 = (j["i16"] as? Bool) == true
            let bpi = i16 ? 2 : 4
            let total = idx.count / bpi
            var elements: [SCNGeometryElement] = []
            var groupMats: [Int] = []
            let groups = (j["groups"] as? [[NSNumber]]) ?? [[0, NSNumber(value: total), 0]]
            for g in groups where g.count == 3 {
                let start = g[0].intValue
                let count = min(g[1].intValue, total - start)
                guard start >= 0, count > 0 else { continue }
                let d = idx.subdata(in: (start * bpi)..<((start + count) * bpi))
                elements.append(SCNGeometryElement(data: d, primitiveType: .triangles, primitiveCount: count / 3, bytesPerIndex: bpi))
                groupMats.append(g[2].intValue)
            }
            let geo = SCNGeometry(sources: sources, elements: elements)
            geometries[i] = (geo, groupMats)
            return (geo, groupMats)
        }

        func node(_ j: [String: Any]) -> SCNNode {
            let node = SCNNode()
            node.name = j["name"] as? String
            if let p = j["p"] as? [NSNumber], p.count == 3 { node.position = SCNVector3(p[0].floatValue, p[1].floatValue, p[2].floatValue) }
            if let q = j["q"] as? [NSNumber], q.count == 4 {
                node.orientation = SCNQuaternion(q[0].floatValue, q[1].floatValue, q[2].floatValue, q[3].floatValue)
            }
            if let s = j["s"] as? [NSNumber], s.count == 3 { node.scale = SCNVector3(s[0].floatValue, s[1].floatValue, s[2].floatValue) }
            if (j["hidden"] as? Bool) == true { node.isHidden = true }
            if let o = (j["order"] as? NSNumber)?.intValue { node.renderingOrder = o }
            if let gi = (j["g"] as? NSNumber)?.intValue, let base = geometry(gi) {
                let geo = base.geo.copy() as! SCNGeometry
                let mats = (j["m"] as? [NSNumber])?.map { material($0.intValue) } ?? []
                geo.materials = base.groups.map { mi in mats.isEmpty ? SCNMaterial() : mats[min(mi, mats.count - 1)] }
                node.geometry = geo
                node.castsShadow = (j["cast"] as? Bool) == true
            }
            for c in j["c"] as? [[String: Any]] ?? [] { node.addChildNode(self.node(c)) }
            return node
        }
    }
}
