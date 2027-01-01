import Foundation

/// Names other players see in rooms go from phone to phone, so the app refuses the plainly
/// offensive ones itself, coming and going. Keep the words in step with the relay's
/// `names.ts`, which checks profile names.
enum PlayerName {
    static let maxLength = 24
    static let standIn = "Player"

    /// A new profile's name until the player types one, such as "Player4821".
    static func random() -> String { standIn + String(Int.random(in: 1000...9999)) }

    /// "Player", or "Player" and a number: nobody chose it.
    static func isStandIn(_ name: String) -> Bool {
        name.hasPrefix(standIn) && name.dropFirst(standIn.count).allSatisfy { ("0"..."9").contains($0) }
    }

    /// `name` cut to length, or "Player" when it's empty or not allowed.
    static func shown(_ name: String) -> String {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
        return trimmed.isEmpty || isOffensive(trimmed) ? standIn : trimmed
    }

    /// Never part of an ordinary word: refused anywhere in a word, or spelled out ("f u c k").
    private static let anywhere = [
        "fuck", "nigger", "nigga", "faggot", "bitch", "whore", "hitler", "pedophile", "paedophile", "asshole", "childporn",
        "hijodeputa", "arschloch", "hurensohn", "enculer", "bhenchod", "behenchod", "madarchod", "orospu", "vaffanculo"
    ]
    /// Part of ordinary words or names too (Scunthorpe, grape): refused only on their own.
    private static let whole: Set<String> = [
        "cunt", "cunts", "shit", "slut", "sluts", "dick", "cock", "pussy", "rape", "rapist", "nazi", "nazis", "penis", "vagina",
        "porn", "fag", "kike", "spic", "chink", "paki", "tranny", "retard", "kkk",
        "puta", "puto", "maricon", "mierda", "merde", "putain", "salope", "connard", "fotze", "scheisse", "wichser", "caralho",
        "viado", "cazzo", "stronzo", "puttana", "chutiya", "harami", "gandu", "sharmuta", "kurwa", "сука", "блядь", "хуй", "пидор"
    ]
    private static let leet: [Character: Character] = [
        "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i"
    ]

    static func isOffensive(_ name: String) -> Bool {
        // Invisible characters could split a word.
        let visible = name.precomposedStringWithCompatibilityMapping.unicodeScalars.filter {
            switch $0.properties.generalCategory {
            case .control, .format, .privateUse, .unassigned, .surrogate: return false
            default: return true
            }
        }
        let plain = String(String.UnicodeScalarView(visible))
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        return [plain, String(plain.map { leet[$0] ?? $0 })].contains { text in
            var words = text.split { !$0.isLetter }.map(String.init)
            if words.count > 2, words.allSatisfy({ $0.count <= 2 }) { words.append(words.joined()) }
            return words.contains { word in whole.contains(word) || anywhere.contains { word.contains($0) } }
        }
    }
}
