# Bug Assessment: стенд проверяет «ё» клавишей, которой нет на ANSI

- **Slug**: yo-key-keyboard-type
- **Created**: 2026-12-28
- **Source**: карточка RT-6 на доске BB Tasks
- **Verdict**: valid
- **Severity**: medium

## Report (summarized)

Сценарий 7 всегда вводит §. Этот знак печатает клавиша ISO; в `retyper-tests` клавиатура типа 198 (ANSI),
поэтому исправный ReTyper оставляет § как есть, а стенд сообщает 10/11.

## Reproduction

`bash Tools/ReTyperStand/run.sh` в `retyper-tests`: сценарий 7 стабильно не проходит.

## Suspected Code Paths

- `Tools/ReTyperStand/Driver.swift`, сценарий 7. Код приложения верен: `KeyboardKind` исключает клавишу 10 на ANSI.

## Proposed Remediation

**Preferred**: выбирать символ по типу клавиатуры тем же системным вызовом `KBGetLayoutType`, что и ReTyper,
а ожидания записать вручную. ANSI: ` → ё и § без изменений. ISO: § → ё. Для JIS и неизвестного типа случай
пропускается с объяснением и прогон не считается успешным.

**Files likely to change**: `Driver.swift`, `run.sh`, `TextConverterTests.swift`.

## Risks & Considerations

- ISO живьём в этой машине не воспроизвести: тип события на `LMGetKbdType()` не влияет (измерено).

## Open Questions

Нет.
