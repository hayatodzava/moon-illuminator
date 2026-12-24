# Как выпускать обновления «Луны»

Приложение проверяет **последний опубликованный релиз** GitHub-репозитория
`hayatodzava/moon-illuminator` и скачивает файлы только из его ассетов.
Релиз должен быть обычным (не draft и не prerelease), иначе GitHub не отдаёт
его через `releases/latest`.

## Что должно быть в релизе

| Ассет | Назначение |
|---|---|
| `moon-app-<версия>.apk` | APK для самообновления приложения. Приложение показывает кнопку и открывает `browser_download_url` в браузере. |
| `moon-controller-<версия>.bin` | Образ прошивки ESP8266 для загрузки в лампу. |
| `firmware.json` | Манифест: версия, имя `.bin`, размер и SHA‑256. Без него приложение не предложит обновление прошивки. |

Пример `firmware.json`:

```json
{
  "version": "0.2.0",
  "file": "moon-controller-0.2.0.bin",
  "sha256": "4c596ab14c1ec614cdb92f8e2ac3a29128e9d7e8592145aa7bc6055998c28cf2",
  "size": 407312,
  "notes": "82 светодиода, комнатный датчик, забывание Wi‑Fi, OTA из приложения."
}
```

`notes` необязателен; если его нет, экран обновлений покажет текст релиза.
`file` должен совпадать с именем приложенного `.bin`; `size` — с его реальным
размером. Приложение дополнительно проверяет SHA‑256 после скачивания и
отказывается сохранять файл при несовпадении.

## Порядок выпуска

1. **Поднять версии.**
   - прошивка: `FIRMWARE_VERSION` в `moon_controller/config.h`;
   - приложение: `version:` в `moon_app/pubspec.yaml` (например `0.3.0+3`) и
     `kAppVersion`/`kAppBuild` в `moon_app/lib/app_info.dart` — тест
     `app_info_test` в `updater_test.dart` следит за совпадением;
   - при необходимости обновить заметки в `README.md`.
2. **Собрать и проверить прошивку.**

   ```powershell
   $arduino = "$env:LOCALAPPDATA\Programs\Arduino IDE\resources\app\lib\backend\resources\arduino-cli.exe"
   & $arduino compile --fqbn "esp8266:esp8266:d1_mini:eesz=4M2M" --build-path .tools/build_moon moon/moon_controller
   .\moon\moon_controller\tests\run_tests.cmd
   Copy-Item .tools\build_moon\moon_controller.ino.bin moon\moon_controller\dist\moon-controller-0.2.0.bin -Force
   ```

3. **Собрать и проверить приложение.**

   ```powershell
   cd moon\moon_app
   E:\sdk\flutter\bin\flutter.bat analyze
   E:\sdk\flutter\bin\flutter.bat test
   E:\sdk\flutter\bin\flutter.bat build apk --release
   Copy-Item build\app\outputs\flutter-apk\app-release.apk dist\moon-app-0.2.0.apk -Force
   ```

   Новые зависимости проверять на отсутствие `jni`: `path_provider_android`
   закреплён на `2.2.23`, `shared_preferences_android` — на `2.4.28`, иначе
   сборка пытается скачать NDK 28.2. Шрифты и golden-снимки должны обновляться
   через `flutter test test/golden_test.dart --update-goldens`.
4. **Посчитать хеши и размеры**, записать их в `firmware.json` (SHA в нижнем
   регистре, размер в байтах):

   ```powershell
   Get-FileHash moon\moon_controller\dist\moon-controller-0.2.0.bin -Algorithm SHA256
   Get-FileHash moon\moon_app\dist\moon-app-0.2.0.apk -Algorithm SHA256
   (Get-Item moon\moon_controller\dist\moon-controller-0.2.0.bin).Length
   ```

5. **Закоммитить исходники и поставить тег** `vX.Y.Z`, затем запушить ветку и
   тег в `https://github.com/hayatodzava/moon-illuminator`.
6. **Создать релиз с ассетами** (из корня публикуемого каталога, там где рядом
   лежат файлы):

   ```powershell
   gh release create v0.2.0 --repo hayatodzava/moon-illuminator `
     --title "Луна v0.2.0" --notes-file RELEASE_NOTES.md `
     moon-app-0.2.0.apk moon-controller-0.2.0.bin firmware.json
   ```

   Проверить, что релиз не черновик и не «pre-release», а `releases/latest`
   отдаёт нужный тег. Можно проверить из PowerShell:
   `Invoke-RestMethod https://api.github.com/repos/hayatodzava/moon-illuminator/releases/latest`.
7. **Проверить обновление на телефоне:** открыть экран «Обновления», нажать
   «Проверить обновления», скачать и установить APK. Для прошивки — скачать
   на телефон и загрузить в лампу, дождаться перезагрузки и строки «обновлена».

## Ограничения и предупреждения

- **Первый переход на OTA.** Прошивка v0.1.0 не имеет `/api/update`, а
  приложение v0.1.0 — экрана обновлений. Поэтому v0.2.0 один раз ставится
  вручную: прошивка по USB, APK — установкой файла. Все следующие версии
  можно ставить из приложения.
- **Подпись APK.** Сейчас release подписывается Android Debug key. Для
  обновления поверх установленной версии подпись должна совпадать; если
  перейдёте на собственный keystore, пользователям придётся один раз
  переустановить приложение. Храните ключ вне репозитория.
- **Эндпоинты без авторизации.** `/api/update`, `/api/state`, расписание и
  `/api/wifi/forget` доступны любому в домашней сети. Не пробрасывайте порт 80
  в интернет; OTA принимает только образ, подписанный/проверяемый загрузчиком
  ESP8266, но подмену на другую прошивку ESP8266 это не исключает.
- **Питание при OTA.** Не выключайте лампу во время записи. При обрыве питания
  возможна порча образа — тогда нужна повторная прошивка по USB.
- **Откат.** GitHub `releases/latest` не откатывается автоматически. Чтобы
  вернуть старую версию, приложите её как новый релиз с большим номером или
  прошейте вручную.
- **Репозиторий с исходниками.** На GitHub публикуется содержимое папки `moon/`
  (её корень): `moon_controller/`, `moon_app/`, `docs/`, README, этот файл.
  Торшер из локального `esp-projects/torcher/` в публичный репозиторий Луны не
  входит. Локальные `dist/`, `.tools/`, `secrets.h*, ota_secrets.h`, `AGENTS.md`,
  `build/` и `.dart_tool/` не коммитить.
