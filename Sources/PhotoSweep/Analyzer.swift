import CoreGraphics
import Foundation
import SweepCore
import Vision

/// Describes and rates images with Apple's Vision framework, on this Mac only.
enum Analyzer {
    /// Longer side of the image that is analyzed. Large enough for the eyes in a group photo.
    static let imageSize = 1024
    /// Enough to tell a receipt from a landscape, and much faster.
    static let topicImageSize = 512

    /// Changes with macOS, because a new Vision model gives fingerprints that do not fit the old ones.
    static var version: String {
        "3-\(VNGenerateImageFeaturePrintRequest().revision)-\(imageSize)-"
            + "\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion)"
    }

    /// Vision blocks its thread. Swift's own threads are too few for that, they could all get stuck.
    private static let queue = DispatchQueue(label: "analyzer", qos: .userInitiated, attributes: .concurrent)

    static func inBackground(_ work: @escaping @Sendable () -> Analysis?) async -> Analysis? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: autoreleasepool(invoking: work)) }
        }
    }

    /// Nil if Vision could not describe the image.
    static func analyze(_ image: CGImage) -> Analysis? {
        guard let print = featurePrint(image) else { return nil }
        return Analysis(fingerprint: values(print), quality: quality(image), topic: topic(image))
    }

    /// Only looks for the topic. Nil if Vision could not classify the image.
    static func analyzeTopic(_ image: CGImage) -> Analysis? {
        guard let labels = labels(image) else { return nil }
        return Analysis(fingerprint: [], topic: topic(labels))
    }

    /// Names of Vision's image classes that are used here.
    static let topicLabels = ["receipt", "whiteboard", "document", "printed_page", "people"]

    static func topic(_ image: CGImage) -> Topic? { labels(image).flatMap(topic) }

    private static func topic(_ labels: [String: Float]) -> Topic? {
        func confidence(_ label: String) -> Float { labels[label] ?? 0 }
        // People who hold something up are the subject, not the paper.
        if confidence("people") > 0.5 { return nil }
        let isPaper = max(confidence("document"), confidence("printed_page")) >= 0.4
        // Vision sees a receipt as a document first, and is rarely sure about the rest.
        if confidence("receipt") >= 0.3 || isPaper && confidence("receipt") >= 0.1 { return .receipt }
        if confidence("whiteboard") >= 0.4 { return .whiteboard }
        return isPaper ? .document : nil
    }

    static func labels(_ image: CGImage) -> [String: Float]? {
        let request = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let results = request.results, !results.isEmpty else { return nil }
        return Dictionary(results.map { ($0.identifier, $0.confidence) }, uniquingKeysWith: { a, _ in a })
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

    static func quality(_ image: CGImage) -> Quality {
        Quality(aesthetics: aesthetics(image), sharpness: sharpness(image), faces: faces(image))
    }

    private static func aesthetics(_ image: CGImage) -> Double? {
        let request = VNCalculateImageAestheticsScoresRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first.map { Double($0.overallScore) }
    }

    static func sharpness(_ image: CGImage) -> Double? {
        // A small preview, because the original is in iCloud, would look blurred next to the others.
        guard max(image.width, image.height) >= imageSize * 9 / 10 else { return nil }
        let scale = Double(imageSize) / Double(max(image.width, image.height))
        let width = Int(Double(image.width) * scale), height = Int(Double(image.height) * scale)
        guard width > 0, height > 0 else { return nil }
        var gray = [UInt8](repeating: 0, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? Quality.sharpness(gray: gray, width: width, height: height) : nil
    }

    private static func faces(_ image: CGImage) -> [Quality.Face] {
        let handler = VNImageRequestHandler(cgImage: image)
        let landmarks = VNDetectFaceLandmarksRequest()
        try? handler.perform([landmarks])
        guard let found = landmarks.results, !found.isEmpty else { return [] }
        // Rates exactly the faces that were found, in the same order.
        let capture = VNDetectFaceCaptureQualityRequest()
        capture.inputFaceObservations = found
        try? handler.perform([capture])
        let ratings = Dictionary(
            (capture.results ?? []).map { ($0.uuid, $0.faceCaptureQuality) }, uniquingKeysWith: { a, _ in a })
        let size = CGSize(width: image.width, height: image.height)
        return found.map { face in
            // The eyes of a very small face are only a few pixels, that says nothing.
            let isLarge = face.boundingBox.height * size.height >= 60
            let eyes = isLarge ? [face.landmarks?.leftEye, face.landmarks?.rightEye]
                .compactMap { $0.flatMap { Quality.eyeOpening($0.pointsInImage(imageSize: size)) } } : []
            return Quality.Face(
                height: face.boundingBox.height,
                capture: Double((ratings[face.uuid] ?? nil) ?? 0),
                // In a half profile only one eye may be visible.
                eyeOpening: eyes.max())
        }
    }
}
