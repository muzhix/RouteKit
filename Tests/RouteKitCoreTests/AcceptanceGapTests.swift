import Foundation
import RouteKitDomain
import RouteKitStorage
import Testing

@testable import RouteKitCore

struct AcceptanceGapTests {
    @Test func corruptedConfigOffersTwoRecoveryActions() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-recover-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = FileLocalStore(rootDirectory: root)
        let route = ManagedRoute(
            id: "rt_keep",
            name: "保留名称",
            spec: RouteSpec(
                network: try IPv4Address("172.18.0.0"),
                prefixLength: 16,
                subnetMask: try IPv4Address("255.255.0.0"),
                gateway: try IPv4Address("10.0.10.254"),
                serviceName: "DL-DOCK"
            ),
            desiredEnabled: true,
            note: "from-snapshot",
            createdAt: "t",
            updatedAt: "t"
        )
        try await store.writeSnapshot(
            ConfigSnapshot(
                snapshotId: "snap_ok",
                createdAt: "2026-12-23T05:30:00Z",
                triggerAction: .apply,
                serviceName: "DL-DOCK",
                beforeSystemRoutes: [],
                afterSystemRoutes: [],
                localMetadataCopy: [route],
                checksum: ""
            )
        )
        try Data("{broken".utf8).write(to: root.appendingPathComponent("config.json"))
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        #expect(await facade.needsConfigRecovery)
        #expect(await facade.config.routes.isEmpty)

        try await facade.recoverMetadataFromLatestSnapshot()
        #expect(await facade.needsConfigRecovery == false)
        #expect(await facade.config.routes.contains { $0.note == "from-snapshot" })

