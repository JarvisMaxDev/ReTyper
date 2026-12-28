# Bug Verification: вставка не отменяется при смене поля или буфера после копирования

- **Slug**: paste-recipient-change
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

На v0.11.2 текст живьём попадал в другое и в парольное поле, чужая запись в буфере терялась. После
исправления этого нет ни в обычном поле macOS, ни в приложении на Electron. Все проверки выполнены
в `retyper-tests` (macOS 26.6.2, arm64) на исходниках этого коммита.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Воспроизведение до исправления | `run.sh --recipient` | fail, как ожидалось | 1/4, прошёл только контроль |
| После исправления | `run.sh --recipient` | pass | 4/4 |
| Electron 45.8.2, до | 24 случая | 21/24 | все три отказа: текст в чужом поле |
| Electron 45.8.2, после | 24 случая | pass | 24/24, ложных отмен нет, в том числе в поле, которое перерисовывается при выделении |
| Весь набор | `swift test` | pass | 136/136 |
| Быстрые серии | `--rapid`, `--rapid --copy-race` | pass | 3/3 и 3/3 |
| Копирование и защита | `--copy-race`, `--secure-input`, `--secure-field` | pass | по 1/1 |
| Обычные поля | `run.sh` | 10/11 | сценарий 7: известный дефект стенда на ANSI, RT-6 |
| VS Code 1.140.0, холодный запуск | девять сценариев | pass | 9/9 |
| VS Code, запреты | `EditorRecoveryGuards` | 6/8, без шага с панелью 6/6 | `typing` и `field-change` не начинались: фокус вне редактора; на v0.11.2 так же |
| Терминал | `run.sh --terminal`, один повтор | pass | 23/23 |
| Упаковка | `test-package-release.sh`, `test-build-path.sh` | pass | |
| Журнал | поиск тестовых строк | pass | 0 совпадений |
| Выпуск [v0.11.3](https://github.com/JarvisMaxDev/ReTyper/releases/tag/v0.11.3) | [run 52309546820](https://github.com/JarvisMaxDev/ReTyper/actions/runs/52309546820) | pass | 138/138, DMG и ZIP: обе архитектуры, minos 12.0, подпись прежняя, SHA-256 DMG `261cfe36…c0fc62` = Homebrew `ca293fd` |
| Полный набор на тех же исходниках приложения | `run-in-vm.sh all` | pass | все режимы, см. `specs/006-vm-test-runner/verification.md` |

## Output Excerpts

[До](evidence/recipient-red.json), [после](evidence/recipient-green.json), [снимок](evidence/recipient-green.png),
Electron [до](evidence/electron-old.txt) и [после](evidence/electron-new.txt), [запреты VS Code](evidence/vscode-guards.txt).

Первый прогон Electron был непригоден: стенд запускал бинарник напрямую, у такого процесса нет `launchDate`,
ReTyper не запрашивал дерево доступности и не видел полей. Итоговые прогоны идут через `open`.

## Residual Risks

- Защита от смены поля действует, только если приложение сообщает поле. Не сообщают: приложение Electron
  при первой замене после запуска (дерево ещё строится) и Electron, запущенный напрямую из терминала.
- Electron сообщает о смене фокуса с задержкой (измерено 2–41 мс). Смена в последние миллисекунды перед ⌘V
  может остаться незамеченной.
- Проверка на основном компьютере не выполнялась.

## Recommendation

Закрыть: исходные сценарии проверены до и после, регрессии нет.
