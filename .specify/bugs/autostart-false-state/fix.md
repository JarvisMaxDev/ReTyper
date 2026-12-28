# Bug Fix: панель показывает автозапуск, которого нет

- **Slug**: autostart-false-state
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Переключатель показывает состояние, прочитанное у macOS при каждом открытии и после каждой попытки. Если изменение
не удалось, рядом написано `Could not change`. Если запуск запретил сам пользователь, написано `Allow in Settings →`,
нажатие открывает нужный раздел.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Sources/ReTyper/LoginItem.swift` | added | служба macOS 13+, файл macOS 12, четыре состояния |
| `Sources/ReTyper/SettingsManager.swift` | modified | сохранённое значение больше не считается истиной |
| `Sources/ReTyper/PopoverViewController.swift` | modified | подпись, перечитывание при открытии, строки не сдвигаются при пересборке |
| `Sources/ReTyper/StatusBarController.swift` | modified | обновляет панель перед показом |
| `Tests/ReTyperTests/LoginItemTests.swift` | added | 15 тестов |

На macOS 13+ старый файл автозапуска заменяется службой при включении и удаляется при выключении.

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

При живой проверке найден старый дефект: после пересборки строки панели съезжали на 13 точек влево и вниз
(раньше это было видно после выбора раскладки). Исправлен здесь, потому что теперь панель пересобирается при каждом открытии.

## Follow-ups

Нет.
