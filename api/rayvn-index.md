---
layout: default
title: "rayvn/index"
parent: "Internals"
grand_parent: API Reference
nav_order: 18
---

# rayvn/index

Generate function indexes for AI agent use.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**runIndex**](#runindex) | Generate verbose and optional compact function indexes for rayvn libraries. |
| [**runPages**](#runpages) | Generate Jekyll pages for a single project's gh-pages site. |
| [**viewSites**](#viewsites) | Generate the pages of several projects and serve them together, as rayvn.ink serves them. |
| [**findDependencies**](#finddependencies) | Scan a project's source files for external command dependencies and check that they are declared in flake.nix. |
{: .list-table}

### runIndex()

Generate verbose and optional compact function indexes for rayvn libraries.


*usage*

`runIndex [-o FILE] [-c FILE] [--no-compact] [--no-hash] [--hash-file FILE]`
{: .usage-signature}

| | |
|---|---|
| `-o, --output FILE` *(string)* | Verbose index output file (default: ~/.config/rayvn/rayvn-functions.md). |
| `-c, --compact FILE` *(string)* | Compact index output file (default: ~/.config/rayvn/rayvn-functions-compact.txt). |
| `--no-compact` | Skip generating the compact index. |
| `--no-hash` | Skip function hash tracking. |
| `--hash-file FILE` *(string)* | Hash storage file (default: ~/.config/rayvn/rayvn-function-hashes.txt). |
{: .usage-table}

*notes*


Hash tracking reports the public functions that changed since the last index, those without docs, and those whose
docs may be stale: the body changed but the docs did not. Those are reported each time until their docs change.

### runPages()

Generate Jekyll pages for a single project's gh-pages site.


*usage*

`runPages PROJECT [--dir DIR] [--setup | --record | --publish | --view [--port PORT] [--no-open]]`
{: .usage-signature}

| | |
|---|---|
| `PROJECT` *(string)* | The project to generate pages for (e.g. rayvn, valt). |
| `--dir DIR` *(string)* | Output directory (default: project's configured worktree). |
| `--setup` | First-time setup: create gh-pages branch, worktree, and workflow. |
| `--record [ID...]` | Re-record asciinema casts with cmd= attributes in markdown files; optional IDs filter to specific casts. |
| `--publish` | Commit and push changes to gh-pages after generating. |
| `--view` | Serve pages locally with Jekyll after generating (mutually exclusive with `--publish`). |
| `--port PORT` *(int)* | The port to serve on with `--view` (default: 4000). To serve several projects' sites together, see viewSites. |
| `--no-open` | Do not open the site in the browser with `--view`. |
| `The` | project's terminal screenshots, if its rayvn.pkg declares any, are updated first and copied to the site's |
| `assets/images` | (see updateProjectScreenshots in rayvn/screenshot). |
| `The` | project's pagesHook, if its rayvn.pkg sets one, is run after the docs are generated (see _runPagesHook). |
| `Libraries` | named in its pagesExclude array, e.g. pagesExclude=('security-kit'), are left out of its pages (see |
| `_excludePagesLibraries),` | e.g. until they work. |
{: .usage-table}

### viewSites()

Generate the pages of several projects and serve them together, as rayvn.ink serves them: each project's site at
/PROJECT/ on one local server, so that links between the sites work, with an index page at / linking to each. Each
site is rebuilt when its files change (refresh the browser to see it). Runs until interrupted (ctrl-c).


*usage*

`viewSites [--port PORT] [--no-open] PROJECT...`
{: .usage-signature}

| | |
|---|---|
| `--port PORT` *(int)* | The port to serve on (default: 4000). |
| `--no-open` | Do not open the index page in the browser. |
| `PROJECT` *(string)* | The projects whose sites to serve, each set up with 'rayvn pages PROJECT `--setup`'. |
{: .usage-table}

### findDependencies()

Scan a project's source files for external command dependencies and check that they are declared in flake.nix.
Confirms external binaries via command -v and maps them to nix package names via nixBinaryMap in rayvn.pkg (commands
from packages such as coreutils map to that package). Reports missing entries and portability issues, and runs
project deps plugins (plugins/*-plugin.sh). Without a flake.nix, only the declarations check is skipped. Files are
only changed in fix mode. Returns non-zero if any problem is left unfixed.

Commands in rayvn.pkg's optionalCommands array, e.g. optionalCommands=(bw), need not be in flake.nix: those that only
part of the project uses, and that it asks for when they are missing (see requireCommand).


*args*

| | |
|---|---|
| `projectName` *(string)* | Name of the rayvn project to scan (e.g. 'valt', 'rayvn'). |
| `fixMode` *(string)* | Optional. Pass 'fix' to add missing entries to flake.nix, replace awk→gawk and sed→gsed in source, and let plugins apply their fixes. |
{: .args-table}
