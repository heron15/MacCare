// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct NetworkMeterTests {
    private let start = ContinuousClock.now

    @Test func dividesByTheMeasuredTime() {
        var meter = NetworkMeter()
        #expect(meter.update(["en0": NetworkCounters(received: 1000, sent: 500)], at: start) == nil)
        let reading = meter.update(["en0": NetworkCounters(received: 5000, sent: 1500)], at: start + .seconds(2))
        #expect(reading?.rate == NetworkRate(download: 2000, upload: 500))
        #expect(reading?.moved == NetworkCounters(received: 4000, sent: 1000))
    }

    @Test func addsPortsAndIgnoresResetsAndNewOnes() {
        var meter = NetworkMeter()
        _ = meter.update(["en0": NetworkCounters(received: 100), "en1": NetworkCounters(received: 900)], at: start)
        let second = meter.update(
            ["en0": NetworkCounters(received: 300), "en1": NetworkCounters(received: 5), "en7": NetworkCounters(received: 1_000_000)],
            at: start + .seconds(1)
        )
        #expect(second?.rate.download == 200)
        let third = meter.update(["en0": NetworkCounters(received: 300), "en1": NetworkCounters(received: 15), "en7": NetworkCounters(received: 1_000_050)], at: start + .seconds(2))
        #expect(third?.rate.download == 60)
    }

    @Test func countersAboveFourGigabytesStayExact() {
        var meter = NetworkMeter()
        _ = meter.update(["en0": NetworkCounters(received: 4_294_967_000)], at: start)
        #expect(meter.update(["en0": NetworkCounters(received: 4_294_968_000)], at: start + .seconds(1))?.moved.received == 1000)
    }

    @Test func wrappedCountersKeepCounting() {
        var meter = NetworkMeter(wrapsAt32Bits: true)
        _ = meter.update(["en0": NetworkCounters(received: 4_294_967_000, sent: 1_000_000)], at: start)
        let wrapped = meter.update(["en0": NetworkCounters(received: 704, sent: 0)], at: start + .seconds(1))
        #expect(wrapped?.moved == NetworkCounters(received: 1000, sent: 0))
    }

    @Test func onlyRealPortsCount() {
        #expect(["en0", "en12", "pdp_ip0"].allSatisfy(NetworkInterfaces.isRealPort))
        #expect(!["lo0", "utun3", "bridge0", "awdl0", "llw0", "ap1", "anpi0", "enc0"].contains(where: NetworkInterfaces.isRealPort))
        #expect(!NetworkInterfaces.readCounters().isEmpty)
    }
}

struct NetworkUnitTests {
    @Test(arguments: [
        (0, "0 KB/s"), (300, "0.3 KB/s"), (9_940, "9.9 KB/s"), (9_960, "10 KB/s"), (999_400, "999 KB/s"), (999_600, "1.0 MB/s"),
        (4_200_000, "4.2 MB/s"), (99_960_000, "100 MB/s"), (1_250_000_000, "1.2 GB/s"), (-5, "0 KB/s"),
    ])
    func bytes(_ value: Double, _ text: String) { #expect(NetworkUnit.bytes.text(value) == text) }

    @Test func bitsAreEightTimesTheBytes() {
        #expect(NetworkUnit.bits.text(12_500_000) == "100 Mbps")
        #expect(NetworkUnit.bits.text(1000) == "8.0 Kbps")
    }
}

struct NetworkAppSamplerTests {
    @Test func parsesNamesWithDotsAndCommas() {
        let rows = NetworkAppSampler.parse(",bytes_in,bytes_out,\nGoogle Chrome H.31229,4147222,311423,\ncom.a, b.c.7,1,2,\nbroken,x,y,\n")
        #expect(rows == [
            .init(pid: 31229, name: "Google Chrome H", counters: NetworkCounters(received: 4_147_222, sent: 311_423)),
            .init(pid: 7, name: "com.a, b.c", counters: NetworkCounters(received: 1, sent: 2)),
        ])
    }
}
