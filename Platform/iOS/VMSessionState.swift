//
// Copyright © 2022 osy. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import Foundation
import AVFAudio
import SwiftUI

/// Represents the UI state for a single VM session.
@MainActor class VMSessionState: NSObject, ObservableObject {
    struct ID: Hashable, Codable {
        private var id = UUID()
    }

    struct WindowID: Hashable, Codable {
        private var id = UUID()
    }

    struct GlobalWindowID: Hashable, Codable {
        private(set) var sessionID: VMSessionState.ID
        private(set) var windowID: VMSessionState.WindowID
    }

    static private(set) var allActiveSessions: [ID: VMSessionState] = [:]

    let id: ID = ID()

    let vm: any UTMSpiceVirtualMachine

    var qemuConfig: UTMQemuConfiguration {
        vm.config
    }
    
    @Published var vmState: UTMVirtualMachineState = .stopped
    
    @Published var nonfatalError: String?

    @Published var fatalError: String?

    @Published var primaryInput: CSInput?
    
    #if WITH_USB
    private var primaryUsbManager: CSUSBManager?
    
    private var usbManagerQueue = DispatchQueue(label: "USB Manager Queue", qos: .utility)
    
    @Published var mostRecentConnectedDevice: CSUSBDevice?
    
    @Published var allUsbDevices: [CSUSBDevice] = []
    
    @Published var connectedUsbDevices: [CSUSBDevice] = []
    #endif
    
    @Published var isUsbBusy: Bool = false
    
    @Published var devices: [VMWindowState.Device] = []
    
    @Published var windows: [GlobalWindowID] = []

    @Published var primaryWindow: WindowID?

    @Published var activeWindow: WindowID?

    @Published var windowDeviceMap: [WindowID: VMWindowState.Device] = [:]

    @Published var externalWindowBinding: Binding<VMWindowState>?
    
    @Published var hasShownMemoryWarning: Bool = false

    @Published var isDynamicResolutionSupported: Bool = false

    private var hasAutosave: Bool = false

    /// AOK VM: the app is in the background (between didEnterBackground and didEnterForeground).
    private var isInBackground: Bool = false

    /// AOK VM: the VM was paused to be saved as the app went to the background, and is to be resumed when it
    /// comes back.
    private var isPausedForBackground: Bool = false

    private var backgroundTask: UIBackgroundTaskIdentifier?

    init(for vm: any UTMSpiceVirtualMachine) {
        self.vm = vm
        super.init()
        vm.delegate = self
        vm.ioServiceDelegate = self
    }

    func newWindow() -> GlobalWindowID {
        GlobalWindowID(sessionID: id, windowID: WindowID())
    }

    func registerWindow(_ window: WindowID, isExternal: Bool = false) {
        let globalWindow = GlobalWindowID(sessionID: id, windowID: window)
        windows.append(globalWindow)
        if !isExternal, primaryWindow == nil {
            primaryWindow = window
        }
        if !isExternal, activeWindow == nil {
            activeWindow = window
        }
        assignDefaultDisplay(for: window, isExternal: isExternal)
    }
    
    func removeWindow(_ window: WindowID) {
        let globalWindow = GlobalWindowID(sessionID: id, windowID: window)
        windows.removeAll { $0 == globalWindow }
        if primaryWindow == window {
            primaryWindow = windows.first?.windowID
        }
        if activeWindow == window {
            // an external display shows no alerts
            activeWindow = windows.first(where: { $0.windowID != externalWindowBinding?.wrappedValue.id })?.windowID
        }
        windowDeviceMap.removeValue(forKey: window)
    }
    
    private func assignDefaultDisplay(for window: WindowID, isExternal: Bool) {
        // default first to next GUI, then to next serial
        let filtered = devices.filter {
            if case .display(_, _) = $0 {
                return true
            } else {
                return false
            }
        }
        for device in filtered {
            if !windowDeviceMap.values.contains(device) {
                windowDeviceMap[window] = device
                return
            }
        }
        if isExternal {
            return // no serial device for external display
        }
        for device in devices {
            if !windowDeviceMap.values.contains(device) {
                windowDeviceMap[window] = device
                return
            }
        }
    }
}

extension VMSessionState: UTMVirtualMachineDelegate {
    nonisolated func virtualMachine(_ vm: any UTMVirtualMachine, didTransitionToState state: UTMVirtualMachineState) {
        Task { @MainActor in
            vmState = state
            if state == .stopped {
                #if WITH_USB
                clearDevices()
                #endif
            }
        }
    }
    
