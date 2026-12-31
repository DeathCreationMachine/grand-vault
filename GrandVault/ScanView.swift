import SwiftUI
import AVFoundation

enum ScannerSheet: String, Identifiable {
    case help, bounties
    var id: String { rawValue }
}

/// Scanner tab: full-bleed camera over the top of the
/// screen, dark navy control bar below with a smaller hold-to-scan
/// button low in thumb reach above the tab bar, HUD result card
/// with a connector dot on the photo. Camera only — no
/// photo-library or demo scans, so every scan is a vehicle in
/// front of you.
struct ScanView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var ads: AdsManager
    @Binding var selectedTab: AppTab
    @Environment(\.scenePhase) private var scenePhase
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
    @State private var showCorrection = false
    @State private var frozenImage: UIImage?
    @State private var holdConsumed = false
    @State private var lastRetryAt = Date.distantPast
    @State private var resultExpanded = true
    @AppStorage("firstScanGuideDismissed")
    private var firstScanGuideDismissed = false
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
            // Compact control bar: 88 ring + label + tab clearance.
            // Camera takes everything else (no dead navy panel).
            let bottomHeight: CGFloat = 88 + 7 + 20 + 14 + Theme.scannerTabClearance
            let photoHeight = max(fullHeight - bottomHeight, fullHeight * 0.55)
            ZStack(alignment: .top) {
                Theme.barBg.ignoresSafeArea()
                VStack(spacing: 0) {
                    photoArea(height: photoHeight, width: geo.size.width,
                              safeTop: safeTop)
                    Spacer(minLength: 0)
                }
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    bottomBar(height: bottomHeight,
                              safeBottom: safeBottom)
                }
            }
            .frame(width: geo.size.width, height: fullHeight)
            .offset(y: -safeTop)
        }
        .onAppear { if selectedTab == .scanner { camera.requestAccessAndStart() } }
        .onDisappear { camera.stop() }
        // TabView keeps this view alive on other tabs; without this
        // the capture session (and its GPU/ISP load) runs forever
        // behind Garage/Leaderboard/Settings — a main lag source.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                if selectedTab == .scanner { camera.requestAccessAndStart() }
            } else { camera.stop() }
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .scanner { camera.requestAccessAndStart() }
            else { camera.stop() }
        }
        .sheet(item: $sheet) { which in
            Group {
                switch which {
                case .help: HelpSheet()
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
                                onPickDatabase: { make, model in
                                    applyDatabaseCorrection(make: make, model: model,
                                                            to: vehicle)
                                })
                .environmentObject(store)
                .presentationDragIndicator(.hidden)
            }
        }
        .alert(item: $alert) { alert in
            switch alert {
            case .cameraUnavailable:
                return Alert(
                    title: Text(tr("Camera unavailable")),
                    message: Text(tr("Grand Vault needs camera access to scan real vehicles. Allow camera access in Settings to scan.")),
                    dismissButton: .default(Text(tr("OK"))))
            case .rejected(let reason):
                return Alert(title: Text(tr("Not a real vehicle")),
                             message: Text(reason),
                             dismissButton: .default(Text(tr("OK"))))
            case .cooldown(let seconds):
                return Alert(title: Text(tr("Already scanned")),
                             message: Text(trf("Fair play: the same vehicle can be added once per 90 seconds, and that photo looks like the scan you just added. Try again in %@s, or scan a different vehicle.", "\(seconds)")),
                             dismissButton: .default(Text(tr("OK"))))
            case .failed(let message):
                return Alert(title: Text(tr("Scan failed")),
                             message: Text(message),
                             dismissButton: .default(Text(tr("OK"))))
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
                        Text(tr("Camera unavailable"))
                            .font(Theme.display(19, .heavy))
                            .foregroundStyle(Theme.textPrimary)
                        Text(tr("Allow camera access in Settings to scan"))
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
                if showFirstScanGuide {
                    firstScanGuide
                }
                Spacer(minLength: 0)
                if phase == .idle && !showFirstScanGuide {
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
        let alias = store.profile?.alias ?? tr("Driver")
        return alias.count > 10 ? String(alias.prefix(9)) + "…" : alias
    }

    private var topBar: some View {
        HStack(spacing: 6) {
            LogoView(compact: true)
            Spacer(minLength: 2)
            Button { selectedTab = .settings } label: {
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
            .accessibilityLabel(trf("Settings, %@ day streak", "\(store.currentStreak)"))

            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.pillBg))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
            .accessibilityLabel(tr("Share your garage"))
            Button { sheet = .help } label: {
                Image(systemName: "questionmark")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.pillBg))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel(tr("How it works"))
        }
    }

    private var shareText: String { store.shareText }

    private var bountiesPill: some View {
        Button { sheet = .bounties } label: {
            HStack(spacing: 10) {
                Image(systemName: "target")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Theme.cyan)
                Text(tr("Daily Bounties"))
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
        .accessibilityLabel(trf("Daily Bounties, %@ of 3 complete", "\(store.completedBountyCount)"))
    }

    /// First-scan success path: shown until the first real scan
    /// lands (or dismissed). Guides to a real camera scan only —
    /// no demo, no photo-library shortcut.
    private var showFirstScanGuide: Bool {
        phase == .idle && store.realScanCount == 0
            && !firstScanGuideDismissed && !cameraUnavailable
    }

    private var firstScanGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.mint)
                Text(tr("Your first scan"))
                    .font(Theme.display(18, .heavy))
                    .tracking(L10n.tracking(-0.5))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button { firstScanGuideDismissed = true } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.raised))
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel(tr("Dismiss guide"))
            }
            Text(tr("Point the camera at a real car near you. We identify the make and model and add its value to your garage."))
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FirstScanTips(compact: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .fill(Theme.navyCard.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .stroke(Theme.mint.opacity(0.55), lineWidth: 1.2))
        .shadow(color: Color.black.opacity(0.45), radius: 14)
    }

    private var hintPill: some View {
        Text(cameraUnavailable ? tr("Camera unavailable")
                               : tr("Frame the whole vehicle"))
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
                Text(tr("Added to garage"))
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
                .accessibilityLabel(tr("Dismiss result"))
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(vehicle.shortTitle)
                    .font(Theme.display(23, .heavy))
                    .tracking(L10n.tracking(-0.5))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                Text("+" + Theme.money(vehicle.totalValueUSD))
                    .font(Theme.display(30, .heavy))
                    .tracking(L10n.tracking(-1))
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
                Button(tr("Not this vehicle?")) { showCorrection = true }
                    .font(Theme.font(14, .bold))
                    .foregroundStyle(Theme.cyan)
                Spacer()
                Text(tr(vehicle.category))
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
                .accessibilityLabel(tr("Collapse result"))
            }
            HStack(spacing: 10) {
                ShareTrophyButton(vehicle: vehicle, compact: true)
                Spacer(minLength: 4)
                Button { sheet = .bounties } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "target")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.cyan)
                        Text(trf("Bounties %@/3",
                                 "\(store.completedBountyCount)"))
                            .font(Theme.font(14, .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(RoundedRectangle(
                        cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(
                        cornerRadius: Theme.controlRadius)
                        .stroke(Theme.cyan.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel(trf("Daily Bounties, %@ of 3 complete",
                                        "\(store.completedBountyCount)"))
            }
            // Only the offline-estimate honesty note rides on the
            // card; full source detail lives on the vehicle page.
            if let sourceNote = vehicle.sourceNote,
               sourceNote.lowercased().contains("offline")
                || sourceNote.lowercased().contains("estimate") {
                Text(L10n.sourceNote(sourceNote))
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
                    Text(tr("Added to garage"))
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.mint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Text(vehicle.shortTitle)
                    .font(Theme.display(22, .heavy))
                    .tracking(L10n.tracking(-0.5))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
            }
            Spacer(minLength: 6)
            Text("+" + Theme.money(vehicle.totalValueUSD))
                .font(Theme.display(30, .heavy))
                .tracking(L10n.tracking(-1))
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
        if case .result = phase {
            ads.resultDismissed()
        }
        withAnimation(Theme.easeOut(0.24)) {
            phase = .idle
            frozenImage = nil
            resultExpanded = true
        }
    }

    // MARK: Bottom control bar

    private func bottomBar(height: CGFloat, safeBottom: CGFloat) -> some View {
        // One control only, centred low in thumb reach just above
        // the tab bar: the hold-to-scan button. No Photo/Demo
        // shortcuts — scanning means a real vehicle in front of
        // the camera.
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            scanButton
                .padding(.bottom, Theme.scannerTabClearance)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background(Theme.barBg)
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
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(Theme.mint)
                    .frame(width: 80, height: 80)
                Circle()
                    .stroke(Theme.ringGradient, lineWidth: 5)
                    .frame(width: 88, height: 88)
                if let progress = scanProgress, progress < 1 {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.onPrimary.opacity(0.55),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 70, height: 70)
                        .rotationEffect(.degrees(-90))
                }
                if case .result = phase {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(Theme.onPrimary)
                } else {
                    ScanBracketIcon(color: Theme.onPrimary, lineWidth: 4)
                        .frame(width: 34, height: 34)
                }
            }
            // One modest shadow: stacked large-radius shadows over
            // a live camera preview force offscreen passes per frame.
            .shadow(color: Theme.mint.opacity(0.35), radius: 10)
            .scaleEffect(isHolding ? 0.96 : 1)
            .animation(Theme.easeOut(0.15), value: isHolding)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in beginHold() }
                    .onEnded { _ in endHold() }
            )
            .accessibilityLabel(scanButtonLabel)

            Text(scanButtonLabel)
                .font(Theme.display(15, .heavy))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(height: 20)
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
            return cameraUnavailable ? tr("Tap to retry") : tr("Hold to scan")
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
                    await identify(image: image)
                } else {
                    phase = .idle
                    alert = .failed(tr("The camera could not capture a photo. Try again."))
                }
            }
        }
    }

    // MARK: Identification

    private func identify(image: UIImage) async {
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
            let result = try await ScannerEngine.identify(image: image)
            let added = await finish(result: result, image: image)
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
    private func finish(result: IdentificationResult, image: UIImage) async -> Bool {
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
            confidence: result.confidence,
            photoHash: PhotoHash.averageHash(of: image),
            sourceNote: result.sourceNote)
        if let cooldown = store.duplicateCooldown(for: vehicle) {
            phase = .idle
            frozenImage = nil
            Haptics.warning()
            alert = .cooldown(Int(cooldown.rounded(.up)))
            return false
        }
        // World First: real named cars only (not the offline
        // estimate with an empty make). An unreachable backend
        // simply means no row.
        var worldFirst = false
        if !result.make.isEmpty {
            if let claimed = await WorldFirstService.claim(
                make: result.make, model: result.model, deviceID: store.deviceID) {
                worldFirst = claimed
                vehicle.claimedKey = vehicle.claimKey
            }
        }
        let streakDays = store.recordScanDay()
        let breakdown = ScoreEngine.breakdown(
            base: vehicle.valueUSD, category: vehicle.category,
            isVice: vice != nil, worldFirst: worldFirst, streakDays: streakDays)
        ScoreEngine.apply(breakdown, streakDays: streakDays, to: &vehicle)
        vehicle.photoFileName = store.savePhoto(image)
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
    private func applyDatabaseCorrection(make: String, model: String,
                                         to vehicle: ScannedVehicle) {
        // No year is picked or shown (2026-12-16): the internal year
        // estimate from the original scan is kept for valuation only.
        if let entry = VehicleCatalog.match(make: make, model: model) {
            var updated = vehicle
            updated.make = make
            updated.model = model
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
        updated.trim = ""
        updated.valueUSD = VehicleValuation.estimate(category: updated.category, year: updated.year)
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
        if !updated.make.isEmpty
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

}

// MARK: - Daily Bounties sheet

struct BountiesSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss

    /// Time until the bounties rotate at local midnight.
    private var resetText: String {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now)
            .addingTimeInterval(24 * 60 * 60)
        let seconds = max(Int(midnight.timeIntervalSince(now)), 0)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return trf("New bounties in %@h %@m, at midnight local time.",
                       "\(hours)", "\(minutes)")
        }
        return trf("New bounties in %@m, at midnight local time.",
                   "\(minutes)")
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: tr("Daily Bounties"),
                            trailing: "\(store.completedBountyCount)/3") { dismiss() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(tr("Three bounties a day. Each one you complete adds +$1,000 bounty credit to your garage total."))
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        summaryCard

                        ForEach(store.todaysBounties) { state in
                            bountyRow(state)
                        }

                        Text(tr("Only real camera scans today count. Credit is added once per bounty per day, stays in your garage total, and never expires."))
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(resetText)
                            .font(Theme.font(13, .bold))
                            .foregroundStyle(Theme.cyan)
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(trf("%@ of 3 complete today",
                         "\(store.completedBountyCount)"))
                    .font(Theme.display(18, .heavy))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("+" + Theme.money(store.todaysBountyCreditUSD))
                    .font(Theme.display(20, .heavy))
                    .foregroundStyle(Theme.gold)
            }
            ProgressBar(fraction: Double(store.completedBountyCount) / 3,
                        color: Theme.cyan)
            HStack {
                Text(tr("Earned today"))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                if store.completedBountyCount < 3 {
                    Text(trf("%@ still to earn today",
                             Theme.money((3 - store.completedBountyCount)
                                         * Bounty.rewardUSD)))
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.mint)
                } else {
                    Text(tr("All of today's credit earned"))
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.mint)
                }
            }
            if store.bountyCreditUSD > store.todaysBountyCreditUSD {
                Text(trf("Bounty credit earned so far: +%@",
                         Theme.money(store.bountyCreditUSD)))
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(16)
        .cardSurface()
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
                Text(tr(state.bounty.title))
                    .font(Theme.font(16, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                ProgressBar(fraction: Double(state.progress)
                            / Double(max(state.bounty.target, 1)),
                            color: Theme.cyan)
                Text(state.isComplete
                     ? (state.isCredited
                        ? trf("Complete · +%@ credited to your garage",
                              Theme.money(Bounty.rewardUSD))
                        : tr("Complete"))
                     : trf("%@ of %@ · scan to earn +%@",
                           "\(state.progress)", "\(state.bounty.target)",
                           Theme.money(Bounty.rewardUSD)))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(state.isComplete ? Theme.mint : Theme.cyan)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text("+" + Theme.money(Bounty.rewardUSD))
                    .font(Theme.display(17, .heavy))
                    .foregroundStyle(state.isComplete ? Theme.mint : Theme.gold)
                    .lineLimit(1)
                Text(tr("credit"))
                    .font(Theme.font(11, .bold))
                    .foregroundStyle(Theme.textMuted)
            }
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
/// make, tap it, pick the model. Your photo, colour and
/// scan date stay the same either way.
struct CorrectionSheet: View {
    let vehicle: ScannedVehicle
    var onPickCatalog: (VehicleCatalogEntry) -> Void
    var onPickDatabase: (String, String) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var makes: [String] = []
    @State private var makesLoaded = false
    @State private var makesFailed = false
    @State private var selectedMake: String?
    @State private var models: [String] = []
    @State private var modelsLoading = false
    @State private var modelsFailed = false

    init(vehicle: ScannedVehicle,
         onPickCatalog: @escaping (VehicleCatalogEntry) -> Void,
         onPickDatabase: @escaping (String, String) -> Void) {
        self.vehicle = vehicle
        self.onPickCatalog = onPickCatalog
        self.onPickDatabase = onPickDatabase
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
                SheetHeader(title: tr("Not this vehicle?")) { dismiss() }
                Text(tr("Pick the correct vehicle. Your photo and scan date stay the same."))
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.cyan)
                    TextField(selectedMake == nil ? tr("Search make or model") : tr("Search model"),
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
            sectionLabel(tr("Quick picks"))
            ForEach(quickPicks) { entry in
                Button { onPickCatalog(entry) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.displayName)
                                .font(Theme.font(15, .bold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(tr(entry.category))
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

        sectionLabel(tr("All makes"))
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
            Text(tr("No makes match that search."))
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
    }

    private var makesNote: String {
        if makesFailed {
            return tr("Could not load the full car database. Showing bundled makes — check your connection and reopen to search every make.")
        }
        if !makesLoaded {
            return tr("Loading the free NHTSA car database…")
        }
        return tr("Search to browse every make in the free NHTSA car database, then pick the model.")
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
                Text(tr("All makes"))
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
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        Divider().background(Theme.hairline).padding(.leading, 20)

        if modelsLoading {
            Text(tr("Loading models…"))
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        } else if modelsFailed {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("Could not load models for this make. Check your connection and try again."))
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.textSecondary)
                Button(tr("Try again")) {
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
            Text(tr("No models are listed for this make in the database. Go back and try another make, or use a quick pick."))
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        } else if visibleModels.isEmpty {
            Text(tr("No models match that search."))
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        } else {
            ForEach(visibleModels, id: \.self) { model in
                Button {
                    onPickDatabase(MakeNormalizer.normalized(make), model)
                } label: {
                    HStack {
                        Text(model)
                            .font(Theme.font(15, .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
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
         "The scan photo is sent to Grand Vault AI, which identifies the make, model and trim and estimates the base value. If the identification is wrong, tap Not this vehicle? on the result card and pick the right one."),
        ("Bonuses stack on the base value",
         "World First: +50% if nobody has claimed that make and model before. Vice bonus: +25% when the car matches a Vice vehicle. Rarity: Rare +$2,500, Epic +$7,500, Legendary +$15,000, based on base value. The result card shows every row you earned; tap it to collapse or expand."),
        ("Keep your streak alive",
         "Scan on consecutive days to build a streak. At 3 days every scan earns +2% of base value, 7 days +5%, and 14 days +10%. Miss a day and the streak resets."),
        ("Camera only",
         "Every scan is a real vehicle in front of your camera — there is no photo-library or demo scanning, and your garage starts honestly empty until your first real scan."),
        ("Daily Bounties",
         "Three bounties rotate every day — tap the Daily Bounties pill on the scanner. Each completed bounty adds +$1,000 bounty credit to your garage total."),
        ("Share your trophy",
         "After a scan, tap Share trophy card to post your scan photo, value and rarity. Live rankings are not here yet, so the leaderboard shows only your real garage — no invented rivals. World First claims are checked by our service when you scan.")
    ]

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: tr("How it works")) { dismiss() }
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
                                    Text(tr(step.0))
                                        .font(Theme.font(17, .bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(tr(step.1))
                                        .font(Theme.font(14))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                        Divider().background(Theme.hairline)
                        Text(tr("Fair play"))
                            .font(Theme.font(17, .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(tr("The same vehicle can be added once per 90 seconds. Screens, prints, toys and scale models do not count — only real vehicles in public. Never scan while driving."))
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
