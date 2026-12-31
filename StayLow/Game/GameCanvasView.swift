import SwiftUI
import SpriteKit

struct GameCanvasView: View {
    @ObservedObject var session: GameSession
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.graphics) private var graphics

    @State private var scene: GameScene = {
        let scene = GameScene(size: CGSize(width: 390, height: 844))
        scene.scaleMode = .resizeFill
        return scene
    }()

    var body: some View {
        GeometryReader { geo in
            // See-through, so the backdrop behind it (a map zone's scene) shows.
            SpriteView(scene: configuredScene(size: geo.size), preferredFramesPerSecond: graphics.runFrames, options: [.ignoresSiblingOrder, .allowsTransparency])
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
        // iPhone: the scene matches the view. iPad: a smaller scene drawn scaled up, sized so
        // the playfield is `GameLayout.fieldHeight` game points tall (scale set by the overlay).
        let worldScale = GameLayout.isPad ? session.worldScale : 1
        let sceneSize = CGSize(width: size.width / worldScale, height: size.height / worldScale)
        let scaleMode: SKSceneScaleMode = worldScale > 1 ? .fill : .resizeFill
        if scene.scaleMode != scaleMode {
            scene.scaleMode = scaleMode
        }
        scene.worldScale = worldScale
        if scene.size != sceneSize {
            scene.size = sceneSize
        }
        scene.framesPerSecond = graphics.runFrames
        scene.session = session
        session.scene = scene
        return scene
    }
}
