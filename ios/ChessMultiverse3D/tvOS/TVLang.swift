import Foundation

/// Язык Apple TV — как в вебе: по умолчанию язык системы, в настройках «Язык: Русский / English» (ключ `chess-lang`).
/// Тексты вселенных — Resources/themes.json и themes_en.json, словарь интерфейса — strings_en.json веба
/// (tools/gen_tv_themes.js) плюс надписи, которые есть только на Apple TV (TVLang.extra).
enum TVLang {
    /// Загрузить словарь и тексты вселенных текущего языка. Вызывается при запуске и после смены языка.
    static func setup() {
        var dict: [String: String] = [:]
        if let url = Bundle.main.url(forResource: "strings_en", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let web = try? JSONDecoder().decode([String: String].self, from: data) {
            dict = web
        }
        for (k, v) in extra { dict[k] = v }
        Lang.english = dict
        TVThemeTexts.reload()
        ThemeLibrary.provider = { TVThemeTexts.spec($0) }
    }

    /// Язык только что сменили: перестроенное меню снова открывает настройки.
    static var justChanged = false

    static func set(_ lang: String) {
        guard lang != Lang.current || UserDefaults.standard.string(forKey: Lang.storeKey) == nil else { return }
        justChanged = true
        UserDefaults.standard.set(lang, forKey: Lang.storeKey)
        setup()
    }

    /// Надписи только Apple TV (в вебе их нет или они другие).
    static let extra: [String: String] = [
        // Меню
        "Трёхмерные фигуры, пять вселенных, живой звук": "3D pieces, five universes, live sound",
        "Как тебя зовут?": "What's your name?",
        "Игрок": "Player",
        "Играть с компьютером": "Play the computer",
        "Играть вдвоём": "Two players",
        "По сети": "Online",
        "🏆 Доска почёта": "🏆 Hall of Fame",
        "⚙️ Настройки": "⚙️ Settings",
        "Шахматы": "Chess",
        "МУЛЬТИВСЕЛЕННАЯ": "MULTIVERSE",
        "Выбери вселенную": "Choose a universe",
        // Игра с компьютером / вдвоём
        "Игра с компьютером": "Play the computer",
        "Твой цвет": "Your color",
        "Случайно": "Random",
        "Сложность — нажми, чтобы начать": "Difficulty — press to start",
        "Для новичков: думает на ход вперёд и иногда зевает фигуры": "For beginners: thinks one move ahead and sometimes blunders pieces",
        "Считает на три хода и не отдаёт фигуры даром": "Calculates three moves ahead and doesn't give pieces away",
        "Глубокий расчёт вариантов — серьёзный соперник": "Deep calculation — a serious opponent",
        "‹ Назад": "‹ Back",
        "Игроки ходят по очереди одним пультом": "Players take turns with one remote",
        "Поворачивать доску к тому, чей ход": "Turn the board to the player on move",
        "Начать партию": "Start game",
        "Имя белых": "White's name",
        "Имя чёрных": "Black's name",
        "Белые": "White",
        "Чёрные": "Black",
        // Доска почёта
        "Пока пусто — сыграй партию, и здесь появится твоё имя!": "Empty for now — play a game and your name will appear here!",
        "Точно очистить?": "Clear for sure?",
        "Очистить": "Clear",
        "Закрыть": "Close",
        "партий: {n}": "games: {n}",
        "серия {n} 🔥": "streak {n} 🔥",
        "побед на «Тяжёлом»: {n}": "Hard wins: {n}",
        "Очки": "Points",
        "Победы": "Wins",
        "Партии": "Games",
        // Настройки
        "🎬 Кино": "🎬 Cinema",
        "Камера следит за ходом и приближается к взятиям": "The camera follows each move and zooms in on captures",
        "✨ Спецэффекты": "✨ Effects",
        "Искры, обломки и вспышки при взятии фигур": "Sparks, debris and flashes on captures",
        "🔊 Звук": "🔊 Sound",
        "Звуки ходов и вселенной": "Move and universe sounds",
        "🗣 Голос": "🗣 Voice",
        "Диктор комментирует партию": "The announcer comments on the game",
        "Диктор": "Announcer",
        "Женский": "Female",
        "Мужской": "Male",
        "🌐 Язык": "🌐 Language",
        "Камера: Play/Pause — режим камеры, проведи пальцем по сенсорной панели — вращение и наклон, нажми — сбросить ракурс":
            "Camera: Play/Pause — camera mode, swipe on the touch surface to rotate and tilt, click to reset the view",
        "Готово": "Done",
        // Сложность
        "Лёгкий": "Easy",
        "Средний": "Medium",
        "Тяжёлый": "Hard",
        "Сложный": "Hard",
        // Игра, пауза, сеть
        "{name} зовёт играть ({n} с)": "{name} invites you to play ({n} s)",
        "{name} сдаётся": "{name} resigns",
        "{name} — ждём…": "{name} — waiting…",
        "{name}, спасай короля!": "{name}, save your king!",
        "{n} мин": "{n} min",
        "{n} с": "{n} s",
        "Ближе": "Closer",
        "Дальше": "Farther",
        "Веди пальцем по сенсорной панели · нажми — сброс · ⏯ — к ходам": "Swipe on the touch surface · click to reset · ⏯ — back to moves",
        "Во что превратить пешку?": "Promote the pawn to?",
        "Войти по коду": "Join with a code",
        "Время вышло": "Time's up",
        "Входим в комнату…": "Joining the room…",
        "Выйти": "Leave",
        "Выйти в меню?": "Back to the menu?",
        "Выйти из сетевой партии?": "Leave the online game?",
        "Игрок уже вышел": "The player has already left",
        "Итог": "Result",
        "Ищем соперника ({t} на ход)…": "Looking for an opponent ({t} per move)…",
        "Камера: веди пальцем по сенсорной панели пульта": "Camera: swipe on the remote's touch surface",
        "Кино-ракурс": "Cinematic view",
        "Код друга": "Friend's code",
        "Код комнаты": "Room code",
        "Компьютер": "Computer",
        "Мат": "Checkmate",
        "Назад": "Back",
        "Назови код другу — пусть войдёт с телефона или другого Apple TV": "Tell your friend the code — they can join from a phone or another Apple TV",
        "Начать": "Start",
        "Начать новую партию?": "Start a new game?",
        "Нет связи с сервером игры": "Can't reach the game server",
        "Ошибка сервера": "Server error",
        "Партия будет записана как проигрыш.": "The game will count as a loss.",
        "Партия закончится победой соперника.": "The game will end in your opponent's favor.",
        "Пауза": "Pause",
        "Победа: {name}": "Winner: {name}",
        "Подключаемся…": "Connecting…",
        "Пока никого — попроси друга открыть «По сети» на телефоне или Apple TV": "Nobody yet — ask a friend to open “Online” on a phone or Apple TV",
        "Продолжить": "Continue",
        "Сверху": "Top view",
        "Связь потеряна": "Connection lost",
        "Сдача": "Resignation",
        "Соединение прервано": "Connection interrupted",
        "Соперник вышел": "Opponent left",
        "Соперник вышел.": "Opponent left.",
        "Соперник найден, начинаем…": "Opponent found, starting…",
        "Такой комнаты нет": "No such room",
        "Текущая будет потеряна.": "The current one will be lost.",
        "Текущая партия будет потеряна.": "The current game will be lost.",
        "У соперника вышло время": "Opponent ran out of time",
        "Уровень: {n}": "Level: {n}",
        "Ход {n}": "Move {n}",
        "Ход соперника…": "Opponent's move…",
        "Ходов: {n}": "Moves: {n}",
        "Это засчитается как поражение.": "This will count as a loss.",
        "белые": "white",
        "чёрные": "black",
        "это ты": "that's you",
        "🎥 Камера": "🎥 Camera",
        "Выбор клетки": "Choose a square",
        "Нажми — взять или поставить фигуру": "Click to pick up or place a piece",
        "Меню и кнопки": "Menu and buttons",
        "Назад — к итогу": "Back — to the result",
    ]
}

/// Тексты вселенных из JSON веб-версии на текущем языке (ThemeSpec для интерфейса и данные диктора).
enum TVThemeTexts {
    struct Raw: Decodable {
        let name: String
        let tagline: String
        let sides: [String: String]
        let pieceNames: [String: [String: String]]
        let texts: Texts
        struct Texts: Decodable {
            let start, yourMove, sideMove, thinking, check, checkBanner, mateBanner: String
            let win, lose, pvpWin, draw: Pair
        }
        struct Pair: Decodable { let title: String; let sub: String }
    }

