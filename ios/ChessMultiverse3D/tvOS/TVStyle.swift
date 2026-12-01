import SwiftUI
import SceneKit
import CoreText
import UIKit

// Оформление Apple TV — перенос css/styles.css веб-версии: палитры вселенных (CSS-переменные),
// шрифты (Unbounded, Nunito, Playfair Display, Russo One, Comfortaa, Oswald — OFL, tvOS/Resources/fonts),
// фоны (снимки .bg-* из tools/tv_backdrops.sh + анимированные слои), кнопки и окна с теми же анимациями.

// MARK: - Палитра

enum TVStyle {
    struct Palette {
        let accent: Color, accent2: Color, accent3: Color, ink: Color
        let name: Color              // цвет названия вселенной на карточке
        let panel: Color, panelStrong: Color, border: Color
        let text: Color, textDim: Color, textFaint: Color
        let glow: Color
        /// Градиент .btn-primary: в меню — сиреневый с розовым, в партии — акценты вселенной
        let primary: [Color]
        let primaryInk: Color
    }

    static func palette(_ key: ThemeKey?) -> Palette {
        switch key {
        case .classic?:
            return Palette(accent: Color(hex: 0xE3B85C), accent2: Color(hex: 0xC8743E), accent3: Color(hex: 0xF5DEB0), ink: Color(hex: 0x2A1708),
                           name: Color(hex: 0xF7DFA6), panel: Color(rgba: 38, 24, 14, 0.74), panelStrong: Color(rgba: 46, 29, 17, 0.92),
                           border: Color(rgba: 232, 200, 120, 0.18), text: Color(hex: 0xF5F3FF), textDim: Color(hex: 0xE2CFAE), textFaint: Color(hex: 0xA88D68),
                           glow: Color(rgba: 227, 184, 92, 0.45), primary: [Color(hex: 0xE3B85C), Color(hex: 0xC8743E)], primaryInk: Color(hex: 0x2A1708))
        case .cars?:
            return Palette(accent: Color(hex: 0xEF3B36), accent2: Color(hex: 0xFFCC21), accent3: Color(hex: 0xFF8A3D), ink: Color(hex: 0x2A0707),
                           name: Color(hex: 0xFFE14D), panel: Color(rgba: 38, 16, 28, 0.72), panelStrong: Color(rgba: 44, 18, 32, 0.92),
                           border: Color(rgba: 255, 196, 80, 0.2), text: Color(hex: 0xF5F3FF), textDim: Color(hex: 0xFFD9C2), textFaint: Color(hex: 0xC99A86),
                           glow: Color(rgba: 255, 204, 33, 0.45), primary: [Color(hex: 0xEF3B36), Color(hex: 0xFFCC21)], primaryInk: Color(hex: 0x2A0707))
        case .hospital?:
            return Palette(accent: Color(hex: 0x2DD4BF), accent2: Color(hex: 0xFB7185), accent3: Color(hex: 0xA78BFA), ink: Color(hex: 0x042A27),
                           name: Color(hex: 0xB6FFF4), panel: Color(rgba: 8, 40, 46, 0.72), panelStrong: Color(rgba: 10, 46, 52, 0.92),
                           border: Color(rgba: 94, 234, 212, 0.2), text: Color(hex: 0xF5F3FF), textDim: Color(hex: 0xC3F1EA), textFaint: Color(hex: 0x7FB8B0),
                           glow: Color(rgba: 45, 212, 191, 0.45), primary: [Color(hex: 0x2DD4BF), Color(hex: 0xFB7185)], primaryInk: Color(hex: 0x042A27))
        case .hockey?:
            return Palette(accent: Color(hex: 0x3AA8FF), accent2: Color(hex: 0xE0262F), accent3: Color(hex: 0xFFD23F), ink: Color(hex: 0x04203D),
                           name: .white, panel: Color(rgba: 7, 20, 42, 0.74), panelStrong: Color(rgba: 9, 26, 54, 0.93),
                           border: Color(rgba: 150, 205, 255, 0.2), text: Color(hex: 0xF5F3FF), textDim: Color(hex: 0xCFE6FF), textFaint: Color(hex: 0x8FB0D6),
                           glow: Color(rgba: 58, 168, 255, 0.45), primary: [Color(hex: 0x3AA8FF), Color(hex: 0xE0262F)], primaryInk: Color(hex: 0x04203D))
        case .magic?:
            return Palette(accent: Color(hex: 0xE8B955), accent2: Color(hex: 0xA465FF), accent3: Color(hex: 0x7EF3FF), ink: Color(hex: 0x2A1806),
                           name: Color(hex: 0xF3D48A), panel: Color(rgba: 24, 14, 36, 0.74), panelStrong: Color(rgba: 30, 18, 44, 0.93),
                           border: Color(rgba: 232, 190, 100, 0.24), text: Color(hex: 0xF5F3FF), textDim: Color(hex: 0xECDCC0), textFaint: Color(hex: 0xA8937A),
                           glow: Color(rgba: 232, 185, 85, 0.45), primary: [Color(hex: 0xE8B955), Color(hex: 0xA465FF)], primaryInk: Color(hex: 0x2A1806))
        case nil:
            return Palette(accent: Color(hex: 0xA78BFA), accent2: Color(hex: 0xF472B6), accent3: Color(hex: 0x38BDF8), ink: Color(hex: 0x1B1030),
                           name: .white, panel: Color(rgba: 24, 20, 48, 0.72), panelStrong: Color(rgba: 30, 25, 58, 0.9),
                           border: Color(rgba: 255, 255, 255, 0.1), text: Color(hex: 0xF5F3FF), textDim: Color(hex: 0xC4BFE3), textFaint: Color(hex: 0x8F89B8),
                           glow: Color(rgba: 167, 139, 250, 0.45), primary: [Color(hex: 0xC4B5FD), Color(hex: 0xF9A8D4)], primaryInk: Color(hex: 0x1B1030))
        }
    }

