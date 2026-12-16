import SwiftUI
import PhotosUI
import AVFoundation

enum ScannerSheet: String, Identifiable {
    case help, garage, leaderboard, profile, bounties
    var id: String { rawValue }
}

/// Scanner home: full-bleed camera/photo over the top ~72% of the
/// screen, dark navy control bar below, HUD result card with a
/// connector dot on the photo. Sheets slide over it; no tab bar.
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
    @State private var resultExpanded = true
    @State private var pressStartedAt: Date?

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
        // NOTE: no .ignoresSafeArea() on the GeometryReader — that
        // zeroes geo.safeAreaInsets and drops the overlay onto the
        // status bar. Size to the full screen and offset instead.
        GeometryReader { geo in
            let safeTop = geo.safeAreaInsets.top
            let safeBottom = geo.safeAreaInsets.bottom
            let fullHeight = geo.size.height + safeTop + safeBottom
            let photoHeight = fullHeight * 0.72
            ZStack(alignment: .top) {
                Theme.barBg.ignoresSafeArea()
                VStack(spacing: 0) {
                    photoArea(height: photoHeight, width: geo.size.width,
                              safeTop: safeTop)
                    Spacer(minLength: 0)
                }
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    bottomBar(height: fullHeight - photoHeight,
                              safeBottom: safeBottom)
                }
            }
            .frame(width: geo.size.width, height: fullHeight)
            .offset(y: -safeTop)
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
                case .bounties: BountiesSheet()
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

    // MARK: Photo area (full-bleed, top ~72%)

    private func photoArea(height: CGFloat, width: CGFloat, safeTop: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Color.black
            if let frozenImage, phase != .idle {
                Image(uiImage: frozenImage)
                    .resizable().scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
            } else if camera.isRunning {
                CameraPreview(session: camera.session)
                    .frame(width: width, height: height)
                    .clipped()
            } else {
                ZStack {
                    LinearGradient(colors: [Theme.raised, Theme.bg],
                                   startPoint: .top, endPoint: .bottom)
                    VStack(spacing: 12) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(Theme.cyan)
                        Text("Camera unavailable")
                            .font(Theme.display(19, .heavy))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Use a photo or the demo scan below")
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.top, 70)
                }
            }

            // Top scrim so the overlay reads over any photo.
            LinearGradient(colors: [Color.black.opacity(0.55), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 190)
                .allowsHitTesting(false)

            if case .holding = phase {
                scanLine(in: CGSize(width: width, height: height))
            }

            if phase == .idle || isHolding {
                CornerBrackets(inset: bracketInset, arm: 34, locked: bracketsLocked)
                    .padding(.top, safeTop + 124)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
            }

            VStack(alignment: .leading, spacing: 12) {
                topBar
                bountiesPill
                Spacer(minLength: 0)
                if phase == .idle {
                    hintPill
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, safeTop + 8)
            .padding(.bottom, 20)

            if case .result(let id) = phase,
               let vehicle = store.garage.first(where: { $0.id == id }) {
                resultOverlay(vehicle, width: width)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 14)
                    .padding(.bottom, resultExpanded ? 10 : 118)
                    .transition(.opacity.combined(with: .offset(y: 14)))
            }
        }
        .frame(width: width, height: height)
        .clipped()
    }

    /// Alias shown in the top pill, pre-truncated so it always
    /// reads like "Driver-27…" and can never collapse to "...".
    private var pillAlias: String {
        let alias = store.profile?.alias ?? "Driver"
        return alias.count > 10 ? String(alias.prefix(9)) + "…" : alias
    }

    private var topBar: some View {
        HStack(spacing: 6) {
            LogoView(compact: true)
            Spacer(minLength: 2)
            Button { sheet = .profile } label: {
                HStack(spacing: 7) {
                    Text(pillAlias)
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Rectangle().fill(Theme.hairline).frame(width: 1, height: 20)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.flame)
                    Text("\(store.currentStreak)")
                        .font(Theme.display(15, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 11)
                .frame(height: 44)
                .fixedSize(horizontal: true, vertical: false)
                .background(Capsule().fill(Theme.pillBg))
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Profile, \(store.currentStreak) day streak")

            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.pillBg))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
            .accessibilityLabel("Share your garage")
            Button { sheet = .help } label: {
                Image(systemName: "questionmark")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.pillBg))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("How it works")
        }
    }

    private var shareText: String {
        "My Grand Vault garage is worth \(Theme.money(store.garageTotalUSD)). Scan cars, grow your garage, climb the leaderboard: \(store.referralLink)"
    }

    private var bountiesPill: some View {
        Button { sheet = .bounties } label: {
            HStack(spacing: 10) {
                Image(systemName: "target")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Theme.cyan)
                Text("Daily Bounties")
                    .font(Theme.font(16, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 22)
                Text("\(store.completedBountyCount)/3")
                    .font(Theme.display(16, .heavy))
                    .foregroundStyle(Theme.cyan)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(Capsule().fill(Theme.pillBg))
            .overlay(Capsule().stroke(Theme.cyan.opacity(0.55), lineWidth: 1.2))
            .shadow(color: Theme.cyan.opacity(0.25), radius: 8)
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel("Daily Bounties, \(store.completedBountyCount) of 3 complete")
    }

    private var hintPill: some View {
        Text(cameraUnavailable ? "Camera unavailable — Photo or Demo"
                               : "Frame the whole vehicle")
            .font(Theme.font(13, .bold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Capsule().fill(Theme.pillBg))
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
    }

    private var bracketInset: CGFloat {
        if case .holding(let progress) = phase {
            return 26 - CGFloat(progress) * 12
        }
        return 14
    }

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
            .fill(LinearGradient(colors: [.clear, Theme.cyan, Theme.mint, .clear],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(height: 3)
            .shadow(color: Theme.cyan.opacity(0.8), radius: 6)
            .padding(.horizontal, 28)
            .offset(y: 150 + CGFloat(progress) * max(size.height - 240, 80))
    }

    // MARK: Result card + connector

    /// Connector dot anchored around 62% x of the photo, line running
    /// down-left then vertically into the top of the card, as in the
    /// reference. Tap or swipe the card to expand/collapse.
    private func resultOverlay(_ vehicle: ScannedVehicle, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            connector(width: width - 28,
                      height: resultExpanded ? 64 : 120)
            if resultExpanded {
                expandedCard(vehicle)
            } else {
                collapsedCard(vehicle)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    withAnimation(Theme.springy()) {
                        if value.translation.height > 24 { resultExpanded = false }
                        if value.translation.height < -24 { resultExpanded = true }
                    }
                }
        )
    }

    private func connector(width: CGFloat, height: CGFloat) -> some View {
        let dotX = width * 0.62
        let footX = width * 0.30
        return ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: dotX, y: 13))
                path.addLine(to: CGPoint(x: footX, y: height - 16))
                path.addLine(to: CGPoint(x: footX, y: height))
            }
            .stroke(Theme.cyan, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .shadow(color: Theme.cyan.opacity(0.7), radius: 4)
            Circle()
                .stroke(Theme.cyan, lineWidth: 3)
                .frame(width: 26, height: 26)
                .overlay(Circle().fill(Theme.textPrimary).frame(width: 11, height: 11))
                .shadow(color: Theme.cyan.opacity(0.8), radius: 6)
                .offset(x: dotX - 13, y: 0)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func expandedCard(_ vehicle: ScannedVehicle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header, reference layout: small mint "Added to garage"
            // on its own row (X at the far right of that row only),
            // then name left / huge mint total right on one baseline.
            // Nothing squeezes the left column, so neither line wraps.
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.mint)
                Text("Added to garage")
                    .font(Theme.font(16, .bold))
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 8)
                Button { dismissResult() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.raised))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel("Dismiss result")
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(vehicle.shortTitle + (vehicle.trim.isEmpty ? "" : " \(vehicle.trim)"))
                    .font(Theme.display(23, .heavy))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                Text("+" + Theme.money(vehicle.totalValueUSD))
                    .font(Theme.display(30, .heavy))
                    .tracking(-1)
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .shadow(color: Theme.mint.opacity(0.3), radius: 6)
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            VStack(spacing: 10) {
                BreakdownRows(vehicle: vehicle, compact: true)
                if let days = vehicle.streakDaysAtScan, days >= 1 {
                    StreakBanner(days: days)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(Theme.springy()) { resultExpanded = false }
            }

            HStack(spacing: 10) {
                Button("Not this vehicle?") { showCorrection = true }
                    .font(Theme.font(14, .bold))
                    .foregroundStyle(Theme.cyan)
                Spacer()
                Text(vehicle.category + (vehicle.isDemo ? " · Demo" : ""))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.textMuted)
                Button {
                    withAnimation(Theme.springy()) { resultExpanded = false }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel("Collapse result")
            }
            // Only the offline-estimate honesty note rides on the
            // card; full source detail lives on the vehicle page.
            if let sourceNote = vehicle.sourceNote,
               sourceNote.lowercased().contains("offline")
                || sourceNote.lowercased().contains("estimate") {
                Text(sourceNote)
                    .font(Theme.font(12, .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hudSurface(cut: 20, topNotch: true)
    }

    private func collapsedCard(_ vehicle: ScannedVehicle) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.mint)
                    Text("Added to garage")
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.mint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Text(vehicle.shortTitle)
                    .font(Theme.display(22, .heavy))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
            }
            Spacer(minLength: 6)
            Text("+" + Theme.money(vehicle.totalValueUSD))
                .font(Theme.display(30, .heavy))
                .tracking(-1)
                .foregroundStyle(Theme.mintDim)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Image(systemName: "chevron.up")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.textMuted)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.navyCard.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 20)
            .stroke(Theme.cyan.opacity(0.45), lineWidth: 1.5))
        .shadow(color: Color.black.opacity(0.5), radius: 16)
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture {
            withAnimation(Theme.springy()) { resultExpanded = true }
        }
    }

    private func dismissResult() {
        withAnimation(Theme.easeOut(0.24)) {
            phase = .idle
            frozenImage = nil
            resultExpanded = true
        }
    }

    // MARK: Bottom control bar

    private func bottomBar(height: CGFloat, safeBottom: CGFloat) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .top) {
                sideButton(systemName: "trophy.fill", label: "Leaderboard",
                           color: Theme.gold) { sheet = .leaderboard }
                Spacer()
                scanButton
                    .offset(y: -24)
                Spacer()
                sideButton(systemName: "door.garage.closed", label: "Garage",
                           color: Theme.textPrimary) { sheet = .garage }
            }
            .padding(.horizontal, 22)

            HStack(spacing: 28) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Photo", systemImage: "photo")
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.textSecondary)
                }
                Button {
                    Task { await demoScan() }
                } label: {
                    Label("Demo scan", systemImage: "play.circle.fill")
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(PressButtonStyle())
            }
            .padding(.top, 2)
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
        .padding(.bottom, max(safeBottom, 10))
        .frame(height: height)
        .background(Theme.barBg)
    }

    private func sideButton(systemName: String, label: String, color: Color,
                            action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Image(systemName: systemName)
                    .font(.system(size: 25, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 66, height: 66)
                    .background(Circle().fill(Theme.card))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1.2))
                    .shadow(color: color.opacity(0.15), radius: 6)
            }
            .buttonStyle(PressButtonStyle())
            Text(label)
                .font(Theme.font(13, .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(width: 88)
        .padding(.top, 22)
    }

    private var scanProgress: Double? {
        switch phase {
        case .holding(let p): return p
        case .identifying(let p): return p
        case .result: return 1
        case .idle: return nil
        }
    }

    private var scanButton: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Theme.mint)
                    .frame(width: 88, height: 88)
                Circle()
                    .stroke(Theme.ringGradient, lineWidth: 5)
                    .frame(width: 98, height: 98)
                if let progress = scanProgress, progress < 1 {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.onPrimary.opacity(0.55),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 78, height: 78)
                        .rotationEffect(.degrees(-90))
                }
                if case .result = phase {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 46, weight: .semibold))
                        .foregroundStyle(Theme.onPrimary)
                } else {
                    ScanBracketIcon(color: Theme.onPrimary, lineWidth: 4)
                        .frame(width: 40, height: 40)
                }
            }
            .shadow(color: Theme.mint.opacity(0.55), radius: 18)
            .shadow(color: Theme.pink.opacity(0.30), radius: 30)
            .scaleEffect(isHolding ? 0.96 : 1)
            .animation(Theme.easeOut(0.15), value: isHolding)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in beginHold() }
                    .onEnded { _ in endHold() }
            )
            .accessibilityLabel(scanButtonLabel)

            Text(scanButtonLabel)
                .font(Theme.display(17, .heavy))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(height: 24)
        }
    }

    private var isHolding: Bool {
        if case .holding = phase { return true }
        return false
    }

    private var scanButtonLabel: String {
        switch phase {
        case .holding(let p), .identifying(let p):
            return "\(Int((p * 100).rounded()))%"
        case .result:
            return "100%"
        case .idle:
            return cameraUnavailable ? "Tap to retry" : "Hold to scan"
        }
    }

    // MARK: Hold-to-lock flow (1 second)

    private func beginHold() {
        // On the result card, a tap on the centre button dismisses;
        // holding it starts the next scan instead.
        if case .result = phase {
            if pressStartedAt == nil { pressStartedAt = Date() }
            guard let started = pressStartedAt,
                  Date().timeIntervalSince(started) > 0.45 else { return }
            dismissResult()
            pressStartedAt = nil
        }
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
        let wasResultTap: Bool = {
            if case .result = phase, let started = pressStartedAt {
                return Date().timeIntervalSince(started) <= 0.45
            }
            return false
        }()
        pressStartedAt = nil
        holdConsumed = false
        if wasResultTap {
            dismissResult()
            return
        }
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
            let added = await finish(result: result, image: image,
                                     isDemo: isDemo, bundledName: bundledName)
            progressTask.cancel()
            if added {
                phase = .identifying(1)
                try? await Task.sleep(nanoseconds: 250_000_000)
                Haptics.success()
                withAnimation(Theme.springy()) {
                    resultExpanded = true
                    // finish() stored the id in pendingResultID
                    if let id = pendingResultID { phase = .result(id) }
                }
            }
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

    @State private var pendingResultID: UUID?

    /// Build the vehicle, run the fair-play check, claim World
    /// First, record the streak day, compute the breakdown and add
    /// to the garage. Returns false when the scan was blocked.
    private func finish(result: IdentificationResult, image: UIImage,
                        isDemo: Bool, bundledName: String?) async -> Bool {
        // Bundled-catalog match supplies specs and the Vice match when
        // the identified vehicle is a Vice equivalent; otherwise the
        // specs are typical for the body category.
        let matched = VehicleCatalog.match(make: result.make, model: result.model)
        let vice = matched.flatMap { VehicleCatalog.vice(for: $0) }
        let typical = VehicleCatalog.typicalSpecs(category: result.category)
        var vehicle = ScannedVehicle(
            year: result.year, make: result.make, model: result.model, trim: result.trim,
            category: result.category, colorName: result.colorName,
            valueUSD: result.valueUSD, viceBonusUSD: 0,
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
            return false
        }
        // World First: real named cars only (not the offline
        // estimate with an empty make, not demo scans). An
        // unreachable backend simply means no row.
        var worldFirst = false
        if !isDemo && !result.make.isEmpty {
            if let claimed = await WorldFirstService.claim(
                make: result.make, model: result.model, deviceID: store.deviceID) {
                worldFirst = claimed
                vehicle.claimedKey = vehicle.claimKey
            }
        }
        // Streak day is recorded for every added scan, then the
        // breakdown is computed with today's streak length.
        let streakDays = store.recordScanDay()
        let breakdown = ScoreEngine.breakdown(
            base: vehicle.valueUSD, category: vehicle.category,
            isVice: vice != nil, worldFirst: worldFirst, streakDays: streakDays)
        ScoreEngine.apply(breakdown, streakDays: streakDays, to: &vehicle)
        if bundledName == nil {
            vehicle.photoFileName = store.savePhoto(image)
        }
        store.add(vehicle)   // also evaluates Daily Bounties
        pendingResultID = vehicle.id
        return true
    }

    // MARK: Correction (re-claim + recompute when the car changes)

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
        if updated.year < entry.yearFrom || updated.year > entry.yearTo {
            updated.year = entry.midYear
        }
        updated.trim = ""
        updated.sourceNote = "Corrected by you."
        showCorrection = false
        Task { await finalizeCorrection(updated) }
    }

    /// Correction picked from the free NHTSA car database. Photo,
    /// colour and scan date stay; a bundled-catalog match (including
    /// a Vice equivalent) supplies category, specs and value when one
    /// exists, otherwise the scanned category is kept and the value
    /// comes from the category formula.
    private func applyDatabaseCorrection(make: String, model: String, year: Int,
                                         to vehicle: ScannedVehicle) {
        if let entry = VehicleCatalog.match(make: make, model: model) {
            var updated = vehicle
            updated.make = make
            updated.model = model
            updated.year = year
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
            updated.trim = ""
            updated.sourceNote = "Corrected by you."
            showCorrection = false
            Task { await finalizeCorrection(updated) }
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
        updated.sourceNote = "Corrected by you."
        showCorrection = false
        Task { await finalizeCorrection(updated) }
    }

    /// Recompute the breakdown for a corrected vehicle. World First
    /// is re-claimed only when the corrected make/model differs from
    /// the key already claimed for this record (tracked on the
    /// vehicle), so the same car can never claim twice. The streak
    /// length from the original scan day is kept.
    private func finalizeCorrection(_ vehicle: ScannedVehicle) async {
        var updated = vehicle
        var worldFirst = (updated.worldFirstBonusUSD ?? 0) > 0
        if !updated.isDemo && !updated.make.isEmpty
            && updated.claimedKey != updated.claimKey {
            if let claimed = await WorldFirstService.claim(
                make: updated.make, model: updated.model, deviceID: store.deviceID) {
                worldFirst = claimed
                updated.claimedKey = updated.claimKey
            } else {
                // Backend unreachable: no World First row, and the
                // claimed key stays unset so correcting again retries.
                worldFirst = false
            }
        }
        let streakDays = updated.streakDaysAtScan ?? 0
        let breakdown = ScoreEngine.breakdown(
            base: updated.valueUSD, category: updated.category,
            isVice: updated.isVice, worldFirst: worldFirst, streakDays: streakDays)
        ScoreEngine.apply(breakdown, streakDays: streakDays, to: &updated)
        store.replace(updated)   // also re-evaluates Daily Bounties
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

// MARK: - Daily Bounties sheet

struct BountiesSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: "Daily Bounties",
                            trailing: "\(store.completedBountyCount)/3") { dismiss() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Three bounties a day. Each one you complete adds +$1,000 bounty credit to your garage total.")
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)

                        ForEach(store.todaysBounties) { state in
                            bountyRow(state)
                        }

                        if store.bountyCreditUSD > 0 {
                            HStack {
                                Image(systemName: "target")
                                    .foregroundStyle(Theme.gold)
                                Text("Bounty credit earned so far")
                                    .font(Theme.font(15, .bold))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text("+" + Theme.money(store.bountyCreditUSD))
                                    .font(Theme.display(18, .heavy))
                                    .foregroundStyle(Theme.gold)
                            }
                            .padding(16)
                            .cardSurface()
                        }

                        Text("Bounties reset at midnight local time. Credit is credited once per bounty per day, stays in your garage total, and counts on the leaderboard.")
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private func bountyRow(_ state: AppStore.BountyState) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(state.isComplete ? Theme.mint : Theme.raised)
                    .frame(width: 48, height: 48)
                Image(systemName: state.isComplete ? "checkmark" : "target")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(state.isComplete ? Theme.onPrimary : Theme.cyan)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(state.bounty.title)
                    .font(Theme.font(16, .bold))
                    .foregroundStyle(Theme.textPrimary)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.raised)
                        Capsule().fill(LinearGradient(
                            colors: [Theme.cyan, Theme.mint],
                            startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width
                                   * CGFloat(state.progress) / CGFloat(state.bounty.target))
                    }
                }
                .frame(height: 6)
                Text("\(state.progress)/\(state.bounty.target)")
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.cyan)
            }
            Spacer()
            Text(state.isComplete ? "+\(Theme.money(Bounty.rewardUSD))"
                                  : Theme.money(Bounty.rewardUSD))
                .font(Theme.display(17, .heavy))
                .foregroundStyle(state.isComplete ? Theme.mint : Theme.gold)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .stroke(state.isComplete ? Theme.mint.opacity(0.6) : Theme.hairline,
                    lineWidth: 1.2))
        .shadow(color: state.isComplete ? Theme.mint.opacity(0.15) : .clear, radius: 8)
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
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.cyan)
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
                                .font(Theme.font(15, .bold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(entry.category) · \(entry.yearFrom)–\(entry.yearTo)")
                                .font(Theme.mono(12))
                                .foregroundStyle(Theme.textMuted)
                        }
                        Spacer()
                        if entry.viceID != nil {
                            Text("Vice")
                                .font(Theme.font(13, .bold))
                                .foregroundStyle(Theme.pink)
                        }
                        Text(Theme.money(entry.valueUSD))
                            .font(Theme.display(15, .heavy))
                            .foregroundStyle(Theme.mint)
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
                .font(Theme.display(19, .heavy))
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
                            .font(Theme.font(15, .bold))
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
            .font(Theme.font(13, .bold))
            .foregroundStyle(Theme.cyan)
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
         "Point the camera at a real vehicle in public, frame the whole vehicle, then press and hold the mint scan button for 1 second to lock. The percentage under the button tracks the lock and identification."),
        ("We estimate the value",
         "The scan photo is sent to Grand Vault AI, which identifies the make, model, year and trim and estimates the base value. If the identification is wrong, tap Not this vehicle? on the result card and pick the right one."),
        ("Bonuses stack on the base value",
         "World First: +50% if nobody has claimed that make and model before. Vice bonus: +25% when the car matches a Vice vehicle. Rarity: Rare +$2,500, Epic +$7,500, Legendary +$15,000, based on base value. The result card shows every row you earned; tap it to collapse or expand."),
        ("Keep your streak alive",
         "Scan on consecutive days to build a streak. At 3 days every scan earns +2% of base value, 7 days +5%, and 14 days +10%. Miss a day and the streak resets."),
        ("Daily Bounties",
         "Three bounties rotate every day — tap the Daily Bounties pill on the scanner. Each completed bounty adds +$1,000 bounty credit to your garage total."),
        ("Climb the leaderboard",
         "Drivers are ranked by total garage value, bounty credit included. Scan more valuable vehicles to climb.")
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
                                    .font(Theme.display(15, .heavy))
                                    .foregroundStyle(Theme.onPrimary)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Theme.mint))
                                    .shadow(color: Theme.mint.opacity(0.2), radius: 5)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(step.0)
                                        .font(Theme.font(17, .bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(step.1)
                                        .font(Theme.font(14))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                        Divider().background(Theme.hairline)
                        Text("Fair play")
                            .font(Theme.font(17, .bold))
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
