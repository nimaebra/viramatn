import Foundation

public enum DiffOperation: Sendable, Equatable {
    case equal
    case delete
    case insert
}

public struct DiffSegment: Sendable, Equatable, Identifiable {
    public let id: Int
    public let operation: DiffOperation
    public let text: String

    public init(id: Int, operation: DiffOperation, text: String) {
        self.id = id
        self.operation = operation
        self.text = text
    }
}

public enum TextDiff {
    private static let tokenRegex: NSRegularExpression = {
        // Order:
        // 1. URLs / emails
        // 2. CRLF or LF newlines
        // 3. Horizontal whitespace runs
        // 4. Word tokens (Persian letters + combining marks + ZWNJ; or Latin/digits with internal . - _ / :)
        // 5. Single character fallback (punctuation, symbols, emojis)
        let pattern = [
            #"https?://[^\s\)\]\}<>"'«»؛،]+"#,
            #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
            #"\r\n|\n"#,
            #"[ \t]+"#,
            #"[\p{L}\p{M}\p{N}\u200C]+(?:[.\-_/][\p{L}\p{M}\p{N}\u200C]+)*"#,
            #"."#
        ].joined(separator: "|")
        return try! NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
    }()

    /// Losslessly tokenizes text into words (keeping ZWNJ inside Persian words), whitespace, newlines, and punctuation.
    public static func tokenize(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let matches = tokenRegex.matches(in: text, options: [], range: range)
        return matches.map { nsText.substring(with: $0.range) }
    }

    public static func diff(original: String, revised: String) -> [DiffSegment] {
        if original == revised {
            return original.isEmpty ? [] : [DiffSegment(id: 0, operation: .equal, text: original)]
        }
        if original.isEmpty {
            return [DiffSegment(id: 0, operation: .insert, text: revised)]
        }
        if revised.isEmpty {
            return [DiffSegment(id: 0, operation: .delete, text: original)]
        }

        let oldTokens = tokenize(original)
        let newTokens = tokenize(revised)

        // Trim common prefix and suffix tokens to shrink Myers DP window
        var prefixCount = 0
        let minLen = min(oldTokens.count, newTokens.count)
        while prefixCount < minLen && oldTokens[prefixCount] == newTokens[prefixCount] {
            prefixCount += 1
        }

        var suffixCount = 0
        while suffixCount < (minLen - prefixCount)
                && oldTokens[oldTokens.count - 1 - suffixCount] == newTokens[newTokens.count - 1 - suffixCount] {
            suffixCount += 1
        }

        let midOld = Array(oldTokens[prefixCount..<(oldTokens.count - suffixCount)])
        let midNew = Array(newTokens[prefixCount..<(newTokens.count - suffixCount)])

        var rawOps: [(DiffOperation, String)] = []
        if prefixCount > 0 {
            rawOps.append((.equal, oldTokens[0..<prefixCount].joined()))
        }

        if midOld.isEmpty && !midNew.isEmpty {
            rawOps.append((.insert, midNew.joined()))
        } else if midNew.isEmpty && !midOld.isEmpty {
            rawOps.append((.delete, midOld.joined()))
        } else if !midOld.isEmpty || !midNew.isEmpty {
            if midOld.count + midNew.count > 2200 {
                // Safe fast fallback for huge inputs
                rawOps.append((.delete, midOld.joined()))
                rawOps.append((.insert, midNew.joined()))
            } else {
                rawOps.append(contentsOf: myersDiff(midOld, midNew))
            }
        }

        if suffixCount > 0 {
            rawOps.append((.equal, oldTokens[(oldTokens.count - suffixCount)...].joined()))
        }

        return coalesce(rawOps)
    }

