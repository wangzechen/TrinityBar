import XCTest
@testable import TrinityBar

final class VolumeDisplayTests: XCTestCase {
    private func dots(_ volume: Float, muted: Bool = false, controllable: Bool = true) -> Int {
        AudioVolumeMonitor.volumeDots(volume: volume, isMuted: muted, isVolumeControllable: controllable)
    }

    private func progress(_ volume: Float, muted: Bool = false, controllable: Bool = true) -> Double {
        AudioVolumeMonitor.effectiveProgress(volume: volume, isMuted: muted, isVolumeControllable: controllable)
    }

    private func text(_ volume: Float, muted: Bool = false, controllable: Bool = true) -> String {
        AudioVolumeMonitor.volumeLevelText(volume: volume, isMuted: muted, isVolumeControllable: controllable)
    }

    func testDotThresholds() {
        XCTAssertEqual(dots(0.0), 0)
        XCTAssertEqual(dots(0.01), 0)
        XCTAssertEqual(dots(0.02), 1)
        XCTAssertEqual(dots(0.27), 1)
        XCTAssertEqual(dots(0.28), 2)
        XCTAssertEqual(dots(0.52), 2)
        XCTAssertEqual(dots(0.53), 3)
        XCTAssertEqual(dots(0.77), 3)
        XCTAssertEqual(dots(0.78), 4)
        XCTAssertEqual(dots(1.0), 4)
    }

    func testMutedShowsNoLevel() {
        XCTAssertEqual(dots(0.9, muted: true), 0)
        XCTAssertEqual(progress(0.9, muted: true), 0.0)
        XCTAssertEqual(text(0.9, muted: true), "Muted")
    }

    func testNonControllableOutputShowsNoStaleLevel() {
        // e.g. switched from speakers at 90% to an HDMI display: the old 0.9 must not be shown.
        XCTAssertEqual(dots(0.9, controllable: false), 0)
        XCTAssertEqual(progress(0.9, controllable: false), 0.0)
        XCTAssertEqual(text(0.9, controllable: false), "—")
    }

    func testMutedNonControllableOutputStillReportsMuted() {
        XCTAssertEqual(text(0.9, muted: true, controllable: false), "Muted")
    }

    func testControllableLevelText() {
        XCTAssertEqual(text(0.0), "0%")
        XCTAssertEqual(text(0.454), "45%")
        XCTAssertEqual(text(0.455), "46%")
        XCTAssertEqual(text(1.0), "100%")
        XCTAssertEqual(text(1.2), "100%")
    }

    func testProgressIsClamped() {
        XCTAssertEqual(progress(0.6), 0.6, accuracy: 1e-6)
        XCTAssertEqual(progress(1.4), 1.0)
        XCTAssertEqual(progress(-0.2), 0.0)
    }

    func testSteppedVolumeMovesOnSixteenthGrid() {
        let step = AudioVolumeMonitor.steppedVolume
        XCTAssertEqual(step(0.5, 1), 0.5625, accuracy: 1e-6)
        XCTAssertEqual(step(0.5, -1), 0.4375, accuracy: 1e-6)
        // Off-grid level from a drag snaps to the neighbouring grid point, no drift.
        XCTAssertEqual(step(0.53, 1), 0.5625, accuracy: 1e-6)
        XCTAssertEqual(step(0.53, -1), 0.5, accuracy: 1e-6)
        // Float noise just below a grid point still counts as on-grid.
        XCTAssertEqual(step(0.5624999, 1), 0.625, accuracy: 1e-6)
    }

    func testSteppedVolumeIsClamped() {
        XCTAssertEqual(AudioVolumeMonitor.steppedVolume(1.0, steps: 1), 1.0)
        XCTAssertEqual(AudioVolumeMonitor.steppedVolume(0.0, steps: -1), 0.0)
        XCTAssertEqual(AudioVolumeMonitor.steppedVolume(0.98, steps: 1), 1.0)
    }

    func testTransientFooterOnlyOverridesNone() {
        XCTAssertEqual(TrinityEmblemState.footerMode(setting: .none, showsTransientVolumeFooter: true), .volumeDots)
        XCTAssertEqual(TrinityEmblemState.footerMode(setting: .none, showsTransientVolumeFooter: false), BottomIndicatorMode.none)
        XCTAssertEqual(TrinityEmblemState.footerMode(setting: .volumeArc, showsTransientVolumeFooter: true), .volumeArc)
        XCTAssertEqual(TrinityEmblemState.footerMode(setting: .volumeDots, showsTransientVolumeFooter: false), .volumeDots)
    }
}
