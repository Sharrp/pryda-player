import Foundation
import OSLog
import SQLite3

private let SQLITE_TRANSIENT_PTR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum StatsStartReason: String, Sendable {
    case tapped
    case queue
    case autoplay
    case repeatTrack = "repeat"
    case resume
}

enum StatsEndReason: String, Sendable {
    case completed
    case next
    case previous
    case selectedOther
    case stopped
    case interruption
    case routeLoss = "route_loss"
    case appBackgrounded = "app_backgrounded"
    case error
}

struct PlayAttemptRecord: Sendable {
    var trackPath: String
    var trackDuration: Double
    var startedAt: Date
    var endedAt: Date
    var startPosition: Double
    var endPosition: Double
    var startReason: StatsStartReason
    var endReason: StatsEndReason
    var sourceContext: String?
    var audibleSeconds: Double
    var furthestPosition: Double
    var seekCount: Int
}

enum StatsPeriod: Hashable, Sendable, CaseIterable {
    case rollingDay
    case rollingWeek
    case rollingMonth
    case today
    case thisWeek
    case thisMonth
    case allTime

    static let allCases: [StatsPeriod] = [
        .today, .thisWeek, .thisMonth,
        .rollingDay, .rollingWeek, .rollingMonth,
        .allTime
    ]

    var label: String {
        switch self {
        case .rollingDay: return "Last 24h"
        case .rollingWeek: return "Last 7 days"
        case .rollingMonth: return "Last 30 days"
        case .today: return "Today"
        case .thisWeek: return "This Week"
        case .thisMonth: return "This Month"
        case .allTime: return "All Time"
        }
    }

    func windowStart(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        switch self {
        case .rollingDay: return now.addingTimeInterval(-86_400)
        case .rollingWeek: return now.addingTimeInterval(-7 * 86_400)
        case .rollingMonth: return now.addingTimeInterval(-30 * 86_400)
        case .today: return calendar.startOfDay(for: now)
        case .thisWeek: return calendar.dateInterval(of: .weekOfYear, for: now)?.start
        case .thisMonth: return calendar.dateInterval(of: .month, for: now)?.start
        case .allTime: return nil
        }
    }
}

struct StatsTotals: Sendable, Equatable {
    var audibleSeconds: Double
    var qualifiedPlays: Int
    var completedPlays: Int
    var uniqueTracks: Int
    var attemptCount: Int

    static let empty = StatsTotals(audibleSeconds: 0, qualifiedPlays: 0, completedPlays: 0, uniqueTracks: 0, attemptCount: 0)
}

struct TopTrackRow: Identifiable, Sendable, Equatable {
    var trackPath: String
    var qualifiedPlays: Int
    var audibleSeconds: Double
    var attempts: Int
    var id: String { trackPath }
}

struct SkippedTrackRow: Identifiable, Sendable, Equatable {
    var trackPath: String
    var skipRate: Double
    var intentionalSkips: Int
    var attempts: Int
    var id: String { trackPath }
}

enum TopTrackOrdering: String, CaseIterable, Sendable {
    case qualifiedPlays
    case audibleTime

    var label: String {
        switch self {
        case .qualifiedPlays: return "Qualified Plays"
        case .audibleTime: return "Listening Time"
        }
    }
}

enum StatsError: Error {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
}