    /// Плавные кривые веба: --ease-pop (cubic-bezier(0.34, 1.56, 0.64, 1)) и мягкий выход.
    static let pop = Animation.timingCurve(0.34, 1.56, 0.64, 1, duration: 0.45)
    static let popFast = Animation.timingCurve(0.34, 1.56, 0.64, 1, duration: 0.3)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    init(rgba r: Double, _ g: Double, _ b: Double, _ a: Double) {
        self.init(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }
}

// UIColor(hex: UInt32) — в Scene3D/ChessScene.swift (нужен и iOS-цели).

// MARK: - Шрифты

/// Шрифты веб-версии. Вариативные TTF регистрируются при запуске; толщина — осью wght, как font-weight в CSS.
enum TVFont {
    private static var names: [String: String] = [:]   // файл → PostScript-имя

    static func register() {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "fonts") ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let d = descs.first,
               let ps = CTFontDescriptorCopyAttribute(d, kCTFontNameAttribute) as? String {
                names[url.deletingPathExtension().lastPathComponent] = ps
            }
        }
    }

    private static func make(_ file: String, _ size: CGFloat, _ weight: CGFloat?) -> Font {
        guard let ps = names[file] else { return .system(size: size, weight: .heavy) }
        var attrs: [UIFontDescriptor.AttributeName: Any] = [.name: ps]
        if let weight { attrs[UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)] = [0x77676874: weight] }
        return Font(UIFont(descriptor: UIFontDescriptor(fontAttributes: attrs), size: size))
    }

    /// Nunito — шрифт интерфейса (в вебе body: 700, кнопки 900).
    static func ui(_ size: CGFloat, _ weight: CGFloat = 700) -> Font { make("Nunito", size, weight) }
    /// Unbounded — логотип и заголовки меню.
    static func logo(_ size: CGFloat, _ weight: CGFloat = 900) -> Font { make("Unbounded", size, weight) }
    /// --font-display вселенной: Playfair Display / Russo One / Comfortaa / Oswald; в меню — Unbounded.
    static func display(_ key: ThemeKey?, _ size: CGFloat, _ weight: CGFloat = 900) -> Font {
        switch key {
        case .classic?: return make("PlayfairDisplay", size, weight)
        case .cars?: return make("RussoOne", size, nil)
        case .hospital?: return make("Comfortaa", size, min(weight, 700))
        case .hockey?: return make("Oswald", size, min(weight, 700))
        // Cinzel без кириллицы — по-русски, как и в браузере, Playfair Display
        case .magic?: return Lang.isEn ? make("Cinzel", size, min(weight, 900)) : make("PlayfairDisplay", size, weight)
        case nil: return make("Unbounded", size, weight)
        }
    }
}

