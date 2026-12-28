# Bug Verification: статус разрешений в панели не соответствует доступу

- **Slug**: permission-status-stale
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Checks Performed

`retyper-tests`, macOS 26.6.2. Приложение открыто через LaunchServices, права менялись в «Системных настройках» с
паролем администратора гостя (с разрешения владельца). Процесс ReTyper во всех строках один и тот же, без перезапуска.

| Check | Прежняя `b877060` | Новая |
|-------|-------------------|-------|
| Без разрешений | оба `Fix →` | оба `Fix →` |
| Панель открыли до выдачи, затем выдали Accessibility | хоткей молчит; Accessibility `Fix →`, Input Monitoring `OK` | оба `OK`, замены 12/12 |
| Отозвали Accessibility | | оба `Fix →`, после смены программы перехватчики сняты |
| Вернули Accessibility | | оба `OK`, замены 12/12 |
| Выдали только Input Monitoring | | Accessibility `Fix →`, Input Monitoring `OK`, хоткей переключает раскладку |
| Затем добавили Accessibility | | оба `OK`, появился перехватчик Терминала, замены 12/12 |
| Панель открыта трижды | не перечитывается | перечитывается, строки и «Quit» на месте, новых запросов нет |
| Ссылки строк | | открывают Accessibility и Input Monitoring |
| Полный набор `all` на окончательном коде | | pass, [журнал](evidence/full-set.txt) |

## Output Excerpts

[Сигналы macOS](evidence/live-signals.txt), [панель](evidence/after.png).

После выдачи Input Monitoring macOS сама [предлагает «Quit & Reopen»](evidence/input-monitoring-only.png). Перезапуск не нужен,
поэтому своей подсказки в ReTyper нет.

## Residual Risks

- Проверено на одной версии macOS. На 12–15 поведение разрешений может отличаться.

## Recommendation

Закрыть после выпуска.
