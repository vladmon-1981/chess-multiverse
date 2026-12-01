import SceneKit
import UIKit

/// Базовая SceneKit-сцена: доска 8x8, процедурные фигуры Стаунтона (тема classic),
/// орбитальная камера, подсветка выбора и легальных ходов.
///
/// Фигуры тем cars/hospital/hockey строятся своими моделями (CarsModels/HospitalModels/HockeyModels).
final class ChessScene {

    let scnScene = SCNScene()
    private let boardNode = SCNNode()
    private let piecesNode = SCNNode()
    private let highlightNode = SCNNode()
    private let cameraNode = SCNNode()
    private let cameraOrbit = SCNNode()
    /// Лампа вспышки живёт в сцене всегда (интенсивность 0): добавление света в рантайме
    /// заставляет SceneKit перекомпилировать шейдеры всех материалов — отсюда фриз на взятии.
    private let flashNode = SCNNode()

    private var currentTheme: ThemeKey = .classic
    private(set) var orientation: PieceColor = .white

    // Геометрия клетки: доска занимает 8x8 условных единиц, центр в (0,0,0).
    let tileSize: CGFloat = 1.0

    // ---------- Веб-сцена (Apple TV): доска, фигуры, свет и камера ровно как в three.js ----------

    /// Профиль вселенной из выгрузки веб-версии (tvOS, `WebScene.swift`).
    struct ThemeProfile {
        let board: SCNNode
        let elevation: Float          // базовый наклон, градусы (CM.Themes3D[тема].elevation)
        let fitHeight: Float
        let motion: String            // glide | drive | hop | skate
        let hemiSky: UIColor, hemiGround: UIColor, hemi: Float
        let sun: UIColor, sunI: Float, env: Float
    }
    /// Поставщики веб-сцены; на iOS не заданы — там остаются процедурные модели.
    static var themeProvider: ((ThemeKey) -> ThemeProfile?)?
    static var pieceProvider: ((Piece, ThemeKey) -> (node: SCNNode, height: Float)?)?
    /// Сова «Магов» (tvOS): иногда пролетает над доской, как flyOwl в js/three/board3d.js.
    static var owlProvider: ((ThemeKey) -> SCNNode?)?
    /// Фоновые звуки сцены (крик совы).
    var onAmbient: ((String) -> Void)?
    private var profile: ThemeProfile?
    private var webStyle: Bool { profile != nil }
    /// Высота подошвы фигур: у веб-доски поле на y = 0, у процедурной — верх клеток 0.06.
    private var pieceY: Float { webStyle ? 0 : 0.06 }

    /// Всё, что лежит на доске: при развороте доски поворачивается целиком (как поворотный стол).
    private let world = SCNNode()
    private let themeBoardHolder = SCNNode()
    private var lastBoard: [[Piece?]]?
    private var flipToken = 0
    private(set) var isFlipping = false

    init() {
        buildBoard()
        buildLighting()
        buildCamera()
        world.addChildNode(boardNode)
        world.addChildNode(themeBoardHolder)
        world.addChildNode(piecesNode)
        world.addChildNode(highlightNode)
        scnScene.rootNode.addChildNode(world)
    }

    // ---------- Доска ----------

    private func buildBoard() {
        let light = UIColor(red: 0.90, green: 0.82, blue: 0.68, alpha: 1)
        let dark = UIColor(red: 0.42, green: 0.27, blue: 0.17, alpha: 1)
        for row in 0..<8 {
            for col in 0..<8 {
                let box = SCNBox(width: tileSize, height: 0.12, length: tileSize, chamferRadius: 0)
                let mat = SCNMaterial()
                mat.diffuse.contents = (row + col) % 2 == 0 ? light : dark
                mat.specular.contents = UIColor.white
                box.materials = [mat]
                let node = SCNNode(geometry: box)
                node.position = boardPosition(row: row, col: col, y: -0.06)
                node.name = "tile_\(row)_\(col)"
                boardNode.addChildNode(node)
            }
        }
        // Основание доски
        let base = SCNBox(width: 8.6, height: 0.3, length: 8.6, chamferRadius: 0.05)
        let baseMat = SCNMaterial()
        baseMat.diffuse.contents = UIColor(red: 0.2, green: 0.12, blue: 0.08, alpha: 1)
        base.materials = [baseMat]
        let baseNode = SCNNode(geometry: base)
        baseNode.position = SCNVector3(0, -0.28, 0)
        boardNode.addChildNode(baseNode)
    }

    /// Позиция центра клетки (row 0 = ряд 8, col 0 = файл a), с учётом текущей ориентации доски.
    func boardPosition(row: Int, col: Int, y: Float) -> SCNVector3 {
        var r = row, c = col
        if orientation == .black { r = 7 - row; c = 7 - col }
        let x = Float(c) - 3.5
        let z = Float(r) - 3.5
        return SCNVector3(x, y, z)
    }

    func setOrientation(_ color: PieceColor) {
        orientation = color
        themeBoardHolder.eulerAngles.y = color == .black ? .pi : 0
        // Фигуры и клетки переставляются при следующем setPosition/обновлении подсветки.
    }

    /// Развернуть доску к другой стороне. В веб-сцене — плавный поворот всего стола на 180° (1,1 с, как
    /// setOrientation в вебе), затем фигуры перестраиваются в новой ориентации; иначе — сразу.
    func flip(to color: PieceColor, board: [[Piece?]], animated: Bool = true) {
        guard color != orientation || isFlipping else { return }
        flipToken += 1
        let token = flipToken
        guard animated, webStyle else {
            finishFlip(to: color, board: board)
            return
        }
        isFlipping = true
        world.removeAction(forKey: "flip")
        let startYaw = world.eulerAngles.y
        let total: Double = 1.1
        world.runAction(.customAction(duration: total) { [weak self] node, t in
            guard self != nil else { return }
            let k = ChessScene.easeInOut(Float(min(1, Double(t) / total)))
            node.eulerAngles.y = startYaw + (.pi - startYaw) * k
        }, forKey: "flip") { [weak self] in
            DispatchQueue.main.async {
                guard let self, token == self.flipToken else { return }
                self.finishFlip(to: color, board: self.lastBoard ?? board)
            }
        }
    }

    private func finishFlip(to color: PieceColor, board: [[Piece?]]) {
        world.removeAction(forKey: "flip")
        world.eulerAngles.y = 0
        isFlipping = false
        setOrientation(color)
        setPosition(board)
        if let h = lastHighlights { setHighlights(selected: h.selected, targets: h.targets, lastMove: h.lastMove, check: h.check, cursor: h.cursor, captures: h.captures) }
    }

    // ---------- Освещение ----------

    private let ambientNode = SCNNode()
    private let sunNode = SCNNode()
    private let fillNode = SCNNode()
    private let rimNode = SCNNode()

    /// Свет вселенной по CM.Boards[тема].light: полусферный (окружение + заливка), солнце с тенями
    /// спереди-слева от игрока и контровой сзади-справа. Коэффициенты подобраны по снимкам веба.
    private func applyLightProfile(_ p: ThemeProfile) {
        ambientNode.light?.color = Self.mix(p.hemiSky, p.hemiGround, 0.35)
        ambientNode.light?.intensity = CGFloat(p.hemi * 520)
        sunNode.light?.color = p.sun
        sunNode.light?.intensity = CGFloat(p.sunI * 520)
        sunNode.position = SCNVector3(-5, 11, 6)
        sunNode.look(at: SCNVector3Zero)
        sunNode.light?.orthographicScale = 6.5
        sunNode.light?.shadowRadius = 3
        sunNode.light?.shadowSampleCount = 8
        sunNode.light?.shadowMapSize = CGSize(width: 2048, height: 2048)
        sunNode.light?.shadowColor = UIColor(white: 0, alpha: 0.42)
        sunNode.light?.shadowBias = 0.02
        fillNode.light?.intensity = 0
        rimNode.light?.intensity = CGFloat(0.45 * 520)
        rimNode.position = SCNVector3(6, 6, -7)
        rimNode.look(at: SCNVector3Zero)
        scnScene.lightingEnvironment.contents = Self.roomEnvironment(sky: p.hemiSky, ground: p.hemiGround)
        scnScene.lightingEnvironment.intensity = CGFloat(p.env * 1.25)
    }

