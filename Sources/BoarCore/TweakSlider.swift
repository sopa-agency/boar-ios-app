import Foundation

/// Phone setup's number rows (android engine `TweakSlider.kt`; adam's approved mock-up, 30 Nov): an Auto switch, and with
/// Auto off a slider over the values the row always allowed, starting at the Auto value. Pure.
public enum TweakSlider {
    /// The step nearest `target`. 0 in `steps` is No limit (the time limit): past every number, picked only for 0.
    public static func nearest(_ steps: [Int], _ target: Int) -> Int {
        let noLimit = steps.contains(0)
        func rank(_ v: Int) -> Int64 { noLimit && v == 0 ? Int64.max / 2 : Int64(v) }
        let goal = rank(target)
        // Kotlin's minByOrNull: the first of equals.
        var best: Int?
        var bestDistance = Int64.max
        for i in steps.indices {
            let d = abs(rank(steps[i]) - goal)
            if d < bestDistance { best = i; bestDistance = d }
        }
        return best ?? 0
    }

    /// The row's value after its Auto switch: nil (Auto) when on; off, the step nearest the Auto value.
    public static func switched(on: Bool, steps: [Int], auto: Int) -> Int? { on ? nil : steps[nearest(steps, auto)] }
}
