---
layout: default
title: "rayvn/central"
parent: "Internals"
grand_parent: API Reference
nav_order: 15
---

# rayvn/central

Project registry.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**registerProjectOnRayvnCentral**](#registerprojectonrayvncentral) | Request registration of a rayvn project name on rayvn-central. |
| [**getProjectRegistryPath**](#getprojectregistrypath) | Returns the path to a project's registry file in the rayvn-central registry repo (may not exist). |
{: .list-table}

### registerProjectOnRayvnCentral()

Request registration of a rayvn project name on rayvn-central.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name to register; fails if already taken in the central registry. |
{: .args-table}

*side effects*

Creates a GitHub issue in the rayvn-central/registry repo with project name, description,
remote URL, and earliest commit date (or current timestamp if no commits exist).

*notes*


Assumes PWD is within the repo for the given rayvn project..

### getProjectRegistryPath()

Returns the path to a project's registry file in the rayvn-central registry repo (may not exist).
