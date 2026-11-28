import MacZipCore
import SwiftUI

struct PasswordSheetView: View {
    @Environment(AppState.self) private var appState
    @FocusState private var isFieldFocused: Bool
    @State private var revealPassword = false

    var body: some View {
        @Bindable var state = appState

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(MacZipTheme.icyBlue.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(MacZipTheme.icyBlueBright)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.passwordPromptPurpose.title)
                        .font(.headline)
                        .foregroundStyle(MacZipTheme.textPrimary)
                    if let url = state.archiveURL {
                        Text(url.lastPathComponent)
                            .font(.subheadline)
                            .foregroundStyle(MacZipTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }

            if let kind = state.archiveSummary?.encryptionKind {
                HStack(spacing: 6) {
                    Label("Encryption: \(kind.displayName)", systemImage: "key.fill")
                        .font(.caption)
                        .foregroundStyle(MacZipTheme.icyBlueBright)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(MacZipTheme.icyBlue.opacity(0.14), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 8) {
                GlowingFieldContainer(isFocused: isFieldFocused) {
                    HStack {
                        if revealPassword {
                            TextField("Password (optional if using keyfile)", text: $state.promptPassword)
                                .textFieldStyle(.plain)
                                .focused($isFieldFocused)
                                .onSubmit { state.submitPasswordSheet() }
                        } else {
                            SecureField("Password (optional if using keyfile)", text: $state.promptPassword)
                                .textFieldStyle(.plain)
                                .focused($isFieldFocused)
                                .onSubmit { state.submitPasswordSheet() }
                        }

                        Button {
                            revealPassword.toggle()
                        } label: {
                            Image(systemName: revealPassword ? "eye.slash" : "eye")
                                .foregroundStyle(MacZipTheme.textSecondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }

                // Optional Keyfile attachment
                HStack {
                    Button {
                        if state.promptKeyfileURL != nil {
                            state.promptKeyfileURL = nil
                        } else {
                            state.pickKeyfileForExtract()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: state.promptKeyfileURL != nil ? "key.fill" : "lock.doc")
                                .font(.caption)
                            Text(state.promptKeyfileURL?.lastPathComponent ?? "Attach Keyfile (Optional)…")
                                .font(.caption)
                                .lineLimit(1)
                            if state.promptKeyfileURL != nil {
                                Image(systemName: "xmark")
                                    .font(.caption2.bold())
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .foregroundStyle(state.promptKeyfileURL != nil ? MacZipTheme.icyBlueBright : MacZipTheme.textSecondary)
                        .background(MacZipTheme.recessedFill, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(state.promptKeyfileURL != nil ? MacZipTheme.icyBlue.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                if let err = state.passwordErrorMessage {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            HStack {
                Button("Cancel", role: .cancel) {
                    state.promptPassword = ""
                    state.passwordErrorMessage = nil
                    state.showPasswordSheet = false
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(state.passwordPromptPurpose.actionButtonTitle) {
                    state.submitPasswordSheet()
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright))
                .keyboardShortcut(.defaultAction)
                .disabled(state.promptPassword.isEmpty && state.promptKeyfileURL == nil)
            }
        }
        .padding(22)
        .frame(width: 420)
        .background(MacZipTheme.inspectorFill)
        .onAppear {
            isFieldFocused = true
        }
    }
}
