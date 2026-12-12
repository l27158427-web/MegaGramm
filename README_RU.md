# MegaGramm для Android

Это Android-проект, который упаковывает текущую HTML-версию MegaGramm в приложение WebView. Внутри лежит `app/src/main/assets/index.html` — исходная версия MegaGramm с входом по email.

## Как получить APK через GitHub (без установки Android Studio)

1. Создай репозиторий на https://github.com/new (например, `MegaGramm-Android`).
2. Распакуй архив проекта и загрузи в репозиторий **все файлы и папки**, включая `.github`.
3. Открой вкладку **Actions** репозитория.
4. Выбери workflow **Build MegaGramm APK** и нажми **Run workflow**. Если workflow не появился, сначала сделай commit в ветку `main`.
5. После завершения сборки открой запуск workflow и скачай artifact **MegaGramm-debug-apk**.
6. Распакуй скачанный ZIP — внутри будет `app-debug.apk`. Перешли APK на Android и установи. Если Android спросит, разреши установку приложений из этого источника.

## Сборка через Android Studio

Открой папку проекта в Android Studio с установленным Android SDK 35 и JDK 17, дождись Gradle Sync, затем выбери **Build → Build Bundle(s) / APK(s) → Build APK(s)**. APK появится в `app/build/outputs/apk/debug/`.

## Важно

- Это debug APK для тестирования, не подписанный релиз для Google Play.
- В текущем HTML аккаунты сохраняются локально на устройстве через localStorage. Для настоящих аккаунтов с подтверждением email нужен серверный Auth (например, Supabase/Firebase).
- Не добавляй секретные серверные ключи в HTML или APK.
