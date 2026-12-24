# Made This Home для Android и Windows

Для Android 9 и новее нужен актуальный Android System WebView. Установите APK и разрешите установку из выбранного источника только на время установки. Для обновления используйте APK с той же подписью.

Для Windows 10/11 x64 распакуйте ZIP целиком и запустите MadeThisHome.exe рядом с DLL. Нужны .NET Framework 4.8 и [Edge WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). EXE без цифровой подписи издателя. Проверить архив можно командой Get-FileHash и файлом SHA256SUMS.

Вход через браузер с возвратом на http://127.0.0.1:8765/callback и проверкой state. После успешного входа вернитесь в приложение. Токен остаётся в нативной части, защищён Android Keystore или Windows DPAPI. Локальное избранное и история подсказок очищаются при выходе из аккаунта.

Доступны деморежим, комнаты, переключение питания, яркость, запуск сценариев, фильтры, избранное, подсказки по времени суток, показания датчиков, диагностика и две темы. Команды зависят от возможностей Яндекс API. Обновления проверяются при запуске, установка вручную. Оформление комнат, подробные графики, автоматизация и системные интеграции Apple в этот выпуск не входят.

## Сборка

Linux, ImageMagick, zip, Python 3. В MTH_SDK должны находиться jdk (JDK 17), build/android-15 (Android Build Tools 35), platform/android-35, net (dotnet runtime 8), а также распакованные NuGet в каталогах fx (Microsoft.NETFramework.ReferenceAssemblies.net48 1.0.3), roslyn (Microsoft.Net.Compilers.Toolset 4.11.0), edge (Microsoft.Web.WebView2 1.0.2903.40). Задайте MTH_KEYSTORE и MTH_PASSWORD_FILE путями к приватным файлам вне репозитория. Запустите bash Portable/build.sh. Подготовленные файлы находятся в dist. Перед сборкой укажите номер в build-version.txt. В Portable/packages замените только пакеты для выбранных платформ и пересчитайте SHA256SUMS. Файл version.txt оставлен для старых клиентов. Для отдельного выпуска не меняйте его и корневой VERSION. Запускайте Portable downloads с выбором windows, android или both. Не публикуйте ключи подписи.
