import Foundation
import GolfBetCore

// Models for golfcourseapi.com. Written from the public docs rather than a
// live response (this repo's dev environment couldn't reach the API to
// verify), so decoding is deliberately tolerant of the couple of field-name
// variations different golf data providers use for a hole's stroke index.
// If your build fails to import real courses, check a live response's JSON
// against `GolfCourseHole` below and add/adjust the coding keys.

struct GolfCourseSearchResponse: Decodable {
    var courses: [GolfCourseSummary]
}

struct GolfCourseLocation: Decodable, Hashable {
    var city: String?
    var state: String?
    var country: String?
}

struct GolfCourseSummary: Decodable, Identifiable, Hashable {
    var id: Int
    var clubName: String
    var courseName: String
    var location: GolfCourseLocation?

    private enum CodingKeys: String, CodingKey {
        case id, location
        case clubName = "club_name"
        case courseName = "course_name"
    }

    var displayName: String {
        courseName.isEmpty ? clubName : "\(clubName) — \(courseName)"
    }

    var subtitle: String {
        [location?.city, location?.state, location?.country].compactMap { $0 }.joined(separator: ", ")
    }
}

struct GolfCourseDetailResponse: Decodable {
    var course: GolfCourseDetail
}

struct GolfCourseDetail: Decodable {
    var id: Int
    var clubName: String
    var courseName: String
    var tees: GolfCourseTees

    private enum CodingKeys: String, CodingKey {
        case id, tees
        case clubName = "club_name"
        case courseName = "course_name"
    }
}

struct GolfCourseTees: Decodable {
    var male: [GolfCourseTee]?
    var female: [GolfCourseTee]?

    /// Any tee set with hole data, preferring the men's tees since that's
    /// the more common default; the user can still edit par/handicap by
    /// hand afterward if they picked the wrong set.
    var anyPlayable: GolfCourseTee? {
        (male ?? []).first(where: { !$0.holes.isEmpty }) ?? (female ?? []).first(where: { !$0.holes.isEmpty })
    }
}

struct GolfCourseTee: Decodable {
    var teeName: String
    var courseRating: Double?
    var slopeRating: Double?
    var holes: [GolfCourseHole]

    private enum CodingKeys: String, CodingKey {
        case holes
        case teeName = "tee_name"
        case courseRating = "course_rating"
        case slopeRating = "slope_rating"
    }
}

/// A hole's stroke index is called different things by different golf data
/// providers ("handicap", "hcp", "index", "stroke_index") — this tries each
/// in turn instead of assuming one, so a provider-specific naming quirk
/// doesn't break the whole import.
struct GolfCourseHole: Decodable {
    var number: Int?
    var par: Int
    var strokeIndex: Int

    private enum CodingKeys: String, CodingKey {
        case number, par, handicap, hcp, index
        case strokeIndex = "stroke_index"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        number = try container.decodeIfPresent(Int.self, forKey: .number)
        par = try container.decode(Int.self, forKey: .par)
        strokeIndex = try container.decodeIfPresent(Int.self, forKey: .handicap)
            ?? container.decodeIfPresent(Int.self, forKey: .hcp)
            ?? container.decodeIfPresent(Int.self, forKey: .index)
            ?? container.decodeIfPresent(Int.self, forKey: .strokeIndex)
            ?? 0
    }
}

extension GolfCourseDetail {
    /// Converts a fetched course into GolfBetCore's course model, using
    /// whichever tee set has usable hole data. Returns `nil` if none did.
    func toCourseInfo() -> CourseInfo? {
        guard let tee = tees.anyPlayable, !tee.holes.isEmpty else { return nil }
        let holes = tee.holes.enumerated().map { index, hole in
            HoleInfo(number: hole.number ?? (index + 1), par: hole.par, strokeIndex: hole.strokeIndex)
        }
        let name = courseName.isEmpty ? clubName : "\(clubName) — \(courseName)"
        return CourseInfo(name: name, holes: holes)
    }
}
