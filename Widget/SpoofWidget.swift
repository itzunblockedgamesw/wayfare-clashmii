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
        if let s = snapshot, s.simulating, s.updated.addingTimeInterval(900) > Date() {
            dates.append(s.updated.addingTimeInterval(900))
        }
        completion(Timeline(entries: dates.map { Entry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }
}

struct MapPicture: View {
    let name: String

    var body: some View {
        if let url = SpoofStore.folder?.appendingPathComponent(name),
           let image = UIImage(contentsOfFile: url.path) {
            Color.clear.overlay {
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
            }
            .clipped()
        } else {
            Color(white: 0.15)
        }
    }
}

struct StatusView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    private var label: String {
        guard let s = entry.snapshot, s.simulating else { return "Not spoofing" }
        if !s.working { return "Not working" }
        return entry.date.timeIntervalSince(s.updated) >= 900 ? "Not updating" : "Spoofing"
    }
    private var tint: Color { label == "Spoofing" ? .green : label == "Not spoofing" ? .gray : .red }
    private var place: String { entry.snapshot?.simulating == true ? entry.snapshot?.place ?? "" : "" }

    var body: some View {
        content.containerBackground(for: .widget) { Color(white: 0.07) }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: label == "Spoofing" ? "location.fill" : "location.slash")
        case .accessoryInline:
            Label(label, systemImage: "location.fill")
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label(label, systemImage: "location.fill").font(.caption.bold())
                Text(place).font(.caption2).lineLimit(2)
            }
        default:
            ZStack(alignment: .bottomLeading) {
                if entry.snapshot?.simulating == true { MapPicture(name: "map.jpg") }
                VStack(alignment: .leading, spacing: 2) {
                    Label(label, systemImage: "location.fill").font(.caption.bold()).foregroundStyle(tint)
                    if !place.isEmpty {
                        Text(place).font(.caption2).foregroundStyle(.white).lineLimit(3)
                    }
                }
                .padding(8)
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
            .description("Where you're spoofing, on Apple Maps.")
            .contentMarginsDisabled()
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct SpoofActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SpoofAttributes.self) { context in
            let ok = context.state.working && !context.isStale
            VStack(alignment: .leading, spacing: 4) {
                Label(ok ? "Spoofing" : "Spoofing not working", systemImage: ok ? "location.fill" : "location.slash")
                    .font(.caption.bold()).foregroundStyle(ok ? .green : .red)
                Text(context.state.place).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                MapPicture(name: "activity.jpg").frame(height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(10)
            .foregroundStyle(.white)
            .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            let ok = context.state.working && !context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack {
                        Text(ok ? "Spoofing" : "Spoofing not working").foregroundStyle(ok ? .green : .red)
                        Text(context.state.place).lineLimit(2)
                    }
                }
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
