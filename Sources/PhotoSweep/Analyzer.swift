import CoreGraphics
import Foundation
import SweepCore
import Vision

/// Describes and rates images with Apple's Vision framework, on this Mac only.
enum Analyzer {
    /// Longer side of the image that is analyzed. Large enough for the eyes in a group photo.
    static let imageSize = 1024
    /// Large enough to read a receipt.
    static let topicImageSize = 1024

    /// Changes with macOS, because a new Vision model gives fingerprints that do not fit the old ones.
    static var version: String {
        "4-\(VNGenerateImageFeaturePrintRequest().revision)-\(imageSize)-"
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
        let rating = rating(image)
        let sharpness = sharpness(image)
        let quality = Quality(aesthetics: rating?.score, sharpness: sharpness.whole,
                              subjectSharpness: sharpness.subject, faces: faces(image))
        return Analysis(fingerprint: values(print), quality: quality,
                        topic: topic(image, labels: labels(image) ?? [:], isUtility: rating?.isUtility ?? false))
    }

    /// Only looks for the topic. Nil if Vision could not classify the image.
    static func analyzeTopic(_ image: CGImage) -> Analysis? {
        guard let labels = labels(image) else { return nil }
        return Analysis(fingerprint: [], topic: topic(image, labels: labels, isUtility: rating(image)?.isUtility ?? false))
    }

    private static func topic(_ image: CGImage, labels: [String: Float], isUtility: Bool) -> Topic? {
        let finder = TopicFinder(labels: labels, isUtility: isUtility)
        return finder.topic(text: finder.needsText ? text(image) : [])
    }

    static func text(_ image: CGImage) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["de-DE", "en-US"]
        // Names of goods and prices are no sentences.
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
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

    /// Apple's overall score, and whether the picture is only practical.
    static func rating(_ image: CGImage) -> (score: Double, isUtility: Bool)? {
        let request = VNCalculateImageAestheticsScoresRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first.map { (Double($0.overallScore), $0.isUtility) }
    }

    static func sharpness(_ image: CGImage) -> (whole: Double?, subject: Double?) {
        // A small preview, because the original is in iCloud, would look blurred next to the others.
        guard max(image.width, image.height) >= imageSize * 9 / 10 else { return (nil, nil) }
        let scale = Double(imageSize) / Double(max(image.width, image.height))
        let width = Int(Double(image.width) * scale), height = Int(Double(image.height) * scale)
        guard width > 0, height > 0 else { return (nil, nil) }
        var gray = [UInt8](repeating: 0, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return (nil, nil) }
        return (Quality.sharpness(gray: gray, width: width, height: height),
                subjectMask(image, width: width, height: height).flatMap {
                    Quality.sharpness(gray: gray, width: width, height: height, mask: $0)
                })
    }

    /// The people or things in front, 255 where they are. Nil if nothing stands out.
    static func subjectMask(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        try? handler.perform([request])
        guard let found = request.results?.first, !found.allInstances.isEmpty,
              let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler),
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float
        else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let maskWidth = CVPixelBufferGetWidth(buffer), maskHeight = CVPixelBufferGetHeight(buffer)
        var mask = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = (base + y * maskHeight / height * rowBytes).assumingMemoryBound(to: Float.self)
            for x in 0..<width where row[x * maskWidth / width] > 0.5 { mask[y * width + x] = 255 }
        }
        return mask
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
