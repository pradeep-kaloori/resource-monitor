import XCTest
@testable import ResourceMonitor

final class MonitorTests: XCTestCase {
    func testGroupsNestedHelpersAndVMsBeforeFallingBackToTheExecutable() {
        let nested = "/Applications/星图 Lab.app/Contents/Helpers/Renderer.app/Contents/MacOS/Renderer"
        XCTAssertEqual(Monitor.groupName(nested), "星图 Lab")
        XCTAssertEqual(Monitor.groupName("/usr/bin/worker"), "worker")
        XCTAssertEqual(Monitor.groupName("/Demo.app/Contents/com.apple.Virtualization.VirtualMachine"),
                       "Virtual Machine (Docker/VM)")
    }

    @MainActor
    func testHealthyAtStrictThresholdsAndWithNoDiskTotal() {
        let monitor = Monitor()  // No timer, live samples or process inspection.
        monitor.mem.swapUsed = 1
        monitor.apps = [
            AppUsage(name: "Google Chrome", cpu: 40, memMB: 1500, procs: 15),
            AppUsage(name: "Virtual Machine", cpu: 0, memMB: 500, procs: 1)
        ]
        monitor.samples = [sample(writes: 100e6)]
        monitor.diskUsedGB = 85
        XCTAssertEqual(monitor.buildTips(), ["Everything looks healthy."])
        monitor.diskTotalGB = 100
        XCTAssertEqual(monitor.buildTips(), ["Everything looks healthy."])
    }

    @MainActor
    func testTipsUseTheLatestWriteRateAndCombineIndependentSignals() {
        let monitor = Monitor()
        monitor.mem.pressure = 2
        monitor.mem.swapUsed = 2
        monitor.apps = [
            AppUsage(name: "Google Chrome", cpu: 0, memMB: 500, procs: 16),
            AppUsage(name: "Virtual Machine (Docker/VM)", cpu: 0, memMB: 501, procs: 1)
        ]
        monitor.diskUsedGB = 86
        monitor.diskTotalGB = 100
        monitor.samples = [sample(writes: 101e6), sample(writes: 0)]
        let tips = monitor.buildTips()
        XCTAssertEqual(tips.count, 5)
        for fragment in ["Memory pressure", "swapped", "VM", "16 processes", "85%"] {
            XCTAssertTrue(tips.contains { $0.contains(fragment) }, fragment)
        }
        monitor.samples.append(sample(writes: 101e6))
        XCTAssertTrue(monitor.buildTips().contains { $0.contains("Heavy disk writes") })
    }

    @MainActor
    func testTopConsumersAreSortedAndLimitedPerResource() {
        let monitor = Monitor()
        monitor.apps = (1...5).map { i in
            AppUsage(name: "App\(i)", cpu: Double(40 + i), memMB: Double(3000 - i), procs: 1)
        }
        let names = monitor.buildTips().map { String($0.prefix(4)) }
        XCTAssertEqual(names, ["App5", "App4", "App3", "App1", "App2", "App3", "App4"])
    }

    private func sample(writes: Double) -> Sample {
        Sample(time: Date(timeIntervalSince1970: 0), cpu: 0, memUsed: 0, netDown: 0,
               netUp: 0, diskRead: 0, diskWrite: writes)
    }
}
