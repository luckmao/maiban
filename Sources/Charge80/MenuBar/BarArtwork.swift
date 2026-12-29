import AppKit

/// Ephemeral menu-extra contents. Identity includes the owning process and
/// geometry: a recycled window number must not inherit another app's image.
struct BarThumbnail {
    let item: BarItem
    let image: CGImage
    let lightInk: Bool?

    func matches(_ other: BarItem) -> Bool {
        item.id == other.id && item.pid == other.pid && item.bundle == other.bundle &&
            item.key == other.key && item.frame.size == other.frame.size
    }

    static func allowed(_ item: BarItem) -> Bool {
        item.id != 0 && item.pid > 0 && item.frame.minY == 0 &&
        (1...750).contains(item.frame.width) && (16...50).contains(item.frame.height) &&
        item.key != BarItem.separatorName && item.key != "AudioVideoModule"
    }

    // Count only unambiguous neutral pixels, ignoring colored logos and
    // shadows. A fully transparent frame isn't a usable menu image.
    init?(item: BarItem, image: CGImage) {
        guard Self.allowed(item), image.width > 0, image.height > 0,
              image.width <= 4 * Int(ceil(item.frame.width)),
              image.height <= 4 * Int(ceil(item.frame.height)) else { return nil }
        let w = image.width, h = image.height
        guard let ctx = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,
                                  space:CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let bytes = ctx.data?.assumingMemoryBound(to:UInt8.self) else { return nil }
        ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        var count = 0, light = 0, dark = 0
        for i in stride(from:0,to:w*h*4,by:4) {
            let a = Int(bytes[i+3])
            guard a > 75 else { continue }
            count += 1
            let hi = Int(max(bytes[i],bytes[i+1],bytes[i+2]))
            let lo = Int(min(bytes[i],bytes[i+1],bytes[i+2]))
            if hi-lo < 35 {
                if lo * 10 > a * 7 { light += 1 }
                if hi * 10 < a * 4 { dark += 1 }
            }
        }
        guard count > 5 else { return nil }
        self.item = item
        self.image = image
        lightInk = abs(light-dark) < 8 ? nil : light > dark
    }
}

@MainActor
final class BarArtwork: ObservableObject {
    @Published private(set) var thumbnails = [CGWindowID: BarThumbnail]()
    @Published private(set) var permitted = false
    @Published private(set) var sampled = false
    var usesDarkStrip: Bool {
        let votes = thumbnails.values.compactMap(\.lightInk)
        return votes.isEmpty || votes.filter { $0 }.count * 2 >= votes.count
    }

    func thumbnail(for item: BarItem) -> CGImage? {
        guard let t = thumbnails[item.id], t.matches(item) else { return nil }
        return t.image
    }

    private var task: Task<Void, Never>?
    private var generation = 0

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        if !thumbnails.isEmpty { thumbnails = [:] }
        if sampled { sampled = false }
    }

    func refresh(_ items: [BarItem]) {
        guard task == nil else { return }
        let access = CGPreflightScreenCaptureAccess()
        if access != permitted { permitted = access }
        guard access, !items.isEmpty else { stop(); return }
        let current = generation
        task = Task { [weak self] in
            let reader = Task.detached(priority:.utility) {
                Self.read(items)
            }
            let next = await withTaskCancellationHandler(operation: { await reader.value }, onCancel: { reader.cancel() })
            guard let self, !Task.isCancelled, self.generation == current else { return }
            self.task = nil
            self.thumbnails = next
            if !self.sampled { self.sampled = true }
        }
    }

    // ScreenCaptureKit's shareable window list doesn't reliably include
    // offscreen status extras. Use the single-window Quartz path for these
    // tiny windows. Never composite a screen or fall back to a screen rect.
    nonisolated private static func read(_ items: [BarItem]) -> [CGWindowID: BarThumbnail] {
        var result = [CGWindowID:BarThumbnail]()
        let display = CGDisplayBounds(CGMainDisplayID())
        let list = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
        let ids = Set(items.map(\.id))
        let extras = list.compactMap { entry -> BarItem? in
            guard let id = entry[kCGWindowNumber as String] as? CGWindowID, ids.contains(id) else { return nil }
            return BarInventory.decode(entry, display:display, menuHeight:37)
        }
        for item in items where BarThumbnail.allowed(item) {
            if Task.isCancelled { break }
            guard extras.contains(where: {
                $0.id == item.id && $0.pid == item.pid && $0.frame == item.frame && $0.bundle == item.bundle
            }) else { continue }
            autoreleasepool {
                // CGWindowListCreate(.optionIncludingWindow, ...) omits
                // offscreen extras. Pass the one verified numeric ID directly.
                var id = UnsafeRawPointer(bitPattern:UInt(item.id))
                guard let ids = CFArrayCreate(nil, &id, 1, nil),
                      let pixels = CGImage(windowListFromArrayScreenBounds:.null,windowArray:ids,imageOption:[.boundsIgnoreFraming,.bestResolution])
                else { return }
                result[item.id] = BarThumbnail(item:item,image:pixels)
            }
        }
        return result
    }
}
