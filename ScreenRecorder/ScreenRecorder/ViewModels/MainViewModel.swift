import SwiftUI
import Foundation
import Combine

@MainActor
class MainViewModel: ObservableObject {
    
    // MARK: - Published Properties
    @Published var recordingConfiguration = RecordingConfiguration()
    @Published var isRecording = false
    @Published var isPaused = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var currentSession: RecordingSession?
    @Published var errorMessage: String?
    @Published var showingError = false
    
    // MARK: - Services
    private let recordingEngine: RecordingEngineProtocol
    private let audioManager: AudioManagerProtocol
    private let permissionsManager: PermissionsManagerProtocol
    private let hotkeyManager: HotkeyManagerProtocol
    let settingsManager: SettingsManagerProtocol
    
    // MARK: - Error Handling
    private let errorHandler = ErrorHandler.shared
    private let recoveryManager = RecoveryManager.shared
    private let notificationManager = NotificationManager.shared
    private let logger = Logger.shared
    
    // MARK: - Private Properties
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Initialization
    init(
        recordingEngine: RecordingEngineProtocol = RecordingEngine(),
        audioManager: AudioManagerProtocol = AudioManager(),
        permissionsManager: PermissionsManagerProtocol = PermissionsManager(),
        hotkeyManager: HotkeyManagerProtocol = HotkeyManager(),
        settingsManager: SettingsManagerProtocol = SettingsManager()
    ) {
        self.recordingEngine = recordingEngine
        self.audioManager = audioManager
        self.permissionsManager = permissionsManager
        self.hotkeyManager = hotkeyManager
        self.settingsManager = settingsManager
        
        setupBindings()
        setupRecordingEngineDelegate()
        setupHotkeyManager()
        loadSettings()
    }
    
    // MARK: - Public Methods
    
    func startRecording() async {
        do {
            logger.logInfo("Starting recording with configuration: \(recordingConfiguration.captureType)")
            
            // Check permissions first
            guard await checkPermissions() else {
                errorHandler.handlePermissionDenial(.screenRecording)
                return
            }
            
            // Configure audio sources
            try audioManager.configureAudioSources(
                systemAudio: recordingConfiguration.audioSettings.includeSystemAudio,
                microphone: recordingConfiguration.audioSettings.includeMicrophone
            )
            
            // Start audio monitoring
            audioManager.startMonitoring()
            
            // Start recording
            try await recordingEngine.startRecording(configuration: recordingConfiguration)
            
            // Show notification
            notificationManager.showRecordingStartedNotification()
            
            logger.logInfo("Recording started successfully")
            
        } catch let error as RecordingError {
            logger.logError(AppError.recordingFailed(error), context: .recording)
            
            // Attempt automatic recovery
            let recovered = await recoveryManager.recoverFromRecordingFailure(
                error,
                recordingEngine: recordingEngine,
                configuration: recordingConfiguration
            )
            
            if !recovered {
                errorHandler.handleRecordingFailure(error, shouldRetry: false)
            }
            
        } catch {
            let appError = AppError.from(error, context: .recording)
            errorHandler.handleError(appError, context: .recording)
        }
    }
    
    func stopRecording() async {
        do {
            logger.logInfo("Stopping recording")
            try await recordingEngine.stopRecording()
            audioManager.stopMonitoring()
            logger.logInfo("Recording stopped successfully")
            
        } catch let error as RecordingError {
            logger.logError(AppError.recordingFailed(error), context: .recording)
            errorHandler.handleRecordingFailure(error, shouldRetry: false)
            
        } catch {
            let appError = AppError.from(error, context: .recording)
            errorHandler.handleError(appError, context: .recording)
        }
    }
    
    func pauseRecording() async {
        do {
            if isPaused {
                logger.logInfo("Resuming recording")
                try await recordingEngine.resumeRecording()
                notificationManager.showRecordingResumedNotification()
            } else {
                logger.logInfo("Pausing recording")
                try await recordingEngine.pauseRecording()
                notificationManager.showRecordingPausedNotification()
            }
            
        } catch let error as RecordingError {
            logger.logError(AppError.recordingFailed(error), context: .recording)
            errorHandler.handleRecordingFailure(error, shouldRetry: false)
            
        } catch {
            let appError = AppError.from(error, context: .recording)
            errorHandler.handleError(appError, context: .recording)
        }
    }
    
    func updateCaptureType(_ captureType: CaptureType) {
        recordingConfiguration = RecordingConfiguration(
            captureType: captureType,
            audioSettings: recordingConfiguration.audioSettings,
            videoSettings: recordingConfiguration.videoSettings,
            outputSettings: recordingConfiguration.outputSettings
        )
    }
    
