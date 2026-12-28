# Bug Assessment: статус разрешений в панели не соответствует доступу

- **Slug**: permission-status-stale
- **Created**: 2026-12-28
- **Source**: карточка RT-10 на доске BB Tasks
- **Verdict**: valid
- **Severity**: high

## Report (summarized)

Панель читает разрешения один раз, при первом открытии. Живая проверка показала, что причина глубже: приложение
неверно определяет, есть ли доступ к клавиатуре.

## Reproduction

`retyper-tests`, macOS 26.6.2, версия `b877060`, открыта через LaunchServices, а не дочерним процессом агента.
Разрешений нет ([первый запуск](evidence/first-launch.png), [панель](evidence/no-access-first-open.png)).

1. Перехватчик клавиш выключен, приложение пробует включить его каждые 3 секунды.
2. Открыть панель. macOS включает перехватчик, потому что окно самого ReTyper получает свои клавиши и без разрешения:
   `enabled=false` → `enabled=true`, после закрытия снова `false` (замер каждые 0,2 с).
3. Приложение считает, что доступ получен, и навсегда прекращает попытки.
4. Если пересобрать панель, пока она открыта, строка Input Monitoring показывает «OK»
   ([снимок промежуточной сборки](evidence/false-ok-after-rebuild.png)). В `b877060`, по коду, то же делает выбор раскладки.

Кроме того, активный перехватчик для Терминала без доступа не создаётся, а повторный `start()` его не создавал.

## Suspected Code Paths

- `KeyboardMonitor.isRunning`: состояние перехватчика, а не разрешения.
- `AppDelegate.startRetryTimer`, `PopoverViewController.makePermissionStatusRow`, `StatusBarController.togglePopover`.

## Proposed Remediation

**Preferred**: проверять доступ попыткой создать перехватчик клавиш, обновлять панель при каждом открытии, без доступа
не держать перехватчики, после выдачи создавать их заново.

**Alternatives**: `CGPreflightListenEventAccess` отклонён по [замеру](evidence/live-signals.txt): работающий процесс видит
старый ответ до перезапуска. С ним приложение после выдачи прав ждало бы вечно. `AXIsProcessTrusted` после быстрого отзыва и возврата
тоже запаздывал.

## Risks & Considerations

- Пассивному перехватчику достаточно Accessibility или Input Monitoring, активному нужен Accessibility.

## Open Questions

- Список Input Monitoring [пуст](evidence/input-monitoring-empty.png): окно ReTyper просит включить его там, но приложение
  туда не добавлено, нужен «+». При этом одного Accessibility достаточно для всей работы. Менять ли первый запуск, решает владелец.
