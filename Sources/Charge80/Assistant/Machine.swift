import Darwin
import Foundation
import IOKit

enum Product {
    static let name = "麦伴"
    static let version: String = {
        guard Bundle.main.bundleIdentifier?.hasPrefix("local.charge80.") == true else { return "2.1.7" }
        return Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "2.1.7"
    }()
    static let chip: String = {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else { return "Mac" }
        var data = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &data, &size, nil, 0) == 0 else { return "Mac" }
        return String(cString: data)
    }()
    static let cores = ProcessInfo.processInfo.processorCount
    static let system: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }()
}

struct VolumeUse {
    let used: Double
    let total: Double
    var fraction: Double { used / total }
    var free: Double { total - used }
    init?(_ used: Double, _ total: Double) {
        guard total.isFinite, total > 0, used.isFinite, (0...total).contains(used) else { return nil }
        self.used = used
        self.total = total
    }

    static func memory() -> VolumeUse? {
        var vm = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(MachineReader.host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let app = max(0, Int64(vm.internal_page_count) - Int64(vm.purgeable_count))
        let pages = app + Int64(vm.wire_count) + Int64(vm.compressor_page_count)
        return VolumeUse(Double(pages) * Double(vm_kernel_page_size), Double(ProcessInfo.processInfo.physicalMemory))
    }

    static func storage() -> VolumeUse? {
        let url = URL(fileURLWithPath: "/System/Volumes/Data")
        guard let info = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
              let total = info.volumeTotalCapacity, let free = info.volumeAvailableCapacity else { return nil }
        return VolumeUse(Double(total) - Double(free), Double(total))
    }
}

struct CPUUsage {
    let user: Double
    let system: Double
    var total: Double { min(1, user + system) }
}

struct CPUTicks {
    let user: UInt32
    let system: UInt32
    let idle: UInt32
    let nice: UInt32

    static func read() -> Self? {
        // The host-wide load snapshot can be cached across adjacent reads.
        // Sum per-core ticks instead; modulo addition preserves wraparound.
        var processors: natural_t = 0
        var data: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        let result = host_processor_info(MachineReader.host,PROCESSOR_CPU_LOAD_INFO,&processors,&data,&count)
        guard result == KERN_SUCCESS, let data else { return nil }
        defer {
            let bytes = Int(count) * MemoryLayout<integer_t>.stride
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern:data)), vm_size_t(bytes))
        }
        let stride = Int(CPU_STATE_MAX)
        guard processors > 0, Int(count) >= Int(processors) * stride else { return nil }
        func total(_ state: Int32) -> UInt32 {
            var total: UInt32 = 0
            for i in 0..<Int(processors) {
                total &+= UInt32(bitPattern:data[i * stride + Int(state)])
            }
            return total
        }
        return Self(user:total(CPU_STATE_USER),system:total(CPU_STATE_SYSTEM),
                    idle:total(CPU_STATE_IDLE),nice:total(CPU_STATE_NICE))
    }

    func usage(since old: Self) -> CPUUsage? {
        // The host counters are 32-bit cumulative ticks, and can wrap.
        let u = Double(user &- old.user) + Double(nice &- old.nice)
        let s = Double(system &- old.system)
        let total = u + s + Double(idle &- old.idle)
        guard total > 0 else { return nil }
        return CPUUsage(user: u / total, system: s / total)
    }
}

struct LinkBytes {
    let received: UInt64
    let sent: UInt64

    /// Use 64-bit link counters. Count active en interfaces once, excluding
    /// loopback, VPN tunnels, bridges and virtual copies of the same packets.
    static func read() -> [String: Self] {
        var query: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&query, 6, nil, &size, nil, 0) == 0, size > 0 else { return [:] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 6, &bytes, &size, nil, 0) == 0 else { return [:] }
        var links = [String: Self]()
        bytes.withUnsafeBytes { data in
            var cursor = 0
            while cursor + 4 <= size {
                let length = Int(data.loadUnaligned(fromByteOffset: cursor, as: UInt16.self))
                guard length >= 4, cursor + length <= size else { break }
                defer { cursor += length }
                guard data[cursor + 3] == RTM_IFINFO2, length >= MemoryLayout<if_msghdr2>.size else { continue }
                let info = data.loadUnaligned(fromByteOffset: cursor, as: if_msghdr2.self)
                guard info.ifm_flags & IFF_UP != 0, info.ifm_flags & IFF_RUNNING != 0 else { continue }
                var buffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                guard if_indextoname(UInt32(info.ifm_index), &buffer) != nil else { continue }
                let name = String(cString: buffer)
                guard name.hasPrefix("en"), Int(name.dropFirst(2)) != nil else { continue }
                links[name] = Self(received: info.ifm_data.ifi_ibytes, sent: info.ifm_data.ifi_obytes)
            }
        }
        return links
    }
}

struct NetworkRate {
    let down, up: Double

    init?(now: [String: LinkBytes], old: [String: LinkBytes], elapsed: Double) {
        guard elapsed >= 0.1 && elapsed < 10 else { return nil }
        var received = 0.0, sent = 0.0, found = false
        for (name, bytes) in now {
            guard let past = old[name], bytes.received >= past.received, bytes.sent >= past.sent else { continue }
            received += Double(bytes.received - past.received)
            sent += Double(bytes.sent - past.sent)
            found = true
        }
        guard found else { return nil }
        self.down = received / elapsed
        self.up = sent / elapsed
    }

