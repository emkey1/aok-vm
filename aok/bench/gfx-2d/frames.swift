// frames.swift MOVIE [SKIP_S] -- distinct frames in a screen recording: how often the picture changed.
// Prints the distinct-frame rate over the movie (after SKIP_S seconds) and the spread of the gaps between changes.
import AVFoundation
import Foundation
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let skip = CommandLine.arguments.count > 2 ? Double(CommandLine.arguments[2])! : 0
// REGION x0,y0,x1,y1 in pixels from the top left: only changes there count (the counter, not the cursor)
let reg = CommandLine.arguments.count > 3 ? CommandLine.arguments[3].split(separator: ",").map { Int($0)! } : [0, 0, 1 << 30, 1 << 30]
let asset = AVURLAsset(url: url)
let track = asset.tracks(withMediaType: .video)[0]
let reader = try! AVAssetReader(asset: asset)
let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
reader.add(out); reader.startReading()
var prev: [UInt8]? = nil; var changes: [Double] = []; var total = 0; var first = -1.0; var last = 0.0
while let sb = out.copyNextSampleBuffer() {
    guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
    let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds
    if t < skip { continue }
    if first < 0 { first = t }; last = t; total += 1
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb), bpr = CVPixelBufferGetBytesPerRow(pb)
    let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
    var cur = [UInt8](repeating: 0, count: 3 * (w / 2 + 1) * (h / 2 + 1))
    var k = 0
    for y in stride(from: max(0, reg[1]), to: min(h - 1, reg[3]), by: 2) { for x in stride(from: max(0, reg[0]), to: min(w - 1, reg[2]), by: 2) {
        let p = base + y * bpr + x * 4; cur[k] = p[0]; cur[k + 1] = p[1]; cur[k + 2] = p[2]; k += 3 } }
    CVPixelBufferUnlockBaseAddress(pb, .readOnly)
    if let pv = prev {
        var n = 0
        // a pixel changed when any of its channels moved by more than 40
        for i in stride(from: 0, to: min(k, pv.count), by: 3) where max(abs(Int(cur[i]) - Int(pv[i])), abs(Int(cur[i + 1]) - Int(pv[i + 1])), abs(Int(cur[i + 2]) - Int(pv[i + 2]))) > 40 { n += 1 }
        if n > 4 { changes.append(t) }
    }
    prev = cur
}
let span = last - first
var gaps = zip(changes.dropFirst(), changes).map { ($0 - $1) * 1000 }.sorted()
func pct(_ p: Double) -> String { gaps.isEmpty ? "-" : String(format: "%.1f", gaps[min(gaps.count - 1, Int(Double(gaps.count) * p))]) }
print(String(format: "FRAMES movie %d samples over %.2f s (%.1f/s); picture changed %d times: %.1f changes/s; gap ms p10 %@ p50 %@ p90 %@",
             total, span, Double(total) / span, changes.count, Double(changes.count) / span, pct(0.1), pct(0.5), pct(0.9)))
