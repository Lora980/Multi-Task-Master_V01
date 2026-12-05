import SwiftUI

enum DailyMode: String, Identifiable {
    case plan, checkIn
    var id: Self { self }
    var title: String { self == .plan ? "Let’s plan today" : "Now let’s check in" }
}

struct DailyDraft: Identifiable {
    var project: Project
    var id: UUID { project.id }
    var original: DailyEntry?
    var hourText: String
    var percent: String
    var targetMilestone: UUID?
    var milestones: Set<UUID>

    var hasPlanInput: Bool {
        targetMilestone != nil || [hourText, percent].contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    static func planning(_ projects: [Project], in data: Records, on day: String) -> [Self] {
        projects.compactMap { project in
            let entry = data.entry(project.id, on: day)
            guard !project.archived, project.progress < 100 || entry?.plan != nil else { return nil }
            return Self(project: project, entry: entry, mode: .plan)
        }
    }

    init(project: Project, entry: DailyEntry?, mode: DailyMode) {
        self.project = project
        original = entry
        let recorded = mode == .plan ? entry?.plan?.hours : entry?.checkIn?.hours
        hourText = recorded?.formatted(.number.precision(.fractionLength(0...2))) ?? ""
        percent = mode == .checkIn ? String(entry?.checkIn?.progress ?? project.progress) : ""
        if mode == .plan, let outcome = entry?.plan?.outcome {
            switch outcome {
            case .percentage(let target): percent = String(target)
            case .milestone(let target): targetMilestone = target
            }
        }
        milestones = entry?.checkIn?.milestones ?? Set(project.milestones.filter(\.done).map(\.id))
    }
}

struct DailyEditor: View {
    var mode: DailyMode
    var projects: [Project]
    var data: Records
    var day: String
    var panelMotion: Namespace.ID
    var onSave: ([DailyDraft]) -> Void
    var onCancel: () -> Void
    @State private var drafts: [DailyDraft] = []
    @State private var issues: [UUID: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Today’s Plan").font(.headline)
                    Spacer()
                    Text(hours(plannedHours) + " planned").fontWeight(.semibold)
                }
                if drafts.isEmpty {
                    Text(mode == .plan ? "No tasks available to plan today." : "Choose a task to log work.")
                        .foregroundStyle(Palette.muted)
                }
                ForEach($drafts) { $draft in
                    entryCard($draft)
                }
                if mode == .checkIn && !remaining.isEmpty {
                    Menu("+ Log work on an unplanned task") {
                        ForEach(remaining) { project in
                            Button(project.name) {
                                drafts.append(DailyDraft(project: project, entry: data.entry(project.id, on: day), mode: mode))
                            }
                        }
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading).panel()
                }
            }.padding(14).panel(Palette.violet)
                .matchedGeometryEffect(id: "today-plan", in: panelMotion)

