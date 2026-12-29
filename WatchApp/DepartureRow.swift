import DeparturesCore
import SwiftUI

struct DepartureRow: View {
    let row: BoardRow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.line).font(.headline)
                Text(row.headsign).font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            .strikethrough(row.isCancelled)
            // Falls back to two lines when large text doesn't fit on one.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    time
                    Spacer()
                    details
                }
                VStack(alignment: .leading) {
                    time
                    details
                }
            }
        }
        .foregroundStyle(row.isCancelled ? .secondary : .primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }

    private var time: some View {
        Text(row.timeText)
            .font(.title3.weight(.semibold))
            .monospacedDigit()
            .strikethrough(row.isCancelled)
    }

    private var details: some View {
        HStack(spacing: 6) {
            if row.showsLive { Text("live").foregroundStyle(.green) }
            if row.isCancelled { Text("Cancelled").foregroundStyle(.red) }
            if let platform = row.platformCode { Text(platform).foregroundStyle(.secondary) }
        }
        .font(.footnote)
    }
}
