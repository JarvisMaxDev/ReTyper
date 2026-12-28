# Implementation Plan: проверки в виртуальной машине из репозитория

**Spec**: [spec.md](spec.md)

## Summary

Два сценария bash: `run-in-vm.sh` на хосте (машина, передача, сбор, выключение) и `vm-guest.sh` в госте (сборка
и штатные драйверы). Своих проверок у них нет.

## Technical Context

bash 3.2, [Tart](https://tart.run) с гостевым агентом, системный Python 3 для чтения JSON. Новых зависимостей у приложения нет.

## Constitution Check (11.0.0)

Приложение, разрешения и журнал не меняются. Проверки идут вне рабочего стола владельца. PASS.

## Project Structure

`Tools/ReTyperStand/run-in-vm.sh`, `Tools/ReTyperStand/vm-guest.sh`, `Tools/ReTyperStand/VM.md`.
