import SwiftUI
import GameController
import QuartzCore

/// Игровой экран Apple TV по образцу веб-игры: статус с номером хода, карточки игроков с аватарами,
/// срубленными фигурами и преимуществом, плитки кнопок, баннеры «Шах!/Мат!», окна итога и превращения.
///
/// Siri Remote:
///  • свайп / стрелки — курсор по доске; нажатие — выбрать фигуру / сделать ход;
///  • Play/Pause — режим «Камера»: палец на сенсорной панели вращает и наклоняет вид (с инерцией),
///    нажатие — сброс ракурса, Play/Pause ещё раз — вернуться к ходам;
///  • вниз с ближней линии доски — на плитки кнопок, вверх — обратно на доску;  Menu — меню партии.
struct TVGameView: View {
    @ObservedObject var vm: ChessGameViewModel
    @ObservedObject var online: TVOnline
    @State private var camera = CameraController()
    @State private var touch = TVTouchCamera()
    @State private var cursor = Square(index0x88: 6 * 16 + 4)   // e2
    @State private var camMode = false
    @State private var confirm: ConfirmKind?
    @State private var showSettings = false
    @State private var showMenu = false
    @State private var reviewing = false
    @State private var banner: String?
    @State private var bannerToken = 0
    @State private var earned = 0
    @State private var toast: String?
    @FocusState private var focus: Field?

    enum Field: Hashable { case board, tile(Int) }
    enum ConfirmKind { case newGame, menu, resign, leaveOnline }

    private var palette: TVStyle.Palette { TVStyle.palette(vm.theme) }
    private var resultShown: Bool { vm.gameOver != nil && !reviewing }
    private var overlayShown: Bool { confirm != nil || showSettings || showMenu || resultShown || vm.pendingPromotion != nil }
    private var isOnline: Bool { vm.mode == .online }

    var body: some View {
        ZStack {
            TVBackdrop(kind: .theme(vm.theme))
            // Доска между шапкой и плитками кнопок
            ChessSceneView(viewModel: vm, camera: camera, cursor: overlayShown || camMode ? nil : cursor, transparentBackground: true)
                .padding(.top, 150).padding(.bottom, 150)
                .ignoresSafeArea()

            hud.disabled(overlayShown)

            // Поверхность доски: принимает свайпы и нажатие пульта, пока нет окна поверх
            Button(action: pressSquare) { Color.clear }
                .buttonStyle(TVBoardButtonStyle())
                .focused($focus, equals: .board)
                .padding(.top, 150).padding(.bottom, 150)
                .disabled(overlayShown)
                .onMoveCommand { if !overlayShown { move($0) } }
                .onPlayPauseCommand { if showMenu { showMenu = false } else if !overlayShown { if camMode { setCamMode(false) } else { showMenu = true } } }

            if let banner {
                TVBanner(text: banner, palette: palette).id(bannerToken).allowsHitTesting(false)
            }
            if let toast {
                VStack { Spacer(); TVToast(text: toast, palette: palette).padding(.bottom, 170) }
                    .transition(.move(edge: .bottom).combined(with: .opacity)).allowsHitTesting(false)
            }

            if vm.pendingPromotion != nil { promotionOverlay }
            else if let over = vm.gameOver, !reviewing { TVResultView(vm: vm, info: over, earned: earned, online: online,
                                                                        onReview: { reviewing = true; focus = .board },
                                                                        onMenu: toMenu) }
            else if let confirm { confirmOverlay(confirm) }
            else if showMenu { pauseMenu }
            else if showSettings { TVSettingsView(vm: vm, onClose: { showSettings = false; TVPrefs.save(vm) }) }
        }
        .onExitCommand {
            // Menu («Назад») на пульте: закрыть окно; на доске — сразу в основное меню
            if camMode { setCamMode(false) }
            else if showMenu { showMenu = false }
            else if showSettings { showSettings = false }
            else if confirm != nil { confirm = nil }
            else if reviewing { reviewing = false }
            else if vm.pendingPromotion == nil { toMenu() }
        }
        .onAppear {
            touch.camera = camera
            touch.start()
            cursor = Square(index0x88: (vm.orientation == .white ? 6 : 1) * 16 + 4)
            focus = .board
        }
        .onDisappear { touch.stop() }
        .onChange(of: overlayShown) { shown in
            if shown { setCamMode(false) }
            else { DispatchQueue.main.async { focus = .board } }
        }
        .onChange(of: vm.checkSquare) { sq in
            if sq != nil, vm.gameOver == nil { showBanner(vm.spec.texts.checkBanner) }
        }
        .onChange(of: vm.gameOver != nil) { over in
            guard over, let info = vm.gameOver else { reviewing = false; earned = 0; return }
            earned = TVHonor.shared.record(vm: vm, info: info)
            if info.kind == .checkmate { showBanner(vm.spec.texts.mateBanner) }
        }
        .onChange(of: vm.orientation) { o in
            // Курсор остаётся на «своей» стороне после разворота
            if vm.board.isEmpty == false, vm.selected == nil { cursor = Square(index0x88: (o == .white ? 6 : 1) * 16 + 4) }
        }
    }

