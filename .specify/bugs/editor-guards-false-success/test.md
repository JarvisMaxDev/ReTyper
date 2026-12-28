# Bug Verification: защитный стенд редактора принимает пропуски и сбои за успех

- **Slug**: editor-guards-false-success
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

Полные и одиночные прогоны совпадают, намеренный дефект и три вида негодного прогона не принимаются за успех.
Проверки выполнены в `retyper-tests`, VS Code 1.140.0, каждый прогон в новом процессе редактора.

## Checks Performed

| Check | Command / Action | Result | Code |
|-------|------------------|--------|------|
| Самопроверка | `run-editor-guards.sh --self-test` | 11/11 | 0 |
| Основной набор, исходники `0003e62` | без флагов | 8/8 | 0 |
| Окна | `--window-only` | 2/2 | 0 |
| Защита | `--secure-only` | 1/1 | 0 |
| Одиночные случаи | `--scenario=` typing, field-change, terminal, foreign-editor-copy | 4/4, как в полном прогоне | 0 |
| v0.11.1, до исправления первой замены | три набора | 8/8, 2/2, 1/1 | 0 |
| Профиль с запросом доверия | без флагов | терминал `setup`, остальные 7 прошли | 2 |
| Намеренный дефект: проверка контекста отключена | без флагов | `typing` = `fail` | 1 |
| ReTyper не запущен | `--secure-only` | `setup` | 2 |
| Нет аргументов | `run-editor-guards.sh` | подсказка | 2 |

## Output Excerpts

[Основной](evidence/main-8.json), [окна](evidence/window-2.json), [защита](evidence/secure-1.json), v0.11.1:
[основной](evidence/v0.11.1-main-8.json), [окна](evidence/v0.11.1-window-2.json), [защита](evidence/v0.11.1-secure-1.json).
Негодные: [запрос доверия](evidence/trust-prompt.json), [дефект](evidence/defect-on-purpose.json),
[без ReTyper](evidence/no-retyper.json).

## Residual Risks

- Наборы не проверяют первую замену после запуска: дерево доступности готовит сам стенд. Её проверяет
  `run-editor-recovery.sh`.
- Стенд запускается вручную, в CI его нет.
- Ветка, где система не доставила хоткей при Secure Input, в этих прогонах не возникала.

## Recommendation

Закрыть: критерии карточки выполнены.
