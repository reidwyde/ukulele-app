import Foundation

/// Persists completed drill sessions to a JSON file on disk.
///
/// Data is stored at:
///   ~/Library/Application Support/UkuleleApp/sessions.json
@MainActor
class StatsStore: ObservableObject {

    // MARK: Published State

    @Published var sessions: [SessionRecord] = []

    // MARK: File Location

    private let fileURL: URL

    // MARK: - Init

    init() {
        // Build the path: Application Support / UkuleleApp / sessions.json
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
        let appDir = appSupport.appendingPathComponent("UkuleleApp")

        // Create the folder if it doesn't exist yet.
        try? FileManager.default.createDirectory(
            at: appDir,
            withIntermediateDirectories: true
        )

        fileURL = appDir.appendingPathComponent("sessions.json")

        // Load any previously saved sessions.
        loadSessions()
    }

    // MARK: - Public Methods

    /// Append a completed session and write to disk.
    func save(session: SessionRecord) {
        sessions.append(session)
        writeToDisk()
    }

    /// Reload every session from the JSON file.
    func loadSessions() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            sessions = []
            return
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            sessions = try decoder.decode([SessionRecord].self, from: data)
        } catch {
            print("StatsStore: failed to load sessions – \(error.localizedDescription)")
            sessions = []
        }
    }

    // MARK: - Private Helpers

    /// Write the full sessions array to disk as pretty-printed JSON.
    private func writeToDisk() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(sessions)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("StatsStore: failed to save sessions – \(error.localizedDescription)")
        }
    }
}
