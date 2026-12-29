import Foundation
import Testing

@testable import RouteKitDomain

struct DomainTests {
    @Test func parseIPv4() throws {
        let ip = try IPv4Address("10.0.10.2")
        #expect(ip.dotted == "10.0.10.2")
        #expect(IPv4Address.parse("999.0.0.1") == nil)
    }

    @Test func hostBitsAndOverlap() throws {
        let addr = try IPv4Address("172.18.1.5")
        let normalized = try CIDRBlock.normalize(address: addr, prefixLength: 16)
        #expect(normalized.hadHostBits)
        #expect(normalized.block.network.dotted == "172.18.0.0")
        let a = try CIDRBlock(network: IPv4Address("172.18.0.0"), prefixLength: 16)
        let b = try CIDRBlock(network: IPv4Address("172.18.1.0"), prefixLength: 24)
        #expect(a.overlaps(b))
    }

    @Test func appearanceStyleDefaultsToSystemWhenMissing() throws {
        let json = """
            {"schemaVersion":1,"showMenuBarItem":false,"hideNoiseKernelRoutes":true,"snapshotRetentionCount":50}
            """
        let prefs = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(prefs.appearanceStyle == .system)
    }

    @Test func appearanceStyleRoundTrip() throws {
        var prefs = AppPreferences()
        prefs.appearanceStyle = .dark
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded.appearanceStyle == .dark)
    }

    @Test func languageDefaultsToEnglishWhenMissing() throws {
        let json = """
            {"schemaVersion":1,"showMenuBarItem":false,"hideNoiseKernelRoutes":true,"snapshotRetentionCount":50}
            """
        let prefs = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(prefs.language == .english)
        #expect(AppPreferences().language == .english)
    }

    @Test func languageInvalidValueDefaultsToEnglish() throws {
        let json = """
            {"schemaVersion":1,"showMenuBarItem":false,"hideNoiseKernelRoutes":true,"snapshotRetentionCount":50,"language":"fr"}
            """
        let prefs = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(prefs.language == .english)
    }

    @Test func languageRoundTrip() throws {
        var prefs = AppPreferences()
        prefs.language = .chinese
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded.language == .chinese)
    }

    @Test func fakeIP() throws {
        #expect(try IPv4Address("198.18.0.42").isProxyFakeIP)
        let other = try IPv4Address("198.20.0.1")
        #expect(!other.isProxyFakeIP)
        #expect(try IPv4Address("198.19.255.255").isProxyFakeIP)
    }

    @Test func defaultRouteForbidden() throws {
        let services = [
            NetworkService(
                serviceName: "Wi-Fi",
                hardwarePort: "Wi-Fi",
                deviceName: "en0",
                serviceOrder: 1,
                isEnabledInSystem: true,
                interfaceSnapshot: InterfaceSnapshot(linkStatus: .connected)
            )
        ]
        let result = RouteValidator.normalizeAndValidate(
            draft: RouteDraft(targetText: "0.0.0.0", prefixOrMask: "0", gateway: "10.0.10.1", serviceName: "Wi-Fi"),
            existing: [],
            services: services
        )
        #expect(result.hasError)
        #expect(result.issues.contains { $0.code == "RK_VALID_DEFAULT_ROUTE_FORBIDDEN" })
    }

    @Test func reconcileUnmanagedAndOrphan() throws {
        let local = [
            ManagedRoute(
                id: "rt_1",
                name: "orphan",
                spec: RouteSpec(
                    network: try IPv4Address("10.1.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.1"),
                    serviceName: "GONE"
                ),
                desiredEnabled: true,
                createdAt: "2026-12-23T00:00:00Z",
                updatedAt: "2026-12-23T00:00:00Z"
            )
        ]
        let services = [
            NetworkService(
                serviceName: "DL-DOCK",
                hardwarePort: "USB",
                deviceName: "en12",
                serviceOrder: 1,
                isEnabledInSystem: true,
                interfaceSnapshot: InterfaceSnapshot(linkStatus: .disconnected)
            )
        ]
        let system: [String: [SystemPersistentRoute]] = [
            "DL-DOCK": [
                SystemPersistentRoute(
                    network: try IPv4Address("172.18.0.0"),
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254")
                )
            ]
        ]
        let rows = RouteReconciler.reconcile(
            localRoutes: local,
            systemPersistentByService: system,
            kernelRoutes: [],
            services: services
        )
        #expect(rows.contains { $0.status == .orphanedService })
        #expect(rows.contains { $0.status == .unmanagedDiscovered })
    }
}
