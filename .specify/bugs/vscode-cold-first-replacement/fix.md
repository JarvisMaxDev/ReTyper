# Bug Fix: первая замена после запуска VS Code не выполняется

- **Slug**: vscode-cold-first-replacement
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Если у VS Code ещё нет фокусного поля, ReTyper один раз на запуск редактора запрашивает дерево
доступности и ждёт поле не дольше 3 с. Проверки поля, окна, защиты и метаданных не ослаблены.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Sources/ReTyper/SystemReplacementHost.swift` | modified | `bindVSCodeEditor`, `EditorFieldWait`, срок запроса |
| `Tests/ReTyperTests/EditorMetadataFlowTests.swift` | added tests | `EditorFieldWaitTests`, 4 теста |

## Tests Added or Updated

- `testFieldThatAppearsLaterIsAwaited`, `testMissingFieldEndsAtTheDeadline`,
  `testNoWaitWhenNothingWasRequested`, `testChangedContextStopsWaitingEvenIfAFieldAppears`.

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

- Попытка запроса теперь не запоминается только при ошибке `cannotComplete` (приложение занято).
  Это касается и обычного пути других приложений Electron.
- Срок считается от запроса, а не от хоткея: если первое ожидание отменено вводом, следующий
  хоткей дождётся остатка.

## Follow-ups

- RT-7: на VS Code 1.140 во втором окне фокус держит экран приветствия; штатный стенд этого не
  проверяет и даёт ложный отказ `foreign-editor-copy` и слабый успех `window-change`.
- Подготовка при активации VS Code убрала бы задержку первой замены (~2,1 с). Решает владелец.