    // MARK: Шапка и карточки игроков

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 30) {
                TVPlayerCard(vm: vm, color: vm.orientation.other, palette: palette)
                Spacer(minLength: 0)
                statusCard
                Spacer(minLength: 0)
                TVPlayerCard(vm: vm, color: vm.orientation, palette: palette)
            }
            .padding(.horizontal, 60).padding(.top, 36)
            Spacer()
            tiles.padding(.bottom, 34)
        }
    }

    private var statusCard: some View {
        let moveNo = vm.plyCount / 2 + 1
        let side = vm.spec.sideName[vm.turn] ?? (vm.turn == .white ? L("белые") : L("чёрные"))
        return VStack(spacing: 6) {
            Text(camMode ? L("🎥 Камера") : L("Ход {n}", ["n": "\(moveNo)"]) + " · \(side)")
                .font(TVFont.ui(20, 900)).tracking(2).textCase(.uppercase).foregroundStyle(palette.accent)
            Text(camMode ? L("Веди пальцем по сенсорной панели · нажми — сброс · ⏯ — к ходам") : vm.statusText)
                .font(TVFont.display(vm.theme, camMode ? 24 : 32, 800))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .foregroundStyle(.white)
                .id(vm.statusText)
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
        }
        .animation(.easeOut(duration: 0.25), value: vm.statusText)
        .animation(.easeOut(duration: 0.25), value: camMode)
        .padding(.horizontal, 34).padding(.vertical, 16)
        .frame(maxWidth: 640)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(camMode ? palette.accent : palette.border, lineWidth: camMode ? 3 : 2))
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
    }

    // MARK: Плитки кнопок (.controls веба)

    private struct Tile { let icon: String; let title: String; var danger = false; var active = false; var enabled = true; let action: () -> Void }

    private var tileItems: [Tile] {
        [
            Tile(icon: "arrow.uturn.backward", title: L("Отменить"), enabled: vm.canUndo() && !isOnline) { vm.undo() },
            Tile(icon: "arrow.up.arrow.down", title: L("Развернуть")) { vm.flipBoard() },
            Tile(icon: "camera.viewfinder", title: vm.settings.cameraPreset == .normal ? L("Ракурс") : vm.settings.cameraPreset == .top ? L("Сверху") : L("Кино-ракурс")) {
                vm.cycleCamera(); showToast(vm.settings.cameraPreset.label)
            },
            Tile(icon: "plus.magnifyingglass", title: L("Ближе")) { camera.zoom(0.8) },
            Tile(icon: "minus.magnifyingglass", title: L("Дальше")) { camera.zoom(1.25) },
            Tile(icon: "video.fill", title: L("Камера"), active: camMode) { setCamMode(!camMode) },
            Tile(icon: "arrow.clockwise", title: L("Заново"), enabled: !isOnline) { confirm = .newGame },
            Tile(icon: "flag.fill", title: L("Сдаться"), danger: true, enabled: vm.gameOver == nil) { confirm = .resign },
            Tile(icon: "gearshape.fill", title: L("Настройки")) { showSettings = true },
            Tile(icon: "house.fill", title: L("Меню")) { toMenu() },
        ] + (reviewing ? [Tile(icon: "trophy.fill", title: L("Итог"), active: true) { reviewing = false }] : [])
    }

    private var tiles: some View {
        let items = tileItems
        return HStack(spacing: 10) {
            ForEach(0..<items.count, id: \.self) { i in
                Button(action: items[i].action) {
                    VStack(spacing: 6) {
                        Image(systemName: items[i].icon).font(.system(size: 30, weight: .bold))
                        Text(items[i].title).font(TVFont.ui(19, 900)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(width: 112)
                }
                .buttonStyle(TVTileStyle(palette: palette, danger: items[i].danger, active: items[i].active))
                .focused($focus, equals: .tile(i))
                .disabled(!items[i].enabled)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(palette.border, lineWidth: 2))
        .focusSection()
        .onMoveCommand { if $0 == .up { focus = .board } }
    }

    // MARK: Управление

    private func setCamMode(_ on: Bool) {
        guard on != camMode else { return }
        withAnimation(.easeOut(duration: 0.2)) { camMode = on }
        touch.enabled = on
        if on { focus = .board; showToast(L("Камера: веди пальцем по сенсорной панели пульта")) }
    }

    private func move(_ d: MoveCommandDirection) {
        if camMode {
            // Пульт без сенсорной панели (или клики по краям): шаг стрелкой
            guard !touch.recentlyActive else { return }
            switch d {
            case .left: camera.rotate(-0.25)
            case .right: camera.rotate(0.25)
            case .up: camera.tilt(0.12)
            case .down: camera.tilt(-0.12)
            @unknown default: break
            }
            return
        }
        // «Вверх» на экране — к дальней стороне доски; при развороте (чёрные снизу) оси меняются местами
        let flip = vm.orientation == .black
        var row = cursor.row, file = cursor.file
        switch d {
        case .up: row += flip ? 1 : -1
        case .down: row += flip ? -1 : 1
        case .left: file += flip ? 1 : -1
        case .right: file += flip ? -1 : 1
        @unknown default: break
        }
        // Вниз с ближней линии доски — на плитки
        if d == .down, row < 0 || row > 7 { focus = .tile(1); return }
        cursor = Square(index0x88: min(7, max(0, row)) * 16 + min(7, max(0, file)))
    }

    private func pressSquare() {
        if camMode { camera.reset(to: vm.settings.cameraPreset); return }
        if reviewing { return }
        guard vm.canInteract() else {
            if vm.thinking { showToast(vm.spec.texts.thinking + "…") }
            return
        }
        if let selected = vm.selected, vm.legalTargets.contains(cursor) {
            vm.attemptMove(from: selected, to: cursor)
        } else if vm.selected == cursor {
            vm.deselect()
        } else {
            vm.select(cursor)
        }
    }

    private func toMenu() {
        if vm.mode == .online { online.leave() }
        reviewing = false
        vm.backToMenu()
    }

    private func showBanner(_ text: String) {
        bannerToken += 1
        let token = bannerToken
        banner = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if bannerToken == token { banner = nil } }
    }

    private func showToast(_ text: String) {
        withAnimation(TVStyle.popFast) { toast = text }
        let t = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { if toast == t { withAnimation(.easeOut(duration: 0.3)) { toast = nil } } }
    }

    // MARK: Окна

    private func confirmOverlay(_ kind: ConfirmKind) -> some View {
        let text: (String, String, String)
        switch kind {
        case .newGame: text = (L("Начать новую партию?"), L("Текущая будет потеряна."), L("Начать"))
        case .menu: text = (L("Выйти в меню?"), L("Текущая партия будет потеряна."), L("Выйти"))
        case .leaveOnline: text = (L("Выйти из сетевой партии?"), L("Это засчитается как поражение."), L("Выйти"))
        case .resign:
            text = vm.mode == .pvp ? (L("{name} сдаётся?", ["name": vm.nameFor(vm.turn)]), L("Партия закончится победой соперника."), L("Сдаться"))
                                   : (L("Сдаться и признать поражение?"), L("Партия будет записана как проигрыш."), L("Сдаться"))
        }
        return TVModal(palette: palette, width: 860) {
            Text(text.0).font(TVFont.display(vm.theme, 44, 900)).multilineTextAlignment(.center)
            Text(text.1).font(TVFont.ui(28, 700)).foregroundStyle(palette.textDim).multilineTextAlignment(.center)
            HStack(spacing: 24) {
                Button(L("Отмена")) { confirm = nil }.buttonStyle(TVButtonStyle(kind: .secondary, palette: palette))
                Button(text.2) {
                    confirm = nil
                    switch kind {
                    case .newGame: vm.newGame()
                    case .menu, .leaveOnline: toMenu()
                    case .resign: vm.resign()
                    }
                }
                .buttonStyle(TVButtonStyle(kind: .primary, palette: palette))
            }
            .padding(.top, 8)
        }
    }

    private var pauseMenu: some View {
        func item(_ icon: String, _ title: String, enabled: Bool = true, kind: TVButtonKind = .secondary, keepOpen: Bool = false, _ action: @escaping () -> Void) -> some View {
            Button {
                if !keepOpen { showMenu = false }
                action()
            } label: {
                HStack(spacing: 14) { Image(systemName: icon).font(.system(size: 30, weight: .bold)); Text(title).font(TVFont.ui(30, 900)) }
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(TVButtonStyle(kind: kind, palette: palette))
            .disabled(!enabled)
        }
        return TVModal(palette: palette, width: 1100) {
            Text(L("Пауза")).font(TVFont.display(vm.theme, 48, 900))
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    item("play.fill", L("Продолжить"), kind: .primary) {}
                    item("plus.magnifyingglass", L("Ближе"), keepOpen: true) { camera.zoom(0.8) }
                    item("minus.magnifyingglass", L("Дальше"), keepOpen: true) { camera.zoom(1.25) }
                }
                HStack(spacing: 18) {
                    item("camera.viewfinder", L("Ракурс"), keepOpen: true) { vm.cycleCamera(); showToast(vm.settings.cameraPreset.label) }
                    item("video.fill", L("Камера")) { setCamMode(true) }
                    item("arrow.up.arrow.down", L("Развернуть")) { vm.flipBoard() }
                }
                HStack(spacing: 18) {
                    item("arrow.uturn.backward", L("Отменить"), enabled: vm.canUndo() && !isOnline) { vm.undo() }
                    item("arrow.clockwise", L("Заново"), enabled: !isOnline) { confirm = .newGame }
                    item("flag.fill", L("Сдаться"), enabled: vm.gameOver == nil) { confirm = .resign }
                }
                HStack(spacing: 18) {
                    item("gearshape.fill", L("Настройки")) { showSettings = true }
                    item("house.fill", L("В главное меню")) { toMenu() }
                }
            }
        }
    }

    private var promotionOverlay: some View {
        let color = vm.turn
        return TVModal(palette: palette, width: 1100) {
            Text(L("Во что превратить пешку?")).font(TVFont.display(vm.theme, 44, 900))
            HStack(spacing: 24) {
                ForEach([PieceKind.queen, .rook, .bishop, .knight], id: \.self) { k in
                    Button { vm.resolvePromotion(k) } label: {
                        VStack(spacing: 8) {
                            if let img = TVSprites.image(vm.theme, color, k, size: 240) { Image(uiImage: img).resizable().frame(width: 150, height: 150) }
                            Text(vm.spec.pieceNames.name(for: color, kind: k)).font(TVFont.ui(24, 900)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(width: 200, height: 220)
                        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white.opacity(0.07)))
                    }
                    .buttonStyle(TVCardButtonStyle(accent: palette.accent, radius: 28))
                }
            }
        }
    }
}

