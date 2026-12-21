import Cocoa
import MetaZKit

// Compile separately with each production provider: both initializer entry
// points must keep one complete menu and release it when the provider goes away.
@main struct ProviderLifecycleTests {
    static func main() {
        for withBundle in [false, true] {
            weak var releasedPlugin: Plugin?
            weak var releasedMenu: NSMenu?
            autoreleasepool {
                let plugin = withBundle ? Plugin(bundle: Bundle(for: Plugin.self)) : Plugin()
                releasedPlugin = plugin
                guard let menu = plugin.menu(for: nil), menu.items.count == 3 else {
                    fatalError("Both provider initializers must expose all three browser actions")
                }
                releasedMenu = menu
                precondition(menu === plugin.menu(for: nil), "Repeated access must reuse the menu")
                precondition(menu.items.allSatisfy { $0.target === plugin }, "Menu actions must target their provider")
            }
            precondition(releasedPlugin == nil, "Provider must not form a retain cycle")
            precondition(releasedMenu == nil, "Provider menu must be released with its owner")
        }
        print("Provider lifecycle passed (both initializers, reusable menu, action targets, deallocation).")
    }
}