    private static func mix(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa); b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: ar + (br - ar) * t, green: ag + (bg - ag) * t, blue: ab + (bb - ab) * t, alpha: 1)
    }

    /// Окружение для отражений (аналог RoomEnvironment в вебе): небо сверху, пол снизу и светлые панели-софтбоксы.
    private static func roomEnvironment(sky: UIColor, ground: UIColor) -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let colors = [sky.cgColor, mix(sky, ground, 0.5).cgColor, ground.cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            cg.setFillColor(UIColor(white: 1, alpha: 0.95).cgColor)
            for (x, y, w, h) in [(40.0, 30.0, 90.0, 40.0), (200, 20, 120, 34), (380, 34, 80, 44), (120, 96, 50, 26), (330, 100, 60, 22)] {
                cg.fill(CGRect(x: x, y: y, width: w, height: h))
            }
        }
    }

    private func buildLighting() {
        let ambient = ambientNode
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        ambient.light?.color = UIColor(white: 1.0, alpha: 1)
        scnScene.rootNode.addChildNode(ambient)

        let directional = sunNode
        directional.light = SCNLight()
        directional.light?.type = .directional
        directional.light?.intensity = 900
        directional.light?.castsShadow = true
        directional.light?.shadowRadius = 4
        directional.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        directional.light?.shadowSampleCount = 4
        directional.light?.shadowColor = UIColor(white: 0, alpha: 0.5)
        directional.light?.automaticallyAdjustsShadowProjection = false
        directional.light?.orthographicScale = 7
        directional.light?.zNear = 1
        directional.light?.zFar = 40
        directional.position = SCNVector3(5, 10, 5)
        directional.look(at: SCNVector3(0, 0, 0))
        scnScene.rootNode.addChildNode(directional)

        let fill = fillNode
        fill.light = SCNLight()
        fill.light?.type = .omni
        fill.light?.intensity = 300
        fill.position = SCNVector3(-6, 6, -6)
        scnScene.rootNode.addChildNode(fill)

        rimNode.light = SCNLight()
        rimNode.light?.type = .directional
        rimNode.light?.intensity = 0
        scnScene.rootNode.addChildNode(rimNode)

        let flash = SCNLight()
        flash.type = .omni
        flash.color = UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1)
        flash.attenuationEndDistance = 6
        flash.intensity = 0
        flashNode.light = flash
        scnScene.rootNode.addChildNode(flashNode)
    }

    // ---------- Камера (орбитальная, аналог управления из оригинала) ----------

    // Пределы камеры. Наклон: от 12° над доской (почти вровень) до 85° (почти сверху),
    // никогда под доску и не за зенит. Дистанция: ближе 10.5 доска вылезает за края
    // экрана, дальше 22 становится мелкой.
    static let minElevation: Float = 12 * .pi / 180
    static let maxElevation: Float = 85 * .pi / 180
    static let minDistance: Float = 5
    static let maxDistance: Float = 22
    /// Общий множитель дистанции камеры (tvOS чуть ближе: экран дальше от глаз).
    static var distanceScale: Float = 1
    /// Значки фигур над головами в нестандартных вселенных (как в вебе).
    static var showBadges = false

    /// Сигналы сцены для звука: контакт при взятии и остановка на льду (хоккей).
    var onImpact: (() -> Void)?
    var onSlideStop: (() -> Void)?

    /// Временные смещения камеры в кинорежиме (погоня/облёт); складываются с пользовательскими.
    private var cineAzimuth: Float = 0
    private var cineElevation: Float = 0
    private var cineDistance: Float = 0          // доля сближения в киноплане (−0.35 = на 35% ближе); после хода возвращается к зуму пользователя
    private var shakeAmp: Float = 0               // дрожь камеры на ударе
    private var distance: Float = 11
    private var azimuth: Float = 0            // поворот вокруг Y, без ограничений
    private var elevation: Float = 0.9         // угол наклона камеры
    private var zoom: Float = 1                // веб-сцена: множитель к дистанции «вся доска в кадре»
    // Цели плавной камеры: кнопки, пульт и пресеты двигают цель, кадр догоняет её с затуханием
    private var goalAzimuth: Float = 0
    private var goalElevation: Float = 0.9
    private var goalDistance: Float = 11
    private var goalZoom: Float = 1
    private var camRate: Float = 7             // скорость догоняния, 1/с (больше — резче)
    private var camLastTime: TimeInterval = -1
    private var viewAspect: Float = 16.0 / 9.0
    private var fitCache: (key: String, d: Float, target: SCNVector3)?
    private var lookTarget = SCNVector3Zero
    private(set) var currentPreset: CameraPreset = .normal

    private func buildCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 45
        camera.zFar = 100
        camera.zNear = 0.1
        cameraNode.camera = camera
        cameraOrbit.addChildNode(cameraNode)
        scnScene.rootNode.addChildNode(cameraOrbit)
        applyCameraTransform()
    }

    /// Ориентация угла обзора: на узком (портретном) экране 45° задаём по горизонтали,
    /// чтобы вся ширина доски помещалась при любом повороте; на широком — по вертикали.
    /// Веб-сцена: перспектива 30° по вертикали и кадр «вся доска с рамкой и фигурами», как fitFrame в вебе.
    func updateViewAspect(_ aspect: CGFloat) {
        guard let camera = cameraNode.camera, aspect > 0 else { return }
        if webStyle {
            if camera.projectionDirection != .vertical { camera.projectionDirection = .vertical }
            if camera.fieldOfView != 30 { camera.fieldOfView = 30 }
            if abs(Float(aspect) - viewAspect) > 0.001 {
                viewAspect = Float(aspect)
                fitCache = nil
                applyCameraTransform()
            }
            return
        }
        let direction: SCNCameraProjectionDirection = aspect < 1 ? .horizontal : .vertical
        if camera.projectionDirection != direction { camera.projectionDirection = direction }
    }

    /// Дистанция и точка взгляда, при которых в кадр целиком входят поле с краем рамки и верхушки фигур
    /// (порт fitFrame из js/three/board3d.js: бинарный поиск + центровка по вертикали).
    private func fitFrame(az: Float, el: Float) -> (d: Float, target: SCNVector3) {
        let key = String(format: "%.4f|%.4f|%.4f|%@", az, el, viewAspect, currentTheme.rawValue)
        if let c = fitCache, c.key == key { return (c.d, c.target) }
        let H = profile?.fitHeight ?? 1.2
        var pts: [SIMD3<Float>] = []
        for x: Float in [-4.4, 4.4] { for z: Float in [-4.4, 4.4] { pts.append(SIMD3(x, 0, z)) } }
        for x: Float in [-3.9, 3.9] { for z: Float in [-3.9, 3.9] { pts.append(SIMD3(x, H, z)) } }
        let dir = SIMD3<Float>(sin(az) * cos(el), sin(el), cos(az) * cos(el))
        let fwd = SIMD3<Float>(-sin(az), 0, -cos(az))
        let tanY = tan(15 * Float.pi / 180), tanX = tanY * viewAspect
        func measure(_ d: Float, _ tgt: SIMD3<Float>) -> (Float, Float, Float, Float) {
            let pos = tgt + dir * d
            let f = simd_normalize(tgt - pos)
            let r = simd_normalize(simd_cross(f, SIMD3<Float>(0, 1, 0)))
            let u = simd_cross(r, f)
            var minX = Float.infinity, maxX = -Float.infinity, minY = Float.infinity, maxY = -Float.infinity
            for p in pts {
                let v = p - pos
                let z = simd_dot(v, f)
                let x = simd_dot(v, r) / (z * tanX), y = simd_dot(v, u) / (z * tanY)
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
            return (minX, maxX, minY, maxY)
        }
        let mx: Float = 0.985, my: Float = 0.97
        var target = SIMD3<Float>(0, 0, 0)
        var d: Float = 20
        for _ in 0..<4 {
            var lo: Float = 2, hi: Float = 90
            for _ in 0..<28 {
                let mid = (lo + hi) / 2
                let r = measure(mid, target)
                if r.0 > -mx && r.1 < mx && r.2 > -my && r.3 < my { hi = mid } else { lo = mid }
            }
            d = hi
            let r1 = measure(d, target)
            let c1 = (r1.2 + r1.3) / 2
            let r2 = measure(d, target + fwd * 0.5)
            let k = ((r2.2 + r2.3) / 2 - c1) / 0.5
            if abs(k) > 1e-4 { target -= fwd * (c1 / k) }
        }
        let t = SCNVector3(target.x, target.y, target.z)
        fitCache = (key, d, t)
        return (d, t)
    }

    private func applyCameraTransform() {
        azimuth = azimuth.truncatingRemainder(dividingBy: 2 * .pi)
        elevation = min(Self.maxElevation, max(Self.minElevation, elevation))
        distance = min(Self.maxDistance, max(Self.minDistance, distance))
        let az = azimuth + cineAzimuth
        let el = min(Self.maxElevation, max(Self.minElevation, elevation + cineElevation))
        var dist: Float
        var target = SCNVector3Zero
        if webStyle {
            // Кадр считаем по углу без кинодобавок, чтобы облёт не «дышал» дистанцией
            let f = fitFrame(az: azimuth, el: elevation)
            dist = f.d * zoom * Self.distanceScale * (1 + cineDistance)
            target = f.target
        } else {
            dist = max(3.5, distance * (1 + cineDistance))
        }
        let x = dist * sin(az) * cos(el)
        let y = dist * sin(el)
        let z = dist * cos(az) * cos(el)
        let jx = shakeAmp * Float.random(in: -1...1), jy = shakeAmp * Float.random(in: -1...1)
        cameraNode.position = SCNVector3(target.x + x + jx, target.y + y + jy, target.z + z)
        lookTarget = SCNVector3(cameraOrbit.position.x + target.x, cameraOrbit.position.y + target.y, cameraOrbit.position.z + target.z)
        // Горизонт всегда прямо: камера смотрит в центр с вертикальным «верхом», без крена влево-вправо
        cameraNode.look(at: lookTarget, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
    }

    /// Плавная камера: каждое изменение двигает цель, а кадр экспоненциально догоняет её (без рывков).
    private func driveCamera(rate: Float? = nil) {
        if let rate { camRate = rate }
        goalElevation = min(Self.maxElevation, max(Self.minElevation, goalElevation))
        goalDistance = min(Self.maxDistance, max(Self.minDistance, goalDistance))
        goalZoom = min(1.7, max(0.5, goalZoom))
        guard cameraNode.action(forKey: "camDrive") == nil else { return }
        camLastTime = -1
        cameraNode.runAction(.customAction(duration: 3600) { [weak self] node, t in
            guard let self else { return }
            let now = Double(t)
            let dt = Float(self.camLastTime < 0 ? 1.0 / 60 : min(0.1, max(0, now - self.camLastTime)))
            self.camLastTime = now
            let k = 1 - exp(-self.camRate * dt)
            self.azimuth += (self.goalAzimuth - self.azimuth) * k
            self.elevation += (self.goalElevation - self.elevation) * k
            self.distance += (self.goalDistance - self.distance) * k
            self.zoom = exp(log(self.zoom) + (log(self.goalZoom) - log(self.zoom)) * k)
            let done = abs(self.goalAzimuth - self.azimuth) < 0.0005 && abs(self.goalElevation - self.elevation) < 0.0005
                && abs(self.goalDistance - self.distance) < 0.001 && abs(self.goalZoom - self.zoom) < 0.0005
            if done {
                self.azimuth = self.goalAzimuth; self.elevation = self.goalElevation
                self.distance = self.goalDistance; self.zoom = self.goalZoom
            }
            self.applyCameraTransform()
            if done { DispatchQueue.main.async { node.removeAction(forKey: "camDrive") } }
        }, forKey: "camDrive")
    }

    /// Драг одним пальцем / тачпад пульта: горизонталь — азимут, вертикаль — наклон (дельты в радианах).
    func rotateCamera(deltaAzimuth: Float, deltaElevation: Float) {
        goalAzimuth += deltaAzimuth
        goalElevation += deltaElevation
        driveCamera(rate: 12)
    }

    /// Поворот вокруг доски на фиксированный угол — кнопки влево/вправо.
    func rotateBy(_ radians: Float) {
        goalAzimuth += radians
        driveCamera(rate: 6)
    }

    /// Наклон на фиксированный угол — кнопки выше/ниже.
    func tiltBy(_ radians: Float) {
        goalElevation += radians
        driveCamera(rate: 6)
    }

    /// Зум пинчем и кнопками — множитель к дистанции, в пределах minDistance…maxDistance.
    func zoomBy(_ factor: Float) {
        goalDistance *= factor
        goalZoom *= factor
        driveCamera(rate: 8)
    }

    /// Пресет камеры: сброс вращения и дистанции. Вызывается при смене ракурса в настройках,
    /// двойным тапом и кнопкой «сброс». Переход плавный (как animateView в вебе).
    func setCameraPreset(_ preset: CameraPreset, animated: Bool = true) {
        currentPreset = preset
        // Ближайший к текущему полный оборот: камера не крутится лишний круг
        goalAzimuth = (azimuth / (2 * .pi)).rounded() * 2 * .pi
        if let p = profile {
            let base = p.elevation
            let deg: Float
            switch preset {
            case .normal: deg = base - 22
            case .top: deg = 80
            case .low: deg = max(18, base - 30)
            }
            goalElevation = deg * .pi / 180
            goalZoom = preset == .normal && viewAspect > 1.3 ? 0.93 : 1
        } else {
            switch preset {
            case .normal: goalDistance = 11 * Self.distanceScale; goalElevation = 0.9
            case .top: goalDistance = 12 * Self.distanceScale; goalElevation = Self.maxElevation
            case .low: goalDistance = 9.5 * Self.distanceScale; goalElevation = Self.minElevation + 0.05
            }
        }
        if animated {
            driveCamera(rate: 5)
        } else {
            cameraNode.removeAction(forKey: "camDrive")
            azimuth = goalAzimuth; elevation = goalElevation; distance = goalDistance; zoom = goalZoom
            applyCameraTransform()
        }
    }

    // ---------- Фигуры ----------

    func setTheme(_ theme: ThemeKey) {
        currentTheme = theme
        profile = Self.themeProvider?(theme)
        scnScene.rootNode.removeAction(forKey: "owl")
        scnScene.rootNode.childNode(withName: "owlFlight", recursively: false)?.removeFromParentNode()
        if theme == .magic, Self.owlProvider != nil { scheduleOwl(after: 7) }
        themeBoardHolder.childNodes.forEach { $0.removeFromParentNode() }
        if let p = profile {
            boardNode.isHidden = true
            themeBoardHolder.addChildNode(p.board.clone())
            themeBoardHolder.eulerAngles.y = orientation == .black ? .pi : 0
            applyLightProfile(p)
            fitCache = nil
            setCameraPreset(currentPreset, animated: false)
        } else {
            boardNode.isHidden = false
        }
    }

    private var mateShownOn: Square?
    private var lastCheck: Square?

    private static var badgeCache: [String: UIImage] = [:]

    private static func badgeImage(kind: PieceKind, color: PieceColor) -> UIImage {
        let key = "\(kind.rawValue)\(color.letter)"
        if let c = badgeCache[key] { return c }
        let size: CGFloat = 128
        let glyphs: [PieceKind: String] = [.king: "♚", .queen: "♛", .rook: "♜", .bishop: "♝", .knight: "♞", .pawn: "♟", .none: ""]
        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            // Как badgeMaterial в вебе: кремовый круг с золотым ободом у белых, тёмный с красным у чёрных
            let white = color == .white
            let rect = CGRect(x: 10, y: 10, width: size - 20, height: size - 20)
            (white ? UIColor(hex: 0xFBF6E9) : UIColor(hex: 0x1C1A26)).setFill()
            let circle = UIBezierPath(ovalIn: rect); circle.fill()
            (white ? UIColor(hex: 0xD9A531) : UIColor(hex: 0xD84A4A)).setStroke()
            circle.lineWidth = 8; circle.stroke()
            let glyph = (glyphs[kind] ?? "") + "\u{FE0E}"
            let ink = white ? UIColor(hex: 0x1C1A26) : UIColor(hex: 0xFBF6E9)
            // Глиф вписываем в 56 % круга по реальным границам рисунка (в Apple Symbols он смещён)
            var font = UIFont(name: "AppleSymbols", size: 100) ?? UIFont.systemFont(ofSize: 100)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: [.font: font]))
            var ink0 = CTLineGetImageBounds(line, nil)
            let k = min(1.2, (size * 0.56) / max(ink0.width, ink0.height, 1))
            font = font.withSize(100 * k)
            let line2 = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: [.font: font, .foregroundColor: ink]))
            ink0 = CTLineGetImageBounds(line2, nil)
            let cg = UIGraphicsGetCurrentContext()!
            cg.saveGState()
            cg.translateBy(x: 0, y: size); cg.scaleBy(x: 1, y: -1)
            cg.textPosition = CGPoint(x: size / 2 - ink0.midX, y: size / 2 - ink0.midY)
            CTLineDraw(line2, cg)
            cg.restoreGState()
        }
        badgeCache[key] = img
        return img
    }

    private func addBadge(to holder: PieceHolder, piece: Piece) {
        let top = holder.modelHeight ?? max(holder.tilt.boundingBox.max.y, 0.8)
        let size: CGFloat = webStyle ? 0.3 : 0.42
        let plane = SCNPlane(width: size, height: size)
        let mat = SCNMaterial()
        mat.diffuse.contents = Self.badgeImage(kind: piece.kind, color: piece.color)
        mat.lightingModel = .constant
        mat.isDoubleSided = true
        mat.readsFromDepthBuffer = false
        mat.writesToDepthBuffer = false
        plane.materials = [mat]
        let node = SCNNode(geometry: plane)
        node.name = "badge"
        node.renderingOrder = 20
        node.castsShadow = false
        node.position = SCNVector3(0, top + Float(size) * 0.72, 0)
        let bb = SCNBillboardConstraint(); bb.freeAxes = .all
        node.constraints = [bb]
        holder.addChildNode(node)
    }

    /// Полная перестройка фигур по текущей доске модели.
    func setPosition(_ board: [[Piece?]]) {
        lastBoard = board
        if isFlipping { return }   // доска докрутится и перестроится сама
        piecesNode.childNodes.forEach { $0.removeFromParentNode() }
        mateShownOn = nil
        liftedSquare = nil
        for row in 0..<8 {
            for col in 0..<8 {
                guard let piece = board[row][col] else { continue }
                let holder = PieceHolder(kind: piece.kind, color: piece.color)
                holder.restYaw = facingYaw(piece: piece)
                holder.eulerAngles.y = holder.restYaw
                if let web = Self.pieceProvider?(piece, currentTheme) {
                    holder.tilt.addChildNode(web.node)
                    holder.modelHeight = web.height
                } else {
                    holder.tilt.addChildNode(PieceFactory.makeNode(piece: piece, theme: currentTheme))
                }
                if Self.showBadges, currentTheme != .classic { addBadge(to: holder, piece: piece) }
                holder.position = boardPosition(row: row, col: col, y: pieceY)
                holder.name = "piece_\(row)_\(col)"
                piecesNode.addChildNode(holder)
            }
        }
    }

    /// Поворот фигуры «лицом к сопернику» (правило js/three: faceOpponent и yaw темы классика).
    /// Модели смотрят носом в +z; при ориентации белых белые стоят на +z, при чёрных — на −z,
    /// поэтому при перевороте доски поворот сдвигается на π.
    private func facingYaw(piece: Piece) -> Float {
        var yaw: Float = 0
        if currentTheme != .classic {
            yaw = piece.color == .white ? Float.pi : 0
        } else if piece.kind == .knight {
            yaw = piece.color == .white ? -0.5 : Float.pi - 0.5
        }
        if orientation == .black { yaw += Float.pi }
        return yaw
    }

    /// Анимированный ход: фигура летит дугой, поворачивается по курсу, наклоняется вперёд,
    /// приземляется с приплюском. Рокировка двигает и ладью. Взятие — эффекты темы в момент контакта
    /// (captureFx). Возвращает false, если фигуры нет на исходной клетке — тогда нужна перестройка.
    @discardableResult
    func animateMove(from: Square, to: Square, promoted: Bool, cinematic: Bool = false, captureFx: Bool = false,
                     duration: TimeInterval = 0.3, completion: @escaping () -> Void) -> Bool {
        _ = promoted
        _ = duration
        let fromName = "piece_\(from.row)_\(from.file)"
        guard let mover = piecesNode.childNode(withName: fromName, recursively: false) as? PieceHolder else {
            completion()
            return false
        }
        let toName = "piece_\(to.row)_\(to.file)"
        let total = MotionTiming.duration(from: from, to: to, cinematic: cinematic)
        if isFlipping, let board = lastBoard { finishFlip(to: orientation == .white ? .black : .white, board: board) }
        let target = boardPosition(row: to.row, col: to.file, y: pieceY)

        // Жертва: на клетке назначения либо (взятие на проходе) рядом
        var victim: PieceHolder?
        if let node = piecesNode.childNode(withName: toName, recursively: false) as? PieceHolder, node !== mover {
            victim = node
        } else if mover.kind == .pawn, from.file != to.file,
                  let node = piecesNode.childNode(withName: "piece_\(from.row)_\(to.file)", recursively: false) as? PieceHolder,
                  node.kind == .pawn, node.color != mover.color {
            victim = node
        }
        victim?.name = nil

        // Ладья при рокировке
        var rook: PieceHolder?
        var rookToName = ""
        var rookTarget = SCNVector3Zero
        if mover.kind == .king, abs(to.file - from.file) == 2 {
            let rookFrom = to.file > from.file ? 7 : 0
            let rookTo = to.file > from.file ? 5 : 3
            if let node = piecesNode.childNode(withName: "piece_\(from.row)_\(rookFrom)", recursively: false) as? PieceHolder {
                node.name = nil
                rook = node
                rookToName = "piece_\(to.row)_\(rookTo)"
                rookTarget = boardPosition(row: to.row, col: rookTo, y: pieceY)
            }
        }

        let start = mover.position
        let dx = target.x - start.x, dz = target.z - start.z
        let dist = (dx * dx + dz * dz).squareRoot()
        let isKnight = mover.kind == .knight
        let slide = currentTheme == .hockey && !isKnight   // хоккей: фигуры скользят по льду
        let lift: Float = slide ? 0.02 : isKnight ? (cinematic ? 1.1 : 0.9) : 0.28 + dist * 0.02
        let lean: Float = isKnight ? 0.22 : 0.12

        let handled = FlagBox()
        let impact = {
            guard let victim, !handled.on else { return }
            handled.on = true
            self.onImpact?()
            if captureFx || cinematic { self.impactFlair(at: target, cinematic: cinematic) }
            self.impactEffects(victim: victim, at: target, dirX: dx, dirZ: dz, captureFx: captureFx,
                               lance: isKnight && self.currentTheme == .magic)
        }
        let pace: Float = cinematic ? 1.35 : 1
        let moveAction = profile.map { webMotion(mover, style: $0.motion, from: start, to: target, knight: isKnight, pace: pace,
                                                 onArrive: victim != nil ? impact : nil) }
            ?? hopAction(mover, from: start, to: target, total: total, lift: lift, lean: lean,
                         impactAt: victim != nil ? Float(MotionTiming.impactFraction) : nil, onImpact: impact,
                         slide: slide, slowMo: cinematic && victim != nil)
        if let rook {
            let rookStart = rook.position
            let rookDist = rookTarget.x - rookStart.x
            let rookLift: Float = 0.28 + abs(rookDist) * 0.02
            let rookAction = profile.map { .sequence([.wait(duration: 0.12), webMotion(rook, style: $0.motion, from: rookStart, to: rookTarget, knight: false, pace: pace, onArrive: nil)]) }
                ?? hopAction(rook, from: rookStart, to: rookTarget, total: total, lift: rookLift, lean: 0.1, impactAt: nil, onImpact: nil)
            rook.runAction(rookAction) { [weak rook] in
                guard let rook else { return }
                rook.position = rookTarget
                rook.eulerAngles.y = rook.restYaw
                rook.tilt.eulerAngles = SCNVector3Zero
                rook.tilt.scale = SCNVector3(1, 1, 1)
                rook.name = rookToName
            }
        }
        if cinematic { runCinematicCamera(following: mover, duration: total, dirX: dx, dirZ: dz) }
        mover.runAction(moveAction) { [weak mover] in
            if let victim, !handled.on {
                // Анимация прервана до контакта — жертву убираем без эффектов
                handled.on = true
                victim.removeFromParentNode()
            }
            guard let mover else { return }
            mover.position = target
            mover.eulerAngles.y = mover.restYaw
            mover.tilt.eulerAngles = SCNVector3Zero
            mover.tilt.scale = SCNVector3(1, 1, 1)
            mover.name = toName
            DispatchQueue.main.async { completion() }
        }
        return true
    }

    /// Действие одного прыжка фигуры: дуга, поворот по курсу, наклон и приплюск при посадке.
    private func hopAction(_ holder: PieceHolder, from start: SCNVector3, to end: SCNVector3, total: Double,
                           lift: Float, lean: Float, impactAt: Float?, onImpact: (() -> Void)?,
                           slide: Bool = false, slowMo: Bool = false) -> SCNAction {
        let dx = end.x - start.x, dz = end.z - start.z
        let heading = atan2(dx, dz)
        let startYaw = holder.eulerAngles.y
        let endYaw = holder.restYaw
        var fired = false
        var stopped = false
        // Замедление на ударе: с 75% пути полсекунды время течёт втрое медленнее.
        let slowStart = 0.75 * total, slowLen = 0.5, slowRate = 0.3
        let realTotal = total + (slowMo ? slowLen * (1 - slowRate) : 0)
        return SCNAction.customAction(duration: realTotal) { [weak holder, weak self] _, elapsed in
            guard let holder else { return }
            var t = Double(elapsed)
            if slowMo {
                if t > slowStart + slowLen { t = slowStart + slowLen * slowRate + (t - slowStart - slowLen) }
                else if t > slowStart { t = slowStart + (t - slowStart) * slowRate }
            }
            let raw = Float(min(1, t / total))
            if slide {
                // Скольжение: быстрый разгон, плавное торможение, откат корпуса назад на остановке
                let e = 1 - pow(1 - raw, 2.4)
                holder.position = SCNVector3(start.x + dx * e, 0.06, start.z + dz * e)
                holder.eulerAngles.y = raw < 0.15 ? ChessScene.lerpAngle(startYaw, heading, ChessScene.easeOut(raw / 0.15))
                                     : raw > 0.9 ? ChessScene.lerpAngle(heading, endYaw, ChessScene.easeInOut((raw - 0.9) / 0.1)) : heading
                let fwd = lean * sin(Float.pi * min(1, raw / 0.6)) * (raw < 0.6 ? 1 : 0)
                let back = raw > 0.75 ? -lean * 0.9 * sin(Float.pi * min(1, (raw - 0.75) / 0.25)) : 0
                holder.tilt.eulerAngles.x = fwd + back
                holder.tilt.scale = SCNVector3(1, 1, 1)
                if raw > 0.8, !stopped {
                    stopped = true
                    self?.spawnBurst(at: end, color: UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1), rate: 220)
                    self?.onSlideStop?()
                }
                if let impactAt, !fired, raw >= impactAt { fired = true; onImpact?() }
                return
            }
            let e = ChessScene.easeInOut(raw)
            holder.position = SCNVector3(start.x + dx * e, 0.06 + sin(Float.pi * e) * lift, start.z + dz * e)
            let yaw: Float
            if raw < 0.2 {
                yaw = ChessScene.lerpAngle(startYaw, heading, ChessScene.easeOut(raw / 0.2))
            } else if raw > 0.8 {
                yaw = ChessScene.lerpAngle(heading, endYaw, ChessScene.easeInOut((raw - 0.8) / 0.2))
            } else {
                yaw = heading
            }
            holder.eulerAngles.y = yaw
            holder.tilt.eulerAngles.x = lean * sin(Float.pi * e)
            if raw > 0.88 {
                let s = sin(Float.pi * (raw - 0.88) / 0.12)
                holder.tilt.scale = SCNVector3(1 + 0.08 * s, 1 - 0.14 * s, 1 + 0.08 * s)
            } else {
                holder.tilt.scale = SCNVector3(1, 1, 1)
            }
            if let impactAt, !fired, raw >= impactAt {
                fired = true
                onImpact?()
            }
        }
    }

    /// Ход в стиле вселенной — порт movePiece из js/three/board3d.js: машинка разворачивается и едет с
    /// вращением колёс, хоккеист катится толчками и тормозит боком с ледяной крошкой, персонажи скачут
    /// с приплюском, классика и кони летят дугой. onArrive — момент контакта (82 % пути), как в вебе.
    private func webMotion(_ p: PieceHolder, style: String, from start: SCNVector3, to end: SCNVector3,
                           knight: Bool, pace: Float, onArrive: (() -> Void)?) -> SCNAction {
        let sx = start.x, sz = start.z, sy = start.y - pieceY
        let tx = end.x, tz = end.z, y0 = pieceY
        let dist = hypot(tx - sx, tz - sz)
        let endYaw = p.restYaw
        let startYaw = p.eulerAngles.y
        let heading = atan2(tx - sx, tz - sz)
        let dur = min(0.75, 0.3 + dist * 0.07) * pace
        let m = p.tilt
        var arrived = false
        func arrive(_ t: Float) { if !arrived, t >= 0.82 { arrived = true; onArrive?() } }
        let wheels = m.childNodes { n, _ in n.name == "wheel" }
        let reels = m.childNodes { n, _ in n.name == "reel" }
        var lastT: Float = 0
        func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
        func finish() {
            if !arrived { arrived = true; onArrive?() }
        }

        if style == "drive" && !knight {
            let turn = 0.16 * pace, back = 0.2 * pace, total = turn + dur + back
            return .customAction(duration: TimeInterval(total)) { _, el in
                let time = min(total, Float(el)); let dt = max(0, time - lastT); lastT = time
                if time < turn {
                    p.eulerAngles.y = Self.lerpAngle(startYaw, heading, Self.easeInOut(time / turn))
                } else if time < turn + dur {
                    let k = (time - turn) / dur, ke = Self.easeInOut(k)
                    p.position = SCNVector3(lerp(sx, tx, ke), y0 + sy * (1 - ke) + sin(.pi * k) * 0.03, lerp(sz, tz, ke))
                    p.eulerAngles.y = heading
                    m.eulerAngles.x = -sin(.pi * k) * 0.05
                    let speed = (Float.pi * cos(.pi * (k - 0.5)) / 2) * dist / dur
                    for w in wheels { w.eulerAngles.x += speed * dt / 0.1 }
                    for r in reels { r.eulerAngles.x += dt * 9 }
                    arrive(k)
                } else {
                    p.position = SCNVector3(tx, y0, tz)
                    m.eulerAngles.x = 0
                    p.eulerAngles.y = Self.lerpAngle(heading, endYaw, Self.easeInOut(min(1, (time - turn - dur) / back)))
                    arrive(1)
                }
                if time >= total { finish() }
            }
        }

        if style == "float" && knight && onArrive != nil {
            // Маги, взятие всадником: прыжок к жертве, приземление перед ней, конь встаёт на дыбы и бьёт копьём;
            // жертву сбивает (impactEffects lance), всадник въезжает на клетку (жалоба 01.12.2026: «просто таранит»)
            let ux = (tx - sx) / max(0.001, dist), uz = (tz - sz) / max(0.001, dist)
            let reach: Float = min(0.78, dist * 0.5)
            let ax = tx - ux * reach, az = tz - uz * reach          // где приземляется перед жертвой
            let turn = 0.16 * pace, jump = (dur + 0.05) * pace, rear = 0.22 * pace, thrust = 0.12 * pace
            let hold = 0.18 * pace, ride = 0.32 * pace, back = 0.2 * pace
            let t1 = turn, t2 = t1 + jump, t3 = t2 + rear, t4 = t3 + thrust, t5 = t4 + hold, t6 = t5 + ride
            let total = t6 + back
            let dust = p.color == .white ? UIColor(red: 0.85, green: 0.82, blue: 0.77, alpha: 1) : UIColor(red: 0.42, green: 0.4, blue: 0.38, alpha: 1)
            var landed = false
            return .customAction(duration: TimeInterval(total)) { [weak self] _, el in
                let time = min(total, Float(el))
                if time < t1 {
                    p.eulerAngles.y = Self.lerpAngle(startYaw, heading, Self.easeInOut(time / turn))
                } else if time < t2 {
                    let k = (time - t1) / jump, e = Self.easeInOut(k)
                    p.position = SCNVector3(lerp(sx, ax, e), y0 + sy * (1 - e) + sin(.pi * e) * 0.8, lerp(sz, az, e))
                    p.eulerAngles.y = heading
                    m.eulerAngles.x = 0.18 * sin(.pi * e)
                } else if time < t3 {
                    // Приземление и подъём на дыбы: корпус откидывается назад, копьё заносится
                    if !landed { landed = true; self?.spawnDust(at: SCNVector3(ax, y0 + 0.05, az), color: dust, count: 8, size: 0.25) }
                    let k = (time - t2) / rear
                    p.position = SCNVector3(ax, y0, az)
                    m.eulerAngles.x = -0.32 * Self.easeOut(k)
                } else if time < t4 {
                    // Выпад копьём: резкий бросок вперёд с наклоном
                    let k = Self.easeOut((time - t3) / thrust)
                    p.position = SCNVector3(ax + ux * 0.22 * k, y0, az + uz * 0.22 * k)
                    m.eulerAngles.x = -0.32 + 0.62 * k
                    if k > 0.85 { arrive(1) }
                } else if time < t5 {
                    arrive(1)
                    let k = (time - t4) / hold
                    p.position = SCNVector3(ax + ux * 0.22, y0, az + uz * 0.22)
                    m.eulerAngles.x = 0.3 * (1 - Self.easeInOut(k))
                } else if time < t6 {
                    let k = Self.easeInOut((time - t5) / ride)
                    let bx = ax + ux * 0.22, bz = az + uz * 0.22
                    p.position = SCNVector3(lerp(bx, tx, k), y0, lerp(bz, tz, k))
                    m.eulerAngles.x = 0
                } else {
                    p.position = SCNVector3(tx, y0, tz)
                    m.eulerAngles = SCNVector3Zero
                    p.eulerAngles.y = Self.lerpAngle(heading, endYaw, Self.easeInOut(min(1, (time - t6) / back)))
                }
                if time >= total { finish() }
            }
        }

        if style == "float" && !knight {
            // Маги: каменная фигура поворачивается и со скрежетом скользит по доске, поднимая пыль (порт movePiece 'float')
            let turn = 0.16 * pace, back = 0.2 * pace
            let glide = dur + 0.12 * pace
            let total = turn + glide + back
            let dust = p.color == .white ? UIColor(red: 0.85, green: 0.82, blue: 0.77, alpha: 1) : UIColor(red: 0.42, green: 0.4, blue: 0.38, alpha: 1)
            var puff: Float = 0
            return .customAction(duration: TimeInterval(total)) { [weak self] _, el in
                let time = min(total, Float(el)); let dt = max(0, time - lastT); lastT = time
                if time < turn {
                    p.eulerAngles.y = Self.lerpAngle(startYaw, heading, Self.easeInOut(time / turn))
                } else if time < turn + glide {
                    let k = (time - turn) / glide, ke = Self.easeInOut(k)
                    let x = lerp(sx, tx, ke), z = lerp(sz, tz, ke)
                    p.position = SCNVector3(x, y0 + sy * (1 - ke), z)
                    p.eulerAngles.y = heading
                    m.eulerAngles.z = sin(k * .pi * 6) * 0.025
                    m.eulerAngles.x = 0.04 * sin(.pi * k)
                    puff -= dt
                    if puff <= 0 {
                        puff = 0.07
                        self?.spawnDust(at: SCNVector3(x - sin(heading) * 0.25, y0 + 0.05, z - cos(heading) * 0.25), color: dust, count: 3, size: 0.18)
                    }
                    arrive(k)
                } else {
                    p.position = SCNVector3(tx, y0, tz)
                    m.eulerAngles = SCNVector3Zero
                    p.eulerAngles.y = Self.lerpAngle(heading, endYaw, Self.easeInOut(min(1, (time - turn - glide) / back)))
                    arrive(1)
                }
                if time >= total { finish() }
            }
        }

        if style == "skate" {
            let turn = 0.14 * pace, stop = 0.22 * pace, back = 0.2 * pace
            let glide = dur + (knight ? 0.12 * pace : 0)
            let total = turn + glide + stop + back
            let side: Float = Bool.random() ? -1 : 1
            let strides = Float(max(1, Int((dist * 0.9).rounded())))
            var stopped = false
            return .customAction(duration: TimeInterval(total)) { [weak self] _, el in
                let time = min(total, Float(el))
                if time < turn {
                    let k = Self.easeInOut(time / turn)
                    p.eulerAngles.y = Self.lerpAngle(startYaw, heading, k)
                    m.eulerAngles.x = 0.14 * k
                } else if time < turn + glide {
                    let k = (time - turn) / glide, ke = Self.easeInOut(k)
                    var y = sy * (1 - ke)
                    if knight {
                        y += sin(.pi * k) * 0.75
                        p.eulerAngles.y = heading + .pi * 2 * Self.easeInOut(k)
                        m.eulerAngles.x = 0.14 * (1 - k)
                        m.eulerAngles.z = 0
                    } else {
                        p.eulerAngles.y = heading
                        m.eulerAngles.z = sin(k * .pi * 2 * strides) * 0.12 * (1 - k * 0.7)
                        m.eulerAngles.x = 0.14 + 0.06 * sin(k * .pi)
                    }
                    p.position = SCNVector3(lerp(sx, tx, ke), y0 + y, lerp(sz, tz, ke))
                    arrive(k)
                } else if time < turn + glide + stop {
                    let k = (time - turn - glide) / stop
                    if !stopped {
                        stopped = true
                        self?.spawnBurst(at: end, color: UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1), rate: knight ? 160 : 260)
                        self?.onSlideStop?()
                    }
                    p.position = SCNVector3(tx, y0, tz)
                    p.eulerAngles.y = heading + side * (.pi / 2) * Self.easeOut(k)
                    m.eulerAngles.x = 0.14 * (1 - k)
                    m.eulerAngles.z = -side * 0.2 * sin(.pi * k)
                    arrive(1)
                } else {
                    let k = Self.easeInOut(min(1, (time - turn - glide - stop) / back))
                    p.eulerAngles.y = Self.lerpAngle(heading + side * .pi / 2, endYaw, k)
                    m.eulerAngles.x = 0
                    m.eulerAngles.z = 0
                }
                if time >= total { finish() }
            }
        }

        if style == "hop" {
            let hops = Float(max(1, min(3, Int(dist.rounded()))))
            let hopT = 0.22 * pace, settleT = 0.12 * pace
            let total = hopT * hops + settleT
            return .customAction(duration: TimeInterval(total)) { _, el in
                let time = min(total, Float(el)), raw = time / total
                let k = min(1, raw * total / (hopT * hops)), ke = Self.easeInOut(k)
                let hk = (k * hops).truncatingRemainder(dividingBy: 1)
                let hopH = (knight ? 0.55 : 0.22 + dist * 0.03) * sin(.pi * hk)
                p.position = SCNVector3(lerp(sx, tx, ke), y0 + sy * (1 - ke) + (k < 1 ? hopH : 0), lerp(sz, tz, ke))
                p.eulerAngles.y = k < 1 ? Self.lerpAngle(startYaw, heading, min(1, k * 4))
                                        : Self.lerpAngle(heading, endYaw, min(1, (time - hopT * hops) / settleT))
                let squash = k < 1 ? 1 - 0.1 * cos(.pi * 2 * hk) : 1
                let w = 1 / squash.squareRoot()
                m.scale = SCNVector3(w, squash, w)
                arrive(k)
                if time >= total { m.scale = SCNVector3(1, 1, 1); finish() }
            }
        }

        // Классика и прыжки коней: дуга с подъёмом (у машинки-коня — сальто с вращением колёс)
        let lift: Float = knight ? 0.9 : 0.28 + dist * 0.02
        let flipSpin = style == "drive" && knight
        let total = dur + (knight ? 0.1 : 0)
        return .customAction(duration: TimeInterval(total)) { _, el in
            let time = min(total, Float(el)); let dt = max(0, time - lastT); lastT = time
            let raw = time / total, e = Self.easeInOut(raw)
            p.position = SCNVector3(lerp(sx, tx, e), y0 + lerp(sy, 0, e) + sin(.pi * e) * lift, lerp(sz, tz, e))
            if flipSpin {
                p.eulerAngles.y = Self.lerpAngle(startYaw, endYaw, e) + .pi * 2 * Self.easeInOut(raw)
                for w in wheels { w.eulerAngles.x += dt * 25 }
            } else {
                p.eulerAngles.y = Self.lerpAngle(startYaw, endYaw, e)
            }
            arrive(e)
            if time >= total { finish() }
        }
    }

    private static func easeInOut(_ x: Float) -> Float { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
    private static func easeOut(_ x: Float) -> Float { 1 - pow(1 - x, 3) }

    private static func lerpAngle(_ a: Float, _ b: Float, _ t: Float) -> Float {
        var d = (b - a).truncatingRemainder(dividingBy: 2 * Float.pi)
        if d > Float.pi { d -= 2 * Float.pi } else if d < -Float.pi { d += 2 * Float.pi }
        return a + d * t
    }

    /// Эффекты взятия в момент контакта — порт fxShatter / fxCrash / fxZap / fxCheck из js/three.
    private func impactEffects(victim: PieceHolder, at pos: SCNVector3, dirX: Float, dirZ: Float, captureFx: Bool, lance: Bool = false) {
        victim.name = nil
        guard captureFx else {
            // Без спецэффектов жертва уменьшается и исчезает в облачке
            spawnBurst(at: pos, color: UIColor(white: 0.9, alpha: 1), rate: 300)
            victim.runAction(.sequence([
                .scale(to: 0.01, duration: 0.2),
                .removeFromParentNode()
            ]))
            return
        }
        switch currentTheme {
        case .classic:
            // Фигура раскалывается: осколки разлетаются, падают и гаснут
            victim.removeFromParentNode()
            spawnBurst(at: pos, color: UIColor(red: 1, green: 0.8, blue: 0.4, alpha: 1), rate: 700)
            for _ in 0..<10 {
                let shard = SCNNode(geometry: ChessScene.shardGeometry)
                let p0 = SCNVector3(pos.x, pos.y + 0.25, pos.z)
                shard.position = p0
                piecesNode.addChildNode(shard)
                let vx = dirX * Float.random(in: 0.4...1.2) + Float.random(in: -0.8...0.8)
                let vz = dirZ * Float.random(in: 0.4...1.2) + Float.random(in: -0.8...0.8)
                let vy = Float.random(in: 1.4...2.6)
                let fall = SCNAction.customAction(duration: 0.9) { node, time in
                    let s = Float(time)
                    node.position = SCNVector3(p0.x + vx * s, p0.y + vy * s - 2.6 * s * s, p0.z + vz * s)
                }
                shard.runAction(.sequence([fall, .scale(to: 0.01, duration: 0.15), .removeFromParentNode()]))
            }
        case .cars:
            // Таран: машинку подбрасывает, она кувыркается и взрывается облаком
            spawnBurst(at: pos, color: UIColor(red: 1, green: 0.55, blue: 0.1, alpha: 1), rate: 900)
            victim.runAction(.sequence([
                .group([
                    .moveBy(x: CGFloat(dirX * 0.7), y: 0.5, z: CGFloat(dirZ * 0.7), duration: 0.45),
                    .rotateBy(x: 0, y: CGFloat.pi * 4, z: 0, duration: 0.45)
                ]),
                .scale(to: 0.01, duration: 0.35),
                .removeFromParentNode()
            ]))
        case .hospital:
            // Разряд дефибриллятора: персонаж дрожит и лопается
            spawnBurst(at: pos, color: UIColor(red: 0.45, green: 0.95, blue: 0.85, alpha: 1), rate: 700)
            victim.runAction(.sequence([
                .customAction(duration: 0.3) { node, time in
                    let w = Float(1 + 0.1 * sin(Double(time) * 70))
                    node.scale = SCNVector3(w, w, w)
                },
                .scale(to: 1.4, duration: 0.12),
                .scale(to: 0.01, duration: 0.15),
                .removeFromParentNode()
            ]))
        case .magic:
            // Каменная фигура: удар качает её назад, она проскальзывает — и разлетается обломками в облаке пыли (fxSmash)
            let light = victim.color == .white
            spawnBurst(at: SCNVector3(pos.x + dirX * 0.1, pos.y + 0.5, pos.z + dirZ * 0.1), color: UIColor(red: 1, green: 0.96, blue: 0.87, alpha: 1), rate: 260)
            let base = victim.position
            let len = max(0.001, (dirX * dirX + dirZ * dirZ).squareRoot())
            let ux = dirX / len, uz = dirZ / len
            // Удар копьём всадника: фигуру отбрасывает дальше и опрокидывает навзничь, потом она рассыпается
            let knock: Float = lance ? 0.55 : 0.25, fallDur: Double = lance ? 0.45 : 0.32
            victim.runAction(.sequence([
                .customAction(duration: fallDur) { node, t in
                    guard let v = node as? PieceHolder else { return }
                    let raw = Float(t) / Float(fallDur)
                    let k = ChessScene.easeOut(min(1, raw * 2))
                    v.position = SCNVector3(base.x + ux * knock * k + Float.random(in: -0.015...0.015), base.y,
                                            base.z + uz * knock * k + Float.random(in: -0.015...0.015))
                    let tilt = lance ? ChessScene.easeOut(min(1, raw * 1.3)) * 1.25 : sin(min(1, raw * 1.6) * .pi) * 0.32
                    v.tilt.eulerAngles.x = uz * tilt
                    v.tilt.eulerAngles.z = -ux * tilt
                },
                .run { [weak self] node in
                    DispatchQueue.main.async { self?.shatterStone(at: node.position, light: light, dirX: ux, dirZ: uz) }
                },
                .removeFromParentNode()
            ]))
        case .hockey:
            // Хоккеиста впечатывают в борт: откидывается и уезжает по льду
            spawnBurst(at: pos, color: UIColor(white: 0.95, alpha: 1), rate: 600)
            victim.tilt.runAction(.rotateBy(x: -1.2, y: 0, z: 0, duration: 0.3))
            victim.runAction(.sequence([
                .group([.moveBy(x: CGFloat(dirX * 0.6), y: 0.25, z: CGFloat(dirZ * 0.6), duration: 0.35)]),
                .scale(to: 0.01, duration: 0.25),
                .removeFromParentNode()
            ]))
        }
    }

    /// Мат: поверженный король падает, над доской салютуют частицы (порт showMate из js/three).
    /// Вызывается каждым обновлением сцены — повторно для той же клетки не срабатывает.
    func announceMate(at square: Square, winnerIsWhite: Bool) {
        guard mateShownOn != square else { return }
        mateShownOn = square
        guard let king = piecesNode.childNode(withName: "piece_\(square.row)_\(square.file)", recursively: false) as? PieceHolder else { return }
        king.tilt.runAction(SCNAction.customAction(duration: 0.9) { node, time in
            let k = Float(min(1, Double(time) / 0.9))
            node.eulerAngles.x = -1.35 * (1 - pow(1 - k, 3))
        })
        let colors: [UIColor] = winnerIsWhite
            ? [UIColor(red: 1, green: 0.97, blue: 0.88, alpha: 1), UIColor(red: 1, green: 0.84, blue: 0.31, alpha: 1)]
            : [UIColor(red: 0.7, green: 0.53, blue: 1, alpha: 1), UIColor(red: 1, green: 0.32, blue: 0.32, alpha: 1)]
        for i in 0..<4 {
            piecesNode.runAction(.sequence([
                .wait(duration: 0.26 * Double(i)),
                .run { [weak self] _ in
                    guard let self else { return }
                    let pos = SCNVector3(Float.random(in: -2.8...2.8), 1.2, Float.random(in: -2.8...2.8))
                    self.spawnBurst(at: pos, color: colors[i % colors.count], rate: 500)
                }
            ]))
        }
    }

    /// Киноплан хода: камера следует за фигурой, чуть облетает по дуге, опускается и приближается,
    /// затем плавно возвращается на пользовательский ракурс (порт кинокамеры из веба).
    private func runCinematicCamera(following mover: PieceHolder, duration: TimeInterval, dirX: Float, dirZ: Float) {
        let total = duration + 0.9
        let side: Float = dirX >= 0 ? 1 : -1
        let action = SCNAction.customAction(duration: total) { [weak self, weak mover] _, t in
            guard let self, let mover else { return }
            let k = Float(min(1, Double(t) / total))
            let env = sin(Float.pi * k)               // 0 → 1 → 0
            let smooth = env * env * (3 - 2 * env)
            // Камера скользит за фигурой, облетает по дуге, приседает к доске и наезжает; после хода возвращается к зуму, который выбрал пользователь
            self.cameraOrbit.position = SCNVector3(mover.position.x * 0.85 * smooth, 0, mover.position.z * 0.85 * smooth)
            self.cineAzimuth = 0.95 * side * (k - 0.5) * 2 * smooth
            self.cineElevation = -0.42 * smooth
            self.cineDistance = -0.38 * smooth
            self.applyCameraTransform()
        }
        cameraOrbit.removeAction(forKey: "cine")
        cameraOrbit.runAction(action, forKey: "cine") { [weak self] in
            guard let self else { return }
            self.cameraOrbit.position = SCNVector3Zero
            self.cineAzimuth = 0; self.cineElevation = 0; self.cineDistance = 0
            self.applyCameraTransform()
        }
    }

    /// Удар: короткая дрожь камеры, вспышка света и расходящееся кольцо-ударная волна.
    private func impactFlair(at pos: SCNVector3, cinematic: Bool) {
        let shake = SCNAction.customAction(duration: 0.4) { [weak self] _, t in
            guard let self else { return }
            self.shakeAmp = (cinematic ? 0.16 : 0.07) * pow(1 - Float(t) / 0.4, 2)
            self.applyCameraTransform()
        }
        cameraNode.runAction(shake) { [weak self] in self?.shakeAmp = 0; self?.applyCameraTransform() }

        flashNode.removeAllActions()
        flashNode.position = SCNVector3(pos.x, pos.y + 1.0, pos.z)
        // Вспышка гаснет и по завершении действия, и отдельным таймером: иногда завершение не приходило,
        // свет оставался на 4000 и засвечивал доску до конца партии (замечено на «Магах», 01.12.2026)
        flashNode.runAction(.customAction(duration: 0.35) { [weak self] n, t in
            self?.flashNode.light?.intensity = t >= 0.35 ? 0 : 4000 * pow(1 - t / 0.35, 2)
        }) { [weak self] in self?.flashNode.light?.intensity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, !self.flashNode.hasActions else { return }
            self.flashNode.light?.intensity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.flashNode.light?.intensity = 0 }

        let ring = makeRingNode()
        ring.position = SCNVector3(pos.x, 0.09, pos.z)
        piecesNode.addChildNode(ring)
        ring.runAction(.sequence([
            .group([.scale(to: cinematic ? 9 : 6, duration: 0.55), .fadeOut(duration: 0.55)]),
            .removeFromParentNode()
        ]))
    }

    private static let ringMaterial: SCNMaterial = {
        let mat = SCNMaterial()
        mat.diffuse.contents = UIColor.white
        mat.emission.contents = UIColor(red: 1, green: 0.8, blue: 0.4, alpha: 1)
        mat.blendMode = .add
        mat.writesToDepthBuffer = false
        return mat
    }()
    private static let ringGeometry: SCNTorus = {
        let g = SCNTorus(ringRadius: 0.12, pipeRadius: 0.025)
        g.materials = [ChessScene.ringMaterial]
        return g
    }()
    private func makeRingNode() -> SCNNode { SCNNode(geometry: ChessScene.ringGeometry) }

    private static let shardMaterial: SCNMaterial = {
        let m = SCNMaterial()
        m.diffuse.contents = UIColor(red: 0.85, green: 0.78, blue: 0.62, alpha: 1)
        return m
    }()
    private static let shardGeometry: SCNBox = {
        let g = SCNBox(width: 0.07, height: 0.05, length: 0.09, chamferRadius: 0.01)
        g.materials = [ChessScene.shardMaterial]
        return g
    }()

    /// Прогрев эффектов: первый показ частиц, свечения и осколков компилирует шейдеры
    /// и даёт подвисание на первом же взятии. Прогоняем их один раз невидимо при старте.
    func warmUpEffects() {
        let ring = makeRingNode()
        ring.position = SCNVector3(0, 0.09, 0)
        ring.scale = SCNVector3(0.01, 0.01, 0.01)
        ring.opacity = 0.99
        let shard = SCNNode(geometry: ChessScene.shardGeometry)
        shard.position = SCNVector3(0, 0.1, 0)
        shard.scale = SCNVector3(0.01, 0.01, 0.01)
        piecesNode.addChildNode(ring)
        piecesNode.addChildNode(shard)
        let cleanup = SCNAction.sequence([.wait(duration: 0.6), .removeFromParentNode()])
        ring.runAction(cleanup)
        shard.runAction(cleanup)
        spawnBurst(at: SCNVector3(0, 0.3, 0), color: UIColor(white: 1, alpha: 0.01), rate: 60)
        flashNode.light?.intensity = 1
        flashNode.runAction(.sequence([.wait(duration: 0.3), .run { [weak self] _ in self?.flashNode.light?.intensity = 0 }]))
    }

    private static func stoneMaterial(_ light: Bool) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = light ? UIColor(red: 0.91, green: 0.88, blue: 0.82, alpha: 1) : UIColor(red: 0.3, green: 0.28, blue: 0.27, alpha: 1)
        m.roughness.contents = 0.9
        m.lightingModel = .physicallyBased
        return m
    }
    private static let stoneLight = stoneMaterial(true)
    private static let stoneDark = stoneMaterial(false)

    /// Фигура «Магов» разлетается: крупные и мелкие каменные обломки, облако каменной пыли.
    private func shatterStone(at pos: SCNVector3, light: Bool, dirX: Float, dirZ: Float) {
        let dust = light ? UIColor(red: 0.85, green: 0.82, blue: 0.77, alpha: 1) : UIColor(red: 0.42, green: 0.4, blue: 0.38, alpha: 1)
        spawnDust(at: SCNVector3(pos.x, pos.y + 0.2, pos.z), color: dust, count: 18, size: 0.32, speed: 0.9, life: 1.4)
        let mat = light ? Self.stoneLight : Self.stoneDark
        for i in 0..<24 {
            let big = i < 7
            let s = CGFloat(big ? Float.random(in: 0.09...0.14) : Float.random(in: 0.04...0.08))
            let geo = SCNBox(width: s, height: s * CGFloat(Float.random(in: 0.6...1)), length: s * CGFloat(Float.random(in: 0.7...1.2)), chamferRadius: s * 0.15)
            geo.materials = [mat]
            let chunk = SCNNode(geometry: geo)
            let p0 = SCNVector3(pos.x + Float.random(in: -0.15...0.15), pos.y + Float.random(in: 0.08...0.8), pos.z + Float.random(in: -0.15...0.15))
            chunk.position = p0
            piecesNode.addChildNode(chunk)
            let a = Float.random(in: 0...(2 * .pi)), sp = Float.random(in: 0.6...2.4)
            let vx = cos(a) * sp + dirX * 1.6, vz = sin(a) * sp + dirZ * 1.6, vy = Float.random(in: 1.0...3.4)
            let spin = SCNVector3(Float.random(in: -9...9), Float.random(in: -9...9), Float.random(in: -9...9))
            let floorY = pieceY + Float(s) * 0.4
            let fly = SCNAction.customAction(duration: 1.1) { node, time in
                let t = Float(time)
                var y = p0.y + vy * t - 4.9 * t * t
                var x = p0.x + vx * t, z = p0.z + vz * t
                if y < floorY {   // упал на доску — лежит, чуть прокатившись
                    let tf = (vy + (vy * vy + 19.6 * (p0.y - floorY)).squareRoot()) / 9.8
                    let slide = min(t, tf) + (t - min(t, tf)) * 0.25
                    x = p0.x + vx * slide; z = p0.z + vz * slide; y = floorY
                } else {
                    node.eulerAngles = SCNVector3(spin.x * t, spin.y * t, spin.z * t)
                }
                node.position = SCNVector3(x, y, z)
            }
            chunk.runAction(.sequence([fly, .wait(duration: 0.6), .fadeOut(duration: 0.5), .removeFromParentNode()]))
        }
    }

    /// Мягкое круглое пятно для частиц пыли (без картинки SceneKit рисует квадраты).
    private static let softDot: UIImage = {
        let n: CGFloat = 64
        return UIGraphicsImageRenderer(size: CGSize(width: n, height: n)).image { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.5).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: n / 2, y: n / 2), startRadius: 0,
                                             endCenter: CGPoint(x: n / 2, y: n / 2), endRadius: n / 2, options: [])
        }
    }()

    /// Пыль: мягкие серые клубы без свечения (burst с обычным смешиванием в вебе).
    private func spawnDust(at pos: SCNVector3, color: UIColor, count: Int, size: CGFloat, speed: CGFloat = 0.3, life: CGFloat = 0.9) {
        let ps = SCNParticleSystem()
        ps.birthRate = CGFloat(count) / 0.05
        ps.emissionDuration = 0.05
        ps.loops = false
        ps.particleLifeSpan = life
        ps.particleLifeSpanVariation = life * 0.3
        ps.particleVelocity = speed
        ps.particleVelocityVariation = speed * 0.6
        ps.spreadingAngle = 80
        ps.emittingDirection = SCNVector3(0, 1, 0)
        ps.emitterShape = SCNSphere(radius: 0.08)
        ps.particleSize = size
        ps.particleSizeVariation = size * 0.4
        ps.particleImage = Self.softDot
        ps.particleColor = color.withAlphaComponent(0.35)
        ps.blendMode = .alpha
        ps.acceleration = SCNVector3(0, 0.15, 0)
        ps.particleAngularVelocity = 30
        let grow = SCNParticlePropertyController(animation: {
            let a = CAKeyframeAnimation(); a.values = [0.7, 1.3, 1.7]; a.keyTimes = [0, 0.5, 1]; return a
        }())
        let fade = SCNParticlePropertyController(animation: {
            let a = CAKeyframeAnimation(); a.values = [0.0, 1.0, 0.0]; a.keyTimes = [0, 0.15, 1]; return a
        }())
        ps.propertyControllers = [.size: grow, .opacity: fade]
        let node = SCNNode()
        node.position = pos
        node.addParticleSystem(ps)
        piecesNode.addChildNode(node)
        node.runAction(.sequence([.wait(duration: Double(life) * 1.4 + 0.2), .removeFromParentNode()]))
    }

    // ---------- Сова (Маги) ----------

    private func scheduleOwl(after delay: Double) {
        scnScene.rootNode.runAction(.sequence([.wait(duration: delay), .run { [weak self] _ in
            DispatchQueue.main.async { self?.flyOwl() }
        }]), forKey: "owl")
    }

    /// Сова пролетает над доской по дуге, взмахи чередуются с планированием; на трети пути ухает.
    private func flyOwl() {
        guard currentTheme == .magic, let owl = Self.owlProvider?(.magic) else { return }
        let next = { [weak self] in self?.scheduleOwl(after: Double.random(in: 16...32)) }
        owl.name = "owlFlight"
        // Тень совы ломала карту теней солнца: после пролёта доска засвечивалась до конца партии
        owl.enumerateHierarchy { n, _ in n.castsShadow = false }
        owl.scale = SCNVector3(0.95, 0.95, 0.95)
        let wingL = owl.childNode(withName: "wingL", recursively: true)
        let wingR = owl.childNode(withName: "wingR", recursively: true)
        scnScene.rootNode.addChildNode(owl)
        let dir: Float = Bool.random() ? 1 : -1
        // Над дальней половиной доски и выше фигур: камера Apple TV ниже и ближе, чем в вебе
        let z0 = Float.random(in: -3.0...0.5), bend = Float.random(in: -1.2...1.2)
        let y0 = Float.random(in: 2.8...3.4), dip = Float.random(in: 0.3...0.6)
        let dur = Double.random(in: 5.5...6.5)
        func at(_ k: Float) -> SIMD3<Float> { SIMD3(dir * (-8 + 16 * k), y0 - sin(.pi * k) * dip, z0 + sin(.pi * k) * bend) }
        var hooted = false
        owl.runAction(.customAction(duration: dur) { [weak self] node, el in
            let raw = Float(Double(el) / dur)
            let p = at(raw)
            var q = at(min(1, raw + 0.01))
            if raw >= 0.99 { q = p + SIMD3(dir, 0, 0) }
            node.simdPosition = p
            let dx = q.x - p.x, dz = q.z - p.z
            let yaw = atan2(dx, dz), pitch = atan2(p.y - q.y, hypot(dx, dz)) * 0.8
            let roll = -dir * cos(.pi * raw) * bend * 0.1
            // Порядок YXZ, как rotation.order в вебе
            node.simdOrientation = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0))
                * simd_quatf(angle: roll, axis: SIMD3(0, 0, 1))
            let time = raw * Float(dur)
            let flap = time.truncatingRemainder(dividingBy: 2.4) < 1.4
            let a = flap ? sin(time * 12) * 0.75 : 0.1 + sin(time * 3) * 0.04
            wingR?.eulerAngles.z = a
            wingL?.eulerAngles.z = -a
            if !hooted, raw > 0.35 {
                hooted = true
                DispatchQueue.main.async { self?.onAmbient?("owl") }
            }
        }) {
            DispatchQueue.main.async { owl.removeFromParentNode(); next() }
        }
    }

    /// Облачко частиц в точке: один короткий всплеск, узел удаляется сам (порт burst() из js/three).
    private func spawnBurst(at pos: SCNVector3, color: UIColor, rate: CGFloat) {
        let ps = SCNParticleSystem()
        ps.birthRate = rate
        ps.emissionDuration = 0.12
        ps.loops = false
        ps.particleLifeSpan = 0.7
        ps.particleVelocity = 2.5
        ps.particleVelocityVariation = 1.5
        ps.spreadingAngle = 180
        ps.emitterShape = SCNSphere(radius: 0.1)
        ps.particleSize = 0.06
        ps.particleColor = color
        ps.particleColorVariation = SCNVector4(0.1, 0.3, 0.1, 0)
        ps.blendMode = .additive
        ps.acceleration = SCNVector3(0, -4, 0)
        ps.isAffectedByGravity = false
        let node = SCNNode()
        node.position = pos
        node.addParticleSystem(ps)
        piecesNode.addChildNode(node)
        node.runAction(.sequence([.wait(duration: 1.3), .removeFromParentNode()]))
    }

    // ---------- Подсветка ----------

    /// Подсветка клеток. `captures` — клетки, где стоит фигура соперника (ход с взятием): красное кольцо вместо зелёной точки.
    /// Курсор пульта Apple TV: рамка по краю клетки и пульсирующая стрелка над ней — видны и поверх фигур.
    func setHighlights(selected: Square?, targets: [Square], lastMove: (from: Square, to: Square)?, check: Square?,
                       cursor: Square? = nil, captures: Set<Square> = []) {
        lastHighlights = (selected, targets, lastMove, check, cursor, captures)
        if webStyle {
            drawWebHighlights(selected: selected, targets: targets, lastMove: lastMove, check: check, cursor: cursor, captures: captures)
            return
        }
        hlPlane?.removeFromParentNode(); hlPlane = nil
        cursorNode?.removeFromParentNode(); cursorNode = nil
        checkRing?.removeFromParentNode(); checkRing = nil
        highlightNode.childNodes.forEach { $0.removeFromParentNode() }
        if let lastMove {
            addMarker(square: lastMove.from, color: UIColor.systemBlue.withAlphaComponent(0.4), height: 0.015)
            addMarker(square: lastMove.to, color: UIColor.systemBlue.withAlphaComponent(0.4), height: 0.015)
        }
        if let selected {
            let m = addMarker(square: selected, color: UIColor(red: 1, green: 0.84, blue: 0.1, alpha: 0.9), height: 0.02)
            m.geometry?.firstMaterial?.emission.contents = UIColor(red: 1, green: 0.7, blue: 0, alpha: 0.6)
        }
        for t in targets {
            if captures.contains(t) {
                addRing(square: t, color: UIColor(red: 1, green: 0.18, blue: 0.2, alpha: 1))
                let m = addMarker(square: t, color: UIColor(red: 1, green: 0.15, blue: 0.2, alpha: 0.5), height: 0.02)
                m.geometry?.firstMaterial?.emission.contents = UIColor(red: 1, green: 0.1, blue: 0.1, alpha: 0.5)
            } else {
                let dot = addMarker(square: t, color: UIColor(red: 0.2, green: 1, blue: 0.4, alpha: 0.95), height: 0.05, isDot: true)
                dot.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.1, green: 0.9, blue: 0.3, alpha: 0.7)
                dot.scale = SCNVector3(1.5, 0.35, 1.5)
            }
        }
        if let check {
            let marker = addMarker(square: check, color: UIColor.systemRed.withAlphaComponent(0.6), height: 0.025)
            // Шах: подсветка короткими ударами, как checkRing в js/three
            if check != lastCheck {
                marker.runAction(SCNAction.repeat(.sequence([.scale(to: 1.3, duration: 0.2), .scale(to: 1, duration: 0.2)]), count: 3))
            }
        }
        if let cursor { addCursor(square: cursor, onCapture: captures.contains(cursor) && targets.contains(cursor)) }
        lastCheck = check
    }

    private var lastHighlights: (selected: Square?, targets: [Square], lastMove: (from: Square, to: Square)?, check: Square?,
                                 cursor: Square?, captures: Set<Square>)?
    private var hlPlane: SCNNode?
    private var cursorNode: SCNNode?
    private var cursorOnCapture = false
    private var checkRing: SCNNode?
    private var liftedSquare: Square?

    /// Подсветка как drawHighlights в вебе: слой-картинка поверх поля (последний ход, выбор, точки ходов,
    /// уголки взятия, радиальное пятно шаха) + пульсирующее кольцо шаха, подъём выбранной фигуры
    /// и курсор пульта, который плавно скользит между клетками.
    private func drawWebHighlights(selected: Square?, targets: [Square], lastMove: (from: Square, to: Square)?, check: Square?,
                                   cursor: Square?, captures: Set<Square>) {
        // Старые маркеры процедурной сцены
        for n in highlightNode.childNodes where n !== hlPlane && n !== cursorNode && n !== checkRing { n.removeFromParentNode() }
        let S: CGFloat = 1024, cs = S / 8
        let pal: (last: UIColor, sel: UIColor, dot: UIColor, cap: UIColor)
        switch currentTheme {
        case .classic: pal = (UIColor(red: 1, green: 214 / 255, blue: 90 / 255, alpha: 0.42), UIColor(red: 120 / 255, green: 200 / 255, blue: 1, alpha: 0.5),
                              UIColor(red: 30 / 255, green: 20 / 255, blue: 10 / 255, alpha: 0.38), UIColor(red: 200 / 255, green: 40 / 255, blue: 40 / 255, alpha: 0.55))
        case .cars: pal = (UIColor(red: 1, green: 225 / 255, blue: 77 / 255, alpha: 0.45), UIColor(red: 80 / 255, green: 220 / 255, blue: 1, alpha: 0.5),
                           UIColor(red: 15 / 255, green: 15 / 255, blue: 20 / 255, alpha: 0.42), UIColor(red: 230 / 255, green: 30 / 255, blue: 30 / 255, alpha: 0.6))
        case .hospital: pal = (UIColor(red: 1, green: 200 / 255, blue: 90 / 255, alpha: 0.45), UIColor(red: 120 / 255, green: 120 / 255, blue: 1, alpha: 0.42),
                               UIColor(red: 20 / 255, green: 80 / 255, blue: 90 / 255, alpha: 0.42), UIColor(red: 230 / 255, green: 50 / 255, blue: 80 / 255, alpha: 0.55))
        case .hockey: pal = (UIColor(red: 1, green: 196 / 255, blue: 40 / 255, alpha: 0.48), UIColor(red: 40 / 255, green: 140 / 255, blue: 1, alpha: 0.45),
                             UIColor(red: 12 / 255, green: 40 / 255, blue: 80 / 255, alpha: 0.45), UIColor(red: 225 / 255, green: 30 / 255, blue: 40 / 255, alpha: 0.62))
        case .magic: pal = (UIColor(red: 1, green: 200 / 255, blue: 90 / 255, alpha: 0.4), UIColor(red: 170 / 255, green: 110 / 255, blue: 1, alpha: 0.5),
                            UIColor(red: 160 / 255, green: 110 / 255, blue: 1, alpha: 0.55), UIColor(red: 230 / 255, green: 50 / 255, blue: 90 / 255, alpha: 0.6))
        }
        // Клетка в картинке: столбец/ряд по мировым x/z (учитывает разворот доски)
        func cell(_ sq: Square) -> CGRect {
            let p = boardPosition(row: sq.row, col: sq.file, y: 0)
            return CGRect(x: CGFloat(p.x + 3.5) * cs, y: CGFloat(p.z + 3.5) * cs, width: cs, height: cs)
        }
        let img = UIGraphicsImageRenderer(size: CGSize(width: S, height: S)).image { ctx in
            let g = ctx.cgContext
            if let lastMove {
                g.setFillColor(pal.last.cgColor)
                g.fill(cell(lastMove.from)); g.fill(cell(lastMove.to))
            }
            if let selected { g.setFillColor(pal.sel.cgColor); g.fill(cell(selected)) }
            if let check {
                let r = cell(check), c = CGPoint(x: r.midX, y: r.midY)
                let colors = [UIColor(red: 1, green: 0.16, blue: 0.16, alpha: 0.95).cgColor, UIColor(red: 1, green: 0.16, blue: 0.16, alpha: 0.45).cgColor,
                              UIColor(red: 1, green: 0.16, blue: 0.16, alpha: 0).cgColor] as CFArray
                let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.6, 1])!
                g.saveGState(); g.clip(to: r)
                g.drawRadialGradient(grad, startCenter: c, startRadius: cs * 0.1, endCenter: c, endRadius: cs * 0.72, options: [])
                g.restoreGState()
            }
            for t in targets {
                let r = cell(t)
                if captures.contains(t) {
                    g.setFillColor(pal.cap.cgColor)
                    let k = cs * 0.3
                    for (cx, cy, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1, 1), (r.minX, r.maxY, 1, -1), (r.maxX, r.maxY, -1, -1)] {
                        g.move(to: CGPoint(x: cx, y: cy)); g.addLine(to: CGPoint(x: cx + dx * k, y: cy)); g.addLine(to: CGPoint(x: cx, y: cy + dy * k))
                        g.closePath(); g.fillPath()
                    }
                } else {
                    g.setFillColor(pal.dot.cgColor)
                    g.fillEllipse(in: CGRect(x: r.midX - cs * 0.15, y: r.midY - cs * 0.15, width: cs * 0.3, height: cs * 0.3))
                }
            }
        }
        if hlPlane == nil {
            let plane = SCNPlane(width: 8, height: 8)
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.writesToDepthBuffer = false
            m.blendMode = .alpha
            plane.materials = [m]
            let n = SCNNode(geometry: plane)
            n.eulerAngles.x = -.pi / 2
            n.position = SCNVector3(0, 0.006, 0)
            n.renderingOrder = 2
            n.castsShadow = false
            highlightNode.addChildNode(n)
            hlPlane = n
        }
        hlPlane?.geometry?.firstMaterial?.diffuse.contents = img

        // Кольцо шаха: пульсирует, как checkRing в вебе
        if let check {
            if checkRing == nil {
                let ring = SCNTube(innerRadius: 0.4, outerRadius: 0.56, height: 0.004)
                ring.radialSegmentCount = 48
                let m = glowMaterial(UIColor(red: 1, green: 0.18, blue: 0.18, alpha: 1))
                m.blendMode = .add
                m.transparency = 0.8
                ring.materials = [m]
                let n = SCNNode(geometry: ring)
                n.renderingOrder = 3
                n.castsShadow = false
                n.runAction(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.45), .scale(to: 0.92, duration: 0.45)])))
                highlightNode.addChildNode(n)
                checkRing = n
            }
            checkRing?.position = boardPosition(row: check.row, col: check.file, y: 0.012)
        } else {
            checkRing?.removeFromParentNode(); checkRing = nil
        }

        // Подъём выбранной фигуры (syncSelection: 0.14 с «отскоком», опускание — плавно)
        if liftedSquare != selected {
            if let old = liftedSquare, let h = pieceNode(at: old) {
                h.tilt.runAction(Self.liftAction(from: h.tilt.position.y, to: 0, back: false), forKey: "lift")
            }
            if let sel = selected, let h = pieceNode(at: sel) {
                h.tilt.runAction(Self.liftAction(from: h.tilt.position.y, to: 0.14, back: true), forKey: "lift")
            }
            liftedSquare = selected
        }

        // Курсор пульта: рамка-подсветка клетки и стрелка над ней; при смене клетки — скольжение
        if let cursor {
            let onCap = captures.contains(cursor) && targets.contains(cursor)
            if cursorNode == nil || cursorOnCapture != onCap {
                let pos = cursorNode?.position
                cursorNode?.removeFromParentNode()
                let n = makeCursorNode(onCapture: onCap)
                n.position = pos ?? boardPosition(row: cursor.row, col: cursor.file, y: 0)
                highlightNode.addChildNode(n)
                cursorNode = n
                cursorOnCapture = onCap
                n.opacity = 0
                n.runAction(.fadeIn(duration: 0.2))
            }
            let to = boardPosition(row: cursor.row, col: cursor.file, y: 0)
            let move = SCNAction.move(to: to, duration: 0.14)
            move.timingMode = .easeOut
            cursorNode?.runAction(move, forKey: "glide")
        } else if let n = cursorNode {
            cursorNode = nil
            n.runAction(.sequence([.fadeOut(duration: 0.15), .removeFromParentNode()]))
        }
    }

    private func pieceNode(at sq: Square) -> PieceHolder? {
        piecesNode.childNode(withName: "piece_\(sq.row)_\(sq.file)", recursively: false) as? PieceHolder
    }

    private static func liftAction(from: Float, to: Float, back: Bool) -> SCNAction {
        .customAction(duration: 0.18) { node, t in
            let x = Float(min(1, Double(t) / 0.18))
            let e: Float
            if back { let c1: Float = 1.70158, c3 = c1 + 1; e = 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2) }
            else { e = 1 - pow(1 - x, 3) }
            node.position.y = from + (to - from) * e
        }
    }

    /// Курсор: светящаяся рамка по краю клетки (пульсирует) и «капля»-стрелка над клеткой.
    private func makeCursorNode(onCapture: Bool) -> SCNNode {
        let color = onCapture ? UIColor(red: 1, green: 0.3, blue: 0.3, alpha: 1) : UIColor(red: 0.2, green: 0.95, blue: 1, alpha: 1)
        let root = SCNNode()
        let frame = SCNNode()
        let mat = glowMaterial(color)
        let t: CGFloat = 0.08, half = tileSize / 2 - 0.04, len = tileSize - 0.08 + t
        for (dx, dz, horizontal) in [(0.0, -1.0, true), (0.0, 1.0, true), (-1.0, 0.0, false), (1.0, 0.0, false)] {
            let box = SCNBox(width: horizontal ? len : t, height: 0.03, length: horizontal ? t : len, chamferRadius: 0)
            box.materials = [mat]
            let n = SCNNode(geometry: box)
            n.position = SCNVector3(Float(dx * Double(half)), 0.02, Float(dz * Double(half)))
            n.renderingOrder = 100
            n.castsShadow = false
            frame.addChildNode(n)
        }
        frame.runAction(.repeatForever(.sequence([.scale(to: 1.05, duration: 0.45), .scale(to: 0.97, duration: 0.45)])))
        root.addChildNode(frame)
        let cone = SCNCone(topRadius: 0.15, bottomRadius: 0, height: 0.42)
        cone.materials = [glowMaterial(color)]
        let arrow = SCNNode(geometry: cone)
        arrow.eulerAngles.x = .pi
        arrow.position = SCNVector3(0, 2.3, 0)
        arrow.renderingOrder = 200
        arrow.castsShadow = false
        let bob = SCNAction.sequence([.moveBy(x: 0, y: 0.22, z: 0, duration: 0.5), .moveBy(x: 0, y: -0.22, z: 0, duration: 0.5)])
        bob.timingMode = .easeInEaseOut
        arrow.runAction(.repeatForever(bob))
        root.addChildNode(arrow)
        return root
    }

    private func glowMaterial(_ color: UIColor) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.diffuse.contents = color
        mat.emission.contents = color
        mat.lightingModel = .constant
        mat.readsFromDepthBuffer = false
        mat.writesToDepthBuffer = false
        return mat
    }

    /// Рамка по краю клетки.
    private func addFrame(square: Square, color: UIColor, thickness: CGFloat, inset: CGFloat, y: Float) -> SCNNode {
        let node = SCNNode()
        let half = tileSize / 2 - inset
        let len = tileSize - 2 * inset + thickness
        let mat = glowMaterial(color)
        for (dx, dz, horizontal) in [(0.0, -1.0, true), (0.0, 1.0, true), (-1.0, 0.0, false), (1.0, 0.0, false)] {
            let box = SCNBox(width: horizontal ? len : thickness, height: 0.05, length: horizontal ? thickness : len, chamferRadius: 0)
            box.materials = [mat]
            let n = SCNNode(geometry: box)
            n.position = SCNVector3(Float(dx * Double(half)), 0, Float(dz * Double(half)))
            n.renderingOrder = 100
            node.addChildNode(n)
        }
        node.position = boardPosition(row: square.row, col: square.file, y: y)
        highlightNode.addChildNode(node)
        return node
    }

    private func addRing(square: Square, color: UIColor) {
        let ring = SCNTorus(ringRadius: 0.36, pipeRadius: 0.055)
        ring.materials = [glowMaterial(color)]
        let n = SCNNode(geometry: ring)
        n.position = boardPosition(row: square.row, col: square.file, y: 0.09)
        n.renderingOrder = 100
        n.runAction(.repeatForever(.sequence([.scale(to: 1.18, duration: 0.5), .scale(to: 1.0, duration: 0.5)])))
        highlightNode.addChildNode(n)
    }

    private func addCursor(square: Square, onCapture: Bool) {
        let color = onCapture ? UIColor(red: 1, green: 0.3, blue: 0.3, alpha: 1) : UIColor(red: 0.2, green: 0.95, blue: 1, alpha: 1)
        let frame = addFrame(square: square, color: color, thickness: 0.1, inset: 0.03, y: 0.1)
        frame.runAction(.repeatForever(.sequence([.scale(to: 1.05, duration: 0.45), .scale(to: 0.97, duration: 0.45)])))
        // Стрелка над клеткой, выше любой фигуры
        let cone = SCNCone(topRadius: 0.17, bottomRadius: 0, height: 0.5)
        cone.materials = [glowMaterial(color)]
        let arrow = SCNNode(geometry: cone)
        arrow.eulerAngles.x = .pi   // остриём вниз, на клетку
        arrow.position = boardPosition(row: square.row, col: square.file, y: 2.7)
        arrow.renderingOrder = 200
        arrow.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.25, z: 0, duration: 0.5), .moveBy(x: 0, y: -0.25, z: 0, duration: 0.5)])))
        highlightNode.addChildNode(arrow)
    }

    @discardableResult
    private func addMarker(square: Square, color: UIColor, height: Float, isDot: Bool = false) -> SCNNode {
        let geometry: SCNGeometry
        if isDot {
            geometry = SCNSphere(radius: 0.18)
        } else {
            geometry = SCNBox(width: tileSize * 0.92, height: 0.02, length: tileSize * 0.92, chamferRadius: 0.05)
        }
        let mat = SCNMaterial()
        mat.diffuse.contents = color
        mat.transparency = 0.9
        geometry.materials = [mat]
        let node = SCNNode(geometry: geometry)
        node.position = boardPosition(row: square.row, col: square.file, y: height)
        highlightNode.addChildNode(node)
        return node
    }

    /// Перевод точки на экране (в системе SCNView) в клетку доски — для жестов выбора/хода.
    func square(forHitResult result: SCNHitTestResult) -> Square? {
        // Ищем по имени узла клетки/фигуры "tile_r_c" или "piece_r_c".
        var node: SCNNode? = result.node
        while let n = node {
            if let name = n.name, name.hasPrefix("tile_") || name.hasPrefix("piece_") {
                let parts = name.split(separator: "_")
                guard parts.count == 3, let r = Int(parts[1]), let c = Int(parts[2]) else { return nil }
                var row = r, col = c
                if orientation == .black { row = 7 - r; col = 7 - c }
                return Square(index0x88: row * 16 + col)
            }
            node = n.parent
        }
        return nil
    }
}

