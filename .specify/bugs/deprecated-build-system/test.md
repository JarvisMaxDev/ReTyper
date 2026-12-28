# Bug Verification: сборка держится на устаревшем движке `native`

- **Slug**: deprecated-build-system
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Checks Performed

Всё в `retyper-tests`: macOS 26.6.2, Xcode 27.1, Swift 6.4.

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Чистая универсальная сборка | `build-universal.sh` | pass | обе архитектуры, `minos 12.0`, SDK 27.0 |
| Повторная после правки исходника | `build-universal.sh` | pass | файл другой, то есть свежий |
| Прежний движок | `RETYPER_BUILD_SYSTEM=native` | pass | тот же результат |
| Сборка без явного SDK | намеренно убран флаг | отказ | скрипт заметил `sdk 12.0` и остановился |
| Поиск пути | `test-build-path.sh` | pass | старый файл, нет файла, ошибка сборки, пробелы в пути, аргументы запроса |
| Модульные тесты | `swift test` | pass | 143/143 |
| Упаковка | `test-package-release.sh` | pass | |
| Живые сценарии на универсальном бинарнике | `vm-guest.sh all` | pass | поля 12/12, получатель 4/4, серии 3/3 и 3/3, копирование, защита, Терминал 23/23 |
| VS Code на том же файле | `vm-guest.sh editor` | pass | 9/9, запреты 8/8, смена окна 2/2 |

## Output Excerpts

[Сборки](evidence/universal-build.txt), [полный набор](evidence/full-set.txt).

Первый прогон `all` остановился с кодом 2 перед VS Code: macOS после загрузки снова открыла TextEdit с окнами
прошлого прогона. Это ошибка стенда, она исправлена отдельным коммитом, поэтому часть VS Code запущена вторым заходом.

## Residual Risks

- В CI другой Xcode (26.6) со своим движком по умолчанию. Это проверяет сборка на GitHub после отправки.
- Половина x86_64 собрана и сверена, но на процессоре Intel не запускалась.

## Recommendation

Закрыть после успешной сборки на GitHub.