// MARK: - Фоны вселенных

enum TVBackdropKind: Hashable { case menu, theme(ThemeKey) }

/// Фон экрана: снимок CSS-фона веб-версии и поверх — его анимированные слои (звёзды, лампы, вспышки).
struct TVBackdrop: View {
    let kind: TVBackdropKind

    var body: some View {
        // Картинка во весь экран, не раздвигая раскладку (scaledToFill внутри overlay + clipped)
        Color(hex: 0x0D0B1D).overlay {
            if let img = Self.image(kind) { Image(uiImage: img).resizable().scaledToFill() }
        }
        .clipped()
        .overlay {
            switch kind {
            case .menu: TVStarLayers()
            case .theme(.hospital): TVLamps()
            case .theme(.hockey): TVFlashes()
            case .theme(.magic): TVCandles()
            default: EmptyView()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private static var cache: [TVBackdropKind: UIImage] = [:]
    static func image(_ kind: TVBackdropKind) -> UIImage? {
        if let c = cache[kind] { return c }
        let name: String
        switch kind {
        case .menu: name = "bg-menu"
        case .theme(let k): name = "bg-" + k.rawValue
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "backdrops")
                ?? Bundle.main.url(forResource: name, withExtension: "jpg"),
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[kind] = img
        return img
    }

    /// Фон для SceneKit (камера рисует его за доской) — тот же снимок.
    static func sceneBackground(_ key: ThemeKey) -> UIImage? { image(.theme(key)) }
}

/// Звёзды меню (.stars в CSS): два слоя медленно дрейфуют по диагонали (120 и 200 с на период).
private struct TVStarLayers: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                Self.draw(&ctx, size, tile: CGSize(width: 300, height: 240), phase: (t / 120).truncatingRemainder(dividingBy: 1), opacity: 0.7, reverse: false)
                Self.draw(&ctx, size, tile: CGSize(width: 420, height: 330), phase: (t / 200).truncatingRemainder(dividingBy: 1), opacity: 0.45, reverse: true)
            }
        }
    }

    private static let dots: [(CGFloat, CGFloat, CGFloat, UInt32)] = [(20, 30, 1.5, 0xFFFFFF), (120, 80, 1, 0xFFFFFF), (200, 160, 1.2, 0xE9D5FF),
                                                                     (60, 200, 1, 0xFFFFFF), (260, 40, 1.6, 0xBAE6FD)]

    private static func draw(_ ctx: inout GraphicsContext, _ size: CGSize, tile: CGSize, phase: Double, opacity: Double, reverse: Bool) {
        let k = tile.width / 300
        let off = CGFloat(reverse ? -phase : phase)
        let ox = (off * tile.width).truncatingRemainder(dividingBy: tile.width)
        let oy = (off * tile.height).truncatingRemainder(dividingBy: tile.height)
        var y = -tile.height + oy
        while y < size.height + tile.height {
            var x = -tile.width + ox
            while x < size.width + tile.width {
                for d in dots {
                    let r = d.2 * 1.6
                    ctx.fill(Path(ellipseIn: CGRect(x: x + d.0 * k - r, y: y + d.1 * k - r, width: r * 2, height: r * 2)),
                             with: .color(Color(hex: d.3).opacity(opacity)))
                }
                x += tile.width
            }
            y += tile.height
        }
    }
}