    func updateAudioSettings(systemAudio: Bool, microphone: Bool) {
        let newAudioSettings = AudioSettings(
            includeSystemAudio: systemAudio,
            includeMicrophone: microphone,
            microphoneDevice: recordingConfiguration.audioSettings.microphoneDevice,
            systemAudioVolume: recordingConfiguration.audioSettings.systemAudioVolume,
            microphoneVolume: recordingConfiguration.audioSettings.microphoneVolume
        )
        
        recordingConfiguration = RecordingConfiguration(
            captureType: recordingConfiguration.captureType,
            audioSettings: newAudioSettings,
            videoSettings: recordingConfiguration.videoSettings,
            outputSettings: recordingConfiguration.outputSettings
        )
    }
    
    // MARK: - Browser Audio Methods
    
    func enableBrowserAudioCapture() {
        do {
            if let audioMgr = audioManager as? AudioManager {
                try audioMgr.enableBrowserAudioCapture()
                logger.logInfo("Browser audio capture enabled")
            }
        } catch {
            let appError = AppError.from(error, context: .audio)
            errorHandler.handleError(appError, context: .audio)
        }
    }
    
    func disableBrowserAudioCapture() {
        if let audioMgr = audioManager as? AudioManager {
            audioMgr.disableBrowserAudioCapture()
            logger.logInfo("Browser audio capture disabled")
        }
    }
    
    func selectBrowserApp(_ app: BrowserApp) {
        do {
            if let audioMgr = audioManager as? AudioManager {
                try audioMgr.selectBrowserApp(app)
                logger.logInfo("Selected browser app: \(app.name)")
            }
        } catch {
            let appError = AppError.from(error, context: .audio)
            errorHandler.handleError(appError, context: .audio)
        }
    }
    
    func getAvailableBrowserApps() -> [BrowserApp] {
        if let audioMgr = audioManager as? AudioManager {
            return audioMgr.getAvailableBrowserApps()
        }
        return []
    }
    
    func updateVideoQuality(_ quality: VideoQuality) {
        let newVideoSettings = VideoSettings(
            resolution: recordingConfiguration.videoSettings.resolution,
            frameRate: recordingConfiguration.videoSettings.frameRate,
            quality: quality
        )
        
        recordingConfiguration = RecordingConfiguration(
            captureType: recordingConfiguration.captureType,
            audioSettings: recordingConfiguration.audioSettings,
            videoSettings: newVideoSettings,
            outputSettings: recordingConfiguration.outputSettings
        )
    }
    
    func updateVideoFormat(_ format: VideoFormat) {
        let newOutputSettings = OutputSettings(
            format: format,
            outputURL: recordingConfiguration.outputSettings.outputURL
        )
        
        recordingConfiguration = RecordingConfiguration(
            captureType: recordingConfiguration.captureType,
            audioSettings: recordingConfiguration.audioSettings,
            videoSettings: recordingConfiguration.videoSettings,
            outputSettings: newOutputSettings
        )
    }
    
    func selectOutputLocation() {
        settingsManager.selectOutputLocation()
        // Reload configuration after settings change
        recordingConfiguration = settingsManager.loadConfiguration()
    }
    
    // MARK: - Keyboard Shortcut Management
    
    func updateKeyboardShortcut(for action: HotkeyAction, shortcut: KeyboardShortcut) {
        do {
            try hotkeyManager.updateShortcut(for: action, shortcut: shortcut)
            settingsManager.saveKeyboardShortcuts(hotkeyManager.shortcuts)
            logger.logInfo("Updated keyboard shortcut for \(action.displayName)")
        } catch {
            let appError = AppError.from(error, context: .configuration)
            errorHandler.handleError(appError, context: .configuration)
        }
    }
    
    func toggleHotkeysEnabled() {
        hotkeyManager.isEnabled.toggle()
    }
    
    var keyboardShortcuts: KeyboardShortcuts {
        return hotkeyManager.shortcuts
    }
    
    var hotkeysEnabled: Bool {
        return hotkeyManager.isEnabled
    }
    
    // MARK: - Private Methods
    
    private func setupBindings() {
        // Bind recording engine state
        recordingEngine.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                self?.isRecording = self?.recordingEngine.isRecording ?? false
                self?.isPaused = self?.recordingEngine.isPaused ?? false
                self?.currentSession = self?.recordingEngine.currentSession
            }
            .store(in: &cancellables)
        
