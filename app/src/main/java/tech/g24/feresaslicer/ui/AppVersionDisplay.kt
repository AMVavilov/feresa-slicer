// SPDX-License-Identifier: AGPL-3.0-only
package tech.g24.feresaslicer.ui

internal fun appVersionDisplayText(
    versionName: String,
    versionCode: Int,
    language: UiLanguage,
): String = when (language) {
    UiLanguage.RUSSIAN -> "Версия $versionName · сборка $versionCode"
    UiLanguage.ENGLISH -> "Version $versionName · build $versionCode"
}
