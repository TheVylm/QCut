# QCut

<p align="center">
  <img src="docs/readme/banner.svg" width="1040" alt="QCut. Бесплатный видеоредактор для Android">
</p>

<p align="center">
  <a href="https://github.com/TheVylm/QCut/releases/download/v0.4.0-beta/QCut-v0.4.0-beta.apk"><img alt="Скачать Android APK" src="https://img.shields.io/badge/Скачать_APK-0.4.0_beta-B698F7?style=for-the-badge"></a>
  <a href="https://github.com/TheVylm/QCut/releases"><img alt="История версий" src="https://img.shields.io/badge/GitHub-История_версий-262626?style=for-the-badge&amp;logo=github"></a>
</p>

QCut — бесплатный видеоредактор для Android 8.0 и новее. Монтируйте видео, добавляйте озвучку и субтитры, сохраняйте MP4 в галерею. Проекты хранятся на устройстве. Для работы не нужен аккаунт, а экспорт не добавляет водяной знак.

## Интерфейс

| Таймлайн | Субтитры | Экспорт |
| :---: | :---: | :---: |
| <img src="docs/readme/editor.png" width="245" alt="Видеоредактор QCut с предпросмотром, таймлайном и дорожками"> | <img src="docs/readme/subtitles.png" width="245" alt="Панель субтитров с выбором шрифта и анимации"> | <img src="docs/readme/export.png" width="245" alt="Настройки экспорта MP4 с выбором разрешения, кодека и битрейта"> |

## Возможности Android-беты

- **Монтаж.** Импорт видео и фото, проекты в форматах 9:16, 16:9, 1:1 и 4:5, масштабируемый таймлайн с кадрами, обрезка, разделение, отмена и повтор правок.
- **Звук.** Добавление музыки, запись озвучки и смешивание звуковых дорожек при экспорте.
- **Речь.** Поиск тихих пауз и подсказки для вырезки слов-паразитов. Выбранные фрагменты можно прослушать перед удалением.
- **Субтитры.** Ручной ввод и распознавание речи, семь вариантов шрифта, плавное появление и масштабирование текста. Субтитры сохраняются в самом видео.
- **Цвет и экспорт.** Яркость, контраст, насыщенность, температура, фильтры и переход через чёрный. MP4 с выбором разрешения от 720p до 4K, кодека H.264 или HEVC и битрейта. Доступность настроек зависит от устройства.

## Установка

1. Скачайте [QCut 0.4.0 beta](https://github.com/TheVylm/QCut/releases/download/v0.4.0-beta/QCut-v0.4.0-beta.apk) и откройте APK на телефоне.
2. Если Android запросит разрешение на установку приложений из этого источника, подтвердите его.
3. Для автосубтитров и распознавания слов-паразитов откройте «Речь» и установите русскую или английскую модель из ZIP. После установки распознавание работает офлайн. Поиск тихих пауз доступен сразу. [Мобильные модели Vosk](https://alphacephei.com/vosk/models)

## Flutter Preview

[Скачать Flutter Preview для Android](https://github.com/TheVylm/QCut/releases/download/flutter-v0.1.0-preview/QCut-Flutter-v0.1.0-preview.apk)

Отдельная сборка для знакомства с переносом QCut на Flutter. В ней доступны локальные проекты, импорт, предпросмотр, обрезка и разделение клипов. Очистка речи и экспорт представлены как демонстрации интерфейса. Preview устанавливается рядом с Android-бетой и хранит проекты отдельно. [Код и описание Flutter-версии](mobile/README.md)

## Сборка и выпуски

Откройте корневой проект в Android Studio с JDK 17 и Android SDK 35. Команда `./gradlew :app:assembleDebug` (в Windows `gradlew.bat :app:assembleDebug`) создаёт APK в `app/build/outputs/apk/debug/`.

Для выпуска увеличьте `versionCode` и обновите `versionName` в `app/build.gradle.kts`, затем отправьте тег `v<versionName>`. GitHub Actions проверит проект, подпишет APK и добавит его вместе с SHA-256 в историю выпусков. Подпись использует секреты репозитория `QCUT_SIGNING_KEY_B64` и `QCUT_STORE_PASSWORD`. Для установки обновлений поверх предыдущей версии сохраняйте тот же ключ и увеличивайте `versionCode`. [GitHub Releases](https://github.com/TheVylm/QCut/releases)
