import XCTest
import simd
@testable import RolleiMeter

final class OpticalMathTests: XCTestCase {

    func testSunny16EV100() {
        // Sunny 16 rule: f/16, 1/125s, ISO 100 -> ~EV15
        let ev = OpticalMath.computeEV100(aperture: 16.0, shutterSeconds: 1.0 / 125.0, iso: 100.0)
        XCTAssertEqual(ev, 14.966, accuracy: 0.05)
    }

    func testRollei35SWideOpenDoFAtMinimumFocus() {
        // Rollei 35 S: 40mm f/2.8 at 0.9m (CoC = 0.030mm) should have razor-thin DoF (~7-8cm total).
        let dof = OpticalMath.depthOfField(
            focusDistanceMeters: 0.9,
            focalLengthMM: 40.0,
            aperture: 2.8,
            cocMM: 0.030
        )
        XCTAssertEqual(dof.hyperfocalMeters, 19.09, accuracy: 0.1)
        XCTAssertEqual(dof.nearLimitMeters, 0.86, accuracy: 0.02)
        XCTAssertEqual(dof.farLimitMeters, 0.94, accuracy: 0.02)
        XCTAssertTrue(dof.isCriticalShallow)
    }

    func testRollei35SDofAtF8StreetZone() {
        // 40mm f/8 at 3.0m (CoC = 0.030mm) should give generous street-shooting DoF.
        let dof = OpticalMath.depthOfField(
            focusDistanceMeters: 3.0,
            focalLengthMM: 40.0,
            aperture: 8.0,
            cocMM: 0.030
        )
        XCTAssertLessThan(dof.nearLimitMeters, 2.2)
        XCTAssertGreaterThan(dof.farLimitMeters, 5.2)
        XCTAssertFalse(dof.isCriticalShallow)
    }

    func testGroundTiltTrigonometry() {
        // Height 1.60m, pitch 45° down -> distance = 1.60m
        let dist = OpticalMath.distanceFromGroundTilt(cameraHeightMeters: 1.60, downwardPitchDegrees: 45.0)
        XCTAssertNotNil(dist)
        XCTAssertEqual(dist ?? 0, 1.60, accuracy: 0.01)
    }

    func testStadiametricBracketDistance() {
        // Real height 1.70m, vertical FOV 60°, half frame height (0.5) -> tan(30°) = 0.57735
        // d = 1.70 / (2 * 0.5 * tan(30°)) = 1.70 / 0.57735 ≈ 2.944m
        let dist = OpticalMath.distanceFromStadiametricBracket(
            realHeightMeters: 1.70,
            frameHeightFraction: 0.5,
            verticalFOVDegrees: 60.0
        )
        XCTAssertNotNil(dist)
        XCTAssertEqual(dist ?? 0, 2.944, accuracy: 0.02)
    }

    func testLensCalibrationFitAndEval() {
        // Exact synthetic model: 1/d = -10 * p + 10.5
        // p = 0.94 -> 1/d = 1.1 -> d ≈ 0.91m
        let samples = [
            LensCalibrationSample(distanceMeters: 0.9, lensPosition: (1.0 / 0.9 - 10.5) / -10.0),
            LensCalibrationSample(distanceMeters: 1.5, lensPosition: (1.0 / 1.5 - 10.5) / -10.0),
            LensCalibrationSample(distanceMeters: 3.0, lensPosition: (1.0 / 3.0 - 10.5) / -10.0)
        ]
        guard let curve = OpticalMath.fitLensCalibrationCurve(samples: samples) else {
            return XCTFail("Expected valid calibration curve")
        }
        XCTAssertGreaterThan(curve.rSquared, 0.999)

        let eval = OpticalMath.distanceFromLensPosition(samples[1].lensPosition, curve: curve)
        XCTAssertEqual(eval.meters, 1.5, accuracy: 0.02)
        XCTAssertEqual(eval.confidence, .high)
    }

    func testTwoRayParallaxTriangulation() {
        // Camera A at (0,0,0) looking at (0.1, 0, -2.0)
        // Camera B at (0.2,0,0) looking at (0.1, 0, -2.0)
        let target = SIMD3<Float>(0.1, 0.0, -2.0)
        let originA = SIMD3<Float>(0.0, 0.0, 0.0)
        let originB = SIMD3<Float>(0.2, 0.0, 0.0)
        let res = OpticalMath.triangulateTwoRays(
            originA: originA,
            directionA: target - originA,
            originB: originB,
            directionB: target - originB
        )
        XCTAssertNotNil(res)
        XCTAssertEqual(res?.distanceFromB ?? 0, Double(simd_length(target - originB)), accuracy: 0.01)
        XCTAssertEqual(res?.skewErrorMeters ?? 1, 0.0, accuracy: 0.001)
    }

    func testMatchNeedleAndNearestStop() {
        // EV12 at f/4 -> ideal shutter 16 / 4096 = 1/256s -> closest Rollei stop 1/250
        let ideal = OpticalMath.idealShutterSeconds(evFilm: 12.0, aperture: 4.0)
        let snapped = OpticalMath.nearestStop(to: ideal, in: CameraProfile.rollei35S.shutterSpeeds)
        XCTAssertEqual(snapped, 1.0 / 250.0, accuracy: 0.0001)

        let delta = OpticalMath.matchNeedleDeltaStops(
            evFilm: 12.0,
            selectedAperture: 4.0,
            selectedShutterSeconds: 1.0 / 125.0
        )
        XCTAssertEqual(delta, 1.0, accuracy: 0.05) // 1 stop overexposed
    }
}
