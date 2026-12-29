/// Command-key shortcuts in the card.
///
/// Matched by physical key, because on a Persian keyboard ⌘R types a Persian letter.
public enum CardShortcut: Equatable, Sendable {
    case tone(ToneMode)
    case regenerate
    case nextView
    case copy

    public init?(keyCode: UInt16) {
        switch keyCode {
        case 18: self = .tone(.colloquial) // 1
        case 19: self = .tone(.friendly) // 2
        case 20: self = .tone(.formal) // 3
        case 21: self = .tone(.administrative) // 4
        case 15: self = .regenerate // R
        case 2: self = .nextView // D
        case 8: self = .copy // C
        default: return nil
        }
    }
}
