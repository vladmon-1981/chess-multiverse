import SwiftUI
import SceneKit

/// Корневой экран: меню / настройка партии / игра по `vm.screen` — с переходом «портал» (.portal-wipe веба).
struct TVRootView: View {
    @ObservedObject var vm: ChessGameViewModel
    @StateObject private var online = TVOnline()
    @State private var wipe = false
    @AppStorage(Lang.storeKey) private var lang = ""

    var body: some View {
        ZStack {
            Group {
                switch vm.screen {
                case .menu:
                    TVBackdrop(kind: .menu)
                    if online.lobbyVisible { TVOnlineView(online: online, vm: vm) }
                    else { TVMenuView(vm: vm, online: online).id(lang) }
                case .pveSetup:
                    TVBackdrop(kind: .menu)
                    TVPveSetupView(vm: vm).transition(.screenSlide)
                case .pvpSetup:
                    TVBackdrop(kind: .menu)
                    TVPvpSetupView(vm: vm).transition(.screenSlide)
                case .game:
                    TVGameView(vm: vm, online: online).transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.35), value: vm.screen)

        }
        .overlay {
            // Портал при входе в партию и выходе из неё: цветной круг раскрывается и гаснет
            // (в overlay, чтобы огромный круг не раздвигал раскладку экрана)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xF9A8D4), Color(hex: 0xA78BFA), Color(hex: 0x1B1030)], center: .center, startRadius: 0, endRadius: 1400))
                .frame(width: 2600, height: 2600)
                .scaleEffect(wipe ? 1 : 0.01)
                .opacity(wipe ? 1 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onChange(of: vm.screen) { s in
            if s == .menu || s == .game { portal() }
            TVPrefs.save(vm)
        }
        .onChange(of: vm.theme) { _ in TVPrefs.save(vm) }
        .onAppear {
            TVPrefs.load(into: vm)
            online.attach(vm)
            if let engine = vm.announcer as? SoundEngine, let narrator = TVNarrator(sound: engine) {
                vm.narrate = { [narrator] event, theme in narrator.narrate(event, theme: theme) }
            }
            #if DEBUG
            debugAutostart()
            #endif
        }
    }

    private func portal() {
        withAnimation(.easeIn(duration: 0.28)) { wipe = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { withAnimation(.easeOut(duration: 0.45)) { wipe = false } }
    }

    #if DEBUG
    private func debugAutostart() {
        // Проверка без пульта: -autoOnline find|room
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-autoOnline"), i + 1 < args.count {
            online.lobbyVisible = true
            switch args[i + 1] { case "room": online.createRoom(); case "lobby": break; default: online.quickFind() }
        }
        if let i = args.firstIndex(of: "-autoScreen"), i + 1 < args.count {
            switch args[i + 1] { case "pve": vm.screen = .pveSetup; case "pvp": vm.screen = .pvpSetup; default: break }
        }
        // Кадры для App Store: -autoGame classic|cars|hospital|hockey [-autoMoves "e2e4 e7e5 ..."]
        if let i = args.firstIndex(of: "-autoGame"), i + 1 < args.count {
            if let key = ThemeKey(rawValue: args[i + 1]) { vm.theme = key }
            vm.startGame(mode: .pvp)
            if let j = args.firstIndex(of: "-autoMoves"), j + 1 < args.count {
                let moves = args[j + 1].split(separator: " ").map(String.init)
                Task { @MainActor in
                    for m in moves where m.count >= 4 {
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        if let f = Square(name: String(m.prefix(2))), let t = Square(name: String(m.dropFirst(2).prefix(2))) {
                            vm.attemptMove(from: f, to: t)
                        }
                    }
                }
            }
        }
    }
    #endif
}

extension AnyTransition {
    /// Экран въезжает справа и проявляется (как .screen.active в вебе).
    static var screenSlide: AnyTransition {
        .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity)
    }
}

// MARK: - Карточка вселенной

private func cardBackground(_ key: ThemeKey) -> some View {
    Group {
        switch key {
        case .classic:
            RadialGradient(colors: [Color(hex: 0x7A4A26), Color(hex: 0x2A170A)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 330)
        case .cars:
            LinearGradient(stops: [.init(color: Color(hex: 0x5A1D5E), location: 0), .init(color: Color(hex: 0xD9534F), location: 0.55),
                                   .init(color: Color(hex: 0xFF9F43), location: 1)], startPoint: .top, endPoint: .bottom)
        case .hospital:
            RadialGradient(colors: [Color(hex: 0x1D7D78), Color(hex: 0x06282E)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 330)
        case .hockey:
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0B1F3D), Color(hex: 0x173A6A)], startPoint: .top, endPoint: .bottom)
                RadialGradient(stops: [.init(color: Color(hex: 0xCFE9FF), location: 0), .init(color: Color(hex: 0x5F9FD6), location: 0.45),
                                       .init(color: .clear, location: 0.75)], center: .bottom, startRadius: 0, endRadius: 330)
                GeometryReader { g in
                    Rectangle().fill(Color(rgba: 214, 31, 42, 0.85)).frame(height: g.size.height * 0.03).offset(y: g.size.height * 0.58)
                }
            }
        case .magic:
            ZStack {
                LinearGradient(colors: [Color(hex: 0x1A1030), Color(hex: 0x0C0818)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(rgba: 140, 150, 255, 0.45), .clear], center: UnitPoint(x: 0.5, y: 0.22), startRadius: 0, endRadius: 220)
                RadialGradient(colors: [Color(rgba: 232, 185, 85, 0.35), .clear], center: .bottom, startRadius: 0, endRadius: 300)
            }
        }
    }
}

