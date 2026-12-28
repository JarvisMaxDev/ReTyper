# Bug Assessment: сборка держится на устаревшем движке `native`

- **Slug**: deprecated-build-system
- **Created**: 2026-12-28
- **Source**: карточка RT-9 на доске BB Tasks
- **Verdict**: valid
- **Severity**: medium

## Report (summarized)

[Swift Package Manager](https://github.com/swiftlang/swift-package-manager) 6.4 предупреждает, что `--build-system native`
будет удалён. Флаг записан в `build.sh`, обоих заданиях CI и проверках. Однажды смена движка уже привела к тому,
что в приложение попал старый бинарник из другого каталога.

## Reproduction

Сравнение в `retyper-tests` (Xcode 27.1, Swift 6.4), [данные](evidence/engines.txt):

| | `native` | по умолчанию (`swiftbuild`) |
|---|---|---|
| Каталог release | свой для каждой архитектуры | общий `.build/out/Products/Release` |
| Поле `sdk` в бинарнике | 27.0 | **12.0** |
| `minos` | 12.0 | 12.0 |
| Модульные тесты | 143/143 | 143/143 |

Просто убрать флаг нельзя по двум причинам:

1. Вторая архитектура затирает первую, и `lipo` из CI не находит файлы по прежним путям.
2. По полю `sdk` macOS выбирает оформление и поведение приложения. С `sdk 12.0` панель вернулась бы к старому виду.

## Suspected Code Paths

- `build.sh`, `.github/workflows/build.yml` (два задания), `scripts/test-build-path.sh`, `Tools/ReTyperStand/vm-guest.sh`.

## Proposed Remediation

**Preferred**: движок по умолчанию, отдельный `--scratch-path` для каждой архитектуры, путь файла спрашивать у той же
команды с теми же аргументами, версию SDK передавать компоновщику явно и проверять готовый файл. Один скрипт
для локальной сборки, CI и машины.

**Alternatives**: `--arch arm64 --arch x86_64` одной командой собирает обе архитектуры, но поле `sdk` остаётся 12.0, а
старые версии Swift делают это через другой движок. Переменные `SDKROOT` и `MACOSX_DEPLOYMENT_TARGET` поле `sdk`
[не меняют](evidence/sdk-field.txt).

## Risks & Considerations

- В CI стоит Xcode 26.6 со Swift старше 6.4, там движок по умолчанию другой. Скрипт не должен зависеть от раскладки каталогов.

## Open Questions

Почему новый движок пишет в `sdk` минимальную версию, не выяснено.
