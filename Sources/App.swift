import AppKit
import SwiftUI

@main
struct MultiTaskMasterApp: App {
    @State private var library: Library

    init() {
        registerFonts()
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--self-test") {
            do { try verifyWorkflow(); exit(0) }
            catch { FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1) }
        }
        let demo = arguments.contains("--demo")
        let temporary = URL.temporaryDirectory.appending(path: "MultiTaskMaster-Demo-\(UUID())/tasks.json")
        _library = State(initialValue: demo ? Library(file: temporary, example: true) : Library())
    }

    var body: some Scene {
        Window("Multi Task Master", id: "main") {
            RootView(library: library)
                .frame(minWidth: 700, minHeight: 560)
                .preferredColorScheme(.light)
                .environment(\.colorScheme, .light)
        }
        .defaultSize(width: 740, height: 810)
    }
}

enum Screen: String {
    case home = "Home", add = "Add Task", analytics = "Analytics"

    var icon: String {
        switch self {
        case .home: "house"
        case .add: "plus"
        case .analytics: "chart.bar.xaxis"
        }
    }

    var asset: String {
        switch self {
        case .home: "imgHomeIcon"
        case .add: "imgAddTaskIcon"
        case .analytics: "imgAnalyticsIcon"
        }
    }
}

struct RootView: View {
    var library: Library
    @State private var screen = Screen.home
    @State private var mode: DailyMode?
    @State private var editing: Project?
    @State private var expanded = Set<UUID>()
    @State private var deleteCandidate: Project?
    @State private var workingDate = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var homeMotion

    private var active: [Project] { library.data.projects.filter { !$0.archived } }
    private var day: String { dayKey(workingDate) }

