import Foundation
import IOKit.ps

struct BatteryStatus: Decodable, Equatable {
    struct Charging: Decodable, Equatable {
        let allowCharging: Bool?
        let useAdapter: Bool?
        let pluggedIn: Bool
    }
    struct Battery: Decodable, Equatable {
        let currentChargePercent: Int
        let state: String
        let chargeRateWatts: Double
    }
    struct Configuration: Decodable, Equatable {
        let enabled: Bool
        let upperLimitPercent: Int
        let lowerLimitPercent: Int
        let chargeOnceTargetPercent: Int?
    }
    struct Compatibility: Decodable, Equatable {
        let chargingControl: Bool
        let chargeControlMode: String
    }
    let charging: Charging
    let battery: Battery
    let configuration: Configuration
    let compatibility: Compatibility

    var isFullOnce: Bool { configuration.chargeOnceTargetPercent == 100 }
    var availableLimits: [Int] {
        compatibility.chargeControlMode == "native" ? ChargeCommand.limits.filter { $0 >= 80 } : ChargeCommand.limits
    }

    var powerSource: String {
        charging.pluggedIn && charging.useAdapter != false ? "电源供电" : "电池供电"
    }
    var headline: String {
        if !compatibility.chargingControl { return "当前系统不支持限充" }
        if isFullOnce { return "本次充满至 100%" }
        if !configuration.enabled { return "限充已暂停" }
        if !charging.pluggedIn || charging.useAdapter == false { return "限充已开启" }
        if battery.state == "charging" { return "正在充电" }
        if charging.allowCharging == false { return "已暂停充电" }
        if battery.state == "full" { return "已充满" }
        return "未在充电"
    }

    var limitHint: String {
        if !compatibility.chargingControl { return "仅监测" }
        if isFullOnce { return "充满后恢复 \(configuration.upperLimitPercent)% 上限" }
        if !configuration.enabled { return "选择上限即可恢复限充" }
        if compatibility.chargeControlMode == "native" { return "由 macOS 决定何时恢复" }
        return "低于 \(configuration.lowerLimitPercent)% 恢复充电"
    }

    var detail: String {
        if !compatibility.chargingControl { return "未执行限充，请查看诊断信息。" }
        if isFullOnce { return "充满后自动恢复原来的上限。" }
        if !configuration.enabled { return "允许正常充至 100%。" }
        if battery.currentChargePercent > configuration.upperLimitPercent {
            return "当前电量高于上限，不会强制放电。"
        }
        return "充至 \(configuration.upperLimitPercent)% 停止，\(limitHint)。"
    }
}

enum ChargeCommand {
    static let limits = [60, 70, 80, 85, 90, 95]
    case limit(Int), fullOnce, cancelFull, pause
    var arguments: [String]? {
        switch self {
        case .limit(let value):
            guard Self.limits.contains(value) else { return nil }
            return ["limit", String(value)]
        case .fullOnce: return ["charge", "full"]
        case .cancelFull: return ["charge", "cancel"]
        case .pause: return ["disable"]
        }
    }
}

/// Menu-bar percentage and read-only fallback without the charging daemon.
enum SystemBattery {
    static func percent() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = values[kIOPSCurrentCapacityKey] as? Int,
                  let capacity = values[kIOPSMaxCapacityKey] as? Int,
                  capacity > 0, (0...capacity).contains(current) else { continue }
            return Int((Double(current) / Double(capacity) * 100).rounded())
        }
        return nil
    }
}

enum BackendError: LocalizedError {
    case missing, timeout, failed(String)
    var errorDescription: String? {
        switch self {
        case .missing: return "后台组件尚未安装，请先运行 麦伴完整安装包。"
        case .timeout: return "后台响应超时，尚未确认设置是否生效。请刷新状态。"
        case .failed(let reason): return "后台服务不可用或操作失败：\n\(reason)"
        }
    }
}

enum Backend {
    static let executable = "/Library/Application Support/Charge80/batt"
    static let socket = "/var/run/charge80.sock"
    static func run(_ arguments: [String]) throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: executable) else { throw BackendError.missing }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["--daemon-socket", socket, "--config", "/Library/Application Support/Charge80/config.json"] + arguments
        // No shell, fixed executable and validated arguments. Drain both pipes
        // concurrently so an error cannot block a child on a full pipe.
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        let collector = OutputCollector()
        let drains = DispatchGroup()
        drains.enter()
        DispatchQueue.global().async {
            collector.setOutput(output.fileHandleForReading.readDataToEndOfFile())
            drains.leave()
        }
        drains.enter()
        DispatchQueue.global().async {
            collector.setError(errors.fileHandleForReading.readDataToEndOfFile())
            drains.leave()
        }
        if done.wait(timeout: .now() + 8) == .timedOut {
            process.terminate()
            if done.wait(timeout: .now() + 1) == .timedOut { kill(process.processIdentifier, SIGKILL) }
            drains.wait()
            throw BackendError.timeout
        }
        drains.wait()
        guard process.terminationStatus == 0 else {
            throw BackendError.failed(String(data: collector.error, encoding: .utf8)?.prefix(700).description ?? "未知错误")
        }
        return collector.output
    }
}

private final class OutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var out = Data(), err = Data()
    var output: Data { lock.lock(); defer { lock.unlock() }; return out }
    var error: Data { lock.lock(); defer { lock.unlock() }; return err }
    func setOutput(_ data: Data) { lock.lock(); defer { lock.unlock() }; out = data }
    func setError(_ data: Data) { lock.lock(); defer { lock.unlock() }; err = data }
}