/// Ветклиника: две лампы под потолком изредка мигают (@keyframes flicker, 7 с).
private struct TVLamps: View {
    var body: some View {
        GeometryReader { geo in
            let d = max(geo.size.width, geo.size.height) * 0.38
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                ZStack {
                    lamp(d).opacity(Self.flicker(t)).position(x: geo.size.width * 0.05 + d / 2, y: -geo.size.height * 0.1 + d / 2)
                    lamp(d).opacity(Self.flicker(t - 3.2)).position(x: geo.size.width - d / 2, y: -geo.size.height * 0.1 + d / 2)
                }
            }
        }
    }
    private func lamp(_ d: CGFloat) -> some View {
        Circle().fill(RadialGradient(colors: [Color(rgba: 180, 255, 245, 0.18), .clear], center: .center, startRadius: 0, endRadius: d * 0.65 / 2 * 2))
            .frame(width: d, height: d)
    }
    private static func flicker(_ t: Double) -> Double {
        let p = (t / 7).truncatingRemainder(dividingBy: 1) * 100
        if p >= 47 && p < 48 { return 0.35 }
        if p >= 49 && p < 50 { return 0.5 }
        return 1
    }
}

/// Маги: свечи по стенам мерцают (@keyframes candle, 3,2 с), золотые пылинки медленно поднимаются (@keyframes motes, 40 с).
private struct TVCandles: View {
    private static let glows: [(CGFloat, CGFloat, CGFloat)] = [(0.06, 0.62, 1), (0.94, 0.58, 1), (0.14, 0.30, 0.75), (0.86, 0.26, 0.75)]
    private static let motes: [(CGFloat, CGFloat, CGFloat, UInt32)] = [(30, 60, 2, 0xFFDC8C), (150, 20, 1.5, 0xC8AAFF), (230, 140, 2, 0xFFE6AA), (90, 200, 1.5, 0xAAF0FF)]
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let p = (t / 3.2).truncatingRemainder(dividingBy: 2)
                let k = p < 1 ? p : 2 - p          // туда-обратно, как alternate
                let flick = 0.75 + 0.25 * sin(k * .pi * 1.3)
                let vmin = min(size.width, size.height)
                for g in Self.glows {
                    let r = vmin * 0.11 * g.2
                    let c = CGPoint(x: size.width * g.0, y: size.height * g.1)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 1.3, width: r * 2, height: r * 2.6)),
                             with: .radialGradient(Gradient(colors: [Color(rgba: 255, 196, 110, 0.3 * flick * Double(g.2)), .clear]),
                                                   center: c, startRadius: 0, endRadius: r * 1.3))
                }
                let tile = CGSize(width: 280 * 1.6, height: 260 * 1.6)
                let off = CGFloat((t / 40).truncatingRemainder(dividingBy: 1)) * tile.height
                var y = -tile.height - off
                while y < size.height + tile.height {
                    var x: CGFloat = 0
                    while x < size.width {
                        for m in Self.motes {
                            let r = m.2 * 1.8
                            ctx.fill(Path(ellipseIn: CGRect(x: x + m.0 * 1.6 - r, y: y + m.1 * 1.6 - r, width: r * 2, height: r * 2)),
                                     with: .color(Color(hex: m.3).opacity(0.75)))
                        }
                        x += tile.width
                    }
                    y += tile.height
                }
            }
        }
    }
}

/// Хоккей: вспышки фотокамер на трибунах (@keyframes flashes, 5,5 с, ступенями).
private struct TVFlashes: View {
    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let p = (t / 5.5).truncatingRemainder(dividingBy: 1) * 100
                let o: Double = (p >= 12 && p < 14) ? 1 : (p >= 47 && p < 49) ? 0.8 : (p >= 73 && p < 75) ? 1 : 0
                let top = geo.size.height * 0.16, h = geo.size.height * 0.44
                ZStack {
                    ForEach(Array([(0.2, 0.3), (0.63, 0.55), (0.81, 0.22), (0.38, 0.7)].enumerated()), id: \.offset) { _, pt in
                        Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: 6))
                            .frame(width: 12, height: 12)
                            .position(x: geo.size.width * pt.0, y: top + h * pt.1)
                    }
                }
                .opacity(o)
            }
        }
    }
}

