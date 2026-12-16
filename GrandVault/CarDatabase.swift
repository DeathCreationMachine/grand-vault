import Foundation

/// A real-world vehicle the scanner can recognise / the user can pick in
/// the correction list. Covers every Vice equivalent plus common vehicles.
struct VehicleCatalogEntry: Identifiable, Hashable {
    var id: String { "\(make)|\(model)" }
    let make: String
    let model: String
    let category: String
    let yearFrom: Int
    let yearTo: Int
    let weightKg: Int
    let powerHp: Int
    let torqueNm: Int
    let zeroTo100: Double
    let topSpeedKmh: Int
    let seats: Int
    let valueUSD: Int
    var viceID: String?
    var viceName: String?

    var displayName: String { "\(make) \(model)" }
    var midYear: Int { (yearFrom + yearTo) / 2 }
}

enum VehicleCatalog {
    /// Split "Mercedes-Benz C 300 Coupe" -> make "Mercedes-Benz", model rest.
    /// Multi-word makes handled explicitly.
    private static let multiWordMakes = [
        "Mercedes-Benz", "Mercedes-AMG", "Land Rover", "Aston Martin",
        "Harley-Davidson", "Alfa Romeo", "John Deere", "Boston Whaler",
        "Ineos", "Mini"
    ]

    static func splitMakeModel(_ realName: String) -> (make: String, model: String) {
        for make in multiWordMakes where realName.hasPrefix(make + " ") {
            return (make, String(realName.dropFirst(make.count + 1)))
        }
        let parts = realName.split(separator: " ", maxSplits: 1)
        if parts.count == 2 { return (String(parts[0]), String(parts[1])) }
        return (realName, "")
    }

    static let all: [VehicleCatalogEntry] = {
        var entries: [VehicleCatalogEntry] = ViceCatalog.all.map { vice in
            let split = splitMakeModel(vice.realName)
            return VehicleCatalogEntry(
                make: split.make, model: split.model, category: vice.category,
                yearFrom: vice.yearFrom, yearTo: vice.yearTo,
                weightKg: vice.weightKg, powerHp: vice.powerHp,
                torqueNm: vice.torqueNm, zeroTo100: vice.zeroTo100,
                topSpeedKmh: vice.topSpeedKmh, seats: vice.seats,
                valueUSD: vice.valueUSD, viceID: vice.id, viceName: vice.fictionalName)
        }
        entries.append(contentsOf: extras)
        return entries.sorted { $0.displayName < $1.displayName }
    }()

