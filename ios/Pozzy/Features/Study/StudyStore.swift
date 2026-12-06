import Foundation
import Observation

/// Courses, deadlines and internship applications. Writes patch the rows the API answers with,
/// in the flat deadline list and in the course's own deadline list, instead of reloading.
@Observable
final class StudyStore {
    private(set) var courses: [StudyCourse] = []
    /// Every deadline the screen knows about, done ones included; `visibleDeadlines` filters.
    private(set) var deadlines: [StudyDeadline] = []
    private(set) var applications: [StudyApplication] = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var today = Day.today()
    var errorMessage: String?

    /// Mirrors the API's `include_done` and `include_closed`; changing either reloads.
    private(set) var showDoneDeadlines = false
    private(set) var showFinishedCourses = false

    @ObservationIgnored private let api: API

    init(api: API) { self.api = api }

    var visibleDeadlines: [StudyDeadline] {
        deadlines.filter { showDoneDeadlines || !$0.done }
    }

    var visibleCourses: [StudyCourse] {
        courses.filter { showFinishedCourses || $0.status.isOpen }
    }

    var openDeadlineCount: Int { deadlines.filter { !$0.done }.count }

    var isEmpty: Bool { courses.isEmpty && deadlines.isEmpty && applications.isEmpty }

    func applications(in status: StudyApplicationStatus) -> [StudyApplication] {
        applications.filter { $0.status == status }
    }

    func course(id: String) -> StudyCourse? { courses.first { $0.id == id } }

    func application(id: String) -> StudyApplication? { applications.first { $0.id == id } }

    /// A deadline from the flat list, or from its course when it is done and hidden.
    func deadline(id: String) -> StudyDeadline? {
        deadlines.first { $0.id == id } ?? courses.lazy.compactMap { $0.deadlines?.first { $0.id == id } }.first
    }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let courseList: [StudyCourse] = api.get("/api/study/courses", query: showFinishedCourses ? ["include_closed": "1"] : [:])
            async let deadlineList: [StudyDeadline] = api.get("/api/study/deadlines", query: showDoneDeadlines ? ["include_done": "1"] : [:])
            async let applicationList: [StudyApplication] = api.get("/api/study/applications")
            let (c, d, a) = try await (courseList, deadlineList, applicationList)
            courses = c
            deadlines = d
            applications = a
            today = Day.today()
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setShowDoneDeadlines(_ value: Bool) async {
        guard value != showDoneDeadlines else { return }
        showDoneDeadlines = value
        await load()
    }

    func setShowFinishedCourses(_ value: Bool) async {
        guard value != showFinishedCourses else { return }
        showFinishedCourses = value
        await load()
    }

    // MARK: - Courses

    @discardableResult
    func createCourse(_ body: StudyCourseBody) async throws -> StudyCourse {
        var course: StudyCourse = try await api.send(.post, "/api/study/courses", body: body)
        course.deadlines = []
        courses.append(course)
        sortCourses()
        return course
    }

    @discardableResult
    func updateCourse(id: String, _ body: StudyCourseBody) async throws -> StudyCourse {
        let course: StudyCourse = try await api.send(.patch, "/api/study/courses/\(id)", body: body)
        return apply(course)
    }

    @discardableResult
    func setCourseStatus(id: String, _ status: StudyCourseStatus) async throws -> StudyCourse {
        let course: StudyCourse = try await api.send(.patch, "/api/study/courses/\(id)", body: StudyCourseStatusBody(status: status))
        return apply(course)
    }

    /// The API deletes the course's deadlines and their open tasks with it.
    func deleteCourse(id: String) async throws {
        let _: Ignored = try await api.send(.delete, "/api/study/courses/\(id)")
        courses.removeAll { $0.id == id }
        deadlines.removeAll { $0.courseId == id }
    }

    // MARK: - Deadlines

    @discardableResult
    func createDeadline(_ body: StudyDeadlineBody) async throws -> StudyDeadline {
        let deadline: StudyDeadline = try await api.send(.post, "/api/study/deadlines", body: body)
        apply(deadline)
        return deadline
    }

