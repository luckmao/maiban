import SwiftUI
import AppKit

enum MenuPermission: CaseIterable {
    case accessibility, screen

    var title: String {
        switch self {
        case .accessibility: return "辅助功能"
        case .screen: return "录屏与系统录音"
        }
    }

    var url: URL {
        let pane = self == .accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
        return URL(string:"x-apple.systempreferences:com.apple.preference.security?\(pane)")!
    }

    var granted: Bool {
        switch self {
        case .accessibility: return BarDrag.permitted
        case .screen: return CGPreflightScreenCaptureAccess()
        }
    }

    var detail: String {
        switch self {
        case .accessibility: return "允许麦伴控制界面，用于拖动菜单栏图标。"
        case .screen: return "允许读取菜单栏图标，不录音、不保存图像。"
        }
    }
}

/// The drag payload is the running .app, never its executable, a copied
/// application, an image, a path string or a reference to a different build.
struct PermissionApp {
    let url: URL
    let name: String

    init?(bundle: Bundle) {
        let url = bundle.bundleURL.standardizedFileURL
        guard url.isFileURL, url.pathExtension == "app",
              let id = bundle.bundleIdentifier,
              ["local.charge80.app","local.charge80.preview"].contains(id),
              let executable = bundle.executableURL, FileManager.default.isExecutableFile(atPath:executable.path)
        else { return nil }
        self.url = url
        self.name = id == "local.charge80.app" ? "麦伴" : "麦伴预览"
    }

    var writer: NSPasteboardWriting { url as NSURL }

    @MainActor func icon(side: CGFloat) -> NSImage {
        let image = NSWorkspace.shared.icon(forFile:url.path)
        image.size = NSSize(width:side,height:side)
        return image
    }

    @MainActor func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

@MainActor
final class PermissionDragTile: NSView, NSDraggingSource {
    let app: PermissionApp
    var onDragging: (Bool) -> Void
    var onDrop: (Bool) -> Void
    private var origin: CGPoint?
    private var inSession = false
    private var over = false
    private var tracking: NSTrackingArea?

    init(_ app: PermissionApp, onDragging: @escaping (Bool) -> Void, onDrop: @escaping (Bool) -> Void) {
        self.app = app
        self.onDragging = onDragging
        self.onDrop = onDrop
        super.init(frame:.zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("拖动" + app.name + "到系统设置的权限列表")
        toolTip = app.url.path
    }

    required init?(coder: NSCoder) { nil }

    // Allow the very first press to start the drag while Settings is active.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds,cursor:.openHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { over = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { over = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:13,yRadius:13)
        NSColor.controlAccentColor.withAlphaComponent(over ? 0.16 : 0.07).setFill()
        box.fill()
        NSColor.controlAccentColor.withAlphaComponent(over ? 0.95 : 0.53).setStroke()
        box.setLineDash([4,3],count:2,phase:0)
        box.lineWidth = 1.2
        box.stroke()
        let side:CGFloat = 46
        let rect = CGRect(x:bounds.midX-side/2,y:24,width:side,height:side)
        app.icon(side:side).draw(in:rect,from:.zero,operation:.sourceOver,fraction:inSession ? 0.45 : 1)
        let title = NSAttributedString(string:app.name,attributes:[
            .font:NSFont.systemFont(ofSize:12,weight:.semibold),
            .foregroundColor:NSColor.labelColor
        ])
        title.draw(at:NSPoint(x:round(bounds.midX-title.size().width/2),y:8))
    }

    override func mouseDown(with event: NSEvent) { origin = event.locationInWindow }
    override func mouseUp(with event: NSEvent) { origin = nil }

    override func mouseDragged(with event: NSEvent) {
        guard !inSession, let origin else { return }
        let p = event.locationInWindow
        guard hypot(p.x-origin.x,p.y-origin.y) >= 3 else { return }
        self.origin = nil
        let local = convert(p,from:nil)
        let item = NSDraggingItem(pasteboardWriter:app.writer)
        item.setDraggingFrame(NSRect(x:local.x-24,y:local.y-24,width:48,height:48),contents:app.icon(side:48))
        inSession = true
        needsDisplay = true
        onDragging(true)
        beginDraggingSession(with:[item],event:event,source:self).animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        Self.allowedOperations(outside:context == .outsideApplication)
    }

    static func allowedOperations(outside: Bool) -> NSDragOperation {
        // A permission drop must never move the installed application or trash it.
        outside ? [.copy,.link,.generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt point:NSPoint, operation:NSDragOperation) {
        origin = nil
        inSession = false
        needsDisplay = true
        onDragging(false)
        onDrop(!operation.isEmpty)
    }
}

struct AppDragSource: NSViewRepresentable {
    let app: PermissionApp
    let onDragging: (Bool) -> Void
    let onDrop: (Bool) -> Void

