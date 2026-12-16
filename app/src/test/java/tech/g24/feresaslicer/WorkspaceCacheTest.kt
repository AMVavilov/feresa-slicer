// SPDX-License-Identifier: AGPL-3.0-only
package tech.g24.feresaslicer

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.util.UUID

class WorkspaceCacheTest {
    @get:Rule val cache = TemporaryFolder()
    private val id = UUID.randomUUID()

    @Test fun removesOnlyScratchFromPreviousProcess() {
        val stale = listOf(
            "feresa-model-$id.stl", "feresa-slicer-output-$id.gcode", "feresa-orca-$id.ini",
            "feresa-slicer-plate-$id.stl", "feresa-slicer-plate-$id.stl.tmp",
            "feresa-source-123.model", "feresa-model-123.stl.part", "feresa-model-123.stl.part.tmp",
            ".feresa-slicer-output-$id.gcode.feresa-123.tmp",
        ).map(cache::newFile)
        val retained = listOf(
            "feresa-model-user.stl", "feresa-model-$id.stl.bak", "feresa-model-$id.3mf",
            "feresa-slicer-output-custom.gcode", "printer.ini", "feresa_slicer_settings.xml",
        ).map(cache::newFile)
        val nested = cache.newFolder("WebView").resolve("feresa-model-$id.stl").apply { writeText("keep") }
        WorkspaceCache().prepare(cache.root)
        stale.forEach { assertFalse(it.name, it.exists()) }
        (retained + nested).forEach { assertTrue(it.name, it.isFile) }
    }

    @Test fun activityRecreationAndSecondImportKeepActiveFiles() {
        val session = WorkspaceCache()
        session.prepare(cache.root)
        val model = cache.newFile("feresa-model-$id.stl")
        val output = cache.newFile("feresa-slicer-output-$id.gcode")
        session.prepare(cache.root)
        assertTrue(model.isFile && output.isFile)
        WorkspaceCache().prepare(cache.root)
        assertFalse(model.exists() || output.exists())
    }
}
