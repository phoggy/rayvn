---
layout: default
title: API Reference
nav_order: 2
has_children: true
---

# API Reference

Documentation for all public functions in rayvn's shared libraries.

### Scripting

| Library | Description |
|---|---|
| [rayvn/core](/rayvn/api/rayvn-core) | Core utilities, assertions and error handling. |
| [rayvn/debug](/rayvn/api/rayvn-debug) | Debug logging and tracing. |
| [rayvn/prompt](/rayvn/api/rayvn-prompt) | Interactive user prompts. |
| [rayvn/terminal](/rayvn/api/rayvn-terminal) | Cursor control and terminal output. |
| [rayvn/spinner](/rayvn/api/rayvn-spinner) | Terminal spinners. |
| [rayvn/secrets](/rayvn/api/rayvn-secrets) | System keychain credential storage. |
| [rayvn/oauth](/rayvn/api/rayvn-oauth) | OAuth authorization code flow. |
| [rayvn/theme](/rayvn/api/rayvn-theme) | Color themes. |
| [rayvn/config](/rayvn/api/rayvn-config) | Configuration file support. |
| [rayvn/process](/rayvn/api/rayvn-process) | Process management. |
| [rayvn/args](/rayvn/api/rayvn-args) | Spec-driven argument parsing, usage, and shell completion generation, for CLI programs with subcommands or many options. |

### Testing

| Library | Description |
|---|---|
| [rayvn/test](/rayvn/api/rayvn-test) | Test assertions. |

### Internals

These libraries implement rayvn's own commands, such as `rayvn lint` and `rayvn release`. They are documented for working on rayvn itself: their functions are not meant to be called from your scripts, and may change in any release.

| Library | Description |
|---|---|
| [rayvn/test-harness](/rayvn/api/rayvn-test-harness) | Test runner. |
| [rayvn/release](/rayvn/api/rayvn-release) | GitHub release workflow. |
| [rayvn/central](/rayvn/api/rayvn-central) | Project registry. |
| [rayvn/dependencies](/rayvn/api/rayvn-dependencies) | Dependency checking and Homebrew formula generation. |
| [rayvn/function-docs](/rayvn/api/rayvn-function-docs) | Audit and update function doc comments. |
| [rayvn/index](/rayvn/api/rayvn-index) | Generate function indexes for AI agent use. |
| [rayvn/lint](/rayvn/api/rayvn-lint) | Bash requirement linting. |
| [rayvn/asciinema](/rayvn/api/rayvn-asciinema) | Asciinema cast recording and post-processing. |
| [rayvn/screenshot](/rayvn/api/rayvn-screenshot) | Terminal screenshots: command output, with its colors and styles, as SVG images. |
| [rayvn/typist](/rayvn/api/rayvn-typist) | Typing jitter model (log-normal distribution approximation). |
| [rayvn/namespace](/rayvn/api/rayvn-namespace) | Detect namespace collisions across registered rayvn project libraries. |
| [rayvn/claude](/rayvn/api/rayvn-claude) | The guide for Claude Code on working with rayvn projects. |