// MARK: - Карточка игрока (.player-card)

private struct TVPlayerCard: View {
    @ObservedObject var vm: ChessGameViewModel
    let color: PieceColor
    let palette: TVStyle.Palette

    var body: some View {
        let turn = vm.turn == color && vm.gameOver == nil
        let me = vm.mode != .pvp && color == vm.humanColor
        let side = vm.spec.sideName[color] ?? ""
        let (lost, adv) = captured()
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(LinearGradient(colors: [palette.accent.opacity(0.35), palette.accent2.opacity(0.25)], startPoint: .top, endPoint: .bottom))
                if let img = TVSprites.image(vm.theme, color, .king, size: 200) {
                    Image(uiImage: img).resizable().frame(width: 84, height: 84)
                }
            }
            .frame(width: 92, height: 92)
            .overlay(Circle().strokeBorder(turn ? palette.accent : .white.opacity(0.15), lineWidth: 3))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    Text(vm.nameFor(color)).font(TVFont.ui(28, 900)).lineLimit(1).foregroundStyle(.white)
                    if turn && vm.thinking && vm.mode == .pve && color != vm.humanColor { TVThinkingDots(color: palette.accent) }
                }
                Text([side.isEmpty || side == vm.nameFor(color) ? nil : side, color == .white ? L("белые") : L("чёрные"), me ? L("это ты") : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(TVFont.ui(19, 700)).foregroundStyle(palette.textDim).lineLimit(1)
                HStack(spacing: -10) {
                    // Фигуры соперника, которые срубил этот игрок
                    ForEach(Array(lost.enumerated()), id: \.offset) { _, k in
                        if let img = TVSprites.image(vm.theme, color.other, k, size: 96) { Image(uiImage: img).resizable().frame(width: 36, height: 36) }
                    }
                    if adv > 0 { Text("+\(adv)").font(TVFont.ui(20, 900)).foregroundStyle(palette.accent).padding(.leading, 16) }
                }
                .frame(height: 36, alignment: .leading)
                .animation(TVStyle.popFast, value: lost.count)
            }
            if let c = vm.clockSeconds, turn {
                Text("\(c / 60):\(String(format: "%02d", c % 60))")
                    .font(TVFont.ui(36, 900).monospacedDigit())
                    .foregroundStyle(c <= 10 ? Color(hex: 0xF87171) : .white)
            }
        }
        .padding(.leading, 14).padding(.trailing, 24).padding(.vertical, 12)
        .frame(width: 520, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(turn ? palette.accent : palette.border, lineWidth: turn ? 4 : 2))
        .shadow(color: turn ? palette.glow : .black.opacity(0.3), radius: turn ? 22 : 14, y: 6)
        .scaleEffect(turn ? 1.03 : 1)
        .animation(TVStyle.pop, value: turn)
    }

    /// Срубленные этим игроком фигуры соперника (по убыванию ценности) и перевес в материале.
    private func captured() -> ([PieceKind], Int) {
        let initial: [PieceKind: Int] = [.queen: 1, .rook: 2, .bishop: 2, .knight: 2, .pawn: 8]
        let value: [PieceKind: Int] = [.queen: 9, .rook: 5, .bishop: 3, .knight: 3, .pawn: 1]
        var count: [PieceColor: [PieceKind: Int]] = [.white: [:], .black: [:]]
        for row in vm.board { for p in row { if let p { count[p.color]![p.kind, default: 0] += 1 } } }
        var lost: [PieceKind] = []
        for k in [PieceKind.queen, .rook, .bishop, .knight, .pawn] {
            lost += Array(repeating: k, count: max(0, (initial[k] ?? 0) - (count[color.other]?[k] ?? 0)))
        }
        func material(_ c: PieceColor) -> Int { (count[c] ?? [:]).reduce(0) { $0 + (value[$1.key] ?? 0) * $1.value } }
        return (lost, max(0, material(color) - material(color.other)))
    }
}