/// Подписи карточек — как .uc-tag в index.html.
private func webTagline(_ key: ThemeKey) -> String {
    switch key {
    case .classic: return L("Слоновая кость и эбеновое дерево")
    case .cars: return L("Красная Стрела против Изумруда")
    case .hospital: return L("Доктор Ольха против аномалий")
    case .hockey: return L("«Ледяные Лисы» против «Полярных Ястребов»")
    case .magic: return L("Орден Рассвета против Круга Полуночи")
    }
}

struct TVUniverseCard: View {
    let key: ThemeKey
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) { TVUniverseCardBody(key: key, selected: selected) }
            .buttonStyle(TVCardButtonStyle(accent: TVStyle.palette(key).accent))
    }
}

private struct TVUniverseCardBody: View {
    let key: ThemeKey
    let selected: Bool
    @State private var white: UIImage?
    @State private var black: UIImage?
    @Environment(\.isFocused) private var focused

    var body: some View {
        let spec = ThemeLibrary.spec(for: key)
        let pal = TVStyle.palette(key)
        VStack(spacing: 6) {
            // Два короля, как .uc-scene: белый слева, чёрный справа, чуть повёрнуты навстречу
            ZStack {
                if let white { Image(uiImage: white).resizable().scaledToFit().frame(width: 165).rotationEffect(.degrees(-4)).offset(x: -52) }
                if let black { Image(uiImage: black).resizable().scaledToFit().frame(width: 165).rotationEffect(.degrees(4)).offset(x: 52) }
            }
            .frame(height: 210)
            .scaleEffect(focused ? 1.06 : 1)
            .animation(TVStyle.pop, value: focused)
            Text(key == .hockey ? spec.name.uppercased() : spec.name)
                .font(TVFont.display(key, key == .magic ? 32 : 40, 900)).lineLimit(1).minimumScaleFactor(0.6)
                .tracking(key == .hockey ? 3 : key == .cars ? 1.4 : 0)
                .foregroundStyle(pal.name)
                .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
            Text(webTagline(key)).font(TVFont.ui(20, 700)).foregroundStyle(.white.opacity(0.82))
                .multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 14)
        }
        .padding(.vertical, 16)
        .frame(width: 340, height: 360)
        .background(cardBackground(key))
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(selected ? pal.accent : Color.white.opacity(0.08), lineWidth: selected ? 5 : 2))
        .overlay(alignment: .topTrailing) {
            if selected {
                Text("✓").font(TVFont.ui(28, 900)).foregroundStyle(pal.ink)
                    .frame(width: 50, height: 50).background(Circle().fill(pal.accent))
                    .padding(14)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(TVStyle.pop, value: selected)
        .task {
            white = TVSprites.image(key, .white, .king)
            black = TVSprites.image(key, .black, .king)
        }
    }
}

