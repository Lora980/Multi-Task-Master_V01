import SwiftUI

struct ProjectEditor: View {
    @State var project: Project
    var editing: Bool
    var onSave: (Project) -> Void
    var onCancel: () -> Void
    @State private var estimate = ""
    @State private var milestone = ""
    @State private var errors: [String: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Field(title: "Task name", error: errors["name"]) {
                TextField("e.g. Product requirements", text: $project.name, prompt: Text("e.g. Product requirements").foregroundStyle(Palette.muted)).inputStyle()
            }
            Field(title: "Description") {
                TextField("What needs to be done?", text: $project.details, prompt: Text("What needs to be done?").foregroundStyle(Palette.muted), axis: .vertical)
                    .lineLimit(1...4).inputStyle()
            }
            HStack(alignment: .top, spacing: 12) {
                Field(title: "Start date") {
                    DatePicker("Start date", selection: $project.start, displayedComponents: .date)
                        .labelsHidden().inputStyle()
                }
                Field(title: "Planned deadline", error: errors["date"]) {
                    DatePicker("Planned deadline", selection: $project.deadline, displayedComponents: .date)
                        .labelsHidden().inputStyle()
                }
            }
            Field(title: "Estimated effort", error: errors["hours"]) {
                TextField("Hours to complete", text: $estimate, prompt: Text("Hours to complete").foregroundStyle(Palette.muted)).inputStyle()
            }
            Field(title: "Milestones") {
                HStack(spacing: 12) {
                    TextField("e.g. Draft", text: $milestone, prompt: Text("e.g. Draft").foregroundStyle(Palette.muted)).inputStyle().onSubmit(addMilestone)
                    Button("+ Add", action: addMilestone).buttonStyle(PopButton())
                }
                ForEach(Array(project.milestones.enumerated()), id: \.element.id) { index, item in
                    HStack {
                        Text(item.name)
                        Spacer()
                        Button("Move up", systemImage: "chevron.up") { move(index, by: -1) }
                            .labelStyle(.iconOnly).disabled(index == 0)
                        Button("Move down", systemImage: "chevron.down") { move(index, by: 1) }
                            .labelStyle(.iconOnly).disabled(index == project.milestones.count - 1)
                        Button("Remove milestone", systemImage: "xmark") { project.milestones.remove(at: index) }
                            .labelStyle(.iconOnly)
                    }.padding(7).panel()
                }
            }
            HStack(alignment: .top, spacing: 40) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Task color").fontWeight(.semibold)
                    HStack {
                        ForEach(Palette.swatches.indices, id: \.self) { index in
                            Button {
                                project.color = index
                            } label: {
                                RoundedRectangle(cornerRadius: 3).fill(Palette.swatches[index])
                                    .overlay {
                                        if project.color == index {
                                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                                        }
                                    }
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(["Yellow", "Lime", "Violet", "Orange"][index])
                            .accessibilityAddTraits(project.color == index ? .isSelected : [])
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Urgency").fontWeight(.semibold)
                    HStack {
                        ForEach(Urgency.allCases, id: \.self) { item in
                            Button(item.rawValue.capitalized) { project.urgency = item }
                                .buttonStyle(PopButton(primary: project.urgency == item))
                                .accessibilityAddTraits(project.urgency == item ? .isSelected : [])
                        }
                    }
                }
            }
            HStack(spacing: 12) {
                Button("Cancel", action: onCancel).buttonStyle(PopButton()).keyboardShortcut(.cancelAction)
                Button(editing ? "Save task" : "Create task", action: submit)
                    .buttonStyle(PopButton(primary: true))
            }
        }
        .textFieldStyle(.plain)
        .onAppear {
            if editing { estimate = project.estimate.formatted(.number.precision(.fractionLength(0...2))) }
        }
    }

    private func addMilestone() {
        let name = milestone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        project.milestones.append(Milestone(name: name))
        milestone = ""
    }

    private func move(_ index: Int, by offset: Int) {
        project.milestones.swapAt(index, index + offset)
    }

    private func submit() {
        let name = project.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = parseHours(estimate)
        errors = [:]
        if name.isEmpty { errors["name"] = "Enter a task name." }
        if dayKey(project.deadline) < dayKey(project.start) { errors["date"] = "Choose the start date or a later date." }
        if (value ?? 0) <= 0 { errors["hours"] = "Enter a number greater than zero." }
        guard errors.isEmpty, let value else { return }
        addMilestone()
        project.name = name
        project.estimate = value
        onSave(project)
    }
}