/// Три прыгающие точки «думает» (.thinking-dots).
private struct TVThinkingDots: View {
    let color: Color
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 6) {
                ForEach(0..<3) { i in
                    Circle().fill(color).frame(width: 10, height: 10)
                        .offset(y: -6 * max(0, sin((t * 2 * .pi / 1.2) - Double(i) * 0.6)))
                }
            }
        }
    }
}

/// Баннер «Шах!/Мат!» над доской: вылетает с пружиной и растворяется (bannerPop 1,5 с).
private struct TVBanner: View {
    let text: String
    let palette: TVStyle.Palette
    @State private var phase = 0
    var body: some View {
        Text(text)
            .font(.system(size: 120, weight: .black, design: .rounded))
            .foregroundStyle(LinearGradient(colors: [.white, palette.accent3], startPoint: .top, endPoint: .bottom))
            .shadow(color: palette.accent2.opacity(0.9), radius: 30)
            .shadow(color: .black.opacity(0.6), radius: 8, y: 6)
            .scaleEffect(phase == 0 ? 0.4 : phase == 1 ? 1 : 1.12)
            .rotationEffect(.degrees(phase == 0 ? -8 : 0))
            .opacity(phase == 2 ? 0 : phase == 0 ? 0 : 1)
            .onAppear {
                withAnimation(TVStyle.pop) { phase = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { withAnimation(.easeIn(duration: 0.4)) { phase = 2 } }
            }
    }
}

// MARK: - Окно итога (.result-card)

private struct TVResultView: View {
    @ObservedObject var vm: ChessGameViewModel
    let info: GameOverInfo
    let earned: Int
    @ObservedObject var online: TVOnline
    var onReview: () -> Void
    var onMenu: () -> Void
    @State private var spin = false
    @State private var shown = false
    @State private var typed = 0
    @State private var float = false