    nonisolated func virtualMachine(_ vm: any UTMVirtualMachine, didErrorWithMessage message: String) {
        Task { @MainActor in
            nonfatalError = message
        }
    }
    
    nonisolated func virtualMachine(_ vm: any UTMVirtualMachine, didCompleteInstallation success: Bool) {
        
    }
    
    nonisolated func virtualMachine(_ vm: any UTMVirtualMachine, didUpdateInstallationProgress progress: Double) {
        
    }
}

extension VMSessionState: UTMSpiceIODelegate {
    nonisolated func spiceDidCreateInput(_ input: CSInput) {
        Task { @MainActor in
            guard primaryInput == nil else {
                return
            }
            primaryInput = input
        }
    }
    
    nonisolated func spiceDidDestroyInput(_ input: CSInput) {
        Task { @MainActor in
            guard primaryInput == input else {
                return
            }
            primaryInput = nil
        }
    }
    
    nonisolated func spiceDidCreateDisplay(_ display: CSDisplay) {
        Task { @MainActor in
            assert(display.monitorID < qemuConfig.displays.count)
            let device = VMWindowState.Device.display(display, display.monitorID)
            devices.append(device)
            // associate with the next available window
            for window in windows {
                let windowId = window.windowID
                if windowDeviceMap[windowId] == nil {
                    if windowId == primaryWindow && !display.isPrimaryDisplay {
                        // prefer the primary display for the primary window
                        continue
                    }
                    if windowId != primaryWindow && display.isPrimaryDisplay {
                        // don't assign primary display to non-primary window either
                        continue
                    }
                    windowDeviceMap[windowId] = device
                }
            }
        }
    }
    
    nonisolated func spiceDidDestroyDisplay(_ display: CSDisplay) {
        Task { @MainActor in
            let device = VMWindowState.Device.display(display, display.monitorID)
            devices.removeAll { $0 == device }
            for window in windows {
                let windowId = window.windowID
                if windowDeviceMap[windowId] == device {
                    windowDeviceMap[windowId] = nil
                }
            }
        }
    }
    
    nonisolated func spiceDidUpdateDisplay(_ display: CSDisplay) {
        // nothing to do
    }
    
    nonisolated private func configIdForSerial(_ serial: CSPort) -> Int? {
        let prefix = "com.utmapp.terminal."
        guard serial.name?.hasPrefix(prefix) ?? false else {
            return nil
        }
        return Int(serial.name!.dropFirst(prefix.count))
    }
    
    nonisolated func spiceDidCreateSerial(_ serial: CSPort) {
        Task { @MainActor in
            guard let id = configIdForSerial(serial) else {
                logger.error("cannot setup window for serial '\(serial.name ?? "(null)")'")
                return
            }
            let device = VMWindowState.Device.serial(serial, id)
            assert(id < qemuConfig.serials.count)
            assert(qemuConfig.serials[id].mode == .builtin && qemuConfig.serials[id].terminal != nil)
            devices.append(device)
            // associate with the next available window
            for window in windows {
                let windowId = window.windowID
                if windowDeviceMap[windowId] == nil {
                    if windowId == primaryWindow && !qemuConfig.displays.isEmpty {
                        // prefer a GUI display over console for primary if both are available
                        continue
                    }
                    if windowId == externalWindowBinding?.wrappedValue.id {
                        // do not set serial with external display
                        continue
                    }
                    windowDeviceMap[windowId] = device
                }
            }
        }
    }
    
    nonisolated func spiceDidDestroySerial(_ serial: CSPort) {
        Task { @MainActor in
            guard let id = configIdForSerial(serial) else {
                return
            }
            let device = VMWindowState.Device.serial(serial, id)
            devices.removeAll { $0 == device }
            for window in windows {
                let windowId = window.windowID
                if windowDeviceMap[windowId] == device {
                    windowDeviceMap[windowId] = nil
                }
            }
        }
    }
    
    #if WITH_USB
    nonisolated func spiceDidChangeUsbManager(_ usbManager: CSUSBManager?) {
        Task { @MainActor in
            primaryUsbManager?.delegate = nil
            primaryUsbManager = usbManager
            usbManager?.delegate = self
            refreshDevices()
        }
    }
    #endif

    nonisolated func spiceDynamicResolutionSupportDidChange(_ supported: Bool) {
        Task { @MainActor in
            isDynamicResolutionSupported = supported
        }
    }

    nonisolated func spiceDidDisconnect() {
        Task { @MainActor in
            fatalError = NSLocalizedString("Connection to the server was lost.", comment: "VMSessionState")
        }
    }
}

