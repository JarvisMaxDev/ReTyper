# Bug Fix: буфер обмена теряется при двух быстрых заменах

- **Slug**: rapid-clipboard-restore
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Состояние буфера одной замены собрано в `ClipboardSession`. Новая замена перехватывает ещё не
выполненное восстановление предыдущей вместе с исходным снимком, а не сохраняет временный текст.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Sources/ReTyper/ClipboardSession.swift` | added | снимок, номер изменения, срок и перехват восстановления |
| `Sources/ReTyper/SystemReplacementHost.swift` | modified | обычный путь и путь VS Code используют одну сессию |
| `Tests/ReTyperTests/ClipboardSessionTests.swift` | added | 8 тестов на отдельном именованном буфере |
| `Tools/ReTyperStand/Driver.swift`, `run.sh` | modified | режим `--rapid` |
| `Tools/ReTyperStand/EDITOR-RECOVERY.md` | modified | описание режима |

## Tests Added or Updated

- `testSecondReplacementBeforeRestoreKeepsTheOriginalClipboard`, `testThreeReplacementsInARowKeepTheOriginalClipboard` — исходная потеря.
- `testControlSecondReplacementAfterRestore` — контроль с паузой после таймера.
- `testPreviousRestoreNeverLooksLikeTheNextCopy` — таймер не подменяет результат ⌘C следующей замены.
- `testRestoreWaitsForTheFirstPasteWhenTheSecondReplacementStopsEarly` — буфер вернётся, но не раньше срока первой вставки.
- `testCopyBetweenReplacementsIsTheClipboardToRestore`, `testCopyAfterRapidReplacementsIsNeverOverwritten`,
  `testUserShortcutAfterTheFirstReplacementStillPreventsRestore` — пользовательское копирование.

## Local Verification

Все прогоны выполнены в `retyper-tests`; результаты в [test.md](test.md).

## Deviations from Assessment

- Сессия наследует и счётчик пользовательских ⌘C/⌘X первой замены: сочетание, нажатое между
  заменами, но ещё не дошедшее до буфера, по-прежнему отменяет восстановление.
- Интервал в стенде меряется от итога первой замены до отправки второго хоткея (< 0,4 с): время
  второго преобразования включает задержки копирования и давало ложный пропуск.

## Follow-ups

- RT-4: проверка получателя и чужой записи непосредственно перед обычной вставкой.
- Стенд `--secure-field` нестабилен и до исправления: раскладка иногда не переключается, см. test.md.
