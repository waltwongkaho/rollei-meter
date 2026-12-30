import Foundation
import simd

/// Pure optical, exposure, and non-LiDAR rangefinding calculations.
/// Designed to have zero UIKit/AVFoundation dependencies so it can be thoroughly unit tested.
enum OpticalMath {

    // MARK: - Exposure & Metering

    /// Computes normalized scene brightness `EV100` from camera exposure metadata.
    /// Formula: `EV100 = log2(N^2 / t) - log2(ISO / 100)`.
    static func computeEV100(
        aperture: Double,
        shutterSeconds: Double,
        iso: Double,
        calibrationOffsetEV: Double = 0.0
    ) -> Double {
        guard aperture > 0, shutterSeconds > 0, iso > 0 else { return 0 }
        let evAtISO = log2((aperture * aperture) / shutterSeconds)
        let isoShift = log2(iso / 100.0)
        return evAtISO - isoShift + calibrationOffsetEV
    }

    /// Computes target shutter speed (in seconds) for a given film EV and aperture.
    static func idealShutterSeconds(evFilm: Double, aperture: Double) -> Double {
        guard aperture > 0 else { return 0 }
        return (aperture * aperture) / pow(2.0, evFilm)
    }

    /// Computes target f-number for a given film EV and shutter speed.
    static func idealAperture(evFilm: Double, shutterSeconds: Double) -> Double {
        guard shutterSeconds > 0 else { return 0 }
        return sqrt(shutterSeconds * pow(2.0, evFilm))
    }

    /// Difference in stops between chosen settings and measured scene exposure.
    /// Positive value means overexposed; negative value means underexposed.
    static func matchNeedleDeltaStops(
        evFilm: Double,
        selectedAperture: Double,
        selectedShutterSeconds: Double
    ) -> Double {
        guard selectedAperture > 0, selectedShutterSeconds > 0 else { return 0 }
        let cameraEV = log2((selectedAperture * selectedAperture) / selectedShutterSeconds)
        // Lower cameraEV lets in more light -> positive overexposure.
        return evFilm - cameraEV
    }

    /// Returns the closest discrete shutter speed or aperture on the camera dial (in log/stop space).
    static func nearestStop(to target: Double, in stops: [Double]) -> Double {
        guard let first = stops.first else { return target }
        guard target > 0 else { return first }
        return stops.min(by: { abs(log2($0) - log2(target)) < abs(log2($1) - log2(target)) }) ?? first
    }

    /// Computes stop offset between a metered region's average luma (0...1 linear) and the full frame luma.
    /// Clamped to avoid extreme swings from clipped highlights or pure black shadows.
    static func spotLumaDeltaEV(spotMeanLuma: Double, frameMeanLuma: Double, clampStops: Double = 3.5) -> Double {
        let s = max(spotMeanLuma, 0.004)
        let f = max(frameMeanLuma, 0.004)
        let delta = log2(s / f)
        return min(max(delta, -clampStops), clampStops)
    }

    // MARK: - Depth of Field & Hyperfocal (35mm Full Frame)

    /// Computes hyperfocal distance (meters) from focal length (mm), f-number, and circle of confusion (mm).
    /// `H = f^2 / (N * c) + f`
    static func hyperfocalMeters(
        focalLengthMM: Double,
        aperture: Double,
        cocMM: Double = 0.030
    ) -> Double {
        guard focalLengthMM > 0, aperture > 0, cocMM > 0 else { return .infinity }
        let hMM = (focalLengthMM * focalLengthMM) / (aperture * cocMM) + focalLengthMM
        return hMM / 1000.0
    }

