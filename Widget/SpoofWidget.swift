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
        if entry.date.timeIntervalSince(s.updated) >= 900 { return "Not updating" }
        return s.trip ?? "Spoofing"
    }
    private var tint: Color {
        if label == "Not spoofing" { return .gray }
        return label == "Not working" || label == "Not updating" ? .red : .green
    }
    private var place: String { entry.snapshot?.simulating == true ? entry.snapshot?.place ?? "" : "" }
    private var arrival: Date? { tint == .green ? entry.snapshot?.arrival : nil }
    private var icon: String { entry.snapshot?.trip == "Driving" ? "car.fill" : "location.fill" }

    var body: some View {
        content.containerBackground(for: .widget) { Color(white: 0.07) }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: tint == .green ? icon : "location.slash")
        case .accessoryInline:
            Label(label, systemImage: icon)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label(label, systemImage: icon).font(.caption.bold())
                if let arrival { Text("Arrive \(arrival, style: .time)").font(.caption2) }
                Text(place).font(.caption2).lineLimit(1)
            }
        default:
            ZStack(alignment: .bottomLeading) {
                if entry.snapshot?.simulating == true { MapPicture(name: "map.jpg") }
                VStack(alignment: .leading, spacing: 2) {
                    Label(label, systemImage: icon).font(.caption.bold()).foregroundStyle(tint)
                    if let arrival {
                        Text("Arrive \(arrival, style: .time)").font(.caption.bold()).foregroundStyle(.white)
                    }
                    if !place.isEmpty {
                        Text(place).font(.caption2).foregroundStyle(.white).lineLimit(2)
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
            let title = ok ? context.state.trip ?? "Spoofing" : "Spoofing not working"
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(title, systemImage: context.state.trip == "Driving" ? "car.fill" : "location.fill")
                        .foregroundStyle(ok ? .green : .red)
                    Spacer()
                    if ok, let arrival = context.state.arrival {
                        Text("ETA \(arrival, style: .time)")
                    }
                }
                .font(.caption.bold())
                Text(context.state.place).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                MapPicture(name: "activity.jpg").frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(10)
            .foregroundStyle(.white)
            .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            let ok = context.state.working && !context.isStale
            let title = ok ? context.state.trip ?? "Spoofing" : "Spoofing not working"
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack {
                        Text(title).foregroundStyle(ok ? .green : .red)
                        if ok, let arrival = context.state.arrival { Text("ETA \(arrival, style: .time)") }
                        Text(context.state.place).lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.trip == "Driving" ? "car.fill" : "location.fill")
            } compactTrailing: {
                if ok, let arrival = context.state.arrival {
                    Text(arrival, style: .time).font(.caption2)
                } else {
                    Text(ok ? "On" : "Off").foregroundStyle(ok ? .green : .red)
                }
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
