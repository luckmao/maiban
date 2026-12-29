import Foundation
import IOKit

/// AppleSMC user client, read operations only. No write command or input payload.
final class SMCReader {
    private let connection: io_connect_t
    private enum ReadOperation: UInt8 { case bytes = 5, index = 8, info = 9 }

    struct Key {
        let code: UInt32
        let size: UInt32
        let type: String
    }

    init?() {
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard device != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(device) }
        var port: io_connect_t = 0
        guard IOServiceOpen(device, mach_task_self_, 0, &port) == KERN_SUCCESS else { return nil }
        connection = port
    }

    deinit { IOServiceClose(connection) }

    // Offsets of the 80-byte SMCKeyData ABI on arm64, independent of Swift struct layout.
    private enum Frame {
        static let length = 80, key = 0, size = 28, type = 32, result = 40
        static let command = 42, index = 44, payload = 48
    }

    private func read(_ op: ReadOperation, key: UInt32 = 0, size: UInt32 = 0, index: UInt32 = 0) -> Data? {
        var input = Data(count: Frame.length)
        input.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            bytes.storeBytes(of: key, toByteOffset: Frame.key, as: UInt32.self)
            bytes.storeBytes(of: size, toByteOffset: Frame.size, as: UInt32.self)
            bytes[Frame.command] = op.rawValue
            bytes.storeBytes(of: index, toByteOffset: Frame.index, as: UInt32.self)
        }
        var output = Data(count: Frame.length)
        var length = Frame.length
        let result = input.withUnsafeBytes { source in
            output.withUnsafeMutableBytes { destination in
                IOConnectCallStructMethod(connection, 2, source.baseAddress, source.count,
                                          destination.baseAddress, &length)
            }
        }
        guard result == KERN_SUCCESS, length == Frame.length, output[Frame.result] == 0 else { return nil }
        return output
    }

    func key(_ name: String) -> Key? {
        guard name.utf8.count == 4 else { return nil }
        let code = name.utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard let info = read(.info, key: code) else { return nil }
        let size = info.word(at: Frame.size)
        guard (1...4).contains(size) else { return nil }
        let type = info.fourCC(at: Frame.type).trimmingCharacters(in: CharacterSet(charactersIn: " \0"))
        return Key(code: code, size: size, type: type)
    }

    func temperatureKeys() -> [String] {
        guard let countKey = key("#KEY"), let count = value(countKey), (1...16384).contains(count) else { return [] }
        // Only resolve metadata for temperature keys. No values from unrelated keys are read.
        return (0..<UInt32(count)).compactMap { index in
            guard let data = read(.index, index: index), data[Frame.key + 3] == 0x54 else { return nil }
            return data.fourCC(at: Frame.key)
        }
    }

    func value(_ key: Key) -> Double? {
        guard let data = read(.bytes, key: key.code, size: key.size) else { return nil }
        return Self.decode(key.type, data[Frame.payload..<(Frame.payload + Int(key.size))])
    }

    static func decode(_ type: String, _ data: Data) -> Double? {
        switch (type, data.count) {
        case ("flt", 4):
            let value = Float(bitPattern: UInt32(littleEndian: data.word(at: 0)))
            return value.isFinite ? Double(value) : nil
        case ("ui32", 4): return Double(UInt32(bigEndian: data.word(at: 0)))
        case ("ui8", 1): return Double(data[data.startIndex])
        case ("ui16", 2), ("sp78", 2), ("fpe2", 2):
            let raw = data.reduce(UInt16(0)) { ($0 << 8) | UInt16($1) }
            if type == "sp78" { return Double(Int16(bitPattern: raw)) / 256 }
            return Double(raw) / (type == "fpe2" ? 4 : 1)
        default: return nil
        }
    }
}

private extension Data {
    func word(at offset: Int) -> UInt32 {
        withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    func fourCC(at offset: Int) -> String {
        String(decoding: self[offset..<(offset + 4)].reversed(), as: UTF8.self)
    }
}
