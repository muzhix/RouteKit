import RouteKitDomain
import SwiftUI

struct DriftDiffView: View {
    let diffs: [ExternalDriftDiff]
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text(Strings.driftInterceptTitle).font(.title2)
            ForEach(diffs, id: \.serviceName) { diff in
                VStack(alignment: .leading) {
                    Text(diff.serviceName).font(.headline)
                    if !diff.added.isEmpty {
                        Text(Strings.driftAdded(describe(diff.added))).font(RouteKitTypography.mono)
                    }
                    if !diff.removed.isEmpty {
                        Text(Strings.driftRemoved(describe(diff.removed))).font(RouteKitTypography.mono)
                    }
                    if !diff.modified.isEmpty {
                        Text(Strings.driftModified(describe(diff.modified))).font(RouteKitTypography.mono)
                    }
                }
            }
            Button(Strings.refreshKeepExternal, action: onRefresh)
        }
        .padding(RouteKitSpacing.xl)
        .frame(minWidth: 420)
    }

    private func describe(_ routes: [SystemPersistentRoute]) -> String {
        routes.map { "\($0.network.dotted)/\($0.prefixLength) -> \($0.gateway.dotted)" }.joined(separator: ", ")
    }
}
