import Foundation
import os.log
import AppKit

/// Comprehensive logging system for debugging and crash reporting
class Logger {
    
    // MARK: - Singleton
    static let shared = Logger()
    
    // MARK: - Public Properties
    var logLevel: LogLevel = .info
    
    // MARK: - Private Properties
    private let osLog = OSLog(subsystem: Bundle.main.bundleIdentifier ?? "ScreenRecorder", category: "General")
    private let fileManager = FileManager.default
    private let logQueue = DispatchQueue(label: "com.screenrecorder.logging", qos: .utility)
    private var logFileURL: URL?
    private let maxLogFileSize: Int64 = 10 * 1024 * 1024 // 10MB
    private let maxLogFiles = 5
    
    // MARK: - Initialization
    private init() {
        setupLogFile()
        setupCrashReporting()
    }
    
    // MARK: - Public Methods
    
    /// Log an error with context
    func logError(_ error: AppError, context: ErrorContext, file: String = #file, function: String = #function, line: Int = #line) {
        let logEntry = LogEntry(
            level: .error,
            message: error.localizedDescription ?? "Unknown error",
            context: context,
            error: error,
            file: file,
            function: function,
            line: line
        )
        
        log(logEntry)
    }
    
    /// Log a warning message
    func logWarning(_ message: String, context: ErrorContext = .general, file: String = #file, function: String = #function, line: Int = #line) {
        let logEntry = LogEntry(
            level: .warning,
            message: message,
            context: context,
            file: file,
            function: function,
            line: line
        )
        
        log(logEntry)
    }
    
    /// Log an info message
    func logInfo(_ message: String, context: ErrorContext = .general, file: String = #file, function: String = #function, line: Int = #line) {
        let logEntry = LogEntry(
            level: .info,
            message: message,
            context: context,
            file: file,
            function: function,
            line: line
        )
        
        log(logEntry)
    }
    
    /// Log a debug message (only in debug builds)
    func logDebug(_ message: String, context: ErrorContext = .general, file: String = #file, function: String = #function, line: Int = #line) {
        #if DEBUG
        let logEntry = LogEntry(
            level: .debug,
            message: message,
            context: context,
            file: file,
            function: function,
            line: line
        )
        
        log(logEntry)
        #endif
    }
    
    /// Log recording session start
    func logRecordingStart(_ session: RecordingSession) {
        let message = "Recording started - ID: \(session.id), Type: \(session.configuration.captureType)"
        logInfo(message, context: .recording)
    }
    
    /// Log recording session completion
    func logRecordingComplete(_ session: RecordingSession) {
        let duration = session.duration
        let message = "Recording completed - ID: \(session.id), Duration: \(duration)s"
        logInfo(message, context: .recording)
    }
    
    /// Log performance metrics
    func logPerformanceMetric(_ metric: PerformanceMetric) {
        let message = "Performance - \(metric.name): \(metric.value)\(metric.unit)"
        logInfo(message, context: .general)
    }
    
    /// Export logs for debugging
    func exportLogs() -> URL? {
        guard let logFileURL = logFileURL else { return nil }
        
        let exportURL = fileManager.temporaryDirectory
            .appendingPathComponent("ScreenRecorder_Logs_\(Date().timeIntervalSince1970).log")
        
        do {
            try fileManager.copyItem(at: logFileURL, to: exportURL)
            return exportURL
        } catch {
            os_log("Failed to export logs: %@", log: osLog, type: .error, error.localizedDescription)
            return nil
        }
    }
    
    /// Get recent log entries
    func getRecentLogs(limit: Int = 100) -> [LogEntry] {
        guard let logFileURL = logFileURL else { return [] }
        
        do {
            let logData = try Data(contentsOf: logFileURL)
            let logString = String(data: logData, encoding: .utf8) ?? ""
            let lines = logString.components(separatedBy: .newlines)
            
            return lines.suffix(limit).compactMap { line in
                guard !line.isEmpty else { return nil }
                return LogEntry.from(logLine: line)
            }
        } catch {
            os_log("Failed to read log file: %@", log: osLog, type: .error, error.localizedDescription)
            return []
        }
    }
    
    /// Clear all logs
    func clearLogs() {
        guard let logFileURL = logFileURL else { return }
        
        do {
            try "".write(to: logFileURL, atomically: true, encoding: .utf8)
            os_log("Logs cleared", log: osLog, type: .info)
        } catch {
            os_log("Failed to clear logs: %@", log: osLog, type: .error, error.localizedDescription)
        }
    }
    