/// Портал за логотипом: радужное кольцо, размытое и медленно вращающееся (.portal, 18 с на оборот).
struct TVPortal: View {
    var size: CGFloat = 520
    @State private var spin = false
    var body: some View {
        Circle()
            .fill(AngularGradient(colors: [Color(hex: 0xF472B6), Color(hex: 0xA78BFA), Color(hex: 0x38BDF8), Color(hex: 0x34D399), Color(hex: 0xFBBF24), Color(hex: 0xF472B6)], center: .center))
            .mask(Circle().strokeBorder(lineWidth: size * 0.1).padding(size * 0.19))
            .frame(width: size, height: size)
            .blur(radius: 34)
            .opacity(0.38)
            .rotationEffect(.degrees(spin ? 360 : 0))
            .onAppear { withAnimation(.linear(duration: 18).repeatForever(autoreverses: false)) { spin = true } }
            .allowsHitTesting(false)
    }
}

// MARK: - Кнопки

/// Вид кнопки — классы .btn-primary / .btn-secondary / .btn-ghost веба.
enum TVButtonKind { case primary, secondary, ghost }

/// Кнопка веб-интерфейса под пульт: при фокусе приподнимается и подсвечивается, по плашке пробегает блик
/// (как .btn::after при наведении), нажатие пружинит.
struct TVButtonStyle: ButtonStyle {
    var kind: TVButtonKind = .secondary
    var palette: TVStyle.Palette = TVStyle.palette(nil)
    var small = false
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        TVButtonBody(label: configuration.label, pressed: configuration.isPressed, kind: kind, palette: palette, small: small, active: active)
    }
}

