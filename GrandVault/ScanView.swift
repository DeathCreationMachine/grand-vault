import SwiftUI
import PhotosUI
import AVFoundation

enum ScannerSheet: String, Identifiable {
    case help, garage, leaderboard, profile
    var id: String { rawValue }
}

/// Scanner home. Sheets slide over it; there is no tab bar.
struct ScanView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var camera = CameraController()

    enum Phase: Equatable {
        case idle
        case holding(Double)       // 0...1 lock progress
        case identifying(Double)   // 0...1
        case result(UUID)          // scanned vehicle id
    }
    @State private var phase: Phase = .idle
    @State private var sheet: ScannerSheet?
    @State private var alert: ScannerAlert?
    @State private var holdTask: Task<Void, Never>?
    @State private var lastTick = 0
    @State private var demoIndex = 0
    @State private var photoItem: PhotosPickerItem?
    @State private var showCorrection = false
    @State private var frozenImage: UIImage?
    @State private var holdConsumed = false
    @State private var lastRetryAt = Date.distantPast

    enum ScannerAlert: Identifiable {
        case cameraUnavailable
        case rejected(String)
        case cooldown(Int)
        case failed(String)
        var id: String {
            switch self {
            case .cameraUnavailable: return "camera"
            case .rejected: return "rejected"
            case .cooldown: return "cooldown"
            case .failed: return "failed"
            }
        }
    }

    private var cameraUnavailable: Bool {
        !camera.isAuthorized || !camera.isRunning
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                viewport
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 20)
                Spacer(minLength: 16)
                bottomRow
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 20)
            }
        }
        .onAppear { camera.requestAccessAndStart() }
        .onDisappear { camera.stop() }
        .sheet(item: $sheet) { which in
            Group {
                switch which {
                case .help: HelpSheet()
                case .garage: GarageSheet()
                case .leaderboard: LeaderboardSheet()
                case .profile: ProfileSheet()
                }
            }
            .environmentObject(store)
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showCorrection) {
            if case .result(let id) = phase,
               let vehicle = store.garage.first(where: { $0.id == id }) {
                CorrectionSheet(vehicle: vehicle,
                                onPickCatalog: { entry in
                                    applyCorrection(entry, to: vehicle)
                                },
                                onPickDatabase: { make, model, year in
                                    applyDatabaseCorrection(make: make, model: model,
                                                            year: year, to: vehicle)
                                })
                .environmentObject(store)
                .presentationDragIndicator(.hidden)
            }
        }
        .alert(item: $alert) { alert in
            switch alert {
            case .cameraUnavailable:
                return Alert(
                    title: Text("Camera unavailable"),
                    message: Text("Grand Vault needs camera access to scan real vehicles. Allow camera access in Settings, or use a photo or the demo scan instead."),
                    dismissButton: .default(Text("OK")))
            case .rejected(let reason):
                return Alert(title: Text("Not a real vehicle"),
                             message: Text(reason),
                             dismissButton: .default(Text("OK")))
            case .cooldown(let seconds):
                return Alert(title: Text("Already scanned"),
                             message: Text("Fair play: the same vehicle can be added once per 90 seconds, and that photo looks like the scan you just added. Try again in \(seconds)s, or scan a different vehicle."),
                             dismissButton: .default(Text("OK")))
            case .failed(let message):
                return Alert(title: Text("Scan failed"),
                             message: Text(message),
                             dismissButton: .default(Text("OK")))
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await identify(image: image, isDemo: false, bundledName: nil)
                }
                photoItem = nil
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            LogoView(compact: true)
            Spacer()
            Button { sheet = .profile } label: {
                Text(store.profile?.alias ?? "Driver")
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .frame(maxWidth: 96)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressButtonStyle())
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
            IconCircleButton(systemName: "questionmark") { sheet = .help }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 12)
    }

    private var shareText: String {
        "My Grand Vault garage is worth \(Theme.money(store.garageTotalUSD)). Scan cars, grow your garage, climb the leaderboard: \(store.referralLink)"
    }

    // MARK: Viewport band

    private var viewport: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: Theme.sheetRadius).fill(Color.black)
                if let frozenImage, phase != .idle {
                    Image(uiImage: frozenImage)
                        .resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else if camera.isRunning {
                    CameraPreview(session: camera.session)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                        Text("Camera unavailable")
                            .font(Theme.font(15, .medium))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Use a photo or the demo scan below")
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                if case .holding = phase {
                    scanLine(in: geo.size)
                }

                CornerBrackets(inset: bracketInset, locked: bracketsLocked)
                    .padding(4)

                VStack {
                    statusPill
                    Spacer()
                }
                .padding(.top, 16)

                if case .identifying(let progress) = phase {
                    identifyingOverlay(progress: progress)
                }

                if case .result(let id) = phase,
                   let vehicle = store.garage.first(where: { $0.id == id }) {
                    resultCard(vehicle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.top, 56)
                        .padding(.leading, 16)
                        .transition(.opacity.combined(with: .offset(y: 8)))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.sheetRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.sheetRadius).stroke(Theme.hairline, lineWidth: 1))
        }
        .frame(height: 428)
    }

    private var bracketInset: CGFloat {
        if case .holding(let progress) = phase {
            return 28 - CGFloat(progress) * 12
        }
        return 16
    }

    /// Brackets turn amber once the vehicle is locked in.
    private var bracketsLocked: Bool {
        switch phase {
        case .identifying, .result: return true
        case .holding(let progress): return progress >= 1
        case .idle: return false
        }
    }

    private func scanLine(in size: CGSize) -> some View {
        let progress: Double = {
            if case .holding(let p) = phase { return p }
            return 0
        }()
        return Rectangle()
            .fill(Theme.accent)
            .frame(height: 2)
            .padding(.horizontal, 32)
            .offset(y: -size.height / 2 + 40 + CGFloat(progress) * (size.height - 80))
    }

    private var statusPill: some View {
        Text(statusText)
            .font(Theme.font(13, .medium))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg.opacity(0.82)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.hairline, lineWidth: 1))
    }

    private var statusText: String {
        switch phase {
        case .idle: return cameraUnavailable ? "Camera unavailable" : "Frame the whole vehicle"
        case .holding: return "Hold steady…"
        case .identifying: return "Identifying…"
        case .result: return "Added to your garage"
        }
    }

    private func identifyingOverlay(progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("Identifying")
                    .font(Theme.font(15, .medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(Int(progress * 100))%")
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.textSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.raised)
                    Capsule().fill(Theme.accent)
                        .frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 4)
        }
        .padding(16)
        .frame(width: 240)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.bg.opacity(0.88)))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .stroke(Theme.hairline, lineWidth: 1))
    }

    private func resultCard(_ vehicle: ScannedVehicle) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Added to your garage")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
                Text(vehicle.title + (vehicle.trim.isEmpty ? "" : " \(vehicle.trim)"))
                    .font(Theme.font(17, .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    CategoryLabel(category: vehicle.category)
                    if vehicle.isDemo {
                        Text("Demo")
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                Text(Theme.money(vehicle.totalValueUSD))
                    .font(Theme.mono(20, .medium))
                    .foregroundStyle(Theme.textPrimary)
                if vehicle.viceBonusUSD > 0 {
                    ViceBonusText(bonusUSD: vehicle.viceBonusUSD)
                }
                if let sourceNote = vehicle.sourceNote, !sourceNote.isEmpty {
                    Text(sourceNote)
                        .font(Theme.font(12))
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Not this vehicle?") { showCorrection = true }
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(16)
            .frame(width: 228, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.hairline, lineWidth: 1))

            // Connector line + dot down to the vehicle.
            VStack(spacing: 0) {
                Rectangle().fill(Theme.accent).frame(width: 1, height: 44)
                Circle().fill(Theme.accent).frame(width: 8, height: 8)
            }
            .padding(.leading, 32)
        }
    }

    // MARK: Bottom row

    private var bottomRow: some View {
        HStack(alignment: .top) {
            sideButton(systemName: "trophy", label: "Leaderboard") {
                sheet = .leaderboard
            }
            Spacer()
            scanButton
            Spacer()
            sideButton(systemName: "house", label: "Garage") {
                sheet = .garage
            }
        }
    }

    private func sideButton(systemName: String, label: String,
                            action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Image(systemName: systemName)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(Theme.card))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressButtonStyle())
            Text(label)
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(width: 88)
        .padding(.top, 20)
    }

    private var scanButton: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.textPrimary)
                    .frame(width: 88, height: 88)
                if case .holding(let progress) = phase {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 88, height: 88)
                        .rotationEffect(.degrees(-90))
                }
                ScanBracketIcon(color: Theme.onPrimary, lineWidth: 3)
                    .frame(width: 40, height: 40)
            }
            .scaleEffect(isHolding ? 0.98 : 1)
            .animation(Theme.easeOut(0.15), value: isHolding)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in beginHold() }
                    .onEnded { _ in endHold() }
            )
            .accessibilityLabel("Hold to scan")

            Text(scanButtonLabel)
                .font(Theme.font(15, .medium))
                .foregroundStyle(Theme.textPrimary)

            HStack(spacing: 24) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Photo", systemImage: "photo")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Button {
                    Task { await demoScan() }
                } label: {
                    Label("Demo scan", systemImage: "play.circle")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(PressButtonStyle())
            }
        }
    }

    private var isHolding: Bool {
        if case .holding = phase { return true }
        return false
    }

    private var scanButtonLabel: String {
        switch phase {
        case .identifying: return "Identifying…"
        case .result: return "Hold to scan again"
        default: return cameraUnavailable ? "Tap to retry" : "Hold to scan"
        }
    }

    // MARK: Hold-to-lock flow (1 second)

    private func beginHold() {
        guard holdTask == nil, !holdConsumed else { return }
        if case .identifying = phase { return }
        if cameraUnavailable {
            guard Date().timeIntervalSince(lastRetryAt) > 1 else { return }
            lastRetryAt = Date()
            camera.requestAccessAndStart()
            if !camera.isAuthorized { alert = .cameraUnavailable }
            return
        }
        frozenImage = nil
        lastTick = 0
        phase = .holding(0)
        holdTask = Task {
            let start = Date()
            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(start)
                let progress = min(elapsed / 1.0, 1)
                await MainActor.run {
                    phase = .holding(progress)
                    let quarter = Int(progress * 4)
                    if quarter > lastTick { lastTick = quarter; Haptics.tick() }
                }
                if progress >= 1 { break }
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                holdTask = nil
                holdConsumed = true
                Haptics.lock()
                captureAndIdentify()
            }
        }
    }

    private func endHold() {
        holdConsumed = false
        guard case .holding(let progress) = phase, progress < 1 else { return }
        holdTask?.cancel()
        holdTask = nil
        phase = .idle
    }

    private func captureAndIdentify() {
        camera.capturePhoto { image in
            Task { @MainActor in
                if let image {
                    await identify(image: image, isDemo: false, bundledName: nil)
                } else {
                    phase = .idle
                    alert = .failed("The camera could not capture a photo. Try again.")
                }
            }
        }
    }

    // MARK: Identification

    private func identify(image: UIImage, isDemo: Bool, bundledName: String?,
                          preset: IdentificationResult? = nil) async {
        frozenImage = image
        phase = .identifying(0)
        let progressTask = Task {
            let start = Date()
            while !Task.isCancelled {
                let p = min(Date().timeIntervalSince(start) / 1.6, 0.92)
                await MainActor.run {
                    if case .identifying = phase { phase = .identifying(p) }
                }
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
        }
        do {
            let result: IdentificationResult
            if let preset {
                try await Task.sleep(nanoseconds: 1_200_000_000)
                result = preset
            } else {
                result = try await ScannerEngine.identify(image: image)
            }
            progressTask.cancel()
            phase = .identifying(1)
            try? await Task.sleep(nanoseconds: 250_000_000)
            finish(result: result, image: image, isDemo: isDemo, bundledName: bundledName)
        } catch let error as IdentificationError {
            progressTask.cancel()
            phase = .idle
            frozenImage = nil
            Haptics.warning()
            if case .notRealVehicle(let reason) = error {
                alert = .rejected(reason)
            } else {
                alert = .failed(error.localizedDescription)
            }
        } catch {
            progressTask.cancel()
            phase = .idle
            frozenImage = nil
            alert = .failed(error.localizedDescription)
        }
    }

    private func finish(result: IdentificationResult, image: UIImage,
                        isDemo: Bool, bundledName: String?) {
        // Bundled-catalog match supplies specs and the Vice bonus when
        // the identified vehicle is a Vice equivalent; otherwise the
        // specs are typical for the body category.
        let matched = VehicleCatalog.match(make: result.make, model: result.model)
        let vice = matched.flatMap { VehicleCatalog.vice(for: $0) }
        let bonus = vice != nil ? result.valueUSD / 4 : 0
        let typical = VehicleCatalog.typicalSpecs(category: result.category)
        var vehicle = ScannedVehicle(
            year: result.year, make: result.make, model: result.model, trim: result.trim,
            category: result.category, colorName: result.colorName,
            valueUSD: result.valueUSD, viceBonusUSD: bonus,
            viceID: vice?.id, viceName: vice?.fictionalName,
            weightKg: matched?.weightKg ?? typical.weightKg,
            powerHp: matched?.powerHp ?? typical.powerHp,
            torqueNm: matched?.torqueNm ?? typical.torqueNm,
            zeroTo100: matched?.zeroTo100 ?? typical.zeroTo100,
            topSpeedKmh: matched?.topSpeedKmh ?? typical.topSpeedKmh,
            seats: matched?.seats ?? typical.seats,
            bundledPhotoName: bundledName, isDemo: isDemo, confidence: result.confidence,
            // Demo scans carry no hash, so they can never be blocked
            // by (or trigger) the same-photo fair-play check.
            photoHash: isDemo ? nil : PhotoHash.averageHash(of: image),
            sourceNote: result.sourceNote)
        if let cooldown = store.duplicateCooldown(for: vehicle) {
            phase = .idle
            frozenImage = nil
            Haptics.warning()
            alert = .cooldown(Int(cooldown.rounded(.up)))
            return
        }
        if bundledName == nil {
            vehicle.photoFileName = store.savePhoto(image)
        }
        store.add(vehicle)
        Haptics.success()
        withAnimation(Theme.easeOut(0.32)) {
            phase = .result(vehicle.id)
        }
    }

    private func applyCorrection(_ entry: VehicleCatalogEntry, to vehicle: ScannedVehicle) {
        var updated = vehicle
        updated.make = entry.make
        updated.model = entry.model
        updated.category = entry.category
        updated.valueUSD = entry.valueUSD
        updated.weightKg = entry.weightKg
        updated.powerHp = entry.powerHp
        updated.torqueNm = entry.torqueNm
        updated.zeroTo100 = entry.zeroTo100
        updated.topSpeedKmh = entry.topSpeedKmh
        updated.seats = entry.seats
        updated.viceID = entry.viceID
        updated.viceName = entry.viceName
        updated.viceBonusUSD = entry.viceID != nil ? entry.valueUSD / 4 : 0
        if updated.year < entry.yearFrom || updated.year > entry.yearTo {
            updated.year = entry.midYear
        }
        updated.trim = ""
        updated.sourceNote = "Corrected by you."
        store.replace(updated)
        showCorrection = false
    }

    /// Correction picked from the free NHTSA car database. Photo,
    /// colour and scan date stay; a bundled-catalog match (including
    /// a Vice equivalent) supplies category, specs and value when one
    /// exists, otherwise the scanned category is kept and the value
    /// comes from the category formula.
    private func applyDatabaseCorrection(make: String, model: String, year: Int,
                                         to vehicle: ScannedVehicle) {
        if let entry = VehicleCatalog.match(make: make, model: model) {
            applyCorrection(entry, to: vehicle)
            if var updated = store.garage.first(where: { $0.id == vehicle.id }) {
                updated.year = year
                updated.make = make
                updated.model = model
                store.replace(updated)
            }
            return
        }
        var updated = vehicle
        updated.make = make
        updated.model = model
        updated.year = year
        updated.trim = ""
        updated.valueUSD = VehicleValuation.estimate(category: updated.category, year: year)
        let typical = VehicleCatalog.typicalSpecs(category: updated.category)
        updated.weightKg = typical.weightKg
        updated.powerHp = typical.powerHp
        updated.torqueNm = typical.torqueNm
        updated.zeroTo100 = typical.zeroTo100
        updated.topSpeedKmh = typical.topSpeedKmh
        updated.seats = typical.seats
        updated.viceID = nil
        updated.viceName = nil
        updated.viceBonusUSD = 0
        updated.sourceNote = "Corrected by you."
        store.replace(updated)
        showCorrection = false
    }

    // MARK: Demo scan (bundled photos, clearly labelled)

    private func demoScan() async {
        let demos: [(asset: String, result: IdentificationResult)] = [
            ("DemoSUV", IdentificationResult(
                year: 2023, make: "Toyota", model: "Corolla Cross", trim: "LE",
                category: "SUVs", colorName: "Silver", valueUSD: 26000,
                confidence: 0.82, isRealVehicle: true,
                sourceNote: "Demo scan with a bundled photo.")),
            ("DemoSedan", IdentificationResult(
                year: 2022, make: "Hyundai", model: "Sonata", trim: "SEL",
                category: "Sedans", colorName: "Grey", valueUSD: 24000,
                confidence: 0.78, isRealVehicle: true,
                sourceNote: "Demo scan with a bundled photo.")),
            ("HeroSports", IdentificationResult(
                year: 2024, make: "Ford", model: "Mustang GT", trim: "",
                category: "Muscle", colorName: "Orange", valueUSD: 43000,
                confidence: 0.74, isRealVehicle: true,
                sourceNote: "Demo scan with a bundled photo."))
        ]
        let demo = demos[demoIndex % demos.count]
        demoIndex += 1
        guard let image = UIImage(named: demo.asset) else { return }
        await identify(image: image, isDemo: true, bundledName: demo.asset, preset: demo.result)
    }
}

