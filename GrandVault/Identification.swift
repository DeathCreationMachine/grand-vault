import Foundation
import UIKit
import Vision
import Security

/// Scanner identification. Three engines behind one protocol, in
/// priority order (see ScannerEngine):
///  - AIIdentificationService: the user's own OpenAI-compatible vision
///    endpoint + key (Keychain only), when they have saved a key.
///  - BackendIdentificationService (default): Grand Vault's backend
///    (Cloudflare Worker + Workers AI vision model). The scan photo is
///    sent for identification only; the backend is stateless and does
///    not store it.
///  - OnDeviceIdentificationService: Vision classification + colour,
///    fully offline. It only knows body style, so it returns an honest
///    category-level estimate — never a guessed make/model.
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
            return tr("No vehicle was recognised. Frame the whole vehicle and try again.")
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

        // Honest category-level result. Vision knows the body style,
        // not the make/model/year, so none is invented: make stays
        // empty (title renders as e.g. "Sedan (estimate)"), the year is
        // an assumed age used only for the value formula, and the
        // correction picker offers real candidates to pick from.
        let candidates = Array(VehicleCatalog.all.filter { $0.category == category }.prefix(12))
        let assumedYear = VehicleValuation.currentYear - 5
        return IdentificationResult(
            year: assumedYear, make: "",
            model: VehicleCategories.estimateName(for: category), trim: "",
            category: category, colorName: color,
            valueUSD: VehicleValuation.estimate(category: category, year: assumedYear),
            confidence: min(bestConfidence * 0.6, 0.45), isRealVehicle: true,
            candidates: candidates,
            sourceNote: "Offline body-style estimate — connect to identify the exact car, or tap Not this vehicle? to pick it.")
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
            throw IdentificationError.aiFailed(tr("Scanner AI endpoint is not a valid URL."))
        }
        let scaled = image.scaledForUpload(maxDimension: 1024)
        guard let jpeg = scaled.jpegData(compressionQuality: 0.75) else {
            throw IdentificationError.aiFailed(tr("Could not prepare the photo for Scanner AI."))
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
            throw IdentificationError.aiFailed(trf("Scanner AI request failed (HTTP %@). Check the key, endpoint and model in Settings → Scanner AI.", "\(code)"))
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw IdentificationError.aiFailed(tr("Scanner AI returned an unreadable response."))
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
            throw IdentificationError.aiFailed(tr("Scanner AI returned invalid JSON."))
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
                    ? tr("That does not look like a real vehicle. Screens, prints, toys and models do not count — scan a real vehicle in public.")
                    : reason)
        }
        let rawMake = str("make")
        guard !rawMake.isEmpty else {
            throw IdentificationError.aiFailed(tr("Scanner AI could not identify this vehicle."))
        }
        let make = MakeNormalizer.normalized(rawMake)
        let model = MakeNormalizer.modelWithoutMakePrefix(make: make, model: str("model"))
        let matched = VehicleCatalog.match(make: make, model: model)
        let category = VehicleCategories.normalized(
            str("category"), fallback: matched?.category ?? "Other")
        let rawYear = int("year")
        let year = (1950...(VehicleValuation.currentYear + 1)).contains(rawYear)
            ? rawYear : (matched?.midYear ?? VehicleValuation.currentYear - 5)
        let value = int("estimated_value_usd")
        return IdentificationResult(
            year: year,
            make: make, model: model, trim: str("trim"),
            category: category,
            colorName: str("color").isEmpty ? "Unknown" : str("color"),
            valueUSD: VehicleValuation.isSane(value)
                ? value
                : (matched?.valueUSD
                   ?? VehicleValuation.estimate(category: category, year: year)),
            confidence: IdentificationResult.normalizedConfidence(dbl("confidence")),
            isRealVehicle: true,
            candidates: matched.map { [$0] }
                ?? Array(VehicleCatalog.all.filter { $0.category == category }.prefix(12)),
            sourceNote: "Identified by your Scanner AI — tap Not this vehicle? to correct it.")
    }
}

