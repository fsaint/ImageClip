// ImageClipTests/OnboardingManagerTests.swift
import XCTest
@testable import ImageClip

final class OnboardingManagerTests: XCTestCase {

    func makeManager() -> OnboardingManager {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        return OnboardingManager(defaults: defaults)
    }

    func testInitialStepIsWelcome() {
        XCTAssertEqual(makeManager().currentStep, .welcome)
    }

    func testIsOnboardingNeeded_initially() {
        XCTAssertTrue(makeManager().isOnboardingNeeded)
    }

    func testAdvanceFromWelcomeToAccessibility() {
        let mgr = makeManager()
        mgr.advance()
        XCTAssertEqual(mgr.currentStep, .accessibility)
    }

    func testCannotAdvancePastLastStep() {
        let mgr = makeManager()
        OnboardingStep.allCases.forEach { _ in mgr.advance() }
        XCTAssertEqual(mgr.currentStep, .done)
    }

    func testCompleteMarksOnboardingDone() {
        let mgr = makeManager()
        mgr.complete()
        XCTAssertFalse(mgr.isOnboardingNeeded)
    }

    func testAllStepsInOrder() {
        let expected: [OnboardingStep] = [
            .welcome, .accessibility, .pressHotkey1, .copyItem,
            .pressHotkey2, .pressHotkey3, .done
        ]
        XCTAssertEqual(OnboardingStep.allCases, expected)
    }
}
