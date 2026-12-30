import SwiftUI

struct MainMeterView: View {
    @StateObject private var vm = MeterViewModel()

    var body: some View {
        ZStack {
            RolleiTheme.background.ignoresSafeArea()

            VStack(spacing: 10) {
                topStatusBar
                viewfinderSection
                rangefinderModeStrip
                FocusScaleBarView(
                    profile: vm.selectedProfile,
                    distance: vm.activeDistance,
                    dof: vm.depthOfField,
                    aperture: vm.selectedAperture,
                    unit: vm.distanceUnit,
                    suggestedMarkMeters: vm.suggestedBarrelMarkMeters,
                    isToleranceTight: vm.isFocusToleranceTight
                )
                MatchNeedleBarView(
                    deltaStops: vm.matchNeedleDeltaStops,
                    isHandshakeWarning: vm.isHandheldShakeWarning,
                    targetEV: vm.targetFilmEV
                )
                dialControlPanel
                bottomActionRow
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            if vm.showLoggedToast {
                VStack {
                    Spacer()
                    Label("已記錄至膠捲第 \(max(1, (vm.shotLogStore.activeRoll?.entries.first?.frameNumber ?? 1))) 張", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(RolleiTheme.good, in: Capsule())
                        .padding(.bottom, 100)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { vm.onAppear() }
        .onDisappear { vm.onDisappear() }
        .sheet(isPresented: $vm.showCalibrationSheet) {
            RangefinderCalibrationSheet(vm: vm)
        }
        .sheet(isPresented: $vm.showSettingsSheet) {
            SettingsSheet(vm: vm)
        }
        .sheet(isPresented: $vm.showShotLogSheet) {
            ShotLogView(store: vm.shotLogStore, unit: vm.distanceUnit)
        }
    }

    // MARK: - Top Bar

    private var topStatusBar: some View {
        HStack(spacing: 8) {
            Button {
                vm.showSettingsSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "camera.aperture")
                        .foregroundStyle(RolleiTheme.amber)
                    Text(vm.selectedProfile.name)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(RolleiTheme.ivory)
                    Text("· \(Int(vm.selectedProfile.focalLengthMM))mm")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(RolleiTheme.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RolleiTheme.surface, in: Capsule())
            }

            // Film ISO quick menu
            Menu {
                ForEach(FilmStockISO.standardValues, id: \.self) { iso in
                    Button("ISO \(Int(iso))") {
                        vm.filmISO = iso
                        if !vm.isExposureLocked && vm.exposurePriority != .manual {
                            vm.autoMatchExposure()
                        }
                    }
                }
            } label: {
                Text("ISO \(Int(vm.filmISO))")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(RolleiTheme.amber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RolleiTheme.surface, in: Capsule())
            }

            Spacer()

            // Calibration quick button when in AF mode
            if vm.rangefinderMode == .autoFocusLens {
                Button {
                    vm.showCalibrationSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: vm.lensCalibration.isUserCalibrated ? "checkmark.seal.fill" : "tuningfork")
                        Text(vm.lensCalibration.isUserCalibrated ? "已校準" : "校準")
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(vm.lensCalibration.isUserCalibrated ? RolleiTheme.good : .black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        vm.lensCalibration.isUserCalibrated ? RolleiTheme.surface : RolleiTheme.amber,
                        in: Capsule()
                    )
                }
            }

            Button {
                vm.showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.subheadline)
                    .foregroundStyle(RolleiTheme.ivory)
                    .padding(7)
                    .background(RolleiTheme.surface, in: Circle())
            }
        }
    }

    // MARK: - Viewfinder

    private var viewfinderSection: some View {
        GeometryReader { geo in
            ZStack {
                // Live camera preview OR ARKit view OR Simulator backdrop
                if vm.cameraService.isUsingSimulatorFallback {
                    simulatorBackdrop
                } else if vm.isUsingARKit {
                    ARViewRepresentable(session: vm.arService.session)
                } else {
                    CameraPreviewRepresentable(session: vm.cameraService.session)
                }

                // Permission denied overlay
                if vm.cameraService.permissionDenied && !vm.cameraService.isUsingSimulatorFallback {
                    VStack(spacing: 8) {
                        Image(systemName: "camera.fill")
                            .font(.title2)
                            .foregroundStyle(RolleiTheme.amber)
                        Text("請在系統設定開啟相機權限以進行測光與測距")
                            .font(.caption)
                            .foregroundStyle(RolleiTheme.ivory)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                }

                // Rollei 35 40mm brightline framing guide (relative to iPhone wide lens ~24mm–26mm)
                if vm.showBrightlineFrame {
                    brightlineOverlay(size: geo.size)
                }

                // Stadiametric draggable bracket overlay
                if vm.rangefinderMode == .stadiametric {
                    StadiametricOverlayView(
                        heightFraction: $vm.bracketHeightFraction,
                        selectedPreset: $vm.referencePreset
                    )
                }

                // Spot / Center metering + focus reticle
                if vm.rangefinderMode != .stadiametric {
                    reticleOverlay(size: geo.size)
                }

                // Tilt horizon line when in ground-tilt mode
                if vm.rangefinderMode == .tiltGround {
                    tiltHorizonOverlay
                }

                // Corner HUD badges: Distance (top-left) & EV (top-right)
                VStack {
                    HStack(alignment: .top) {
                        distanceHUDCard
                        Spacer()
                        exposureHUDCard
                    }
                    .padding(10)

                    Spacer()

                    // Status hint pill
                    if let hint = currentStatusHint, !hint.isEmpty, vm.rangefinderMode != .stadiametric {
                        Text(hint)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(RolleiTheme.ivory)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.62), in: Capsule())
                            .padding(.bottom, 8)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(vm.isExposureLocked || vm.isDistanceLocked ? RolleiTheme.amber : RolleiTheme.hairline, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        guard vm.rangefinderMode != .stadiametric else { return }
                        let nx = value.location.x / max(1, geo.size.width)
                        let ny = value.location.y / max(1, geo.size.height)
                        vm.handleTapOnViewfinder(CGPoint(x: nx, y: ny))
                    }
            )
        }
        .frame(maxHeight: .infinity)
    }

    private var distanceHUDCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle()
                    .fill(RolleiTheme.confidenceColor(vm.activeDistance.confidence))
                    .frame(width: 7, height: 7)
                Text(vm.activeDistance.source.shortLabel)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(RolleiTheme.muted)
                if vm.isDistanceLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(RolleiTheme.amber)
                }
            }

            Text(vm.activeDistance.formatted(unit: vm.distanceUnit))
                .font(.system(.title3, design: .monospaced).weight(.bold))
                .foregroundStyle(vm.activeDistance.isWithinRolleiCloseLimit ? RolleiTheme.danger : RolleiTheme.ivory)

            if let unc = vm.activeDistance.uncertaintyMeters, vm.activeDistance.meters < 10 {
                Text(String(format: "±%.2fm · %@", unc, vm.activeDistance.confidence.label))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(RolleiTheme.muted)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 10))
    }

    private var exposureHUDCard: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 5) {
                if vm.isExposureLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(RolleiTheme.amber)
                }
                Text("EV₁₀₀ \(ExposureFormatting.formatEV(vm.activeReading.ev100))")
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .foregroundStyle(RolleiTheme.amber)
            }
            Text("\(ExposureFormatting.formatAperture(vm.selectedAperture))  \(ExposureFormatting.formatShutter(vm.selectedShutterSeconds))")
                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                .foregroundStyle(RolleiTheme.ivory)
            Text("\(vm.meteringMode.shortLabel) · \(ExposureFormatting.formatDelta(vm.compensationEV))")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(RolleiTheme.muted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 10))
    }

    private func brightlineOverlay(size: CGSize) -> some View {
        // Approximate 40mm crop inside ~26mm iPhone wide camera (~0.65 linear ratio).
        let scale: CGFloat = min(0.88, max(0.45, CGFloat(26.0 / vm.selectedProfile.focalLengthMM)))
        let w = size.width * scale
        let h = size.height * scale
        return RoundedRectangle(cornerRadius: 2)
            .stroke(RolleiTheme.ivory.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [10, 6]))
            .frame(width: w, height: h)
            .overlay(alignment: .topLeading) {
                Text("\(Int(vm.selectedProfile.focalLengthMM))mm 取景參考框")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(RolleiTheme.ivory.opacity(0.7))
                    .padding(4)
            }
            .allowsHitTesting(false)
    }

    private func reticleOverlay(size: CGSize) -> some View {
        let px = vm.isUsingARKit ? size.width / 2 : vm.meteringPoint.x * size.width
        let py = vm.isUsingARKit ? size.height / 2 : vm.meteringPoint.y * size.height
        return ZStack {
            Circle()
                .stroke(vm.isExposureLocked ? RolleiTheme.amber : RolleiTheme.ivory.opacity(0.9), lineWidth: 1.5)
                .frame(width: vm.meteringMode == .spot ? 28 : 48, height: vm.meteringMode == .spot ? 28 : 48)
            Circle()
                .fill(RolleiTheme.amber)
                .frame(width: 4, height: 4)
            if vm.cameraService.isAdjustingFocus && vm.rangefinderMode == .autoFocusLens {
                Circle()
                    .stroke(RolleiTheme.amber.opacity(0.6), lineWidth: 2)
                    .frame(width: 40, height: 40)
            }
        }
        .position(x: px, y: py)
        .allowsHitTesting(false)
    }

    private var tiltHorizonOverlay: some View {
        HStack {
            Rectangle().fill(RolleiTheme.amber.opacity(0.6)).frame(width: 42, height: 1)
            Spacer()
            Text(String(format: "俯角 %.1f° · 機高 %.2fm", vm.motionService.downwardPitchDegrees, vm.cameraHeightMeters))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(RolleiTheme.amber)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.65), in: Capsule())
            Spacer()
            Rectangle().fill(RolleiTheme.amber.opacity(0.6)).frame(width: 42, height: 1)
        }
        .padding(.horizontal, 12)
        .allowsHitTesting(false)
    }

    private var simulatorBackdrop: some View {
        LinearGradient(
            colors: [Color(red: 0.14, green: 0.15, blue: 0.18), Color(red: 0.08, green: 0.09, blue: 0.11)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(alignment: .center) {
            VStack(spacing: 8) {
                Text("SIMULATOR 預覽模式")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(RolleiTheme.muted)
                HStack(spacing: 12) {
                    VStack(alignment: .leading) {
                        Text("模擬 EV₁₀₀: \(ExposureFormatting.formatEV(vm.simulatorEV))")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(RolleiTheme.ivory)
                        Slider(value: $vm.simulatorEV, in: 3...16, step: 0.25)
                            .tint(RolleiTheme.amber)
                    }
                    VStack(alignment: .leading) {
                        Text("模擬 AF: \(String(format: "%.2f", vm.simulatorLensPosition))")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(RolleiTheme.ivory)
                        Slider(value: $vm.simulatorLensPosition, in: 0.05...0.99, step: 0.01)
                            .tint(RolleiTheme.amber)
                    }
                }
                .padding(.horizontal, 20)
            }
            .offset(y: 55)
        }
    }

    private var currentStatusHint: String? {
        if vm.isUsingARKit { return vm.arService.trackingHint }
        return vm.activeDistance.statusMessage
    }

    // MARK: - Rangefinder Mode Strip

    private var rangefinderModeStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(vm.availableRangefinderModes) { mode in
                    let active = vm.rangefinderMode == mode
                    Button {
                        vm.selectRangefinderMode(mode)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: mode.systemImage)
                                .font(.caption2)
                            Text(mode.label)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(active ? .black : RolleiTheme.ivory)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(active ? RolleiTheme.amber : RolleiTheme.surface, in: Capsule())
                        .overlay(
                            Capsule().stroke(active ? Color.clear : RolleiTheme.hairline, lineWidth: 1)
                        )
                    }
                }
            }
        }
    }

    // MARK: - Rollei 35 Mechanical Dials

    private var dialControlPanel: some View {
        VStack(spacing: 6) {
            // Aperture selector row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text("光圈")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(RolleiTheme.muted)
                        .frame(width: 28, alignment: .leading)
                    ForEach(vm.selectedProfile.apertures, id: \.self) { ap in
                        let selected = abs(vm.selectedAperture - ap) < 0.05
                        Button {
                            vm.selectAperture(ap)
                        } label: {
                            Text(ExposureFormatting.formatAperture(ap))
                                .font(.system(.caption, design: .monospaced).weight(.bold))
                                .foregroundStyle(selected ? .black : RolleiTheme.ivory)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? RolleiTheme.amber : RolleiTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }

            // Shutter selector row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text("快門")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(RolleiTheme.muted)
                        .frame(width: 28, alignment: .leading)
                    ForEach(vm.selectedProfile.shutterSpeeds, id: \.self) { sh in
                        let selected = abs(log2(vm.selectedShutterSeconds / sh)) < 0.15
                        let shake = sh > vm.selectedProfile.minHandheldShutterSeconds + 0.001
                        Button {
                            vm.selectShutter(sh)
                        } label: {
                            Text(ExposureFormatting.formatShutter(sh))
                                .font(.system(.caption, design: .monospaced).weight(.bold))
                                .foregroundStyle(selected ? .black : (shake ? RolleiTheme.caution : RolleiTheme.ivory))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(selected ? RolleiTheme.amber : RolleiTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(RolleiTheme.hairline, lineWidth: 1))
    }

    // MARK: - Bottom Action Row

    private var bottomActionRow: some View {
        HStack(spacing: 8) {
            // Metering Mode cycle
            Button {
                let all = MeteringMode.allCases
                if let idx = all.firstIndex(of: vm.meteringMode) {
                    vm.meteringMode = all[(idx + 1) % all.count]
                }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: vm.meteringMode.systemImage)
                        .font(.subheadline)
                    Text(vm.meteringMode.shortLabel)
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(RolleiTheme.ivory)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 10))
            }

            // Lock EV
            Button {
                vm.toggleExposureLock()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: vm.isExposureLocked ? "lock.fill" : "sun.max")
                        .font(.subheadline)
                    Text(vm.isExposureLocked ? "EV 已鎖" : "鎖測光")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(vm.isExposureLocked ? .black : RolleiTheme.ivory)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(vm.isExposureLocked ? RolleiTheme.amber : RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 10))
            }

            // Primary Rangefinder Trigger / Lock
            Button {
                vm.toggleDistanceLock()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: vm.isDistanceLocked ? "scope" : (vm.rangefinderMode == .arkitParallax && vm.arService.parallaxRayA != nil ? "point.topleft.down.to.point.bottomright.curvepath" : "viewfinder.circle.fill"))
                        .font(.subheadline)
                    Text(distanceActionButtonTitle)
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(vm.isDistanceLocked ? RolleiTheme.good : RolleiTheme.amber, in: RoundedRectangle(cornerRadius: 10))
            }

            // Log Shot
            Button {
                vm.logCurrentShot()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "film.stack")
                        .font(.subheadline)
                    Text("#\(vm.shotLogStore.activeRoll?.nextFrameNumber ?? 1)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                }
                .foregroundStyle(RolleiTheme.ivory)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 10))
            }
            .simultaneousGesture(LongPressGesture().onEnded { _ in
                vm.showShotLogSheet = true
            })
        }
    }

    private var distanceActionButtonTitle: String {
        if vm.rangefinderMode == .arkitParallax && !vm.isDistanceLocked {
            return vm.arService.parallaxRayA == nil ? "鎖定 A 點" : "鎖定 B 點"
        }
        return vm.isDistanceLocked ? "已鎖焦距" : "鎖焦距"
    }
}
