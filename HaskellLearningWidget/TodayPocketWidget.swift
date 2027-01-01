import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Today Pocket Widget (sealed thunk entry)

public struct TodayPocketEntry: TimelineEntry, Sendable {
    public let date: Date
    public let title: String
    public let subtitle: String
    public let codeLine: String
    public let cta: String
    public let deepLink: URL

    public init(
        date: Date = Date(),
        title: String = "今天的待算小包",
        subtitle: String = "还没拆开 · 轻点进入今日拆包",
        codeLine: String = "THUNK(1 + 2)",
        cta: String = "今天拆一个",
        deepLink: URL = URL(string: "haskelllearning://pocket")!
    ) {
        self.date = date
        self.title = title
        self.subtitle = subtitle
        self.codeLine = codeLine
        self.cta = cta
        self.deepLink = deepLink
    }
}

public struct TodayPocketProvider: TimelineProvider {
    public typealias Entry = TodayPocketEntry

    public init() {}

    public func placeholder(in context: Context) -> TodayPocketEntry {
        TodayPocketEntry()
    }

    public func getSnapshot(in context: Context, completion: @escaping (TodayPocketEntry) -> Void) {
        completion(TodayPocketEntry())
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<TodayPocketEntry>) -> Void) {
        let entry = TodayPocketEntry()
        let next = Calendar.current.date(byAdding: .hour, value: 6, to: Date()) ?? Date().addingTimeInterval(21_600)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

public struct TodayPocketWidget: Widget {
    public static let widgetKind = "TodayPocketWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.widgetKind, provider: TodayPocketProvider()) { entry in
            TodayPocketWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Color(red: 0.97, green: 0.96, blue: 0.94)
                }
        }
        .configurationDisplayName("今日待算小包")
        .description("直接显示今天还没拆的口袋，轻点进入拆包练习。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct TodayPocketWidgetView: View {
    let entry: TodayPocketEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(entry.title, systemImage: "shippingbox")
                .font(.headline.weight(.semibold))
                .foregroundStyle(Color(red: 0.18, green: 0.20, blue: 0.24))
                .lineLimit(1)

            Text(entry.codeLine)
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .foregroundStyle(Color(red: 0.55, green: 0.18, blue: 0.32))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(red: 0.86, green: 0.42, blue: 0.55).opacity(0.85), style: StrokeStyle(lineWidth: 1.2, dash: [5, 3]))
                )

            Text(entry.subtitle)
                .font(.caption)
                .foregroundStyle(Color(red: 0.35, green: 0.38, blue: 0.42))
                .lineLimit(2)

            Spacer(minLength: 0)

            Text(entry.cta)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color(red: 0.12, green: 0.45, blue: 0.38))
        }
        .padding(12)
        .widgetURL(entry.deepLink)
    }
}

// MARK: - iOS 18 Lock Screen / Control Center control

@available(iOS 18.0, *)
public struct TodayPocketControlWidget: ControlWidget {
    public static let kind = "com.michaelshu.haskelllearning.TodayPocketControl"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "haskelllearning://pocket")!)) {
                Label("今天拆一个", systemImage: "shippingbox.fill")
            }
        }
        .displayName("今天拆一个")
        .description("从锁屏一步进入今日拆包，不改学习章节。")
    }
}