/// Identification priority:
///  1. The user's own Scanner AI key, when saved in Settings. If that
///     fails, fall back to the offline estimate only — a user who
///     configured their own endpoint is not silently rerouted to the
///     Grand Vault backend.
///  2. The Grand Vault AI backend (default).
///  3. The offline on-device body-style estimate, when the backend is
///     unreachable or errors.
/// A "not a real vehicle" verdict from either AI engine is final and
/// never falls back.
struct ScannerEngine {
    static func identify(image: UIImage) async throws -> IdentificationResult {
        if let key = KeychainStore.loadKey(), !key.isEmpty {
            let ai = AIIdentificationService(settings: ScannerAISettings.load(), apiKey: key)
            do {
                return try await ai.identify(image: image)
            } catch let error as IdentificationError {
                if case .notRealVehicle = error { throw error }
                var fallback = try await OnDeviceIdentificationService().identify(image: image)
                fallback.sourceNote = "Your Scanner AI failed (\(error.localizedDescription)) " + fallback.sourceNote
                return fallback
            }
        }
        do {
            return try await BackendIdentificationService().identify(image: image)
        } catch let error as IdentificationError {
            if case .notRealVehicle = error { throw error }
            var fallback = try await OnDeviceIdentificationService().identify(image: image)
            fallback.sourceNote = "Could not reach Grand Vault AI. " + fallback.sourceNote
            return fallback
        } catch {
            var fallback = try await OnDeviceIdentificationService().identify(image: image)
            fallback.sourceNote = "Could not reach Grand Vault AI. " + fallback.sourceNote
            return fallback
        }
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

extension IdentificationResult {
    /// Confidence as 0...1; a 0...100 percentage is scaled down.
    static func normalizedConfidence(_ raw: Double) -> Double {
        if raw > 1 && raw <= 100 { return raw / 100 }
        return min(max(raw, 0), 1)
    }
}

// MARK: - Grand Vault AI backend (default)

/// Default identification: POST the scan photo (downscaled to at most
/// 1024px, JPEG ~0.7) to the Grand Vault backend, a stateless
/// Cloudflare Worker running a Workers AI vision model. The photo is
/// sent for identification only and is not stored server-side; no
/// alias, account or location is sent with it.
///
/// Contract:
///   POST /identify  {"image_base64": "<base64 JPEG>"}
///   200 {"is_real_vehicle": bool, "make": string, "model": string,
///        "year_estimate": int|null, "year_range": [int, int]|null,
///        "trim": string, "body_category": string, "color": string,
///        "value_usd_estimate": int|null, "confidence": number,
///        "source": "workers-ai"}
///   Errors: {"error": string} with 400/413/429/502.
struct BackendIdentificationService: IdentificationService {
    static let endpoint = URL(string: "https://grand-vault-api.abdulrahman-apps.workers.dev/identify")!

    func identify(image: UIImage) async throws -> IdentificationResult {
        let scaled = image.scaledForUpload(maxDimension: 1024)
        guard let jpeg = scaled.jpegData(compressionQuality: 0.7) else {
            throw IdentificationError.aiFailed(tr("Could not prepare the photo for identification."))
        }
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["image_base64": jpeg.base64EncodedString()])
        request.timeoutInterval = 30

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw IdentificationError.aiFailed(tr("Grand Vault AI is unreachable."))
        }
        guard let http = response as? HTTPURLResponse else {
            throw IdentificationError.aiFailed(tr("Grand Vault AI returned an unreadable response."))
        }
        guard http.statusCode == 200 else {
            var serverError: String?
            if let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                serverError = dict["error"] as? String
            }
            if http.statusCode == 429 {
                throw IdentificationError.aiFailed(serverError ?? tr("Grand Vault AI is rate limited right now."))
            }
            throw IdentificationError.aiFailed(
                serverError ?? trf("Grand Vault AI request failed (HTTP %@).", "\(http.statusCode)"))
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw IdentificationError.aiFailed(tr("Grand Vault AI returned invalid JSON."))
        }
        return try Self.parse(obj, image: image)
    }

    static func parse(_ obj: [String: Any], image: UIImage) throws -> IdentificationResult {
        func str(_ keys: String...) -> String {
            for key in keys {
                if let value = obj[key] as? String,
                   !value.trimmingCharacters(in: .whitespaces).isEmpty {
                    return value.trimmingCharacters(in: .whitespaces)
                }
            }
            return ""
        }
        func int(_ key: String) -> Int? {
            if let number = obj[key] as? NSNumber { return number.intValue }
            if let text = obj[key] as? String { return Int(text) }
            return nil
        }
        func dbl(_ key: String) -> Double {
            if let number = obj[key] as? NSNumber { return number.doubleValue }
            if let text = obj[key] as? String { return Double(text) ?? 0 }
            return 0
        }

        let isReal = (obj["is_real_vehicle"] as? Bool) ?? true
        guard isReal else {
            throw IdentificationError.notRealVehicle(
                tr("That does not look like a real vehicle. Screens, prints, toys and models do not count — scan a real vehicle in public."))
        }
        let rawMake = str("make")
        guard !rawMake.isEmpty else {
            throw IdentificationError.aiFailed(tr("Grand Vault AI could not identify this vehicle."))
        }
        let make = MakeNormalizer.normalized(rawMake)
        // Prefer an explicit vehicle-model key if the backend ever
        // sends one alongside its own model name; otherwise "model".
        let model = MakeNormalizer.modelWithoutMakePrefix(
            make: make, model: str("vehicle_model", "model_name", "car_model", "model"))
        let matched = VehicleCatalog.match(make: make, model: model)
        let category = VehicleCategories.normalized(
            str("body_category", "category"), fallback: matched?.category ?? "Other")

        let validYears = 1950...(VehicleValuation.currentYear + 1)
        var year: Int?
        if let estimate = int("year_estimate"), validYears.contains(estimate) {
            year = estimate
        } else if let range = obj["year_range"] as? [Any], range.count == 2,
                  let low = (range[0] as? NSNumber)?.intValue,
                  let high = (range[1] as? NSNumber)?.intValue,
                  validYears.contains(low), validYears.contains(high), low <= high {
            year = (low + high) / 2
        }
        let resolvedYear = year ?? matched?.midYear ?? VehicleValuation.currentYear - 5

        let backendValue = int("value_usd_estimate") ?? 0
        let value = VehicleValuation.isSane(backendValue)
            ? backendValue
            : (matched?.valueUSD
               ?? VehicleValuation.estimate(category: category, year: resolvedYear))
        let color = str("color")
        let confidence = IdentificationResult.normalizedConfidence(dbl("confidence"))

        return IdentificationResult(
            year: resolvedYear, make: make, model: model, trim: str("trim"),
            category: category,
            colorName: color.isEmpty
                ? OnDeviceIdentificationService.dominantColorName(of: image) : color,
            valueUSD: value,
            confidence: confidence > 0 ? confidence : 0.7,
            isRealVehicle: true,
            candidates: matched.map { [$0] }
                ?? Array(VehicleCatalog.all.filter { $0.category == category }.prefix(12)),
            sourceNote: "Identified by Grand Vault AI — tap Not this vehicle? to correct it.")
    }
}