    private var palette: TVStyle.Palette { TVStyle.palette(vm.theme) }

    private var outcome: (title: String, sub: String, win: Bool) {
        let t = vm.spec.texts
        guard let w = info.winner else { return (t.drawTitle, info.reasonText, false) }
        if vm.mode == .pvp { return (t.pvpWinTitle, t.pvpWinSub(vm.nameFor(w)), true) }
        let won = w == vm.humanColor
        let reason = info.kind == .checkmate ? "" : " (\(info.reasonText.lowercased()))"
        return won ? (t.winTitle, t.winSub + reason, true) : (t.loseTitle, t.loseSub + reason, false)
    }

    var body: some View {
        let o = outcome
        let winner = info.winner ?? .white
        TVModal(palette: palette, width: 1060) {
            ZStack {
                if o.win {
                    // Лучи за победителем
                    ForEach(0..<12) { i in
                        Capsule().fill(LinearGradient(colors: [palette.accent.opacity(0.5), .clear], startPoint: .bottom, endPoint: .top))
                            .frame(width: 26, height: 190).offset(y: -95).rotationEffect(.degrees(Double(i) * 30))
                    }
                    .rotationEffect(.degrees(spin ? 360 : 0))
                }
                HStack(spacing: -30) {
                    if let img = TVSprites.image(vm.theme, winner, .king, size: 300) {
                        Image(uiImage: img).resizable().frame(width: 200, height: 200)
                            .offset(y: float ? -10 : 6)
                    }
                    if info.winner != nil, let img = TVSprites.image(vm.theme, winner.other, .king, size: 300) {
                        Image(uiImage: img).resizable().frame(width: 150, height: 150)
                            .rotationEffect(.degrees(shown ? 82 : 0), anchor: .bottom)
                            .offset(x: 20, y: 40).opacity(0.85)
                    }
                }
            }
            .frame(height: 230)

            // Заголовок по буквам
            HStack(spacing: 0) {
                ForEach(Array(o.title.enumerated()), id: \.offset) { i, ch in
                    Text(String(ch))
                        .font(TVFont.display(vm.theme, 64, 900))
                        .foregroundStyle(LinearGradient(colors: [.white, palette.accent3], startPoint: .top, endPoint: .bottom))
                        .offset(y: shown ? 0 : 40).opacity(shown ? 1 : 0)
                        .animation(TVStyle.pop.delay(0.25 + Double(i) * 0.035), value: shown)
                }
            }
            Text(String(o.sub.prefix(typed)))
                .font(TVFont.ui(28, 700)).foregroundStyle(palette.textDim).multilineTextAlignment(.center)
                .frame(minHeight: 76, alignment: .top)

            if let st = vm.gameStats {
                HStack(spacing: 14) {
                    chip("♟ " + L("Ходов: {n}", ["n": "\((st.plyCount + 1) / 2)"]))
                    chip("⏱ \(st.seconds / 60):\(String(format: "%02d", st.seconds % 60))")
                    if let d = st.difficulty { chip(L("Уровень: {n}", ["n": d.title])) }
                    if earned > 0 { chip(L("🏆 +{n} очк.", ["n": "\(earned)"])) }
                }
                .opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.4).delay(0.6), value: shown)
            }

