# Application actions

The application chooser uses the existing inventory. Launch calls `NSWorkspace.openApplication` and verifies the returned live bundle identity with activation disabled. Activate, hide, unhide and graceful quit use the matching `NSRunningApplication` at the catalog URL. A positive return indicates acceptance of the request. Quit requires a local confirmation and still respects the target app's decision. The Agent cannot target itself through this list.

[Apple NSWorkspace API](https://developer.apple.com/documentation/AppKit/NSWorkspace) · [Apple NSRunningApplication API](https://developer.apple.com/documentation/appkit/nsrunningapplication)
