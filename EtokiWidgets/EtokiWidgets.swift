import SwiftUI
import WidgetKit

struct PlaceholderEntry: TimelineEntry {
    let date: Date
}

struct PlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlaceholderEntry {
        PlaceholderEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (PlaceholderEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlaceholderEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

@main
struct EtokiWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EtokiPlaceholder", provider: PlaceholderProvider()) { _ in
            VStack(alignment: .leading, spacing: 8) {
                Text("Continue Reading")
                    .font(.inkDisplay(20))
                    .foregroundStyle(Ink.primary)
                Text("Nothing in progress — open a saved title to see it here")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(Ink.background, for: .widget)
        }
        .configurationDisplayName("Etoki")
        .description("Continue reading your saved titles.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview("Small", as: .systemSmall) {
    EtokiWidgets()
} timeline: {
    PlaceholderEntry(date: Date())
}

#Preview("Medium", as: .systemMedium) {
    EtokiWidgets()
} timeline: {
    PlaceholderEntry(date: Date())
}
