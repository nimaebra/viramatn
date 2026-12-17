import Foundation

public enum TextCapturePolicy {
    public static func prefersEditorOrder(bundleIdentifier: String?) -> Bool {
        bundleIdentifier?.lowercased() == "com.tinyspeck.slackmacgap"
    }

    // Only reconcile readings of the same text. Reject truncated ranges,
    // unrelated clipboard contents and changes made while capture was in flight.
    public static func reconcile(direct: String, editor: String?) -> String {
        guard let editor, editor != direct else { return direct }
        // Chromium can split an RTL run inside a word and expose the suffix
        // first. Verify a rotation of the entire scalar sequence, even when
        // the break swallowed a half-space. Keep the editor's exact separators.
        func compact(_ text: String) -> String {
            String(text.unicodeScalars.filter { !$0.properties.isWhitespace && $0.value != 0x200C })
        }
        let source = compact(direct)
        let draft = compact(editor)
        if source != draft, source.utf8.count == draft.utf8.count,
           (source + source).range(of: draft, options: .literal) != nil {
            return editor
        }

        // A moved word may sit next to a different punctuation mark.
        func tokens(_ text: String) -> [String] {
            TextDiff.tokenize(text).filter { !$0.allSatisfy(\.isWhitespace) }
        }
        let words = tokens(direct)
        let candidate = tokens(editor)
        guard words.count == candidate.count, words != candidate,
              words.sorted() == candidate.sorted() else { return direct }
        return editor
    }
}