    static func text(_ rate: Double?) -> String {
        guard let rate, rate.isFinite, rate >= 0 else { return "—" }
        if rate >= 1_000_000_000 { return String(format: "%.1f GB/s", rate / 1_000_000_000) }
        if rate >= 1_000_000 { return String(format: "%.1f MB/s", rate / 1_000_000) }
        if rate >= 1_000 { return String(format: "%.1f KB/s", rate / 1_000) }
        return "\(Int(rate)) B/s"
    }
}

struct BatteryFacts {
    let cycles: Int?
    let design: Int?
    let nominal: Int?
    let voltage: Double?
    let current: Int?

    static func read() -> Self? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func value(_ key: String) -> Int? {
            (IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue
        }
        return Self(cycles: value("CycleCount").flatMap { $0 >= 0 ? $0 : nil },
                    design: value("DesignCapacity").flatMap { $0 > 0 ? $0 : nil },
                    nominal: value("NominalChargeCapacity").flatMap { $0 > 0 ? $0 : nil },
                    voltage: value("Voltage").flatMap { $0 > 0 ? Double($0) / 1000 : nil },
                    current: value("InstantAmperage").map { Int(Int32(truncatingIfNeeded: $0)) })
    }
}

struct MachineSample {
    let time: Date
    let cpu: CPUUsage?
    let ram: VolumeUse?
    let disk: VolumeUse?
    let network: NetworkRate?
    let battery: BatteryFacts?
}

/// The popover and the main window can be visible together. Use their union,
/// including the optional live menu meter even when both have closed.
struct MonitorDemand: Equatable {
    let dashboard: Bool
    let battery: Bool
    var live: Bool { dashboard || battery }

    init(menu: Bool = false, window: AssistantPage? = nil) {
        dashboard = menu || window == .home
        battery = window == .battery
    }

    func readings(rates: Bool) -> MachineReadings {
        var result: MachineReadings = []
        if rates || dashboard { result.insert(.activity) }
        if dashboard { result.insert(.disk) }
        if battery { result.insert(.battery) }
        return result
    }
}

struct MachineReadings: OptionSet {
    let rawValue: Int
    static let activity = Self(rawValue: 1)
    static let disk = Self(rawValue: 2)
    static let battery = Self(rawValue: 4)
    static let all: Self = [.activity, .disk, .battery]
}

actor MachineReader {
    nonisolated static let host = mach_host_self()
    private var cpu: CPUTicks?
    private var links: [String: LinkBytes] = [:]
    private var previous: TimeInterval?
    private var disk: VolumeUse?
    private var checkedDisk = -Double.infinity

    func read(reset: Bool = false, force: Bool = false, readings: MachineReadings = .all) -> MachineSample {
        let facts = readings.contains(.battery) ? BatteryFacts.read() : nil
        guard readings.contains(.activity) else {
            return MachineSample(time: Date(), cpu: nil, ram: nil, disk: nil, network: nil, battery: facts)
        }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - (previous ?? now)
        let valid = !reset && elapsed >= 0.1 && elapsed < 10
        let ticks = CPUTicks.read()
        let bytes = LinkBytes.read()
        let usage = valid ? cpu.flatMap { ticks?.usage(since: $0) } : nil
        let traffic = valid ? NetworkRate(now: bytes, old: links, elapsed: elapsed) : nil
        if readings.contains(.disk) && (force || reset || now - checkedDisk >= 30) {
            disk = VolumeUse.storage()
            checkedDisk = now
        }
        cpu = ticks
        links = bytes
        previous = now
        return MachineSample(time: Date(), cpu: usage, ram: VolumeUse.memory(),
                             disk: readings.contains(.disk) ? disk : nil, network: traffic, battery: facts)
    }
}

@MainActor
final class DeviceMonitor: ObservableObject {
    @Published private(set) var samples = [MachineSample]()
    var current: MachineSample? { samples.last }
    private let reader = MachineReader()
    private var timer: Task<Void,Never>?
    private var demand = MonitorDemand()
    private var ratesEnabled = false
    private(set) var readings: MachineReadings = []

    func displayRates(_ on: Bool) {
        ratesEnabled = on
        observe(demand)
    }

    func observe(_ next: MonitorDemand) {
        demand = next
        let requested = next.readings(rates: ratesEnabled)
        guard requested != readings else { return }
        let resume = !readings.contains(.activity)
        readings = requested
        schedule(reset: resume)
    }

    func restart() { schedule(reset: true) }

    private func schedule(reset: Bool) {
        timer?.cancel()
        timer = nil
        guard !readings.isEmpty else { return }
        timer = Task { @MainActor [weak self, reader, readings] in
            var initial = reset
            while !Task.isCancelled {
                let sample = await reader.read(reset: initial, readings: readings)
                guard !Task.isCancelled else { return }
                self?.append(sample)
                let delay = initial && readings.contains(.activity) ? 400 : 2000
                do { try await Task.sleep(for: .milliseconds(delay), tolerance: .milliseconds(100)) }
                catch { return }
                initial = false
            }
        }
    }

    func refresh() {
        guard !readings.isEmpty else { return }
        Task { @MainActor [weak self, reader, readings] in
            let sample = await reader.read(force: true, readings: readings)
            guard let self, self.readings == readings else { return }
            self.append(sample)
        }
    }

    func append(_ sample: MachineSample) {
        if let last = samples.last, last.time > sample.time { samples.removeAll() }
        samples.removeAll { sample.time.timeIntervalSince($0.time) > 300 }
        if samples.count >= 200 { samples.removeFirst() }
        samples.append(sample)
    }

    deinit { timer?.cancel() }
}
