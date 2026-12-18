// ipadrec.swift SERIAL SECONDS OUT.mov -- record a USB-connected iPad's screen, as QuickTime does: CoreMediaIO's
// screen-capture devices turned on, then the AVCaptureDevice whose unique ID is the device's serial.
import AVFoundation
import CoreMediaIO
import Foundation
let a = CommandLine.arguments
var prop = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
    mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
var allow: UInt32 = 1
CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &prop, 0, nil, UInt32(MemoryLayout<UInt32>.size), &allow)
var dev: AVCaptureDevice? = nil
for _ in 0..<120 {
    let s = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: nil, position: .unspecified)
    for d in s.devices { if d.localizedName == a[1] || d.uniqueID == a[1] { dev = d } }
    if dev != nil { break }
    RunLoop.current.run(until: Date().addingTimeInterval(0.25))
}
guard let d = dev else {
    print("IPADREC no such device; seen:", AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: nil, position: .unspecified).devices.map { "\($0.localizedName) \($0.uniqueID)" })
    exit(1)
}
print("IPADREC device \(d.localizedName) authorized=\(AVCaptureDevice.authorizationStatus(for: .video).rawValue)")
let session = AVCaptureSession()
let input = try! AVCaptureDeviceInput(device: d)
session.addInput(input)
let out = AVCaptureMovieFileOutput()
session.addOutput(out)
session.startRunning()
class Del: NSObject, AVCaptureFileOutputRecordingDelegate {
    var done = false
    func fileOutput(_ o: AVCaptureFileOutput, didFinishRecordingTo u: URL, from c: [AVCaptureConnection], error: Error?) {
        print("IPADREC finished \(u.path) \(error.map { "\($0)" } ?? "")"); done = true
    }
}
let del = Del()
let url = URL(fileURLWithPath: a[3]); try? FileManager.default.removeItem(at: url)
RunLoop.current.run(until: Date().addingTimeInterval(1.0))
out.startRecording(to: url, recordingDelegate: del)
RunLoop.current.run(until: Date().addingTimeInterval(Double(a[2])!))
out.stopRecording()
while !del.done { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
session.stopRunning()
