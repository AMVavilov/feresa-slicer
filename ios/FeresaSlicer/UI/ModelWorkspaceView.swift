// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct ModelWorkspaceView: View {
    @EnvironmentObject private var job: SliceJob
    @EnvironmentObject private var appModel: AppModel
    @AppStorage("appearance.dark") private var darkAppearance = false
    @AppStorage("printer.bedWidth") private var bedWidth = 220.0
    @AppStorage("printer.bedDepth") private var bedDepth = 220.0
    @State private var showsImporter = false
    @State private var showsCameraPresets = false
    @State private var cameraRequest = CameraPresetRequest.initial
    @State private var sceneState = ViewerSceneState.empty
    @State private var viewerErrorMessage: String?

    var body: some View {
        ZStack {
            FeresaModelViewer(
                model: job.preview(for: appModel.selectedModel),
                darkAppearance: darkAppearance,
                bedWidth: bedWidth,
                bedDepth: bedDepth,
                cameraRequest: cameraRequest,
                sceneState: $sceneState,
                errorMessage: $viewerErrorMessage
            )
            .ignoresSafeArea(edges: .top)

            if let model = appModel.selectedModel,
               model.format == .gcode {
                ContentUnavailableView(
                    "Preview unavailable",
                    systemImage: "cube.transparent",
                    description: Text("G-code is already sliced. Open an STL, OBJ or 3MF to create a new toolpath.")
                )
                .padding(24)
            }

            VStack(spacing: 12) {
                topControls
                Spacer()
                if job.preparing { ProgressView("Reading geometry…").padding().background(.regularMaterial) }
                if let problem = job.modelError { Text(problem).padding().background(.regularMaterial) }
                bottomControls
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
        .fileImporter(
            isPresented: $showsImporter,
            allowedContentTypes: [.data],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task { await appModel.importDocuments(from: urls) }
            case .failure(let error):
                appModel.importErrorMessage = error.localizedDescription
            }
        }
        .alert("Import failed", isPresented: importErrorBinding) {
            Button("OK", role: .cancel) { appModel.importErrorMessage = nil }
        } message: {
            Text(appModel.importErrorMessage ?? "")
        }
        .alert("Preview failed", isPresented: viewerErrorBinding) {
            Button("OK", role: .cancel) { viewerErrorMessage = nil }
        } message: {
            Text(viewerErrorMessage ?? "")
        }
    }

    private var topControls: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack {
                modelSummary
                Spacer()
                Button {
                    showsCameraPresets.toggle()
                } label: {
                    Image(systemName: showsCameraPresets ? "camera.fill" : "camera")
                        .font(.title2)
                        .frame(width: 48, height: 48)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
                }
                .accessibilityLabel("Camera views")
            }

            if showsCameraPresets {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(CameraPreset.allCases) { preset in
                            Button {
                                cameraRequest = cameraRequest.next(preset)
                            } label: {
                                VStack(spacing: 3) {
                                    Image(systemName: "camera")
                                    Text(preset.title)
                                        .font(.caption2)
                                }
                                .frame(minWidth: 64, minHeight: 54)
                            }
                            .buttonStyle(.bordered)
                            .tint(cameraRequest.preset == preset ? .feresaAccent : .secondary)
                        }
                    }
                    .padding(6)
                }
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: showsCameraPresets)
    }

    private var modelSummary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(appModel.selectedModel?.displayName ?? String(localized: "No model selected"))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            if job.preview(for: appModel.selectedModel) != nil && !job.settings.printer.isEmpty {
                if sceneState.insideBed {
                    Text("Within print bed")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Text("Outside print bed")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private var bottomControls: some View {
        HStack(spacing: 10) {
            Button {
                showsImporter = true
            } label: {
                if job.part == nil {
                    Label("Open model", systemImage: "folder")
                } else {
                    Label("Open model", systemImage: "folder").labelStyle(.iconOnly)
                }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("workspace.openModel")
            .disabled(appModel.isImporting)

            if job.part != nil {
                Button { appModel.selectedDestination = .print } label: {
                    Label("Slice", systemImage: "square.3.layers.3d")
                }.buttonStyle(.borderedProminent)
            }
            if appModel.isImporting {
                ProgressView()
                    .controlSize(.regular)
                    .accessibilityLabel("Importing model")
            }

            if !appModel.models.isEmpty {
                Menu {
                    ForEach(appModel.models) { model in
                        Button(model.displayName) { appModel.selectedModelID = model.id }
                    }
                } label: {
                    Label("Models", systemImage: "square.stack.3d.up").labelStyle(.iconOnly)
                }
                .buttonStyle(.bordered)
            }
        }
        .controlSize(.large)
        .padding(10)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.14), radius: 12, y: 5)
    }

    private var importErrorBinding: Binding<Bool> {
        Binding(
            get: { appModel.importErrorMessage != nil },
            set: { if !$0 { appModel.importErrorMessage = nil } }
        )
    }

    private var viewerErrorBinding: Binding<Bool> {
        Binding(
            get: { viewerErrorMessage != nil },
            set: { if !$0 { viewerErrorMessage = nil } }
        )
    }
}