    /// Common vehicles that are not Vice equivalents. Any vehicle counts.
    private static let extras: [VehicleCatalogEntry] = [
        entry("Toyota", "RAV4", "SUVs", 2019, 2025, 1625, 203, 249, 8.1, 190, 5, 32000),
        entry("Honda", "CR-V", "SUVs", 2017, 2025, 1600, 190, 243, 7.8, 190, 5, 31000),
        entry("Nissan", "Rogue", "SUVs", 2018, 2025, 1575, 201, 245, 7.6, 190, 5, 30000),
        entry("Hyundai", "Tucson", "SUVs", 2016, 2025, 1610, 187, 241, 8.8, 190, 5, 29000),
        entry("Kia", "Sportage", "SUVs", 2017, 2025, 1620, 187, 241, 8.6, 190, 5, 28500),
        entry("Subaru", "Outback", "SUVs", 2015, 2025, 1650, 182, 239, 8.7, 190, 5, 33000),
        entry("Mazda", "CX-5", "SUVs", 2017, 2025, 1625, 187, 252, 8.2, 190, 5, 30000),
        entry("Ford", "Escape", "SUVs", 2017, 2025, 1560, 181, 264, 7.9, 190, 5, 28000),
        entry("Chevrolet", "Equinox", "SUVs", 2018, 2025, 1570, 175, 275, 8.0, 190, 5, 27500),
        entry("Volkswagen", "Tiguan", "SUVs", 2018, 2025, 1700, 184, 300, 8.4, 200, 5, 30000),
        entry("Toyota", "Prius", "Compacts", 2016, 2025, 1400, 194, 300, 7.2, 180, 5, 29000),
        entry("Tesla", "Model 3", "Sedans", 2017, 2025, 1760, 283, 420, 5.6, 201, 5, 40000),
        entry("BMW", "X3", "SUVs", 2018, 2025, 1890, 248, 350, 6.3, 210, 5, 46000),
        entry("Audi", "Q5", "SUVs", 2017, 2025, 1870, 261, 370, 6.1, 210, 5, 45000),
        entry("Mercedes-Benz", "GLC", "SUVs", 2016, 2025, 1880, 255, 400, 6.2, 210, 5, 47000),
        entry("Lexus", "RX", "SUVs", 2016, 2025, 1990, 275, 317, 7.1, 200, 5, 50000),
        entry("Toyota", "Tacoma", "Utility", 2016, 2025, 2000, 278, 359, 7.7, 175, 5, 36000),
        entry("Chevrolet", "Colorado", "Utility", 2015, 2025, 1950, 237, 353, 7.2, 160, 5, 34000),
        entry("Honda", "Ridgeline", "Utility", 2017, 2025, 2050, 280, 355, 6.6, 180, 5, 42000),
        entry("Ford", "Ranger", "Utility", 2019, 2025, 1950, 270, 420, 6.8, 175, 5, 35000),
        entry("Dodge", "Durango", "SUVs", 2014, 2025, 2200, 293, 353, 7.4, 190, 7, 42000),
        entry("GMC", "Yukon", "SUVs", 2015, 2025, 2550, 355, 519, 6.1, 180, 7, 65000),
        entry("Chevrolet", "Tahoe", "SUVs", 2015, 2025, 2500, 355, 519, 6.3, 180, 7, 62000),
        entry("Toyota", "Highlander", "SUVs", 2014, 2025, 2050, 265, 310, 7.2, 190, 7, 42000),
        entry("Honda", "Pilot", "SUVs", 2016, 2025, 2050, 285, 355, 6.9, 180, 7, 43000),
        entry("Kia", "Telluride", "SUVs", 2020, 2025, 2050, 291, 355, 7.0, 190, 7, 42000),
        entry("Hyundai", "Palisade", "SUVs", 2020, 2025, 2050, 291, 355, 7.0, 190, 7, 42000),
        entry("Volkswagen", "Atlas", "SUVs", 2018, 2025, 2050, 269, 370, 7.3, 190, 7, 40000),
        entry("Subaru", "Forester", "SUVs", 2014, 2025, 1600, 182, 239, 8.5, 190, 5, 30000),
        entry("Jeep", "Cherokee", "SUVs", 2014, 2023, 1800, 271, 324, 7.0, 180, 5, 30000),
        entry("Jeep", "Compass", "SUVs", 2017, 2025, 1550, 200, 300, 7.8, 190, 5, 28000),
        entry("Buick", "Enclave", "SUVs", 2018, 2025, 2150, 310, 370, 6.5, 190, 7, 45000),
        entry("Acura", "MDX", "SUVs", 2014, 2025, 2050, 290, 362, 6.4, 190, 7, 52000),
        entry("Infiniti", "QX60", "SUVs", 2014, 2025, 2000, 295, 366, 6.7, 190, 7, 48000),
        entry("Volvo", "XC90", "SUVs", 2016, 2025, 2100, 247, 350, 7.3, 180, 7, 56000),
        entry("Volvo", "XC60", "SUVs", 2018, 2025, 1850, 247, 350, 6.9, 180, 5, 47000),
        entry("Porsche", "Macan", "SUVs", 2015, 2025, 1865, 261, 400, 6.2, 232, 5, 60000),
        entry("Toyota", "Corolla Cross", "SUVs", 2022, 2025, 1450, 169, 205, 9.3, 180, 5, 26000),
        entry("Honda", "HR-V", "SUVs", 2016, 2025, 1450, 158, 187, 9.4, 180, 5, 26000),
        entry("Nissan", "Kicks", "Compacts", 2018, 2025, 1250, 122, 155, 10.2, 170, 5, 22000)
    ]

