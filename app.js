(() => {
  'use strict';

  const PROFILES = {
    rollei35s: {
      name: 'Rollei 35 S',
      focalMM: 40,
      mfd: 0.9,
      apertures: [2.8, 4, 5.6, 8, 11, 16, 22],
      shutters: [1 / 500, 1 / 250, 1 / 125, 1 / 60, 1 / 30, 1 / 15, 1 / 8, 1 / 4, 1 / 2],
      marks: [0.9, 1.0, 1.2, 1.5, 2, 3, 6]
    },
    rollei35t: {
      name: 'Rollei 35 / T',
      focalMM: 40,
      mfd: 0.9,
      apertures: [3.5, 4, 5.6, 8, 11, 16, 22],
      shutters: [1 / 500, 1 / 250, 1 / 125, 1 / 60, 1 / 30, 1 / 15, 1 / 8, 1 / 4, 1 / 2],
      marks: [0.9, 1.0, 1.2, 1.5, 2, 3, 6]
    },
    rollei35b: {
      name: 'Rollei 35 B',
      focalMM: 40,
      mfd: 0.9,
      apertures: [3.5, 4, 5.6, 8, 11, 16, 22],
      shutters: [1 / 500, 1 / 250, 1 / 125, 1 / 60, 1 / 30],
      marks: [0.9, 1.0, 1.2, 1.5, 2, 3, 6]
    },
    minox35gt: {
      name: 'Minox 35 GT',
      focalMM: 35,
      mfd: 0.9,
      apertures: [2.8, 4, 5.6, 8, 11, 16],
      shutters: [1 / 500, 1 / 250, 1 / 125, 1 / 60, 1 / 30, 1 / 15, 1 / 8, 1 / 4, 1 / 2, 1],
      marks: [0.9, 1.2, 1.5, 2, 3, 5, 10]
    }
  };

  const METER_MODES = [
    { key: 'spot', label: '點測' },
    { key: 'center', label: '中央' },
    { key: 'matrix', label: '平均' }
  ];

  const STORAGE_KEY = 'rolleimeter_pwa_state_v1';
  const LOG_KEY = 'rolleimeter_pwa_logs_v1';

  const saved = loadJSON(STORAGE_KEY, {});
  const state = {
    profileKey: saved.profileKey || 'rollei35s',
    iso: saved.iso || 400,
    evOffset: typeof saved.evOffset === 'number' ? saved.evOffset : 0,
    compEv: typeof saved.compEv === 'number' ? saved.compEv : 0,
    camHeight: typeof saved.camHeight === 'number' ? saved.camHeight : 1.55,
    vfovDeg: typeof saved.vfovDeg === 'number' ? saved.vfovDeg : 60,
    unit: saved.unit || 'both',
    strictCoc: typeof saved.strictCoc === 'boolean' ? saved.strictCoc : true,
    showBrightline: typeof saved.showBrightline === 'boolean' ? saved.showBrightline : true,

    mode: 'stadiametric', // stadiametric | tilt | manual
    meterModeIdx: 0,
    aperture: PROFILES[saved.profileKey || 'rollei35s'].apertures[0],
    shutter: 1 / 250,

    cameraActive: false,
    demoMode: false,
    stream: null,
    track: null,
    meterTimer: null,
    hardwareExposureSupported: false,

    reticleX: 0.5,
    reticleY: 0.5,
    rawEstimatedEV: 11.0,
    smoothedEV: 11.0,
    demoEV: 11.0,
    meterSourceLabel: '畫面估算',

    evLocked: false,
    lockedEV: null,
    distLocked: false,
    lockedDist: null,

    bracketHeightM: 1.70,
    bracketName: '成人',
    bracketFraction: 0.36,
    manualDistM: 2.0,
    tiltPitchDeg: 32.0,
    tiltActive: false,

    logs: loadJSON(LOG_KEY, [])
  };

  // DOM helpers
  const $ = (id) => document.getElementById(id);
  const el = {
    presetLabel: $('presetLabel'),
    focalLabel: $('focalLabel'),
    isoSelect: $('isoSelect'),
    cameraPresetBtn: $('cameraPresetBtn'),
    settingsOpenBtn: $('settingsOpenBtn'),
    viewfinder: $('viewfinder'),
    video: $('cameraVideo'),
    canvas: $('meterCanvas'),
    cameraStartOverlay: $('cameraStartOverlay'),
    cameraPromptText: $('cameraPromptText'),
    startCameraBtn: $('startCameraBtn'),
    demoModeBtn: $('demoModeBtn'),
    brightlineFrame: $('brightlineFrame'),
    brightlineTag: $('brightlineTag'),
    meterReticle: $('meterReticle'),
    bracketOverlay: $('bracketOverlay'),
    bracketAxis: $('bracketAxis'),
    bracketTop: $('bracketTop'),
    bracketBottom: $('bracketBottom'),
    bracketLabelTop: $('bracketLabelTop'),
    bracketLabelBottom: $('bracketLabelBottom'),
    stadiametricPresets: $('stadiametricPresets'),
    tiltOverlay: $('tiltOverlay'),
    tiltAngleTag: $('tiltAngleTag'),
    confidenceDot: $('confidenceDot'),
    distanceSourceTag: $('distanceSourceTag'),
    distLockIcon: $('distLockIcon'),
    distanceDisplay: $('distanceDisplay'),
    distanceSub: $('distanceSub'),
    evLockIcon: $('evLockIcon'),
    evDisplay: $('evDisplay'),
    exposureDisplay: $('exposureDisplay'),
    meterSourceSub: $('meterSourceSub'),
    viewfinderHint: $('viewfinderHint'),
    contextualSliderBar: $('contextualSliderBar'),
    manualDistWrap: $('manualDistWrap'),
    manualDistSlider: $('manualDistSlider'),
    manualDistVal: $('manualDistVal'),
    demoEvWrap: $('demoEvWrap'),
    demoEvSlider: $('demoEvSlider'),
    demoEvVal: $('demoEvVal'),
    dofRangeText: $('dofRangeText'),
    dofSpanText: $('dofSpanText'),
    barrelBadge: $('barrelBadge'),
    mfdZone: $('mfdZone'),
    dofBand: $('dofBand'),
    hyperTick: $('hyperTick'),
    focusNeedle: $('focusNeedle'),
    scaleTicks: $('scaleTicks'),
    hyperfocalText: $('hyperfocalText'),
    dofWarningText: $('dofWarningText'),
    needleDeltaText: $('needleDeltaText'),
    shakeAlertText: $('shakeAlertText'),
    targetEvText: $('targetEvText'),
    exposureNeedle: $('exposureNeedle'),
    apertureRow: $('apertureRow'),
    shutterRow: $('shutterRow'),
    meterModeBtn: $('meterModeBtn'),
    meterModeLabel: $('meterModeLabel'),
    lockEvBtn: $('lockEvBtn'),
    lockEvLabel: $('lockEvLabel'),
    lockDistBtn: $('lockDistBtn'),
    lockDistLabel: $('lockDistLabel'),
    logShotBtn: $('logShotBtn'),
    logFrameLabel: $('logFrameLabel'),
    settingsModal: $('settingsModal'),
    settingsCloseBtn: $('settingsCloseBtn'),
    cameraProfileSelect: $('cameraProfileSelect'),
    evOffsetSlider: $('evOffsetSlider'),
    evOffsetVal: $('evOffsetVal'),
    compEvSlider: $('compEvSlider'),
    compEvVal: $('compEvVal'),
    camHeightSlider: $('camHeightSlider'),
    camHeightVal: $('camHeightVal'),
    vfovSlider: $('vfovSlider'),
    vfovVal: $('vfovVal'),
    unitSelect: $('unitSelect'),
    strictCocToggle: $('strictCocToggle'),
    brightlineToggle: $('brightlineToggle'),
    openLogFromSettingsBtn: $('openLogFromSettingsBtn'),
    logModal: $('logModal'),
    logCloseBtn: $('logCloseBtn'),
    exportCsvBtn: $('exportCsvBtn'),
    clearLogBtn: $('clearLogBtn'),
    logListContainer: $('logListContainer'),
    toast: $('toast')
  };

  function loadJSON(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch {
      return fallback;
    }
  }

  function persistSettings() {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify({
        profileKey: state.profileKey,
        iso: state.iso,
        evOffset: state.evOffset,
        compEv: state.compEv,
        camHeight: state.camHeight,
        vfovDeg: state.vfovDeg,
        unit: state.unit,
        strictCoc: state.strictCoc,
        showBrightline: state.showBrightline
      }));
    } catch {}
  }

  function persistLogs() {
    try {
      localStorage.setItem(LOG_KEY, JSON.stringify(state.logs));
    } catch {}
  }

  let toastTimer = null;
  function showToast(msg) {
    el.toast.textContent = msg;
    el.toast.classList.remove('hidden');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.toast.classList.add('hidden'), 1700);
  }

  // MARK: - Optical Math

  function profile() {
    return PROFILES[state.profileKey] || PROFILES.rollei35s;
  }

  function formatAperture(n) {
    return Math.abs(Math.round(n) - n) < 0.05 ? `f/${Math.round(n)}` : `f/${n.toFixed(1)}`;
  }

  function formatShutter(t) {
    if (!t || t <= 0) return '—';
    if (t >= 0.75) return `${Math.round(t)}"`;
    return `1/${Math.max(1, Math.round(1 / t))}`;
  }

  function formatDist(meters, unit = state.unit) {
    if (!Number.isFinite(meters) || meters >= 50) return '∞';
    const mStr = meters < 10 ? `${meters.toFixed(2)} m` : `${meters.toFixed(1)} m`;
    const ft = meters * 3.2808399;
    const ftStr = ft < 10 ? `${ft.toFixed(1)} ft` : `${Math.round(ft)} ft`;
    if (unit === 'meters') return mStr;
    if (unit === 'feet') return ftStr;
    return mStr;
  }

  function nearestStop(target, arr) {
    if (!arr.length) return target;
    if (!target || target <= 0) return arr[0];
    return arr.reduce((best, cur) =>
      Math.abs(Math.log2(cur) - Math.log2(target)) < Math.abs(Math.log2(best) - Math.log2(target)) ? cur : best
    , arr[0]);
  }

  function computeDoF(distM, fMM, N, cMM) {
    const d = Math.max(fMM + 1, distM * 1000);
    const H = (fMM * fMM) / (N * cMM) + fMM;
    const near = (d * (H - fMM)) / (H + d - 2 * fMM) / 1000;
    const far = H - d <= 0 ? Infinity : (d * (H - fMM)) / (H - d) / 1000;
    return {
      hyperfocal: H / 1000,
      near: Math.max(fMM / 1000, near),
      far
    };
  }

  function normLogX(meters) {
    const minM = 0.6;
    const maxM = 18.0;
    if (!Number.isFinite(meters) || meters >= maxM) return 100;
    const c = Math.max(minM, Math.min(maxM, meters));
    return ((Math.log(c) - Math.log(minM)) / (Math.log(maxM) - Math.log(minM))) * 100;
  }

  function computeActiveDistance() {
    if (state.distLocked && state.lockedDist) return state.lockedDist;

    if (state.mode === 'stadiametric') {
      const vfovRad = state.vfovDeg * Math.PI / 180;
      const dist = state.bracketHeightM / (2 * state.bracketFraction * Math.tan(vfovRad / 2));
      const clamped = Math.max(0.2, Math.min(60, dist));
      return {
        meters: clamped,
        source: '比例尺',
        confidence: state.bracketFraction >= 0.14 && state.bracketFraction <= 0.85 ? 'medium' : 'low',
        uncertainty: Math.max(0.08, clamped * 0.10)
      };
    }

    if (state.mode === 'tilt') {
      const pitch = state.tiltPitchDeg;
      if (pitch <= 2 || pitch >= 86) {
        return { meters: 35, source: '傾角', confidence: 'low', uncertainty: 10 };
      }
      const dist = Math.max(0.25, Math.min(50, state.camHeight / Math.tan(pitch * Math.PI / 180)));
      return {
        meters: dist,
        source: '傾角',
        confidence: pitch >= 10 && pitch <= 55 ? 'medium' : 'low',
        uncertainty: Math.max(0.12, dist * 0.12)
      };
    }

    return {
      meters: state.manualDistM,
      source: '手動',
      confidence: 'high',
      uncertainty: 0.05
    };
  }

  function activeEV100() {
    if (state.evLocked && state.lockedEV !== null) return state.lockedEV;
    if (state.demoMode && !state.cameraActive) return state.demoEV + state.evOffset;
    return state.smoothedEV + state.evOffset;
  }

  function autoMatchShutter() {
    const p = profile();
    const targetEV = activeEV100() + Math.log2(state.iso / 100) + state.compEv;
    const ideal = (state.aperture * state.aperture) / Math.pow(2, targetEV);
    state.shutter = nearestStop(ideal, p.shutters);
  }

  // MARK: - Live Rear Camera & Pixel Luminance Metering

  async function startCamera() {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      el.cameraPromptText.textContent = '此瀏覽器不支援相機存取（需使用 HTTPS 網址並以 Safari 開啟），已提供模擬模式。';
      return;
    }

    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: {
          facingMode: { ideal: 'environment' },
          width: { ideal: 1280 },
          height: { ideal: 720 }
        },
        audio: false
      });

      state.stream = stream;
      state.track = stream.getVideoTracks()[0] || null;
      el.video.srcObject = stream;
      await el.video.play();

      state.cameraActive = true;
      state.demoMode = false;
      el.cameraStartOverlay.classList.add('hidden');
      startMeterLoop();
      updateContextBars();
      showToast('已連接後置主鏡頭');
    } catch (err) {
      el.cameraPromptText.textContent = '無法開啟主鏡頭：請確認已允許網站相機權限，並透過 HTTPS 網址開啟。';
      console.warn('getUserMedia failed:', err);
    }
  }

  function enterDemoMode() {
    state.demoMode = true;
    state.cameraActive = false;
    el.cameraStartOverlay.classList.add('hidden');
    state.meterSourceLabel = '模擬 EV';
    updateContextBars();
    render();
    showToast('已進入模擬預覽模式');
  }

  function startMeterLoop() {
    clearInterval(state.meterTimer);
    const ctx = el.canvas.getContext('2d', { willReadFrequently: true });
    el.canvas.width = 96;
    el.canvas.height = 72;

    state.meterTimer = setInterval(() => {
      if (!state.cameraActive || el.video.readyState < 2) return;

      // Bonus: check if browser exposes real hardware exposure metadata (Android Chrome / future Safari)
      let hardwareEV = null;
      if (state.track && typeof state.track.getSettings === 'function') {
        const s = state.track.getSettings();
        if (s.exposureTime && s.iso && s.exposureTime > 0 && s.iso > 0) {
          // exposureTime on Web APIs is in 100µs units per spec; handle safely if > 0
          const sec = s.exposureTime > 1 ? s.exposureTime * 0.0001 : s.exposureTime;
          const aperture = s.fNumber || 1.6;
          if (sec > 0.00001 && sec < 10) {
            hardwareEV = Math.log2((aperture * aperture) / sec) - Math.log2(s.iso / 100);
          }
        }
      }

      // Read pixel luminance from live camera frame
      ctx.drawImage(el.video, 0, 0, 96, 72);
      const data = ctx.getImageData(0, 0, 96, 72).data;
      const meterMode = METER_MODES[state.meterModeIdx].key;

      const cx = Math.round(state.reticleX * 96);
      const cy = Math.round(state.reticleY * 72);
      const radius = meterMode === 'spot' ? 8 : meterMode === 'center' ? 22 : 999;

      let frameSum = 0;
      let frameCount = 0;
      let spotSum = 0;
      let spotCount = 0;

      for (let y = 0; y < 72; y += 2) {
        const dy = y - cy;
        for (let x = 0; x < 96; x += 2) {
          const i = (y * 96 + x) * 4;
          // Perceptual sRGB luminance approximated to linear
          const lumaSRGB = (0.2126 * data[i] + 0.7152 * data[i + 1] + 0.0722 * data[i + 2]) / 255;
          const linear = Math.pow(Math.max(0.002, lumaSRGB), 2.2);
          frameSum += linear;
          frameCount++;

          const dx = x - cx;
          if (dx * dx + dy * dy <= radius * radius) {
            spotSum += linear;
            spotCount++;
          }
        }
      }

      const frameMean = frameSum / Math.max(1, frameCount);
      const spotMean = spotCount > 0 ? spotSum / spotCount : frameMean;
      const targetMean = meterMode === 'matrix' ? frameMean : spotMean;

      if (hardwareEV !== null && Number.isFinite(hardwareEV)) {
        const delta = Math.max(-3.5, Math.min(3.5, Math.log2(targetMean / Math.max(0.004, frameMean))));
        state.rawEstimatedEV = hardwareEV + (meterMode === 'matrix' ? 0 : delta);
        state.hardwareExposureSupported = true;
        state.meterSourceLabel = '硬體曝光';
      } else {
        // Calibrated heuristic mapped around middle gray (0.18 linear ≈ EV11 baseline)
        // Users can 1-tap calibrate in Settings to lock to Sunny 16 / Overcast / Indoor.
        const evFromLuma = 11.0 + Math.log2(targetMean / 0.18);
        state.rawEstimatedEV = Math.max(1.0, Math.min(18.0, evFromLuma));
        state.hardwareExposureSupported = false;
        state.meterSourceLabel = '畫面估算';
      }

      state.smoothedEV = state.smoothedEV * 0.7 + state.rawEstimatedEV * 0.3;
      if (!state.evLocked) {
        autoMatchShutter();
      }
      render();
    }, 120);
  }

  // MARK: - iOS DeviceOrientation Tilt Sensor

  async function enableTiltSensor() {
    if (typeof DeviceOrientationEvent === 'undefined') {
      showToast('裝置不支援陀螺儀，已改用模擬傾角');
      return;
    }

    if (typeof DeviceOrientationEvent.requestPermission === 'function') {
      try {
        const perm = await DeviceOrientationEvent.requestPermission();
        if (perm !== 'granted') {
          showToast('未允許動作感應器權限');
          return;
        }
      } catch (err) {
        console.warn('Orientation permission error:', err);
        return;
      }
    }

    if (!state.tiltActive) {
      window.addEventListener('deviceorientation', handleOrientation, { passive: true });
      state.tiltActive = true;
    }
  }

  function handleOrientation(event) {
    if (typeof event.beta !== 'number') return;
    // Upright portrait: beta ≈ 90° is horizon (0° downward pitch); tilting down reduces beta toward 0°.
    const downward = Math.max(0, Math.min(89, 90 - event.beta));
    state.tiltPitchDeg = state.tiltPitchDeg * 0.72 + downward * 0.28;
    if (state.mode === 'tilt' && !state.distLocked) {
      render();
    }
  }

  // MARK: - Stadiametric Dragging

  function positionBracketHandles() {
    const rect = el.viewfinder.getBoundingClientRect();
    const h = rect.height || 300;
    const bracketPx = Math.max(36, Math.min(h * 0.86, h * state.bracketFraction));
    const topY = (h - bracketPx) / 2;
    const botY = topY + bracketPx;

    el.bracketTop.style.top = `${topY}px`;
    el.bracketBottom.style.top = `${botY}px`;
    el.bracketAxis.style.top = `${topY}px`;
    el.bracketAxis.style.height = `${bracketPx}px`;
    el.bracketLabelTop.textContent = `${state.bracketName} ${state.bracketHeightM.toFixed(2)}m`;
    el.bracketLabelBottom.textContent = `框高 ${(state.bracketFraction * 100).toFixed(0)}%`;
  }

  function bindBracketDrag(handleEl) {
    let dragging = false;
    handleEl.addEventListener('pointerdown', (e) => {
      e.stopPropagation();
      dragging = true;
      handleEl.setPointerCapture(e.pointerId);
    });
    handleEl.addEventListener('pointermove', (e) => {
      if (!dragging) return;
      e.stopPropagation();
      const rect = el.viewfinder.getBoundingClientRect();
      const centerY = rect.top + rect.height / 2;
      const halfPx = Math.abs(e.clientY - centerY);
      const frac = (halfPx * 2) / Math.max(1, rect.height);
      state.bracketFraction = Math.max(0.06, Math.min(0.86, frac));
      positionBracketHandles();
      render();
    });
    const end = () => { dragging = false; };
    handleEl.addEventListener('pointerup', end);
    handleEl.addEventListener('pointercancel', end);
  }

  // MARK: - Rendering

  function renderDials() {
    const p = profile();
    el.apertureRow.innerHTML = '';
    p.apertures.forEach((ap) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = `dial-btn${Math.abs(state.aperture - ap) < 0.05 ? ' active' : ''}`;
      btn.textContent = formatAperture(ap);
      btn.onclick = () => {
        state.aperture = ap;
        autoMatchShutter();
        render();
      };
      el.apertureRow.appendChild(btn);
    });

    el.shutterRow.innerHTML = '';
    const minSafe = 1 / Math.max(30, p.focalMM);
    p.shutters.forEach((sh) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      const active = Math.abs(Math.log2(state.shutter / sh)) < 0.15;
      const slow = sh > minSafe + 0.001;
      btn.className = `dial-btn${active ? ' active' : ''}${slow ? ' slow' : ''}`;
      btn.textContent = formatShutter(sh);
      btn.onclick = () => {
        state.shutter = sh;
        render();
      };
      el.shutterRow.appendChild(btn);
    });
  }

  function updateContextBars() {
    const showManual = state.mode === 'manual';
    const showDemo = state.demoMode && !state.cameraActive;
    el.manualDistWrap.classList.toggle('hidden', !showManual);
    el.demoEvWrap.classList.toggle('hidden', !showDemo);
    el.contextualSliderBar.classList.toggle('hidden', !showManual && !showDemo);
  }

  function render() {
    const p = profile();
    const dist = computeActiveDistance();
    const coc = state.strictCoc ? 0.025 : 0.030;
    const dof = computeDoF(dist.meters, p.focalMM, state.aperture, coc);
    const ev100 = activeEV100();
    const targetEV = ev100 + Math.log2(state.iso / 100) + state.compEv;
    const camEV = Math.log2((state.aperture * state.aperture) / state.shutter);
    const delta = targetEV - camEV;
    const meterModeObj = METER_MODES[state.meterModeIdx];

    // Header
    el.presetLabel.textContent = p.name;
    el.focalLabel.textContent = `${p.focalMM}mm`;
    el.isoSelect.value = String(state.iso);
    el.brightlineTag.textContent = `${p.focalMM}mm`;
    el.brightlineFrame.classList.toggle('hidden', !state.showBrightline);
    const scalePct = Math.min(88, Math.max(46, Math.round((26 / p.focalMM) * 100)));
    el.brightlineFrame.style.width = `${scalePct}%`;
    el.brightlineFrame.style.height = `${scalePct}%`;

    // Mode overlays
    el.bracketOverlay.classList.toggle('hidden', state.mode !== 'stadiametric');
    el.tiltOverlay.classList.toggle('hidden', state.mode !== 'tilt');
    el.tiltAngleTag.textContent = `俯角 ${state.tiltPitchDeg.toFixed(1)}° · 機高 ${state.camHeight.toFixed(2)}m`;
    if (state.mode === 'stadiametric') {
      positionBracketHandles();
    }

    // Viewfinder hints
    if (state.mode === 'stadiametric') {
      el.viewfinderHint.textContent = '拖曳黃色上下標線對齊已知高度物體；點畫面移動測光點';
    } else if (state.mode === 'tilt') {
      el.viewfinderHint.textContent = '將準星對準被攝體腳底與地面交界（低光環境可用）';
    } else {
      el.viewfinderHint.textContent = '拖曳下方手動滑桿預覽不同估焦距離的景深';
    }

    // Distance HUD
    el.distanceSourceTag.textContent = dist.source;
    el.distLockIcon.classList.toggle('hidden', !state.distLocked);
    el.distanceDisplay.textContent = formatDist(dist.meters);
    el.distanceDisplay.style.color = dist.meters < p.mfd ? 'var(--danger)' : 'var(--ivory)';
    const ftStr = dist.meters >= 50 ? '∞' : `${(dist.meters * 3.2808399).toFixed(1)} ft`;
    el.distanceSub.textContent = dist.meters >= 50
      ? '遠景無限遠'
      : `${state.unit === 'both' ? ftStr + ' · ' : ''}±${dist.uncertainty.toFixed(2)}m`;
    el.confidenceDot.style.background =
      dist.confidence === 'high' ? 'var(--good)' :
      dist.confidence === 'medium' ? 'var(--amber)' : 'var(--warn)';

    // Exposure HUD
    el.evLockIcon.classList.toggle('hidden', !state.evLocked);
    el.evDisplay.textContent = `EV₁₀₀ ${ev100.toFixed(1)}`;
    el.exposureDisplay.textContent = `${formatAperture(state.aperture)} · ${formatShutter(state.shutter)}`;
    el.meterSourceSub.textContent = `${meterModeObj.label} · ${state.meterSourceLabel}`;
    el.meterReticle.classList.toggle('locked', state.evLocked);
    el.meterReticle.style.left = `${state.reticleX * 100}%`;
    el.meterReticle.style.top = `${state.reticleY * 100}%`;

    // DoF Focus Scale
    const nearS = `${dof.near.toFixed(2)}m`;
    const farS = Number.isFinite(dof.far) ? `${dof.far.toFixed(2)}m` : '∞';
    const span = Number.isFinite(dof.far) ? dof.far - dof.near : Infinity;
    el.dofRangeText.textContent = `${nearS} – ${farS}`;
    el.dofSpanText.textContent = Number.isFinite(span)
      ? (span < 1 ? `(${Math.round(span * 100)}cm)` : `(${span.toFixed(2)}m)`)
      : '';
    el.hyperfocalText.textContent = `超焦距 H = ${dof.hyperfocal.toFixed(1)}m (${formatAperture(state.aperture)})`;

    const lastMark = p.marks[p.marks.length - 1];
    const suggested = dist.meters > lastMark * 1.45
      ? '∞'
      : `${p.marks.reduce((b, c) =>
          Math.abs(Math.log(c) - Math.log(Math.max(dist.meters, 0.2))) < Math.abs(Math.log(b) - Math.log(Math.max(dist.meters, 0.2))) ? c : b
        , p.marks[0])}m`;
    el.barrelBadge.textContent = `鏡筒轉至 ${suggested}`;

    const nx = normLogX(dof.near);
    const fx = normLogX(dof.far);
    const mfdX = normLogX(p.mfd);
    const hx = normLogX(dof.hyperfocal);
    const focusX = normLogX(dist.meters);
    const tight = Number.isFinite(span) && span / 2 < Math.max(0.08, dist.uncertainty * 1.1);

    el.mfdZone.style.width = `${mfdX}%`;
    el.dofBand.style.left = `${nx}%`;
    el.dofBand.style.width = `${Math.max(1.5, fx - nx)}%`;
    el.dofBand.style.background = (dist.meters < p.mfd || tight) ? 'rgba(240, 86, 82, 0.56)' : 'rgba(240, 173, 56, 0.52)';
    el.hyperTick.style.left = `${hx}%`;
    el.focusNeedle.style.left = `${focusX}%`;

    // Scale labels (skip 1.0 label if 0.9 sits immediately next to it so they never merge as "0.91")
    el.scaleTicks.innerHTML = '';
    p.marks.forEach((m) => {
      if (m === 1.0 && p.marks.includes(0.9)) return;
      const s = document.createElement('span');
      s.style.left = `${normLogX(m)}%`;
      s.textContent = String(m);
      el.scaleTicks.appendChild(s);
    });
    const infSpan = document.createElement('span');
    infSpan.style.left = '98%';
    infSpan.textContent = '∞';
    el.scaleTicks.appendChild(infSpan);

    // Warning text
    if (dist.meters < p.mfd) {
      el.dofWarningText.textContent = `小於 ${p.mfd}m 最近對焦`;
      el.dofWarningText.classList.remove('hidden');
      el.dofWarningText.style.color = 'var(--danger)';
    } else if (tight) {
      el.dofWarningText.textContent = '大光圈景深極淺，請留意誤差';
      el.dofWarningText.classList.remove('hidden');
      el.dofWarningText.style.color = 'var(--warn)';
    } else {
      el.dofWarningText.classList.add('hidden');
    }

    // Match Needle
    const clamped = Math.max(-3, Math.min(3, delta));
    const nColor = Math.abs(delta) <= 0.35 ? 'var(--good)' : Math.abs(delta) <= 1.0 ? 'var(--amber)' : 'var(--danger)';
    el.needleDeltaText.textContent = `${delta >= 0 ? '+' : ''}${delta.toFixed(1)} EV`;
    el.needleDeltaText.style.color = nColor;
    el.exposureNeedle.style.left = `${50 + (clamped / 3) * 48}%`;
    el.exposureNeedle.style.background = nColor;
    el.targetEvText.textContent = `目標 EV ${targetEV.toFixed(1)}`;
    const shake = state.shutter > (1 / Math.max(30, p.focalMM)) + 0.001;
    el.shakeAlertText.classList.toggle('hidden', !shake);
    el.targetEvText.classList.toggle('hidden', shake);

    // Dock labels
    el.meterModeLabel.textContent = meterModeObj.label;
    el.lockEvBtn.classList.toggle('active-lock', state.evLocked);
    el.lockEvLabel.textContent = state.evLocked ? 'EV 已鎖' : '鎖測光';
    el.lockDistBtn.classList.toggle('locked-good', state.distLocked);
    el.lockDistLabel.textContent = state.distLocked ? '已鎖焦距' : '鎖焦距';
    el.logFrameLabel.textContent = `#${state.logs.length + 1}`;

    renderDials();
  }

  function renderLogList() {
    if (!state.logs.length) {
      el.logListContainer.innerHTML = '<p class="field-note">尚未記錄任何格數。在主畫面點右下角按鈕即可記下光圈、快門、焦距與景深。</p>';
      return;
    }
    el.logListContainer.innerHTML = state.logs.map((entry, idx) => `
      <div class="log-item">
        <div>
          <div><strong class="accent-text">#${entry.frame}</strong> ${entry.aperture} · ${entry.shutter} · <strong class="good-text">${entry.dist}m</strong></div>
          <div class="log-meta">景深 ${entry.near}–${entry.far} · EV ${entry.ev} · ${entry.source} · ${entry.camera}</div>
        </div>
        <button type="button" class="text-btn danger-text" data-del="${idx}">刪除</button>
      </div>
    `).join('');
    el.logListContainer.querySelectorAll('[data-del]').forEach((btn) => {
      btn.onclick = () => {
        const i = Number(btn.dataset.del);
        state.logs.splice(i, 1);
        persistLogs();
        renderLogList();
        render();
      };
    });
  }

  function syncSettingsUI() {
    el.cameraProfileSelect.value = state.profileKey;
    el.evOffsetSlider.value = String(state.evOffset);
    el.evOffsetVal.textContent = `${state.evOffset >= 0 ? '+' : ''}${state.evOffset.toFixed(1)} EV`;
    el.compEvSlider.value = String(state.compEv);
    el.compEvVal.textContent = `${state.compEv === 0 ? '±0.0' : (state.compEv > 0 ? '+' : '') + state.compEv.toFixed(1)} EV`;
    el.camHeightSlider.value = String(state.camHeight);
    el.camHeightVal.textContent = `${state.camHeight.toFixed(2)} m`;
    el.vfovSlider.value = String(state.vfovDeg);
    el.vfovVal.textContent = `${state.vfovDeg}°`;
    el.unitSelect.value = state.unit;
    el.strictCocToggle.checked = state.strictCoc;
    el.brightlineToggle.checked = state.showBrightline;
  }

  // MARK: - Event Bindings

  el.startCameraBtn.onclick = startCamera;
  el.demoModeBtn.onclick = enterDemoMode;

  el.viewfinder.addEventListener('click', (e) => {
    if (e.target.closest('.camera-overlay') || e.target.closest('.preset-strip') || e.target.closest('.bracket-handle')) {
      return;
    }
    const rect = el.viewfinder.getBoundingClientRect();
    state.reticleX = Math.max(0.08, Math.min(0.92, (e.clientX - rect.left) / rect.width));
    state.reticleY = Math.max(0.08, Math.min(0.92, (e.clientY - rect.top) / rect.height));
    render();
  });

  bindBracketDrag(el.bracketTop);
  bindBracketDrag(el.bracketBottom);

  el.stadiametricPresets.querySelectorAll('.preset-pill').forEach((btn) => {
    btn.onclick = (e) => {
      e.stopPropagation();
      state.bracketHeightM = Number(btn.dataset.height);
      state.bracketName = btn.dataset.name;
      el.stadiametricPresets.querySelectorAll('.preset-pill').forEach((b) => b.classList.remove('active'));
      btn.classList.add('active');
      render();
    };
  });

  document.querySelectorAll('.mode-pill').forEach((pill) => {
    pill.onclick = async () => {
      state.mode = pill.dataset.mode;
      state.distLocked = false;
      state.lockedDist = null;
      document.querySelectorAll('.mode-pill').forEach((p) => p.classList.toggle('active', p === pill));
      if (state.mode === 'tilt') {
        await enableTiltSensor();
      }
      updateContextBars();
      render();
    };
  });

  el.isoSelect.onchange = (e) => {
    state.iso = Number(e.target.value);
    persistSettings();
    if (!state.evLocked) autoMatchShutter();
    render();
  };

  el.manualDistSlider.oninput = (e) => {
    state.manualDistM = Number(e.target.value);
    el.manualDistVal.textContent = `${state.manualDistM.toFixed(2)} m`;
    render();
  };

  el.demoEvSlider.oninput = (e) => {
    state.demoEV = Number(e.target.value);
    el.demoEvVal.textContent = `${state.demoEV.toFixed(1)} EV`;
    if (!state.evLocked) autoMatchShutter();
    render();
  };

  el.meterModeBtn.onclick = () => {
    state.meterModeIdx = (state.meterModeIdx + 1) % METER_MODES.length;
    showToast(`切換至${METER_MODES[state.meterModeIdx].label}光`);
    render();
  };

  el.lockEvBtn.onclick = () => {
    state.evLocked = !state.evLocked;
    state.lockedEV = state.evLocked ? activeEV100() : null;
    render();
  };

  el.lockDistBtn.onclick = () => {
    if (state.distLocked) {
      state.distLocked = false;
      state.lockedDist = null;
    } else {
      state.lockedDist = computeActiveDistance();
      state.distLocked = true;
    }
    render();
  };

  el.logShotBtn.onclick = () => {
    const p = profile();
    const dist = computeActiveDistance();
    const dof = computeDoF(dist.meters, p.focalMM, state.aperture, state.strictCoc ? 0.025 : 0.030);
    state.logs.unshift({
      frame: state.logs.length + 1,
      time: new Date().toISOString(),
      camera: p.name,
      aperture: formatAperture(state.aperture),
      shutter: formatShutter(state.shutter),
      ev: activeEV100().toFixed(1),
      dist: dist.meters >= 50 ? 'INF' : dist.meters.toFixed(2),
      near: dof.near.toFixed(2),
      far: Number.isFinite(dof.far) ? `${dof.far.toFixed(2)}m` : '∞',
      source: dist.source
    });
    persistLogs();
    render();
    showToast(`已記錄第 #${state.logs[0].frame} 張`);
  };

  // Long press or settings to open shot log
  let holdTimer = null;
  el.logShotBtn.addEventListener('pointerdown', () => {
    holdTimer = setTimeout(() => {
      renderLogList();
      el.logModal.classList.remove('hidden');
    }, 520);
  });
  ['pointerup', 'pointerleave', 'pointercancel'].forEach((evt) => {
    el.logShotBtn.addEventListener(evt, () => clearTimeout(holdTimer));
  });

  // Settings Modal
  const openSettings = () => {
    syncSettingsUI();
    el.settingsModal.classList.remove('hidden');
  };
  el.cameraPresetBtn.onclick = openSettings;
  el.settingsOpenBtn.onclick = openSettings;
  el.settingsCloseBtn.onclick = () => el.settingsModal.classList.add('hidden');
  el.settingsModal.addEventListener('click', (e) => {
    if (e.target === el.settingsModal) el.settingsModal.classList.add('hidden');
  });

  el.cameraProfileSelect.onchange = (e) => {
    state.profileKey = e.target.value;
    const p = profile();
    state.aperture = p.apertures[0];
    autoMatchShutter();
    persistSettings();
    render();
  };

  el.evOffsetSlider.oninput = (e) => {
    state.evOffset = Number(e.target.value);
    el.evOffsetVal.textContent = `${state.evOffset >= 0 ? '+' : ''}${state.evOffset.toFixed(1)} EV`;
    if (!state.evLocked) autoMatchShutter();
    persistSettings();
    render();
  };

  document.querySelectorAll('[data-ref-ev]').forEach((btn) => {
    btn.onclick = () => {
      const refEV = Number(btn.dataset.refEv);
      const baseRaw = state.demoMode && !state.cameraActive ? state.demoEV : state.smoothedEV;
      state.evOffset = Math.max(-6, Math.min(6, Number((refEV - baseRaw).toFixed(1))));
      syncSettingsUI();
      if (!state.evLocked) autoMatchShutter();
      persistSettings();
      render();
      showToast(`已校準基準至 EV ${refEV}`);
    };
  });

  el.compEvSlider.oninput = (e) => {
    state.compEv = Number(e.target.value);
    el.compEvVal.textContent = `${state.compEv === 0 ? '±0.0' : (state.compEv > 0 ? '+' : '') + state.compEv.toFixed(1)} EV`;
    if (!state.evLocked) autoMatchShutter();
    persistSettings();
    render();
  };

  el.camHeightSlider.oninput = (e) => {
    state.camHeight = Number(e.target.value);
    el.camHeightVal.textContent = `${state.camHeight.toFixed(2)} m`;
    persistSettings();
    render();
  };

  el.vfovSlider.oninput = (e) => {
    state.vfovDeg = Number(e.target.value);
    el.vfovVal.textContent = `${state.vfovDeg}°`;
    persistSettings();
    render();
  };

  el.unitSelect.onchange = (e) => {
    state.unit = e.target.value;
    persistSettings();
    render();
  };

  el.strictCocToggle.onchange = (e) => {
    state.strictCoc = e.target.checked;
    persistSettings();
    render();
  };

  el.brightlineToggle.onchange = (e) => {
    state.showBrightline = e.target.checked;
    persistSettings();
    render();
  };

  el.openLogFromSettingsBtn.onclick = () => {
    el.settingsModal.classList.add('hidden');
    renderLogList();
    el.logModal.classList.remove('hidden');
  };

  el.logCloseBtn.onclick = () => el.logModal.classList.add('hidden');
  el.logModal.addEventListener('click', (e) => {
    if (e.target === el.logModal) el.logModal.classList.add('hidden');
  });

  el.clearLogBtn.onclick = () => {
    state.logs = [];
    persistLogs();
    renderLogList();
    render();
    showToast('已清空紀錄');
  };

  el.exportCsvBtn.onclick = () => {
    if (!state.logs.length) {
      showToast('目前沒有可匯出的紀錄');
      return;
    }
    const header = 'Frame,Time,Camera,Aperture,Shutter,EV100,Distance(m),DoF_Near(m),DoF_Far,Source';
    const rows = state.logs.slice().reverse().map((l) =>
      `${l.frame},${l.time},"${l.camera}",${l.aperture},${l.shutter},${l.ev},${l.dist},${l.near},${l.far},"${l.source}"`
    );
    const blob = new Blob([[header, ...rows].join('\n')], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'rolleimeter_shots.csv';
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  window.addEventListener('resize', () => {
    if (state.mode === 'stadiametric') positionBracketHandles();
  });

  // Register Service Worker for offline Home Screen use
  if ('serviceWorker' in navigator) {
    window.addEventListener('load', () => {
      navigator.serviceWorker.register('./sw.js').catch(() => {});
    });
  }

  // Initial draw
  syncSettingsUI();
  updateContextBars();
  autoMatchShutter();
  render();
})();
