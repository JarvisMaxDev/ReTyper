# Bug Verification: первая замена после запуска VS Code не выполняется

- **Slug**: vscode-cold-first-replacement
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

На свежем профиле VS Code 1.140.0 (`accessibilitySupport=auto`) первое выделение заменяется в обоих
направлениях. Запрещённые получатели вставку не получают ни на холодном, ни на прогретом редакторе.
Среда: `retyper-tests`, macOS 26.6.2 arm64.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| До исправления | холодный запуск, сборка с RT-1 | fail, как ожидалось | `partial-forward`, документ не изменён |
| Первый вызов вперёд + повторы | драйвер редактора, свежий процесс | pass 9/9 | итог первой замены через 2,15 с |
| Первый вызов назад + повторы | `--reverse-first`, свежий процесс | pass 9/9 | 2,14 с |
| Холодный запуск: поиск, терминал | `coldguard`, отдельный процесс на случай | pass 2/2 | фокус подтверждён: `input`, `xterm-helper-textarea` |
| Холодный запуск: ввод и смена приложения во время ожидания | `coldguard` | pass 2/2 | документ, второй файл и буфер целы |
| Прогретый защитный набор | `EditorRecoveryGuards` | pass 8/8 | в том числе чужая запись в буфер |
| Смена окна | `--window-only`, фокус в редакторе | pass 2/2 | см. ниже |
| Весь набор | `swift test --build-system native` | pass 132/132 | |
| Обычные поля | `run.sh`, `--rapid`, `--copy-race` | 10/11, 3/3, 1/1 | сценарий 7: RT-6 |
| Журнал | поиск тестовых строк | pass | 0 совпадений |

`--window-only` сначала дал отказ `foreign-editor-copy` по 3 из 3 и на исходной, и на новой сборке.
Без ReTyper копирование во втором окне тоже не работало: фокус был на кнопке экрана приветствия
(`onboarding-a-signin-btn`). После закрытия экрана обе сборки проходят 2/2.

Отсутствие и повреждение метаданных проверены модульными тестами, живьём не вызывались.

## Output Excerpts

[Вперёд](evidence/cold-forward.json), [назад](evidence/cold-backward.json),
[холодные запреты](evidence/cold-guards.txt), [прогретые](evidence/guards.json), [окно](evidence/window-ok.json).
Исходники пробников: `evidence/coldguard.swift`, `evidence/axprobe.swift`.

## Residual Risks

- Первая замена после каждого запуска VS Code занимает около 2 с: задержку задаёт Electron.
- Проверена одна версия VS Code; расширения отключены.

## Recommendation

Закрыть ошибку: холодный запуск и запреты проверены живьём.
