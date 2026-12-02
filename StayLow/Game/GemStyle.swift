import SwiftUI
import SpriteKit
import UIKit

/// Bright purple cut diamond — shared by the HUD icon and the in-game pickup.
enum GemStyle {
    static let purpleUI = UIColor(red: 0.70, green: 0.18, blue: 1.0, alpha: 1)
    static let purple = Color(uiColor: purpleUI)
    private static let lightUI = UIColor(red: 0.87, green: 0.58, blue: 1.0, alpha: 1)
    private static let deepUI = UIColor(red: 0.50, green: 0.05, blue: 0.86, alpha: 1)

    static func makeImage(side: CGFloat, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * side, y: y * side) }
            func fill(_ points: [CGPoint], _ color: UIColor) {
                let path = UIBezierPath()
                path.move(to: points[0])
                points.dropFirst().forEach { path.addLine(to: $0) }
                path.close()
                color.setFill()
                path.fill()
            }

            let topL = p(0.27, 0.13), topR = p(0.73, 0.13)
            let left = p(0.04, 0.40), right = p(0.96, 0.40)
            let midL = p(0.34, 0.40), midR = p(0.66, 0.40)
            let top = p(0.50, 0.13), tip = p(0.50, 0.94)

            fill([topL, topR, right, tip, left], purpleUI)
            // Crown and pavilion facets.
            fill([topL, left, midL], lightUI)
            fill([top, midL, midR], lightUI)
            fill([topR, right, midR], deepUI)
            fill([right, midR, tip], deepUI)
            fill([left, midL, tip], UIColor(red: 0.78, green: 0.36, blue: 1.0, alpha: 1))
        }
    }

    private static var cachedTexture: SKTexture?

    static func gameTexture() -> SKTexture {
        if let cachedTexture { return cachedTexture }
        let texture = SKTexture(image: makeImage(side: 96))
        texture.filteringMode = .linear
        cachedTexture = texture
        return texture
    }

    struct Icon: View {
        var size: CGFloat = 14

        private static let image = GemStyle.makeImage(side: 48)

        var body: some View {
            Image(uiImage: Self.image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        }
    }
}
