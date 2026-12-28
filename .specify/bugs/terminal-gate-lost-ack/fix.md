# Bug Fix: очередь ввода терминала не освобождается, если подтверждение пропущено

- **Slug**: terminal-gate-lost-ack
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Повторное освобождение без новых клавиш больше не отменяет таймер уже идущего воспроизведения.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Sources/ReTyper/TerminalInputGate.swift` | modified | ранний выход из `release()` |
| `Tests/ReTyperTests/TerminalInputGateTests.swift` | added tests | два теста |

## Tests Added or Updated

- `testRepeatedReleaseKeepsTheWatchdogOfAnUnacknowledgedReplay`: одно завершение, без дублей, следующий
  хоткей принят, поздние подтверждения и таймер старой серии его не завершают.
- `testRepeatedReleaseWithNewInputKeepsOrderAndFinishesOnce`: порядок с Enter сохраняется.

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

Нет.

## Follow-ups

Нет.
