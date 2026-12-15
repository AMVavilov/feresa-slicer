// SPDX-License-Identifier: AGPL-3.0-only
package tech.g24.feresaslicer.ui

import org.junit.Assert.assertEquals
import org.junit.Test

class AppVersionDisplayTest {
    @Test
    fun `formats Russian application version`() {
        assertEquals(
            "Версия 0.17.1-alpha.1 · сборка 34",
            appVersionDisplayText(
                versionName = "0.17.1-alpha.1",
                versionCode = 34,
                language = UiLanguage.RUSSIAN,
            ),
        )
    }

    @Test
    fun `formats English application version`() {
        assertEquals(
            "Version 0.17.1-alpha.1 · build 34",
            appVersionDisplayText(
                versionName = "0.17.1-alpha.1",
                versionCode = 34,
                language = UiLanguage.ENGLISH,
            ),
        )
    }
}
