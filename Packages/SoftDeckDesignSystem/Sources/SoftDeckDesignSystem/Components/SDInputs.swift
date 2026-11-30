import SwiftUI

public struct SDFieldHelp: Equatable, Sendable {
    public let message: String?
    public let error: String?

    public init(message: String? = nil, error: String? = nil) {
        self.message = message
        self.error = error
    }

    var hint: String {
        error ?? message ?? ""
    }
}

private struct SDFieldCaption: View {
    @Environment(\.sdTheme) private var theme
    let help: SDFieldHelp

    var body: some View {
        if let error = help.error {
            Label(error, systemImage: "exclamationmark.circle").sdTypography(.footnote)
                .foregroundStyle(theme[.error])
        } else if let message = help.message {
            Text(message).sdTypography(.footnote).foregroundStyle(theme[.textSecondary])
        }
    }
}

public struct SDTextField: View {
    @Environment(\.sdTheme) private var theme
    @FocusState private var focused: Bool
    @Binding private var text: String
    private let title: String
    private let placeholder: String
    private let help: SDFieldHelp
    private let icon: SDIconSource?

    public init(
        _ title: String, text: Binding<String>, placeholder: String = "", help: SDFieldHelp = SDFieldHelp(),
        icon: SDIconSource? = nil
    ) {
        self.title = title
        _text = text
        self.placeholder = placeholder
        self.help = help
        self.icon = icon
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
            Text(title).sdTypography(.subheadline).accessibilityHidden(true)
            HStack(spacing: SDSpacing.compact.rawValue) {
                if let icon {
                    SDIcon(icon, size: .small)
                }
                TextField(title, text: $text, prompt: Text(placeholder).foregroundStyle(theme[.textMuted]))
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .accessibilityHint(Text(help.hint))
            }
            .padding(.horizontal, SDSpacing.small.rawValue)
            .frame(minHeight: SDSize.touchTarget)
            .background(theme[.surface], in: RoundedRectangle(cornerRadius: SDRadius.medium.rawValue))
            .overlay {
                RoundedRectangle(cornerRadius: SDRadius.medium.rawValue)
                    .strokeBorder(theme[focused ? .focus : help.error == nil ? .border : .error],
                                  lineWidth: focused ? SDBorder.emphasis : SDBorder.regular)
                    .allowsHitTesting(false)
            }
            SDFieldCaption(help: help)
        }
    }
}

public struct SDSearchField: View {
    @Binding private var query: String
    private let placeholder: String

    public init(query: Binding<String>, placeholder: String = "Search") {
        _query = query
        self.placeholder = placeholder
    }

    public var body: some View {
        SDTextField("Search", text: $query, placeholder: placeholder, icon: .symbol("magnifyingglass"))
    }
}

public struct SDTextEditor: View {
    @Environment(\.sdTheme) private var theme
    @FocusState private var focused: Bool
    @Binding private var text: String
    private let title: String
    private let placeholder: String
    private let help: SDFieldHelp

    public init(_ title: String, text: Binding<String>, placeholder: String = "", help: SDFieldHelp = SDFieldHelp()) {
        self.title = title
        _text = text
        self.placeholder = placeholder
        self.help = help
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
            Text(title).sdTypography(.subheadline).accessibilityHidden(true)
            TextEditor(text: $text)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .frame(minHeight: SDSize.deckMinimum)
                .padding(.horizontal, SDSpacing.compact.rawValue)
                .background(theme[.surface], in: RoundedRectangle(cornerRadius: SDRadius.medium.rawValue))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(placeholder).foregroundStyle(theme[.textMuted])
                            .padding(SDSpacing.small.rawValue).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: SDRadius.medium.rawValue)
                        .strokeBorder(theme[focused ? .focus : help.error == nil ? .border : .error],
                                      lineWidth: focused ? SDBorder.emphasis : SDBorder.regular)
                        .allowsHitTesting(false)
                }
                .sdAccessibility(SDAccessibility(label: title, hint: help.hint, value: text))
            SDFieldCaption(help: help)
        }
    }
}

public struct SDToggle: View {
    @Binding private var isOn: Bool
    private let title: String
    private let help: SDFieldHelp

    public init(_ title: String, isOn: Binding<Bool>, help: SDFieldHelp = SDFieldHelp()) {
        self.title = title
        _isOn = isOn
        self.help = help
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
            Toggle(title, isOn: $isOn).frame(minHeight: SDSize.touchTarget).accessibilityHint(Text(help.hint))
            SDFieldCaption(help: help)
        }
    }
}

public struct SDPicker<Value: Hashable, Content: View>: View {
    @Binding private var selection: Value
    private let title: String
    private let help: SDFieldHelp
    private let content: Content

    public init(
        _ title: String, selection: Binding<Value>, help: SDFieldHelp = SDFieldHelp(),
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        _selection = selection
        self.help = help
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
            Picker(title, selection: $selection) { content }
                .frame(minHeight: SDSize.touchTarget)
                .accessibilityHint(Text(help.hint))
            SDFieldCaption(help: help)
        }
    }
}

public struct SDSegmentedControl<Value: Hashable, Content: View>: View {
    private let picker: SDPicker<Value, Content>

    public init(_ title: String, selection: Binding<Value>, @ViewBuilder content: () -> Content) {
        picker = SDPicker(title, selection: selection, content: content)
    }

    public var body: some View {
        picker.pickerStyle(.segmented)
    }
}
