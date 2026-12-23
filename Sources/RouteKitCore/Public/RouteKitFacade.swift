import Foundation
import RouteKitDomain

public actor RouteKitFacade {
    public let reader: any SystemReadAdapter
    public let privilege: any PrivilegeExecutor
    public let store: any LocalStorePort
    public let clock: any Clock
    public let ids: any IDGenerator

    public private(set) var config: LocalConfig
    public private(set) var services: [NetworkService] = []
    public private(set) var kernelRoutes: [KernelRouteEntry] = []
    public private(set) var systemRoutes: [String: [SystemPersistentRoute]] = [:]
    public private(set) var lastError: String?
    public private(set) var configWarning: String?

    public init(
        reader: any SystemReadAdapter,
        privilege: any PrivilegeExecutor,
        store: any LocalStorePort,
        clock: any Clock = SystemClock(),
        ids: any IDGenerator = ULIDGenerator()
    ) {
        self.reader = reader
        self.privilege = privilege
        self.store = store
        self.clock = clock
        self.ids = ids
        self.config = LocalConfig()
    }

    public func bootstrap() async {
        do {
            config = try await store.loadConfig()
        } catch let error as RouteKitError {
            lastError = error.code
        } catch {
            lastError = String(describing: error)
        }
        await refresh()
    }

    public func refresh() async {
        do {
            services = try await reader.listNetworkServices()
            kernelRoutes = try await reader.getKernelRoutes()
            lastError = nil
        } catch {
            lastError = (error as? RouteKitError)?.code ?? String(describing: error)
        }
    }

    public func dataDirectoryPath() -> String { store.dataDirectoryPath() }
}
