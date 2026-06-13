import OSLog

enum AppLogger {
    static let subsystem = "com.5hrp.pryda-player"
    static let folderAccess = Logger(subsystem: subsystem, category: "FolderAccess")
    static let fileScanner = Logger(subsystem: subsystem, category: "FileScanner")
    static let audio = Logger(subsystem: subsystem, category: "AudioEngine")
    static let histogram = Logger(subsystem: subsystem, category: "Histogram")
    static let stats = Logger(subsystem: subsystem, category: "Stats")
}
