import Foundation
import SwiftUI

// Сохранение между запусками (localStorage веба → UserDefaults): имя, вселенная, настройки, доска почёта.

enum TVPrefs {
    private static let d = UserDefaults.standard

    @MainActor static func load(into vm: ChessGameViewModel) {
        // Раньше по умолчанию сохранялось «Игрок» — такое имя не переводилось бы на английский
        if let n = d.string(forKey: "chess-name") { vm.playerName = ["Игрок", "Player"].contains(n) ? "" : n }
        if let t = d.string(forKey: "chess-theme"), let k = ThemeKey(rawValue: t) { vm.theme = k }
        if let c = d.string(forKey: "chess-color"), let k = ColorChoice(rawValue: c) { vm.colorChoice = k }
        if let l = d.string(forKey: "chess-level"), let k = Difficulty(rawValue: l) { vm.difficulty = k }
        var s = vm.settings
        if d.object(forKey: "chess-cine") != nil { s.cinematic = d.bool(forKey: "chess-cine") }
        if d.object(forKey: "chess-fx") != nil { s.captureFx = d.bool(forKey: "chess-fx") }
        if d.object(forKey: "chess-sound") != nil { s.sound = d.bool(forKey: "chess-sound") }
        if d.object(forKey: "chess-voice") != nil { s.voice = d.bool(forKey: "chess-voice") }
        if d.object(forKey: "chess-autoflip") != nil { s.autoFlip = d.bool(forKey: "chess-autoflip") }
        if let p = d.string(forKey: "chess-cam"), let k = CameraPreset(rawValue: p) { s.cameraPreset = k }
        vm.settings = s
        if let w = d.string(forKey: "chess-pvp-white") { vm.whiteName = w }
        if let b = d.string(forKey: "chess-pvp-black") { vm.blackName = b }
    }

    @MainActor static func save(_ vm: ChessGameViewModel) {
        d.set(vm.playerName, forKey: "chess-name")
        d.set(vm.theme.rawValue, forKey: "chess-theme")
        d.set(vm.colorChoice.rawValue, forKey: "chess-color")
        d.set(vm.difficulty.rawValue, forKey: "chess-level")
        d.set(vm.settings.cinematic, forKey: "chess-cine")
        d.set(vm.settings.captureFx, forKey: "chess-fx")
        d.set(vm.settings.sound, forKey: "chess-sound")
        d.set(vm.settings.voice, forKey: "chess-voice")
        d.set(vm.settings.autoFlip, forKey: "chess-autoflip")
        d.set(vm.settings.cameraPreset.rawValue, forKey: "chess-cam")
    }

    static func savePvpNames(white: String, black: String) {
        d.set(white, forKey: "chess-pvp-white")
        d.set(black, forKey: "chess-pvp-black")
    }
}

/// Доска почёта (как в вебе, ключ chess-honor): очки за победы с компьютером 1/2/3 по уровню, ничья 1;
/// вдвоём — победа 2, ничья по 1 каждому.
final class TVHonor: ObservableObject {
    struct Entry: Codable, Identifiable {
        var name: String
        var pts = 0, w = 0, d = 0, l = 0, games = 0, streak = 0, hard = 0
        var id: String { name.lowercased() }
    }

    enum Sort: String, CaseIterable { case pts, w, l, games
        var title: String { switch self { case .pts: return L("Очки"); case .w: return L("Победы"); case .l: return L("Поражения"); case .games: return L("Партии") } }
    }

    static let shared = TVHonor()
    @Published private(set) var entries: [Entry] = []
    private let key = "chess-honor"

    init() {
        if let data = UserDefaults.standard.data(forKey: key), let e = try? JSONDecoder().decode([Entry].self, from: data) { entries = e }
    }

    func sorted(_ by: Sort) -> [Entry] {
        let s = entries.sorted { a, b in
            switch by {
            case .pts: return (a.pts, a.w) > (b.pts, b.w)
            case .w: return (a.w, a.pts) > (b.w, b.pts)
            case .l: return (a.l, a.games) > (b.l, b.games)
            case .games: return (a.games, a.pts) > (b.games, b.pts)
            }
        }
        return Array(s.prefix(20))
    }

    /// Записывает итог партии; возвращает очки, начисленные человеку (для чипа «🏆 +N очк.»).
    @discardableResult @MainActor func record(vm: ChessGameViewModel, info: GameOverInfo) -> Int {
        switch vm.mode {
        case .online:
            return 0
        case .pve:
            let won = info.winner == vm.humanColor, draw = info.winner == nil
            let pts = won ? (vm.difficulty == .easy ? 1 : vm.difficulty == .medium ? 2 : 3) : draw ? 1 : 0
            update(vm.playerName.isEmpty ? L("Игрок") : vm.playerName, pts: pts, result: won ? 1 : draw ? 0 : -1, hard: won && vm.difficulty == .hard)
            return pts
        case .pvp:
            for c in [PieceColor.white, .black] {
                let r = info.winner == nil ? 0 : info.winner == c ? 1 : -1
                update(vm.nameFor(c), pts: r == 1 ? 2 : r == 0 ? 1 : 0, result: r, hard: false)
            }
            return info.winner == nil ? 1 : 2
        }
    }

    private func update(_ name: String, pts: Int, result: Int, hard: Bool) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        var e = entries.first { $0.id == n.lowercased() } ?? Entry(name: n)
        e.name = n
        e.pts += pts
        e.games += 1
        if result > 0 { e.w += 1; e.streak += 1 } else { e.streak = 0 }
        if result == 0 { e.d += 1 }
        if result < 0 { e.l += 1 }
        if hard { e.hard += 1 }
        entries.removeAll { $0.id == e.id }
        entries.append(e)
        persist()
    }

    func clear() { entries = []; persist() }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
    }
}
