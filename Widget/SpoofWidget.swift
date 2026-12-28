import ActivityKit
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: SpoofSnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date(), snapshot: SpoofStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let snapshot = SpoofStore.load()
        var dates = [Date()]
        if let s = snapshot, s.simulating, s.updated.addingTimeInterval(180) > Date() {
            dates.append(s.updated.addingTimeInterval(180))
        }
        completion(Timeline(entries: dates.map { Entry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }
}

struct StatusView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    private var label: String {
        guard let s = entry.snapshot, s.simulating else { return "Not spoofing" }
        if !s.working { return "Not working" }
        return entry.date.timeIntervalSince(s.updated) >= 180 ? "Not updating" : "Spoofing"
    }
    private var tint: Color { label == "Spoofing" ? .green : label == "Not spoofing" ? .gray : .red }

    var body: some View {
        content.containerBackground(for: .widget) { Color(white: 0.07) }
    }

    @ViewBuilder private var content: some View {
        let status = Label(label, systemImage: "location.fill").font(.caption.bold())
        switch family {
        case .accessoryCircular:
            Image(systemName: label == "Spoofing" ? "location.fill" : "location.slash")
        case .accessoryInline, .accessoryRectangular:
            status
        default:
            ZStack(alignment: .bottomLeading) {
                if entry.snapshot?.simulating == true, let url = SpoofStore.mapURL,
                   let image = UIImage(contentsOfFile: url.path) {
                    Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
                }
                status.foregroundStyle(tint).padding(8)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                    .padding(8)
            }
        }
    }
}

struct StatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpoofStatus", provider: Provider()) { StatusView(entry: $0) }
            .configurationDisplayName("wayfare status")
            .description("Whether spoofing is working, with a map.")
            .contentMarginsDisabled()
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct SpoofActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SpoofAttributes.self) { context in
            let ok = context.state.working && !context.isStale
            VStack(alignment: .leading, spacing: 4) {
                Label(ok ? "Spoofing" : "Spoofing not working", systemImage: ok ? "location.fill" : "location.slash")
                    .font(.headline).foregroundStyle(ok ? .green : .red)
                Text(context.state.place).font(.subheadline)
                Text(context.state.updated, style: .time).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .foregroundStyle(.white)
            .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            let ok = context.state.working && !context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { Text(ok ? "Spoofing \(context.state.place)" : "Spoofing not working") }
            } compactLeading: {
                Image(systemName: "location.fill")
            } compactTrailing: {
                Text(ok ? "On" : "Off").foregroundStyle(ok ? .green : .red)
            } minimal: {
                Image(systemName: ok ? "location.fill" : "location.slash")
            }
        }
    }
}

@main
struct SpoofWidgets: WidgetBundle {
    var body: some Widget {
        StatusWidget()
        SpoofActivity()
    }
}