    /// Computes exact near/far depth of field limits (meters) for a focus distance in meters.
    static func depthOfField(
        focusDistanceMeters: Double,
        focalLengthMM: Double,
        aperture: Double,
        cocMM: Double = 0.030
    ) -> DepthOfFieldResult {
        let fMM = max(1.0, focalLengthMM)
        let dMM = max(fMM + 1.0, focusDistanceMeters * 1000.0)
        let hMM = (fMM * fMM) / (aperture * cocMM) + fMM

        let nearMM = (dMM * (hMM - fMM)) / (hMM + dMM - 2.0 * fMM)
        let farDenominator = hMM - dMM
        let farMeters: Double
        if farDenominator <= 0 {
            farMeters = .infinity
        } else {
            farMeters = (dMM * (hMM - fMM)) / farDenominator / 1000.0
        }

        return DepthOfFieldResult(
            subjectDistanceMeters: focusDistanceMeters,
            hyperfocalMeters: hMM / 1000.0,
            nearLimitMeters: max(fMM / 1000.0, nearMM / 1000.0),
            farLimitMeters: farMeters
        )
    }

    /// Suggests the nearest engraved barrel mark on the Rollei 35 lens (or ∞ beyond 10 m).
    static func nearestBarrelMark(to meters: Double, marks: [Double]) -> Double? {
        guard let last = marks.last else { return nil }
        if meters > last * 1.45 { return nil } // ∞
        return marks.min(by: { abs(log($0) - log(max(meters, 0.2))) < abs(log($1) - log(max(meters, 0.2))) })
    }

    // MARK: - Non-LiDAR Rangefinding Algorithms

    /// 1) Inverse-distance linear least-squares fit for `AVCaptureDevice.lensPosition`.
    /// Model: `1 / d = slope * lensPosition + intercept`
    static func fitLensCalibrationCurve(
        samples: [LensCalibrationSample],
        deviceModel: String = "iPhone"
    ) -> LensCalibrationCurve? {
        let valid = samples.filter { $0.distanceMeters > 0.1 && (0.0...1.0).contains($0.lensPosition) }
        guard valid.count >= 2 else { return nil }

        let xs = valid.map(\.lensPosition)
        let ys = valid.map { 1.0 / $0.distanceMeters }
        let n = Double(valid.count)

        let meanX = xs.reduce(0, +) / n
        let meanY = ys.reduce(0, +) / n

        var sxx = 0.0
        var sxy = 0.0
        var syy = 0.0
        for (x, y) in zip(xs, ys) {
            let dx = x - meanX
            let dy = y - meanY
            sxx += dx * dx
            sxy += dx * dy
            syy += dy * dy
        }
        guard sxx > 1e-6 else { return nil }

        let slope = sxy / sxx
        let intercept = meanY - slope * meanX

        // Slope should be negative (larger lensPosition => farther => smaller 1/d).
        guard slope < -1e-4 else { return nil }

        var sse = 0.0
        for (x, y) in zip(xs, ys) {
            let pred = slope * x + intercept
            let err = y - pred
            sse += err * err
        }
        let r2 = syy > 1e-9 ? max(0.0, min(1.0, 1.0 - sse / syy)) : 1.0

        return LensCalibrationCurve(
            samples: valid.sorted(by: { $0.distanceMeters < $1.distanceMeters }),
            slope: slope,
            intercept: intercept,
            rSquared: r2,
            calibratedAt: Date(),
            deviceModel: deviceModel
        )
    }

    /// Evaluates physical distance in meters from `AVCaptureDevice.lensPosition` and calibration curve.
    static func distanceFromLensPosition(
        _ lensPosition: Double,
        curve: LensCalibrationCurve
    ) -> (meters: Double, confidence: DistanceConfidence, uncertainty: Double) {
        let clampedPos = min(max(lensPosition, 0.0), 1.0)
        let invD = curve.slope * clampedPos + curve.intercept
        guard invD > 0.04 else { // > 25m -> treat as infinity region
            return (meters: 30.0, confidence: curve.isUserCalibrated ? .low : .uncalibrated, uncertainty: 15.0)
        }

        let meters = min(max(1.0 / invD, 0.15), 30.0)
        // Because `d = 1 / (slope * p + intercept)`, sensitivity grows quadratically with distance:
        // `|dd/dp| ≈ d^2 * |slope|`. Assuming ~0.015 jitter in lensPosition.
        let estimatedJitter = 0.015
        let uncertainty = min(meters * 0.65, meters * meters * abs(curve.slope) * estimatedJitter)

        let confidence: DistanceConfidence
        if !curve.isUserCalibrated {
            confidence = .uncalibrated
        } else if meters <= 3.2 && curve.rSquared >= 0.96 {
            confidence = .high
        } else if meters <= 5.5 && curve.rSquared >= 0.88 {
            confidence = .medium
        } else {
            confidence = .low
        }

        return (meters, confidence, uncertainty)
    }

