import Foundation

public struct TextContext: Equatable {
    public let prefix: String
    public let suffix: String
    public let history: [String]

    public init(before: String, after: String = "") {
        prefix = String(before.reversed().prefix(while: \.isLetter).reversed())
        suffix = String(after.prefix(while: \.isLetter))
        history = Array(before.dropLast(prefix.count).lowercased().split(whereSeparator: { !$0.isLetter }).suffix(2).map(String.init))
    }
}

public struct Prediction: Equatable {
    public let characters: [String]
    public let words: [String]
}

public final class LanguageEngine {
    private final class Node {
        var children: [Character: Node] = [:]
        var word: String?
        var mass = 0.0
        var best: [(String, Double)] = []
    }

    private let root = Node()
    private var frequencies: [String: Double] = [:]
    private var personalSpellings: [String: String] = [:]
    private var bigrams: [String: [String: Double]] = [:]
    private var trigrams: [String: [String: Double]] = [:]
    private var letterTransitions: [String: [Character: Double]] = [:]
    public static let alphabet = Array("eaosrnidlctumpbgvhqyfzkñxjwáéíóúüEAOSRNIDLCTUMPBGVHQYFZKÑXJWÁÉÍÓÚÜ0123456789.,;:¿?¡!\"'()-_/@#%&+*=<>[]{}\\|$€^~`ºª").map(String.init) + ["\n", "\t"]

    public init() {}

    private func normalized(_ word: String) -> String { word.lowercased().precomposedStringWithCanonicalMapping }

    public func addWord(_ word: String, weight: Double = 1) {
        let key = normalized(word)
        guard !key.isEmpty, key.allSatisfy(\.isLetter), key.count <= 64, weight.isFinite, weight > 0 else { return }
        frequencies[key, default: 0] += weight
        let total = frequencies[key]!
        var node = root
        update(node, word: key, total: total, delta: weight)
        for character in key {
            if node.children[character] == nil { node.children[character] = Node() }
            node = node.children[character]!
            update(node, word: key, total: total, delta: weight)
        }
        node.word = key
        var context = "^"
        for character in key {
            for order in 0...min(3, context.count) {
                letterTransitions[String(context.suffix(order)), default: [:]][character, default: 0] += weight
            }
            context.append(character)
        }
    }

    private func update(_ node: Node, word: String, total: Double, delta: Double) {
        node.mass += delta
        node.best.removeAll { $0.0 == word }
        node.best.append((word, total))
        node.best.sort { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
        if node.best.count > 8 { node.best.removeLast() }
    }

    public func train(_ text: String, weight: Double = 1) {
        guard weight.isFinite, weight > 0 else { return }
        var history: [String] = []
        for token in text.split(whereSeparator: { !$0.isLetter }) {
            let word = normalized(String(token))
            addWord(word, weight: weight)
            observe(word: word, history: history, weight: weight)
            history = Array((history + [word]).suffix(2))
        }
    }

    public func learn(_ word: String, history: [String]) {
        addWord(word, weight: 8)
        if word.contains(where: \.isUppercase) { personalSpellings[normalized(word)] = word }
        observe(word: normalized(word), history: history.map(normalized), weight: 8)
    }

    private func observe(word: String, history: [String], weight: Double) {
        guard !word.isEmpty, word.allSatisfy(\.isLetter) else { return }
        if let previous = history.last { bigrams[previous, default: [:]][word, default: 0] += weight }
        if history.count >= 2 { trigrams[history.suffix(2).joined(separator: " "), default: [:]][word, default: 0] += weight }
    }

    public func predict(_ context: TextContext, extraWords: [String] = []) -> Prediction {
        let prefix = normalized(context.prefix)
        let history = context.history.map(normalized)
        let node = prefix.reduce(Optional(root)) { $0?.children[$1] }
        var boosts: [String: Double] = [:]
        if let previous = history.last {
            for (word, weight) in bigrams[previous] ?? [:] where word.hasPrefix(prefix) { boosts[word, default: 0] += weight * 12 }
        }
        if history.count >= 2 {
            for (word, weight) in trigrams[history.suffix(2).joined(separator: " ")] ?? [:] where word.hasPrefix(prefix) { boosts[word, default: 0] += weight * 32 }
        }
        var scores = Dictionary(uniqueKeysWithValues: node?.best ?? [])
        var letters: [String: Double] = [:]
        for (character, child) in node?.children ?? [:] { letters[String(character)] = child.mass }
        func addBoost(_ word: String, _ weight: Double) {
            scores[word] = frequencies[word, default: 0] + weight
            if let character = word.dropFirst(prefix.count).first { letters[String(character), default: 0] += weight }
        }
        for (word, weight) in boosts { addBoost(word, weight) }
        for word in Set(extraWords.map(normalized)) where word.hasPrefix(prefix) && word.count > prefix.count && word.allSatisfy(\.isLetter) && frequencies[word] == nil {
            addBoost(word, 2)
        }
        let fallbackContext = "^" + prefix
        var fallback: [String: Double] = [:]
        for order in 0...min(3, fallbackContext.count) {
            let distribution = letterTransitions[String(fallbackContext.suffix(order))] ?? [:]
            let sum = distribution.values.reduce(0, +)
            if sum > 0 {
                for (character, weight) in distribution { fallback[String(character), default: 0] += weight / sum * pow(4, Double(order)) }
            }
        }
        let fallbackTotal = fallback.values.reduce(0, +)
        let dictionaryTotal = letters.values.reduce(0, +)
        if fallbackTotal > 0 {
            for (character, weight) in fallback { letters[character, default: 0] += weight / fallbackTotal * max(1, dictionaryTotal * 0.08) }
        }
        let upper = context.prefix.first?.isUppercase == true
        let allCaps = context.prefix.count > 1 && context.prefix.allSatisfy(\.isUppercase)
        let order = Self.alphabet.enumerated().sorted { left, right in
            func score(_ character: String) -> Double {
                if allCaps && character == character.uppercased() && character != character.lowercased() { return (letters[character.lowercased()] ?? 0) * 1.01 }
                return letters[character] ?? 0
            }
            let a = score(left.element), b = score(right.element)
            return a == b ? left.offset < right.offset : a > b
        }.map(\.element)
        let words = scores.filter { $0.key.hasPrefix(prefix) && $0.key.count >= prefix.count }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(8).map { entry in
            let spelling = personalSpellings[entry.key] ?? entry.key
            if allCaps { return spelling.uppercased() }
            return upper ? spelling.prefix(1).uppercased() + spelling.dropFirst() : spelling
        }
        return Prediction(characters: order, words: words)
    }
}

public struct CharacterLayout {
    public let banks: [[String]]
    public private(set) var pages = [0, 0]

    public init(ranked: [String]) {
        banks = (0..<2).map { side in ranked.enumerated().filter { ($0.offset / 4) % 2 == side }.map(\.element) }
    }

    public mutating func advance(_ side: Int) {
        guard banks.indices.contains(side) else { return }
        pages[side] = (pages[side] + 1) % max(1, (banks[side].count + 3) / 4)
    }

    public func character(at index: Int) -> String? {
        guard (0..<8).contains(index) else { return nil }
        let side = index / 4, position = pages[side] * 4 + index % 4
        return banks[side].indices.contains(position) ? banks[side][position] : nil
    }
}
