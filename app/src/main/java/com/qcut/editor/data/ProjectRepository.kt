package com.qcut.editor.data

import android.content.Context
import com.qcut.editor.model.QCutProject
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

class ProjectRepository(context: Context) {
    private val projectsDir = File(context.filesDir, "qcut_projects").apply { mkdirs() }
    private val json = Json {
        ignoreUnknownKeys = true
        prettyPrint = true
    }

    fun listProjects(): List<QCutProject> {
        return projectsDir.listFiles { file -> file.extension == "json" }
            ?.mapNotNull { file ->
                runCatching { json.decodeFromString<QCutProject>(file.readText()) }.getOrNull()
            }
            ?.sortedByDescending { it.updatedAt }
            ?: emptyList()
    }

    fun saveProject(project: QCutProject) {
        val updated = project.copy(updatedAt = System.currentTimeMillis())
        val file = File(projectsDir, "${updated.id}.json")
        file.writeText(json.encodeToString(updated))
    }

    fun deleteProject(projectId: String) {
        File(projectsDir, "$projectId.json").delete()
    }
}
