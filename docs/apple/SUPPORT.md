# Feresa Slicer support

Feresa Slicer 0.17.2 runs on iPhone and iPad with iOS or iPadOS 17 or later. No account, printer connection or subscription is required to slice a model.

## From a model to G-code

1. Open an STL, OBJ or 3MF using the folder button. You can also open the document from Files.
2. Check the preview. Feresa imports geometry. It uses local print profiles and does not preserve multi-plate layout, painting, modifiers or embedded printer commands.
3. Select your printer and nozzle size under Printer. Choose a compatible Filament.
4. Open Print and select a Process. Leave the overrides at Profile to use the preset values. Tap Slice.
5. Review the layer count, print time estimate, material estimate and any warnings. Choose Export G-code and Save to Files. Check the toolpaths and machine settings independently before printing.

## Troubleshooting

- If Slice is unavailable, check the model and all three profiles. Changing the printer resets incompatible settings.
- If a project does not fit, try exporting one part at a time from your desktop slicer. Each input must be no larger than 64 MB and have at most two million triangles after conversion. Available memory may impose lower limits.
- For an example, download [the 10 mm cube](../../ios/FeresaSlicerTests/multipart.3mf). With Prusa MK3S 0.4 nozzle, Generic PLA @Prusa and 0.20mm Speed @MK3S 0.4 the expected result is 50 layers. This example tests the app. Use profiles for your own printer before printing.

## Get help

[Report a problem to the Feresa maintainers](https://github.com/AMVavilov/feresa-slicer/issues/new). Include your device model, iOS version, the app version from Menu and the steps to reproduce the issue. Reports are public. Omit personal details and private files.

[Privacy policy](PRIVACY.md) · [Build instructions](README.md)