    @discardableResult
    func updateDeadline(id: String, _ body: StudyDeadlineBody) async throws -> StudyDeadline {
        let deadline: StudyDeadline = try await api.send(.patch, "/api/study/deadlines/\(id)", body: body)
        apply(deadline)
        return deadline
    }

    /// Done completes the linked task on the server; not done reopens it.
    @discardableResult
    func setDeadlineDone(id: String, _ done: Bool) async throws -> StudyDeadline {
        let deadline: StudyDeadline = try await api.send(.patch, "/api/study/deadlines/\(id)", body: StudyDoneBody(done: done))
        apply(deadline)
        return deadline
    }

    /// The API deletes the linked task too, unless it is already done.
    func deleteDeadline(id: String) async throws {
        let _: Ignored = try await api.send(.delete, "/api/study/deadlines/\(id)")
        deadlines.removeAll { $0.id == id }
        for index in courses.indices {
            courses[index].deadlines?.removeAll { $0.id == id }
        }
    }

    func linkedTask(id: String) async throws -> StudyLinkedTask {
        try await api.get("/api/tasks/\(id)")
    }

    // MARK: - Applications

    @discardableResult
    func createApplication(_ body: StudyApplicationBody) async throws -> StudyApplication {
        let row: StudyApplication = try await api.send(.post, "/api/study/applications", body: body)
        applications.append(row)
        return row
    }

    @discardableResult
    func updateApplication(id: String, _ body: StudyApplicationBody) async throws -> StudyApplication {
        let row: StudyApplication = try await api.send(.patch, "/api/study/applications/\(id)", body: body)
        apply(row)
        return row
    }

    @discardableResult
    func setApplicationStatus(id: String, _ status: StudyApplicationStatus) async throws -> StudyApplication {
        let row: StudyApplication = try await api.send(.patch, "/api/study/applications/\(id)", body: StudyApplicationStatusBody(status: status))
        apply(row)
        return row
    }

    func deleteApplication(id: String) async throws {
        let _: Ignored = try await api.send(.delete, "/api/study/applications/\(id)")
        applications.removeAll { $0.id == id }
    }

    // MARK: - Private

    /// Keeps the course's deadline list (absent from this answer) and renames its deadlines.
    @discardableResult
    private func apply(_ course: StudyCourse) -> StudyCourse {
        let renamed: (StudyDeadline) -> StudyDeadline = { deadline in
            var copy = deadline
            copy.courseName = course.name
            copy.courseCode = course.code
            return copy
        }
        var merged = course
        if let index = courses.firstIndex(where: { $0.id == course.id }) {
            merged.deadlines = courses[index].deadlines?.map(renamed)
            courses[index] = merged
        } else {
            merged.deadlines = merged.deadlines ?? []
            courses.append(merged)
        }
        for index in deadlines.indices where deadlines[index].courseId == course.id {
            deadlines[index] = renamed(deadlines[index])
        }
        sortCourses()
        return merged
    }

    private func apply(_ deadline: StudyDeadline) {
        if let index = deadlines.firstIndex(where: { $0.id == deadline.id }) {
            deadlines[index] = deadline
        } else {
            deadlines.append(deadline)
        }
        deadlines.sort { $0.dueAt < $1.dueAt }
        for index in courses.indices {
            var list = courses[index].deadlines ?? []
            list.removeAll { $0.id == deadline.id }
            if courses[index].id == deadline.courseId {
                list.append(deadline)
                list.sort { $0.dueAt < $1.dueAt }
            }
            courses[index].deadlines = list
        }
    }

    private func apply(_ row: StudyApplication) {
        if let index = applications.firstIndex(where: { $0.id == row.id }) {
            applications[index] = row
        } else {
            applications.append(row)
        }
    }

    /// The API's order: period, then name.
    private func sortCourses() {
        courses.sort { ($0.period ?? "", $0.name) < ($1.period ?? "", $1.name) }
    }
}