// MARK: - Главное меню

struct TVMenuView: View {
    @ObservedObject var vm: ChessGameViewModel
    @ObservedObject var online: TVOnline
    @State private var shown = false
    @State private var honor = false
    @State private var settings = false
    @FocusState private var focus: Field?
    enum Field: Hashable { case card(ThemeKey), name, mode(Int) }

    var body: some View {
        let pal = TVStyle.palette(nil)
        ZStack {
            VStack(spacing: 18) {
                logo.padding(.top, 10)
                Text(L("Выбери вселенную")).font(TVFont.ui(32, 900)).foregroundStyle(pal.textDim).padding(.top, 2)
                HStack(spacing: 22) {
                    ForEach(Array(ThemeKey.allCases.enumerated()), id: \.element) { i, key in
                        TVUniverseCard(key: key, selected: vm.theme == key) { vm.chooseTheme(key) }
                            .focused($focus, equals: .card(key))
                            .opacity(shown ? 1 : 0)
                            .offset(y: shown ? 0 : 40)
                            .animation(TVStyle.pop.delay(0.08 * Double(i) + 0.15), value: shown)
                    }
                }
                .focusSection()

                HStack(spacing: 18) {
                    if let img = TVSprites.image(vm.theme, .white, .pawn, size: 120) {
                        Image(uiImage: img).resizable().frame(width: 56, height: 56)
                    }
                    Text(L("Как тебя зовут?")).font(TVFont.ui(28, 800)).foregroundStyle(pal.textDim)
                    TextField(L("Игрок"), text: $vm.playerName)
                        .font(TVFont.ui(30, 800))
                        .frame(width: 520)
                        .focused($focus, equals: .name)
                        .onSubmit { TVPrefs.save(vm) }
                }
                .padding(.top, 6)

                HStack(spacing: 26) {
                    Button { vm.screen = .pveSetup } label: { Label(L("Играть с компьютером"), systemImage: "desktopcomputer") }
                        .buttonStyle(TVButtonStyle(kind: .primary, palette: pal)).focused($focus, equals: .mode(0))
                    Button { vm.screen = .pvpSetup } label: { Label(L("Играть вдвоём"), systemImage: "person.2.fill") }
                        .buttonStyle(TVButtonStyle(kind: .secondary, palette: pal)).focused($focus, equals: .mode(1))
                    Button { online.error = nil; online.lobbyVisible = true } label: { Label(L("По сети"), systemImage: "globe") }
                        .buttonStyle(TVButtonStyle(kind: .secondary, palette: pal)).focused($focus, equals: .mode(2))
                }
                .focusSection()
                HStack(spacing: 22) {
                    Button(L("🏆 Доска почёта")) { honor = true }
                    Button(L("⚙️ Настройки")) { settings = true }
                }
                .buttonStyle(TVButtonStyle(kind: .ghost, palette: pal, small: true))
                .focusSection()
            }
            .padding(.horizontal, 60)
            .disabled(honor || settings)

            if honor { TVHonorView(onClose: { honor = false }) }
            if settings { TVSettingsView(vm: vm, onClose: { settings = false; TVPrefs.save(vm) }) }
        }
        .onExitCommand(perform: (honor || settings) ? { honor = false; settings = false } : nil)
        .onAppear {
            focus = .mode(0)
            withAnimation { shown = true }
            // Меню перестроено после смены языка — настройки остаются открытыми
            if TVLang.justChanged { TVLang.justChanged = false; settings = true }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-autoSettings") { settings = true }   // проверка без пульта
            #endif
        }
    }

