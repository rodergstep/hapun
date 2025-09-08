import SwiftUI

struct RecordingControlsView: View {
    @ObservedObject var viewModel: MainViewModel
    
    var body: some View {
        VStack(spacing: 16) {
            // Recording Status Indicator
            RecordingStatusIndicator(
                isRecording: viewModel.isRecording,
                isPaused: viewModel.isPaused,
                duration: viewModel.formattedDuration
            )
            
            // Control Buttons
            HStack(spacing: 12) {
                // Start/Stop Button
                Button(action: {
                    Task {
                        if viewModel.isRecording {
                            await viewModel.stopRecording()
                        } else {
                            await viewModel.startRecording()
                        }
                    }
                }) {
                    HStack {
                        Image(systemName: viewModel.isRecording ? "stop.fill" : "record.circle")
                            .font(.title2)
                        Text(viewModel.isRecording ? "Stop" : "Start")
                            .font(.headline)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(viewModel.isRecording ? Color.red : Color.blue)
                    .cornerRadius(8)
                }
                .disabled(!viewModel.canStartRecording && !viewModel.canStopRecording)
                
                // Pause/Resume Button
                if viewModel.isRecording {
                    Button(action: {
                        Task {
                            await viewModel.pauseRecording()
                        }
                    }) {
                        HStack {
                            Image(systemName: viewModel.isPaused ? "play.fill" : "pause.fill")
                                .font(.title2)
                            Text(viewModel.isPaused ? "Resume" : "Pause")
                                .font(.headline)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.orange)
                        .cornerRadius(8)
                    }
                }
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }
}

struct RecordingStatusIndicator: View {
    let isRecording: Bool
    let isPaused: Bool
    let duration: String
    
    @State private var pulseAnimation = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Status Dot
            Circle()
                .fill(statusColor)
                .frame(width: 12, height: 12)
                .scaleEffect(pulseAnimation ? 1.2 : 1.0)
                .animation(
                    isRecording && !isPaused ? 
                        .easeInOut(duration: 1.0).repeatForever(autoreverses: true) : 
                        .default,
                    value: pulseAnimation
                )
                .onAppear {
                    if isRecording && !isPaused {
                        pulseAnimation = true
                    }
                }
                .onChange(of: isRecording) { _, newValue in
                    pulseAnimation = newValue && !isPaused
                }
                .onChange(of: isPaused) { _, newValue in
                    pulseAnimation = isRecording && !newValue
                }
            
            // Status Text
            VStack(alignment: .leading, spacing: 2) {
                Text(statusText)
                    .font(.headline)
                    .foregroundColor(statusColor)
                
                if isRecording {
                    Text(duration)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(statusBackgroundColor)
        .cornerRadius(8)
    }
    
    private var statusColor: Color {
        if isRecording {
            return isPaused ? .orange : .red
        } else {
            return .green
        }
    }
    
    private var statusBackgroundColor: Color {
        if isRecording {
            return isPaused ? Color.orange.opacity(0.1) : Color.red.opacity(0.1)
        } else {
            return Color.green.opacity(0.1)
        }
    }
    
    private var statusText: String {
        if isRecording {
            return isPaused ? "Recording Paused" : "Recording"
        } else {
            return "Ready to Record"
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        RecordingControlsView(viewModel: MainViewModel())
        
        RecordingStatusIndicator(
            isRecording: true,
            isPaused: false,
            duration: "02:34"
        )
        
        RecordingStatusIndicator(
            isRecording: true,
            isPaused: true,
            duration: "01:15"
        )
        
        RecordingStatusIndicator(
            isRecording: false,
            isPaused: false,
            duration: "00:00"
        )
    }
    .padding()
}