        // Bind error handler state
        errorHandler.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                self?.showingError = self?.errorHandler.showingErrorAlert ?? false
            }
            .store(in: &cancellables)
        
        // Setup notification observers
        setupNotificationObservers()
    }
    
    private func setupRecordingEngineDelegate() {
        if let engine = recordingEngine as? RecordingEngine {
            engine.recordingDelegate = self
        }
    }
    
    private func setupHotkeyManager() {
        hotkeyManager.delegate = self
        hotkeyManager.shortcuts = settingsManager.keyboardShortcuts
        
        // Register hotkeys
        do {
            try hotkeyManager.registerHotkeys()
            logger.logInfo("Keyboard shortcuts registered successfully")
        } catch {
            let appError = AppError.from(error, context: .configuration)
            errorHandler.handleError(appError, context: .configuration)
        }
    }
    
    private func setupNotificationObservers() {
        // Listen for recovery notifications
        NotificationCenter.default.publisher(for: .retryRecording)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.startRecording()
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .showSettings)
            .sink { [weak self] _ in
                // This would trigger showing settings panel
                self?.logger.logInfo("Show settings requested")
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .selectOutputLocation)
            .sink { [weak self] _ in
                self?.selectOutputLocation()
            }
            .store(in: &cancellables)
    }
    
    private func loadSettings() {
        recordingConfiguration = settingsManager.loadConfiguration()
    }
    
    private func checkPermissions() async -> Bool {
        let screenPermission = await permissionsManager.requestScreenRecordingPermission()
        
        var microphonePermission = true
        if recordingConfiguration.audioSettings.includeMicrophone {
            microphonePermission = await permissionsManager.requestMicrophonePermission()
        }
        
        return screenPermission && microphonePermission
    }
    
    private func showError(_ message: String) {
        errorMessage = message
        showingError = true
    }
    
    // MARK: - Computed Properties
    
    var canStartRecording: Bool {
        return !isRecording && permissionsManager.screenRecordingPermissionStatus.isAuthorized
    }
    
    var canStopRecording: Bool {
        return isRecording
    }
    
    var canPauseRecording: Bool {
        return isRecording && !isPaused
    }
    
    var canResumeRecording: Bool {
        return isRecording && isPaused
    }
    
    var recordingStatusText: String {
        if isRecording {
            return isPaused ? "Paused" : "Recording"
        } else {
            return "Ready"
        }
    }
    
    var formattedDuration: String {
        let minutes = Int(recordingDuration) / 60
        let seconds = Int(recordingDuration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// MARK: - RecordingEngineDelegate
extension MainViewModel: RecordingEngineDelegate {
    
    func recordingDidStart(_ session: RecordingSession) {
        currentSession = session
        settingsManager.addRecentSession(session)
        logger.logRecordingStart(session)
        
        // Reset retry counts on successful start
        recoveryManager.resetRetryCount(for: "recording_failure")
    }
    
    func recordingDidStop(_ session: RecordingSession) {
        currentSession = session
        recordingDuration = 0
        settingsManager.addRecentSession(session)
        logger.logRecordingComplete(session)
        
        // Show completion notification
        notificationManager.showRecordingCompletedNotification(session: session)
    }
    
    func recordingDidPause(_ session: RecordingSession) {
        currentSession = session
        logger.logInfo("Recording paused - Session: \(session.id)")
    }
    
    func recordingDidResume(_ session: RecordingSession) {
        currentSession = session
        logger.logInfo("Recording resumed - Session: \(session.id)")
    }
    
    func recordingDidFail(_ error: RecordingError) {
        logger.logError(AppError.recordingFailed(error), context: .recording)
        
        // Attempt automatic recovery
        Task {
            let recovered = await recoveryManager.recoverFromRecordingFailure(
                error,
                recordingEngine: recordingEngine,
                configuration: recordingConfiguration
            )
            
            if !recovered {
                errorHandler.handleRecordingFailure(error, shouldRetry: false)
            }
        }
    }
    
    func recordingDidUpdateDuration(_ duration: TimeInterval) {
        recordingDuration = duration
        
        // Log performance metrics periodically
        if Int(duration) % 60 == 0 && duration > 0 {
            let metric = PerformanceMetric(
                name: "Recording Duration",
                value: duration,
                unit: "seconds"
            )
            logger.logPerformanceMetric(metric)
        }
    }
}

// MARK: - HotkeyManagerDelegate
extension MainViewModel: HotkeyManagerDelegate {
    
    func hotkeyPressed(_ action: HotkeyAction) {
        Task { @MainActor in
            switch action {
            case .startRecording:
                if !isRecording {
                    await startRecording()
                }
            case .stopRecording:
                if isRecording {
                    await stopRecording()
                }
            case .pauseResume:
                if isRecording {
                    await pauseRecording()
                }
            }
        }
    }
}

// MARK: - DateFormatter Extension
private extension DateFormatter {
    static let fileNameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()
}