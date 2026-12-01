import Foundation
import Combine

enum GameMode { case pve, pvp, online }
enum ColorChoice: String { case white, black, random }
enum Difficulty: String, CaseIterable, Identifiable {
    case easy, medium, hard
    var id: String { rawValue }
    var title: String {
        switch self {
        case .easy: return L("Лёгкий")
        case .medium: return L("Средний")
        case .hard: return L("Тяжёлый")
        }
    }
    var engineKey: String { rawValue }
}

enum AppScreen { case menu, pveSetup, pvpSetup, game }

enum GameOverKind { case checkmate, stalemate, insufficientMaterial, threefold, fiftyMove, resign, timeout, left }

struct GameOverInfo {
    var kind: GameOverKind
    var winner: PieceColor?       // nil при ничьей
    var reasonText: String
}

/// События, которые озвучивает диктор (реплики вселенной из js/themes.js, комментарии к ходам).
enum NarrationEvent {
    case start, check, win, lose, draw, resignWin, resignLose, pvpWin(String)
    case move(ChessEngine.AppliedMove, isCheck: Bool)
}

/// Протокол озвучки/звука — заглушка на будущую фазу (AVFoundation / AVSpeechSynthesizer).
protocol SoundAnnouncing {
    func setTheme(_ key: ThemeKey)
    func playEffect(_ name: String)
    func say(_ text: String, rate: Double, pitch: Double)
    var soundEnabled: Bool { get set }
    var voiceEnabled: Bool { get set }
}

/// Заглушка озвучки: ничего не воспроизводит, только хранит состояние тумблеров.
final class NoopAnnouncer: SoundAnnouncing {
    var soundEnabled: Bool = true
    var voiceEnabled: Bool = true
    func setTheme(_ key: ThemeKey) { }
    func playEffect(_ name: String) { }
    func say(_ text: String, rate: Double, pitch: Double) { }
}

/// Настройки, аналогичные chess-app.js: кинорежим, спецэффекты взятия, звук, голос.
struct GameSettings {
    var cinematic: Bool = true
    var captureFx: Bool = true
    var sound: Bool = true
    var voice: Bool = true
    var autoFlip: Bool = false
    var cameraPreset: CameraPreset = .normal
}

enum CameraPreset: String, CaseIterable {
    case normal, top, low
    var label: String {
        switch self {
        case .normal: return L("Обычный ракурс")
        case .top: return L("Вид сверху")
        case .low: return L("Кинематографичный ракурс")
        }
    }
}

/// Запись в истории партии для панели ходов.
struct MoveRecord: Identifiable {
    let id = UUID()
    let number: Int
    let whiteSAN: String?
    let blackSAN: String?
}

/// Статистика партии для экрана результата.
struct GameStats {
    var plyCount: Int
    var seconds: Int
    var difficulty: Difficulty?
}

/// Центральная модель состояния партии — аналог ChessApp (js/chess-app.js), но без DOM:
/// режимы pvp/pve, выбор цвета, выбор темы, отмена хода, конец партии, статистика, настройки.
@MainActor
final class ChessGameViewModel: ObservableObject {

    // ---------- Публичное состояние для SwiftUI ----------
    @Published var screen: AppScreen = .menu
    @Published var theme: ThemeKey = .classic {
        didSet { announcer.setTheme(theme) }
    }
    @Published var mode: GameMode = .pve
    @Published var difficulty: Difficulty = .medium
    @Published var colorChoice: ColorChoice = .white
    @Published var humanColor: PieceColor = .white
    @Published var orientation: PieceColor = .white
    /// Пусто — значит «Игрок»/«Player» на текущем языке (подсказка в поле и L("Игрок") в партии).
    @Published var playerName: String = ""
    @Published var whiteName: String = L("Белые")
    @Published var blackName: String = L("Чёрные")

    @Published var board: [[Piece?]] = []
    @Published var turn: PieceColor = .white
    @Published var selected: Square? = nil
    @Published var legalTargets: [Square] = []
    @Published var lastMove: (from: Square, to: Square)? = nil
    @Published var checkSquare: Square? = nil

    @Published var thinking: Bool = false
    @Published var busy: Bool = false
    @Published var statusText: String = ""
    @Published var moveHistory: [MoveRecord] = []
    @Published var gameOver: GameOverInfo? = nil
    @Published var gameStats: GameStats? = nil
    @Published var pendingPromotion: (from: Square, to: Square)? = nil

