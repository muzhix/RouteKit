import SwiftUI
import RouteKitDomain

struct DriftDiffView: View {
    let diffs: [ExternalDriftDiff]
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text("检测到外部漂移，已在授权前拦截").font(.title2)
            ForEach(diffs, id: \.serviceName) { diff in
                VStack(alignment: .leading) {
                    Text(diff.serviceName).font(.headline)
                    if !diff.added.isEmpty {
                        Text("新增：\(describe(diff.added))").font(RouteKitTypography.mono)
                    }
                    if !diff.removed.isEmpty {
                        Text("删除：\(describe(diff.removed))").font(RouteKitTypography.mono)
                    }
                    if !diff.modified.isEmpty {
                        Text("修改：\(describe(diff.modified))").font(RouteKitTypography.mono)
                    }
                }
            }
            Button("刷新并保留外部路由", action: onRefresh)
        }
        .padding(RouteKitSpacing.xl)
        .frame(minWidth: 420)
    }

    private func describe(_ routes: [SystemPersistentRoute]) -> String {
        routes.map { "\($0.network.dotted)/\($0.prefixLength) -> \($0.gateway.dotted)" }.joined(separator: ", ")
    }
}