        try Data("{broken-again".utf8).write(to: root.appendingPathComponent("config.json"))
        let facade2 = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade2.bootstrap()
        #expect(await facade2.needsConfigRecovery)
        try await facade2.reinitializeEmptyMetadata()
        #expect(await facade2.needsConfigRecovery == false)
        #expect(await facade2.config.routes.isEmpty)
        let saved = try await store.loadConfig()
        #expect(saved.routes.isEmpty)
    }

    @Test func pendingPreviewAndImportDiff() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-preview-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_p",
                name: "p",
                spec: RouteSpec(
                    network: try IPv4Address("10.50.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        let preview = await facade.pendingPreview()
        #expect(preview.contains { $0.serviceName == "DL-DOCK" && $0.diff != nil })

        let bundle = ExportBundle(
            exportedAt: "t",
            appVersion: "0.1.0",
            groups: [],
            routes: [
                ManagedRoute(
                    id: "rt_new",
                    name: "imported",
                    spec: RouteSpec(
                        network: try IPv4Address("10.60.0.0"),
                        prefixLength: 16,
                        subnetMask: try IPv4Address("255.255.0.0"),
                        gateway: try IPv4Address("10.0.10.1"),
                        serviceName: "OLD-DOCK"
                    ),
                    desiredEnabled: true,
                    createdAt: "t",
                    updatedAt: "t"
                )
            ]
        )
        let unresolved = await facade.previewImport(bundle, serviceMap: [:])
        #expect(unresolved.added.count == 1)
        #expect(unresolved.missingServices == ["OLD-DOCK"])
        #expect(unresolved.unresolvedMissingServices == ["OLD-DOCK"])
        let mapped = await facade.previewImport(bundle, serviceMap: ["OLD-DOCK": "DL-DOCK"])
        #expect(mapped.unresolvedMissingServices.isEmpty)
        #expect(mapped.added.first?.mappedServiceName == "DL-DOCK")
    }

    @Test func snapshotCompareAndOfflineInactive() async throws {
        let (reader, services) = StubScenarios.dualNIC()
        var dock = services[1]
        dock.interfaceSnapshot.linkStatus = .disconnected
        dock.interfaceSnapshot.ipv4Address = nil
        await reader.replaceServices([services[0], dock])
        await reader.replaceKernel(
            (await reader.kernel).filter { $0.interfaceName != "en12" }
        )
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-off-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_off",
                name: "offline",
                spec: RouteSpec(
                    network: try IPv4Address("172.18.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        let report = await facade.applyPendingChanges()
        #expect(report.error == nil)
        let rows = await facade.reconciledRoutes()
        #expect(rows.contains { $0.managed?.id == "rt_off" && $0.status == .configuredInactive })

        let snaps = try await store.listSnapshots(serviceName: "DL-DOCK")
        let compare = try await facade.compareSnapshot(snapshotId: snaps[0].snapshotId)
        #expect(compare.snapshot.beforeSystemRoutes.isEmpty == false || compare.currentSystemRoutes.isEmpty == false)
    }

    @Test func kernelFilterKeywordOriginAndNoise() {
        let entries = [
            KernelRouteEntry(
                destination: "172.18.0.0/16", gateway: "10.0.10.254", interfaceName: "en12", serviceName: "DL-DOCK",
                flags: ["U", "G", "S"], origin: .staticManaged),
            KernelRouteEntry(
                destination: "224.0.0.0/4", gateway: "link#5", interfaceName: "en0", flags: ["U", "m"], origin: .direct),
            KernelRouteEntry(
                destination: "default", gateway: "192.0.2.1", interfaceName: "en0", serviceName: "Wi-Fi",
                flags: ["U", "G"], origin: .systemDefault),
        ]
        let filtered = KernelRouteFilter(keyword: "172.18", origin: .staticManaged, hideNoise: true).apply(entries)
        #expect(filtered.count == 1)
        #expect(filtered[0].destination == "172.18.0.0/16")
        let noisy = KernelRouteFilter(keyword: "", origin: nil, hideNoise: true).apply(entries)
        #expect(!noisy.contains { $0.destination.hasPrefix("224.") })
        let shown = KernelRouteFilter(keyword: "", origin: nil, hideNoise: false).apply(entries)
        #expect(shown.count == 3)
    }

    @Test func batchRebindOrphans() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-orph-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        var config = LocalConfig()
        config.routes = [
            ManagedRoute(
                id: "rt_o1",
                name: "o1",
                spec: RouteSpec(
                    network: try IPv4Address("10.70.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.1"),
                    serviceName: "GONE"
                ),
                desiredEnabled: false,
                createdAt: "t",
                updatedAt: "t"
            ),
            ManagedRoute(
                id: "rt_o2",
                name: "o2",
                spec: RouteSpec(
                    network: try IPv4Address("10.71.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.1"),
                    serviceName: "GONE"
                ),
                desiredEnabled: false,
                createdAt: "t",
                updatedAt: "t"
            ),
        ]
        try await store.saveConfig(config)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        #expect(await facade.reconciledRoutes().filter { $0.status == .orphanedService }.count == 2)
        try await facade.rebindOrphans(routeIds: ["rt_o1", "rt_o2"], targetService: "DL-DOCK")
        await facade.refresh()
        #expect(await facade.reconciledRoutes().filter { $0.status == .orphanedService }.isEmpty)
    }

    @Test func quitApplyWaitsForResult() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        await reader.setFail(true)
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-quit-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        try? await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_q",
                name: "q",
                spec: RouteSpec(
                    network: try IPv4Address("10.80.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        let report = await facade.applyPendingChanges()
        let quitOK = QuitApplyPolicy.shouldCompleteQuit(
            userCancelled: report.userCancelled,
            preflightFailed: report.preflightFailed,
            serviceFailed: report.services.contains { !$0.succeeded },
            hasError: report.error != nil
        )
        #expect(quitOK == false)
        #expect(await privilege.callCount == 0)
    }

    @Test func corruptedConfigStaysPendingAcrossReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "rk-recover-reload-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("{broken".utf8).write(to: root.appendingPathComponent("config.json"))
        let store = FileLocalStore(rootDirectory: root)
        do {
            _ = try await store.loadConfig()
            Issue.record("first load should isolate")
        } catch let error as RouteKitError {
            guard case .configCorrupted = error else {
                Issue.record("wrong error \(error)")
                return
            }
        }
        do {
            _ = try await store.loadConfig()
            Issue.record("missing config after isolation must keep recovery pending")
        } catch let error as RouteKitError {
            guard case .configCorrupted = error else {
                Issue.record("wrong error \(error)")
                return
            }
        }
    }

    @Test func modifyAndDeletePersistentRoute() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-edit-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_edit",
                name: "lab",
                spec: RouteSpec(
                    network: try IPv4Address("172.18.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.1"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        _ = await facade.applyPendingChanges()
        var edited = await facade.config.routes.first { $0.id == "rt_edit" }!
        edited.spec.gateway = try IPv4Address("10.0.10.254")
        try await facade.saveRouteEdit(edited)
        #expect(await facade.hasPendingChanges())
        let modified = await facade.applyPendingChanges()
        #expect(modified.error == nil)
        #expect(await reader.persistent["DL-DOCK"]?.contains { $0.gateway.dotted == "10.0.10.254" } == true)

        try await facade.stageDelete(routeId: "rt_edit")
        let deleted = await facade.applyPendingChanges()
        #expect(deleted.error == nil)
        #expect(await reader.persistent["DL-DOCK"]?.contains { $0.network.dotted == "172.18.0.0" } != true)
    }

    @Test func disabledRouteEditPersistsWithoutPrivilege() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-dis-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_dis",
                name: "standby",
                spec: RouteSpec(
                    network: try IPv4Address("10.8.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.1"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: false,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        var edited = await facade.config.routes.first { $0.id == "rt_dis" }!
        edited.spec.gateway = try IPv4Address("10.0.10.254")
        edited.note = "offline-edit"
        try await facade.saveRouteEdit(edited)
        #expect(await privilege.callCount == 0)
        #expect(await facade.hasPendingChanges() == false)
        let loaded = try await store.loadConfig()
        #expect(loaded.routes.first?.note == "offline-edit")
        #expect(loaded.routes.first?.spec.gateway.dotted == "10.0.10.254")
    }

    @Test func fourChangesAcrossTwoServicesUseOneAuth() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-four-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        let specs: [(String, String, String, String)] = [
            ("rt_a", "10.81.0.0", "10.0.10.254", "DL-DOCK"),
            ("rt_b", "10.82.0.0", "10.0.10.254", "DL-DOCK"),
            ("rt_c", "10.83.0.0", "192.0.2.1", "Wi-Fi"),
            ("rt_d", "10.84.0.0", "192.0.2.1", "Wi-Fi"),
        ]
        for item in specs {
            try await facade.stageNewRoute(
                ManagedRoute(
                    id: item.0,
                    name: item.0,
                    spec: RouteSpec(
                        network: try IPv4Address(item.1),
                        prefixLength: 16,
                        subnetMask: try IPv4Address("255.255.0.0"),
                        gateway: try IPv4Address(item.2),
                        serviceName: item.3
                    ),
                    desiredEnabled: true,
                    createdAt: "t",
                    updatedAt: "t"
                )
            )
        }
        let report = await facade.applyPendingChanges()
        #expect(report.error == nil)
        #expect(await privilege.callCount == 1)
        #expect(await privilege.lastPlans.count == 2)
    }

    @Test func driftReportsExactDiffBeforePrivilege() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-drift-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_d1",
                name: "d1",
                spec: RouteSpec(
                    network: try IPv4Address("10.90.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        await reader.replacePersistent(
            service: "DL-DOCK",
            routes: (await reader.persistent["DL-DOCK"] ?? []) + [
                SystemPersistentRoute(
                    network: try IPv4Address("10.99.0.0"),
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.9")
                )
            ]
        )
        let report = await facade.applyPendingChanges()
        #expect(report.preflightFailed)
        #expect(
            report.drift.contains { diff in
                diff.serviceName == "DL-DOCK"
                    && diff.added.contains { $0.network.dotted == "10.99.0.0" && $0.gateway.dotted == "10.0.10.9" }
            })
        #expect(await privilege.callCount == 0)
    }

    @Test func importSkipMissingService() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-skip-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        let bundle = ExportBundle(
            exportedAt: "t",
            appVersion: "0.1.0",
            groups: [],
            routes: [
                ManagedRoute(
                    id: "rt_skip",
                    name: "skip",
                    spec: RouteSpec(
                        network: try IPv4Address("10.66.0.0"),
                        prefixLength: 16,
                        subnetMask: try IPv4Address("255.255.0.0"),
                        gateway: try IPv4Address("10.0.10.1"),
                        serviceName: "OLD-DOCK"
                    ),
                    desiredEnabled: true,
                    createdAt: "t",
                    updatedAt: "t"
                )
            ]
        )
        let preview = await facade.previewImport(bundle, serviceMap: [:], skippedServices: ["OLD-DOCK"])
        #expect(preview.unresolvedMissingServices.isEmpty)
        #expect(preview.added.isEmpty)
        try await facade.importDisabled(bundle, serviceMap: [:], skippedServices: ["OLD-DOCK"])
        #expect(try await store.loadConfig().routes.isEmpty)
        #expect(await privilege.callCount == 0)
    }

    @Test func lookupReturnsEgressAndProbeCanCancel() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        await reader.setProbeDelay(800)
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m3d-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        let started = ContinuousClock.now
        let lookup = await facade.resolveAndLookup("172.18.177.132")
        #expect(ContinuousClock.now - started < .seconds(1))
        #expect(lookup.interfaceName != nil)
        #expect(lookup.gateway != nil)
        #expect(lookup.serviceName != nil)

        let ip = try IPv4Address("172.18.177.132")
        let probing = Task { await facade.probe(ip) }
        try await Task.sleep(for: .milliseconds(80))
        await facade.cancelProbe()
        let probe = await probing.value
        #expect(probe.state == .cancelled)
    }

    @Test func parseFailureKeepsOriginalPersistentRoutes() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-parse-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        let before = await reader.persistent["DL-DOCK"] ?? []
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_pf",
                name: "pf",
                spec: RouteSpec(
                    network: try IPv4Address("10.22.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        await reader.setFail(true)
        let report = await facade.applyPendingChanges()
        #expect(report.preflightFailed)
        #expect(await privilege.callCount == 0)
        #expect(await reader.persistent["DL-DOCK"] == before)
    }
}

extension StubSystemReadAdapter {
    func replaceServices(_ services: [NetworkService]) {
        self.services = services
    }

    func replaceKernel(_ kernel: [KernelRouteEntry]) {
        self.kernel = kernel
    }
}
