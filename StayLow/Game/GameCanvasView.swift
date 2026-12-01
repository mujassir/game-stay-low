import SwiftUI
import SpriteKit

struct GameCanvasView: View {
    @ObservedObject var session: GameSession
    @Environment(\.colorScheme) private var colorScheme

    @State private var scene: GameScene = {
        let scene = GameScene(size: CGSize(width: 390, height: 844))
        scene.scaleMode = .resizeFill
        return scene
    }()

    var body: some View {
        GeometryReader { geo in
            SpriteView(scene: configuredScene(size: geo.size), options: [.ignoresSiblingOrder])
                .frame(width: geo.size.width, height: geo.size.height)
                .onAppear {
                    scene.applyTheme(isLight: colorScheme == .light)
                }
                .onChange(of: colorScheme) { _, scheme in
                    scene.applyTheme(isLight: scheme == .light)
                }
        }
    }

    private func configuredScene(size: CGSize) -> GameScene {
        if scene.size != size {
            scene.size = size
        }
        scene.session = session
        session.scene = scene
        return scene
    }
}
