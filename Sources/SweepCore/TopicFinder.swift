import Foundation

/// Decides from what was seen in a picture whether it is a receipt, a document or the like.
public struct TopicFinder: Sendable {
    /// Certainty from 0 to 1 for each image class.
    public var labels: [String: Float]
    /// Vision's own opinion that this is a practical picture and not a memory.
    public var isUtility: Bool

    public init(labels: [String: Float], isUtility: Bool) {
        self.labels = labels
        self.isUtility = isUtility
    }

    /// Names of the image classes that are used here.
    public static let labelNames = ["receipt", "whiteboard", "document", "printed_page", "people"]

    private func certainty(_ label: String) -> Float { labels[label] ?? 0 }
    private var paper: Float { max(certainty("document"), certainty("printed_page")) }
    /// People who hold something up are the subject, not the paper.
    private var showsPeople: Bool { certainty("people") > 0.5 }

    /// Reading text takes much longer than the rest, so it is only done when it can make a difference.
    public var needsText: Bool {
        !showsPeople && (isUtility || paper >= 0.2 || certainty("receipt") >= 0.05)
    }

    /// `text` has the lines that were read, or is empty if `needsText` is false.
    public func topic(text: [String]) -> Topic? {
        if showsPeople { return nil }
        if certainty("receipt") >= 0.5 || needsText && Self.isReceipt(text) { return .receipt }
        if certainty("whiteboard") >= 0.4 { return .whiteboard }
        let words = text.reduce(0) { $0 + $1.split(separator: " ").count }
        if paper >= 0.4 || (isUtility || paper >= 0.2) && words >= 40 { return .document }
        return isUtility ? .other : nil
    }

    // MARK: Text

    private static let receiptWords: Set<String> = [
        // German
        "summe", "gesamt", "gesamtbetrag", "gesamtsumme", "endbetrag", "zwischensumme", "betrag", "mwst", "ust",
        "netto", "brutto", "bar", "rückgeld", "gegeben", "kartenzahlung", "girocard", "beleg", "bon", "kassenbon",
        "quittung", "rechnung", "bezahlt",
        // English
        "total", "subtotal", "vat", "tax", "cash", "change", "receipt", "invoice", "paid", "amount", "balance",
        "visa", "mastercard",
    ]

    /// Prices alone could be a menu, and the words alone a letter. Both together are a receipt.
    static func isReceipt(_ lines: [String]) -> Bool {
        let text = lines.joined(separator: "\n").lowercased()
        let words = Set(text.split { !$0.isLetter }.map(String.init))
        let found = words.intersection(receiptWords).count
        // Not followed by another separator, that would be a date.
        let prices = text.matches(of: /\b\d{1,5}[.,]\d{2}(?![\d.,])/).count
        return found >= 1 && prices >= 3 || found >= 2 && prices >= 1
    }
}
