import AppKit
import Darwin

/// Only count executables belonging to a running GUI application's own bundle.
/// Never read command lines or include unrelated tools launched from a terminal.
struct AppMemory: Identifiable {
    let id: String
    let name: String
    let icon: NSImage?
    let bytes: UInt64
    let processes: Int

    struct Total: Equatable {
        var bytes: UInt64 = 0
        var processes = 0
    }

    static func owner(of path: String, among apps: Set<String>) -> String? {
        // Prefer the innermost registered app, then the enclosing app for helpers.
        var end = path.endIndex
        while let marker = path.range(of: ".app/Contents/", options: .backwards, range: path.startIndex..<end) {
            let bundle = String(path[..<marker.lowerBound]) + ".app"
            if apps.contains(bundle) { return bundle }
            end = marker.lowerBound
        }
        return nil
    }

    static func formatted(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576
        if mb >= 1024 { return String(format: "%.2f GB", mb / 1024) }
        if mb < 1 { return "< 1 MB" }
        return String(format: "%.0f MB", mb)
    }

    private static func totals(for apps: Set<String>) -> [String: Total] {
        let count = proc_listallpids(nil, 0)
        guard count > 0, !apps.isEmpty else { return [:] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 128)
        let read = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard read > 0 else { return [:] }
        var buffer = [CChar](repeating: 0, count: 4096)
        var result = [String: Total]()
        for pid in pids.prefix(Int(read)) where pid > 0 {
            let length = buffer.withUnsafeMutableBytes { proc_pidpath(pid, $0.baseAddress, UInt32($0.count)) }
            guard length > 0, let app = owner(of: String(cString: buffer), among: apps) else { continue }
            var usage = rusage_info_v2()
            let rc = withUnsafeMutablePointer(to: &usage) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
                }
            }
            guard rc == 0, usage.ri_phys_footprint > 0 else { continue }
            result[app, default: Total()].bytes += usage.ri_phys_footprint
            result[app, default: Total()].processes += 1
        }
        return result
    }

    @MainActor
    static func snapshot() async -> [Self] {
        var running = [String: NSRunningApplication]()
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
            if let path = app.bundleURL?.path { running[path] = app }
        }
        let paths = Set(running.keys)
        let usage = await Task.detached(priority: .utility) { totals(for: paths) }.value
        guard !Task.isCancelled else { return [] }
        return usage.compactMap { path, total -> Self? in
            guard let app = running[path], !app.isTerminated, let name = app.localizedName else { return nil }
            return Self(id: path, name: name, icon: app.icon, bytes: total.bytes, processes: total.processes)
        }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
    }
}
