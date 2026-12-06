package com.qcut.editor

import android.graphics.Color
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.qcut.editor.data.ProjectRepository
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.screens.EditorScreen
import com.qcut.editor.ui.screens.ExportScreen
import com.qcut.editor.ui.screens.HomeScreen
import com.qcut.editor.ui.screens.RenderScreen
import com.qcut.editor.ui.theme.QCutColors
import com.qcut.editor.ui.theme.QCutTheme

private enum class AppScreen { HOME, EDITOR, EXPORT, RENDER }

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT)
        )
        val repository = ProjectRepository(applicationContext)

        setContent {
            QCutTheme {
                Surface(Modifier.fillMaxSize(), color = QCutColors.Background) {
                    Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                        QCutApp(repository)
                    }
                }
            }
        }
    }
}

@Composable
private fun QCutApp(repository: ProjectRepository) {
    var screen by rememberSaveable { mutableStateOf(AppScreen.HOME) }
    var activeId by rememberSaveable { mutableStateOf<String?>(null) }
    var projects by remember { mutableStateOf(repository.listProjects()) }
    val project = projects.find { it.id == activeId }
    val context = LocalContext.current

    fun startQuickExport() {
        screen = if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.P &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
        ) AppScreen.EXPORT else AppScreen.RENDER
    }

    fun saveProject(updated: QCutProject) {
        val saved = repository.saveProject(updated)
        activeId = saved.id
        projects = listOf(saved) + projects.filterNot { it.id == saved.id }
    }

    if (screen == AppScreen.HOME || project == null) {
        HomeScreen(
            projects = projects,
            onCreateProject = { ratio ->
                val names = projects.map { it.name }.toSet()
                val name = generateSequence(1) { it + 1 }.map { "Проект $it" }.first { it !in names }
                saveProject(QCutProject(name = name, aspectRatio = ratio))
                screen = AppScreen.EDITOR
            },
            onOpenProject = {
                activeId = it.id
                screen = AppScreen.EDITOR
            },
            onDeleteProject = {
                repository.deleteProject(it.id)
                projects = repository.listProjects()
            }
        )
        return
    }

    Box(Modifier.fillMaxSize()) {
        EditorScreen(
            project, ::saveProject,
            onBack = { screen = AppScreen.HOME }, onExport = { screen = AppScreen.EXPORT },
            onQuickExport = ::startQuickExport
        )
        if (screen == AppScreen.EXPORT) {
            ExportScreen(project, onUpdateConfig = { saveProject(project.copy(exportConfig = it)) },
                onBack = { screen = AppScreen.EDITOR }, onStartRender = { screen = AppScreen.RENDER })
        }
        if (screen == AppScreen.RENDER) {
            Surface(Modifier.fillMaxSize(), color = QCutColors.Background) {
                RenderScreen(project, onDone = { screen = AppScreen.EDITOR }, onCancel = { screen = AppScreen.EXPORT })
            }
        }
    }
}