#if WITH_USB
extension VMSessionState: CSUSBManagerDelegate {
    nonisolated func spiceUsbManager(_ usbManager: CSUSBManager, deviceError error: String, for device: CSUSBDevice) {
        Task { @MainActor in
            nonfatalError = error
            refreshDevices()
        }
    }
    
    nonisolated func spiceUsbManager(_ usbManager: CSUSBManager, deviceAttached device: CSUSBDevice) {
        Task { @MainActor in
            if vmState == .started {
                mostRecentConnectedDevice = device
            }
            allUsbDevices.append(device)
        }
    }
    
    nonisolated func spiceUsbManager(_ usbManager: CSUSBManager, deviceRemoved device: CSUSBDevice) {
        Task { @MainActor in
            connectedUsbDevices.removeAll(where: { $0 == device })
            allUsbDevices.removeAll(where: { $0 == device })
        }
    }
    
    private func withUsbManagerSerialized<T>(_ task: @escaping () async throws -> T, onSuccess: @escaping @MainActor (T) -> Void = { _ in }, onError: @escaping @MainActor (Error) -> Void = { _ in }) {
        usbManagerQueue.async {
            let event = DispatchSemaphore(value: 0)
            Task.detached { [self] in
                await MainActor.run {
                    isUsbBusy = true
                }
                do {
                    let result = try await task()
                    await MainActor.run {
                        isUsbBusy = false
                        onSuccess(result)
                    }
                } catch {
                    await MainActor.run {
                        isUsbBusy = false
                        onError(error)
                    }
                }
                event.signal()
            }
            event.wait()
        }
    }
    
    func refreshDevices() {
        guard let usbManager = self.primaryUsbManager else {
            logger.error("no usb manager connected")
            return
        }
        withUsbManagerSerialized {
            let devices = usbManager.usbDevices
            for device in devices {
                let name = device.name // cache descriptor read
                logger.debug("found device: \(name ?? "(unknown)")")
            }
            return devices
        } onSuccess: { devices in
            self.allUsbDevices = devices
        }
    }
    
    func connectDevice(_ usbDevice: CSUSBDevice) {
        guard let usbManager = self.primaryUsbManager else {
            logger.error("no usb manager connected")
            return
        }
        guard !connectedUsbDevices.contains(usbDevice) else {
            logger.warning("connecting a device that is already connected")
            return
        }
        withUsbManagerSerialized {
            try await usbManager.connectUsbDevice(usbDevice)
        } onSuccess: {
            self.connectedUsbDevices.append(usbDevice)
        } onError: { error in
            self.nonfatalError = error.localizedDescription
        }
    }
    
    func disconnectDevice(_ usbDevice: CSUSBDevice) {
        guard let usbManager = self.primaryUsbManager else {
            logger.error("no usb manager connected")
            return
        }
        guard usbManager.isUsbDeviceConnected(usbDevice) else {
            logger.warning("disconnecting a device that is not connected")
            return
        }
        withUsbManagerSerialized {
            self.connectedUsbDevices.removeAll(where: { $0 == usbDevice })
            try await usbManager.disconnectUsbDevice(usbDevice)
        } onError: { error in
            self.nonfatalError = error.localizedDescription
        }
    }
    
    private func clearDevices() {
        Task { @MainActor in
            connectedUsbDevices.removeAll()
            allUsbDevices.removeAll()
        }
    }
}
#endif

extension VMSessionState {
    private var shouldRunInBackground: Bool {
        UserDefaults.standard.bool(forKey: "RunInBackground")
    }

    private var shouldAutosaveBackground: Bool {
        UserDefaults.standard.bool(forKey: "AutosaveBackground")
    }

