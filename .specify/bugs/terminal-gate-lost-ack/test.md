# Bug Verification: очередь ввода терминала не освобождается, если подтверждение пропущено

- **Slug**: terminal-gate-lost-ack
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

Зависание воспроизведено живьём на прежнем коде и не повторяется после исправления. Проверки выполнены
в `retyper-tests` (macOS 26.6.2, arm64). Прежняя сборка — исходники `e7684a7`.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Новые тесты на прежнем коде | `swift test --filter TerminalInputGateTests` | fail, как ожидалось | падают оба новых теста |
| Живая серия, прежняя сборка | `evidence/gate-live.sh` | fail, как ожидалось | Secure Input сразу после клавиш: зависание 2/2; через 2–400 мс: 8/8 без зависания |
| Живая серия, новая сборка | то же | pass | 10/10, хоткей отвечает |
| Весь набор | `swift test` | pass | 138/138 |
| Терминал | `run.sh --terminal`, один повтор | pass | 23/23, включая Enter через 0, 10, 30 и 80 мс |
| Журнал | поиск тестовых строк | pass | 0 совпадений |

## Output Excerpts

[Тесты до](evidence/unit-before.txt), живая серия [до](evidence/live-before.txt) и [после](evidence/live-after.txt),
[терминал](evidence/terminal-23.json).

Правка затрагивает только очередь терминала, поэтому обычные поля и VS Code повторно не прогонялись.

## Residual Risks

- Проверка на основном компьютере не выполнялась.

## Recommendation

Закрыть: исходный сценарий проверен до и после.
