import SwiftUI
import GolfBetCore

/// Search golfcourseapi.com's course database and import a real course's
/// name, holes, par, and stroke index — instead of typing a scorecard in
/// by hand.
struct CourseSearchSheet: View {
    @Binding var courseName: String
    @Binding var holes: [HoleInfo]
    @Binding var holeCount: Int
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results: [GolfCourseSummary] = []
    @State private var isSearching = false
    @State private var importingCourseID: Int?
    @State private var errorMessage: String?

    private let service = GolfCourseAPIService()

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red).font(.footnote)
                }
                if results.isEmpty, !isSearching, !query.isEmpty {
                    Text("No matches yet — try searching.").foregroundStyle(.secondary)
                }
                ForEach(results) { course in
                    Button {
                        Task { await importCourse(course) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(course.displayName).foregroundStyle(.primary)
                                if !course.subtitle.isEmpty {
                                    Text(course.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if importingCourseID == course.id {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(importingCourseID != nil)
                }
            }
            .searchable(text: $query, prompt: "Search by course or club name")
            .onSubmit(of: .search) { Task { await search() } }
            .navigationTitle("Find a Real Course")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        do {
            results = try await service.search(query: trimmed)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importCourse(_ summary: GolfCourseSummary) async {
        importingCourseID = summary.id
        errorMessage = nil
        defer { importingCourseID = nil }
        do {
            let detail = try await service.courseDetail(id: summary.id)
            guard let course = detail.toCourseInfo() else {
                errorMessage = GolfCourseAPIError.noHoleData.localizedDescription
                return
            }
            courseName = course.name
            holes = course.holes
            holeCount = course.holes.count
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
