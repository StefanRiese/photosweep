import SwiftUI
import SweepCore

extension Topic {
    var title: LocalizedStringKey {
        switch self {
        case .screenshot: "Screenshots"
        case .receipt: "Receipts"
        case .document: "Documents"
        case .whiteboard: "Whiteboards"
        case .other: "Other practical pictures"
        }
    }
}
