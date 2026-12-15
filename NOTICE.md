# Notices

Copyright (C) 2026 Feresa Slicer contributors.

Feresa Slicer is an independent project. The project is intended to integrate
slicing technology derived from OrcaSlicer while preserving the requirements
of GNU AGPL version 3.

OrcaSlicer is Copyright its respective contributors and is distributed under
GNU AGPL version 3:

https://github.com/OrcaSlicer/OrcaSlicer

The Android APK includes a generated subset of OrcaSlicer's system
printer-profile catalog. Source revision and details are recorded in
`THIRD_PARTY_NOTICES.md`. It also includes a source-built ARM64 slicing engine
based on the pinned OrcaSlicer Mobile source revision recorded there. Feresa's
Android build omits the OCCT-backed STEP, SVG-object, and TextShape paths and
packages no Open CASCADE runtime.

Android engine source revision (CodeMasterCody3D/OrcaSlicer-Mobile)
6fc2e14b9a222301f4432cee26d7ab37d3be86d0.

The iOS build links the OrcaCore static library and bundles a
subset of upstream vendor profiles from angelo-hub/orcaslicer, revision
19503506f8496ec164b534007d46f7f82207079e (AGPL-3.0). Source and build files:
https://github.com/angelo-hub/orcaslicer/tree/19503506f8496ec164b534007d46f7f82207079e
OrcaSlicer upstream baseline 3880f2c58ec392ed2bd5938ab31c9c7c496c0eb2.
Copyright the respective OrcaSlicer, PrusaSlicer, Bambu Studio, Slic3r and
mobile fork contributors. Feresa adds an Objective-C++ interface, geometry
normalization, an offline SwiftUI client and G-code export.

The optional proprietary Bambu networking plugin is intentionally excluded.
The working product name, icons, and visual identity are not affiliated with
or endorsed by OrcaSlicer or Bambu Lab.

The application viewer bundles Three.js under the MIT License. Build tooling
also uses esbuild under the MIT License. See `THIRD_PARTY_NOTICES.md`.

Feresa Slicer for iOS 0.17.2 (36), modified 2026-12-15.
Source, build instructions and license notices for this release are at
https://github.com/AMVavilov/feresa-slicer/tree/ios-0.17.2-36