private struct TVButtonBody<L: View>: View {
    let label: L
    let pressed: Bool
    let kind: TVButtonKind
    let palette: TVStyle.Palette
    let small: Bool
    let active: Bool
    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    @State private var sweep: CGFloat = -0.6

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: small ? 22 : 28, style: .continuous)
        label
            .font(TVFont.ui(small ? 26 : 30, 900))
            .lineLimit(1)
            .padding(.horizontal, small ? 30 : 44)
            .frame(minHeight: small ? 66 : 84)
            .foregroundStyle(foreground)
            .background(background(shape))
            .overlay(shape.strokeBorder(border, lineWidth: kind == .secondary || focused ? 3 : 0))
            .overlay(
                // Блик, пробегающий по кнопке при получении фокуса
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.4)
                        .rotationEffect(.degrees(20))
                        .offset(x: sweep * g.size.width)
                }
                .clipShape(shape)
                .allowsHitTesting(false)
            )
            .shadow(color: shadowColor, radius: focused ? 26 : 14, y: focused ? 14 : 8)
            .scaleEffect(pressed ? 0.97 : focused ? 1.08 : 1)
            .offset(y: focused && !pressed ? -5 : 0)
            .opacity(enabled ? 1 : 0.35)
            .animation(TVStyle.popFast, value: focused)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .onChange(of: focused) { f in
                guard f else { sweep = -0.6; return }
                sweep = -0.6
                withAnimation(.easeOut(duration: 0.55)) { sweep = 1.2 }
            }
    }

    private var foreground: Color {
        switch kind {
        case .primary: return palette.primaryInk
        case .secondary: return .white
        case .ghost: return focused ? palette.primaryInk : palette.textDim
        }
    }

    @ViewBuilder private func background(_ shape: RoundedRectangle) -> some View {
        switch kind {
        case .primary:
            shape.fill(LinearGradient(colors: palette.primary, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shape.fill(Color.white.opacity(focused ? 0.12 : 0)))
        case .secondary:
            shape.fill(focused ? AnyShapeStyle(LinearGradient(colors: [palette.accent.opacity(0.55), palette.accent2.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                               : AnyShapeStyle(active ? palette.accent.opacity(0.35) : Color.white.opacity(0.1)))
        case .ghost:
            shape.fill(focused ? AnyShapeStyle(LinearGradient(colors: palette.primary, startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.clear))
        }
    }

    private var border: Color {
        if focused { return .white.opacity(0.95) }
        return active ? palette.accent : .white.opacity(0.22)
    }

    private var shadowColor: Color {
        switch kind {
        case .primary: return palette.glow.opacity(focused ? 1 : 0.8)
        default: return focused ? palette.glow : .clear
        }
    }
}

/// Совместимость со старым экраном лобби: стеклянная кнопка.
struct TVChipStyle: ButtonStyle {
    var palette: TVStyle.Palette
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        TVButtonStyle(kind: .secondary, palette: palette, small: true, active: active).makeBody(configuration: configuration)
    }
}

/// Карточка под пульт (вселенные, сложность): при фокусе приподнимается и слегка поворачивается, как :hover в вебе.
struct TVCardButtonStyle: ButtonStyle {
    let accent: Color
    var glow: Color? = nil
    var radius: CGFloat = 34
    func makeBody(configuration: Configuration) -> some View {
        TVCardFocus(label: configuration.label, accent: accent, glow: glow ?? accent, radius: radius, pressed: configuration.isPressed)
    }
}

private struct TVCardFocus<L: View>: View {
    let label: L
    let accent: Color
    let glow: Color
    let radius: CGFloat
    let pressed: Bool
    @Environment(\.isFocused) private var focused
    var body: some View {
        label
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.white.opacity(focused ? 0.9 : 0), lineWidth: 4))
            .shadow(color: focused ? glow.opacity(0.55) : .black.opacity(0.35), radius: focused ? 30 : 18, y: focused ? 18 : 10)
            .scaleEffect(pressed ? 0.98 : focused ? 1.06 : 1)
            .rotationEffect(.degrees(focused ? -0.6 : 0))
            .offset(y: focused ? -10 : 0)
            .animation(TVStyle.pop, value: focused)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// Плитка кнопок партии (.tile-btn): значок и подпись.
struct TVTileStyle: ButtonStyle {
    var palette: TVStyle.Palette
    var danger = false
    var active = false
    func makeBody(configuration: Configuration) -> some View { TVTileBody(label: configuration.label, palette: palette, danger: danger, active: active, pressed: configuration.isPressed) }
}

private struct TVTileBody<L: View>: View {
    let label: L
    let palette: TVStyle.Palette
    let danger: Bool
    let active: Bool
    let pressed: Bool
    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        label
            .frame(minWidth: 112, minHeight: 82)
            .padding(.horizontal, 8)
            .foregroundStyle(focused ? palette.primaryInk : palette.textDim)
            .background(shape.fill(focused ? AnyShapeStyle(LinearGradient(colors: danger ? [Color(hex: 0xF87171), Color(hex: 0xEF4444)] : palette.primary,
                                                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                                           : AnyShapeStyle(active ? palette.accent.opacity(0.32) : Color.white.opacity(0.06))))
            .overlay(shape.strokeBorder(active && !focused ? palette.accent : .clear, lineWidth: 2))
            .shadow(color: focused ? palette.glow : .clear, radius: 16)
            .scaleEffect(pressed ? 0.95 : focused ? 1.12 : 1)
            .offset(y: focused ? -4 : 0)
            .opacity(enabled ? 1 : 0.35)
            .animation(TVStyle.popFast, value: focused)
    }
}

// MARK: - Окна

/// Модальное окно (.modal + .modal-card): затемнение с размытием, карточка вылетает снизу с пружиной (cardIn).
struct TVModal<Content: View>: View {
    var palette: TVStyle.Palette
    var width: CGFloat = 820
    @ViewBuilder let content: Content
    @State private var shown = false

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).opacity(shown ? 1 : 0).ignoresSafeArea()
            Color(rgba: 6, 4, 16, 0.6).opacity(shown ? 1 : 0).ignoresSafeArea()
            VStack(spacing: 26) { content }
                .padding(.horizontal, 54).padding(.vertical, 46)
                .frame(width: width)
                .background(RoundedRectangle(cornerRadius: 44, style: .continuous).fill(palette.panelStrong))
                .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).strokeBorder(palette.border, lineWidth: 2))
                .shadow(color: .black.opacity(0.45), radius: 50, y: 18)
                .scaleEffect(shown ? 1 : 0.9)
                .offset(y: shown ? 0 : 60)
                .opacity(shown ? 1 : 0)
                .focusSection()
        }
        .onAppear { withAnimation(TVStyle.pop) { shown = true } }
    }
}

