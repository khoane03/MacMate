import Combine
import Foundation
import IOKit

@MainActor
final class SystemMetrics: ObservableObject {
    struct Snapshot: Equatable, Sendable {
        var cpu: Int?
        var memory: Int?
        var temperature: Int?
    }

    @Published private(set) var snapshot = Snapshot()
    private var sampling: Task<Void, Never>?

    func start() {
        guard sampling == nil else { return }
        sampling = Task { [weak self] in
            var previous: CPUTicks?
            while !Task.isCancelled {
                let baseline = previous
                let sample = await Task.detached(priority: .utility) {
                    Self.readSample(since: baseline)
                }.value
                guard !Task.isCancelled, let self else { return }
                if self.snapshot != sample.snapshot { self.snapshot = sample.snapshot }
                previous = sample.ticks
                try? await Task.sleep(for: baseline == nil ? .milliseconds(300) : .seconds(2))
            }
        }
    }

    func stop() {
        sampling?.cancel()
        sampling = nil
    }

    private struct CPUTicks: Sendable {
        let user: UInt32
        let system: UInt32
        let idle: UInt32
        let nice: UInt32

        func percent(since previous: Self) -> Int? {
            let busy = Double(user &- previous.user) + Double(system &- previous.system) + Double(nice &- previous.nice)
            let total = busy + Double(idle &- previous.idle)
            return total > 0 ? Int((busy * 100 / total).rounded()) : nil
        }
    }

    private nonisolated static func readSample(since previous: CPUTicks?) -> (snapshot: Snapshot, ticks: CPUTicks?) {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var cpu = host_cpu_load_info_data_t()
        var cpuCount = mach_msg_type_number_t(MemoryLayout.size(ofValue: cpu) / MemoryLayout<integer_t>.stride)
        let cpuResult = withUnsafeMutablePointer(to: &cpu) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(cpuCount)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &cpuCount)
            }
        }
        let ticks = cpuResult == KERN_SUCCESS
            ? CPUTicks(user: cpu.cpu_ticks.0, system: cpu.cpu_ticks.1, idle: cpu.cpu_ticks.2, nice: cpu.cpu_ticks.3)
            : nil

        var memory = vm_statistics64_data_t()
        var memoryCount = mach_msg_type_number_t(MemoryLayout.size(ofValue: memory) / MemoryLayout<integer_t>.stride)
        let memoryResult = withUnsafeMutablePointer(to: &memory) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(memoryCount)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &memoryCount)
            }
        }
        let capacity = Double(ProcessInfo.processInfo.physicalMemory)
        // Activity Monitor's Memory Used total includes anonymous, wired, and compressor pages.
        let usedPages = Double(memory.internal_page_count) + Double(memory.wire_count) + Double(memory.compressor_page_count)
        let ram = memoryResult == KERN_SUCCESS && capacity > 0
            ? Int(min(100, (usedPages * Double(vm_kernel_page_size) / capacity * 100).rounded()))
            : nil

        return (Snapshot(cpu: previous.flatMap { ticks?.percent(since: $0) },
                         memory: ram, temperature: SMCTemperature.read()), ticks)
    }
}

/// AppleSMC exposes read-only CPU sensor values on supported Mac models.
private enum SMCTemperature {
    #if arch(arm64)
    private static let keys = ["Tp09", "Tp0D", "Tp05", "Tp01", "Tf04", "Te05", "Tp00"]
    #else
    private static let keys = ["TC0D", "TC0P", "TC0E", "TC0F"]
    #endif

    static func read() -> Int? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        var connection: io_connect_t = IO_OBJECT_NULL
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        defer { IOServiceClose(connection) }

        for key in keys {
            if let value = read(key, connection: connection), (1...130).contains(value) {
                return Int(value.rounded())
            }
        }
        return nil
    }

    private static func read(_ key: String, connection: io_connect_t) -> Double? {
        // AppleSMC's 80-byte request stores key info at offset 28 and sensor bytes at offset 48.
        let keyCode = key.utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        var request = [UInt8](repeating: 0, count: 80)
        request.withUnsafeMutableBytes { $0.storeBytes(of: keyCode, as: UInt32.self) }
        request[42] = 9 // Read key info.
        guard let info = call(connection, request: request) else { return nil }
        let (size, type) = info.withUnsafeBytes {
            ($0.loadUnaligned(fromByteOffset: 28, as: UInt32.self), $0.loadUnaligned(fromByteOffset: 32, as: UInt32.self))
        }

        let signedFixedPoint: UInt32 = 0x7370_3738 // sp78
        let float: UInt32 = 0x666C_7420 // flt
        guard (type == signedFixedPoint && size == 2) || (type == float && size == 4) else { return nil }

        request.withUnsafeMutableBytes { $0.storeBytes(of: size, toByteOffset: 28, as: UInt32.self) }
        request[42] = 5 // Read data.
        guard let result = call(connection, request: request) else { return nil }
        if type == signedFixedPoint {
            return Double(Int16(bitPattern: UInt16(result[48]) << 8 | UInt16(result[49]))) / 256
        }
        return result.withUnsafeBytes { Double($0.loadUnaligned(fromByteOffset: 48, as: Float.self)) }
    }

    private static func call(_ connection: io_connect_t, request: [UInt8]) -> [UInt8]? {
        var response = [UInt8](repeating: 0, count: request.count)
        var size = response.count
        let result = request.withUnsafeBytes { input in
            response.withUnsafeMutableBytes { output in
                IOConnectCallStructMethod(connection, 2, input.baseAddress, input.count, output.baseAddress, &size)
            }
        }
        return result == KERN_SUCCESS && size == request.count && response[40] == 0 ? response : nil
    }
}