    func start(options: UTMVirtualMachineStartOptions = []) {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            let preferDeviceMicrophone = UserDefaults.standard.bool(forKey: "PreferDeviceMicrophone")
            var options: AVAudioSession.CategoryOptions = [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP, .allowAirPlay]
            if !preferDeviceMicrophone {
                options.insert(.allowBluetooth)
            }
            try audioSession.setCategory(.playAndRecord, options: options)
            try audioSession.setActive(true)
        } catch {
            logger.warning("Error starting audio session: \(error.localizedDescription)")
        }
        Self.allActiveSessions[id] = self
        showWindow()
        if vm.state == .paused {
            vm.requestVmResume()
        } else {
            vm.requestVmStart(options: options)
        }
        #if !os(visionOS) && !WITH_LOCATION_BACKGROUND
        if shouldRunInBackground {
            UNUserNotificationCenter.current().requestAuthorization(options: .alert) { granted, _ in
                if !granted {
                    logger.error("Failed to authorize notifications.")
                }
            }
        }
        #endif
    }

    func showWindow() {
        NotificationCenter.default.post(name: .vmSessionCreated, object: nil, userInfo: ["Session": self])
    }

    @objc private func suspend() {
        // dummy function for selector
    }
    
    func stop() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setActive(false)
        } catch {
            logger.warning("Error stopping audio session: \(error.localizedDescription)")
        }
        // tell other screens to shut down
        Self.allActiveSessions.removeValue(forKey: id)
        closeWindows()

        #if WITH_SOLO_VM
        // animate to home screen
        let app = UIApplication.shared
        app.performSelector(onMainThread: #selector(suspend), with: nil, waitUntilDone: true)
        
        // wait 2 seconds while app is going background
        Thread.sleep(forTimeInterval: 2)
        
        // exit app when app is in background
        _Exit(0)
        #endif
    }

    func closeWindows() {
        NotificationCenter.default.post(name: .vmSessionEnded, object: nil, userInfo: ["Session": self])
    }

    func powerDown(isKill: Bool = false) {
        Task {
            try? await vm.deleteSnapshot(name: nil)
            do {
                try await vm.stop(usingMethod: isKill ? .kill : .force)
            } catch {
                #if WITH_SOLO_VM
                // QEMU did not answer: it ends with the app
                logger.error("error stopping: \(error)")
                #else
                throw error
                #endif
            }
            self.stop()
        }
    }
    
    func pauseResume() {
        let shouldSaveState = !vm.isRunningAsDisposible
        if vm.state == .started {
            vm.requestVmPause(save: shouldSaveState)
        } else if vm.state == .paused {
            vm.requestVmResume()
        }
    }
    
    func reset() {
        vm.requestVmReset()
    }
    
    #if !WITH_REMOTE
    func sendKeys(keys: [QEMUKeyCode]) {
        Task {
            guard let monitor = await (vm as? UTMQemuVirtualMachine)?.monitor else {
                return
            }
            do {
                try await monitor.sendKeys(keys)
            } catch {
                self.nonfatalError = error.localizedDescription
            }
        }
    }
    #endif
    
    var shouldAutosaveLowMemory: Bool {
        UserDefaults.standard.bool(forKey: "AutosaveLowMemory")
    }

    /// AOK VM: the save made on a low-memory warning pauses the VM first and leaves it paused. A saved state is
    /// restored with the disk as it was when it was saved, and upstream saved and let the VM run on, so a VM that
    /// iOS then ended came back as it was at the warning, its disk too, losing all it wrote since (the background
    /// save had the same fault; see didEnterBackground). Paused, the save matches the disk until the VM runs
    /// again, and resuming it deletes the save (requestVmResume). A paused VM also stops adding to the memory
    /// pressure that brought the warning. Returns whether the VM was paused, and whether it was saved.
    func pauseAndSaveForLowMemory() async -> (paused: Bool, saved: Bool) {
        guard vmState == .started else {
            return (false, false)
        }
        logger.info("Pausing and saving VM state on low memory warning.")
        do {
            try await vm.pause()
        } catch {
            logger.error("error pausing on low memory: \(error)")
            return (false, false)
        }
        do {
            try await vm.saveSnapshot(name: nil)
            logger.info("Low memory save complete")
            return (true, true)
        } catch {
            logger.error("error saving on low memory: \(error)")
            return (true, false)
        }
    }
    
    func didEnterBackground() {
        #if !os(visionOS)
        logger.info("Entering background")
        isInBackground = true
        if vmState == .started && shouldRunInBackground {
            setGPUAllowed(false)
        }
        /*
         * AOK VM: a saved state is restored with the disk as it was when it was saved (QEMU's snapshot holds
         * both), so a VM that ran on after the save would, restored, lose all it wrote since: upstream saved
         * and let the VM run on, and a VM that ran an hour in the background and was then ended came back an
         * hour old, its disk too. So the VM is paused before it is saved and stays paused until the app comes
         * back; and with Run in Background on, when it is meant to run on, it is not saved at all (ended, it
         * starts again as after a power cut, with its disk as it last wrote it).
         *
         * Unless it is to run on, the VM is paused whether or not it is saved: iOS freezes the app in the
         * background, and a VM left running keeps its clock running through the freeze (QEMU's virtual clock
         * is the host's while the VM runs). Thawed, the guest sees that time pass at once, and a guest that
         * was timing a wait panics: Mac OS X on two CPUs, waiting for the other CPU in fpu_switch, stopped with
         * "System Failure: cpu=1; code=0000000A (Lock timeout)" as the app came back. A paused VM's clock
         * stops.
         */
        if shouldAutosaveBackground && vmState == .started && shouldRunInBackground {
            logger.info("Not saving a snapshot: the VM runs on in the background")
        } else if vmState == .started && !shouldRunInBackground && !shouldAutosaveBackground {
            logger.info("Pausing for the background")
            Task {
                do {
                    try await vm.pause()
                    self.isPausedForBackground = true
                } catch {
                    logger.error("error pausing: \(error)")
                }
                if !self.isInBackground {
                    self.resumeAfterBackground()
                }
            }
        } else if shouldAutosaveBackground && vmState == .started {
            logger.info("Pausing and saving snapshot")
            var task: UIBackgroundTaskIdentifier = .invalid
            task = UIApplication.shared.beginBackgroundTask {
                logger.info("Save snapshot task end")
                UIApplication.shared.endBackgroundTask(task)
                task = .invalid
            }
            Task {
                do {
                    try await vm.pause()
                    self.isPausedForBackground = true
                    try await vm.saveSnapshot(name: nil)
                    self.hasAutosave = true
                    logger.info("Save snapshot complete")
                } catch {
                    logger.error("error saving snapshot: \(error)")
                }
                // back already, while it was being saved
                if !self.isInBackground {
                    self.resumeAfterBackground()
                }
                UIApplication.shared.endBackgroundTask(task)
                task = .invalid
            }
        }
        #if !WITH_LOCATION_BACKGROUND
        if shouldRunInBackground && vmState == .started {
            backgroundTask = UIApplication.shared.beginBackgroundTask {
                logger.info("Background task ending")
                self.showBackgroundExpireNotification()
            }
        }
        #endif
        #endif
    }
    
    func didEnterForeground() {
        #if !os(visionOS)
        logger.info("Entering foreground!")
        isInBackground = false
        setGPUAllowed(true)
        if isPausedForBackground {
            // (a save still going on resumes the VM itself when it ends)
            if vmState == .paused {
                resumeAfterBackground()
            }
        } else if (hasAutosave && vmState == .started) {
            logger.info("Deleting snapshot")
            vm.requestVmDeleteState()
        }
        #if !WITH_LOCATION_BACKGROUND
        if let task = backgroundTask {
            UIApplication.shared.endBackgroundTask(task)
            backgroundTask = nil
            hideBackgroundExpireNotification()
        }
        #endif
        #endif
    }

    /// AOK VM: MoltenVK's background gate (MVKAOKGPUGate.h in AOK VM's MoltenVK). iOS refuses GPU work from an app
    /// in the background, and MoltenVK took the refusal for a lost GPU, so a Vulkan (venus) machine that ran on
    /// there hung for good. Closed, the gate holds its submissions until the app is back. A paused machine submits
    /// nothing, so only one that runs on closes it. Looked up at run time: the Vulkan loader opens MoltenVK only
    /// once a machine uses it (and not into the global namespace), and an older MoltenVK has no gate.
    private func setGPUAllowed(_ allowed: Bool) {
        guard let path = Bundle.main.privateFrameworksPath.map({ $0 + "/MoltenVK.framework/MoltenVK" }),
              let handle = dlopen(path, RTLD_NOLOAD | RTLD_LAZY) else {
            return
        }
        defer { dlclose(handle) }
        guard let sym = dlsym(handle, "mvkAOKSetGPUAllowed") else {
            return
        }
        typealias SetGPUAllowed = @convention(c) (Int32) -> Void
        unsafeBitCast(sym, to: SetGPUAllowed.self)(allowed ? 1 : 0)
        logger.debug("MoltenVK's GPU gate \(allowed ? "open" : "closed")")
    }

    /// AOK VM: the VM paused for the background runs again, and the state saved then, which it now runs past,
    /// is deleted (requestVmResume does both).
    private func resumeAfterBackground() {
        guard isPausedForBackground else {
            return
        }
        logger.info("Resuming after the background, and deleting the snapshot")
        isPausedForBackground = false
        hasAutosave = false
        vm.requestVmResume()
    }

    private func showBackgroundExpireNotification() {
        let content = UNMutableNotificationContent()
        content.title = NSLocalizedString("Background task is about to expire", comment: "VMSessionState")
        content.body = NSLocalizedString("Switch back to UTM to avoid termination.", comment: "VMSessionState")
        content.interruptionLevel = .timeSensitive
        let request = UNNotificationRequest(identifier: "BACKGROUND", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private func hideBackgroundExpireNotification() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["BACKGROUND"])
    }
}

extension Notification.Name {
    static let vmSessionCreated = Self("VMSessionCreated")
    static let vmSessionEnded = Self("VMSessionEnded")
}
