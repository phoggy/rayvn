---
layout: default
title: "rayvn/dependencies"
parent: "Internals"
grand_parent: API Reference
nav_order: 16
---

# rayvn/dependencies

Dependency checking and Homebrew formula generation.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**checkProjectDependencies**](#checkprojectdependencies) | Check that all required dependencies for a project are available in PATH, printing install hints and failing if any are missing. |
| [**checkGemDependencies**](#checkgemdependencies) | Check that all Ruby gem dependencies for a project are available in PATH, printing install hints and failing if any are missing. |
| [**getBrewDependencies**](#getbrewdependencies) | Outputs 'depends_on' formula lines for a project's brew dependencies. |
| [**getLocalFlakeDependencies**](#getlocalflakedependencies) | Outputs, one per line, the names of the local packages in a project's flake.nix runtimeDeps. |
| [**requireCommand**](#requirecommand) | Add a command to those ensureRequiredCommands checks for. |
| [**ensureRequiredCommands**](#ensurerequiredcommands) | Check that every command added with requireCommand is on the PATH, offering to install each one that is not, then forget them. |
{: .list-table}

### checkProjectDependencies()

Check that all required dependencies for a project are available in PATH, printing install hints and failing if
any are missing. Silently skips if the project root or flake.nix is not accessible.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name of the rayvn project to check. |
{: .args-table}

*env vars (from rayvn.pkg)*

| | |
|---|---|
| `nixBinaryMap` | Map of nix pkg name → binary name overrides. [R/W] |
| `nixBrewMap` | Map of nix pkg name → brew formula overrides. [R/W] |
| `nixBrewExclude` | Array of nix pkg names to skip brew checks for. [R/W] |
| `nixSkipBinaryCheck` | Array of nix pkg names with no on-PATH binary to check (e.g. a sourced shell library like bash-completion); still included in the brew formula. [R/W] |
| `gemDeps` | Map of gem name → binary name for Ruby gem dependencies. [R/W] |
{: .args-table}

### checkGemDependencies()

Check that all Ruby gem dependencies for a project are available in PATH, printing install hints and failing
if any are missing. Reads gemDeps from rayvn.pkg. Silently succeeds if no gemDeps are declared.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name of the rayvn project to check. |
| `projectRoot` *(string)* | Root path of the project; defaults to ${projectName}Home or PWD. |
{: .args-table}

*env vars (from rayvn.pkg)*

| | |
|---|---|
| `gemDeps` | Map of gem package name → binary name (e.g. [bundler]='bundle'). [R/W] |
{: .args-table}

### getBrewDependencies()

Outputs 'depends_on' formula lines for a project's brew dependencies. Reads flake.nix deps and applies name
mappings and exclusions from rayvn.pkg. Other rayvn projects (e.g. rayvnPkg) are named in the tap releases publish
to, e.g. rayvn-central/tap/rayvn, unless nixPkgTapOverrides in rayvn.pkg names another formula.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name of the rayvn project (e.g. 'rayvn', 'valt'). |
| `projectRoot` *(dir)* | Root path of the project (default: the project's home variable, e.g. valtHome, else PWD). |
{: .args-table}

### getLocalFlakeDependencies()

Outputs, one per line, the names of the local packages in a project's flake.nix runtimeDeps: each XxxPkg variable,
as Xxx, e.g. rayvn and valt. These are the other rayvn projects it depends on, and any package its flake builds
itself (e.g. typst), which a caller can tell apart by looking for each as a rayvn project. Fails if the project
has no flake.nix.


*args*

| | |
|---|---|
| `projectRoot` *(string)* | Root path of the project. |
{: .args-table}

*example*

```bash
local name
for name in ${ getLocalFlakeDependencies "${projectRoot}"; }; do ...; done
```

### requireCommand()

Add a command to those ensureRequiredCommands checks for: an optional tool that a program needs only for some of
what it does (e.g. a valt backup source's), so is not one of its dependencies. Says how to install the command, for
each way it can be: ensureRequiredCommands offers the one that matches how rayvn was installed. A command added
again replaces the earlier one.


*args*

| | |
|---|---|
| `command` *(string)* | The command, as it is found on the PATH, e.g. bw. |
| `description` *(string)* | What it is, e.g. 'the Bitwarden CLI'. |
{: .args-table}

*options*

--brew FORMULA  The Homebrew formula that installs it, e.g. bitwarden-cli.
--nix PACKAGE   The nixpkgs package that installs it, e.g. bitwarden-cli.
--nix-os OS     The one OS the nixpkgs package works on: linux or macos (default: both).
--url URL       Where to get it by hand, when it cannot be installed for you.
--for WHO       What needs it, for the message when it is missing, e.g. 'the bitwarden source'.

*example*

```bash
requireCommand bw 'the Bitwarden CLI' --brew bitwarden-cli --nix bitwarden-cli --nix-os linux \
    --url https://bitwarden.com/help/cli/ --for 'the bitwarden source'
ensureRequiredCommands
```

### ensureRequiredCommands()

Check that every command added with requireCommand is on the PATH, offering to install each one that is not, then
forget them. A missing command is installed the way rayvn was, if it says how (Homebrew or Nix), else with the
other of those that is available; each install is shown and asked about first, and checked after. Fails, saying
where to get each one, if any is still missing: declined, failed, or with no way to install it.
