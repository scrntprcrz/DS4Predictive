#if os(macOS)
import AppKit
let app = NSApplication.shared
let delegate = AccessoryApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
#else
print("DS4Predictive requires macOS 13 or later.")
#endif