    private static func entry(_ make: String, _ model: String, _ category: String,
                              _ from: Int, _ to: Int, _ kg: Int, _ hp: Int, _ nm: Int,
                              _ accel: Double, _ top: Int, _ seats: Int, _ value: Int) -> VehicleCatalogEntry {
        VehicleCatalogEntry(make: make, model: model, category: category,
                            yearFrom: from, yearTo: to, weightKg: kg, powerHp: hp,
                            torqueNm: nm, zeroTo100: accel, topSpeedKmh: top,
                            seats: seats, valueUSD: value)
    }

    static func search(_ query: String) -> [VehicleCatalogEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.displayName.lowercased().contains(q) || $0.category.lowercased().contains(q)
        }
    }

    /// Makes in the bundled catalog; offline fallback for the
    /// correction picker's make list when NHTSA vPIC is unreachable.
    static var bundledMakes: [String] {
        Array(Set(all.map { $0.make })).sorted()
    }

    /// Match an identified make/model to a catalog entry (and its Vice twin).
    /// An empty make (offline body-style estimate) never matches, so a
    /// guessed category can never claim a Vice bonus or a fake identity.
    static func match(make: String, model: String) -> VehicleCatalogEntry? {
        let mk = make.trimmingCharacters(in: .whitespaces).lowercased()
        let md = model.trimmingCharacters(in: .whitespaces).lowercased()
        guard !mk.isEmpty else { return nil }
        if let exact = all.first(where: { $0.make.lowercased() == mk && $0.model.lowercased() == md }) {
            return exact
        }
        // Prefer Vice entries so the bonus is recognised.
        let viceFirst = all.sorted { ($0.viceID != nil) && ($1.viceID == nil) }
        return viceFirst.first {
            let name = $0.displayName.lowercased()
            return name.contains(mk) && (md.isEmpty || name.contains(md) || md.contains($0.model.lowercased()))
        }
    }

    static func vice(for entry: VehicleCatalogEntry) -> ViceVehicle? {
        guard let id = entry.viceID else { return nil }
        return ViceCatalog.all.first { $0.id == id }
    }
}

// MARK: - Categories

/// The 15 app categories (same list as the Vice catalog), plus
/// normalisation of whatever wording an identification source returns.
enum VehicleCategories {
    static let all = [
        "Coupes", "Muscle", "Sports", "Super", "SUVs", "Sedans", "Compacts",
        "Motorcycles", "Off-Road", "Vans", "Utility", "Emergency", "Service",
        "Industrial", "Other"
    ]

    /// Map free-form body wording ("sedan", "pickup truck", "supercar")
    /// onto an app category. Falls back when nothing matches.
    static func normalized(_ raw: String, fallback: String = "Other") -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = all.first(where: { $0.lowercased() == text }) { return exact }
        let synonyms: [(String, String)] = [
            ("supercar", "Super"), ("hypercar", "Super"),
            ("sports car", "Sports"), ("sportscar", "Sports"), ("roadster", "Sports"),
            ("muscle", "Muscle"), ("coupe", "Coupes"), ("convertible", "Coupes"),
            ("suv", "SUVs"), ("crossover", "SUVs"), ("estate", "SUVs"),
            ("station wagon", "SUVs"), ("wagon", "SUVs"),
            ("sedan", "Sedans"), ("saloon", "Sedans"), ("limousine", "Sedans"),
            ("hatchback", "Compacts"), ("compact", "Compacts"), ("city car", "Compacts"),
            ("motorcycle", "Motorcycles"), ("motorbike", "Motorcycles"),
            ("scooter", "Motorcycles"), ("moped", "Motorcycles"),
            ("off-road", "Off-Road"), ("offroad", "Off-Road"), ("4x4", "Off-Road"),
            ("minivan", "Vans"), ("van", "Vans"), ("bus", "Vans"),
            ("pickup", "Utility"), ("truck", "Utility"), ("ute", "Utility"),
            ("ambulance", "Emergency"), ("fire", "Emergency"), ("police", "Emergency"),
            ("emergency", "Emergency"), ("service", "Service"),
            ("industrial", "Industrial"), ("tractor", "Industrial")
        ]
        for (word, category) in synonyms where text.contains(word) { return category }
        return all.contains(fallback) ? fallback : "Other"
    }

    /// Singular, human name for an honest offline estimate title,
    /// e.g. "Sedan (estimate)" instead of a guessed make/model.
    static func estimateName(for category: String) -> String {
        switch category {
        case "Coupes": return "Coupe (estimate)"
        case "Muscle": return "Muscle car (estimate)"
        case "Sports": return "Sports car (estimate)"
        case "Super": return "Supercar (estimate)"
        case "SUVs": return "SUV (estimate)"
        case "Sedans": return "Sedan (estimate)"
        case "Compacts": return "Compact car (estimate)"
        case "Motorcycles": return "Motorcycle (estimate)"
        case "Off-Road": return "Off-road vehicle (estimate)"
        case "Vans": return "Van (estimate)"
        case "Utility": return "Pickup / utility vehicle (estimate)"
        case "Emergency": return "Emergency vehicle (estimate)"
        case "Service": return "Service vehicle (estimate)"
        case "Industrial": return "Industrial vehicle (estimate)"
        default: return "Vehicle (estimate)"
        }
    }
}

