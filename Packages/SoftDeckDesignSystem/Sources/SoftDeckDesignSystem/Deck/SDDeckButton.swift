import SwiftUI

public enum SDDeckState: String, CaseIterable, Sendable {
    case normal, pressed, selected, loading, success, error, disabled, editing, emptySlot

    public var label: String {
        switch self {
        case .normal: ""
        case .pressed: "Pressed"
        case .selected: "Selected"
        case .loading: "Loading"
        case .success: "Success"
        case .error: "Error"
        case .disabled: "Disabled"
        case .editing: "Editing"
        case .emptySlot: "Empty slot"
        }
    }

    public func intent(editing: Bool) -> SDDeckIntent? {
        switch self {
        case .loading, .disabled: nil
        case .emptySlot: editing ? .edit : nil
        case .editing: .edit
        default: editing ? .edit : .activate
        }
    }
}

public enum SDDeckIntent: Sendable { case activate, edit }

public enum SDDeckAppearance: Equatable, Sendable {
    case colored(SDRGB)
    case minimal
    case outline
    case gradient(SDRGB, SDRGB)
    case image(reference: String)
}

public struct SDDeckPresentation: Identifiable, Sendable {
    public let id: SDDeckSlotID
    public let title: String
    public var subtitle: String?
    public var showsTitle = true
    public var stateText: String?
    public var icon: SDIconSource?
    public var state: SDDeckState
    public var appearance: SDDeckAppearance
    public var radius: SDRadius
    public var border: SDRGB?
    public var badge: String?
    public var progress: Double?
    public var accessibility: SDAccessibility?

    public init(
        id: SDDeckSlotID, title: String, state: SDDeckState = .normal,
        appearance: SDDeckAppearance = .minimal, radius: SDRadius = .large
    ) {
        self.id = id
        self.title = title
        self.state = state
        self.appearance = appearance
        self.radius = radius
    }

    public var accessibilityMetadata: SDAccessibility {
        let base = accessibility ?? SDAccessibility(label: title)
        var details = [base.value, subtitle ?? "", badge ?? "", stateText ?? state.label]
        if let progress, progress.isFinite {
            details.append(min(max(progress, 0), 1).formatted(.percent.precision(.fractionLength(0))))
        }
        let extra = details.filter { !$0.isEmpty }
        return SDAccessibility(label: base.label, hint: base.hint, value: extra.joined(separator: ", "),
                               identifier: base.identifier)
    }
}

public struct SDDeckMenuAction: Identifiable {
    public let id: String
    public let title: String
    public let action: () -> Void

    public init(id: String, title: String, action: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.action = action
    }
}

public struct SDDeckInteractions {
    public var tap: (SDDeckIntent) -> Void
    public var longPress: ((SDDeckIntent) -> Void)?
    public var menu: [SDDeckMenuAction]
    public var drag: (() -> NSItemProvider)?
    public var optionsLabel: String

    public init(
        tap: @escaping (SDDeckIntent) -> Void, longPress: ((SDDeckIntent) -> Void)? = nil,
        menu: [SDDeckMenuAction] = [], drag: (() -> NSItemProvider)? = nil, optionsLabel: String = "Open options"
    ) {
        self.tap = tap
        self.longPress = longPress
        self.menu = menu
        self.drag = drag
        self.optionsLabel = optionsLabel
    }
}

public struct SDDeckButton: View {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dynamicTypeSize) private var textSize
    private let presentation: SDDeckPresentation
    private let editing: Bool
    private let interactions: SDDeckInteractions

    public init(_ presentation: SDDeckPresentation, editing: Bool = false, interactions: SDDeckInteractions) {
        self.presentation = presentation
        self.editing = editing
        self.interactions = interactions
    }

    public var body: some View {
        let intent = presentation.state.intent(editing: editing)
        let control = Button {
            if enabled, let intent {
                interactions.tap(intent)
            }
        } label: {
            tileContent
        }
        .buttonStyle(SDDeckStyle(presentation: presentation))
        .disabled(intent == nil)
        .sdAccessibility(presentation.accessibilityMetadata)
        .accessibilityAddTraits(presentation.state == .selected ? .isSelected : [])

        interactive(control, intent: intent)
    }

    @ViewBuilder
    private func interactive(_ control: some View, intent: SDDeckIntent?) -> some View {
        let button = longPressControl(control, intent: intent)

        if enabled, intent == .edit {
            if let drag = interactions.drag {
                button.contextMenu { editingMenu }.onDrag(drag)
            } else {
                button.contextMenu { editingMenu }
            }
        } else {
            button
        }
    }

    @ViewBuilder
    private func longPressControl(_ control: some View, intent: SDDeckIntent?) -> some View {
        if enabled, let intent, let longPress = interactions.longPress {
            control.highPriorityGesture(LongPressGesture().onEnded { _ in longPress(intent) })
                .accessibilityAction(named: Text(interactions.optionsLabel)) { longPress(intent) }
        } else {
            control
        }
    }

    private var editingMenu: some View {
        ForEach(interactions.menu) { item in Button(item.title, action: item.action) }
    }

    private var tileContent: some View {
        VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
            HStack(alignment: .top) {
                if let icon = presentation.icon {
                    SDIcon(icon)
                }
                Spacer(minLength: SDSpacing.tight.rawValue)
                if let badge = presentation.badge {
                    Text(badge).sdTypography(.technical)
                }
            }
            if !textSize.isAccessibilitySize {
                Spacer(minLength: SDSpacing.compact.rawValue)
            }
            if presentation.showsTitle {
                Text(presentation.title).sdTypography(.headline)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    .minimumScaleFactor(textSize.isAccessibilitySize ? 1 : 0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let subtitle = presentation.subtitle {
                Text(subtitle).sdTypography(.caption).lineLimit(textSize.isAccessibilitySize ? nil : 2)
            }
            let status = presentation.stateText ?? presentation.state.label
            if !status.isEmpty, presentation.state != .emptySlot {
                Text(status).sdTypography(.caption)
            }
            if let progress = presentation.progress, progress.isFinite {
                ProgressView(value: min(max(progress, 0), 1)).accessibilityHidden(true)
            } else if presentation.state == .loading {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            }
        }
        .padding(SDSpacing.small.rawValue)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
