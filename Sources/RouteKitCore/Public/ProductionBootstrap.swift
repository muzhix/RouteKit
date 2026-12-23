import Foundation
import RouteKitDomain
import RouteKitStorage
import RouteKitSystem

public enum ProductionBootstrap {
    public static func makeFacade() -> RouteKitFacade {
        RouteKitFacade(
            reader: MacOSSystemReadAdapter(),
            privilege: AppleScriptPrivilegeExecutor(),
            store: FileLocalStore()
        )
    }
}

public enum DebugSupport {
    public static func isStubRequested(arguments: [String] = CommandLine.arguments) -> Bool {
        if arguments.contains("--stub") { return true }
        return ProcessInfo.processInfo.environment["ROUTEKIT_USE_STUB"] == "1"
    }
}
