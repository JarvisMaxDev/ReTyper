# Bug Fix: вставка не отменяется при смене поля или буфера после копирования

- **Slug**: paste-recipient-change
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Операция запоминает поле, в котором началась. Если до ⌘V приложение сообщает другое или парольное поле
либо буфер изменил кто-то другой, вставки нет: переключается только раскладка, чужая запись остаётся.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Sources/ReTyper/SystemReplacementHost.swift` | modified | `recipientIsUnchanged` перед ⌘C, ⌘V и служебными клавишами; `paste` возвращает признак отправки |
| `Sources/ReTyper/ClipboardSession.swift` | modified | `replaceCopy`: временный текст пишется только поверх нашего копирования |
| `Sources/ReTyper/ReplacementFlow.swift` | modified | отказ вставки не считается заменой, собственное выделение снимается |
| `Tools/ReTyperStand/{Stand,Driver}.swift`, `run.sh`, `EDITOR-RECOVERY.md` | modified | сценарии `--recipient` |

## Tests Added or Updated

- `ReplacementFlowTests`: `testRefusedPasteIsNotAReplacementAndDropsOnlyReTypersOwnSelection`.
- `ClipboardSessionTests`: три теста: чужая запись, повтор того же текста, отмена после записи.

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

- Поле запоминается и тогда, когда приложение Electron ответило только после запроса дерева доступности.

## Follow-ups

- RT-7: штатные `typing` и `field-change` после шага с панелью терминала начинаются с фокусом на кнопке,
  а не в редакторе, и дают ложный отказ. Так же ведёт себя v0.11.2.
