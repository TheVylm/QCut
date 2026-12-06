package com.qcut.editor.data

import android.content.Context
import android.util.AtomicFile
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

    fun saveProject(project: QCutProject): QCutProject {
        val updated = project.copy(updatedAt = System.currentTimeMillis())
        val file = AtomicFile(File(projectsDir, "${updated.id}.json"))
        val stream = file.startWrite()
        try {
            stream.write(json.encodeToString(updated).toByteArray(Charsets.UTF_8))
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
        return updated
    }

    fun deleteProject(projectId: String) {
        File(projectsDir, "$projectId.json").delete()
    }
}
