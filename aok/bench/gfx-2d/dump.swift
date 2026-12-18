// dump.swift MOVIE FROM_S N OUT_DIR -- N consecutive frames from FROM_S, the top-left 400x200 px, as PNGs
import AVFoundation; import CoreImage; import Foundation
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1])); let from = Double(a[2])!; let n = Int(a[3])!
let r = try! AVAssetReader(asset: asset)
let o = AVAssetReaderTrackOutput(track: asset.tracks(withMediaType: .video)[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
r.add(o); r.startReading(); let ctx = CIContext(); var k = 0
while let sb = o.copyNextSampleBuffer(), k < n {
    let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds; if t < from { continue }
    let img = CIImage(cvPixelBuffer: CMSampleBufferGetImageBuffer(sb)!)
    let h = img.extent.height
    let crop = img.cropped(to: CGRect(x: 0, y: h - 760, width: 120, height: 100))
    try! ctx.writePNGRepresentation(of: crop, to: URL(fileURLWithPath: String(format: "%@/f%03d-%.3f.png", a[4], k, t)), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    k += 1
}
