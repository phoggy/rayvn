---
layout: default
title: "rayvn/claude"
parent: "Internals"
grand_parent: API Reference
nav_order: 24
---

# rayvn/claude

The guide for Claude Code on working with rayvn projects.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**updateClaudeGuide**](#updateclaudeguide) | Render the rayvn guide for Claude Code into the rayvn config directory, from etc/claude/rayvn.md with a table of the rayvn projects on this system (development checkouts whose bin directory is on PATH). |
| [**claudeGuideFile**](#claudeguidefile) | Output the path of the rendered rayvn guide for Claude Code. |
{: .list-table}

### updateClaudeGuide()

Render the rayvn guide for Claude Code into the rayvn config directory, from etc/claude/rayvn.md with a table of
the rayvn projects on this system (development checkouts whose bin directory is on PATH). The file is only written
when its content changes. Run via 'rayvn index' or 'rayvn index --claude' after adding a project to PATH or
upgrading rayvn. A project's CLAUDE.md loads the guide with an import: @~/.config/rayvn/claude-rayvn.md


*usage*

`updateClaudeGuide [-q]`
{: .usage-signature}

| | |
|---|---|
| `-q, --quiet` | Do not report whether the guide was updated. |
{: .usage-table}

### claudeGuideFile()

Output the path of the rendered rayvn guide for Claude Code.
