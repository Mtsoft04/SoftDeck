#if os(iOS)
    import UIKit
#else
    import AppKit
#endif

@MainActor
enum SDIconLookup {
    private static let symbols = NSCache<NSString, NSNumber>()
    private static let assets = NSCache<NSString, NSNumber>()

    static func containsSymbol(_ name: String) -> Bool {
        if let value = symbols.object(forKey: name as NSString) {
            return value.boolValue
        }
        #if os(iOS)
            let exists = UIImage(systemName: name) != nil
        #else
            let exists = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #endif
        symbols.countLimit = 256
        symbols.setObject(NSNumber(value: exists), forKey: name as NSString)
        return exists
    }

    static func containsAsset(_ name: String) -> Bool {
        if let value = assets.object(forKey: name as NSString) {
            return value.boolValue
        }
        #if os(iOS)
            let exists = UIImage(named: name, in: .module, compatibleWith: nil) != nil
        #else
            let exists = Bundle.module.image(forResource: NSImage.Name(name)) != nil
        #endif
        assets.countLimit = 64
        assets.setObject(NSNumber(value: exists), forKey: name as NSString)
        return exists
    }
}
