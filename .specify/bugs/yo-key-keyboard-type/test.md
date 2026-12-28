# Bug Verification: стенд проверяет «ё» клавишей, которой нет на ANSI

- **Slug**: yo-key-keyboard-type
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| До исправления | `run.sh` | 10/11 | сценарий 7 |
| После исправления | `run.sh`, `retyper-tests`, тип 198, ANSI | pass | 12/12 |
| Таблица сценариев | `run.sh --self-test` | pass | 15/15: ANSI, ISO, JIS и неизвестный тип |
| Преобразование на ANSI и ISO | `testYoKeyDependsOnTheKeyboardType` | pass | |
| Весь набор | `swift test` | pass | 139/139 |
| Другие режимы драйвера | `--recipient`, `--rapid`, `--copy-race`, `--secure-field` | pass | 4/4, 3/3, 1/1, 1/1 |

## Output Excerpts

[Отчёт](evidence/native-12.json) с типом клавиатуры, вводом и ожиданием, снимки [ё](evidence/yo-ansi-after.png) и
[§](evidence/section-sign-ansi-after.png), [самопроверка](evidence/self-test.txt).

## Residual Risks

- Живой прогон на клавиатуре ISO в этой работе не выполнялся: в машине только ANSI.

## Recommendation

Закрыть: критерии карточки выполнены.
