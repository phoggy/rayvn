---
layout: default
title: "rayvn/lint"
parent: "Internals"
grand_parent: API Reference
nav_order: 19
---

# rayvn/lint

Bash requirement linting.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**runLint**](#runlint) | Scan registered projects, or some of their files, for bash requirement violations, optionally fixing them. |
{: .list-table}

### runLint()

Scan registered projects, or some of their files, for bash requirement violations, optionally fixing them.


*usage*

`runLint [--fix | --ask] [TARGET...]`
{: .usage-signature}

| | |
|---|---|
| `--fix` | Automatically apply all auto-fixable corrections. |
| `--ask` | Interactively prompt whether to fix each file with violations. |
| `[TARGET...]` | Registered project names to scan in full, or PROJECT/NAME for a single file: the library NAME, else the script bin/NAME, else the test NAME. |
{: .usage-table}