    /// 2) Ground-plane tilt angle trigonometry.
    /// - Parameters:
    ///   - cameraHeightMeters: Height of phone lens above flat ground (e.g. eye level ~1.60m, waist ~1.00m).
    ///   - downwardPitchDegrees: Angle below the horizontal horizon (`0°` = level, `45°` = looking down 45°).
    static func distanceFromGroundTilt(
        cameraHeightMeters: Double,
        downwardPitchDegrees: Double
    ) -> Double? {
        guard cameraHeightMeters > 0.1, downwardPitchDegrees > 1.5, downwardPitchDegrees < 88.0 else {
            return nil
        }
        let radians = downwardPitchDegrees * .pi / 180.0
        let dist = cameraHeightMeters / tan(radians)
        return min(max(dist, 0.2), 60.0)
    }

    /// 3) Stadiametric (known-height bracket) distance from camera vertical field of view.
    /// `d = (realHeight / 2) / tan((fractionOfFrameHeight * vFOV) / 2)`
    static func distanceFromStadiametricBracket(
        realHeightMeters: Double,
        frameHeightFraction: Double,
        verticalFOVDegrees: Double
    ) -> Double? {
        guard realHeightMeters > 0.02,
              frameHeightFraction > 0.015,
              frameHeightFraction <= 1.2,
              verticalFOVDegrees > 5.0,
              verticalFOVDegrees < 140.0 else {
            return nil
        }
        let vFovRad = verticalFOVDegrees * .pi / 180.0
        let halfTanFull = tan(vFovRad / 2.0)
        // Pinhole sensor projection: pixel fraction scales proportionally with tan(theta).
        let dist = realHeightMeters / (2.0 * frameHeightFraction * halfTanFull)
        return min(max(dist, 0.2), 80.0)
    }

    /// 4) Two-ray 3D parallax triangulation (for ARKit VIO without LiDAR).
    /// Finds the closest point between Ray A `(originA, dirA)` and Ray B `(originB, dirB)`,
    /// returning the distance from `originB` (latest camera pose) to the triangulated subject, plus ray skew error.
    static func triangulateTwoRays(
        originA: SIMD3<Float>,
        directionA: SIMD3<Float>,
        originB: SIMD3<Float>,
        directionB: SIMD3<Float>
    ) -> (distanceFromB: Double, baselineMeters: Double, skewErrorMeters: Double)? {
        let d1 = simd_normalize(directionA)
        let d2 = simd_normalize(directionB)
        let w0 = originA - originB
        let baseline = Double(simd_length(w0))
        guard baseline >= 0.08 else { return nil } // Need at least 8cm baseline

        let a = simd_dot(d1, d1)
        let b = simd_dot(d1, d2)
        let c = simd_dot(d2, d2)
        let d = simd_dot(d1, w0)
        let e = simd_dot(d2, w0)

        let denom = a * c - b * b
        guard denom > 1e-4 else { return nil } // Rays nearly parallel

        let sc = (b * e - c * d) / denom
        let tc = (a * e - b * d) / denom
        // Subject must be in front of both camera poses.
        guard sc > 0.2, tc > 0.2 else { return nil }

        let p1 = originA + sc * d1
        let p2 = originB + tc * d2
        let skew = Double(simd_length(p1 - p2))
        let midpoint = (p1 + p2) * 0.5
        let distFromB = Double(simd_length(midpoint - originB))

        return (distanceFromB: distFromB, baselineMeters: baseline, skewErrorMeters: skew)
    }
}
