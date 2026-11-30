import SwiftUI

struct AnalyticsView: View {
    var data: Records
    var now: Date
    @State private var month = Date()
    @State private var selected = Date()
    @Environment(\.calendar) private var calendar

    private var archive: [Project] {
        data.projects.filter(\.archived).sorted {
            ($0.completed ?? .distantPast) > ($1.completed ?? .distantPast)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 14) {
                metric("Total logged", hours(data.entries.compactMap { $0.checkIn?.hours }.reduce(0, +)), Palette.yellow)
                metric("Archived projects", String(archive.count), Palette.lime)
            }
            HStack(alignment: .top, spacing: 12) {
                monthGrid
                selectedDay
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Completed projects").font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    archiveRow("Project", "Completed", "Logged time", header: true)
                    ForEach(archive) { project in
                        let date = project.completed?.formatted(.dateTime.month(.abbreviated).day()) ?? "—"
                        let logged = data.entries.filter { $0.projectID == project.id }.compactMap { $0.checkIn?.hours }
                        archiveRow(project.name, date, hours(logged.reduce(0, +)))
                    }
                }
                .frame(maxWidth: .infinity)
                .overlay(Rectangle().strokeBorder(Palette.ink, lineWidth: 1))
                if archive.isEmpty { Text("Archived tasks will appear here.").foregroundStyle(Palette.muted) }
            }.padding(12).panel()
        }
        .onAppear { month = now; selected = now }
    }

    private func metric(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).foregroundStyle(Palette.muted)
            Text(value).font(displayFont(28))
        }
        .padding(12).frame(width: 198, alignment: .leading).panel(color, depth: color == Palette.yellow)
    }

    private func archiveRow(_ title: String, _ date: String, _ duration: String, header: Bool = false) -> some View {
        GridRow {
            gridCell(title, width: nil, header: header)
            gridCell(date, width: 150, header: header)
            gridCell(duration, width: 116, header: header)
        }
    }

    private func gridCell(_ text: String, width: CGFloat?, header: Bool) -> some View {
        Text(text).font(.system(size: 14, weight: header ? .semibold : .regular))
            .padding(9).frame(width: width, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : width, minHeight: 35, alignment: .leading)
            .background(header ? Palette.violet : Palette.surface)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.ink).frame(height: 1) }
            .overlay(alignment: .leading) {
                if width != nil { Rectangle().fill(Palette.ink).frame(width: 1) }
            }
    }

    private var monthGrid: some View {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let slots = ((offset + count + 6) / 7) * 7
        let names = calendar.shortStandaloneWeekdaySymbols
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                monthButton(-1)
                monthButton(1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    Text(names[(calendar.firstWeekday - 1 + i) % 7]).font(.caption).foregroundStyle(Palette.muted)
                }
                ForEach(0..<slots, id: \.self) { slot in
                    let index = slot - offset
                    if (0..<count).contains(index), let date = calendar.date(byAdding: .day, value: index, to: start) {
                        dayCell(date)
                    } else { Color.clear.frame(height: 32) }
                }
            }
        }.padding(12).frame(width: 346).panel()
    }

    private func monthButton(_ delta: Int) -> some View {
        Button {
            if let next = calendar.date(byAdding: .month, value: delta, to: month) {
                month = next
                selected = calendar.dateInterval(of: .month, for: next)?.start ?? next
            }
        } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 25, height: 34).panel()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta < 0 ? "Previous month" : "Next month")
    }

    private func dayCell(_ date: Date) -> some View {
        let status = status(for: date)
        let active = calendar.isDate(date, inSameDayAs: selected)
        return Button { selected = date } label: {
            Text(String(calendar.component(.day, from: date)))
                .frame(maxWidth: .infinity).frame(height: 32)
                .background(status == true ? Palette.lime : status == false ? Palette.track : .clear,
                            in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(active ? Palette.ink : .clear, lineWidth: 2))
        }.buttonStyle(.plain)
            .accessibilityLabel(date.formatted(.dateTime.month(.wide).day()))
            .accessibilityValue(status.map { $0 ? "Goals met" : "Goals unmet" } ?? "")
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func entries(for date: Date) -> [DailyEntry] {
        data.entries.filter { $0.day == dayKey(date) }
    }

    private func status(for date: Date) -> Bool? {
        let items = entries(for: date).filter { $0.plan != nil }
        guard items.contains(where: { $0.checkIn != nil }) else { return nil }
        return items.allSatisfy(\.met)
    }

    private var selectedDay: some View {
        let items = entries(for: selected)
        return VStack(alignment: .leading, spacing: 8) {
            Text(selected.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).font(.headline)
            if let met = status(for: selected) { Text(met ? "Goals met" : "Goals unmet").fontWeight(.semibold) }
            let planned = items.compactMap { $0.plan?.hours }.reduce(0, +)
            let actual = items.compactMap { $0.checkIn?.hours }.reduce(0, +)
            if !items.isEmpty { Text("Planned \(hours(planned)) · Actual \(hours(actual))") }
            ForEach(items, id: \.projectID) { item in
                if let project = data.projects.first(where: { $0.id == item.projectID }) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(project.name).fontWeight(.semibold)
                        if let plan = item.plan { Text("Target: " + targetLabel(plan, for: project)) }
                        if let log = item.checkIn { Text("Check-in: \(log.progress)%") }
                    }
                }
            }
            Text("Calendar key").fontWeight(.semibold)
            swatch(Palette.lime, "Goals met")
            swatch(Palette.track, "Goals unmet")
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func swatch(_ color: Color, _ title: String) -> some View {
        HStack {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 13, height: 13)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Palette.ink))
            Text(title)
        }
    }
}