actor StatsStore {
    static let ignoreThreshold: Double = 5
    static let qualifiedCap: Double = 180
    static let qualifiedRule: String = "audible_seconds >= MIN(track_duration * 0.5, 180.0) AND audible_seconds >= 5"
    static let nonIgnoredRule: String = "audible_seconds >= 5"

    private var db: OpaquePointer?
    private let dbURL: URL

    init(mediaRootURL: URL) throws {
        let directory = mediaRootURL.appending(path: ".app", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.dbURL = directory.appending(path: "stats.sqlite")
    }

    func open() throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(dbURL.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let handle { sqlite3_close(handle) }
            throw StatsError.openFailed(message)
        }
        self.db = handle
        try exec("PRAGMA journal_mode = WAL;")
        try exec("PRAGMA synchronous = NORMAL;")
        try migrate()
    }

    private func migrate() throws {
        try exec("""
        CREATE TABLE IF NOT EXISTS play_attempt (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          track_path TEXT NOT NULL,
          track_duration REAL NOT NULL,
          started_at INTEGER NOT NULL,
          ended_at INTEGER NOT NULL,
          start_position REAL NOT NULL,
          end_position REAL NOT NULL,
          start_reason TEXT NOT NULL,
          end_reason TEXT NOT NULL,
          source_context TEXT,
          audible_seconds REAL NOT NULL,
          furthest_position REAL NOT NULL,
          seek_count INTEGER NOT NULL
        );
        """)
        try exec("CREATE INDEX IF NOT EXISTS idx_attempt_track ON play_attempt(track_path);")
        try exec("CREATE INDEX IF NOT EXISTS idx_attempt_started ON play_attempt(started_at);")
    }

    func recordAttempt(_ a: PlayAttemptRecord) throws {
        let sql = """
        INSERT INTO play_attempt
        (track_path, track_duration, started_at, ended_at, start_position, end_position,
         start_reason, end_reason, source_context, audible_seconds, furthest_position, seek_count)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, a.trackPath)
        sqlite3_bind_double(stmt, 2, a.trackDuration)
        sqlite3_bind_int64(stmt, 3, Int64(a.startedAt.timeIntervalSince1970 * 1000))
        sqlite3_bind_int64(stmt, 4, Int64(a.endedAt.timeIntervalSince1970 * 1000))
        sqlite3_bind_double(stmt, 5, a.startPosition)
        sqlite3_bind_double(stmt, 6, a.endPosition)
        bindText(stmt, 7, a.startReason.rawValue)
        bindText(stmt, 8, a.endReason.rawValue)
        if let source = a.sourceContext {
            bindText(stmt, 9, source)
        } else {
            sqlite3_bind_null(stmt, 9)
        }
        sqlite3_bind_double(stmt, 10, a.audibleSeconds)
        sqlite3_bind_double(stmt, 11, a.furthestPosition)
        sqlite3_bind_int(stmt, 12, Int32(a.seekCount))
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw StatsError.stepFailed(lastErrorMessage)
        }
    }

    func totals(windowStart: Date?) throws -> StatsTotals {
        let (where_, params) = windowFilter(windowStart)
        let sql = """
        SELECT
          COALESCE(SUM(CASE WHEN \(Self.nonIgnoredRule) THEN audible_seconds ELSE 0 END), 0),
          SUM(CASE WHEN \(Self.qualifiedRule) THEN 1 ELSE 0 END),
          SUM(CASE WHEN end_reason = 'completed' AND \(Self.nonIgnoredRule) THEN 1 ELSE 0 END),
          COUNT(DISTINCT CASE WHEN \(Self.nonIgnoredRule) THEN track_path END),
          COUNT(*)
        FROM play_attempt
        \(where_);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindWindow(stmt, params)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return .empty }
        return StatsTotals(
            audibleSeconds: sqlite3_column_double(stmt, 0),
            qualifiedPlays: Int(sqlite3_column_int(stmt, 1)),
            completedPlays: Int(sqlite3_column_int(stmt, 2)),
            uniqueTracks: Int(sqlite3_column_int(stmt, 3)),
            attemptCount: Int(sqlite3_column_int(stmt, 4))
        )
    }

    func topTracks(windowStart: Date?, ordering: TopTrackOrdering, limit: Int) throws -> [TopTrackRow] {
        let (where_, params) = windowFilter(windowStart)
        let orderClause: String
        switch ordering {
        case .qualifiedPlays:
            orderClause = "ORDER BY qualified DESC, audible DESC"
        case .audibleTime:
            orderClause = "ORDER BY audible DESC, qualified DESC"
        }
        let sql = """
        SELECT track_path,
               SUM(CASE WHEN \(Self.qualifiedRule) THEN 1 ELSE 0 END) AS qualified,
               COALESCE(SUM(CASE WHEN \(Self.nonIgnoredRule) THEN audible_seconds ELSE 0 END), 0) AS audible,
               SUM(CASE WHEN \(Self.nonIgnoredRule) THEN 1 ELSE 0 END) AS attempts
        FROM play_attempt
        \(where_)
        GROUP BY track_path
        HAVING qualified > 0 OR audible >= 5
        \(orderClause)
        LIMIT ?;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        let bound = bindWindow(stmt, params)
        sqlite3_bind_int(stmt, Int32(bound + 1), Int32(limit))
        var rows: [TopTrackRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let path = String(cString: sqlite3_column_text(stmt, 0))
            rows.append(TopTrackRow(
                trackPath: path,
                qualifiedPlays: Int(sqlite3_column_int(stmt, 1)),
                audibleSeconds: sqlite3_column_double(stmt, 2),
                attempts: Int(sqlite3_column_int(stmt, 3))
            ))
        }
        return rows
    }

    func mostSkipped(windowStart: Date?, minAttempts: Int, limit: Int) throws -> [SkippedTrackRow] {
        let (where_, params) = windowFilter(windowStart)
        let sql = """
        SELECT track_path,
               SUM(CASE WHEN end_reason IN ('next','previous','selectedOther') AND \(Self.nonIgnoredRule) THEN 1 ELSE 0 END) AS skips,
               SUM(CASE WHEN \(Self.nonIgnoredRule) THEN 1 ELSE 0 END) AS attempts
        FROM play_attempt
        \(where_)
        GROUP BY track_path
        HAVING attempts >= ? AND skips > 0
        ORDER BY (CAST(skips AS REAL) / attempts) DESC, attempts DESC
        LIMIT ?;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        let bound = bindWindow(stmt, params)
        sqlite3_bind_int(stmt, Int32(bound + 1), Int32(minAttempts))
        sqlite3_bind_int(stmt, Int32(bound + 2), Int32(limit))
        var rows: [SkippedTrackRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let path = String(cString: sqlite3_column_text(stmt, 0))
            let skips = Int(sqlite3_column_int(stmt, 1))
            let attempts = Int(sqlite3_column_int(stmt, 2))
            let rate = attempts > 0 ? Double(skips) / Double(attempts) : 0
            rows.append(SkippedTrackRow(
                trackPath: path,
                skipRate: rate,
                intentionalSkips: skips,
                attempts: attempts
            ))
        }
        return rows
    }

    /// Returns 24 values: audible seconds per hour-of-day (local time).
    func hourlyAudibleSeconds(windowStart: Date?) throws -> [Double] {
        let (where_, params) = windowFilter(windowStart, extra: Self.nonIgnoredRule)
        let sql = """
        SELECT CAST(strftime('%H', started_at/1000, 'unixepoch', 'localtime') AS INTEGER) AS hour,
               SUM(audible_seconds)
        FROM play_attempt
        \(where_)
        GROUP BY hour;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindWindow(stmt, params)
        var buckets = Array(repeating: 0.0, count: 24)
        while sqlite3_step(stmt) == SQLITE_ROW {
            let hour = Int(sqlite3_column_int(stmt, 0))
            if (0..<24).contains(hour) {
                buckets[hour] = sqlite3_column_double(stmt, 1)
            }
        }
        return buckets
    }

    // MARK: - Private helpers

    private func prepare(_ sql: String) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw StatsError.prepareFailed(lastErrorMessage)
        }
        return stmt
    }

    private func exec(_ sql: String) throws {
        var error: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.flatMap { String(cString: $0) } ?? "unknown"
            sqlite3_free(error)
            throw StatsError.stepFailed(message)
        }
    }

    private func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String) {
        sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT_PTR)
    }

    private var lastErrorMessage: String {
        guard let db, let raw = sqlite3_errmsg(db) else { return "unknown" }
        return String(cString: raw)
    }

    private func windowFilter(_ windowStart: Date?, extra: String? = nil) -> (String, [Int64]) {
        var clauses: [String] = []
        var params: [Int64] = []
        if let windowStart {
            clauses.append("started_at >= ?")
            params.append(Int64(windowStart.timeIntervalSince1970 * 1000))
        }
        if let extra { clauses.append(extra) }
        let where_ = clauses.isEmpty ? "" : "WHERE " + clauses.joined(separator: " AND ")
        return (where_, params)
    }

    @discardableResult
    private func bindWindow(_ stmt: OpaquePointer?, _ params: [Int64]) -> Int {
        for (i, value) in params.enumerated() {
            sqlite3_bind_int64(stmt, Int32(i + 1), value)
        }
        return params.count
    }
}
