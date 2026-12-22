import SwiftUI
import WidgetKit

@main
struct EtokiWidgets: WidgetBundle {
    var body: some Widget {
        ContinueReadingWidget()
        NewChaptersWidget()
    }
}

struct ContinueReadingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EtokiContinueReading", provider: SnapshotProvider()) { entry in
            SnapshotWidgetView(entry: entry, kind: .reading)
        }
        .configurationDisplayName(WidgetKind.reading.title)
        .description(WidgetKind.reading.description)
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NewChaptersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EtokiNewChapters", provider: SnapshotProvider()) { entry in
            SnapshotWidgetView(entry: entry, kind: .updates)
        }
        .configurationDisplayName(WidgetKind.updates.title)
        .description(WidgetKind.updates.description)
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
