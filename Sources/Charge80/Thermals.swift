import Foundation

enum SensorGroup: String, CaseIterable, Identifiable {
    case battery = "电池", cpu = "CPU", gpu = "GPU"
    var id: Self { self }

    // Approximate Apple Silicon groupings. See THIRD_PARTY.md for the mapping sources.
    static func classify(_ key: String) -> Self? {
        guard key.utf8.count == 4 else { return nil }
        if key == "TB1T" || key == "TB2T" { return .battery }
        if key.hasPrefix("Tg") { return .gpu }
        if key.hasPrefix("Te") || key.hasPrefix("Tp") || (key.hasPrefix("Ts") && !key.hasSuffix("P")) {
            return .cpu
        }
        return nil
    }
}

struct Temperature {
    let average: Double
    let hottest: Double
    let count: Int

    init?(_ readings: [Double]) {
        // Ignore unpopulated registers, out-of-range sentinels and non-finite values.
        let valid = readings.filter { $0.isFinite && $0 > 0 && $0 < 150 }
        guard let max = valid.max() else { return nil }
        count = valid.count
        average = valid.reduce(0, +) / Double(count)
        hottest = max
    }
}

struct ThermalSample {
    let time: Date
    let temperatures: [SensorGroup: Temperature]
    /// nil = unreadable controller, [] = no fans, nil element = missing tachometer.
    let fans: [Int?]?
    let pressure: ProcessInfo.ThermalState
    var afterWake = false

    static func rpm(_ value: Double?) -> Int? {
        guard let value, value.isFinite, (0...30000).contains(value) else { return nil }
        return Int(value.rounded())
    }

    var pressureLabel: String {
        switch pressure {
        case .nominal: return "正常"
        case .fair: return "轻度升温"
        case .serious: return "热负载高"
        case .critical: return "热负载极高"
        @unknown default: return "未知"
        }
    }
}

struct ThermalHistory {
    static let duration: TimeInterval = 600
    static let maxGap: TimeInterval = 45
    private(set) var samples: [ThermalSample] = []

    mutating func append(_ sample: ThermalSample) {
        if let previous = samples.last, previous.time > sample.time { samples.removeAll() }
        samples.removeAll { sample.time.timeIntervalSince($0.time) > Self.duration }
        if let previous = samples.last, sample.time.timeIntervalSince(previous.time) < 1 {
            samples.removeLast()
        }
        samples.append(sample)
    }

    struct Point: Equatable {
        let time: Date
        let value: Double
        let segment: Int
    }

    func points(for group: SensorGroup) -> [Point] {
        var segment = 0
        var lastTime: Date?
        return samples.compactMap { sample in
            guard let value = sample.temperatures[group]?.average else {
                lastTime = nil
                return nil
            }
            let isContinuous = lastTime.map { sample.time.timeIntervalSince($0) <= Self.maxGap } ?? false
            if sample.afterWake || !isContinuous { segment += 1 }
            lastTime = sample.time
            return Point(time: sample.time, value: value, segment: segment)
        }
    }
}

/// Keep metadata between polls, but never keep an SMC connection open over sleep.
actor SensorMonitor {
    private struct Catalog {
        var temperatures: [SensorGroup: [SMCReader.Key]] = [:]
        var fans: [SMCReader.Key?]?

        init(_ reader: SMCReader) {
            for name in Set(reader.temperatureKeys()) {
                if let group = SensorGroup.classify(name), let key = reader.key(name) {
                    temperatures[group, default: []].append(key)
                }
            }
            if temperatures[.battery] == nil, let key = reader.key("TB0T") { temperatures[.battery] = [key] }
            if let number = reader.key("FNum").flatMap(reader.value),
               (0...10).contains(number), number.rounded() == number {
                fans = (0..<Int(number)).map { reader.key("F\($0)Ac") }
            }
        }
    }

    private var catalog: Catalog?
    private var nextRetry = Date.distantPast

    func percent() -> Int? { SystemBattery.percent() }

    func sample(reset: Bool = false) -> ThermalSample {
        let pressure = ProcessInfo.processInfo.thermalState
        guard let reader = SMCReader() else {
            catalog = nil
            return ThermalSample(time: Date(), temperatures: [:], fans: nil, pressure: pressure, afterWake: reset)
        }
        if reset || catalog == nil || Date() >= nextRetry {
            catalog = Catalog(reader)
            nextRetry = Date().addingTimeInterval(600)
        }
        let values = catalog?.temperatures.compactMapValues { keys in
            Temperature(keys.compactMap(reader.value))
        } ?? [:]
        let fans = catalog?.fans?.map { ThermalSample.rpm($0.flatMap(reader.value)) }
        if values.isEmpty || fans == nil || fans?.contains(nil) == true {
            nextRetry = min(nextRetry, Date().addingTimeInterval(60))
        }
        return ThermalSample(time: Date(), temperatures: values, fans: fans, pressure: pressure, afterWake: reset)
    }
}