    /// Get log file size
    func getLogFileSize() -> Int64 {
        guard let logFileURL = logFileURL else { return 0 }
        
        do {
            let attributes = try fileManager.attributesOfItem(atPath: logFileURL.path)
            return attributes[.size] as? Int64 ?? 0
        } catch {
            return 0
        }
    }
    
    // MARK: - Private Methods
    
    private func log(_ entry: LogEntry) {
        // Check if we should log this level
        guard entry.level.priority >= logLevel.priority else { return }
        
        // Log to system log
        logToSystem(entry)
        
        // Log to file
        logToFile(entry)
    }
    
    private func logToSystem(_ entry: LogEntry) {
        let message = entry.formattedMessage
        
        switch entry.level {
        case .error:
            os_log("%@", log: osLog, type: .error, message)
        case .warning:
            os_log("%@", log: osLog, type: .default, message)
        case .info:
            os_log("%@", log: osLog, type: .info, message)
        case .debug:
            os_log("%@", log: osLog, type: .debug, message)
        }
    }
    
    private func logToFile(_ entry: LogEntry) {
        guard let logFileURL = logFileURL else { return }
        
        logQueue.async {
            do {
                let logLine = entry.fileLogLine + "\n"
                let logData = logLine.data(using: .utf8) ?? Data()
                
                if self.fileManager.fileExists(atPath: logFileURL.path) {
                    let fileHandle = try FileHandle(forWritingTo: logFileURL)
                    fileHandle.seekToEndOfFile()
                    fileHandle.write(logData)
                    fileHandle.closeFile()
                } else {
                    try logData.write(to: logFileURL)
                }
                
                // Check file size and rotate if necessary
                self.rotateLogFileIfNeeded()
                
            } catch {
                os_log("Failed to write to log file: %@", log: self.osLog, type: .error, error.localizedDescription)
            }
        }
    }
    
    private func setupLogFile() {
        let logsDirectory = getLogsDirectory()
        
        do {
            try fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
            logFileURL = logsDirectory.appendingPathComponent("ScreenRecorder.log")
        } catch {
            os_log("Failed to create logs directory: %@", log: osLog, type: .error, error.localizedDescription)
        }
    }
    
    private func setupCrashReporting() {
        // Set up uncaught exception handler
        NSSetUncaughtExceptionHandler { exception in
            let crashLog = CrashReport(exception: exception)
            Logger.shared.logCrash(crashLog)
        }
        
        // Set up signal handler for crashes
        signal(SIGABRT) { signal in
            let crashLog = CrashReport(signal: signal)
            Logger.shared.logCrash(crashLog)
        }
        
        signal(SIGSEGV) { signal in
            let crashLog = CrashReport(signal: signal)
            Logger.shared.logCrash(crashLog)
        }
    }
    
    private func logCrash(_ crashReport: CrashReport) {
        let logEntry = LogEntry(
            level: .error,
            message: "Application crashed: \(crashReport.reason)",
            context: .general,
            error: AppError.unknownError(crashReport.reason),
            file: "CrashHandler",
            function: "handleCrash",
            line: 0
        )
        
        // Force synchronous logging for crashes
        logToSystem(logEntry)
        
        // Write crash report to separate file
        saveCrashReport(crashReport)
    }
    
    private func saveCrashReport(_ crashReport: CrashReport) {
        let crashDirectory = getLogsDirectory().appendingPathComponent("Crashes")
        
        do {
            try fileManager.createDirectory(at: crashDirectory, withIntermediateDirectories: true)
            
            let crashFileURL = crashDirectory.appendingPathComponent("crash_\(Date().timeIntervalSince1970).json")
            let crashData = try JSONEncoder().encode(crashReport)
            try crashData.write(to: crashFileURL)
            
        } catch {
            os_log("Failed to save crash report: %@", log: osLog, type: .error, error.localizedDescription)
        }
    }
    
