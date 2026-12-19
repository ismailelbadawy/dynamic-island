import AppKit
import Domain
import IOKit.pwr_mgt

/// Adapter: keeps the Mac from idle sleep with a public IOKit power assertion, the same kind `caffeinate -i`
/// takes. The display may still sleep; work keeps running. macOS drops the assertion if the app quits.
@MainActor
public final class IOKitSleepPreventer: SleepPreventer {
    private var assertionID: IOPMAssertionID?

    public init() {}

    public func preventSleep() -> Bool {
        if assertionID != nil { return true }
        var newID = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "DynamicIsland keep awake" as CFString,
            &newID
        )
        guard result == kIOReturnSuccess else { return false }
        assertionID = newID
        return true
    }

    public func allowSleep() {
        guard let assertionID else { return }
        IOPMAssertionRelease(assertionID)
        self.assertionID = nil
    }
}

/// Adapter: lists other processes' power assertions through `IOPMCopyAssertionsByProcess` (public, no
/// permission prompt), and names the processes that are regular apps.
@MainActor
public struct IOKitPowerAssertionMonitor: PowerAssertionMonitor {
    public init() {}

    public func assertionsHeldByOtherProcesses() -> [PowerAssertionRecord] {
        var assertionsByProcess: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&assertionsByProcess) == kIOReturnSuccess,
            let dictionary = assertionsByProcess?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return [] }
        let ownProcessID = ProcessInfo.processInfo.processIdentifier
        return dictionary.flatMap { processNumber, assertions -> [PowerAssertionRecord] in
            let processID = processNumber.int32Value
            guard processID != ownProcessID else { return [] }
            let applicationName = Self.regularApplicationName(processID: processID)
            return assertions.map { assertion in
                PowerAssertionRecord(
                    processID: processID,
                    processName: assertion["Process Name"] as? String ?? "",
                    applicationName: applicationName,
                    kind: Self.kind(ofAssertionType: assertion[kIOPMAssertionTypeKey] as? String)
                )
            }
        }
    }

    nonisolated static func kind(ofAssertionType type: String?) -> PowerAssertionRecord.Kind {
        switch type {
        case kIOPMAssertionTypePreventUserIdleSystemSleep, kIOPMAssertionTypePreventSystemSleep,
            kIOPMAssertionTypeNoIdleSleep:
            .preventsSystemSleep
        case kIOPMAssertionTypePreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep:
            .preventsDisplaySleep
        default:
            .other
        }
    }

    private static func regularApplicationName(processID: Int32) -> String? {
        guard let application = NSRunningApplication(processIdentifier: processID),
            application.activationPolicy == .regular
        else { return nil }
        return application.localizedName
    }
}
