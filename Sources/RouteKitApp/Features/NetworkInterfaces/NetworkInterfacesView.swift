import RouteKitDomain
import SwiftUI

struct NetworkInterfacesView: View {
    @Bindable var model: AppModel

    var body: some View {
        let _ = model.language
        List(model.services) { service in
            VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
                HStack {
                    Text(service.serviceName).font(.headline)
                    if service.interfaceSnapshot.isDefaultEgress {
                        Text(Strings.defaultEgress).font(.caption).foregroundStyle(RouteKitColor.active)
                    }
                    if !service.isEnabledInSystem {
                        Text(Strings.disabledInSystem).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("\(service.hardwarePort) · \(service.deviceName)")
                    .foregroundStyle(.secondary)
                Text(
                    Strings.interfaceAddressLine(
                        ip: service.interfaceSnapshot.ipv4Address?.dotted ?? Strings.noneValue,
                        gateway: service.interfaceSnapshot.routerGateway?.dotted ?? Strings.noneValue
                    )
                )
                .font(RouteKitTypography.mono)
                Text(
                    Strings.interfaceStatusLine(
                        linkStatus: Strings.linkStatusLabel(service.interfaceSnapshot.linkStatus),
                        persistentRouteCount: service.persistentRouteCount
                    )
                )
                .font(.caption)
            }
            .padding(.vertical, RouteKitSpacing.xs)
        }
    }
}
