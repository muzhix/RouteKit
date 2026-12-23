import RouteKitDomain
import SwiftUI

struct NetworkInterfacesView: View {
    @Bindable var model: AppModel

    var body: some View {
        List(model.services) { service in
            VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
                HStack {
                    Text(service.serviceName).font(.headline)
                    if service.interfaceSnapshot.isDefaultEgress {
                        Text("默认出口").font(.caption).foregroundStyle(RouteKitColor.active)
                    }
                    if !service.isEnabledInSystem {
                        Text("已停用").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("\(service.hardwarePort) · \(service.deviceName)")
                    .foregroundStyle(.secondary)
                Text(
                    "IP \(service.interfaceSnapshot.ipv4Address?.dotted ?? "无")  网关 \(service.interfaceSnapshot.routerGateway?.dotted ?? "无")"
                )
                .font(RouteKitTypography.mono)
                Text("连接态 \(service.interfaceSnapshot.linkStatus.rawValue) · 永久路由 \(service.persistentRouteCount)")
                    .font(.caption)
            }
            .padding(.vertical, RouteKitSpacing.xs)
        }
    }
}
