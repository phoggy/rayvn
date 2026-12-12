---
layout: default
title: "rayvn/test-harness"
parent: "Internals"
grand_parent: API Reference
nav_order: 13
---

# rayvn/test-harness

Test runner.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**executeTests**](#executetests) | Execute tests for one or more rayvn projects, running test files in parallel. |
| [**executeNixBuild**](#executenixbuild) | Build the Nix flake for one or more rayvn projects, skipping any without a flake.nix. |
{: .list-table}

### executeTests()

Execute tests for one or more rayvn projects, running test files in parallel.


*args*

| | |
|---|---|
| `projectsRef` *(arrayRef)* | Project names to test. |
| `matchArgsRef` *(arrayRef)* | Test name include patterns; prefix with '-' to exclude. |
| `nix` *(bool)* | Run tests inside nix develop (default: 0). |
| `all` *(bool)* | Run tests locally and then again inside nix (default: 0). |
| `timeout` *(int)* | Minutes a test file may run before it is stopped and fails, as timed out (default: 25). |
{: .args-table}

### executeNixBuild()

Build the Nix flake for one or more rayvn projects, skipping any without a flake.nix.


*args*

| | |
|---|---|
| `projectsRef` *(arrayRef)* | Project names to build. |
{: .args-table}
