import AppKit
import EPaper

let page = Page { area in
    let text = NSAttributedString(string: "Hello from Swift", attributes: [.font: NSFont.systemFont(ofSize: 32, weight: .bold)])
    let size = text.size()
    text.draw(at: NSPoint(x: (area.width - size.width) / 2, y: (area.height - size.height) / 2))
}
let display = try EPaper()
try display.show(page)
try display.sleep()