    private static func myersDiff(_ a: [String], _ b: [String]) -> [(DiffOperation, String)] {
        let n = a.count
        let m = b.count
        let maxD = n + m
        let offset = maxD

        var v = Array(repeating: 0, count: 2 * maxD + 1)
        var trace: [[Int]] = []
        trace.reserveCapacity(min(maxD, 256))

        outer: for d in 0...maxD {
            trace.append(v)
            for k in stride(from: -d, through: d, by: 2) {
                let idx = k + offset
                var x: Int
                if k == -d || (k != d && v[idx - 1] < v[idx + 1]) {
                    x = v[idx + 1]
                } else {
                    x = v[idx - 1] + 1
                }
                var y = x - k
                while x < n && y < m && a[x] == b[y] {
                    x += 1
                    y += 1
                }
                v[idx] = x
                if x >= n && y >= m {
                    break outer
                }
            }
        }

        var x = n
        var y = m
        var reversed: [(DiffOperation, String)] = []

        for d in stride(from: trace.count - 1, through: 0, by: -1) {
            let vPrev = trace[d]
            let k = x - y
            let idx = k + offset
            let prevK: Int
            if k == -d || (k != d && vPrev[idx - 1] < vPrev[idx + 1]) {
                prevK = k + 1
            } else {
                prevK = k - 1
            }
            let prevX = vPrev[prevK + offset]
            let prevY = prevX - prevK

            while x > prevX && y > prevY {
                reversed.append((.equal, a[x - 1]))
                x -= 1
                y -= 1
            }

            if d > 0 {
                if x == prevX {
                    reversed.append((.insert, b[y - 1]))
                } else {
                    reversed.append((.delete, a[x - 1]))
                }
                x = prevX
                y = prevY
            }
        }

        return reversed.reversed()
    }

    private static func coalesce(_ raw: [(DiffOperation, String)]) -> [DiffSegment] {
        // Merge adjacent operations of the same type, and keep deletes ordered before inserts in each hunk
        var merged: [(DiffOperation, String)] = []
        for (op, text) in raw where !text.isEmpty {
            if let last = merged.last, last.0 == op {
                merged[merged.count - 1].1 += text
            } else {
                merged.append((op, text))
            }
        }

        // Reorder adjacent (.insert, .delete) pairs into (.delete, .insert) for natural reading
        var ordered = merged
        var i = 0
        while i + 1 < ordered.count {
            if ordered[i].0 == .insert && ordered[i + 1].0 == .delete {
                ordered.swapAt(i, i + 1)
                if i > 0 { i -= 1 }
            } else {
                i += 1
            }
        }

        // Re-merge after reordering
        var finalList: [(DiffOperation, String)] = []
        for (op, text) in ordered where !text.isEmpty {
            if let last = finalList.last, last.0 == op {
                finalList[finalList.count - 1].1 += text
            } else {
                finalList.append((op, text))
            }
        }

        return finalList.enumerated().map { index, pair in
            DiffSegment(id: index, operation: pair.0, text: pair.1)
        }
    }
}

public enum BiDiFormatter {
    private static let ltrRunRegex: NSRegularExpression = {
        let pattern = [
            #"https?://[^\s\)\]\}<>"'«»؛،]+"#,
            #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
            #"(?<![A-Za-z0-9_])~(?:/[A-Za-z0-9._\-+~]+)+"#,
            #"(?<![A-Za-z0-9_:/])(?:/[A-Za-z0-9._\-+]+){2,}/?"#,
            // Embedded Latin sequences (including spaces, +, -, ., /, digits between Latin tokens)
            #"[A-Za-z0-9][A-Za-z0-9._\-+/:]*(?:[ \t]+[A-Za-z0-9._\-+/:]+)*"#
        ].joined(separator: "|")
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    /// Wraps embedded LTR spans (URLs, emails, paths, English technical phrases) in Unicode LRI/PDI isolates
    /// so they stay correctly ordered inside RTL Persian sentences. For display only.
    public static func isolateEmbeddedLTR(_ text: String) -> String {
        guard !text.isEmpty else { return text }

        // Only wrap if the string contains at least one Latin letter or URL/email/path
        // Pure digits inside Persian text don't need wrapping unless part of a version/code token.
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let matches = ltrRunRegex.matches(in: text, options: [], range: range)
        guard !matches.isEmpty else { return text }

        var result = ""
        result.reserveCapacity(text.count + matches.count * 2)
        var cursor = 0

        for match in matches {
            let r = match.range
            if r.location > cursor {
                result.append(nsText.substring(with: NSRange(location: cursor, length: r.location - cursor)))
            }
            let token = nsText.substring(with: r)
            let hasLatinOrSymbol = token.unicodeScalars.contains { scalar in
                (0x0041...0x005A).contains(scalar.value)
                    || (0x0061...0x007A).contains(scalar.value)
                    || scalar == "/" || scalar == "@" || scalar == "."
            }
            if hasLatinOrSymbol {
                result.append("\u{2066}\(token)\u{2069}")
            } else {
                result.append(token)
            }
            cursor = r.location + r.length
        }

        if cursor < nsText.length {
            result.append(nsText.substring(with: NSRange(location: cursor, length: nsText.length - cursor)))
        }

        return result
    }
}