// MARK: - Valuation fallback

/// Value estimate used only when neither the identification source nor
/// the bundled catalog gives a value (offline estimate, or a correction
/// picked from the NHTSA database with no catalog match).
///
/// Formula: `value = base[category] * 0.88 ^ age`, where
/// `age = max(0, currentYear - year)`, clamped to a minimum of $800 and
/// rounded to the nearest $100. Bases are typical new prices per body
/// category; 0.88 is roughly 12% depreciation per year. The bundled
/// Vice catalog values run far higher (they are generated game values
/// for desirable models), so these bases track ordinary street cars
/// instead. A backend/catalog value always wins over this formula.
enum VehicleValuation {
    static let baseByCategory: [String: Double] = [
        "Sedans": 28_000, "SUVs": 38_000, "Sports": 60_000, "Super": 220_000,
        "Muscle": 45_000, "Coupes": 38_000, "Compacts": 22_000, "Vans": 35_000,
        "Utility": 42_000, "Off-Road": 45_000, "Motorcycles": 14_000,
        "Emergency": 60_000, "Service": 55_000, "Industrial": 90_000,
        "Other": 25_000
    ]

    static var currentYear: Int { Calendar.current.component(.year, from: Date()) }

    static func estimate(category: String, year: Int) -> Int {
        let base = baseByCategory[category] ?? baseByCategory["Other"]!
        let age = max(0, currentYear - year)
        let depreciated = base * pow(0.88, Double(age))
        let rounded = (depreciated / 100).rounded() * 100
        return max(800, Int(rounded))
    }

    /// A value from an identification source is trusted only in a sane
    /// range; anything else falls back to catalog/formula.
    static func isSane(_ value: Int) -> Bool { (500...5_000_000).contains(value) }
}

// MARK: - Category-typical specs

/// Specs shown when the identified vehicle has no bundled-catalog
/// match, so the detail page never presents another car's numbers.
struct CategorySpecs {
    let weightKg: Int
    let powerHp: Int
    let torqueNm: Int
    let zeroTo100: Double
    let topSpeedKmh: Int
    let seats: Int
}

