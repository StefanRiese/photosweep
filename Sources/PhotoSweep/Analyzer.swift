import CoreGraphics
import Foundation
import SweepCore
import Vision

/// Describes and rates images with Apple's Vision framework, on this Mac only.
enum Analyzer {
    /// Longer side of the image that is analyzed. Vision scales it down further anyway.
    static let imageSize = 448

    /// Changes with macOS, because a new Vision model gives fingerprints that do not fit the old ones.
    static var version: String {
        "\(VNGenerateImageFeaturePrintRequest().revision)-\(imageSize)-"
            + "\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion)"
    }

    /// Vision blocks its thread. Swift's own threads are too few for that, they could all get stuck.
    private static let queue = DispatchQueue(label: "analyzer", qos: .userInitiated, attributes: .concurrent)

    static func analyzeInBackground(_ image: CGImage) async -> Analysis? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: autoreleasepool { analyze(image) }) }
        }
    }

    /// Nil if Vision could not describe the image.
    static func analyze(_ image: CGImage) -> Analysis? {
        guard let print = featurePrint(image) else { return nil }
        return Analysis(fingerprint: values(print), score: score(image))
    }

    static func featurePrint(_ image: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first
    }

    static func values(_ print: VNFeaturePrintObservation) -> [Float] {
        print.data.withUnsafeBytes { bytes in
            print.elementType == .double
                ? bytes.bindMemory(to: Double.self).map(Float.init)
                : Array(bytes.bindMemory(to: Float.self))
        }
    }

    private static func score(_ image: CGImage) -> Double? {
        let request = VNCalculateImageAestheticsScoresRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first.map { Double($0.overallScore) }
    }
}
