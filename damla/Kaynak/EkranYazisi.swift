import AppKit
import Vision

/// Ekranda seçilen alandaki yazıyı okur. Görüntü yalnızca bu Mac'te işlenir ve hemen silinir.
enum ScreenText {
    enum Outcome {
        case text(String)
        case empty
        case cancelled
        case needsPermission
    }

    static func grab(done: @escaping (Outcome) -> Void) {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            return done(.needsPermission)
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("damla-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", file.path]
        process.terminationHandler = { _ in
            let outcome = read(file)
            try? FileManager.default.removeItem(at: file)
            DispatchQueue.main.async { done(outcome) }
        }
        do { try process.run() } catch { done(.cancelled) }
    }

    private static func read(_ file: URL) -> Outcome {
        // Esc ile vazgeçilince dosya oluşmaz.
        guard FileManager.default.fileExists(atPath: file.path) else { return .cancelled }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        let wanted = ["tr-TR", "en-US"].filter { supported.contains($0) }
        if !wanted.isEmpty { request.recognitionLanguages = wanted }
        try? VNImageRequestHandler(url: file, options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.isEmpty ? .empty : .text(lines.joined(separator: "\n"))
    }
}