/// Всплывающая подсказка внизу экрана (.toast).
struct TVToast: View {
    let text: String
    var palette: TVStyle.Palette
    var body: some View {
        Text(text)
            .font(TVFont.ui(28, 700))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 34).padding(.vertical, 20)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(palette.panelStrong))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(palette.border, lineWidth: 2))
            .shadow(color: .black.opacity(0.45), radius: 30, y: 12)
            .frame(maxWidth: 1300)
    }
}

/// Переключатель (.toggle): дорожка с бегунком, включённый — градиент.
struct TVSwitch: View {
    let on: Bool
    var palette: TVStyle.Palette
    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [palette.accent, palette.accent2], startPoint: .leading, endPoint: .trailing))
                              : AnyShapeStyle(Color.white.opacity(0.18)))
                .frame(width: 92, height: 52)
            Circle().fill(.white).frame(width: 42, height: 42).padding(.horizontal, 5)
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        }
        .animation(TVStyle.popFast, value: on)
    }
}

// MARK: - Снимки фигур

/// Портреты фигур из 3D-моделей веба (аналог SpriteMaker в js/three/board3d.js): аватары игроков,
/// карточки вселенных, окно итога, превращение пешки, срубленные фигуры.
enum TVSprites {
    private static var cache: [String: UIImage] = [:]
    private static var renderer: SCNRenderer?
    private static let scene = SCNScene()
    private static let camera = SCNNode()

    @MainActor static func image(_ theme: ThemeKey, _ color: PieceColor, _ kind: PieceKind, size: CGFloat = 320) -> UIImage? {
        let key = "\(theme.rawValue)\(color.letter)\(kind.letter)\(Int(size))"
        if let c = cache[key] { return c }
        guard let piece = WebSceneLibrary.shared.piece(Piece(color: color, kind: kind), theme: theme) else { return nil }
        if renderer == nil {
            guard let device = MTLCreateSystemDefaultDevice() else { return nil }
            let r = SCNRenderer(device: device, options: nil)
            r.scene = scene
            r.autoenablesDefaultLighting = false
            let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 520
            amb.light?.color = UIColor(white: 0.85, alpha: 1)
            scene.rootNode.addChildNode(amb)
            let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 1150
            sun.position = SCNVector3(-2, 4, 3); sun.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(sun)
            scene.lightingEnvironment.contents = UIColor(white: 0.75, alpha: 1)
            scene.lightingEnvironment.intensity = 1
            camera.camera = SCNCamera(); camera.camera?.fieldOfView = 24
            scene.rootNode.addChildNode(camera)
            r.pointOfView = camera
            renderer = r
        }
        let holder = SCNNode()
        holder.addChildNode(piece.node)
        let yaw: Float
        switch theme {
        case .cars: yaw = -0.07
        case .hospital: yaw = 0.13
        case .hockey: yaw = 0.28
        case .magic: yaw = kind == .knight ? -1.15 : 0.35   // как portraitYaw в js/three/magic.js: коня — в профиль
        case .classic: yaw = (kind == .knight ? (color == .white ? -0.5 : .pi - 0.5) : 0) + 0.3
        }
        holder.eulerAngles.y = yaw
        scene.rootNode.addChildNode(holder)
        let (minB, maxB) = holder.boundingBox
        let center = SCNVector3((minB.x + maxB.x) / 2, (minB.y + maxB.y) / 2, (minB.z + maxB.z) / 2)
        let radius = max(maxB.x - minB.x, maxB.y - minB.y, maxB.z - minB.z) * 0.62
        let el: Float = 0.38
        let dist = radius / sin(12 * .pi / 180) * 1.02
        camera.position = SCNVector3(center.x, center.y + sin(el) * dist, center.z + cos(el) * dist)
        camera.look(at: center)
        let img = renderer?.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)
        holder.removeFromParentNode()
        if let img { cache[key] = img }
        return img
    }
}