// MARK: - Photo perceptual hash (fair play)

/// 8x8 average perceptual hash of a scan photo: the photo is reduced
/// to 8x8 grayscale, each cell becomes one bit (brighter than the
/// mean or not), stored as 16 hex characters. Two scans of the same
/// framing land within a few bits of each other; different vehicles
/// or framings land far apart. This is the ONLY duplicate signal —
/// make/model/year/colour never block a scan.
enum PhotoHash {
    /// Hamming distance at or below this counts as the same photo.
    static let duplicateThreshold = 6

    static func averageHash(of image: UIImage) -> String? {
        guard let cg = image.cgImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: 8 * 8 * 4)
        guard let ctx = CGContext(
            data: &pixels, width: 8, height: 8, bitsPerComponent: 8,
            bytesPerRow: 8 * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        var gray: [Double] = []
        gray.reserveCapacity(64)
        for index in 0..<64 {
            let r = Double(pixels[index * 4])
            let g = Double(pixels[index * 4 + 1])
            let b = Double(pixels[index * 4 + 2])
            gray.append(0.299 * r + 0.587 * g + 0.114 * b)
        }
        let mean = gray.reduce(0, +) / 64
        var bits: UInt64 = 0
        for value in gray {
            bits = (bits << 1) | (value >= mean ? 1 : 0)
        }
        return String(format: "%016llx", bits)
    }

    /// Bits that differ between two hashes; nil if either is malformed.
    static func hammingDistance(_ a: String, _ b: String) -> Int? {
        guard let lhs = UInt64(a, radix: 16), let rhs = UInt64(b, radix: 16) else {
            return nil
        }
        return (lhs ^ rhs).nonzeroBitCount
    }

    static func isSamePhoto(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b, let distance = hammingDistance(a, b) else { return false }
        return distance <= duplicateThreshold
    }
}

// MARK: - NHTSA vPIC car database (free, no key)

