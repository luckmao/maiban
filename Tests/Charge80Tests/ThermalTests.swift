import Foundation
import XCTest
@testable import Charge80

final class ThermalTests: XCTestCase {
    func testRawNumbers() {
        XCTAssertEqual(SMCReader.decode("flt", Data([0, 0, 0x28, 0x42])), 42)
        XCTAssertEqual(SMCReader.decode("ui32", Data([0, 0, 0x0a, 0xd0])), 2768)
        XCTAssertEqual(SMCReader.decode("ui8", Data([2])), 2)
        XCTAssertEqual(SMCReader.decode("fpe2", Data([0x17, 0x70])), 1500)
        XCTAssertEqual(SMCReader.decode("sp78", Data([0x16, 0x80])), 22.5)
        XCTAssertNil(SMCReader.decode("flt", Data([0, 0, 0xc0, 0x7f])))
        XCTAssertNil(SMCReader.decode("flt", Data([0])))
        XCTAssertNil(SMCReader.decode("unknown", Data([0, 0])))
    }

    func testTemperatureGroups() {
        for key in ["Tp00", "Te04", "Ts1Q"] {
            XCTAssertEqual(SensorGroup.classify(key), .cpu)
        }
        XCTAssertEqual(SensorGroup.classify("Tg00"), .gpu)
        XCTAssertEqual(SensorGroup.classify("TB1T"), .battery)
        for key in ["TB0T", "F0Ac", "Ts0P", "TF", "Tf01"] { XCTAssertNil(SensorGroup.classify(key)) }
    }

    func testRejectEmptyAndInvalidReadings() throws {
        XCTAssertNil(Temperature([]))
        XCTAssertNil(Temperature([.infinity, -1, 0, .nan, 255]))
        let value = try XCTUnwrap(Temperature([.nan, 0, 18.5, 21.5, 255]))
        XCTAssertEqual(value.count, 2)
        XCTAssertEqual(value.average, 20)
        XCTAssertEqual(value.hottest, 21.5)
    }

    func testStoppedFanIsDistinctFromNoReading() {
        XCTAssertEqual(ThermalSample.rpm(0), 0)
        XCTAssertEqual(ThermalSample.rpm(1300.7), 1301)
        for value in [nil, -1, .infinity, 65535, .nan] as [Double?] {
            XCTAssertNil(ThermalSample.rpm(value))
        }
    }

    func testHistoryGapsPruningAndClockChanges() {
        var history = ThermalHistory()
        func add(_ seconds: TimeInterval, present: Bool = true, wake: Bool = false) {
            let values = present ? [SensorGroup.cpu: Temperature([43])!] : [:]
            history.append(ThermalSample(time: Date(timeIntervalSince1970: seconds),
                                         temperatures: values, fans: nil, pressure: .nominal, afterWake: wake))
        }
        add(0); add(5); add(5.5); add(10, present: false); add(15); add(200)
        XCTAssertEqual(history.points(for: .cpu).map(\.segment), [1, 1, 2, 3])
        XCTAssertTrue(history.points(for: .gpu).isEmpty)
        add(210, wake: true)
        XCTAssertEqual(history.points(for: .cpu).map(\.segment), [1, 1, 2, 3, 4])
        add(805)
        XCTAssertEqual(history.samples.count, 2)
        add(45)
        XCTAssertEqual(history.samples.count, 1)
    }

    func testLocalSensors() async throws {
        guard ProcessInfo.processInfo.environment["CHARGE80_TEST_HARDWARE"] == "1" else {
            throw XCTSkip("Opt in on an Apple Silicon laptop with CHARGE80_TEST_HARDWARE=1")
        }
        let monitor = SensorMonitor()
        for i in 1...3 {
            let start = Date()
            let sample = await monitor.sample(reset: i == 3)
            for group in SensorGroup.allCases {
                let reading = try XCTUnwrap(sample.temperatures[group])
                print("\(group.rawValue) n=\(reading.count) mean=\(reading.average) hottest=\(reading.hottest)")
            }
            let fans = try XCTUnwrap(sample.fans)
            XCTAssertFalse(fans.contains(nil))
            print("RPM=\(fans) thermal=\(sample.pressureLabel) time=\(Date().timeIntervalSince(start))")
        }
    }
}
