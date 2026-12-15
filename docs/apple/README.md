# Feresa Slicer for iPhone and iPad

## Local slicing in 0.17.2 (36)

The SwiftUI app uses the arm64 OrcaCore XCFramework through an Objective-C++ adapter and a Swift actor.

Select a printer, a compatible filament and a process. Open an STL, OBJ or 3MF in Files or the model library. Tap Slice to review the selection and settings, then Slice to generate G-code. Export G-code opens the system share sheet, including Save to Files. The app slices the selected document. Geometry is normalized to binary STL for both the viewer and the engine. Embedded print configuration, plate layout, painting and custom G-code are not transferred. The engine may arrange multiple objects inside a document. The viewer shows a rectangular approximation of the printer bed. Only model geometry is previewed.

The import limit is 64 MB per input and two million triangles after conversion. These limits do not bound native decompression memory. Large, untrusted and malformed projects require further hardening before distribution.

## Rebuild

Use Xcode with an arm64 iOS Simulator, XcodeGen, Node.js, npm, Git, and GitHub CLI with read access to upstream Actions artifacts. From the full repository, run the following.

```bash
npm ci
scripts/orca-ios/prepare-core.sh
scripts/build-ios-simulator.sh
```

These steps prepare the Xcode project, offline viewer and engine resources. Open ios/FeresaSlicer.xcodeproj, choose an arm64 simulator and run the FeresaSlicer scheme. Use Product > Test to run XCTest. The default test profile is Prusa MK3S 0.4 nozzle with Generic PLA @Prusa and 0.20mm Speed @MK3S 0.4. These settings are fixtures, not printer recommendations.

[Upstream source](https://github.com/angelo-hub/orcaslicer/tree/19503506f8496ec164b534007d46f7f82207079e) and [CI run](https://github.com/angelo-hub/orcaslicer/actions/runs/39386872470) identify the exact engine. The preparation script checks the archive SHA-256 and compares public headers with the pinned source. The artifact can expire. Set FERESA_IOS_ARCHIVE to an existing verified artifact ZIP to populate an empty cache. The script installs a subset of seven vendor libraries. The embedded engine and profiles differ from the Android 6fc2e14 baseline.

## Device archive

Run from the repository root after preparing the resources. Set TEAM_ID to your own Apple Developer team. For your own build, choose a bundle ID registered to your team in ios/project.yml and regenerate the project. This release uses tech.g24.feresa.ios.

```bash
xcodebuild -project ios/FeresaSlicer.xcodeproj -scheme FeresaSlicer -configuration Release -destination 'generic/platform=iOS' -archivePath "$PWD/Feresa.xcarchive" DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGNING_ALLOWED=NO archive
```

Sign the archive during export with automatic signing and the app-store-connect method. Keep manageAppVersionAndBuildNumber disabled to preserve the build number.

## Release checks

- Compare identical profiles, fixture geometry, G-code and statistics across platforms. The two Orca pressure-advance line projects contain modifier parts. The iOS native mesh excludes them while the Android geometry importer currently flattens them into the mesh.
- Test large files, memory pressure, backgrounding, Files associations and printer workflows with physical Apple devices. Verify toolpaths independently before using them for a real print.
- Complete the project's AGPL and App Store distribution review, including availability of corresponding source for all shipped engine components.
- Verify distribution signing and provisioning for tech.g24.feresa.ios, the App Store Connect app record, privacy and export answers, TestFlight and review materials. A local unsigned Release build cannot be installed from the App Store.
