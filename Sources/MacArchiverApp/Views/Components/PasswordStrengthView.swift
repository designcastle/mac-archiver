import MacArchiverCore
import SwiftUI

struct PasswordStrengthView: View {
    let password: String

    private var strength: PasswordStrength {
        PasswordStrength.evaluate(password)
    }

    private var activeColor: Color {
        switch strength.level {
        case .empty: return MacArchiverTheme.textTertiary
        case .weak: return .red
        case .fair: return .orange
        case .good: return .yellow
        case .strong: return .green
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                ForEach(1...4, id: \.self) { step in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(step <= strength.level.rawValue ? activeColor : MacArchiverTheme.borderSubtle)
                        .frame(height: 4)
                }
            }
            HStack {
                Text("Strength:")
                    .font(.caption2)
                    .foregroundStyle(MacArchiverTheme.textSecondary)
                Text(strength.level.label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(strength.level == .empty ? MacArchiverTheme.textSecondary : activeColor)
                Spacer()
                if !password.isEmpty {
                    Text("\(password.count) chars")
                        .font(.caption2)
                        .foregroundStyle(MacArchiverTheme.textTertiary)
                }
            }
        }
    }
}
