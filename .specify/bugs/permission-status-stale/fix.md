# Bug Fix: статус разрешений в панели не соответствует доступу

- **Slug**: permission-status-stale
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Строка Input Monitoring показывает настоящий доступ к клавиатуре, панель перечитывает оба разрешения при каждом открытии.
Без доступа ReTyper не слушает клавиши и ждёт, а получив его, запускает мониторинг целиком, вместе с Терминалом.
То же происходит, если доступ отозвали во время работы или выдали разрешения в другом порядке.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Sources/ReTyper/KeyboardMonitor.swift` | modified | `canTap`: можно ли сейчас создать перехватчик |
| `Sources/ReTyper/AppDelegate.swift` | modified | `updateMonitoring`: при запуске и при смене активного приложения |
| `Sources/ReTyper/PopoverViewController.swift` | modified | обе строки разрешений |

Обновление панели при открытии добавлено вместе с [автозапуском](../autostart-false-state/fix.md).

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

Первый вариант опирался на `CGPreflightListenEventAccess`. Проверка с настоящей выдачей прав показала, что так
приложение не заметит разрешение до перезапуска. Вариант заменён до выпуска.

## Follow-ups

Нет.
