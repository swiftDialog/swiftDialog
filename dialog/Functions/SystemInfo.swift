//
//  SystemInfo.swift
//  Dialog
//
//  Created by Bart E Reardon on 17/4/2024.
//

import Foundation
import SystemConfiguration

public var consoleUserInfo: (username: String, userID: String) {
    // We need the console user, not the process owner so NSUserName() won't work for our needs when outset runs as root
    var uid: uid_t = 0
    if let consoleUser = SCDynamicStoreCopyConsoleUser(nil, &uid, nil) as? String {
        return (consoleUser, "\(uid)")
    } else {
        return ("", "")
    }
}

public var osVersion: String {
    // Returns the OS version
    let osVersion = ProcessInfo().operatingSystemVersion
    let version = "\(osVersion.majorVersion).\(osVersion.minorVersion).\(osVersion.patchVersion)"
    return version
}

public var osBuildVersion: String {
    // Returns the current OS build from sysctl
    var size = 0
    sysctlbyname("kern.osversion", nil, &size, nil, 0)
    var osversion = [CChar](repeating: 0, count: size)
    sysctlbyname("kern.osversion", &osversion, &size, nil, 0)
    return String(cString: osversion)

}

public var deviceSerialNumber: String {
    // Returns the current devices serial number
    let platformExpert = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice") )
      guard platformExpert > 0 else {
        return "Serial Unknown"
      }
      guard let serialNumber = (IORegistryEntryCreateCFProperty(platformExpert, kIOPlatformSerialNumberKey as CFString, kCFAllocatorDefault, 0).takeUnretainedValue() as? String)?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines) else {
        return "Serial Unknown"
      }
      IOObjectRelease(platformExpert)
      return serialNumber
}

public var marketingModel: String {
    return !marketingModelARM.isEmpty ? marketingModelARM : marketingModelIntel
}

public var marketingModelARM: String {
    let appleSiliconProduct = IORegistryEntryFromPath(kIOMainPortDefault, "IOService:/AppleARMPE/product")
        let cfKeyValue = IORegistryEntryCreateCFProperty(appleSiliconProduct, "product-description" as CFString, kCFAllocatorDefault, 0)
        IOObjectRelease(appleSiliconProduct)
        let keyValue: AnyObject? = cfKeyValue?.takeUnretainedValue()
        if keyValue != nil, let data = keyValue as? Data {
            return String(data: data, encoding: String.Encoding.utf8)?.trimmingCharacters(in: CharacterSet(["\0"])) ?? ""
        }
        return ""
}

public var marketingModelIntel: String {
    guard let locale = Locale.current.language.languageCode?.identifier else { return "en" }

    let modelIdentifier = deviceHardwareModel

    var path = "/System/Library/PrivateFrameworks/ServerInformation.framework/Versions/A/Resources/"
    path += locale + ".lproj"
    path += "/SIMachineAttributes.plist"

    if let fileData = FileManager.default.contents(atPath: path) {
        if let plistContents = try? PropertyListSerialization.propertyList(from: fileData, format: nil)
            as? [String: Any] {
            if let contents = plistContents[modelIdentifier] as? [String: Any],
               let localizable = contents["_LOCALIZABLE_"] as? [String: String] {
                let marketingModel = localizable["marketingModel"] ?? modelIdentifier
                return marketingModel
            }
        }
    }
    return modelIdentifier
}

public var deviceHardwareModel: String {
    // Returns the current devices hardware model from sysctl
    var size = 0
    sysctlbyname("hw.model", nil, &size, nil, 0)
    var model = [CChar](repeating: 0, count: size)
    sysctlbyname("hw.model", &model, &size, nil, 0)
    return String(cString: model)
}

public extension ProcessInfo {
    var osName: String {
        ProcessInfo.osName(majorVersion: self.operatingSystemVersion.majorVersion)
    }

    static func osName(majorVersion: Int) -> String {
        switch majorVersion {
        case 27: return "Golden Gate"
        case 26: return "Tahoe"
        case 15: return "Sequoia"
        case 14: return "Sonoma"
        case 13: return "Ventura"
        case 12: return "Monterey"
        case 11: return "Big Sur"
        default: return "macOS \(majorVersion)"
        }
    }
}

public extension ProcessInfo {
    var osVersionString: String {
        let version = self.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}

class PIDMonitor {
    private let pid: pid_t
    private var timer: DispatchSourceTimer?
    private let onExit: () -> Void
    
    init(pid: pid_t, checkInterval: TimeInterval = 1.0, onExit: @escaping () -> Void) {
        self.pid = pid
        self.onExit = onExit
        startMonitoring(interval: checkInterval)
    }
    
    private func startMonitoring(interval: TimeInterval) {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
        timer.schedule(deadline: .now(),
                       repeating: interval,
                       leeway: .milliseconds(200))
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.checkProcess()
        }
        self.timer = timer
        timer.resume()
    }
    
    private func checkProcess() {
        if kill(pid, 0) != 0 && errno == ESRCH {
            writeLog("💀 Process \(pid) is gone", logLevel: .debug)
            stopMonitoring()
            DispatchQueue.main.async { [onExit] in
                onExit()
            }
        }
    }
    
    func stopMonitoring() {
        timer?.cancel()
        timer = nil
    }
    
    deinit {
        stopMonitoring()
    }
}
