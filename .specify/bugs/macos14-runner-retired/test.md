# Bug Verification: сборка и выпуск привязаны к отключённому образу macos-14

- **Slug**: macos14-runner-retired
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: partial

## Summary

Шаги сборки и упаковки проходят на macOS 26.6.2 arm64 из чистого каталога. Удалённого запуска не было.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Модульные тесты | `swift test --build-system native` | pass 132/132 | |
| Выбор пути сборки | `scripts/test-build-path.sh` | pass 3/3 | |
| Упаковка | `scripts/test-package-release.sh` | pass 8/8 | |
| Обе архитектуры | `swift build -c release --arch …`, `lipo` | pass | прежние пути `.build/<arch>-apple-macosx/release` |
| DMG и ZIP | `scripts/package-release.sh 0.0.1`, извлечение | pass | `x86_64 arm64`, `minos 12.0`, подпись верна |
| Панель | снимки 0.11.1 и новой сборки | pass | новый вид переключателей, все элементы видны |
| Порядок заданий | чтение workflow | pass | тесты до подписи, `release` зависит от `build` |
| Удалённый запуск | GitHub Actions | not-run | нужно поручение владельца |

## Output Excerpts

[Журнал репетиции](evidence/rehearsal.txt), [панель 0.11.1](evidence/panel-0.11.1-sdk14.png),
[панель новой сборки](evidence/panel-candidate-sdk27.png).

## Residual Risks

- В машине Xcode 27.1, на образе GitHub по умолчанию 26.6: совпадение инструментов не проверено.
- Подпись в репетиции временная; импорт сертификата `ReTyper Dev` на новом образе не проверен.
- Сборка x86_64 не запускалась на Intel, поведение на macOS 12 не проверялось.

## Recommendation

Не закрывать до успешного удалённого запуска. Без выпуска его даёт PR в `main`: задание `build`
выполнится, `release` для PR отключено условием.
