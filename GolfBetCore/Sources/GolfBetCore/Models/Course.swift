import Foundation

/// A single hole's static info needed for scoring: par (for point-based
/// games) and stroke index (for allocating handicap strokes, 1 = hardest
/// hole, 18 = easiest).
public struct HoleInfo: Codable, Hashable, Sendable {
    public var number: Int
    public var par: Int
    public var strokeIndex: Int

    public init(number: Int, par: Int, strokeIndex: Int) {
        self.number = number
        self.par = par
        self.strokeIndex = strokeIndex
    }
}

public struct CourseInfo: Codable, Hashable, Sendable {
    public var name: String
    public var holes: [HoleInfo]

    public init(name: String, holes: [HoleInfo]) {
        self.name = name
        self.holes = holes
    }

    public func hole(_ number: Int) -> HoleInfo? {
        holes.first { $0.number == number }
    }

    public var holeCount: Int { holes.count }

    /// A standard 18-hole course with scratch (index 1...18) stroke indexes,
    /// alternating par 4/3/5 to give a reasonable default when a real
    /// course card hasn't been entered yet.
    public static func defaultCourse(name: String = "New Course", holeCount: Int = 18) -> CourseInfo {
        let pars: [Int] = (1...holeCount).map { hole in
            switch hole % 6 {
            case 1, 4: return 4
            case 2, 5: return 3
            default: return 5
            }
        }
        // Interleave stroke index so hardest holes aren't all on the front 9.
        let strokeIndexes = strokeIndexPattern(holeCount: holeCount)
        let holes = (1...holeCount).map { n in
            HoleInfo(number: n, par: pars[n - 1], strokeIndex: strokeIndexes[n - 1])
        }
        return CourseInfo(name: name, holes: holes)
    }

    /// Returns, for each hole number 1...holeCount, its default stroke index.
    /// For a standard 18-hole layout this interleaves front/back nine so the
    /// hardest holes aren't clustered on one side. Any other hole count
    /// falls back to a simple sequential assignment (hole N = index N),
    /// which is only ever a placeholder until the user enters a real card.
    private static func strokeIndexPattern(holeCount: Int) -> [Int] {
        guard holeCount == 18 else {
            return Array(1...max(holeCount, 1))
        }
        // Hole numbers in difficulty-rank order (hardest to easiest),
        // alternating front/back nine. holeOrder[i] is the hole that
        // receives stroke index i+1.
        let holeOrder = [1, 10, 3, 12, 5, 14, 7, 16, 9,
                          18, 2, 11, 4, 13, 6, 15, 8, 17]
        var pattern = [Int](repeating: 0, count: holeCount)
        for (index, hole) in holeOrder.enumerated() {
            pattern[hole - 1] = index + 1
        }
        return pattern
    }
}