// MARK: - Correction picker

/// "Not this vehicle?" — quick picks from the bundled catalog first,
/// then every make/model in the free NHTSA vPIC database: search a
/// make, tap it, pick the model and year. Your photo, colour and
/// scan date stay the same either way.
struct CorrectionSheet: View {
    let vehicle: ScannedVehicle
    var onPickCatalog: (VehicleCatalogEntry) -> Void
    var onPickDatabase: (String, String, Int) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var makes: [String] = []
    @State private var makesLoaded = false
    @State private var makesFailed = false
    @State private var selectedMake: String?
    @State private var models: [String] = []
    @State private var modelsLoading = false
    @State private var modelsFailed = false
    @State private var correctionYear: Int

    init(vehicle: ScannedVehicle,
         onPickCatalog: @escaping (VehicleCatalogEntry) -> Void,
         onPickDatabase: @escaping (String, String, Int) -> Void) {
        self.vehicle = vehicle
        self.onPickCatalog = onPickCatalog
        self.onPickDatabase = onPickDatabase
        _correctionYear = State(initialValue: vehicle.year)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Quick picks: catalog matches for the search, or same-category
    /// candidates before the user types anything.
    private var quickPicks: [VehicleCatalogEntry] {
        if trimmedQuery.isEmpty {
            return Array(VehicleCatalog.all
                .filter { $0.category == vehicle.category }.prefix(12))
        }
        return Array(VehicleCatalog.search(query).prefix(40))
    }

    /// Makes matching the search. With no search, the bundled makes
    /// are shown; typing searches the full vPIC list (12k+ makes,
    /// capped for display). Bundled makes are merged in so the list
    /// still works offline.
    private var visibleMakes: [String] {
        let bundled = VehicleCatalog.bundledMakes
        if trimmedQuery.isEmpty { return bundled }
        var seen = Set<String>()
        var result: [String] = []
        for make in bundled + makes {
            let display = MakeNormalizer.displayName(make)
            guard display.lowercased().contains(trimmedQuery),
                  seen.insert(display.lowercased()).inserted else { continue }
            result.append(make)
            if result.count >= 60 { break }
        }
        return result
    }

    private var visibleModels: [String] {
        if trimmedQuery.isEmpty { return Array(models.prefix(400)) }
        return Array(models
            .filter { $0.lowercased().contains(trimmedQuery) }.prefix(400))
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: "Not this vehicle?") { dismiss() }
                Text("Pick the correct vehicle. Your photo and scan date stay the same.")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                    TextField(selectedMake == nil ? "Search make or model" : "Search model",
                              text: $query)
                        .foregroundStyle(Theme.textPrimary)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .stroke(Theme.hairline, lineWidth: 1))
                .padding(Theme.pagePadding)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        if let selectedMake {
                            modelList(make: selectedMake)
                        } else {
                            makeList
                        }
                    }
                }
            }
        }
        .task {
            guard !makesLoaded else { return }
            do {
                makes = try await CarDatabaseAPI.fetchMakes()
            } catch {
                makesFailed = true
            }
            makesLoaded = true
        }
        .task(id: selectedMake) {
            guard let make = selectedMake else { return }
            modelsLoading = true
            modelsFailed = false
            models = []
            do {
                models = try await CarDatabaseAPI.fetchModels(make: make)
            } catch {
                modelsFailed = true
            }
            modelsLoading = false
        }
    }

    // MARK: Makes + quick picks

    @ViewBuilder
    private var makeList: some View {
        if !quickPicks.isEmpty {
            sectionLabel("Quick picks")
            ForEach(quickPicks) { entry in
                Button { onPickCatalog(entry) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.displayName)
                                .font(Theme.font(15, .medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(entry.category) · \(entry.yearFrom)–\(entry.yearTo)")
                                .font(Theme.mono(12))
                                .foregroundStyle(Theme.textMuted)
                        }
                        Spacer()
                        if entry.viceID != nil {
                            Text("Vice")
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.accent)
                        }
                        Text(Theme.money(entry.valueUSD))
                            .font(Theme.mono(14))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .buttonStyle(PressButtonStyle())
                Divider().background(Theme.hairline).padding(.leading, 20)
            }
        }

        sectionLabel("All makes")
        Text(makesNote)
            .font(Theme.font(13))
            .foregroundStyle(Theme.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        ForEach(visibleMakes, id: \.self) { make in
            Button {
                query = ""
                selectedMake = make
            } label: {
                HStack {
                    Text(MakeNormalizer.displayName(make))
                        .font(Theme.font(15, .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .buttonStyle(PressButtonStyle())
            Divider().background(Theme.hairline).padding(.leading, 20)
        }
        if visibleMakes.isEmpty && trimmedQuery.isEmpty == false {
            Text("No makes match that search.")
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
    }

    private var makesNote: String {
        if makesFailed {
            return "Could not load the full car database. Showing bundled makes — check your connection and reopen to search every make."
        }
        if !makesLoaded {
            return "Loading the free NHTSA car database…"
        }
        return "Search to browse every make in the free NHTSA car database, then pick the model."
    }

    // MARK: Models for one make

    @ViewBuilder
    private func modelList(make: String) -> some View {
        Button {
            selectedMake = nil
            query = ""
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .regular))
                Text("All makes")
                    .font(Theme.font(14))
            }
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .buttonStyle(PressButtonStyle())

        HStack {
            Text(MakeNormalizer.displayName(make))
                .font(Theme.font(17, .medium))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Text("Year")
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
            Stepper(value: $correctionYear,
                    in: 1950...(VehicleValuation.currentYear + 1)) {
                Text("\(correctionYear)")
                    .font(Theme.mono(15))
                    .foregroundStyle(Theme.textPrimary)
            }
            .fixedSize()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        Divider().background(Theme.hairline).padding(.leading, 20)

        if modelsLoading {
            Text("Loading models…")
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        } else if modelsFailed {
            VStack(alignment: .leading, spacing: 12) {
                Text("Could not load models for this make. Check your connection and try again.")
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.textSecondary)
                Button("Try again") {
                    let retry = selectedMake
                    selectedMake = nil
                    DispatchQueue.main.async { selectedMake = retry }
                }
                .font(Theme.font(14, .medium))
                .foregroundStyle(Theme.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        } else if models.isEmpty {
            Text("No models are listed for this make in the database. Go back and try another make, or use a quick pick.")
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        } else if visibleModels.isEmpty {
            Text("No models match that search.")
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        } else {
            ForEach(visibleModels, id: \.self) { model in
                Button {
                    onPickDatabase(MakeNormalizer.normalized(make), model, correctionYear)
                } label: {
                    HStack {
                        Text(model)
                            .font(Theme.font(15, .medium))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(correctionYear)")
                            .font(Theme.mono(13))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .buttonStyle(PressButtonStyle())
                Divider().background(Theme.hairline).padding(.leading, 20)
            }
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(13, .medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)
    }
}

// MARK: - Help

struct HelpSheet: View {
    @Environment(\.dismiss) var dismiss

    private let steps: [(String, String)] = [
        ("Scan a real vehicle",
         "Point the camera at a real vehicle in public, frame the whole vehicle, then press and hold the scan button for 1 second to lock."),
        ("We estimate the value",
         "The scan photo is sent to Grand Vault AI, which identifies the make, model, year and trim and estimates the value. That value is added to your garage. If the identification is wrong, tap Not this vehicle? and pick the right one."),
        ("Vice vehicles earn a bonus",
         "Some vehicles match a Vice vehicle. Those earn a +25% bonus on top of their value and are added to your Vice collection in the garage."),
        ("Climb the leaderboard",
         "Drivers are ranked by total garage value. Scan more valuable vehicles to climb.")
    ]

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: "How it works") { dismiss() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: 16) {
                                Text("\(index + 1)")
                                    .font(Theme.mono(13))
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Theme.card))
                                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(step.0)
                                        .font(Theme.font(16, .medium))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(step.1)
                                        .font(Theme.font(14))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                        Divider().background(Theme.hairline)
                        Text("Fair play")
                            .font(Theme.font(16, .medium))
                            .foregroundStyle(Theme.textPrimary)
                        Text("The same vehicle can be added once per 90 seconds. Screens, prints, toys and scale models do not count — only real vehicles in public. Never scan while driving.")
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 32)
                }
            }
        }
    }
}