    private var logo: some View {
        ZStack {
            TVPortal(size: 560).offset(y: 10)
            VStack(spacing: 8) {
                Text(L("Шахматы"))
                    .font(TVFont.logo(118, 900)).tracking(-2)
                    .foregroundStyle(LinearGradient(stops: [.init(color: Color(hex: 0xFDE68A), location: 0), .init(color: Color(hex: 0xF9A8D4), location: 0.35),
                                                            .init(color: Color(hex: 0xC4B5FD), location: 0.6), .init(color: Color(hex: 0x7DD3FC), location: 1)],
                                                    startPoint: .leading, endPoint: .trailing))
                    .shadow(color: Color(rgba: 196, 181, 253, 0.35), radius: 24, y: 6)
                    .scaleEffect(shown ? 1 : 0.85)
                    .opacity(shown ? 1 : 0)
                    .animation(TVStyle.pop, value: shown)
                Text(L("МУЛЬТИВСЕЛЕННАЯ")).font(TVFont.logo(28, 700)).tracking(14).foregroundStyle(Color(hex: 0xE9D5FF))
                    .opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.6).delay(0.15), value: shown)
                Text(L("Трёхмерные фигуры, пять вселенных, живой звук")).font(TVFont.ui(24, 700)).foregroundStyle(TVStyle.palette(nil).textFaint)
                    .opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.6).delay(0.25), value: shown)
            }
        }
        .frame(height: 270)
    }
}

// MARK: - Игра с компьютером

struct TVPveSetupView: View {
    @ObservedObject var vm: ChessGameViewModel
    @FocusState private var focus: Int?

    var body: some View {
        let pal = TVStyle.palette(vm.theme)
        VStack(spacing: 30) {
            Text(L("Игра с компьютером")).font(TVFont.logo(62, 900)).foregroundStyle(.white)
            Text(L("Твой цвет")).font(TVFont.ui(28, 800)).foregroundStyle(pal.textDim)
            HStack(spacing: 22) {
                colorButton(.white, pal)
                colorButton(.random, pal)
                colorButton(.black, pal)
            }
            .focusSection()
            Text(L("Сложность — нажми, чтобы начать")).font(TVFont.ui(28, 800)).foregroundStyle(pal.textDim).padding(.top, 8)
            HStack(spacing: 30) {
                ForEach(Difficulty.allCases) { d in
                    Button { vm.startGame(mode: .pve, difficulty: d) } label: { level(d, pal) }
                        .buttonStyle(TVCardButtonStyle(accent: pal.accent))
                        .focused($focus, equals: d == .easy ? 10 : d == .medium ? 11 : 12)
                }
            }
            .focusSection()
            Button(L("‹ Назад")) { vm.screen = .menu }
                .buttonStyle(TVButtonStyle(kind: .ghost, palette: pal, small: true))
        }
        .padding(60)
        .onExitCommand { vm.screen = .menu }
        .onAppear { focus = vm.difficulty == .easy ? 10 : vm.difficulty == .medium ? 11 : 12 }
    }

