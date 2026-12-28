# Bug Fix: сборка и выпуск привязаны к отключённому образу macos-14

- **Slug**: macos14-runner-retired
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Оба задания переведены на `macos-26`. Порядок тестов, подписи и выпуска не менялся.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `.github/workflows/build.yml` | modified | `runs-on` в двух заданиях, шаг `Show toolchain` |

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

Нет.

## Follow-ups

- Успешный удалённый запуск именно этой ревизии.
