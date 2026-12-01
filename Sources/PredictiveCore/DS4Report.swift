import Foundation

public struct DS4Report {
    public struct Contact: Equatable {
        public let id: Int
        public let x: Int
        public let y: Int
    }

    public let buttons: Set<Button>
    public let leftX: Int
    public let leftY: Int
    public let contacts: [[Contact]]

    public enum Button: Hashable {
        case up, right, down, left, triangle, circle, cross, square, l1, r1, l2, r2, l3, r3, touch, options, share, ps
        public static let selectors: [Self] = [.up, .right, .down, .left, .triangle, .circle, .cross, .square]
    }

    public static func decode(id: UInt32, bytes: [UInt8]) -> Self? {
        let size: Int, base: Int
        switch id {
        case 1: (size, base) = (64, 1)
        case 17: (size, base) = (78, 3)
        default: return nil
        }
        let data = bytes.count == size - 1 ? [UInt8(id)] + bytes : bytes
        guard data.count == size, data.first == UInt8(id) else { return nil }
        let a = data[base + 4], b = data[base + 5], c = data[base + 6]
        var buttons = Set<Button>()
        switch a & 15 {
        case 0: buttons.insert(.up)
        case 1: buttons.formUnion([.up, .right])
        case 2: buttons.insert(.right)
        case 3: buttons.formUnion([.right, .down])
        case 4: buttons.insert(.down)
        case 5: buttons.formUnion([.down, .left])
        case 6: buttons.insert(.left)
        case 7: buttons.formUnion([.left, .up])
        default: break
        }
        let flags: [(UInt8, UInt8, Button)] = [(a,16,.square),(a,32,.cross),(a,64,.circle),(a,128,.triangle),(b,1,.l1),(b,2,.r1),(b,4,.l2),(b,8,.r2),(b,16,.share),(b,32,.options),(b,64,.l3),(b,128,.r3),(c,1,.ps),(c,2,.touch)]
        for (value, mask, button) in flags where value & mask != 0 { buttons.insert(button) }
        let count = Int(data[base + 32])
        guard count <= (id == 1 ? 3 : 4) else { return nil }
        let contacts = (0..<count).map { sample -> [Contact] in
            let start = base + 34 + sample * 9
            return [start, start + 4].compactMap { index in
                guard data[index] & 128 == 0 else { return nil }
                return Contact(id: Int(data[index] & 127), x: Int(data[index + 1]) + Int(data[index + 2] & 15) * 256, y: Int(data[index + 2] >> 4) + Int(data[index + 3]) * 16)
            }
        }
        return Self(buttons: buttons, leftX: Int(data[base]), leftY: Int(data[base + 1]), contacts: contacts)
    }
}

public struct ButtonRouter {
    public enum Action: Equatable { case mode(Bool), select(Int), space, delete, page(Int), arrow(Int) }
    private var previous = Set<DS4Report.Button>()
    private var direction: Int?
    private var nextRepeat = 0.0
    public init() {}
    public mutating func reset() { self = Self() }

    public mutating func route(_ report: DS4Report, time: Double) -> [Action] {
        let buttons = report.buttons, pressed = buttons.subtracting(previous)
        var actions: [Action] = []
        if buttons.contains(.r1) != previous.contains(.r1) { actions.append(.mode(buttons.contains(.r1))) }
        if pressed.contains(.l1) { actions.append(.delete) }
        if pressed.contains(.l2) || pressed.contains(.r2) { actions.append(.space) }
        if pressed.contains(.l3) { actions.append(.page(0)) }
        if pressed.contains(.r3) { actions.append(.page(1)) }
        if let index = DS4Report.Button.selectors.firstIndex(where: { pressed.contains($0) }) { actions.append(.select(index)) }
        let dx = report.leftX - 128, dy = report.leftY - 128
        let threshold = direction == nil ? 58 : 42
        let next = max(abs(dx), abs(dy)) < threshold ? nil : (abs(dx) > abs(dy) ? (dx < 0 ? 3 : 1) : (dy < 0 ? 0 : 2))
        if next != direction { direction = next; nextRepeat = time + 0.32; if let next { actions.append(.arrow(next)) } }
        else if let next, time >= nextRepeat { actions.append(.arrow(next)); nextRepeat = time + 0.075 }
        previous = buttons
        return actions
    }
}
