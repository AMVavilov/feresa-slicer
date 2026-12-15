// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appModel: AppModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                NavigationSplitView {
                    List(AppDestination.allCases) { destination in
                        Button {
                            appModel.selectedDestination = destination
                        } label: {
                            Label(destination.title, systemImage: destination.systemImage)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(
                            appModel.selectedDestination == destination
                                ? Color.feresaAccent
                                : Color.primary
                        )
                        .accessibilityAddTraits(
                            appModel.selectedDestination == destination ? .isSelected : []
                        )
                    }
                    .listStyle(.sidebar)
                    .navigationTitle("Feresa Slicer")
                } detail: {
                    destinationView(appModel.selectedDestination)
                }
            } else {
                TabView(selection: $appModel.selectedDestination) {
                    ForEach(AppDestination.allCases) { destination in
                        destinationView(destination)
                            .tabItem {
                                Label(destination.title, systemImage: destination.systemImage)
                            }
                            .tag(destination)
                    }
                }
            }
        }
        .tint(.feresaAccent)
    }

    @ViewBuilder
    private func destinationView(_ destination: AppDestination) -> some View {
        switch destination {
        case .model:
            ModelWorkspaceView()
        case .printer:
            ProfileList(kind: .printer)
        case .filament:
            ProfileList(kind: .filament)
        case .print:
            PrintSettingsView()
        case .menu:
            AppMenuView()
        }
    }
}

extension Color {
    static let feresaAccent = Color(red: 0.09, green: 0.62, blue: 0.51)
}
