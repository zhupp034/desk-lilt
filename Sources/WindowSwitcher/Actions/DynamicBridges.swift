import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

private struct LegacyProcessSerialNumber {
    var highLongOfPSN: UInt32 = 0
    var lowLongOfPSN: UInt32 = 0
}

struct DynamicBridges: @unchecked Sendable {
    typealias AXUIElementGetWindowFn = @convention(c) (
        AXUIElement,
        UnsafeMutablePointer<CGWindowID>
    ) -> AXError

    typealias GetProcessForPIDFn = @convention(c) (
        pid_t,
        UnsafeMutableRawPointer
    ) -> OSStatus

    typealias SLPSSetFrontProcessWithOptionsFn = @convention(c) (
        UnsafeMutableRawPointer,
        UInt32,
        UInt32
    ) -> CGError

    typealias SLPSPostEventRecordToFn = @convention(c) (
        UnsafeMutableRawPointer,
        UnsafeMutablePointer<UInt8>
    ) -> CGError

    let axUIElementGetWindow: AXUIElementGetWindowFn?
    let getProcessForPID: GetProcessForPIDFn?
    let slpsSetFrontProcessWithOptions: SLPSSetFrontProcessWithOptionsFn?
    let slpsPostEventRecordTo: SLPSPostEventRecordToFn?

    static let shared = DynamicBridges()

    private init() {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

        if let sym = dlsym(rtldDefault, "_AXUIElementGetWindow") {
            axUIElementGetWindow = unsafeBitCast(sym, to: AXUIElementGetWindowFn.self)
        } else {
            axUIElementGetWindow = nil
        }

        if let sym = dlsym(rtldDefault, "GetProcessForPID") {
            getProcessForPID = unsafeBitCast(sym, to: GetProcessForPIDFn.self)
        } else {
            getProcessForPID = nil
        }

        if let sym = dlsym(rtldDefault, "_SLPSSetFrontProcessWithOptions")
            ?? skyLight.flatMap({ dlsym($0, "_SLPSSetFrontProcessWithOptions") })
        {
            slpsSetFrontProcessWithOptions = unsafeBitCast(sym, to: SLPSSetFrontProcessWithOptionsFn.self)
        } else {
            slpsSetFrontProcessWithOptions = nil
        }

        if let sym = dlsym(rtldDefault, "SLPSPostEventRecordTo")
            ?? skyLight.flatMap({ dlsym($0, "SLPSPostEventRecordTo") })
        {
            slpsPostEventRecordTo = unsafeBitCast(sym, to: SLPSPostEventRecordToFn.self)
        } else {
            slpsPostEventRecordTo = nil
        }
    }

    static func resolveCGWindowID(for axWindow: AXUIElement) -> UInt32? {
        guard let fn = DynamicBridges.shared.axUIElementGetWindow else { return nil }
        var windowID: CGWindowID = 0
        guard fn(axWindow, &windowID) == .success, windowID != 0 else {
            return nil
        }
        return windowID
    }

    static func activateViaSkyLightIfAvailable(
        pid: Int32,
        cgWindowID: UInt32?,
        getPSN: DynamicBridges.GetProcessForPIDFn?,
        setFront: DynamicBridges.SLPSSetFrontProcessWithOptionsFn?,
        postEvent: DynamicBridges.SLPSPostEventRecordToFn?
    ) -> Bool {
        guard let wid = cgWindowID, let getPSN, let setFront, let postEvent else { return false }
        var psn = LegacyProcessSerialNumber()
        return withUnsafeMutablePointer(to: &psn) { psnPtr -> Bool in
            let rawPSN = UnsafeMutableRawPointer(psnPtr)
            guard getPSN(pid, rawPSN) == noErr else {
                return false
            }

            // 0x200 = kCPSUserGenerated: brings ONLY this window forward and switches to its Space if needed.
            let frontResult = setFront(rawPSN, wid, 0x200)
            guard frontResult == .success else {
                return false
            }

            return postSkyLightFocusEvents(rawPSN: rawPSN, wid: wid, postEvent: postEvent)
        }
    }

    /// Sends the AltTab/SkyLight focus event pair so multi-window Chromium/Electron/AppKit windows
    /// reliably receive keyboard focus after being raised.
    private static func postSkyLightFocusEvents(
        rawPSN: UnsafeMutableRawPointer,
        wid: UInt32,
        postEvent: DynamicBridges.SLPSPostEventRecordToFn
    ) -> Bool {
        var bytes1 = [UInt8](repeating: 0, count: 0xF8)
        bytes1[0x04] = 0xF8
        bytes1[0x08] = 0x01
        bytes1[0x3A] = 0x10

        var bytes2 = [UInt8](repeating: 0, count: 0xF8)
        bytes2[0x04] = 0xF8
        bytes2[0x08] = 0x02
        bytes2[0x3A] = 0x10

        var littleEndianWID = wid.littleEndian
        withUnsafeBytes(of: &littleEndianWID) { raw in
            for i in 0..<4 {
                bytes1[0x3C + i] = raw[i]
                bytes2[0x3C + i] = raw[i]
            }
        }

        for i in 0x20..<0x30 {
            bytes1[i] = 0xFF
            bytes2[i] = 0xFF
        }

        let first = bytes1.withUnsafeMutableBufferPointer { postEvent(rawPSN, $0.baseAddress!) }
        let second = bytes2.withUnsafeMutableBufferPointer { postEvent(rawPSN, $0.baseAddress!) }
        return first == .success && second == .success
    }
}