    private func level(_ d: Difficulty, _ pal: TVStyle.Palette) -> some View {
        VStack(spacing: 12) {
            Text(d == .easy ? "🌱" : d == .medium ? "🔥" : "🧠").font(.system(size: 66))
            Text(d.title).font(TVFont.ui(42, 900)).foregroundStyle(.white)
            Text(d == .easy ? L("Для новичков: думает на ход вперёд и иногда зевает фигуры")
                 : d == .medium ? L("Считает на три хода и не отдаёт фигуры даром")
                 : L("Глубокий расчёт вариантов — серьёзный соперник"))
                .font(TVFont.ui(23, 700)).multilineTextAlignment(.center).foregroundStyle(pal.textDim)
            Text(d == .easy ? "🏆 +1" : d == .medium ? "🏆 +2" : "🏆 +3").font(TVFont.ui(22, 900)).foregroundStyle(pal.accent)
        }
        .frame(width: 430, height: 320).padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 34, style: .continuous).fill(pal.panel))
        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(vm.difficulty == d ? pal.accent : pal.border, lineWidth: vm.difficulty == d ? 4 : 2))
    }

    private func colorButton(_ choice: ColorChoice, _ pal: TVStyle.Palette) -> some View {
        let title: String
        let piece: UIImage?
        switch choice {
        case .white: title = vm.spec.sideName[.white] ?? L("Белые"); piece = TVSprites.image(vm.theme, .white, .king, size: 120)
        case .black: title = vm.spec.sideName[.black] ?? L("Чёрные"); piece = TVSprites.image(vm.theme, .black, .king, size: 120)
        case .random: title = L("Случайно"); piece = nil
        }
        return Button { vm.colorChoice = choice } label: {
            HStack(spacing: 10) {
                if let piece { Image(uiImage: piece).resizable().frame(width: 54, height: 54) } else { Text("🎲") }
                Text(title)
            }
        }
        .buttonStyle(TVButtonStyle(kind: .secondary, palette: pal, active: vm.colorChoice == choice))
    }
}

// MARK: - Игра вдвоём

/// Партия вдвоём на одном экране: имена игроков и разворот доски к тому, чей ход (как в вебе).
struct TVPvpSetupView: View {
    @ObservedObject var vm: ChessGameViewModel
    @State private var white = ""
    @State private var black = ""
    @FocusState private var focus: Int?

    var body: some View {
        let pal = TVStyle.palette(vm.theme)
        VStack(spacing: 34) {
            Text(L("Играть вдвоём")).font(TVFont.logo(62, 900))
            Text(L("Игроки ходят по очереди одним пультом")).font(TVFont.ui(28, 700)).foregroundStyle(pal.textDim)
            HStack(spacing: 40) {
                nameField(.white, $white, pal)
                nameField(.black, $black, pal)
            }
            .focusSection()
            Button { vm.settings.autoFlip.toggle() } label: {
                HStack(spacing: 22) {
                    Text(L("Поворачивать доску к тому, чей ход"))
                    TVSwitch(on: vm.settings.autoFlip, palette: pal)
                }
            }
            .buttonStyle(TVButtonStyle(kind: .secondary, palette: pal))
            HStack(spacing: 26) {
                Button(L("Начать партию")) { start() }
                    .buttonStyle(TVButtonStyle(kind: .primary, palette: pal)).focused($focus, equals: 1)
                Button(L("‹ Назад")) { vm.screen = .menu }
                    .buttonStyle(TVButtonStyle(kind: .ghost, palette: pal))
            }
            .focusSection()
        }
        .padding(60)
        .onExitCommand { vm.screen = .menu }
        .onAppear {
            let w = vm.spec.sideName[.white] ?? L("Белые"), b = vm.spec.sideName[.black] ?? L("Чёрные")
            white = [L("Белые"), L("Игрок"), w].contains(vm.whiteName) ? "" : vm.whiteName
            black = [L("Чёрные"), b].contains(vm.blackName) || vm.blackName.hasPrefix(L("Компьютер")) ? "" : vm.blackName
            focus = 1
        }
    }

    private func nameField(_ c: PieceColor, _ text: Binding<String>, _ pal: TVStyle.Palette) -> some View {
        VStack(spacing: 12) {
            if let img = TVSprites.image(vm.theme, c, .king, size: 200) { Image(uiImage: img).resizable().frame(width: 130, height: 130) }
            Text(vm.spec.sideName[c] ?? (c == .white ? L("Белые") : L("Чёрные"))).font(TVFont.ui(26, 800)).foregroundStyle(pal.textDim)
            TextField(c == .white ? L("Имя белых") : L("Имя чёрных"), text: text).font(TVFont.ui(30, 800)).frame(width: 460)
        }
    }

