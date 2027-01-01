import Foundation

/// Up to 255 colors for a whole GIF, picked from some of its pictures.
/// Android: ui/GifWriter.kt, the same steps.
final class GifPalette {
    /// How often each color comes, with 5 bits for each part.
    private var counts = [Int](repeating: 0, count: 1 << 15)

    /// 0xRRGGBB.
    private(set) lazy var colors: [Int] = pick()

    /// The nearest entry in `colors` for each 15-bit color.
    private(set) lazy var nearest: [UInt8] = {
        let colors = colors.map { (r: $0 >> 16 & 255, g: $0 >> 8 & 255, b: $0 & 255) }
        return (0..<(1 << 15)).map { key in
            let r = Self.wide(key >> 10), g = Self.wide(key >> 5), b = Self.wide(key)
            var best = 0
            var least = Int.max
            for index in colors.indices {
                let dr = r - colors[index].r, dg = g - colors[index].g, db = b - colors[index].b
                let far = 2 * dr * dr + 4 * dg * dg + 3 * db * db
                if far < least {
                    least = far
                    best = index
                }
            }
            return UInt8(best)
        }
    }()

    /// RGBA bytes, without gaps between the rows.
    func count(_ pixels: [UInt8]) {
        pixels.withUnsafeBufferPointer { pixels in
            counts.withUnsafeMutableBufferPointer { counts in
                for index in stride(from: 0, to: pixels.count, by: 4) {
                    counts[Self.key(Int(pixels[index]), Int(pixels[index + 1]), Int(pixels[index + 2]))] += 1
                }
            }
        }
    }

    /// Median cut: the box with the most to gain is halved until there are enough.
    private func pick() -> [Int] {
        let used = counts.indices.filter { counts[$0] > 0 }
        guard !used.isEmpty else { return [0] }
        var boxes = [Box(keys: used, counts: counts)]
        while boxes.count < Self.most {
            guard let next = boxes.indices.filter({ boxes[$0].keys.count > 1 }).max(by: { boxes[$0].weight < boxes[$1].weight }) else { break }
            boxes += boxes.remove(at: next).halves(counts: counts)
        }
        return boxes.map { $0.color(counts: counts) }
    }

    private struct Box {
        let keys: [Int]
        let weight: Double
        private let total: Int
        private let shift: Int

        init(keys: [Int], counts: [Int]) {
            self.keys = keys
            let total = keys.reduce(0) { $0 + counts[$1] }
            var widest = (shift: 10, span: -1)
            for shift in [10, 5, 0] {
                var low = 31, high = 0
                for key in keys {
                    low = min(low, key >> shift & 31)
                    high = max(high, key >> shift & 31)
                }
                if high - low > widest.span { widest = (shift, high - low) }
            }
            self.total = total
            shift = widest.shift
            // Rare colors still get their share: an edge or a small icon.
            weight = Double(total).squareRoot() * Double(widest.span)
        }

        func halves(counts: [Int]) -> [Box] {
            let sorted = keys.sorted { ($0 >> shift & 31, $0) < ($1 >> shift & 31, $1) }
            var sum = 0
            var cut = 0
            while sum * 2 < total {
                sum += counts[sorted[cut]]
                cut += 1
            }
            cut = min(max(cut, 1), sorted.count - 1)
            return [Box(keys: Array(sorted[..<cut]), counts: counts), Box(keys: Array(sorted[cut...]), counts: counts)]
        }

        func color(counts: [Int]) -> Int {
            func part(_ shift: Int) -> Int { keys.reduce(0) { $0 + GifPalette.wide($1 >> shift) * counts[$1] } / total }
            return part(10) << 16 | part(5) << 8 | part(0)
        }
    }

    /// One of the 256 is kept for "as before".
    private static let most = 255

    static func key(_ r: Int, _ g: Int, _ b: Int) -> Int { (r >> 3) << 10 | (g >> 3) << 5 | b >> 3 }

    /// 5 bits back to 8, so white stays white.
    private static func wide(_ part: Int) -> Int { (part & 31) << 3 | (part & 31) >> 2 }
}

/// A GIF that plays for ever. Each picture only holds what changed since the one before, which keeps
/// it far smaller than ImageIO's. `delay` is in hundredths of a second.
struct GifWriter {
    private let width: Int
    private let height: Int
    private let delay: Int
    private let nearest: [UInt8]
    private var data: Data
    private var last: [UInt8]?

    /// The last color: as in the picture before.
    private static let same: UInt8 = 255
    private static let dots = [-4, 0, -3, 1, 2, -2, 3, -1, -3, 1, -4, 0, 3, -1, 2, -2]

