# Bug Assessment: защитный стенд редактора принимает пропуски и сбои за успех

- **Slug**: editor-guards-false-success
- **Created**: 2026-12-28
- **Source**: карточка RT-7 на доске BB Tasks и находки при проверке RT-2 и RT-4
- **Verdict**: valid
- **Severity**: high

## Report (summarized)

`EditorRecoveryGuards` всегда выходит с кодом 0, не отличает ошибку подготовки от дефекта ReTyper и
засчитывает случаи, в которых проверять было нечего.

## Symptom

- 6/8 на исправной сборке: `typing` и `field-change` начинались вне редактора.
- «Терминал» проходил, хотя фокус был на кнопке.
- `window-change` проходил при экране приветствия во втором окне.
- `ordinary-editor-global-secure` проходил даже без запущенного ReTyper: тишина считалась успехом.

## Reproduction

Свежий профиль VS Code 1.140 без настройки доверия и полный набор прежнего драйвера, отчёт в
`../paste-recipient-change/evidence/vscode-guards.txt`.

## Root Cause Hypothesis

Подтверждено трассировкой фокуса: ⌃` в недоверенной папке через 0,1 с после терминала открывает модальное окно
«Trust Workspace & Continue». ⌘1 его не закрывает, а `setup()` фокус не проверял.

## Proposed Remediation

**Preferred**: подтверждать получателя до каждого случая, ввести итоги `pass`, `fail`, `setup`, `not-injected`,
`aborted`, сверять состав набора и возвращать код выхода. Добавить самопроверку и одиночный запуск.

**Files likely to change**: `EditorRecoveryGuards.swift`, `run-editor-guards.sh`, `EDITOR-RECOVERY.md`.

## Risks & Considerations

- Формат `report.json` меняется: вместо списка объект с `expected`, `results`, `exitCode`, `reason`.

## Open Questions

Нет.
