import SwiftUI

// MARK: - Error Alert View Modifier
struct ErrorAlertModifier: ViewModifier {
    @Binding var isPresented: Bool
    let error: AppError?
    let errorHandler: ErrorHandler
    
    func body(content: Content) -> some View {
        content
            .alert(
                error?.title ?? "Error",
                isPresented: $isPresented,
                presenting: error
            ) { error in
                let errorMessage = errorHandler.getErrorMessage(for: error)
                
                ForEach(Array(errorMessage.actions.enumerated()), id: \.offset) { index, action in
                    Button(action.title, role: buttonRole(for: action.style)) {
                        action.handler()
                    }
                }
            } message: { error in
                VStack(alignment: .leading, spacing: 8) {
                    Text(error.localizedDescription ?? "An unknown error occurred")
                    
                    if let recoverySuggestion = error.recoverySuggestion {
                        Text(recoverySuggestion)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
    }
    
    private func buttonRole(for style: ErrorAction.ActionStyle) -> ButtonRole? {
        switch style {
        case .default:
            return nil
        case .destructive:
            return .destructive
        case .cancel:
            return .cancel
        }
    }
}

// MARK: - View Extension
extension View {
    func errorAlert(
        isPresented: Binding<Bool>,
        error: AppError?,
        errorHandler: ErrorHandler
    ) -> some View {
        modifier(ErrorAlertModifier(
            isPresented: isPresented,
            error: error,
            errorHandler: errorHandler
        ))
    }
}

// MARK: - Standalone Error Alert View
struct ErrorAlertView: View {
    let error: AppError
    let onDismiss: () -> Void
    let onAction: ((ErrorAction) -> Void)?
    
    @State private var showingDetails = false
    
    init(
        error: AppError,
        onDismiss: @escaping () -> Void,
        onAction: ((ErrorAction) -> Void)? = nil
    ) {
        self.error = error
        self.onDismiss = onDismiss
        self.onAction = onAction
    }
    
    var body: some View {
        VStack(spacing: 16) {
            // Error Icon
            Image(systemName: iconName(for: error.severity))
                .font(.system(size: 48))
                .foregroundColor(iconColor(for: error.severity))
            
            // Error Title
            Text(error.title)
                .font(.title2)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
            
            // Error Message
            Text(error.localizedDescription ?? "An unknown error occurred")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(.primary)
            
            // Recovery Suggestion
            if let recoverySuggestion = error.recoverySuggestion {
                Text(recoverySuggestion)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
            }
            
            // Error Details Toggle
            Button(action: { showingDetails.toggle() }) {
                HStack {
                    Text("Details")
                    Image(systemName: showingDetails ? "chevron.up" : "chevron.down")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            // Error Details
            if showingDetails {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Error Details:")
                        .font(.caption)
                        .fontWeight(.semibold)
                    
                    Text("Severity: \(error.severity.displayName)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if let errorDescription = error.errorDescription {
                        Text("Description: \(errorDescription)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(8)
            }
            
            // Action Buttons
            HStack(spacing: 12) {
                let errorMessage = ErrorHandler.shared.getErrorMessage(for: error)
                
                ForEach(Array(errorMessage.actions.enumerated()), id: \.offset) { index, action in
                    Button(action.title) {
                        action.handler()
                        onAction?(action)
                    }
                    .buttonStyle(buttonStyle(for: action.style))
                }
                
                if errorMessage.actions.isEmpty {
                    Button("OK") {
                        onDismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(24)
        .background(Color(NSColor.windowBackgroundColor))
        .cornerRadius(12)
        .shadow(radius: 8)
        .frame(maxWidth: 400)
    }
    
    private func iconName(for severity: ErrorSeverity) -> String {
        switch severity {
        case .low:
            return "info.circle"
        case .medium:
            return "exclamationmark.triangle"
        case .high:
            return "exclamationmark.triangle.fill"
        case .critical:
            return "xmark.octagon.fill"
        }
    }
    
    private func iconColor(for severity: ErrorSeverity) -> Color {
        switch severity {
        case .low:
            return .blue
        case .medium:
            return .orange
        case .high:
            return .red
        case .critical:
            return .red
        }
    }
    
    private func buttonStyle(for style: ErrorAction.ActionStyle) -> some ButtonStyle {
        switch style {
        case .default:
            return .borderedProminent
        case .destructive:
            return .bordered
        case .cancel:
            return .bordered
        }
    }
}

// MARK: - Preview
#Preview {
    ErrorAlertView(
        error: .permissionDenied(.screenRecording),
        onDismiss: {}
    )
    .padding()
}