import ImageIO
import XCTest
@testable import Stay_Low

/// The same words as ShareTest on Android.
@MainActor
final class ShareTextTests: XCTestCase {
    func testScore() {
        let score = 12_450.formatted()
        XCTAssertEqual(
            ShareText.score(12_450, bars: 164, isNewBest: false),
            "I scored \(score) in Stay Low and cleared 164 bars! Can you beat it? https://staylow.io"
        )
        XCTAssertEqual(
            ShareText.score(12_450, bars: 164, isNewBest: true),
            "New best in Stay Low: \(score), 164 bars cleared! Can you beat it? https://staylow.io"
        )
        XCTAssertEqual(ShareText.score(90, bars: 1, isNewBest: false), "I scored 90 in Stay Low and cleared 1 bar! Can you beat it? https://staylow.io")
    }

    func testWin() {
        XCTAssertEqual(ShareText.win(.survive), "I won a Classic match in Stay Low! Play me: https://staylow.io")
        XCTAssertEqual(ShareText.win(.tagTeam), "My team won a 2 v 2 match in Stay Low! Play me: https://staylow.io")
    }

    func testAStandInNameIsLeftOut() {
        XCTAssertNil(ShareCard(name: "Player", avatar: nil, result: .win(.survive)).name)
        XCTAssertNil(ShareCard(name: "Player4821", avatar: nil, result: .win(.survive)).name)
        XCTAssertNil(ShareCard(name: "SwiftFox48", avatar: nil, result: .win(.survive)).name)
        XCTAssertEqual(ShareCard(name: "Player4821", avatar: "cat", result: .win(.survive)).name, "Player4821")
        XCTAssertEqual(ShareCard(name: "SkyJumper", avatar: nil, result: .win(.survive)).name, "SkyJumper")
    }

    /// Each kind is drawn, and kept with the test's results for people to look at.
    func testEveryWinIsDrawn() async throws {
        let cards = [
            ShareCard(name: "Ana", avatar: nil, result: .win(.survive)),
            ShareCard(name: "SkyJumper", avatar: "toyking", result: .win(.tagTeam))
        ]
        for card in cards {
            let made = await card.picture()
            let picture = try XCTUnwrap(made as? UIImage)
            XCTAssertEqual(picture.size, ShareCard.size)
            let kept = XCTAttachment(image: picture)
            kept.lifetime = .keepAlways
            add(kept)
        }
    }

    /// Each rank's shield has its own shape, so each is drawn.
    func testEveryScoreMoves() async throws {
        let cards = [
            ShareCard(name: "Player", avatar: nil, result: .score(90, bars: 1, rank: SeasonRank(tier: .silver), isNewBest: false)),
            ShareCard(name: "Ana", avatar: nil, result: .score(14_700, bars: 58, rank: SeasonRank(tier: .gold, step: 3), isNewBest: false)),
            ShareCard(name: "Captain Bounce The Third", avatar: "cat", result: .score(12_345_678, bars: 2_612, rank: SeasonRank(tier: .platinum), isNewBest: true)),
            ShareCard(name: "SkyJumper", avatar: "flatgamer", result: .score(215_000, bars: 164, rank: SeasonRank(tier: .diamond, step: 2), isNewBest: false)),
            ShareCard(name: "SkyJumper", avatar: "toyking", result: .score(301_250, bars: 240, rank: SeasonRank(tier: .ace), isNewBest: false)),
            ShareCard(name: "SkyJumper", avatar: "toyking", result: .score(480_900, bars: 377, rank: SeasonRank(tier: .master, step: 3), isNewBest: false)),
            ShareCard(name: "SkyJumper", avatar: "flatgamer", result: .score(912_400, bars: 655, rank: SeasonRank(tier: .legend), isNewBest: true))
        ]
        for card in cards {
            let made = await card.picture()
            let data = try Data(contentsOf: XCTUnwrap(made as? URL))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            XCTAssertEqual(CGImageSourceGetCount(source), ScoreCard.frames)
            let first = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            XCTAssertEqual([first.width, first.height], [ScoreCard.width, ScoreCard.height])
            // Small enough for any chat.
            XCTAssertLessThan(data.count, 5_000_000)
            let kept = XCTAttachment(data: data, uniformTypeIdentifier: "com.compuserve.gif")
            kept.lifetime = .keepAlways
            add(kept)
        }
    }

    /// What a GIF says is what was put in. The same pictures as ShareTest on Android.
    func testAGifKeepsItsPictures() throws {
        let width = 97, height = 61
        let colors: [[UInt8]] = [[0, 0, 0, 255], [255, 255, 255, 255], [255, 0, 0, 255], [0, 255, 0, 255], [0, 0, 255, 255]]
        // Noise fills the code table more than once; then only a corner changes; then nothing does.
        let noise = (0..<(width * height)).flatMap { _ in colors.randomElement()! }
        let corner = (0..<5).flatMap { _ in colors[2] } + noise.dropFirst(20)
        let pictures = [noise, corner, corner, [UInt8](repeating: 255, count: noise.count)]
        let palette = GifPalette()
        pictures.forEach(palette.count)
        var writer = GifWriter(width: width, height: height, palette: palette, delay: 8)
        for picture in pictures { writer.add(picture) }

        let source = try XCTUnwrap(CGImageSourceCreateWithData(writer.finished() as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), pictures.count)
        for (index, picture) in pictures.enumerated() {
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
            var read = [UInt8](repeating: 0, count: picture.count)
            read.withUnsafeMutableBytes { bytes in
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
                context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            XCTAssertEqual(read, picture, "picture \(index)")
        }
    }
}
