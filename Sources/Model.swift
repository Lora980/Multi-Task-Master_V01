import Foundation
import Observation

enum Urgency: String, Codable, CaseIterable { case leisure, normal, critical }

struct Milestone: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var done = false
}

struct Project: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var details = ""
    var start = Date()
    var deadline = Date()
    var estimate = 0.0
    var urgency = Urgency.normal
    var color = 1
    var progress = 0
    var milestones: [Milestone] = []
    var completed: Date?
    var archived = false
}

enum Outcome: Codable, Equatable {
    case percentage(Int)
    case milestone(UUID)
}

struct Plan: Codable, Equatable {
    var hours: Double
    var outcome: Outcome
}

struct CheckIn: Codable, Equatable {
    var hours: Double
    var progress: Int
    var milestones: Set<UUID>
}

struct DailyEntry: Codable, Equatable {
    var projectID: UUID
    var day: String
    var plan: Plan?
    var checkIn: CheckIn?

    var met: Bool {
        guard let outcome = plan?.outcome, let checkIn else { return false }
        switch outcome {
        case .percentage(let target): return checkIn.progress >= target
        case .milestone(let id): return checkIn.milestones.contains(id)
        }
    }
}

struct Records: Codable {
    var projects: [Project] = []
    var entries: [DailyEntry] = []

    func entry(_ id: UUID, on day: String) -> DailyEntry? {
        entries.first { $0.projectID == id && $0.day == day }
    }

    mutating func updateEntry(_ id: UUID, on day: String, _ edit: (inout DailyEntry) -> Void) {
        var entry = entry(id, on: day) ?? DailyEntry(projectID: id, day: day)
        edit(&entry)
        entries.removeAll { $0.projectID == id && $0.day == day }
        if entry.plan != nil || entry.checkIn != nil { entries.append(entry) }
    }

    mutating func checkIn(_ input: CheckIn, projectID: UUID, on day: String, now: Date) {
        guard let i = projects.firstIndex(where: { $0.id == projectID && !$0.archived }) else { return }
        updateEntry(projectID, on: day) { $0.checkIn = input }
        projects[i].progress = input.progress
        for j in projects[i].milestones.indices {
            projects[i].milestones[j].done = input.milestones.contains(projects[i].milestones[j].id)
        }
        projects[i].completed = input.progress == 100 ? projects[i].completed ?? now : nil
    }

    mutating func delete(_ id: UUID) {
        projects.removeAll { $0.id == id }
        entries.removeAll { $0.projectID == id }
    }
}

func dayKey(_ date: Date, timeZone: TimeZone = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

func hours(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...2))) + " h"
}

func parseHours(_ input: String) -> Double? {
    let value = try? Double(input.trimmingCharacters(in: .whitespacesAndNewlines), format: .number)
    return value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
}

@MainActor @Observable
final class Library {
    private(set) var data = Records()
    var error: String?
    private let file: URL
    private var readFailed = false

    init(file: URL = URL.applicationSupportDirectory
        .appending(path: "MultiTaskMaster/tasks.json"), example: Bool = false) {
        self.file = file
        if example {
            data = .example
        } else if FileManager.default.fileExists(atPath: file.path) {
            do { data = try JSONDecoder().decode(Records.self, from: Data(contentsOf: file)) }
            catch {
                readFailed = true
                self.error = "Your saved tasks could not be read. The original file was preserved."
            }
        }
    }

    @discardableResult
    func save(_ mutation: (inout Records) -> Void) -> Bool {
        guard !readFailed else {
            error = "Changes could not be saved because your existing records could not be read."
            return false
        }
        var next = data
        mutation(&next)
        do {
            let bytes = try JSONEncoder().encode(next)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: file, options: .atomic)
            data = next
            return true
        } catch {
            self.error = "Your changes could not be saved. Please try again."
            return false
        }
    }
}

extension Records {
    static var example: Self {
        let today = Date()
        var first = Project()
        first.name = "Product requirements"
        first.details = "Draft and review the product requirements before handoff."
        first.estimate = 12
        first.progress = 40
        first.deadline = today.addingTimeInterval(86400 * 8)
        first.milestones = [Milestone(name: "Outline", done: true), Milestone(name: "Draft"), Milestone(name: "Review")]
        var second = Project()
        second.name = "Portfolio update"
        second.estimate = 8
        second.progress = 40
        second.deadline = today.addingTimeInterval(86400 * 12)
        var third = Project()
        third.name = "Archive review"
        third.estimate = 5
        third.progress = 40
        var archive = Project()
        archive.name = "Research notes"
        archive.progress = 100
        archive.estimate = 8
        archive.archived = true
        archive.completed = today.addingTimeInterval(-86400 * 5)
        return Records(projects: [first, second, third, archive], entries: [
            DailyEntry(projectID: first.id, day: dayKey(today), plan: Plan(hours: 2, outcome: .percentage(60))),
            DailyEntry(projectID: second.id, day: dayKey(today), plan: Plan(hours: 1, outcome: .percentage(60))),
            DailyEntry(projectID: archive.id, day: dayKey(archive.completed ?? today),
                       checkIn: CheckIn(hours: 8, progress: 100, milestones: []))
        ])
    }
}

func targetLabel(_ plan: Plan, for project: Project) -> String {
    switch plan.outcome {
    case .percentage(let target): return "\(target)%"
    case .milestone(let id):
        return project.milestones.first(where: { $0.id == id })?.name ?? "Removed milestone"
    }
}

func projectedTarget(_ entry: DailyEntry?) -> Int? {
    guard entry?.checkIn == nil, case .percentage(let target) = entry?.plan?.outcome else { return nil }
    return target
}
