# Bug Fix: стенд проверяет «ё» клавишей, которой нет на ANSI

- **Slug**: yo-key-keyboard-type
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Сценарий 7 зависит от типа клавиатуры, на ANSI добавлен сценарий 12. Соответствия клавиш в ReTyper не менялись.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `Tools/ReTyperStand/Driver.swift` | modified | `KeyboardFamily`, `yoScenarios`, `--self-test`, `keyboardFamily` в отчёте |
| `Tools/ReTyperStand/run.sh` | modified | `--self-test` |
| `Tests/ReTyperTests/TextConverterTests.swift` | added test | `testYoKeyDependsOnTheKeyboardType` |

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

Нет.

## Follow-ups

Нет.
