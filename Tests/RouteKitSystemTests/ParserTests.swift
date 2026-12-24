import Foundation
import RouteKitDomain
import Testing

@testable import RouteKitSystem

enum Fixture {
    static func load(_ name: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/CLI/\(name)")
        return try String(contentsOf: url, encoding: .utf8)
    }
}

struct ParserTests {
    @Test func parseSingleServiceOrder() throws {
        let text = try Fixture.load("listnetworkserviceorder.single.txt")
        switch NetworkSetupParser.parseServiceOrder(text) {
        case .success(let entries):
            #expect(entries.count == 1)
            #expect(entries[0].serviceName == "Ethernet")
            #expect(entries[0].deviceName == "en0")
        case .parseFailure:
            Issue.record("should parse")
        }
    }

    @Test func parseDisabledAndChinese() throws {
        let text = try Fixture.load("listnetworkserviceorder.dual-disabled-zh.txt")
        switch NetworkSetupParser.parseServiceOrder(text) {
        case .success(let entries):
            #expect(entries.count == 3)
            #expect(entries[2].isEnabledInSystem == false)
            #expect(entries[2].serviceName == "实验室 网卡")
        case .parseFailure:
            Issue.record("should parse")
        }
    }

    @Test func parseGetInfo() throws {
        switch NetworkSetupParser.parseGetInfo(try Fixture.load("getinfo.dhcp.txt")) {
        case .success(let snap):
            #expect(snap.ipv4Address?.dotted == "10.0.10.2")
            #expect(snap.routerGateway?.dotted == "10.0.10.1")
        case .parseFailure:
            Issue.record("getinfo")
        }
        switch NetworkSetupParser.parseGetInfo(try Fixture.load("getinfo.none.txt")) {
        case .success(let snap):
            #expect(snap.linkStatus == .disconnected)
        case .parseFailure:
            Issue.record("none")
        }
    }

    @Test func emptyAndMalformedRoutes() throws {
        switch NetworkSetupParser.parseAdditionalRoutes(try Fixture.load("getadditionalroutes.empty.txt"), exitCode: 0)
        {
        case .success(let routes): #expect(routes.isEmpty)
        case .parseFailure: Issue.record("empty")
        }
        switch NetworkSetupParser.parseAdditionalRoutes(
            try Fixture.load("getadditionalroutes.empty-legacy.txt"), exitCode: 0)
        {
        case .success(let routes): #expect(routes.isEmpty)
        case .parseFailure: Issue.record("legacy empty")
        }
        switch NetworkSetupParser.parseAdditionalRoutes(
            try Fixture.load("getadditionalroutes.malformed.txt"), exitCode: 0)
        {
        case .success: Issue.record("malformed must fail closed")
        case .parseFailure: break
        }
        switch NetworkSetupParser.parseAdditionalRoutes(
            try Fixture.load("getadditionalroutes.invalid-service.txt"), exitCode: 4)
        {
        case .success: Issue.record("nonzero must fail")
        case .parseFailure: break
        }
        switch NetworkSetupParser.parseAdditionalRoutes(try Fixture.load("getadditionalroutes.multi.txt"), exitCode: 0)
        {
        case .success(let routes): #expect(routes.count == 2)
        case .parseFailure: Issue.record("multi")
        }
        switch NetworkSetupParser.parseAdditionalRoutes(
            try Fixture.load("getadditionalroutes.disabled-empty.txt"), exitCode: 0)
        {
        case .success(let routes): #expect(routes.isEmpty)
        case .parseFailure: Issue.record("disabled empty")
        }
        switch NetworkSetupParser.parseAdditionalRoutes(
            try Fixture.load("getadditionalroutes.disabled-multi.txt"), exitCode: 0)
        {
        case .success(let routes): #expect(routes.count == 2)
        case .parseFailure: Issue.record("disabled multi")
        }
        switch NetworkSetupParser.parseAdditionalRoutes(
            try Fixture.load("getadditionalroutes.disabled-note-only.txt"), exitCode: 0)
        {
        case .success: Issue.record("disabled note-only must fail closed")
        case .parseFailure: break
        }
    }

    @Test func netstatBSD() throws {
        switch NetstatParser.parse(try Fixture.load("netstat.live-redacted.txt")) {
        case .success(let entries):
            #expect(entries.contains { $0.destination == "10.0.10.0/29" })
            #expect(entries.contains { $0.destination == "127.0.0.0/8" })
            #expect(entries.contains { $0.destination == "default" })
        case .parseFailure(let error):
            Issue.record("netstat \(error)")
        }
        switch NetstatParser.parse(try Fixture.load("netstat.bsd-abbrev-utun.txt")) {
        case .success(let entries):
            #expect(entries.contains { $0.destination == "172.18.0.0/16" })
            #expect(entries.contains { $0.destination == "10.196.150.0/24" })
            #expect(entries.contains { $0.interfaceName == "utun4" })
        case .parseFailure:
            Issue.record("abbrev")
        }
    }

    @Test func routeLookup() throws {
        switch RouteLookupParser.parse(try Fixture.load("route-get.default.txt")) {
        case .success(let raw):
            #expect(raw.interfaceName == "en0")
            #expect(raw.gateway == "10.0.10.1")
        case .parseFailure:
            Issue.record("lookup")
        }
        switch RouteLookupParser.parse(try Fixture.load("route-get.not-in-table.txt")) {
        case .success(let raw):
            #expect(raw.unreachable)
        case .parseFailure:
            Issue.record("unreachable")
        }
    }

    @Test func pingParser() throws {
        switch PingParser.parse(try Fixture.load("ping.ok.txt"), exitCode: 0) {
        case .success(let probe):
            #expect(probe.received == 3)
        case .parseFailure:
            Issue.record("ping ok")
        }
        switch PingParser.parse(try Fixture.load("ping.timeout.txt"), exitCode: 2) {
        case .success(let probe):
            #expect(probe.state == .noResponse)
        case .parseFailure:
            Issue.record("ping timeout")
        }
    }

    @Test func escapingFuzz() {
        let vectors = ["Wi-Fi", "a b", "it's", "$(reboot)", "`id`", "a;b", "中文 服务"]
        for vector in vectors {
            let quoted = ShellEscaping.posixSingleQuote(vector)
            #expect(quoted.hasPrefix("'"))
            #expect(!quoted.contains("\n"))
        }
        #expect(ShellEscaping.appleScriptString("a\"b\\c") == "a\\\"b\\\\c")
    }
}