    private func start() {
        let w = white.trimmingCharacters(in: .whitespaces), b = black.trimmingCharacters(in: .whitespaces)
        TVPrefs.savePvpNames(white: w.isEmpty ? L("Белые") : w, black: b.isEmpty ? L("Чёрные") : b)
        vm.whiteName = w.isEmpty ? (vm.spec.sideName[.white] ?? L("Белые")) : w
        vm.blackName = b.isEmpty ? (vm.spec.sideName[.black] ?? L("Чёрные")) : b
        TVPrefs.save(vm)
        vm.startGame(mode: .pvp)
    }
}

// MARK: - Доска почёта

struct TVHonorView: View {
    var onClose: () -> Void
    @ObservedObject private var honor = TVHonor.shared
    @State private var sort: TVHonor.Sort = .pts
    @State private var confirmClear = false

    var body: some View {
        let pal = TVStyle.palette(nil)
        TVModal(palette: pal, width: 1100) {
            Text(L("🏆 Доска почёта")).font(TVFont.logo(48, 900))
            HStack(spacing: 14) {
                ForEach(TVHonor.Sort.allCases, id: \.self) { s in
                    Button(s.title) { sort = s }.buttonStyle(TVButtonStyle(kind: .secondary, palette: pal, small: true, active: sort == s))
                }
            }
            .focusSection()
            let list = honor.sorted(sort)
            if list.isEmpty {
                Text(L("Пока пусто — сыграй партию, и здесь появится твоё имя!")).font(TVFont.ui(28, 700)).foregroundStyle(pal.textDim)
                    .multilineTextAlignment(.center).padding(.vertical, 30)
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, e in row(i, e, pal) }
                    }
                    .padding(.horizontal, 10)
                }
                .frame(maxHeight: 520)
            }
            HStack(spacing: 22) {
                if !list.isEmpty {
                    Button(confirmClear ? L("Точно очистить?") : L("Очистить")) {
                        if confirmClear { honor.clear(); confirmClear = false } else { confirmClear = true }
                    }
                    .buttonStyle(TVButtonStyle(kind: .ghost, palette: pal, small: true))
                }
                Button(L("Закрыть"), action: onClose).buttonStyle(TVButtonStyle(kind: .primary, palette: pal, small: true))
            }
            .focusSection()
        }
    }

    private func row(_ i: Int, _ e: TVHonor.Entry, _ pal: TVStyle.Palette) -> some View {
        Button {} label: {
            HStack(spacing: 20) {
                Text(i == 0 ? "🥇" : i == 1 ? "🥈" : i == 2 ? "🥉" : "\(i + 1)").font(TVFont.ui(34, 900)).frame(width: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.name).font(TVFont.ui(30, 900)).foregroundStyle(.white)
                    Text("\(e.w)–\(e.d)–\(e.l) · " + L("партий: {n}", ["n": "\(e.games)"]) + (e.streak > 1 ? " · " + L("серия {n} 🔥", ["n": "\(e.streak)"]) : "")
                         + (e.hard > 0 ? " · " + L("побед на «Тяжёлом»: {n}", ["n": "\(e.hard)"]) : ""))
                        .font(TVFont.ui(22, 700)).foregroundStyle(pal.textDim)
                }
                Spacer()
                Text("\(e.pts)").font(TVFont.ui(40, 900)).foregroundStyle(pal.accent)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .buttonStyle(TVRowStyle(palette: pal))
    }
}

/// Строка списка: фокус подсвечивает фон.
struct TVRowStyle: ButtonStyle {
    var palette: TVStyle.Palette
    func makeBody(configuration: Configuration) -> some View { TVRowBody(label: configuration.label, palette: palette) }
}

private struct TVRowBody<L: View>: View {
    let label: L
    let palette: TVStyle.Palette
    @Environment(\.isFocused) private var focused
    var body: some View {
        label
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(focused ? palette.accent.opacity(0.28) : Color.white.opacity(0.05)))
            .scaleEffect(focused ? 1.02 : 1)
            .animation(TVStyle.popFast, value: focused)
    }
}

// MARK: - Настройки

