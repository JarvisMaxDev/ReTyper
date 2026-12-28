# Bug Fix: сборка держится на устаревшем движке `native`

- **Slug**: deprecated-build-system
- **Fixed**: 2026-12-28
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Все сборки идут движком по умолчанию через один скрипт. Он возвращает путь только что собранного файла.
Код приложения не менялся.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `scripts/build-binary.sh` | added | сборка и запрос пути с одними аргументами, свой каталог для архитектуры, явный SDK |
| `scripts/build-universal.sh` | added | обе архитектуры, сверка архитектуры, `minos` и `sdk`, объединение |
| `build.sh`, `.github/workflows/build.yml` | modified | вызывают эти скрипты |
| `scripts/test-build-path.sh` | modified | сверяет, что путь запрошен с аргументами сборки |
| `Tools/ReTyperStand/vm-guest.sh` | modified | режим `all` проверяет универсальный release-бинарник, как у пользователей |

Другой движок для сравнения: `RETYPER_BUILD_SYSTEM=native bash scripts/build-universal.sh <файл>`.

## Local Verification

Результаты в [test.md](test.md).

## Deviations from Assessment

Нет.

## Follow-ups

Нет.