    @Published var settings = GameSettings() {
        didSet {
            announcer.soundEnabled = settings.sound
            announcer.voiceEnabled = settings.voice
        }
    }

    var announcer: SoundAnnouncing = SoundEngine()
    /// Диктор вселенной (tvOS): возвращает true, если фраза произнесена и старую реплику не нужно озвучивать.
    var narrate: ((NarrationEvent, ThemeKey) -> Bool)?

    // ---------- Сетевая партия (используется Apple TV; iOS играет онлайн через веб-слой) ----------
    /// Отправка сообщения сопернику (подставляет сетевой слой).
    var netSend: (([String: Any]) -> Void)?
    /// Раунд партии (растёт при реванше) — сообщения чужого раунда отбрасываются.
    var netRound = 0
    /// Секунд на ход; 0 — часов нет.
    var moveTimeLimit = 0
    /// Оставшиеся секунды на ход у того, чей сейчас ход (nil — часы не идут).
    @Published var clockSeconds: Int? = nil
    private var clockTask: Task<Void, Never>? = nil

    private var game = ChessEngine()
    private var aiEngine = ChessEngine()
    private var startedAt: Date = Date()
    private var aiTask: Task<Void, Never>? = nil
    private var impactTask: Task<Void, Never>? = nil
    private var busyTask: Task<Void, Never>? = nil

