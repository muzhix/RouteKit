import Testing

@testable import RouteKitCore

struct SmokeTests {
    @Test func stubScenarioBuildsDualNIC() {
        let (_, services) = StubScenarios.dualNIC()
        #expect(services.count == 2)
        #expect(services.contains { $0.interfaceSnapshot.isDefaultEgress })
    }
}
