import DeparturesCore
import SwiftUI
import WidgetKit

struct WidgetContent: View {
    enum Content {
        case chooseStop, openApp
        case moment(WidgetMoment)
    }

    let content: Content
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch content {
        case .chooseStop:
            WidgetMessage(text: "Choose a stop", family: family)
        case .moment(let moment) where !moment.next.isEmpty:
            switch family {
            case .accessoryCircular: CircularDeparture(departure: moment.next[0])
            case .accessoryInline: Text("\(moment.next[0].line) \(DepartureText.clock(moment.next[0].expected))")
            default: RectangularDepartures(moment: moment)
            }
        case .openApp, .moment:
            WidgetMessage(text: "Open app", family: family)
        }
    }
}

struct WidgetMessage: View {
    let text: String
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "bus.fill")
            }
            .accessibilityLabel(text)
        case .accessoryInline:
            Label(text, systemImage: "bus.fill")
        default:
            Label(text, systemImage: "bus.fill").frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct CircularDeparture: View {
    let departure: Departure

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(departure.line).font(.headline).widgetAccentable()
                Text(DepartureText.clock(departure.expected)).font(.caption2).monospacedDigit()
            }
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(4)
        }
        .accessibilityElement(children: .combine)
    }
}

struct RectangularDepartures: View {
    let moment: WidgetMoment

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(moment.next.prefix(moment.updatedText == nil ? 3 : 2)) { departure in
                HStack(spacing: 4) {
                    Text(departure.line).fontWeight(.bold).widgetAccentable()
                    Text(departure.headsign).foregroundStyle(.secondary)
                    Spacer(minLength: 2)
                    Text(DepartureText.clock(departure.expected)).monospacedDigit().layoutPriority(1)
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
            if let updatedText = moment.updatedText {
                Text(updatedText).foregroundStyle(.secondary)
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
