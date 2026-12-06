package com.qcut.editor

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import com.qcut.editor.data.ProjectRepository
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.screens.EditorScreen
import com.qcut.editor.ui.screens.ExportScreen
import com.qcut.editor.ui.screens.HomeScreen
import com.qcut.editor.ui.screens.RenderScreen
import com.qcut.editor.ui.theme.QCutColors
import com.qcut.editor.ui.theme.QCutTheme

enum class AppScreen { HOME, EDITOR, EXPORT, RENDER }

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repository = ProjectRepository(applicationContext)

        setContent {
            QCutTheme {
                Surface(modifier = Modifier.fillMaxSize(), color = QCutColors.Background) {
                    var currentScreen by remember { mutableStateOf(AppScreen.HOME) }
                    var projects by remember { mutableStateOf(repository.listProjects()) }
                    var activeProject by remember { mutableStateOf<QCutProject?>(null) }

                    fun saveAndRefresh(proj: QCutProject) {
                        activeProject = proj
                        repository.saveProject(proj)
                        projects = repository.listProjects()
                    }

                    when (currentScreen) {
                        AppScreen.HOME -> HomeScreen(
                            projects = projects,
                            onCreateProject = { ratio ->
                                val newProj = QCutProject(
                                    name = "Проект ${projects.size + 1}",
                                    aspectRatio = ratio
                                )
                                saveAndRefresh(newProj)
                                currentScreen = AppScreen.EDITOR
                            },
                            onOpenProject = { proj ->
                                activeProject = proj
                                currentScreen = AppScreen.EDITOR
                            },
                            onDeleteProject = { proj ->
                                repository.deleteProject(proj.id)
                                projects = repository.listProjects()
                            }
                        )

                        AppScreen.EDITOR -> {
                            val proj = activeProject
                            if (proj != null) {
                                EditorScreen(
                                    project = proj,
                                    onUpdateProject = { saveAndRefresh(it) },
                                    onBack = { currentScreen = AppScreen.HOME },
                                    onExport = { currentScreen = AppScreen.EXPORT }
                                )
                            }
                        }

                        AppScreen.EXPORT -> {
                            val proj = activeProject
                            if (proj != null) {
                                ExportScreen(
                                    project = proj,
                                    onUpdateConfig = { cfg -> saveAndRefresh(proj.copy(exportConfig = cfg)) },
                                    onBack = { currentScreen = AppScreen.EDITOR },
                                    onStartRender = { currentScreen = AppScreen.RENDER }
                                )
                            }
                        }

                        AppScreen.RENDER -> {
                            val proj = activeProject
                            if (proj != null) {
                                RenderScreen(
                                    project = proj,
                                    onDone = { currentScreen = AppScreen.EDITOR },
                                    onCancel = { currentScreen = AppScreen.EXPORT }
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
