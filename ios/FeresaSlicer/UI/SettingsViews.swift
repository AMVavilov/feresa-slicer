// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct AppMenuView: View {
    @AppStorage("appearance.dark") private var darkAppearance = false

    private var version: String {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(name) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Toggle("Dark 3D workspace", isOn: $darkAppearance)
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                    Link("Source code", destination: URL(string: "https://github.com/AMVavilov/feresa-slicer/tree/ios-0.17.2-36")!)
                    Link("Privacy policy", destination: URL(string: "https://github.com/AMVavilov/feresa-slicer/blob/ios-0.17.2-36/docs/apple/PRIVACY.md")!)
                    NavigationLink("Licenses and notices") {
                        OpenSourceNoticesView()
                    }
                    Text("Feresa Slicer uses OrcaCore to slice models on this device.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Menu")
        }
    }
}

struct OpenSourceNoticesView: View {
    @State private var selectedDocument = OpenSourceDocument.notices

    var body: some View {
        VStack(spacing: 0) {
            Picker("Document", selection: $selectedDocument) {
                ForEach(OpenSourceDocument.allCases) { document in
                    Text(document.title).tag(document)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            ScrollView {
                Text(documentText)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom])
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("Licenses and notices")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var documentText: String {
        do {
            return try selectedDocument.text()
        } catch {
            return error.localizedDescription
        }
    }
}
