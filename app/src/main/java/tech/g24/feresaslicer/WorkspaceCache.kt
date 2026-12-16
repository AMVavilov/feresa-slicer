// SPDX-License-Identifier: AGPL-3.0-only
package tech.g24.feresaslicer

import java.io.File

/**
 * The plate and pending export live only in memory. Once the process exits no
 * workspace can reference its normalized meshes, temporary INIs or G-code.
 * Call on a worker before the first writer, including direct VIEW intents.
 */
internal class WorkspaceCache {
    private var prepared = false

    @Synchronized
    fun prepare(directory: File) {
        if (prepared) return
        // Never sweep again while a model, export, or printer upload could be active.
        prepared = true
        directory.listFiles()?.forEach { file ->
            if (scratch.matches(file.name) && file.isFile) file.delete()
        }
    }

    companion object {
        val process = WorkspaceCache()
        private const val ID = "[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}"
        private val scratch = Regex(
            """feresa-model-$ID\.stl|feresa-slicer-output-$ID\.gcode|feresa-orca-$ID\.ini""" +
                """|feresa-slicer-plate-$ID\.stl(?:\.tmp)?|feresa-source-[0-9]+\.model""" +
                """|feresa-model-[0-9]+\.stl\.part(?:\.tmp)?|\.feresa-slicer-output-$ID\.gcode\.feresa-[0-9]+\.tmp""",
        )
    }
}