            HStack(spacing: 22) {
                if vm.mode == .online {
                    if online.canRematch { Button(L("Реванш")) { online.requestRematch() }.buttonStyle(TVButtonStyle(kind: .primary, palette: palette)) }
                } else {
                    Button(vm.mode == .pvp ? L("Реванш") : L("Сыграть ещё")) { vm.newGame() }.buttonStyle(TVButtonStyle(kind: .primary, palette: palette))
                }
                Button(L("Посмотреть доску"), action: onReview).buttonStyle(TVButtonStyle(kind: .secondary, palette: palette))
                Button(L("В меню"), action: onMenu).buttonStyle(TVButtonStyle(kind: .ghost, palette: palette))
            }
            .padding(.top, 6)
            if vm.mode == .online, let h = online.rematchHint { Text(h).font(TVFont.ui(22, 700)).foregroundStyle(palette.textDim) }
        }
        .onAppear {
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { float = true }
            withAnimation(.easeIn(duration: 0.6).delay(0.3)) { shown = true }
            let total = o.sub.count
            for i in 0...total {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(i) * 0.022) { typed = i }
            }
        }
    }

    private func chip(_ s: String) -> some View {
        Text(s).font(TVFont.ui(22, 900)).foregroundStyle(.white)
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(Capsule().fill(Color.white.opacity(0.1)))
            .overlay(Capsule().strokeBorder(palette.border, lineWidth: 2))
    }
}

