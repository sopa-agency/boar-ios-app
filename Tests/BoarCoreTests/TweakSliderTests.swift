import Testing

@testable import BoarCore

/// Android's TweakSliderTest: Phone setup › Custom (adam's approved mock-up, 30 Nov).
struct TweakSliderTests {
    let ctx = [2048, 3072, 4096, 8192, 16384]
    let timeLimit = [120, 300, 600, 1200, 0]

    @Test func theSliderStartsAtTheStepNearestTheAutoValue() {
        #expect(TweakSlider.nearest(ctx, 4096) == 2)
        #expect(TweakSlider.nearest(ctx, 3000) == 1)
        #expect(TweakSlider.nearest([1, 2, 3, 4], 0) == 0)
        #expect(TweakSlider.nearest([1, 2, 3, 4], 6) == 3)
        // No limit (0) sits past every number: 7 minutes is nearest 5, never "No limit".
        #expect(TweakSlider.nearest(timeLimit, 420) == 1)
        #expect(TweakSlider.nearest(timeLimit, 5000) == 3)
    }

    @Test func aValueTheSliderAlreadyHasShowsOnItsOwnStep() {
        #expect(TweakSlider.nearest(timeLimit, 0) == 4)
        #expect(TweakSlider.nearest(ctx, 2048) == 0)
    }

    @Test func theAutoSwitchGivesAutoWhenOnAndTheStepNearestAutoWhenTurnedOff() {
        #expect(TweakSlider.switched(on: true, steps: ctx, auto: 4096) == nil)
        #expect(TweakSlider.switched(on: false, steps: ctx, auto: 4096) == 4096)
        #expect(TweakSlider.switched(on: false, steps: timeLimit, auto: 420) == 300)
    }

    @Test func thePresetPickerStartsWithBalancedAutoAndHoldsEveryPresetOnce() {
        #expect(TweakPreset.menu.first == .path)
        #expect(Set(TweakPreset.menu) == Set(TweakPreset.allCases))
        #expect(TweakPreset.menu.count == TweakPreset.allCases.count)
    }

    @Test func aRowChangedFromAPresetMakesItCustomAndResetAllBringsBalancedAutoBack() {
        let forage = TweakPreset.forage.applyTo(EngineTweaks())
        #expect(TweakPreset.of(forage) == .forage)
        var changed = forage
        changed.threads = 3
        #expect(TweakPreset.of(changed) == nil)
        // Auto turned off on Balanced sets the Auto value by hand: that is Custom too, as in the mock-up.
        var byHand = EngineTweaks()
        byHand.contextTokens = TweakSlider.switched(on: false, steps: ctx, auto: 4096)
        #expect(TweakPreset.of(byHand) == nil)
        #expect(TweakPreset.of(EngineTweaks()) == .path)
    }
}