            if !drafts.isEmpty {
                Text(mode == .plan ? "Save your hours and target outcomes for today."
                    : "Saving updates actual progress and clears the gray extension for tasks you check in.")
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel", action: onCancel).buttonStyle(PopButton()).keyboardShortcut(.cancelAction)
                Button(mode == .plan ? "Save plan" : "Save check-in", action: submit)
                    .buttonStyle(PopButton(primary: true))
                    .disabled(mode == .plan ? !drafts.contains { $0.hasPlanInput || $0.original?.plan != nil } : drafts.isEmpty)
            }
        }
        .textFieldStyle(.plain)
        .onAppear {
            if mode == .plan {
                drafts = DailyDraft.planning(projects, in: data, on: day)
                return
            }
            drafts = projects.compactMap { project in
                guard let item = data.entry(project.id, on: day),
                      item.plan != nil || item.checkIn != nil
                else { return nil }
                return DailyDraft(project: project, entry: item, mode: mode)
            }
        }
    }

    private var plannedHours: Double {
        if mode == .plan { return drafts.compactMap { parseHours($0.hourText) }.reduce(0, +) }
        return drafts.compactMap { $0.original?.plan?.hours }.reduce(0, +)
    }

    private var remaining: [Project] {
        projects.filter { project in !drafts.contains { $0.id == project.id } }
    }

    private func entryCard(_ draft: Binding<DailyDraft>) -> some View {
        let value = draft.wrappedValue
        let project = value.project
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(project.name).font(.system(size: 17, weight: .semibold))
                Spacer()
                Text("\(project.progress)% saved").fontWeight(.semibold)
                if mode == .plan && value.hasPlanInput {
                    Button("Clear plan", systemImage: "xmark") {
                        draft.wrappedValue.hourText = ""
                        draft.wrappedValue.percent = ""
                        draft.wrappedValue.targetMilestone = nil
                        issues[project.id] = nil
                    }
                    .labelStyle(.iconOnly)
                    .help("Clear planned hours and target")
                }
            }
            Track(actual: project.progress,
                  target: mode == .plan && value.targetMilestone == nil
                    ? Int(value.percent).flatMap { (0...100).contains($0) ? $0 : nil }
                    : projectedTarget(mode == .checkIn ? value.original : nil),
                  color: taskColor(project))
            if mode == .checkIn, let plan = value.original?.plan {
                Text("Planned today: \(hours(plan.hours)) · Target: \(targetLabel(plan, for: project))")
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            HStack(alignment: .top, spacing: 16) {
                Field(title: mode == .plan ? "Planned hours today" : "Actual hours today") {
                    TextField("Enter hours", text: draft.hourText, prompt: Text("Enter hours").foregroundStyle(Palette.muted)).inputStyle()
                }
                if value.targetMilestone == nil || mode == .checkIn {
                    Field(title: mode == .plan ? "Target completion (%)" : "Overall completion (%)") {
                        TextField("Enter percentage", text: draft.percent, prompt: Text("Enter percentage").foregroundStyle(Palette.muted)).inputStyle()
                    }
                }
            }.frame(maxWidth: 420)
            milestoneFields(draft)
            if let issue = issues[project.id] { Text(issue).font(.caption).foregroundStyle(.red) }
        }
        .padding(13).panel()
    }

    @ViewBuilder
    private func milestoneFields(_ draft: Binding<DailyDraft>) -> some View {
        let value = draft.wrappedValue
        if !value.project.milestones.isEmpty {
            if mode == .plan {
                Picker("Outcome", selection: draft.targetMilestone) {
                    Text("Completion percentage").tag(UUID?.none)
                    ForEach(value.project.milestones.filter { !$0.done || $0.id == value.targetMilestone }) {
                        Text($0.name).tag(Optional($0.id))
                    }
                }
            } else {
                Text("Milestone status").font(.caption.weight(.semibold))
                ForEach(value.project.milestones) { item in
                    Toggle(item.name, isOn: Binding(
                        get: { draft.wrappedValue.milestones.contains(item.id) },
                        set: { enabled in
                            if enabled { draft.wrappedValue.milestones.insert(item.id) }
                            else { draft.wrappedValue.milestones.remove(item.id) }
                        }
                    ))
                    .toggleStyle(.checkbox)
                }
            }
        }
    }

    private func submit() {
        issues = [:]
        let selected = mode == .plan ? drafts.filter(\.hasPlanInput) : drafts.filter { draft in
            !draft.hourText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || draft.original?.checkIn != nil
                || draft.percent != String(draft.project.progress)
                || draft.milestones != Set(draft.project.milestones.filter(\.done).map(\.id))
        }
        if mode == .checkIn && selected.isEmpty {
            if let first = drafts.first { issues[first.id] = "Enter actual hours for at least one task (0 is allowed)." }
            return
        }
        for draft in selected {
            guard let value = parseHours(draft.hourText), mode == .checkIn || value > 0 else {
                issues[draft.id] = mode == .plan ? "Enter planned hours greater than zero." : "Enter valid actual hours."
                continue
            }
            if mode == .plan && draft.targetMilestone != nil { continue }
            let percent = Int(draft.percent.trimmingCharacters(in: .whitespacesAndNewlines))
            let original = draft.original?.plan?.outcome
            let allowedExisting = percent.map { Outcome.percentage($0) == original } ?? false
            let lower = mode == .plan && !allowedExisting ? draft.project.progress + 1 : 0
            if let percent, (lower...max(lower, 100)).contains(percent), percent <= 100 { continue }
            issues[draft.id] = mode == .plan ? "Enter a target above saved progress and at most 100%."
                : "Enter a whole percentage from 0 to 100."
        }
        if issues.isEmpty { onSave(selected) }
    }
}

func taskColor(_ project: Project) -> Color {
    Palette.swatches.indices.contains(project.color) ? Palette.swatches[project.color] : Palette.lime
}
