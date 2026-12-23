import SwiftUI

struct ShellView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $model.selection) { item in
                Label(item.title, systemImage: item.symbol)
                    .tag(item)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(alignment: .leading) {
                if let error = model.lastError {
                    Text(error).padding()
                }
                switch model.selection {
                case .staticRoutes:
                    EmptyStateView(text: "M0 骨架：静态路由视图将在 M1 落地")
                case .kernel:
                    EmptyStateView(text: "M0 骨架：系统路由表将在 M1 落地")
                case .interfaces:
                    EmptyStateView(text: "M0 骨架：网络接口视图将在 M1 落地")
                }
            }
        }
    }
}