    /// Ход анимируется на сцене: следующий ход (и компьютера тоже) ждёт конца анимации.
    private func beginMotion() {
        busy = true
        busyTask?.cancel()
        busyTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)   // страховка, если сцена не ответит
            if !Task.isCancelled { self?.busy = false }
        }
    }

    /// Сцена закончила анимацию хода.
    func motionFinished() {
        busyTask?.cancel()
        DispatchQueue.main.async { [weak self] in self?.busy = false }
    }
    private var sanHistory: [String] = []

    var spec: ThemeSpec { ThemeLibrary.spec(for: theme) }

    // ---------- Запуск партии ----------

    func startGame(mode: GameMode, difficulty: Difficulty? = nil) {
        self.mode = mode
        if let d = difficulty { self.difficulty = d }
        aiTask?.cancel()
        game = ChessEngine()
        game.setPosition(fen: nil, moves: [])
        sanHistory = []
        gameOver = nil
        gameStats = nil
        selected = nil
        legalTargets = []
        lastMove = nil
        checkSquare = nil
        busy = false
        thinking = false
        startedAt = Date()

        if mode == .pve {
            switch colorChoice {
            case .white: humanColor = .white
            case .black: humanColor = .black
            case .random: humanColor = Bool.random() ? .white : .black
            }
            orientation = humanColor
            if humanColor == .white {
                whiteName = playerName.isEmpty ? L("Игрок") : playerName
                blackName = L("Компьютер") + " · \(difficultyTitleForNames())"
            } else {
                blackName = playerName.isEmpty ? L("Игрок") : playerName
                whiteName = L("Компьютер") + " · \(difficultyTitleForNames())"
            }
        } else if mode == .online {
            // humanColor/orientation/имена уже выставил startOnlineGame
        } else {
            humanColor = .white
            orientation = .white
        }

        screen = .game
        refreshBoard()
        updateStatus()
        announcer.playEffect("start")
        if narrate?(.start, theme) != true { announcer.say(spec.voice.start, rate: spec.voice.rate, pitch: spec.voice.pitch) }

        if isAITurn() { scheduleAIMove(after: 1.2) }
    }

    private func difficultyTitleForNames() -> String { difficulty.title }

    /// Старт сетевой партии: цвет и лимит времени уже согласованы по `hello`.
    func startOnlineGame(myColor: PieceColor, myName: String, oppName: String, moveTime: Int, round: Int) {
        humanColor = myColor
        orientation = myColor
        whiteName = myColor == .white ? myName : oppName
        blackName = myColor == .white ? oppName : myName
        netRound = round
        moveTimeLimit = moveTime
        startGame(mode: .online)
        startClock()
    }

    /// Ход соперника по сети. Возвращает false, если ход не подошёл (не очередь соперника / не тот номер).
    @discardableResult
    func receiveMove(from: String, to: String, promotion: String?, ply: Int) -> Bool {
        guard mode == .online, gameOver == nil, turn != humanColor, ply == sanUciHistory.count + 1,
              let f = Square(name: from), let t = Square(name: to) else { return false }
        guard let applied = game.applyMove(from: f, to: t, promotion: promotion.flatMap { PieceKind.fromLetter($0) }) else { return false }
        selected = nil
        legalTargets = []
        lastMove = (applied.from, applied.to)
        recordSAN(applied)
        playMoveAudio(from: applied.from, to: applied.to, applied: applied)
        afterMove(applied)
        return true
    }

    /// Конец сетевой партии по решению сети (сдача, время, выход соперника).
    func endOnline(winner: PieceColor?, kind: GameOverKind, text: String) {
        guard mode == .online, gameOver == nil else { return }
        finishGame(forced: GameOverInfo(kind: kind, winner: winner, reasonText: text))
    }

    // ---------- Часы на ход ----------

    private func startClock() {
        clockTask?.cancel()
        clockSeconds = nil
        guard mode == .online, moveTimeLimit > 0, gameOver == nil else { return }
        let deadline = Date().addingTimeInterval(Double(moveTimeLimit))
        let clockColor = turn
        let round = netRound
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.gameOver == nil else { return }
                let left = deadline.timeIntervalSinceNow
                self.clockSeconds = max(0, Int(ceil(left)))
                if left <= 0 {
                    if clockColor == self.humanColor {
                        // своё время вышло — признаём сразу
                        self.netSend?(["t": "timeout", "r": round])
                        self.endOnline(winner: self.humanColor.other, kind: .timeout, text: L("Время вышло"))
                        return
                    } else if left < -5 {
                        // у соперника вышло время и 5 с запаса на задержку сети тоже
                        self.netSend?(["t": "flag", "r": round])
                        self.endOnline(winner: self.humanColor, kind: .timeout, text: L("У соперника вышло время"))
                        return
                    }
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
    }

    // ---------- Выбор темы ----------

    func chooseTheme(_ key: ThemeKey) {
        guard key != theme else { return }
        theme = key
        if mode == .pve, screen == .game {
            if humanColor == .white {
                blackName = L("Компьютер") + " · \(difficultyTitleForNames())"
            } else {
                whiteName = L("Компьютер") + " · \(difficultyTitleForNames())"
            }
        }
    }

    // ---------- Запрос состояния ----------

    func isHumanTurn() -> Bool { mode == .pvp || turn == humanColor }   // online: только свой цвет
    func isAITurn() -> Bool { mode == .pve && gameOver == nil && turn != humanColor }
    func canInteract() -> Bool { gameOver == nil && !thinking && !busy && pendingPromotion == nil && isHumanTurn() }

    func canUndo() -> Bool {
        guard pendingPromotion == nil, game.halfMoveCount > 0 else { return false }
        if mode == .pve, turn == humanColor, game.halfMoveCount < 2 { return false }
        return true
    }

    // ---------- Взаимодействие с доской ----------

    func select(_ square: Square) {
        guard canInteract() else { return }
        guard let piece = pieceAt(square), piece.color == turn else {
            if selected != nil { deselect() }
            return
        }
        selected = square
        legalTargets = game.legalDestinations(from: square).map { $0.to }
        announcer.playEffect("select")
    }

    func deselect() {
        selected = nil
        legalTargets = []
    }

    /// Попытка хода. Если требуется выбор фигуры при превращении — откладывает до вызова resolvePromotion.
    func attemptMove(from: Square, to: Square) {
        guard canInteract() else { return }
        let destinations = game.legalDestinations(from: from)
        guard destinations.contains(where: { $0.to == to }) else {
            announcer.playEffect("illegal")
            return
        }
        let needsPromotion = destinations.contains { $0.to == to && $0.promotion != nil }
        if needsPromotion {
            pendingPromotion = (from, to)
            return
        }
        commitMove(from: from, to: to, promotion: nil)
    }

    func resolvePromotion(_ kind: PieceKind?) {
        guard let pending = pendingPromotion else { return }
        pendingPromotion = nil
        guard let kind else { deselect(); return }
        commitMove(from: pending.from, to: pending.to, promotion: kind)
    }

    private func commitMove(from: Square, to: Square, promotion: PieceKind?) {
        guard let applied = game.applyMove(from: from, to: to, promotion: promotion) else {
            announcer.playEffect("illegal")
            return
        }
        selected = nil
        legalTargets = []
        lastMove = (from, to)
        recordSAN(applied)
        if mode == .online {
            netSend?(["t": "move", "r": netRound, "ply": sanUciHistory.count, "from": from.name, "to": to.name,
                      "promotion": applied.promotion.map { $0.letter } ?? NSNull()])
        }
        beginMotion()
        playMoveAudio(from: from, to: to, applied: applied)
        afterMove(applied)
    }

    /// Звук хода: старт движения (ход, рокировка, превращение), кинорежим — «whoosh»,
    /// удар при взятии — в момент контакта фигур, как onStart/onImpact в js/chess-app.js.
    private func playMoveAudio(from: Square, to: Square, applied: ChessEngine.AppliedMove) {
        if applied.promotion != nil {
            announcer.playEffect("promote")
        } else if applied.isCastle {
            announcer.playEffect("castle")
        } else {
            announcer.playEffect("move")
        }
        if settings.cinematic { announcer.playEffect("whoosh") }
        if applied.capturedKind != nil || applied.isEnPassant {
            let total = MotionTiming.duration(from: from, to: to, cinematic: settings.cinematic)
            scheduleImpactAudio(after: total * 1.3)   // запасной таймер; обычно удар приходит сигналом сцены
        }
    }

    /// Сигнал из сцены: фигуры соприкоснулись — играем удар точно в этот момент.
    func sceneImpact() { scheduleImpactAudio(after: 0) }

    /// Удар «hit» в момент контакта; при captureFx — звук эффекта взятия темы (как в вебе).
    private func scheduleImpactAudio(after delay: Double) {
        impactTask?.cancel()
        let captureFx = settings.captureFx
        let currentTheme = theme
        impactTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.announcer.playEffect("hit")
            guard captureFx else { return }
            self.announcer.playEffect("impact")
            let fx: String
            var follow: String? = nil
            switch currentTheme {
            case .classic: fx = "shatter"
            case .cars: fx = "boom"
            case .hospital: fx = "zap"; follow = "pop"
            case .hockey: fx = "boards"; follow = "poof"
            case .magic: fx = ""; follow = "smash"   // удар, жертва отъезжает — и разлетается камнями
            }
            if !fx.isEmpty { self.announcer.playEffect(fx) }
            if let follow {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                self.announcer.playEffect(follow)
            }
        }
    }

    private func afterMove(_ applied: ChessEngine.AppliedMove? = nil) {
        refreshBoard()
        turn = game.turn
        if settings.autoFlip, mode == .pvp { orientation = turn }
        if game.isGameOver() {
            finishGame()
            return
        }
        if game.isInCheck() {
            checkSquare = game.findKingSquare(turn)
            announcer.playEffect("check")
            let commented = applied.map { narrate?(.move($0, isCheck: true), theme) == true } ?? false
            if !commented, narrate?(.check, theme) != true {
                announcer.say(spec.voice.check, rate: spec.voice.rate, pitch: spec.voice.pitch)
            }
        } else {
            checkSquare = nil
            if let applied { _ = narrate?(.move(applied, isCheck: false), theme) }
        }
        updateStatus()
        if mode == .online { startClock() }
        if isAITurn() { scheduleAIMove(after: 0.3) }
    }

    // ---------- Компьютер ----------

    private func scheduleAIMove(after delay: Double) {
        thinking = true
        updateStatus()
        let movesSoFar = sanUciHistory
        let level = difficulty.engineKey
        aiTask?.cancel()
        aiTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            if Task.isCancelled { return }
            let result = await Task.detached(priority: .userInitiated) { [aiEngine] in
                aiEngine.search(fen: nil, moves: movesSoFar, level: level)
            }.value
            if Task.isCancelled { return }
            // Ждём, пока доиграет анимация хода игрока
            while self.busy, !Task.isCancelled { try? await Task.sleep(nanoseconds: 80_000_000) }
            if Task.isCancelled { return }
            await MainActor.run {
                self.thinking = false
                guard let result else { return }
                guard let applied = self.game.applyMove(
                    from: Square(name: result.from) ?? Square(index0x88: 0),
                    to: Square(name: result.to) ?? Square(index0x88: 0),
                    promotion: result.promotion.flatMap { PieceKind.fromLetter($0) }
                ) else { return }
                self.lastMove = (applied.from, applied.to)
                self.recordSAN(applied)
                self.beginMotion()
                self.playMoveAudio(from: applied.from, to: applied.to, applied: applied)
                self.afterMove(applied)
            }
        }
    }

    private var sanUciHistory: [String] = []

    private func recordSAN(_ applied: ChessEngine.AppliedMove) {
        sanUciHistory.append(applied.uci)
        let moveNumber = (sanUciHistory.count + 1) / 2
        let text = simpleSAN(applied)
        if applied.movedColor == .white {
            moveHistory.append(MoveRecord(number: moveNumber, whiteSAN: text, blackSAN: nil))
        } else {
            if let last = moveHistory.last, last.blackSAN == nil, last.number == moveNumber {
                moveHistory[moveHistory.count - 1] = MoveRecord(number: moveNumber, whiteSAN: last.whiteSAN, blackSAN: text)
            } else {
                moveHistory.append(MoveRecord(number: moveNumber, whiteSAN: nil, blackSAN: text))
            }
        }
    }

    /// Упрощённая запись хода (не полная SAN-нотация с разрешением неоднозначностей —
    /// это можно доработать позже; формат: Кре2, Фd8=Ф, 0-0 и т.п.).
    private func simpleSAN(_ applied: ChessEngine.AppliedMove) -> String {
        if applied.isCastle {
            let o = Lang.isEn ? "O" : "0"
            return applied.to.file > applied.from.file ? "\(o)-\(o)" : "\(o)-\(o)-\(o)"
        }
        let letters: [PieceKind: String] = Lang.isEn ? [.king: "K", .queen: "Q", .rook: "R", .bishop: "B", .knight: "N", .pawn: ""]
            : [.king: "Кр", .queen: "Ф", .rook: "Л", .bishop: "С", .knight: "К", .pawn: ""]
        var s = (letters[applied.movedKind] ?? "")
        if applied.capturedKind != nil || applied.isEnPassant { s += "x" }
        s += applied.to.name
        if let promo = applied.promotion {
            s += "=" + (letters[promo] ?? "Q")
        }
        return s
    }

    // ---------- Отмена хода ----------

    func undo() {
        guard canUndo(), mode != .online else { return }
        aiTask?.cancel()
        thinking = false
        var n = 1
        if mode == .pve, turn == humanColor { n = 2 }
        for _ in 0..<n {
            game.undoHalfMove()
            if !sanUciHistory.isEmpty { sanUciHistory.removeLast() }
        }
        // Перестроить историю ходов панели заново из UCI, проще — отбросить последние записи.
        rebuildHistoryDisplay(afterUndoCount: n)
        gameOver = nil
        busy = false
        selected = nil
        legalTargets = []
        refreshBoard()
        turn = game.turn
        checkSquare = game.isInCheck() ? game.findKingSquare(turn) : nil
        updateStatus()
    }

    private func rebuildHistoryDisplay(afterUndoCount n: Int) {
        var remaining = n
        while remaining > 0, !moveHistory.isEmpty {
            let last = moveHistory[moveHistory.count - 1]
            if last.blackSAN != nil {
                moveHistory[moveHistory.count - 1] = MoveRecord(number: last.number, whiteSAN: last.whiteSAN, blackSAN: nil)
            } else {
                moveHistory.removeLast()
            }
            remaining -= 1
        }
    }

    // ---------- Разворот доски / камера ----------

    func flipBoard() { orientation = orientation.other }

    func cycleCamera() {
        let all = CameraPreset.allCases
        let idx = all.firstIndex(of: settings.cameraPreset) ?? 0
        settings.cameraPreset = all[(idx + 1) % all.count]
    }

    // ---------- Сдача и конец партии ----------

    func resign() {
        guard gameOver == nil else { return }
        aiTask?.cancel()
        if mode == .online { netSend?(["t": "resign"]) }
        let who = mode == .pve || mode == .online ? humanColor : turn
        finishGame(forced: GameOverInfo(kind: .resign, winner: who.other, reasonText: L("Сдача")))
    }

    private func finishGame(forced: GameOverInfo? = nil) {
        let result: GameOverInfo
        if let forced {
            result = forced
        } else if game.isCheckmate() {
            result = GameOverInfo(kind: .checkmate, winner: turn.other, reasonText: L("Мат"))
        } else if game.isStalemate() {
            result = GameOverInfo(kind: .stalemate, winner: nil, reasonText: L("Пат"))
        } else if game.isInsufficientMaterialPublic() {
            result = GameOverInfo(kind: .insufficientMaterial, winner: nil, reasonText: L("Недостаточно фигур для мата"))
        } else if game.isThreefoldRepetition() {
            result = GameOverInfo(kind: .threefold, winner: nil, reasonText: L("Троекратное повторение позиции"))
        } else {
            result = GameOverInfo(kind: .fiftyMove, winner: nil, reasonText: L("Правило 50 ходов"))
        }
        gameOver = result
        thinking = false
        clockTask?.cancel()
        clockSeconds = nil
        deselect()
        if result.kind == .checkmate, let winner = result.winner {
            checkSquare = game.findKingSquare(winner.other)
            announcer.playEffect("mate")
        }
        updateStatus()

        let plyCount = sanUciHistory.count
        let seconds = Int(Date().timeIntervalSince(startedAt))
        gameStats = GameStats(plyCount: plyCount, seconds: seconds, difficulty: mode == .pve ? difficulty : nil)

        let outcome: String
        if result.winner == nil { outcome = "draw" }
        else if mode == .pve || mode == .online { outcome = result.winner == humanColor ? "win" : "lose" }
        else { outcome = "win" }
        announcer.playEffect(outcome)
        let winnerName = result.winner.map { nameFor($0) } ?? ""
        let won = outcome == "win"
        let ended = result.kind == .resign || result.kind == .timeout || result.kind == .left
        let event: NarrationEvent = outcome == "draw" ? .draw
            : mode == .pvp ? .pvpWin(winnerName)
            : ended ? (won ? .resignWin : .resignLose)
            : (won ? .win : .lose)
        if narrate?(event, theme) == true { return }
        let line: String
        if outcome == "draw" { line = spec.voice.draw }
        else if mode == .pvp { line = spec.voice.pvpWin(winnerName) }
        else if result.kind == .resign { line = outcome == "win" ? spec.voice.resignWin : spec.voice.resignLose }
        else { line = outcome == "win" ? spec.voice.win : spec.voice.lose }
        announcer.say(line, rate: spec.voice.rate, pitch: spec.voice.pitch)
    }

    func nameFor(_ color: PieceColor) -> String { color == .white ? whiteName : blackName }

    /// Сколько полуходов сделано в партии (номер хода в шапке экрана).
    var plyCount: Int { sanUciHistory.count }

    func newGame() { startGame(mode: mode, difficulty: difficulty) }

    func backToMenu() {
        aiTask?.cancel()
        clockTask?.cancel()
        clockSeconds = nil
        screen = .menu
    }

    // ---------- Статус-бар ----------

    private func updateStatus() {
        if let over = gameOver {
            switch over.kind {
            case .resign: statusText = L("{name} сдаётся", ["name": nameFor(over.winner?.other ?? .white)])
            case .timeout: statusText = "\(over.reasonText). " + L("Победа: {name}", ["name": nameFor(over.winner ?? .white)])
            case .left: statusText = L("Соперник вышел.") + " " + L("Победа: {name}", ["name": nameFor(over.winner ?? .white)])
            case .checkmate: statusText = "\(spec.texts.mateBanner) " + L("Победа: {name}", ["name": nameFor(over.winner ?? .white)])
            default: statusText = "\(spec.texts.drawTitle): \(over.reasonText.lowercased())"
            }
            return
        }
        if thinking {
            statusText = spec.texts.thinking + "…"
            return
        }
        if mode == .online {
            statusText = turn == humanColor ? (game.isInCheck() ? spec.texts.check : spec.texts.yourMove) : L("Ход соперника…")
        } else if mode == .pve {
            statusText = turn == humanColor ? (game.isInCheck() ? spec.texts.check : spec.texts.yourMove) : spec.texts.thinking + "…"
        } else {
            let nm = nameFor(turn)
            statusText = game.isInCheck() ? "\(spec.texts.checkBanner) " + L("{name}, спасай короля!", ["name": nm]) : L("{name}, твой ход", ["name": nm])
        }
    }

    private func pieceAt(_ square: Square) -> Piece? {
        board[square.row][square.file]
    }

    private func refreshBoard() {
        board = game.currentBoard()
        turn = game.turn
    }
}