    func makeNSView(context: Context) -> PermissionDragTile {
        PermissionDragTile(app,onDragging:onDragging,onDrop:onDrop)
    }
    func updateNSView(_ view: PermissionDragTile, context: Context) {
        view.onDragging = onDragging
        view.onDrop = onDrop
    }
}

struct PermissionCard: View {
    let app: PermissionApp
    let permission: MenuPermission
    let openSettings: () -> Void
    let close: () -> Void
    let onDragging: (Bool) -> Void
    @State private var dropped = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing:15) {
            AppDragSource(app:app,onDragging:onDragging,onDrop:{ dropped = $0 })
                .frame(width:83,height:78)
            VStack(alignment:.leading,spacing:6) {
                Text(dropped ? "在列表里打开\(app.name)的开关" : "拖到「\(permission.title)」列表")
                    .font(.system(size:16,weight:.semibold)).lineLimit(1)
                Text(dropped ? "开关已开仍无效时，移除旧条目再拖入。" : permission.detail)
                    .font(.system(size:12)).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing:14) {
                    Button(action:openSettings) {
                        Label("打开权限列表",systemImage:"arrow.up.forward.app")
                    }
                    Button(action:app.reveal) {
                        Label("在访达中显示",systemImage:"folder")
                    }
                }.font(.system(size:12,weight:.medium)).labelStyle(.titleAndIcon)
                    .buttonStyle(.link).padding(.top,3)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button(action:close) {
                Image(systemName:"xmark.circle.fill").font(.system(size:17))
                    .symbolRenderingMode(.hierarchical).foregroundStyle(.secondary)
                    .frame(width:26,height:26).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("关闭授权浮框").help("关闭授权浮框")
            .frame(maxHeight:.infinity,alignment:.top)
        }
        .padding(.leading,14).padding(.trailing,10).padding(.vertical,14)
        .frame(width:PermissionGuide.size.width,height:PermissionGuide.size.height)
        .background(.thickMaterial,in:RoundedRectangle(cornerRadius:21,style:.continuous))
        .overlay {
            RoundedRectangle(cornerRadius:21,style:.continuous)
                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.2 : 0.85),lineWidth:1)
                .allowsHitTesting(false)
        }
    }
}

@MainActor
final class PermissionGuide {
    static let shared = PermissionGuide()
    nonisolated static let size = CGSize(width:442,height:106)
    private var window: NSPanel?
    private var timer: Timer?
    private var activeDrag = false
    private var display: NSScreen?

    nonisolated static func frame(in visible: CGRect) -> CGRect {
        CGRect(x:round(visible.midX-size.width/2),y:visible.minY+22,width:size.width,height:size.height)
    }

    func present(_ permission: MenuPermission) {
        guard !activeDrag else { return }
        dismiss()
        guard let app = PermissionApp(bundle:.main),
              let screen = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        else {
            NSWorkspace.shared.open(permission.url)
            return
        }
        display = screen
        let panel = NSPanel(contentRect:Self.frame(in:screen.visibleFrame),
                            styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.title = "麦伴 · " + permission.title
        panel.isExcludedFromWindowsMenu = true
        let open = { _ = NSWorkspace.shared.open(permission.url) }
        panel.contentView = NSHostingView(rootView:PermissionCard(app:app,permission:permission,
            openSettings:open,close:{ [weak self] in self?.dismiss() },
            onDragging:{ [weak self] in self?.activeDrag = $0 }))
        self.window = panel
        panel.orderFrontRegardless()
        open()
        // Only the OS grant can complete this step. A drag destination
        // accepting a URL is not evidence of an effective permission.
        let deadline = Date().addingTimeInterval(300)
        let poll = Timer(timeInterval:1,repeats:true) { [weak self,weak panel] timer in
            Task { @MainActor in
                guard let self, let panel, self.window === panel else { timer.invalidate(); return }
                guard !self.activeDrag else { return }
                if permission.granted || Date() >= deadline { self.dismiss(); return }
                let screen = self.display.flatMap { old in NSScreen.screens.first(where:{ $0 == old }) } ?? NSScreen.main
                if let screen {
                    let target = Self.frame(in:screen.visibleFrame)
                    if panel.frame.origin != target.origin { panel.setFrameOrigin(target.origin) }
                }
            }
        }
        timer = poll
        RunLoop.main.add(poll,forMode:.common)
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        window?.close()
        window = nil
        display = nil
        activeDrag = false
    }
}
