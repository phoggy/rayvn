---
layout: default
title: "rayvn/release"
parent: "Internals"
grand_parent: API Reference
nav_order: 14
---

# rayvn/release

GitHub release workflow.

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**release**](#release) | Perform a full release pipeline for a GitHub project. |
{: .list-table}

### release()

Perform a full release pipeline for a GitHub project: run tests, update flake.nix and flake.lock, push the version tag,
verify its Nix build and hash its tarball, create the GitHub release, update the Homebrew formula, and set the
post-release version. Run it in the project's root directory, on the default branch. The GitHub 'account/repo' is
derived from the git 'origin' remote, whose repo name must match the project. The release commit sets the
version and release date in rayvn.pkg (and the version in flake.nix), so that the tagged release reports itself as
that release; afterwards rayvn.pkg is marked as the post-release version (VERSION+, no date). Flake inputs that
are the same owner's GitHub projects (e.g. rayvn, for valt) are locked to their latest releases first, before the
tests. Rerunning the release of a version that rayvn.pkg already holds (an interrupted release) continues it: if the
GitHub release was already made from the current commit, only the steps after that are run. Last, it waits for a test
install with Homebrew on GitHub, and fails if that fails, though the release is out by then. A pre-release is marked
as one on GitHub, so is not its latest release, and is not published to Homebrew.

The repo's 'release' branch is moved to the release, unless it is a pre-release, so that Nix installs the latest one
from github:OWNER/PROJECT/release. The branch is created by the first release, and is never moved to a commit that
does not follow the one it is at.


*usage*

`release [--yes] [--notes FILE] project version`
{: .usage-signature}

| | |
|---|---|
| `--yes` | Answer yes to the questions (release, push), e.g. to run without a terminal; an existing GitHub release of the version from another commit is then not deleted, but stops the release. |
| `--notes FILE` | The release's notes, as Markdown (default: a line saying only that it has improvements and fixes). |
| `project` *(string)* | The project name; must match the current repo's name. |
| `version` *(string)* | Version to release: MAJOR.MINOR.PATCH, with `-SUFFIX` for a pre-release (e.g. '1.2.3', '2.0.0-rc.1'). |
{: .usage-table}
