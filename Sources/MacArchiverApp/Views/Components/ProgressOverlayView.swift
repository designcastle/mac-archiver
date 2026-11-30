import SwiftUI

struct ProgressOverlayView: View {
    let title: String
    let detail: String
    let fraction: Double?
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                }

                if let fraction {
                    ProgressView(value: fraction, total: 1.0)
                        .progressViewStyle(.linear)
                        .tint(MacArchiverTheme.icyBlue)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(MacArchiverTheme.icyBlue)
                }

                HStack {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Cancel", role: .cancel, action: onCancel)
                        .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                }
            }
            .padding(20)
            .frame(width: 420)
            .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(MacArchiverTheme.icyBlue.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.55), radius: 28, y: 12)
        }
    }
}