    var body: some View {
        TimelineView(.everyMinute) { clock in
            VStack(spacing: 14) {
                titleBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch screen {
                        case .home: home(clock.date)
                        case .add: editor
                        case .analytics:
                            Banner(title: "ANALYTICS", color: Palette.violet, art: .analytics)
                            AnalyticsView(data: library.data, now: clock.date)
                        }
                    }
                    .padding(.trailing, 5).padding(.bottom, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.top)
                dock.padding(.bottom, 5)
            }
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 12)
            .frame(maxWidth: 900, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Palette.ink)
        .background(Palette.surface)
        .alert("Delete task?", isPresented: Binding(
            get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } }
        ), presenting: deleteCandidate) { project in
            Button("Delete task", role: .destructive) { library.save { $0.delete(project.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { project in
            Text("Delete “\(project.name)” and its associated plans and time logs?")
        }
        .alert("Multi Task Master", isPresented: Binding(
            get: { library.error != nil }, set: { if !$0 { library.error = nil } }
        )) { Button("OK") { library.error = nil } } message: { Text(library.error ?? "") }
    }

    private var titleBar: some View {
        ZStack {
            Text("MULTI TASK MASTER").font(.system(size: 13, weight: .semibold))
            HStack {
                Spacer()
                Text(editing == nil ? screen.rawValue : "Edit Task")
                    .font(.system(size: 13, weight: .semibold))
            }
        }.padding(10).panel(Palette.violet)
    }

    private var editor: some View {
        Group {
            Banner(title: editing == nil ? "Ready for new challenges?" : "Edit task",
                   color: Palette.orange, art: .boxing)
            ProjectEditor(project: editing ?? Project(), editing: editing != nil, onSave: { project in
                if library.save({ data in
                    if let i = data.projects.firstIndex(where: { $0.id == project.id }) { data.projects[i] = project }
                    else { data.projects.append(project) }
                }) { navigate(.home) }
            }, onCancel: { navigate(.home) })
            .id(editing?.id)
        }
    }

    private func home(_ now: Date) -> some View {
        let localDay = dayKey(now)
        let todays = library.data.entries.filter { $0.day == localDay }
        let planned = todays.filter { $0.plan != nil }
        return VStack(alignment: .leading, spacing: 16) {
            Banner(title: mode?.title ?? greeting(now), date: mode == nil ? now : workingDate,
                   color: Palette.yellow, art: .coffee)
            if let mode {
                DailyEditor(mode: mode, projects: active, data: library.data, day: day,
                            panelMotion: homeMotion,
                            onSave: { saveDaily($0, mode: mode) }, onCancel: { animate { self.mode = nil } })
                    .id(mode)
                    .transition(.opacity)
            } else {
                HStack {
                    Text("Today’s Plan").font(.headline)
                    Spacer()
                    Button("Plan Today", systemImage: "clock") { begin(.plan, now: now) }
                        .buttonStyle(PopButton(primary: true))
                    Button("Check In", systemImage: "checkmark") { begin(.checkIn, now: now) }
                        .buttonStyle(PopButton())
                }
                VStack(alignment: .leading, spacing: 5) {
                    let forecast = planned.compactMap { $0.plan?.hours }.reduce(0, +)
                    let logged = todays.compactMap { $0.checkIn?.hours }.reduce(0, +)
                    Text("\(hours(forecast)) planned · \(hours(logged)) logged").fontWeight(.semibold)
                    Text("\(planned.filter(\.met).count) of \(planned.count) planned outcomes met")
                        .foregroundStyle(Palette.muted)
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).panel(Palette.violet)
                    .matchedGeometryEffect(id: "today-plan", in: homeMotion)
                Text("Active tasks").font(.headline)
                if active.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Add a task to start planning your day.").foregroundStyle(Palette.muted)
                        Button("Add task", systemImage: "plus") { navigate(.add) }.buttonStyle(PopButton(primary: true))
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).panel()
                }
                ForEach(active) { project in taskCard(project, today: localDay) }
            }
        }
    }

    private func taskCard(_ project: Project, today: String) -> some View {
        let isOpen = expanded.contains(project.id)
        let record = library.data.entry(project.id, on: today)
        return VStack(alignment: .leading, spacing: 11) {
            Button {
                animate {
                    if isOpen { expanded.remove(project.id) } else { expanded.insert(project.id) }
                }
            } label: {
                VStack(alignment: .leading, spacing: 11) {
                    HStack {
                        Text(project.name).font(.system(size: 18, weight: .semibold))
                        Spacer()
                        Text("\(project.progress)%").fontWeight(.semibold)
                        Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.caption)
                    }
                    Track(actual: project.progress, target: projectedTarget(record), color: taskColor(project))
                    HStack {
                        Text("Estimate  " + hours(project.estimate))
                        Text("Deadline  " + project.deadline.formatted(.dateTime.month(.abbreviated).day()))
                        if let record, let plan = record.plan {
                            Text(record.checkIn != nil ? (record.met ? "Goal met today" : "Goal unmet today")
                                 : "Today’s target  " + targetLabel(plan, for: project))
                            .foregroundStyle(Palette.muted)
                        }
                    }.font(.system(size: 14))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint(isOpen ? "Hide task details" : "Show task details")
            if isOpen {
                if !project.details.isEmpty { Text(project.details) }
                Text("Started \(project.start.formatted(date: .abbreviated, time: .omitted)) · \(project.urgency.rawValue.capitalized)")
                    .font(.caption).foregroundStyle(Palette.muted)
                if !project.milestones.isEmpty {
                    Text("Milestones").fontWeight(.semibold)
                    timeline(project)
                }
                HStack {
                    Button("Edit task") { editing = project; screen = .add }
                    Button("Delete task") { deleteCandidate = project }
                    if project.progress == 100 {
                        Button("Archive task") {
                            library.save { records in
                                if let i = records.projects.firstIndex(where: { $0.id == project.id }) {
                                    records.projects[i].archived = true
                                }
                            }
                        }
                    }
                }.buttonStyle(PopButton())
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).panel(depth: true)
            .padding(.trailing, 5).padding(.bottom, 5)
    }

    private func timeline(_ project: Project) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(project.milestones) { milestone in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 0) {
                            Circle().fill(milestone.done ? Palette.ink : Palette.surface)
                                .overlay(Circle().strokeBorder(Palette.ink)).frame(width: 12, height: 12)
                            if milestone.id != project.milestones.last?.id {
                                Path { path in path.move(to: CGPoint(x: 0, y: 1)); path.addLine(to: CGPoint(x: 106, y: 1)) }
                                    .stroke(Palette.muted, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .frame(width: 106, height: 2)
                            }
                        }
                        Button(milestone.name + (milestone.done ? " ✓" : "")) {
                            library.save { data in
                                guard let i = data.projects.firstIndex(where: { $0.id == project.id }),
                                      let j = data.projects[i].milestones.firstIndex(where: { $0.id == milestone.id }) else { return }
                                data.projects[i].milestones[j].done.toggle()
                            }
                        }.buttonStyle(.plain).font(.caption)
                            .lineLimit(2).frame(width: 112, alignment: .leading)
                            .accessibilityValue(milestone.done ? "Complete" : "Incomplete")
                    }
                }
            }.padding(.vertical, 2)
        }
    }

    private var dock: some View {
        HStack(spacing: 12) {
            dockButton(.add).panel(screen == .add ? Palette.yellow : Palette.lime, radius: 22, depth: true)
            HStack(spacing: 4) { dockButton(.home); dockButton(.analytics) }
                .padding(4).panel(radius: 26, depth: true)
        }.frame(maxWidth: .infinity)
    }

    private func dockButton(_ item: Screen) -> some View {
        Button { navigate(item) } label: {
            Group {
                if let glyph = asset(item.asset, extension: "svg") { glyph.resizable().frame(width: 22, height: 22) }
                else { Image(systemName: item.icon).font(.system(size: 20, weight: .semibold)) }
            }
            .frame(width: 44, height: 44)
            .background(screen == item && item != .add ? Palette.yellow : .clear, in: Circle())
            .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(item.rawValue)
            .accessibilityAddTraits(screen == item ? .isSelected : [])
            .help(item.rawValue)
    }

    private func navigate(_ item: Screen) {
        if screen == item && mode == nil && editing == nil { return }
        animate { screen = item; mode = nil; editing = nil }
    }

    private func begin(_ value: DailyMode, now: Date) {
        workingDate = now
        animate { mode = value }
    }

    private func animate(_ work: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28), work)
    }

    private func greeting(_ now: Date) -> String {
        switch Calendar.current.component(.hour, from: now) {
        case 0..<12: "GOOD MORNING"
        case 12..<18: "GOOD AFTERNOON"
        default: "GOOD EVENING"
        }
    }

    private func saveDaily(_ drafts: [DailyDraft], mode: DailyMode) {
        let now = Date()
        if library.save({ records in
            if mode == .plan {
                let visibleIDs = Set(active.map(\.id))
                let kept = Set(drafts.map(\.id))
                let removed = records.entries.filter { $0.day == day && visibleIDs.contains($0.projectID) && !kept.contains($0.projectID) }
                for entry in removed { records.updateEntry(entry.projectID, on: day) { $0.plan = nil } }
            }
            for draft in drafts {
                guard let value = parseHours(draft.hourText) else { continue }
                let percent = Int(draft.percent.trimmingCharacters(in: .whitespacesAndNewlines))
                if mode == .plan {
                    let outcome = draft.targetMilestone.map(Outcome.milestone) ?? percent.map(Outcome.percentage)
                    if let outcome {
                        records.updateEntry(draft.id, on: day) { $0.plan = Plan(hours: value, outcome: outcome) }
                    }
                } else if let percent {
                    records.checkIn(CheckIn(hours: value, progress: percent, milestones: draft.milestones),
                                    projectID: draft.id, on: day, now: now)
                }
            }
        }) { animate { self.mode = nil } }
    }
}