struct TVSettingsView: View {
    @ObservedObject var vm: ChessGameViewModel
    var onClose: () -> Void

    var body: some View {
        let pal = TVStyle.palette(vm.screen == .game ? vm.theme : nil)
        TVModal(palette: pal, width: 1000) {
            Text(L("⚙️ Настройки")).font(TVFont.logo(46, 900))
            VStack(spacing: 14) {
                toggle(L("🎬 Кино"), L("Камера следит за ходом и приближается к взятиям"), vm.settings.cinematic, pal) { vm.settings.cinematic.toggle() }
                toggle(L("✨ Спецэффекты"), L("Искры, обломки и вспышки при взятии фигур"), vm.settings.captureFx, pal) { vm.settings.captureFx.toggle() }
                toggle(L("🔊 Звук"), L("Звуки ходов и вселенной"), vm.settings.sound, pal) { vm.settings.sound.toggle() }
                toggle(L("🗣 Голос"), L("Диктор комментирует партию"), vm.settings.voice, pal) { vm.settings.voice.toggle() }
                if let engine = vm.announcer as? SoundEngine {
                    TVVoiceKindRow(engine: engine, palette: pal)
                }
                // Язык меняется только из главного меню: экран меню перестраивается целиком
                if vm.screen != .game { TVLangRow(palette: pal) }
            }
            .focusSection()
            Text(L("Камера: Play/Pause — режим камеры, проведи пальцем по сенсорной панели — вращение и наклон, нажми — сбросить ракурс"))
                .font(TVFont.ui(22, 700)).foregroundStyle(pal.textFaint).multilineTextAlignment(.center)
            Button(L("Готово"), action: onClose).buttonStyle(TVButtonStyle(kind: .primary, palette: pal, small: true))
        }
        .onExitCommand(perform: onClose)
    }

    private func toggle(_ title: String, _ sub: String, _ on: Bool, _ pal: TVStyle.Palette, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(TVFont.ui(30, 900)).foregroundStyle(.white)
                    Text(sub).font(TVFont.ui(21, 700)).foregroundStyle(pal.textDim)
                }
                Spacer()
                TVSwitch(on: on, palette: pal)
            }
            .padding(.horizontal, 26).padding(.vertical, 12)
        }
        .buttonStyle(TVRowStyle(palette: pal))
    }
}

/// Голос диктора: Ж / М (папки ru-f / ru-m).
private struct TVVoiceKindRow: View {
    let engine: SoundEngine
    let palette: TVStyle.Palette
    @State private var kind = "male"
    var body: some View {
        HStack(spacing: 18) {
            Text(L("Диктор")).font(TVFont.ui(30, 900))
            Spacer()
            Button(L("Женский")) { engine.voiceKind = "female"; kind = "female" }
                .buttonStyle(TVButtonStyle(kind: .secondary, palette: palette, small: true, active: kind == "female"))
            Button(L("Мужской")) { engine.voiceKind = "male"; kind = "male" }
                .buttonStyle(TVButtonStyle(kind: .secondary, palette: palette, small: true, active: kind == "male"))
        }
        .padding(.horizontal, 26)
        .onAppear { kind = engine.voiceKind }
    }
}

/// Язык: Русский / English (как «🌐 Язык» в настройках веба). По умолчанию — язык системы.
private struct TVLangRow: View {
    let palette: TVStyle.Palette
    @AppStorage(Lang.storeKey) private var stored = ""
    var body: some View {
        let cur = Lang.current
        HStack(spacing: 18) {
            Text(L("🌐 Язык")).font(TVFont.ui(30, 900))
            Spacer()
            Button("Русский") { TVLang.set("ru"); stored = "ru" }
                .buttonStyle(TVButtonStyle(kind: .secondary, palette: palette, small: true, active: cur == "ru"))
            Button("English") { TVLang.set("en"); stored = "en" }
                .buttonStyle(TVButtonStyle(kind: .secondary, palette: palette, small: true, active: cur == "en"))
        }
        .padding(.horizontal, 26)
    }
}
