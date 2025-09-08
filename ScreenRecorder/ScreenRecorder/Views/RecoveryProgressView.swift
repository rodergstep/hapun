import SwiftUI

/// Progress view shown during automatic recovery operations
struct RecoveryProgressView: View {
    let message: String
    let progress: Double
    
    var body: some View {
        VStack(spacing: 16) {
            // Progress indicator
            VStack(spacing: 12) {
                ProgressView(value: progress, total: 1.0)
                    .progressViewStyle(LinearProgressViewStyle())
                    .frame(width: 200)
                
                Text(message)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            // Recovery icon
            Image(systemName: "arrow.clockwise.circle.fill")
                .font(.title)
                .foregroundColor(.blue)
                .rotationEffect(.degrees(progress * 360))
                .animation(.linear(duration: 0.5), value: progress)
        }
        .padding(24)
        .background(Color(NSColor.windowBackgroundColor))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.blue.opacity(0.3), lineWidth: 1)
        )
    }
}

#Preview {
    RecoveryProgressView(
        message: "Attempting to recover from recording failure...",
        progress: 0.6
    )
    .frame(width: 400, height: 300)
    .background(Color.gray.opacity(0.3))
}