import SwiftUI

/// Apple TV: нативная версия на SceneKit (в tvOS нет WebKit, поэтому веб-оболочка iOS здесь не работает).
/// Общий код с iOS-целью: Models, Theme, Sound, ViewModels, Scene3D. Интерфейс — свой, под пульт Siri Remote.
@main
struct ChessGMTVApp: App {
    @StateObject private var vm = ChessGameViewModel()

    init() {
        TVFont.register()
        TVLang.setup()
        ChessScene.showBadges = true
        // Сцена веб-версии: те же фигуры, доски, свет и движения, что на iPhone (tvOS/WebScene.swift)
        let lib = WebSceneLibrary.shared
        lib.preload()
        ChessScene.themeProvider = { key in
            guard let t = lib.theme(key) else { return nil }
            return ChessScene.ThemeProfile(board: t.board, elevation: t.elevation, fitHeight: t.fitHeight, motion: t.motion,
                                           hemiSky: t.light.hemiSky, hemiGround: t.light.hemiGround, hemi: t.light.hemi,
                                           sun: t.light.sun, sunI: t.light.sunI, env: t.light.env)
        }
        ChessScene.pieceProvider = { piece, key in lib.piece(piece, theme: key) }
        ChessScene.owlProvider = { key in lib.theme(key)?.owl?.clone() }
    }

    var body: some Scene {
        WindowGroup {
            TVRootView(vm: vm)
                .preferredColorScheme(.dark)
        }
    }
}
