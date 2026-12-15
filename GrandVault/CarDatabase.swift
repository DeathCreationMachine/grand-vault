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

    /// Match an identified make/model to a catalog entry (and its Vice twin).
    static func match(make: String, model: String) -> VehicleCatalogEntry? {
        let mk = make.lowercased(), md = model.lowercased()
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
