import MacArchiverCore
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
                        .fill(MacArchiverTheme.icyBlue.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(MacArchiverTheme.icyBlueBright)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.passwordPromptPurpose.title)
                        .font(.headline)
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                    if let url = state.archiveURL {
                        Text(url.lastPathComponent)
                            .font(.subheadline)
                            .foregroundStyle(MacArchiverTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }

            if let summary = state.archiveSummary {
                HStack(spacing: 8) {
                    Label(summary.format.shortBadge, systemImage: "doc.zipper")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(MacArchiverTheme.recessedFill, in: Capsule())

                    Label("Encryption: \(summary.encryptionKind.displayName)", systemImage: "key.fill")
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.icyBlueBright)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(MacArchiverTheme.icyBlue.opacity(0.14), in: Capsule())
                }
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
                                .foregroundStyle(MacArchiverTheme.textSecondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }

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
                        .foregroundStyle(state.promptKeyfileURL != nil ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textSecondary)
                        .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(state.promptKeyfileURL != nil ? MacArchiverTheme.icyBlue.opacity(0.55) : MacArchiverTheme.borderSubtle, lineWidth: 1)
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
        .frame(width: 430)
        .background(MacArchiverTheme.inspectorFill)
        .onAppear {
            isFieldFocused = true
        }
    }
}
