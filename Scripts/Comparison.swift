// Regenerate the comparison from relative samples and two cropped status labels.
// Run from the project root. Scripts/comparison.sh pipes raw RGBA frames into FFmpeg.
import AppKit

typealias Interval = (Double, Double)
let end = 163.98
let samples = try String(contentsOfFile: "docs/skydive-samples.csv", encoding: .utf8)
    .split(separator: "\n").dropFirst().map { $0.split(separator: ",") }
func spans(_ id: String) -> [Interval] {
    var intervals = [Interval]()
    var start: Double?
    for row in samples where String(row[0]) == id {
        let seconds = Double(row[1])!
        if row[2] == "1" {
            if start == nil { start = seconds }
        } else if let a = start {
            intervals.append((a, seconds))
            start = nil
        }
    }
    if let a = start { intervals.append((a, end)) }
    return intervals
}

let rows: [(String, String, [Interval])] = [
    ("Hardware", "VideoToolbox  ·  硬件编码", spans("videotoolbox")),
    ("No recorder", "Skydive only  ·  无录屏", spans("no_recorder")),
    ("CPU", "libx264  ·  软件编码", spans("libx264"))
]
let W = 1440, H = 900
let white = NSColor.white
func ink(_ v: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat(v >> 8 & 255) / 255,
            blue: CGFloat(v & 255) / 255, alpha: 1)
}
let faint = ink(0x9fb2cd), cyan = ink(0x5fe5ed), coral = ink(0xff816e)
let icon = NSImage(contentsOfFile: "Brand/DiveRec.png")!
let hardware = NSImage(contentsOfFile: "docs/hardware.png")!
let cpu = NSImage(contentsOfFile: "docs/cpu.png")!

func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> NSRect {
    NSRect(x: x, y: Double(H) - y - h, width: w, height: h)
}
func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: NSColor, _ radius: Double = 0) {
    guard w > 0 else { return }
    fill.setFill()
    NSBezierPath(roundedRect: rect(x,y,w,h), xRadius: radius, yRadius: radius).fill()
}
func text(_ s: String, _ x: Double, _ y: Double, _ size: Double,
          _ color: NSColor = .white, _ weight: NSFont.Weight = .regular, right: Bool = false) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let t = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    let dim = t.size()
    t.draw(at: NSPoint(x: x - (right ? dim.width : 0), y: Double(H) - y - dim.height))
}

func render(_ elapsed: Double, poster: Bool) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: W * 4, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current?.imageInterpolation = .high
    box(0, 0, 1440, 900, ink(0x08142a))
    icon.draw(in: rect(60, 37, 76, 76))
    text("DiveRec", 149, 52, 36, white, .bold)
    text("MACOS   /   SINGLE-MAC TEST     •     2026.12", 1366, 64, 20, faint, .medium, right: true)
    text("When did Skydive show “Slow connection”?", 68, 142, 54, white, .bold)
    text("Three separate runs on the same Mac    /    同一台 Mac · 三次独立测试 · 弱网提示出现时间", 71, 221, 25, faint)
    let start = 389.0, width = 756.0
    let x = { (t: Double) in start + width * t / end }
    for tick in [0.0, 40, 80, 120, 163.98] {
        let label = tick == end ? "164s" : "\(Int(tick))s"
        text(label, x(tick) - 12, 298, 20, faint, .medium)
        box(x(tick),335,1,299,ink(0x2b3d57))
    }
    text("Banner time", 1366, 298, 20, faint, .medium, right: true)
    for (index,row) in rows.enumerated() {
        let y = 342.0 + Double(index) * 101
        text(row.0, 72, y, 31, white, .semibold)
        text(row.1, 72, y+43, 19, faint)
        box(start,y+20,width,24,ink(0x233550),6)
        box(start,y+20,x(elapsed)-start,24,ink(0x23687a),6)
        var sum = 0.0
        for (a,b) in row.2 where a < elapsed {
            let until = min(b,elapsed)
            box(x(a),y+19,x(until)-x(a),26,coral,4)
            sum += until-a
        }
        text(String(format: "%.1f s", sum), 1366, y+8, 37, sum > 0 ? coral : cyan, .bold, right: true)
    }
    box(x(elapsed)-1,335,3,302,white.withAlphaComponent(0.8))
    box(70,672,1300,106,ink(0x122440),20)
    text("Status at ~74s", 95, 693, 24, white, .semibold)
    text("实录截取 · 约第 74 秒", 95, 729, 18, faint)
    text("Hardware", 388, 711, 22, faint, .medium)
    hardware.draw(in: rect(525,698,295,52))
    text("CPU", 978, 711, 22, faint, .medium)
    cpu.draw(in: rect(1051,698,205,52))
    text("Banner visibility only. One run per setup. No network latency measurements.", 71, 805, 22, faint)
    text("每种条件仅测一次，提示时长不等于掉线时长，不能据此确定原因。", 71, 839, 20, faint)
    NSGraphicsContext.restoreGraphicsState()
    if poster {
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/comparison.png"))
    } else {
        FileHandle.standardOutput.write(Data(bytes: bitmap.bitmapData!, count: W * H * 4))
    }
}
try render(end, poster: true)
if !CommandLine.arguments.contains("--poster") {
    for frame in 0..<300 {
        let elapsed = max(0, min(end, (Double(frame)-8) / 240 * end))
        try autoreleasepool { try render(elapsed, poster: false) }
    }
}
