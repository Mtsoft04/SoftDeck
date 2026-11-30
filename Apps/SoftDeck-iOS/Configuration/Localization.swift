import Foundation

func localized(_ key: String) -> String {
    String(localized: String.LocalizationValue(key))
}

func localized(_ key: String, _ args: CVarArg...) -> String {
    String(format: localized(key), locale: .current, arguments: args)
}