/// The free US NHTSA vPIC database backs the correction picker, so
/// almost any make/model can be picked, not just the bundled catalog.
/// It is US-market data — broad (12k+ makes including obscure ones),
/// not literally every car ever made. Identification itself is the
/// vision model; vPIC only supplies names for correction.
///
///   GET /api/vehicles/GetAllMakes?format=json
///   GET /api/vehicles/GetModelsForMake/{make}?format=json
///
/// Makes are cached in UserDefaults and refreshed after 30 days (a
/// stale cache is used if a refresh fails); models are cached per
/// make. Offline with no cache, the bundled catalog makes are used.
enum CarDatabaseAPI {
    private static let base = "https://vpic.nhtsa.dot.gov/api/vehicles"
    private static let makesCacheKey = "vpicMakesCache"
    private static let makesCacheDateKey = "vpicMakesCacheDate"
    private static let modelsCacheKey = "vpicModelsCache"

    private struct MakesResponse: Decodable {
        struct Row: Decodable { let Make_Name: String? }
        let Results: [Row]
    }
    private struct ModelsResponse: Decodable {
        struct Row: Decodable { let Model_Name: String? }
        let Results: [Row]
    }

    /// All makes (raw vPIC names). Throws only when there is no cache
    /// and the network fetch fails; callers fall back to bundled makes.
    static func fetchMakes() async throws -> [String] {
        let defaults = UserDefaults.standard
        let cached = defaults.stringArray(forKey: makesCacheKey)
        let cachedAt = defaults.object(forKey: makesCacheDateKey) as? Date
        if let cached, !cached.isEmpty, let cachedAt,
           Date().timeIntervalSince(cachedAt) < 30 * 24 * 60 * 60 {
            return cached
        }
        do {
            let url = URL(string: "\(base)/GetAllMakes?format=json")!
            let data = try await fetch(url)
            let decoded = try JSONDecoder().decode(MakesResponse.self, from: data)
            let makes = cleaned(decoded.Results.compactMap { $0.Make_Name })
            guard !makes.isEmpty else { throw IdentificationError.aiFailed(tr("Empty make list.")) }
            defaults.set(makes, forKey: makesCacheKey)
            defaults.set(Date(), forKey: makesCacheDateKey)
            return makes
        } catch {
            if let cached, !cached.isEmpty { return cached }
            throw error
        }
    }

    /// Models for one make (raw vPIC make name), cached per make.
    static func fetchModels(make: String) async throws -> [String] {
        let defaults = UserDefaults.standard
        var cache = defaults.dictionary(forKey: modelsCacheKey) as? [String: [String]] ?? [:]
        if let models = cache[make], !models.isEmpty { return models }
        let pathAllowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let encoded = make.addingPercentEncoding(withAllowedCharacters: pathAllowed) ?? make
        let url = URL(string: "\(base)/GetModelsForMake/\(encoded)?format=json")!
        let data = try await fetch(url)
        let decoded = try JSONDecoder().decode(ModelsResponse.self, from: data)
        let models = cleaned(decoded.Results.compactMap { $0.Model_Name })
        if !models.isEmpty {
            cache[make] = models
            defaults.set(cache, forKey: modelsCacheKey)
        }
        return models
    }

    private static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw IdentificationError.aiFailed(tr("Car database request failed."))
        }
        return data
    }

    /// Trim, drop empties, de-duplicate case-insensitively, sort.
    private static func cleaned(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { continue }
            result.append(trimmed)
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

// MARK: - World First claim

/// World First check against the Grand Vault backend. After a real
/// named car is identified (never for the offline body-style
/// estimate with an empty make), the app
/// claims the make/model:
///
///   POST /claim  {"make": string, "model": string,
///                 "device_id": "<stable per-install UUID>"}
///   200 {"world_first": bool, ...}
///
/// `world_first: true` earns the +50% World First row. Any error,
/// timeout or unreadable answer returns nil: no row, and the scan
/// is never blocked. Only make, model and the per-install device
/// id are sent — no photo, alias or location.
enum WorldFirstService {
    static let endpoint = URL(string: "https://grand-vault-api.abdulrahman-apps.workers.dev/claim")!

    /// True/false on a definitive backend answer, nil when the
    /// backend is unreachable or errors.
    static func claim(make: String, model: String, deviceID: String) async -> Bool? {
        guard !make.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "make": make, "model": model, "device_id": deviceID
        ])
        request.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        if let value = obj["world_first"] as? Bool { return value }
        if let value = obj["worldFirst"] as? Bool { return value }
        return nil
    }
}