/// Поверхность доски не должна рисовать стандартную рамку фокуса tvOS поверх сцены.
struct TVBoardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
    }
}

/// Совместимость: простое окно со списком кнопок (используется лобби сетевой игры).
struct TVOverlay<Content: View>: View {
    let title: String
    var palette: TVStyle.Palette = TVStyle.palette(nil)
    @ViewBuilder let content: Content

    var body: some View {
        TVModal(palette: palette) {
            Text(title).font(TVFont.logo(40, 900)).multilineTextAlignment(.center)
            content.buttonStyle(TVButtonStyle(kind: .secondary, palette: palette))
        }
    }
}

// MARK: - Сенсорная панель пульта → камера

/// Палец на сенсорной панели Siri Remote вращает (по горизонтали) и наклоняет (по вертикали) камеру.
/// Абсолютные координаты касания (reportsAbsoluteDpadValues) — сдвиг между кадрами; после отрыва пальца
/// вид продолжает плавно поворачиваться по инерции и останавливается.
final class TVTouchCamera {
    var camera: CameraController?
    var enabled = false { didSet { last = nil; if !enabled { vel = .zero } } }
    private var last: CGPoint?
    private var vel = CGPoint.zero
    private var link: CADisplayLink?
    private var lastAnalog = Date.distantPast
    private var observer: NSObjectProtocol?

    /// Палец был на панели только что — шаговые команды стрелок в это время не нужны.
    var recentlyActive: Bool { Date().timeIntervalSince(lastAnalog) < 0.5 }

    func start() {
        GCController.controllers().forEach(hook)
        observer = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
            if let c = n.object as? GCController { self?.hook(c) }
        }
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate(); link = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        GCController.controllers().forEach { $0.microGamepad?.dpad.valueChangedHandler = nil }
    }

    private func hook(_ c: GCController) {
        guard let pad = c.microGamepad else { return }
        pad.reportsAbsoluteDpadValues = true
        pad.allowsRotation = false
        pad.dpad.valueChangedHandler = { [weak self] _, x, y in self?.touch(CGFloat(x), CGFloat(y)) }
    }

    private func touch(_ x: CGFloat, _ y: CGFloat) {
        guard enabled else { last = nil; return }
        if x == 0 && y == 0 { last = nil; return }   // палец убран
        lastAnalog = Date()
        let p = CGPoint(x: x, y: y)
        if let l = last {
            let d = CGPoint(x: p.x - l.x, y: p.y - l.y)
            apply(d)
            vel = CGPoint(x: vel.x * 0.5 + d.x * 0.5, y: vel.y * 0.5 + d.y * 0.5)
        } else {
            vel = .zero
        }
        last = p
    }

    private func apply(_ d: CGPoint) {
        camera?.rotate(Float(d.x) * 1.7)
        camera?.tilt(Float(d.y) * 0.75)
    }

    @objc private func tick() {
        guard enabled, last == nil, abs(vel.x) + abs(vel.y) > 0.0008 else { return }
        apply(vel)
        vel = CGPoint(x: vel.x * 0.9, y: vel.y * 0.9)
    }
}
