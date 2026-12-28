# Bug Fix: защитный стенд редактора принимает пропуски и сбои за успех

- **Slug**: editor-guards-false-success
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Успех возможен, только если выполнен весь ожидаемый набор, получатель подтверждён и вмешательство
состоялось. Всё остальное даёт ненулевой код и причину в отчёте. Код приложения не менялся.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Tools/ReTyperStand/EditorRecoveryGuards.swift` | rewritten | подготовка, итоги, код выхода, `--scenario`, `--self-test` |
| `Tools/ReTyperStand/run-editor-guards.sh` | added | сборка и запуск |
| `Tools/ReTyperStand/EDITOR-RECOVERY.md` | modified | запуск, итоги, настройка доверия |

## Tests Added or Updated

- `--self-test`: 9 правил итога и 2 проверки настоящего процесса без редактора.

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

- Стенд требует запущенный ReTyper. Если система не доставила хоткей при Secure Input, тот же хоткей
  проверяется ещё раз без него.

## Follow-ups

Нет.
