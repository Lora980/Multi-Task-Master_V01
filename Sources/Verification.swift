import Foundation

@MainActor
func verifyWorkflow() throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let file = directory.appending(path: "tasks.json")
    defer { try? FileManager.default.removeItem(at: directory) }
    let library = Library(file: file)
    let now = Date()
    let day = dayKey(now)
    var project = Project()
    project.name = "Test task"
    project.progress = 40
    let milestone = Milestone(name: "Draft")
    project.milestones = [milestone]
    try verify(library.save { records in
        records.projects.append(project)
        records.updateEntry(project.id, on: day) { $0.plan = Plan(hours: 2, outcome: .percentage(60)) }
    }, "Create task and plan")
    var unplanned = Project()
    unplanned.name = "Unplanned task"
    let planningCards = DailyDraft.planning([project, unplanned], in: library.data, on: day)
    try verify(planningCards.map(\.id) == [project.id, unplanned.id], "Show both planned and unplanned task cards")
    try verify(planningCards.filter(\.hasPlanInput).map(\.id) == [project.id], "Skip untouched planning cards")
    var blankCard = planningCards[1]
    blankCard.percent = "60"
    try verify(blankCard.hasPlanInput, "Validate partially entered plans")
    try verify(projectedTarget(library.data.entry(project.id, on: day)) == 60, "Show planned extension")
    try verify(library.save {
        $0.checkIn(CheckIn(hours: 1, progress: 50, milestones: []), projectID: project.id, on: day, now: now)
    }, "Save partial check-in")
    try verify(library.data.entry(project.id, on: day)?.met == false, "Below target stays unmet")
    try verify(library.save {
        $0.checkIn(CheckIn(hours: 1.5, progress: 60, milestones: [milestone.id]), projectID: project.id, on: day, now: now)
    }, "Revise check-in")
    let persisted = Library(file: file)
    try verify(persisted.data.projects.first?.progress == 60, "Reload saved progress")
    try verify(persisted.data.entries.count == 1, "One entry per task and date")
    try verify(persisted.data.entries.first?.checkIn?.hours == 1.5, "Count revised hours once")
    try verify(persisted.data.entries.first?.met == true, "Fewer hours can still meet the outcome")
    try verify(projectedTarget(persisted.data.entries.first) == nil, "Hide planned extension after check-in")
    try verify(persisted.data.entries.first?.plan?.hours == 2, "Keep original plan in history")
    try verify(persisted.data.projects.first?.milestones.first?.done == true, "Persist milestone completion")
    let yesterday = dayKey(now.addingTimeInterval(-86400))
    try verify(library.save {
        $0.checkIn(CheckIn(hours: 0.5, progress: 60, milestones: [milestone.id]),
                   projectID: project.id, on: yesterday, now: now)
    }, "Log an unplanned task")
    try verify(library.data.entry(project.id, on: yesterday)?.plan == nil, "Keep unplanned work distinct")
    let milestoneEntry = DailyEntry(projectID: project.id, day: day,
                                   plan: Plan(hours: 3, outcome: .milestone(milestone.id)),
                                   checkIn: CheckIn(hours: 1, progress: 60, milestones: [milestone.id]))
    try verify(milestoneEntry.met, "Evaluate a milestone goal")
    try verify(library.save {
        $0.checkIn(CheckIn(hours: 2, progress: 100, milestones: [milestone.id]), projectID: project.id, on: day, now: now)
        $0.projects[0].archived = true
    }, "Complete and archive")
    try verify(Library(file: file).data.projects.first?.completed != nil, "Archive retains completion date")
    try verify(library.save { $0.delete(project.id) }, "Delete task")
    try verify(Library(file: file).data.entries.isEmpty, "Delete associated plan and log")
    print("Verified planning, check-in, totals, persistence, milestones, archive, and deletion.")
}

private func verify(_ condition: Bool, _ description: String) throws {
    if !condition { throw NSError(domain: "MultiTaskMaster.Verification", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: description]) }
}
