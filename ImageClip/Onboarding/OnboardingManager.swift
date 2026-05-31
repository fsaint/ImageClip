// ImageClip/Onboarding/OnboardingManager.swift
import Foundation

enum OnboardingStep: String, CaseIterable {
    case welcome
    case accessibility
    case pressHotkey1
    case copyItem
    case pressHotkey2
    case pressHotkey3
    case done
}

class OnboardingManager: ObservableObject {
    @Published private(set) var currentStep: OnboardingStep = .welcome

    private let defaults: UserDefaults
    private static let completedKey = "onboardingCompleted"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isOnboardingNeeded: Bool {
        !defaults.bool(forKey: OnboardingManager.completedKey)
    }

    func advance() {
        guard let idx = OnboardingStep.allCases.firstIndex(of: currentStep),
              idx + 1 < OnboardingStep.allCases.count else { return }
        currentStep = OnboardingStep.allCases[idx + 1]
    }

    func complete() {
        defaults.set(true, forKey: OnboardingManager.completedKey)
        currentStep = .done
    }

    func reset() {
        defaults.removeObject(forKey: OnboardingManager.completedKey)
        currentStep = .welcome
    }
}
