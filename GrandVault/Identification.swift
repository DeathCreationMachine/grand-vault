import Foundation
import UIKit
import Vision
import Security

/// Scanner identification. Two engines behind one protocol:
///  - OnDeviceIdentificationService: Vision classification + colour,
///    fully offline, honest about its limits, correction picker in UI.
///  - AIIdentificationService: user-supplied OpenAI-compatible vision
///    endpoint + key (Keychain only). Falls back to on-device on error.
protocol IdentificationService {
    func identify(image: UIImage) async throws -> IdentificationResult
}

enum IdentificationError: LocalizedError {
    case noVehicleFound
    case notRealVehicle(String)
    case aiFailed(String)

    var errorDescription: String? {
        switch self {
        case .noVehicleFound:
            return "No vehicle was recognised. Frame the whole vehicle and try again."
        case .notRealVehicle(let reason):
            return reason
        case .aiFailed(let message):
            return message
        }
    }
}

// MARK: - On-device (Vision)

struct OnDeviceIdentificationService: IdentificationService {
    func identify(image: UIImage) async throws -> IdentificationResult {
        guard let cgImage = image.cgImage else { throw IdentificationError.noVehicleFound }
        let labels = try await classify(cgImage: cgImage)
        let color = Self.dominantColorName(of: image)

        // Map Vision labels to catalog categories, best confidence first.
        let vehicleWords: [(word: String, category: String)] = [
            ("sports car", "Sports"), ("racer", "Sports"), ("limousine", "Sedans"),
            ("minivan", "Vans"), ("minibus", "Vans"), ("pickup", "Utility"),
            ("jeep", "Off-Road"), ("motorcycle", "Motorcycles"), ("moped", "Motorcycles"),
            ("scooter", "Motorcycles"), ("ambulance", "Emergency"), ("fire engine", "Emergency"),
            ("police van", "Emergency"), ("trailer truck", "Service"), ("truck", "Utility"),
            ("bus", "Vans"), ("convertible", "Coupes"), ("cab", "Sedans"),
            ("station wagon", "SUVs"), ("estate car", "SUVs"), ("car", "Sedans")
        ]
        var bestCategory: String?
        var bestConfidence: Double = 0
        for label in labels {
            for mapping in vehicleWords where label.identifier.lowercased().contains(mapping.word) {
                if Double(label.confidence) > bestConfidence {
                    bestConfidence = Double(label.confidence)
                    bestCategory = mapping.category
                }
            }
        }
        guard let category = bestCategory, bestConfidence > 0.05 else {
            throw IdentificationError.noVehicleFound
        }

        let candidates = Array(VehicleCatalog.all.filter { $0.category == category }.prefix(12))
        guard let top = candidates.first else { throw IdentificationError.noVehicleFound }
        return IdentificationResult(
            year: top.midYear, make: top.make, model: top.model, trim: "",
            category: top.category, colorName: color, valueUSD: top.valueUSD,
            confidence: min(bestConfidence, 0.85), isRealVehicle: true,
            candidates: candidates,
            sourceNote: "On-device estimate — tap “Not this vehicle?” to correct it.")
    }

    private func classify(cgImage: CGImage) async throws -> [VNClassificationObservation] {
        try await withCheckedThrowingContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            func resumeOnce(_ body: () -> Void) {
                lock.lock()
                let shouldResume = !resumed
                resumed = true
                lock.unlock()
                if shouldResume { body() }
            }
            let request = VNClassifyImageRequest { request, error in
                resumeOnce {
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: (request.results as? [VNClassificationObservation]) ?? [])
                    }
                }
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do { try handler.perform([request]) }
                catch { resumeOnce { continuation.resume(throwing: error) } }
            }
        }
    }

    /// Average colour of the centre crop, named from a small palette.
    static func dominantColorName(of image: UIImage) -> String {
        guard let cg = image.cgImage else { return "Unknown" }
        let w = cg.width, h = cg.height
        let crop = CGRect(x: w / 4, y: h / 4, width: w / 2, height: h / 2)
        guard let cropped = cg.cropping(to: crop) else { return "Unknown" }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8,
                                  bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return "Unknown"
        }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let r = Double(pixel[0]) / 255, g = Double(pixel[1]) / 255, b = Double(pixel[2]) / 255
        let mx = max(r, g, b), mn = min(r, g, b)
        if mx < 0.12 { return "Black" }
        if mx > 0.85 && mx - mn < 0.12 { return "White" }
        if mx - mn < 0.12 { return "Grey" }
        if r > g && r > b { return g > 0.45 ? "Orange" : "Red" }
        if g > r && g > b { return "Green" }
        if b > r && b > g { return "Blue" }
        return "Silver"
    }
}

// MARK: - Scanner AI settings (bring your own key)

struct ScannerAISettings: Codable {
    var endpoint: String = "https://api.openai.com/v1/chat/completions"
    var model: String = "gpt-4o-mini"

    static let defaultsKey = "scannerAISettings"
    static func load() -> ScannerAISettings {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(ScannerAISettings.self, from: data)
        else { return ScannerAISettings() }
        return decoded
    }
    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}

