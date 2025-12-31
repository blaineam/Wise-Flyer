//
//  DeviceScale.swift
//  Shared
//
//  Device scale factor for UI scaling across different devices.
//

import UIKit

/// Helper for scaling UI based on device type
struct DeviceScale {
    static var factor: CGFloat {
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return 1.8
        } else if UIDevice.current.userInterfaceIdiom == .pad {
            return 1.5
        }
        return 1.0
    }
}
