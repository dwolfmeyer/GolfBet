import Foundation

enum GolfCourseAPIError: LocalizedError {
    case missingAPIKey
    case requestFailed(Int)
    case noHoleData

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No golf course database key configured. See README for setup."
        case .requestFailed(let status):
            return "Course search failed (HTTP \(status))."
        case .noHoleData:
            return "That course doesn't have hole-by-hole data available."
        }
    }
}

/// Looks up real golf courses (and their real par + stroke index per hole)
/// from golfcourseapi.com, so a round doesn't need its scorecard entered by
/// hand. The API key is never hardcoded — it's injected at build time from
/// a git-ignored `Secrets.xcconfig` into Info.plist. See README for setup.
final class GolfCourseAPIService {
    private let baseURL = URL(string: "https://api.golfcourseapi.com/v1")!

    private var apiKey: String? {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "GolfCourseAPIKey") as? String,
              !key.isEmpty else { return nil }
        return key
    }

    private func data(path: String, query: [URLQueryItem] = []) async throws -> Data {
        guard let apiKey else { throw GolfCourseAPIError.missingAPIKey }
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }

        var request = URLRequest(url: components.url!)
        // golfcourseapi.com uses a plain "Key" auth scheme, not Bearer.
        request.setValue("Key \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw GolfCourseAPIError.requestFailed(status)
        }
        return data
    }

    func search(query: String) async throws -> [GolfCourseSummary] {
        let data = try await data(path: "search", query: [URLQueryItem(name: "search_query", value: query)])
        return try JSONDecoder().decode(GolfCourseSearchResponse.self, from: data).courses
    }

    func courseDetail(id: Int) async throws -> GolfCourseDetail {
        let data = try await data(path: "courses/\(id)")
        return try JSONDecoder().decode(GolfCourseDetailResponse.self, from: data).course
    }
}
