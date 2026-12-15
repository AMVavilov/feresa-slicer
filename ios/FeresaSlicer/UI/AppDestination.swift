// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

enum AppDestination: String, CaseIterable, Identifiable {
    case model
    case printer
    case filament
    case print
    case menu

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .model: "Model"
        case .printer: "Printer"
        case .filament: "Filament"
        case .print: "Print"
        case .menu: "Menu"
        }
    }

    var systemImage: String {
        switch self {
        case .model: "cube.transparent"
        case .printer: "printer.fill"
        case .filament: "record.circle"
        case .print: "wrench.and.screwdriver.fill"
        case .menu: "gearshape.fill"
        }
    }
}
