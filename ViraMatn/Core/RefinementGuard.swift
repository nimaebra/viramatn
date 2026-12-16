import Foundation

public enum RefinementGuard {
    public static let maxComparableLength = 6000

    static func skeleton(_ text: String) -> [UInt32] {
        var result: [UInt32] = []
        result.reserveCapacity(text.unicodeScalars.count)

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                continue
            }
            if v == 0x200C || v == 0x200D || v == 0x0640 || (v >= 0x064B && v <= 0x065F) || v == 0x0670 {
                continue
            }
            if CharacterSet.punctuationCharacters.contains(scalar) || CharacterSet.symbols.contains(scalar) {
                continue
            }

            switch v {
            case 0x064A, 0x0649:
                result.append(0x06CC)
            case 0x0643:
                result.append(0x06A9)
            case 0x06F0...0x06F9:
                result.append(0x0030 + (v - 0x06F0))
            case 0x0660...0x0669:
                result.append(0x0030 + (v - 0x0660))
            case 0x0041...0x005A:
                result.append(v + 32)
            default:
                result.append(v)
            }
        }
        return result
    }

    static func levenshtein(_ a: [UInt32], _ b: [UInt32]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        var prev = Array(0...short.count)
        var curr = Array(repeating: 0, count: short.count + 1)

        for i in 1...long.count {
            curr[0] = i
            let longVal = long[i - 1]
            for j in 1...short.count {
                let cost = longVal == short[j - 1] ? 0 : 1
                let del = prev[j] + 1
                let ins = curr[j - 1] + 1
                let sub = prev[j - 1] + cost
                curr[j] = min(del, ins, sub)
            }
            swap(&prev, &curr)
        }
        return prev[short.count]
    }

    public static func isAcceptableProofread(original: String, revised: String) -> Bool {
        let a = skeleton(original)
        let b = skeleton(revised)
        let maxLen = max(a.count, b.count)
        if maxLen == 0 || maxLen > maxComparableLength {
            return true
        }
        let allowed = max(4, Int((Double(maxLen) * 0.25).rounded(.up)))
        return levenshtein(a, b) <= allowed
    }
}
