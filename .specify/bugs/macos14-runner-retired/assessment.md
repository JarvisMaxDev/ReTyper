# Bug Assessment: сборка и выпуск привязаны к отключённому образу macos-14

- **Slug**: macos14-runner-retired
- **Created**: 2026-12-28
- **Source**: карточка RT-3 на доске BB Tasks
- **Verdict**: valid
- **Severity**: high

## Report (summarized)

Оба задания `.github/workflows/build.yml` используют `macos-14`. По карточке, GitHub отключил образ
2 ноября 2026 года. Саму статью GitHub в этой проверке открыть не удалось; в
[списке образов](https://github.com/actions/runner-images) на 2026-12-28 `macos-14` уже нет.

## Symptom

Новая сборка или выпуск не получат машину. Ожидается работа на поддерживаемом образе.

## Reproduction

Удалённый запуск не выполнялся: пуш в `main` и ручной запуск на `main` могут начать выпуск.

## Suspected Code Paths

- `.github/workflows/build.yml` — `runs-on` в заданиях `build` и `release`.

## Root Cause Hypothesis

Уверенность высокая: имя образа закреплено, образ снят с поддержки.

## Proposed Remediation

**Preferred**: `macos-26` в обоих заданиях. Это arm64, Xcode 26.6 по умолчанию, Node.js 24 (образ
20261215). Команды и пути сборки прежние. В журнал добавить версии системы, Xcode и Swift, потому
что версия по умолчанию меняется вместе с образом.

**Alternatives**: `macos-latest` — меняется без нашего участия; `macos-15` — раньше потребует нового переезда.

**Files likely to change**: `.github/workflows/build.yml`

**Tests to add or update**: репетиция всех шагов до публикации в `retyper-tests`.

## Constitution Check (11.0.0)

- IV: минимум macOS 12.0 и обе архитектуры проверяются в извлечённых DMG и ZIP.
- V: `swift test` остаётся обязательным шагом до подписи, `release` зависит от `build`. Локальная
  репетиция не заменяет CI публикуемой ревизии.

## Risks & Considerations

- Новый SDK меняет вид стандартных элементов панели на macOS 26.
- `--build-system native` устаревает; переход отдельно в RT-9.

## Open Questions

Нет.
