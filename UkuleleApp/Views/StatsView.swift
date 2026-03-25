import SwiftUI

/// Displays a list of past practice sessions sorted by date (newest first).
struct StatsView: View {
    @EnvironmentObject var statsStore: StatsStore

    /// Sessions sorted with the most recent first.
    private var sortedSessions: [SessionRecord] {
        statsStore.sessions.sorted { $0.date > $1.date }
    }

    var body: some View {
        Group {
            if sortedSessions.isEmpty {
                emptyState
            } else {
                sessionList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: "chart.bar")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)

            Text("No practice sessions yet")
                .font(.title3)
                .foregroundStyle(.secondary)

            Text("Complete a practice session to see your history here.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)

            Spacer()
        }
    }

    // MARK: - Session List

    private var sessionList: some View {
        List {
            ForEach(sortedSessions) { session in
                sessionRow(session)
            }
        }
    }

    // MARK: - Session Row

    /// A single row showing date, fret range, attempts, and accuracy.
    private func sessionRow(_ session: SessionRecord) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.date, style: .date)
                    .font(.body)

                Text("Frets \(session.fretRangeMin)-\(session.fretRangeMax)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text("\(session.totalAttempts) attempts")
                    .font(.body)

                Text(String(format: "%.0f%% accuracy", session.accuracyPercentage))
                    .font(.caption)
                    .foregroundStyle(accuracyColor(session.accuracyPercentage))
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Helpers

    /// Returns a color based on the accuracy percentage.
    private func accuracyColor(_ percentage: Double) -> Color {
        switch percentage {
        case 80...:
            return .green
        case 50..<80:
            return .yellow
        default:
            return .red
        }
    }
}

#Preview {
    StatsView()
        .environmentObject(StatsStore())
        .preferredColorScheme(.dark)
}
