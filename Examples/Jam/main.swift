import AppKit
import EPaper

// jam [rounds] [pushes]   0 pushes uses the maker's quick refresh
// jam frames DIRECTORY    writes pictures instead of playing
let arguments = CommandLine.arguments.dropFirst()
let scene = Scene()

if arguments.first == "frames", let directory = arguments.last {
    for number in 0..<Int(Scene.length * 10) {
        let page = scene.page(at: Double(number) / 10)
        var file = Data("P5 \(Page.width) \(Page.height) 255\n".utf8)
        for y in 0..<Page.height { for x in 0..<Page.width { file.append(page[x, y] ? 0 : 255) } }
        try file.write(to: URL(fileURLWithPath: directory).appendingPathComponent(String(format: "%03d.pgm", number)))
    }
    exit(0)
}

let rounds = min(max(arguments.first.flatMap { Int($0) } ?? 1, 1), 20)
let pushes = arguments.dropFirst().first.flatMap { Int($0) } ?? 0
let refresh: EPaper.Refresh = pushes > 0 ? .fast(pushes: pushes) : .quick

// Control-C or a closed terminal ends the round early, but never without the clean last page.
let stopped = Flag(raisedBy: [SIGINT, SIGTERM, SIGHUP])

let display = try EPaper()
let clock = ContinuousClock()
for round in 1...rounds where !stopped.isRaised {
    try display.show(scene.page(at: 0), .full)
    let start = clock.now
    var count = 0
    while !stopped.isRaised {
        let time = start.duration(to: clock.now) / .seconds(1)
        guard time < Scene.length else { break }
        try display.show(scene.page(at: time), refresh)
        count += 1
    }
    let seconds = start.duration(to: clock.now) / .seconds(1)
    print(String(format: "round %d: %d pictures, %.1f per second", round, count, Double(count) / seconds))
}
try display.show(scene.page(at: 9.6), .full)
try display.sleep()
