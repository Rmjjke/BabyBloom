import Foundation

/// «Source: AAP — how often to breastfeed», with the colon the language
/// writes: full-width in Japanese and Chinese, a no-break space before it in
/// French. Built in code as «label: title», Japanese read a Latin colon right
/// before the title's own full-width one.
enum SourceLine {
    static func text(_ title: String) -> String {
        String(format: "common.source_fmt".l, title)
    }
}
