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
| Выпуск [v0.11.3](https://github.com/JarvisMaxDev/ReTyper/releases/tag/v0.11.3) | [run 52309546820](https://github.com/JarvisMaxDev/ReTyper/actions/runs/52309546820) | pass | 138/138, DMG и ZIP: обе архитектуры, minos 12.0, подпись прежняя, SHA-256 DMG `261cfe36…c0fc62` = Homebrew `ca293fd` |
| Полный набор на тех же исходниках приложения | `run-in-vm.sh all` | pass | все режимы, см. `specs/006-vm-test-runner/verification.md` |

## Output Excerpts

[Тесты до](evidence/unit-before.txt), живая серия [до](evidence/live-before.txt) и [после](evidence/live-after.txt),
[терминал](evidence/terminal-23.json).

Правка затрагивает только очередь терминала, поэтому обычные поля и VS Code повторно не прогонялись.

## Residual Risks

- Проверка на основном компьютере не выполнялась.

## Recommendation

Закрыть: исходный сценарий проверен до и после.
