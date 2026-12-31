import Foundation
import Testing
@testable import SweepCore

@Suite struct TopicFinderTests {
    func topic(_ labels: [String: Float], utility: Bool = false, text: [String] = []) -> Topic? {
        TopicFinder(labels: labels, isUtility: utility).topic(text: text)
    }

    let germanReceipt = ["REWE Markt GmbH", "Milch 1,29 B", "Brot 2,49 B", "Käse 4,99 B", "SUMME EUR 8,77", "Geg. BAR 10,00"]

    @Test func readsReceipts() {
        #expect(TopicFinder.isReceipt(germanReceipt))
        #expect(TopicFinder.isReceipt(["Milk 1.29", "Bread 2.49", "TOTAL 3.78", "VISA"]))
        #expect(TopicFinder.isReceipt(["Rechnung Nr. 17", "Gesamtbetrag: 119,00 €"]))
    }

    @Test func otherTextIsNoReceipt() {
        #expect(!TopicFinder.isReceipt([]))
        #expect(!TopicFinder.isReceipt(["Pizza 9.50", "Pasta 11.00", "Salad 7.20"])) // a menu
        #expect(!TopicFinder.isReceipt(["The total change of the weather"]))
        #expect(!TopicFinder.isReceipt(["Rechnung vom 12.05.2026", "bis 14.06.2026", "und 01.07.2026"])) // dates
        #expect(!TopicFinder.isReceipt(["Barbara 1.50", "Gesamtschule 2.50", "Tour 3.50"])) // only parts of words
    }

    @Test func textDecidesBetweenReceiptAndDocument() {
        #expect(topic(["document": 0.5], text: germanReceipt) == .receipt)
        #expect(topic(["document": 0.5], text: ["Dear Anna,"]) == .document)
        #expect(topic([:], utility: true, text: germanReceipt) == .receipt)
    }

    @Test func practicalPictures() {
        #expect(topic([:]) == nil)
        #expect(topic([:], utility: true) == .other)
        #expect(topic([:], utility: true, text: Array(repeating: "ten words in this line of a long printed page", count: 5)) == .document)
        #expect(topic(["whiteboard": 0.6, "document": 0.5]) == .whiteboard)
    }

    @Test func peopleAreNeverClutter() {
        let labels: [String: Float] = ["people": 0.8, "document": 0.9, "receipt": 0.9]
        #expect(topic(labels, utility: true, text: germanReceipt) == nil)
        #expect(!TopicFinder(labels: labels, isUtility: true).needsText)
    }

    @Test func textIsOnlyReadWhenItMatters() {
        #expect(!TopicFinder(labels: ["mountain": 0.9], isUtility: false).needsText)
        #expect(TopicFinder(labels: ["document": 0.3], isUtility: false).needsText)
        #expect(TopicFinder(labels: [:], isUtility: true).needsText)
    }
}