extension VehicleCatalog {
    static func typicalSpecs(category: String) -> CategorySpecs {
        switch category {
        case "Coupes": return CategorySpecs(weightKg: 1500, powerHp: 300, torqueNm: 380, zeroTo100: 5.8, topSpeedKmh: 250, seats: 4)
        case "Muscle": return CategorySpecs(weightKg: 1750, powerHp: 450, torqueNm: 550, zeroTo100: 4.8, topSpeedKmh: 250, seats: 4)
        case "Sports": return CategorySpecs(weightKg: 1400, powerHp: 400, torqueNm: 450, zeroTo100: 4.5, topSpeedKmh: 280, seats: 2)
        case "Super": return CategorySpecs(weightKg: 1400, powerHp: 650, torqueNm: 700, zeroTo100: 3.2, topSpeedKmh: 320, seats: 2)
        case "SUVs": return CategorySpecs(weightKg: 1800, powerHp: 250, torqueNm: 350, zeroTo100: 7.5, topSpeedKmh: 200, seats: 5)
        case "Compacts": return CategorySpecs(weightKg: 1250, powerHp: 140, torqueNm: 180, zeroTo100: 9.5, topSpeedKmh: 180, seats: 5)
        case "Motorcycles": return CategorySpecs(weightKg: 220, powerHp: 80, torqueNm: 80, zeroTo100: 4.5, topSpeedKmh: 200, seats: 2)
        case "Off-Road": return CategorySpecs(weightKg: 2100, powerHp: 280, torqueNm: 400, zeroTo100: 8.0, topSpeedKmh: 180, seats: 5)
        case "Vans": return CategorySpecs(weightKg: 2000, powerHp: 250, torqueNm: 350, zeroTo100: 9.0, topSpeedKmh: 180, seats: 7)
        case "Utility": return CategorySpecs(weightKg: 2100, powerHp: 300, torqueNm: 450, zeroTo100: 7.5, topSpeedKmh: 180, seats: 5)
        case "Emergency": return CategorySpecs(weightKg: 2500, powerHp: 300, torqueNm: 500, zeroTo100: 9.0, topSpeedKmh: 180, seats: 5)
        case "Service": return CategorySpecs(weightKg: 3500, powerHp: 250, torqueNm: 600, zeroTo100: 12.0, topSpeedKmh: 140, seats: 2)
        case "Industrial": return CategorySpecs(weightKg: 8000, powerHp: 400, torqueNm: 1500, zeroTo100: 15.0, topSpeedKmh: 110, seats: 2)
        case "Sedans": return CategorySpecs(weightKg: 1500, powerHp: 190, torqueNm: 250, zeroTo100: 8.0, topSpeedKmh: 210, seats: 5)
        default: return CategorySpecs(weightKg: 1500, powerHp: 200, torqueNm: 300, zeroTo100: 7.5, topSpeedKmh: 200, seats: 5)
        }
    }
}

// MARK: - Make name normalisation

/// Cleans make names from the vision model and from NHTSA vPIC (which
/// returns most makes in ALL CAPS, e.g. "TOYOTA", "MERCEDES-BENZ")
/// into display form, and resolves common aliases.
enum MakeNormalizer {
    private static let aliases: [String: String] = [
        "chevy": "Chevrolet", "vw": "Volkswagen", "mercedes": "Mercedes-Benz",
        "mercedes benz": "Mercedes-Benz", "benz": "Mercedes-Benz",
        "landrover": "Land Rover", "alfa": "Alfa Romeo",
        "aston": "Aston Martin", "harley": "Harley-Davidson",
        "rolls royce": "Rolls-Royce", "bmw": "BMW", "gmc": "GMC",
        "mini": "MINI", "byd": "BYD", "mg": "MG", "ds": "DS Automobiles",
        "ram": "Ram", "kia": "Kia", "fiat": "Fiat", "seat": "SEAT",
        "cupra": "Cupra", "smart": "smart"
    ]

    /// Acronyms that stay uppercase when title-casing an ALL-CAPS make.
    private static let acronyms: Set<String> = [
        "BMW", "GMC", "MINI", "BYD", "MG", "DS", "SEAT", "AMG", "SRT", "USA"
    ]

    static func normalized(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let alias = aliases[trimmed.lowercased()] { return alias }
        return displayName(trimmed)
    }

    /// "MERCEDES-BENZ" -> "Mercedes-Benz", "LAND ROVER" -> "Land Rover",
    /// mixed-case names are returned untouched.
    static func displayName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed == trimmed.uppercased(), trimmed.contains(where: { $0.isLetter }) else {
            return trimmed
        }
        if let alias = aliases[trimmed.lowercased()] { return alias }
        return trimmed.split(separator: " ").map { word in
            word.split(separator: "-").map { part in
                let text = String(part)
                return acronyms.contains(text) ? text : text.capitalized
            }.joined(separator: "-")
        }.joined(separator: " ")
    }

    /// Drop a repeated make prefix from the model ("Toyota Corolla"
    /// with make "Toyota" -> "Corolla").
    static func modelWithoutMakePrefix(make: String, model: String) -> String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = make + " "
        if trimmed.lowercased().hasPrefix(prefix.lowercased()) {
            return String(trimmed.dropFirst(prefix.count))
        }
        return trimmed
    }
}