    private func getLogsDirectory() -> URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ScreenRecorder/Logs")
    }
    
    private func rotateLogFileIfNeeded() {
        guard let logFileURL = logFileURL else { return }
        
        let fileSize = getLogFileSize()
        if fileSize > maxLogFileSize {
            rotateLogFiles()
        }
    }
    
    private func rotateLogFiles() {
        guard let logFileURL = logFileURL else { return }
        
        let logsDirectory = logFileURL.deletingLastPathComponent()
        let baseFileName = logFileURL.deletingPathExtension().lastPathComponent
        let fileExtension = logFileURL.pathExtension
        
        // Rotate existing files
        for i in (1..<maxLogFiles).reversed() {
            let oldFile = logsDirectory.appendingPathComponent("\(baseFileName).\(i).\(fileExtension)")
            let newFile = logsDirectory.appendingPathComponent("\(baseFileName).\(i + 1).\(fileExtension)")
            
            if fileManager.fileExists(atPath: oldFile.path) {
                try? fileManager.moveItem(at: oldFile, to: newFile)
            }
        }
        
        // Move current log to .1
        let rotatedFile = logsDirectory.appendingPathComponent("\(baseFileName).1.\(fileExtension)")
        try? fileManager.moveItem(at: logFileURL, to: rotatedFile)
        
        // Create new log file
        try? "".write(to: logFileURL, atomically: true, encoding: .utf8)
    }
}

// MARK: - Supporting Types

/// Log entry structure
struct LogEntry: Codable {
    let timestamp: Date
    let level: LogLevel
    let message: String
    let context: ErrorContext
    let error: AppError?
    let file: String
    let function: String
    let line: Int
    let threadName: String
    
    init(level: LogLevel, message: String, context: ErrorContext, error: AppError? = nil, file: String, function: String, line: Int) {
        self.timestamp = Date()
        self.level = level
        self.message = message
        self.context = context
        self.error = error
        self.file = URL(fileURLWithPath: file).lastPathComponent
        self.function = function
        self.line = line
        self.threadName = Thread.current.name ?? "Unknown"
    }
    
    var formattedMessage: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        let timeString = formatter.string(from: timestamp)
        
        return "[\(timeString)] [\(level.rawValue.uppercased())] [\(context.displayName)] \(message)"
    }
    
    var fileLogLine: String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timeString = formatter.string(from: timestamp)
        
        var logLine = "\(timeString) [\(level.rawValue.uppercased())] [\(context.displayName)] [\(threadName)] \(file):\(line) \(function) - \(message)"
        
        if let error = error {
            logLine += " | Error: \(error)"
        }
        
        return logLine
    }
    
    static func from(logLine: String) -> LogEntry? {
        // Simple parsing - in a real implementation, you'd use a more robust parser
        let components = logLine.components(separatedBy: " - ")
        guard components.count >= 2 else { return nil }
        
        let message = components[1]
        
        return LogEntry(
            level: .info,
            message: message,
            context: .general,
            file: "Unknown",
            function: "Unknown",
            line: 0
        )
    }
}

/// Log levels
enum LogLevel: String, Codable, CaseIterable {
    case debug
    case info
    case warning
    case error
    
    var priority: Int {
        switch self {
        case .debug: return 0
        case .info: return 1
        case .warning: return 2
        case .error: return 3
        }
    }
}

/// Performance metric for logging
struct PerformanceMetric {
    let name: String
    let value: Double
    let unit: String
    let timestamp: Date
    
    init(name: String, value: Double, unit: String = "") {
        self.name = name
        self.value = value
        self.unit = unit
        self.timestamp = Date()
    }
}

/// Crash report structure
struct CrashReport: Codable {
    let timestamp: Date
    let reason: String
    let stackTrace: [String]
    let systemInfo: SystemInfo
    
    init(exception: NSException) {
        self.timestamp = Date()
        self.reason = "\(exception.name): \(exception.reason ?? "Unknown")"
        self.stackTrace = exception.callStackSymbols
        self.systemInfo = SystemInfo()
    }
    
    init(signal: Int32) {
        self.timestamp = Date()
        self.reason = "Signal \(signal) received"
        self.stackTrace = Thread.callStackSymbols
        self.systemInfo = SystemInfo()
    }
}

/// System information for crash reports
struct SystemInfo: Codable {
    let appVersion: String
    let buildNumber: String
    let osVersion: String
    let deviceModel: String
    let memoryUsage: UInt64
    
    init() {
        let bundle = Bundle.main
        self.appVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        self.buildNumber = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
        
        let processInfo = ProcessInfo.processInfo
        self.osVersion = processInfo.operatingSystemVersionString
        
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &model, &size, nil, 0)
        self.deviceModel = String(cString: model)
        
        self.memoryUsage = processInfo.physicalMemory
    }
}