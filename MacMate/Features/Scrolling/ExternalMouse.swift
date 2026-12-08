import CoreGraphics
import Foundation
import IOKit
import IOKit.hid

enum ExternalMouse {
    // Quartz does not expose a public per-device accessor. Field 87 is the
    // sender's IORegistry entry ID when macOS includes it in the event.
    private static let senderIDField = CGEventField(rawValue: 87)
    private static let appleVendorIDs: Set<Int> = [0x05AC, 0x004C]

    // Read and updated on the main run loop, where the input tap runs.
    private static var supportedSenders: [UInt64: Bool] = [:]

    static func senderID(for event: CGEvent) -> UInt64 {
        guard let senderIDField else { return 0 }
        return UInt64(bitPattern: event.getIntegerValueField(senderIDField))
    }

    static func isSupported(_ senderID: UInt64) -> Bool {
        guard senderID != 0 else { return false }
        if let supported = supportedSenders[senderID] { return supported }

        // Pass input through while resolving a newly seen device off the input tap.
        supportedSenders[senderID] = false
        DispatchQueue.global(qos: .utility).async {
            let supported = identifiesExternalMouse(senderID)
            DispatchQueue.main.async {
                supportedSenders[senderID] = supported
            }
        }
        return false
    }

    static func identifiesExternalMouse(_ senderID: UInt64) -> Bool {
        guard let matching = IORegistryEntryIDMatching(senderID) else { return false }
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        defer { if entry != 0 { IOObjectRelease(entry) } }

        var product: String?
        var vendorID: Int?
        var transport: String?
        var hasMouseUsage = false

        while entry != 0 {
            let name = property("Product", of: entry) as? String
            // Stop at the edge of this device's stack, before reaching its controller.
            if let product, name != product { break }
            if let name { product = name }

            let vendor = property("VendorID", of: entry) as? Int ?? 0
            let manufacturer = property("Manufacturer", of: entry) as? String
            if appleVendorIDs.contains(vendor) || manufacturer?.lowercased().hasPrefix("apple") == true ||
                property("Built-In", of: entry) as? Bool == true ||
                property("VirtualHIDDevice", of: entry) as? Bool == true ||
                name?.localizedCaseInsensitiveContains("trackpad") == true ||
                name?.localizedCaseInsensitiveContains("touchpad") == true {
                return false
            }

            if vendor > 0 { vendorID = vendor }
            if transport == nil { transport = property("Transport", of: entry) as? String }
            let usagePage = property("PrimaryUsagePage", of: entry) as? Int
            let usage = property("PrimaryUsage", of: entry) as? Int
            let usages = property("DeviceUsagePairs", of: entry) as? [[String: Int]] ?? []
            if usagePage == kHIDPage_Digitizer || usages.contains(where: { $0["DeviceUsagePage"] == kHIDPage_Digitizer }) {
                return false
            }
            hasMouseUsage = hasMouseUsage || (usagePage == kHIDPage_GenericDesktop && usage == kHIDUsage_GD_Mouse) ||
                usages.contains {
                    $0["DeviceUsagePage"] == kHIDPage_GenericDesktop && $0["DeviceUsage"] == kHIDUsage_GD_Mouse
                }

            var parent: io_registry_entry_t = 0
            _ = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            entry = parent
        }

        return product != nil && vendorID != nil && hasMouseUsage &&
            [kIOHIDTransportUSBValue, kIOHIDTransportBluetoothValue, kIOHIDTransportBluetoothLowEnergyValue,
             "Bluetooth Low Energy"].contains(transport ?? "")
    }

    private static func property(_ name: String, of entry: io_registry_entry_t) -> Any? {
        IORegistryEntryCreateCFProperty(entry, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