/// Узел фигуры: тип и цвет, базовый поворот (лицом к сопернику) и вложенный узел наклона и приплюска.
final class PieceHolder: SCNNode {
    let kind: PieceKind
    let color: PieceColor
    let tilt = SCNNode()
    var restYaw: Float = 0
    /// Высота модели из веб-выгрузки (userData.height) — для значка над головой.
    var modelHeight: Float?

    init(kind: PieceKind, color: PieceColor) {
        self.kind = kind
        self.color = color
        super.init()
        addChildNode(tilt)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) не используется")
    }
}

/// Общий тайминг хода для сцены и озвучки: звук удара совпадает с контактом фигур.
enum MotionTiming {
    /// Доля длительности хода, на которой фигура касается клетки противника.
    static let impactFraction = 0.8

    static func duration(from: Square, to: Square, cinematic: Bool) -> Double {
        let dr = Double(to.row - from.row), df = Double(to.file - from.file)
        let dist = (dr * dr + df * df).squareRoot()
        let base = min(0.75, 0.3 + dist * 0.07)
        return cinematic ? base * 1.35 : base
    }
}

/// Флаг, общий для замыканий анимации (обработано ли взятие).
final class FlagBox {
    var on = false
}

/// Процедурные фигуры Стаунтона: пешка/ладья/конь/слон/ферзь/король из SCNCylinder/SCNSphere/SCNCone.
/// Для тем cars/hospital/hockey — заглушка: те же силуэты, перекрашенные в акцентный цвет темы.
enum PieceFactory {
    static func makeNode(piece: Piece, theme: ThemeKey) -> SCNNode {
        if theme == .cars {
            return CarsModels.make(kind: piece.kind, color: piece.color)
        }
        if theme == .hockey {
            return HockeyModels.make(kind: piece.kind, color: piece.color)
        }
        if theme == .hospital {
            return HospitalModels.make(kind: piece.kind, color: piece.color)
        }
        let node = SCNNode()
        let spec = ThemeLibrary.spec(for: theme)
        let baseColor: UIColor = piece.color == .white ? UIColor(white: 0.96, alpha: 1) : UIColor(white: 0.12, alpha: 1)
        let accent = UIColor(hex: spec.accentColorHex) ?? baseColor
        let color = theme == .classic ? baseColor : blend(baseColor, accent, ratio: 0.55)

        let mat = SCNMaterial()
        mat.diffuse.contents = color
        mat.metalness.contents = theme == .classic ? 0.05 : 0.3
        mat.roughness.contents = 0.35
        mat.specular.contents = UIColor.white

        func addPart(_ geometry: SCNGeometry, y: Float) {
            geometry.materials = [mat]
            let n = SCNNode(geometry: geometry)
            n.position = SCNVector3(0, y, 0)
            node.addChildNode(n)
        }

        switch piece.kind {
        case .pawn:
            addPart(SCNSphere(radius: 0.14), y: 0.34)
            addPart(SCNCone(topRadius: 0.1, bottomRadius: 0.2, height: 0.22), y: 0.17)
            addPart(SCNCylinder(radius: 0.22, height: 0.06), y: 0.03)
        case .rook:
            addPart(SCNCylinder(radius: 0.2, height: 0.42), y: 0.24)
            addPart(SCNCylinder(radius: 0.24, height: 0.08), y: 0.49)
            addPart(SCNCylinder(radius: 0.26, height: 0.06), y: 0.03)
        case .knight:
            addPart(SCNCylinder(radius: 0.18, height: 0.3), y: 0.18)
            let head = SCNCone(topRadius: 0.04, bottomRadius: 0.16, height: 0.32)
            addPart(head, y: 0.46)
            // Морда коня: конус в сторону −x (как в js/three/classic.js), чтобы у фигуры было «перед»
            let snout = SCNNode(geometry: SCNCone(topRadius: 0.02, bottomRadius: 0.07, height: 0.14))
            snout.geometry?.materials = [mat]
            snout.eulerAngles.z = Float.pi / 2
            snout.position = SCNVector3(-0.16, 0.44, 0)
            node.addChildNode(snout)
            addPart(SCNCylinder(radius: 0.24, height: 0.06), y: 0.03)
        case .bishop:
            addPart(SCNCylinder(radius: 0.17, height: 0.38), y: 0.22)
            addPart(SCNCone(topRadius: 0.02, bottomRadius: 0.13, height: 0.3), y: 0.56)
            addPart(SCNSphere(radius: 0.05), y: 0.74)
            addPart(SCNCylinder(radius: 0.24, height: 0.06), y: 0.03)
        case .queen:
            addPart(SCNCylinder(radius: 0.19, height: 0.5), y: 0.28)
            addPart(SCNSphere(radius: 0.17), y: 0.6)
            addPart(SCNCone(topRadius: 0.03, bottomRadius: 0.1, height: 0.18), y: 0.78)
            addPart(SCNCylinder(radius: 0.26, height: 0.06), y: 0.03)
        case .king:
            addPart(SCNCylinder(radius: 0.2, height: 0.56), y: 0.3)
            addPart(SCNSphere(radius: 0.16), y: 0.63)
            addPart(SCNBox(width: 0.06, height: 0.22, length: 0.06, chamferRadius: 0.01), y: 0.83)
            addPart(SCNBox(width: 0.18, height: 0.06, length: 0.06, chamferRadius: 0.01), y: 0.83)
            addPart(SCNCylinder(radius: 0.26, height: 0.06), y: 0.03)
        case .none:
            break
        }
        return node
    }

    private static func blend(_ a: UIColor, _ b: UIColor, ratio: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: ar * (1 - ratio) + br * ratio,
                        green: ag * (1 - ratio) + bg * ratio,
                        blue: ab * (1 - ratio) + bb * ratio,
                        alpha: 1)
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    convenience init?(hex: String) {
        var s = hex
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        let r = CGFloat((v >> 16) & 0xFF) / 255
        let g = CGFloat((v >> 8) & 0xFF) / 255
        let b = CGFloat(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}
