---
name: reticle-qa
description: Debug QML load errors, verify Quickshell reloads, audit changes before committing, or perform a phase wrap-up review on Reticle Shell.
---

# Reticle Shell QA & Debugging Checklist

## When Fixing QML Errors
1. Read the exact file and line number reported by Quickshell (`qs -c reticle`).
2. Check the top 3 recurring causes first:
   - Read-only `implicitWidth`/`implicitHeight` assigned on a QtQuick `Layout`.
   - Unregistered QML type missing from `qmldir` or inline `component` not placed at file root.
   - Null dereference on `LazyLoader.item` or hot-plugged PipeWire/Network/Bluetooth devices.
3. Keep fixes surgical—do not refactor unrelated visual styling while fixing a runtime bug.

## Pre-Commit Audit
Before staging/committing a feature or phase:
1. Run `git status` and `git diff --stat` to confirm no stray temporary files, caches, or personal secrets are included.
2. Verify every new file in `components/`, `services/`, or `core/` has a matching `qmldir` entry if required.
3. Confirm no `noctCall` or hardcoded personal paths leaked into tracked files.
4. Draft a concise Conventional Commit message (`feat(phaseX): ...`, `fix(island): ...`) and wait for user approval before committing or pushing.
