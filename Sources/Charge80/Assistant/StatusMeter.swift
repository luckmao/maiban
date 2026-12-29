import AppKit
import Combine

/// Use the existing numeric status item for the optional two-line display.
/// Its width is stable as network rates change, avoiding jumps in other items.
@MainActor
final class StatusMeter {
    private let item: NSStatusItem
    private let model: ChargeModel
    private let monitor: DeviceMonitor
    private var metric: MenuMetric?
    private var observers = Set<AnyCancellable>()

    init(item:NSStatusItem, model:ChargeModel, monitor:DeviceMonitor, defaults:UserDefaults) {
        self.item = item
        self.model = model
        self.monitor = monitor
        let changes = NotificationCenter.default.publisher(for:UserDefaults.didChangeNotification)
        changes.map { _ in () }.prepend(()).receive(on:RunLoop.main)
            .map { MenuMetric(rawValue:defaults.string(forKey:"menuMetric") ?? "") ?? .cpu }
            .removeDuplicates()
            .sink { [weak self] choice in
                guard let self else { return }
                self.metric = choice
                self.monitor.displayRates(choice == .activity)
                self.update()
            }.store(in:&observers)
        model.objectWillChange.receive(on:RunLoop.main).sink { [weak self] in
            guard let self, self.metric != .activity else { return }
            self.update()
        }.store(in:&observers)
        monitor.$samples.sink { [weak self] samples in
            guard let self, self.metric == .activity else { return }
            self.drawRates(samples.last)
        }.store(in:&observers)
    }

    private func update() {
        guard let button = item.button, let metric else { return }
        button.setAccessibilityLabel(metric.rawValue)
        if metric == .activity {
            drawRates(monitor.current)
            return
        }
        let text = metric.title(percent:model.percent,sample:model.latest)
        guard button.title != text || button.image != nil else { return }
        let font = NSFont.monospacedDigitSystemFont(ofSize:13,weight:.regular)
        button.font = font
        button.image = nil
        button.imagePosition = .noImage
        button.title = text
        button.setAccessibilityValue(text)
        button.toolTip = "\(metric.rawValue)  ·  点按展开麦伴"
        let minimum: CGFloat = metric == .none ? 31 : 67
        item.length = max(minimum,ceil((text as NSString).size(withAttributes:[.font:font]).width))
    }

    private func drawRates(_ sample: MachineSample?) {
        guard let button = item.button else { return }
        let image = Self.activityImage(sample)
        if item.length != image.size.width { item.length = image.size.width }
        button.title = ""
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.image = image
        button.toolTip = image.accessibilityDescription
        button.setAccessibilityValue(image.accessibilityDescription)
    }

    static func activityImage(_ sample: MachineSample?) -> NSImage {
        let cpu = sample?.cpu.map { "\(Int(($0.total*100).rounded()))%" } ?? "—"
        let up = NetworkRate.text(sample?.network?.up)
        let down = NetworkRate.text(sample?.network?.down)
        let image = NSImage(size:NSSize(width:90,height:22),flipped:true) { _ in
            func draw(_ text:String, _ area:CGRect, _ size:CGFloat, centered:Bool = false) {
                let font = NSFont.monospacedDigitSystemFont(ofSize:size,weight:.semibold)
                let line = NSAttributedString(string:text,attributes:[.font:font,.foregroundColor:NSColor.black])
                let width = line.size().width
                let scale = min(1,area.width/max(width,1))
                NSGraphicsContext.saveGraphicsState()
                if let g = NSGraphicsContext.current?.cgContext {
                    g.translateBy(x:centered ? area.midX - width * scale / 2 : area.minX,
                                  y:area.midY - line.size().height/2)
                    g.scaleBy(x:scale,y:1)
                    line.draw(at:.zero)
                }
                NSGraphicsContext.restoreGraphicsState()
            }
            draw(cpu,CGRect(x:0,y:0,width:27,height:11),10.5,centered:true)
            draw("CPU",CGRect(x:0,y:11,width:27,height:10),8.5,centered:true)
            NSColor.black.withAlphaComponent(0.55).setFill()
            NSRect(x:30,y:2,width:1,height:18).fill()
            draw("↑ " + up,CGRect(x:34,y:0,width:56,height:11),9)
            draw("↓ " + down,CGRect(x:34,y:11,width:56,height:11),9)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "CPU \(cpu)   上传 \(up)   下载 \(down)"
        return image
    }
}
