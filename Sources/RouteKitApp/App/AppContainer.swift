import Foundation
import RouteKitCore

enum AppContainer {
    static func makeFacade(stub: Bool) async -> RouteKitFacade {
        #if DEBUG
            if stub {
                return await DebugBootstrap.makeStubFacade()
            }
        #endif
        return ProductionBootstrap.makeFacade()
    }
}