/// The API key lives in the Keychain only — never in code, defaults or repo.
enum KeychainStore {
    private static let service = "com.abdulrahman.grandvault.scannerAI"
    private static let account = "apiKey"

    static func saveKey(_ key: String) {
        deleteKey()
        guard !key.isEmpty, let data = key.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func loadKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func deleteKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    static var hasKey: Bool { loadKey()?.isEmpty == false }
}

// MARK: - AI vision identification (OpenAI-compatible)

struct AIIdentificationService: IdentificationService {
    let settings: ScannerAISettings
    let apiKey: String

    func identify(image: UIImage) async throws -> IdentificationResult {
        guard let url = URL(string: settings.endpoint) else {
            throw IdentificationError.aiFailed("Scanner AI endpoint is not a valid URL.")
        }
        let scaled = image.scaledForUpload(maxDimension: 1024)
        guard let jpeg = scaled.jpegData(compressionQuality: 0.75) else {
            throw IdentificationError.aiFailed("Could not prepare the photo for Scanner AI.")
        }
        let prompt = """
        You identify real vehicles from a photo for a car scanner app.
        Reply with ONLY a JSON object, no markdown, with keys:
        {"make": string, "model": string, "year": int, "trim": string,
         "category": one of ["Coupes","Muscle","Sports","Super","SUVs","Sedans","Compacts","Motorcycles","Off-Road","Vans","Utility","Emergency","Service","Industrial","Other"],
         "color": string, "estimated_value_usd": int, "confidence": number 0..1,
         "is_real_vehicle": bool, "rejection_reason": string}
        is_real_vehicle must be false for photos of screens, prints, toys,
        scale models, drawings or video games; explain in rejection_reason.
        estimated_value_usd is the typical current US market value.
        """
        let body: [String: Any] = [
            "model": settings.model,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "text", "text": prompt],
                    ["type": "image_url",
                     "image_url": ["url": "data:image/jpeg;base64," + jpeg.base64EncodedString()]]
                ]
            ]],
            "temperature": 0.1
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 45

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw IdentificationError.aiFailed("Scanner AI request failed (HTTP \(code)). Check the key, endpoint and model in Profile → Scanner AI.")
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw IdentificationError.aiFailed("Scanner AI returned an unreadable response.")
        }
        return try Self.parse(content: content)
    }

    /// Robust parse: strip code fences / surrounding prose, find the JSON.
    static func parse(content: String) throws -> IdentificationResult {
        var text = content
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
            text = String(text[start...end])
        }
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw IdentificationError.aiFailed("Scanner AI returned invalid JSON.")
        }
        func str(_ key: String) -> String { (obj[key] as? String) ?? "" }
        func int(_ key: String) -> Int {
            if let n = obj[key] as? NSNumber { return n.intValue }
            if let s = obj[key] as? String { return Int(s) ?? 0 }
            return 0
        }
        func dbl(_ key: String) -> Double {
            if let n = obj[key] as? NSNumber { return n.doubleValue }
            if let s = obj[key] as? String { return Double(s) ?? 0 }
            return 0
        }
        let isReal = (obj["is_real_vehicle"] as? Bool) ?? true
        if !isReal {
            let reason = str("rejection_reason")
            throw IdentificationError.notRealVehicle(
                reason.isEmpty
                    ? "That does not look like a real vehicle. Screens, prints, toys and models do not count — scan a real vehicle in public."
                    : reason)
        }
        let make = str("make"), model = str("model")
        guard !make.isEmpty else {
            throw IdentificationError.aiFailed("Scanner AI could not identify this vehicle.")
        }
        let matched = VehicleCatalog.match(make: make, model: model)
        let value = int("estimated_value_usd")
        return IdentificationResult(
            year: int("year") > 0 ? int("year") : (matched?.midYear ?? 2022),
            make: make, model: model, trim: str("trim"),
            category: str("category").isEmpty ? (matched?.category ?? "Other") : str("category"),
            colorName: str("color").isEmpty ? "Unknown" : str("color"),
            valueUSD: value > 0 ? value : (matched?.valueUSD ?? 20000),
            confidence: min(max(dbl("confidence"), 0), 1),
            isRealVehicle: true,
            candidates: matched.map { [$0] } ?? [],
            sourceNote: "Identified by Scanner AI.")
    }
}

/// Picks AI when a key is saved, otherwise on-device. AI errors fall back
/// to on-device with the failure surfaced in the result note — except a
/// fair-play rejection, which is final.
struct ScannerEngine {
    static func identify(image: UIImage) async throws -> IdentificationResult {
        if let key = KeychainStore.loadKey(), !key.isEmpty {
            let ai = AIIdentificationService(settings: ScannerAISettings.load(), apiKey: key)
            do {
                return try await ai.identify(image: image)
            } catch let error as IdentificationError {
                if case .notRealVehicle = error { throw error }
                var fallback = try await OnDeviceIdentificationService().identify(image: image)
                fallback.sourceNote = "Scanner AI failed (\(error.localizedDescription)) Showing the on-device estimate instead."
                return fallback
            }
        }
        return try await OnDeviceIdentificationService().identify(image: image)
    }
}

extension UIImage {
    func scaledForUpload(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in draw(in: CGRect(origin: .zero, size: newSize)) }
    }
}
