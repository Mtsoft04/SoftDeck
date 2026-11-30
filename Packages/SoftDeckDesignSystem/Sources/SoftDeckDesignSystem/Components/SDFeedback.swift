import SwiftUI

public enum SDTone: String, CaseIterable, Sendable {
    case information, success, warning, error

    var role: SDColorRole {
        switch self {
        case .information: .information
        case .success: .success
        case .warning: .warning
        case .error: .error
        }
    }

    var symbol: String {
        switch self {
        case .information: "info.circle"
        case .success: "checkmark.circle"
        case .warning: "exclamationmark.triangle"
        case .error: "xmark.octagon"
        }
    }

    var label: String {
        rawValue.capitalized
    }
}

public struct SDBadge: View {
    @Environment(\.sdTheme) private var theme
    private let title: String
    private let tone: SDTone

    public init(_ title: String, tone: SDTone = .information) {
        self.title = title
        self.tone = tone
    }

    public var body: some View {
        Label(title, systemImage: tone.symbol)
            .sdTypography(.caption)
            .foregroundStyle(theme[tone.role])
            .padding(.horizontal, SDSpacing.compact.rawValue)
            .padding(.vertical, SDSpacing.tight.rawValue)
            .background(theme[.elevated], in: Capsule())
    }
}

public struct SDStatusIndicator: View {
    private let title: String
    private let tone: SDTone
    private let announces: Bool

    public init(_ title: String, tone: SDTone = .information, announces: Bool = false) {
        self.title = title
        self.tone = tone
        self.announces = announces
    }

    public var body: some View {
        SDBadge(title, tone: tone).sdAnnounce(announces ? title : nil)
    }
}

public struct SDBanner: View {
    @Environment(\.sdTheme) private var theme
    private let title: String
    private let message: String?
    private let tone: SDTone
    private let announces: Bool

    public init(_ title: String, message: String? = nil, tone: SDTone = .information, announces: Bool = false) {
        self.title = title
        self.message = message
        self.tone = tone
        self.announces = announces
    }

    public var body: some View {
        SDCard(surface: .elevated) {
            VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
                Label(title, systemImage: tone.symbol)
                    .sdTypography(.headline).foregroundStyle(theme[tone.role])
                if let message {
                    Text(message).sdTypography(.subheadline).foregroundStyle(theme[.textSecondary])
                }
            }
            .accessibilityElement(children: .combine)
        }
        .sdAnnounce(announces ? [title, message].compactMap(\.self).joined(separator: ". ") : nil)
    }
}

public struct SDToast: View {
    private let title: String
    private let tone: SDTone
    private let dismiss: () -> Void

    private let dismissLabel: String

    public init(
        _ title: String, tone: SDTone = .information, dismissLabel: String = "Dismiss notification",
        dismiss: @escaping () -> Void
    ) {
        self.dismissLabel = dismissLabel
        self.title = title
        self.tone = tone
        self.dismiss = dismiss
    }

    public var body: some View {
        SDPanel {
            HStack {
                SDStatusIndicator(title, tone: tone)
                Spacer(minLength: SDSpacing.compact.rawValue)
                SDIconButton(.symbol("xmark"), accessibility: SDAccessibility(label: dismissLabel),
                             action: dismiss)
            }
        }
        .onAppear { AccessibilityNotification.Announcement(title).post() }
    }
}

public struct SDAlert: ViewModifier {
    @Binding private var isPresented: Bool
    private let title: String
    private let message: String
    private let toneLabel: String
    private let dismissLabel: String

    public init(
        _ title: String, message: String, tone: SDTone = .information, toneLabel: String? = nil,
        dismissLabel: String = "OK", isPresented: Binding<Bool>
    ) {
        self.title = title
        self.message = message
        self.toneLabel = toneLabel ?? tone.label
        self.dismissLabel = dismissLabel
        _isPresented = isPresented
    }

    public func body(content: Content) -> some View {
        content.alert(title, isPresented: $isPresented) {
            Button(dismissLabel, role: .cancel) {}
        } message: {
            Text("\(toneLabel) · \(message)")
        }
    }
}

public struct SDProgressBar: View {
    private let title: String
    private let progress: Double

    public init(_ title: String, progress: Double) {
        self.title = title
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
    }

    public var body: some View {
        ProgressView(title, value: progress).progressViewStyle(.linear)
    }
}

public struct SDSpinner: View {
    private let title: String
    public init(_ title: String = "Loading") {
        self.title = title
    }

    public var body: some View {
        ProgressView(title).progressViewStyle(.circular)
    }
}

public struct SDSkeleton: View {
    @Environment(\.sdTheme) private var theme
    private let height: CGFloat

    public init(height: CGFloat = SDSize.touchTarget) {
        self.height = height
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: SDRadius.medium.rawValue)
            .fill(theme[.elevated]).frame(height: height)
            .accessibilityHidden(true)
    }
}

public struct SDEmptyState: View {
    private let title: String
    private let message: String
    private let symbol: String

    public init(_ title: String, message: String, symbol: String = "square.grid.2x2") {
        self.title = title
        self.message = message
        self.symbol = symbol
    }

    public var body: some View {
        ContentUnavailableView(title, systemImage: SDIcon.resolvedSymbol(symbol), description: Text(message))
    }
}

public struct SDErrorState: View {
    private let title: String
    private let message: String
    private let retryLabel: String
    private let retry: (() -> Void)?

    public init(_ title: String, message: String, retryLabel: String = "Try Again", retry: (() -> Void)? = nil) {
        self.title = title
        self.message = message
        self.retryLabel = retryLabel
        self.retry = retry
    }

    public var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            if let retry {
                SDButton(retryLabel, variant: .outline, action: retry)
            }
        }
    }
}
