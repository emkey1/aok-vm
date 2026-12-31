// spot FILM OUTDIR: for the nine places of testPointer, the frame in which a 240-pixel square around each differs
// most from the film's last frame, as a PNG, and how long it differed
import AVFoundation
import AppKit
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let track = asset.tracks(withMediaType: .video)[0]
func read(_ f: (Double, CVPixelBuffer) -> Void) {
    let r = try! AVAssetReader(asset: asset)
    let o = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    r.add(o); r.startReading()
    while let s = o.copyNextSampleBuffer() { if let p = CMSampleBufferGetImageBuffer(s) { f(CMSampleBufferGetPresentationTimeStamp(s).seconds, p) } }
}
let N = 240
func square(_ p: CVPixelBuffer, _ i: Int) -> [UInt8] {
    CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
    let w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p), b = CVPixelBufferGetBytesPerRow(p)
    let x0 = Int(Double(w) * (0.3 + 0.2 * Double(i % 3))) - N/2, y0 = Int(Double(h) * (0.3 + 0.2 * Double(i / 3))) - N/2
    let d = CVPixelBufferGetBaseAddress(p)!.assumingMemoryBound(to: UInt8.self)
    var o = [UInt8](); o.reserveCapacity(N*N*4)
    for y in y0..<y0+N { o += UnsafeBufferPointer(start: d + y*b + x0*4, count: N*4) }
    return o
}
var last: [[UInt8]] = [], times: [Double] = []
read { t, p in last = (0..<9).map { square(p, $0) }; times.append(t) }
let start = times.last! - (a.count > 3 ? Double(a[3])! : 62)
var best = [(Int, Double, [UInt8])](repeating: (0, 0, []), count: 9), seen = [[Double]](repeating: [], count: 9)
read { t, p in
    if t < start { return }
    for i in 0..<9 {
        let s = square(p, i); var n = 0
        for k in stride(from: 0, to: s.count, by: 4) where abs(Int(s[k+1]) - Int(last[i][k+1])) > 40 { n += 1 }
        if n > 20 { seen[i].append(t) }
        if n > best[i].0 { best[i] = (n, t, s) }
    }
}
print("frames \(times.count), \(times.last!) s")
for i in 0..<9 {
    print(String(format: "place %d: %d px differ at most, at %.2f s; differs in %d frames, %.2f-%.2f s", i, best[i].0, best[i].1, seen[i].count, seen[i].first ?? 0, seen[i].last ?? 0))
    if best[i].2.isEmpty { continue }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: N, pixelsHigh: N, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: N*4, bitsPerPixel: 32)!
    for k in stride(from: 0, to: N*N*4, by: 4) { let s = best[i].2; rep.bitmapData![k] = s[k+2]; rep.bitmapData![k+1] = s[k+1]; rep.bitmapData![k+2] = s[k]; rep.bitmapData![k+3] = 255 }
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2] + "/spot\(i).png"))
}
