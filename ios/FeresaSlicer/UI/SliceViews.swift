// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

enum ProfileKind: String {
    case printer = "printers", filament = "filaments", process = "processes"
    var title: LocalizedStringKey {
        switch self { case .printer: "Printer"; case .filament: "Filament"; case .process: "Process" }
    }
    func current(_ item: Settings) -> String {
        switch self { case .printer: item.printer; case .filament: item.filament; case .process: item.process }
    }
}

struct ProfileList: View {
    let kind: ProfileKind
    @EnvironmentObject private var job: SliceJob
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    var body: some View {
        NavigationStack {
            Group {
                if job.loading {
                    ProgressView("Loading print profiles…")
                } else if job.catalog.isEmpty {
                    Button("Retry") { Task { await job.start() } }
                } else if kind != .printer && job.settings.printer.isEmpty {
                    Button("Choose a printer") { app.selectedDestination = .printer }
                } else {
                    let items = job.catalog[kind.rawValue] ?? []
                    List(items.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { name in
                        Button {
                            Task {
                                await job.choose(kind, name)
                                if kind == .process { dismiss() }
                            }
                        } label: {
                            HStack {
                                Text(verbatim: name).foregroundStyle(.primary)
                                Spacer()
                                if kind.current(job.settings) == name { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    .searchable(text: $search)
                    .disabled(job.slicing)
                    .overlay { if items.isEmpty { ContentUnavailableView("No compatible profiles", systemImage: "printer") } }
                }
            }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if kind == .process {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
            }
        }
    }
}

struct PrintSettingsView: View {
    @EnvironmentObject private var job: SliceJob
    @EnvironmentObject private var app: AppModel
    @State private var processPicker = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { app.selectedDestination = .model } label: {
                        Label(job.part?.name ?? String(localized: "Open model"), systemImage: "cube")
                    }
                    choice(.printer) { app.selectedDestination = .printer }
                    choice(.filament) { app.selectedDestination = job.settings.printer.isEmpty ? .printer : .filament }
                    choice(.process) { processPicker = true }.disabled(job.settings.printer.isEmpty)
                } footer: {
                    Text("Slices the selected model using local profiles. Embedded project settings are ignored.")
                }
                if !job.settings.process.isEmpty { overrides }
            }
            .disabled(job.slicing || job.loading)
            .navigationTitle("Print")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $processPicker) { ProfileList(kind: .process) }
            .safeAreaInset(edge: .bottom) { actionBar }
        }
    }
    private func choice(_ kind: ProfileKind, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(kind.title).font(.caption).foregroundStyle(.secondary)
                    let value = kind.current(job.settings)
                    if value.isEmpty { Text("Select a profile") } else { Text(verbatim: value) }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
        }.accessibilityIdentifier(kind.rawValue)
    }
    private var overrides: some View {
        Section("Overrides") {
            Picker("Layer height", selection: $job.settings.height) {
                Text("Profile").tag(0)
                ForEach([8,10,12,16,20,24,28,30,32], id: \.self) { v in
                    Text(String(format: "%.2f mm", Double(v) / 100)).tag(v)
                }
            }
            Picker("Infill", selection: $job.settings.infill) {
                Text("Profile").tag(-1)
                ForEach([0,5,10,15,20,25,30,40,50,75,100], id: \.self) { v in Text("\(v)%").tag(v) }
            }
            Picker("Wall loops", selection: $job.settings.walls) {
                Text("Profile").tag(0)
                ForEach(1...8, id: \.self) { v in Text(String(v)).tag(v) }
            }
            Picker("Support", selection: $job.settings.supports) {
                Text("Profile").tag(-1)
                Text("Off").tag(0)
                Text("On").tag(1)
            }
        }
    }
    @ViewBuilder private var actionBar: some View {
        VStack(spacing: 8) {
            if job.slicing || job.preparing || job.loading {
                let taskName = job.slicing ? job.stage : String(localized: "Loading…")
                let progress = job.slicing ? job.progress : 0
                if progress > 0 { ProgressView(value: Double(progress), total: 100) }
                else { ProgressView() }
                Text(taskName).font(.footnote).lineLimit(2)
            } else if let output = job.result {
                HStack {
                    Text("\(output.layers) layers")
                    Spacer()
                    Text(String(format: "%.2f g", output.grams))
                    Spacer()
                    Text(Duration.seconds(output.seconds).formatted(.time(pattern: .hourMinuteSecond)))
                }.font(.subheadline.monospacedDigit())
                if !output.warnings.isEmpty {
                    ScrollView { Text(output.warnings.joined(separator: "\n")).font(.caption) }
                        .frame(maxHeight: 55)
                }
                ShareLink(item: output.url) {
                    Label("Export G-code", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }.accessibilityIdentifier("export")
            } else if job.catalog.isEmpty {
                Button("Retry") { Task { await job.start() } }
            } else {
                Button { Task { await job.slice() } } label: {
                    Label("Slice", systemImage: "square.3.layers.3d").frame(maxWidth: .infinity)
                }.disabled(!job.ready).accessibilityIdentifier("slice")
            }
        }.controlSize(.large).buttonStyle(.borderedProminent).padding().background(.regularMaterial)
    }

}