    init(width: Int, height: Int, palette: GifPalette, delay: Int) {
        self.width = width
        self.height = height
        self.delay = delay
        nearest = palette.nearest
        data = Data("GIF89a".utf8)
        short(width)
        short(height)
        // 256 colors for the whole file.
        data.append(contentsOf: [0xF7, 0, 0])
        for index in 0..<256 {
            let color = index < palette.colors.count ? palette.colors[index] : 0
            data.append(contentsOf: [UInt8(color >> 16 & 255), UInt8(color >> 8 & 255), UInt8(color & 255)])
        }
        data.append(contentsOf: [0x21, 0xFF, 11])
        data.append(contentsOf: "NETSCAPE2.0".utf8)
        data.append(contentsOf: [3, 1, 0, 0, 0])
    }

    /// RGBA bytes, every pixel filled, without gaps between the rows.
    mutating func add(_ pixels: [UInt8]) {
        var now = [UInt8](repeating: 0, count: width * height)
        var left = width, top = height, right = 0, bottom = 0
        let before = last ?? []
        pixels.withUnsafeBufferPointer { pixels in
            nearest.withUnsafeBufferPointer { nearest in
                before.withUnsafeBufferPointer { before in
                    now.withUnsafeMutableBufferPointer { now in
                        for y in 0..<height {
                            for x in 0..<width {
                                let index = y * width + x
                                // A fixed pattern of slightly lighter and darker dots hides the steps in the glow.
                                let dot = Self.dots[(y & 3) * 4 + (x & 3)]
                                let color = nearest[GifPalette.key(
                                    Self.near(pixels[index * 4], dot), Self.near(pixels[index * 4 + 1], dot), Self.near(pixels[index * 4 + 2], dot)
                                )]
                                now[index] = color
                                if before.isEmpty || before[index] != color {
                                    left = min(left, x)
                                    right = max(right, x + 1)
                                    top = min(top, y)
                                    bottom = max(bottom, y + 1)
                                }
                            }
                        }
                    }
                }
            }
        }
        last = now
        if right == 0 { (left, top, right, bottom) = (0, 0, 1, 1) }

        // Stays in place, with `same` see-through.
        data.append(contentsOf: [0x21, 0xF9, 4, 5])
        short(delay)
        data.append(contentsOf: [Self.same, 0, 0x2C])
        for value in [left, top, right - left, bottom - top] { short(value) }
        data.append(0)
        var packer = Packer()
        for y in top..<bottom {
            for index in (y * width + left)..<(y * width + right) {
                packer.add(!before.isEmpty && before[index] == now[index] ? Int(Self.same) : Int(now[index]))
            }
        }
        data.append(contentsOf: packer.finish())
    }

    func finished() -> Data { data + [0x3B] }

    private static func near(_ value: UInt8, _ dot: Int) -> Int {
        value == 255 || value == 0 ? Int(value) : min(max(Int(value) + dot, 0), 255)
    }

    private mutating func short(_ value: Int) {
        data.append(UInt8(value & 255))
        data.append(UInt8(value >> 8 & 255))
    }

    /// GIF's own LZW, in blocks of up to 255 bytes.
    private struct Packer {
        private static let clear = 256
        private static let end = 257
        private static let first = 258
        private static let slotBits = 13

        private var keys = [Int32](repeating: 0, count: 1 << slotBits)
        private var codes = [Int16](repeating: 0, count: 1 << slotBits)
        private var bytes: [UInt8] = []
        private var bits = 0
        private var held = 0
        private var size = 9
        private var next = first
        private var prefix = -1

        init() { restart() }

        mutating func add(_ value: Int) {
            guard prefix >= 0 else {
                prefix = value
                return
            }
            let key = Int32(prefix << 8 | value) + 1
            var slot = Int((UInt32(key) &* 0x9E37_79B1) >> UInt32(32 - Self.slotBits))
            while keys[slot] != 0 {
                if keys[slot] == key {
                    prefix = Int(codes[slot])
                    return
                }
                slot = (slot + 1) & ((1 << Self.slotBits) - 1)
            }
            send(prefix)
            prefix = value
            guard next < 4_096 else { return restart() }
            keys[slot] = key
            codes[slot] = Int16(next)
            if next == 1 << size { size += 1 }
            next += 1
        }

        mutating func finish() -> [UInt8] {
            if prefix >= 0 { send(prefix) }
            send(Self.end)
            if held > 0 { bytes.append(UInt8(bits & 255)) }
            var blocks: [UInt8] = [8]
            blocks.reserveCapacity(bytes.count + bytes.count / 255 + 3)
            for start in stride(from: 0, to: bytes.count, by: 255) {
                let block = bytes[start..<min(start + 255, bytes.count)]
                blocks.append(UInt8(block.count))
                blocks += block
            }
            return blocks + [0]
        }

        private mutating func restart() {
            send(Self.clear)
            for index in keys.indices { keys[index] = 0 }
            size = 9
            next = Self.first
        }

        private mutating func send(_ code: Int) {
            bits |= code << held
            held += size
            while held >= 8 {
                bytes.append(UInt8(bits & 255))
                bits >>= 8
                held -= 8
            }
        }
    }
}