    private(set) static var raw: [String: Raw] = [:]
    private static var specs: [ThemeKey: ThemeSpec] = [:]

    static var fileName: String { Lang.isEn ? "themes_en" : "themes" }

    static func reload() {
        specs = [:]
        raw = [:]
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dict = try? JSONDecoder().decode([String: Raw].self, from: data) else { return }
        raw = dict
    }

    private static let letters: [PieceKind: String] = [.king: "k", .queen: "q", .rook: "r", .bishop: "b", .knight: "n", .pawn: "p"]

    static func spec(_ key: ThemeKey) -> ThemeSpec? {
        if let s = specs[key] { return s }
        guard let R = raw[key.rawValue] else { return nil }
        var base = ThemeLibrary.fallback(key)
        func names(_ c: String) -> [PieceKind: String] {
            var out: [PieceKind: String] = [:]
            for (k, l) in letters { if let n = R.pieceNames[c]?[l] { out[k] = n } }
            return out
        }
        let t = R.texts
        base.name = R.name
        base.tagline = R.tagline
        base.sideName = [.white: R.sides["w"] ?? base.sideName[.white] ?? "", .black: R.sides["b"] ?? base.sideName[.black] ?? ""]
        base.pieceNames = PieceNames(white: names("w"), black: names("b"))
        base.texts = ThemeTexts(
            start: t.start, yourMove: t.yourMove, sideMove: { t.sideMove.replacingOccurrences(of: "{0}", with: $0) },
            thinking: t.thinking, check: t.check, checkBanner: t.checkBanner, mateBanner: t.mateBanner,
            winTitle: t.win.title, winSub: t.win.sub, loseTitle: t.lose.title, loseSub: t.lose.sub,
            pvpWinTitle: t.pvpWin.title, pvpWinSub: { t.pvpWin.sub.replacingOccurrences(of: "{0}", with: $0) },
            drawTitle: t.draw.title, drawSub: t.draw.sub)
        specs[key] = base
        return base
    }
}
