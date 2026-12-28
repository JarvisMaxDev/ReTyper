# Bug Verification: сборка и выпуск привязаны к отключённому образу macos-14

- **Slug**: macos14-runner-retired
- **Tested**: 2026-12-28
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

Шаги сборки и упаковки проходят на macOS 26.6.2 arm64 из чистого каталога.
Ревизия `dc7fccd` собрана и выпущена на `macos-26` как v0.11.2.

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
| Удалённый запуск | [run 52299096560](https://github.com/JarvisMaxDev/ReTyper/actions/runs/52299096560) | pass | macOS 26.7.3, Xcode 26.6, 132/132, `build` и `release` успешны |
| Публичные DMG и ZIP | загрузка [v0.11.2](https://github.com/JarvisMaxDev/ReTyper/releases/tag/v0.11.2) | pass | 0.11.2, обе архитектуры, minos 12.0, SDK 26.5, подпись ReTyper Dev, содержимое одинаково |
| Подпись и разрешения | designated requirement 0.11.1 и 0.11.2 | pass | совпадают |
| Homebrew | tap `24df545` | pass | 0.11.2, SHA-256 DMG `b7067bbf942d35e11d2d3e459da1fae2c6d7ae0644ca59d0a8d8fd5311de2031` |
| Терминал, кандидат `dc7fccd` | `run.sh --terminal`, один повтор | pass | 23/23 |

## Output Excerpts

[Журнал репетиции](evidence/rehearsal.txt), [панель 0.11.1](evidence/panel-0.11.1-sdk14.png),
[панель новой сборки](evidence/panel-candidate-sdk27.png).

## Residual Risks

- Сборка x86_64 не запускалась на Intel, поведение на macOS 12 не проверялось.

## Recommendation

Закрыть: удалённая сборка, выпуск и публичные файлы проверены.
