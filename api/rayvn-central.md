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
public GitHub URL, and earliest commit date (or current timestamp if no commits exist).

*notes*


PWD must be the root of the project, in a git repo whose origin is on github.com. Its rayvn.pkg must have the same
projectName, and a projectDescription. Fails if not. Only the https URL of the repo is sent, without any user name
or token that is in the origin's URL.

### getProjectRegistryPath()

Returns the path to a project's registry file in the rayvn-central registry repo (may not exist).
