#!/usr/bin/env bash

# Create GitHub releases.
# Use via: require 'rayvn/release'
#@internal

# ◇ Perform a full release pipeline for a GitHub project: run tests, update flake.nix and flake.lock, verify the Nix build,
#   create the GitHub release, and sets the post-release version. The GitHub 'account/repo' is derived from the
#   current directory's git 'origin' remote, whose repo name must match the project. The release commit sets the
#   version and release date in rayvn.pkg (and the version in flake.nix), so that the tagged release reports itself as
#   that release; afterwards rayvn.pkg is marked as the post-release version (VERSION+, no date). Flake inputs that
#   are the same owner's GitHub projects (e.g. rayvn, for valt) are locked to their latest releases first, before the
#   tests. Rerunning the release of a version that rayvn.pkg already holds (an interrupted release) continues it. Last,
#   it waits for a test install with Homebrew on GitHub, and fails if that fails, though the release is out by then.
#
# · USAGE
#
#   release [--yes] project version
#
#   --yes             Answer yes to the questions (release, push), e.g. to run without a terminal; an existing
#                     GitHub release of the version is then not deleted, but stops the release.
#   project (string)  The project name; must match the current repo's name.
#   version (string)  Version string to release (e.g. '1.2.3').

release() {
    local yes=0
    [[ $1 == --yes ]] && { yes=1; shift; }
    local project="$1"
    local version="$2"

    [[ -n ${project} ]] || fail "project required"
    [[ -n ${version} ]] || fail "version required"
    command -v nix > /dev/null 2>&1 || fail "'rayvn release' requires Nix. See https://github.com/phoggy/rayvn#installing-nix"

    local ghRepo; ghRepo=${ _deriveGhRepo "${project}"; }

    # The new version must be greater than the current rayvn.pkg version

    [[ -f rayvn.pkg ]] || fail "no rayvn.pkg in the current directory; run from the project root"
    local currentVersion; currentVersion=${ gawk -F"'" '/^projectVersion=/{print $2; exit}' rayvn.pkg; }
    [[ -n "${currentVersion}" ]] || fail "projectVersion not found in rayvn.pkg"
    if [[ "${currentVersion}" != "${version}" ]]; then # the same version, without '+', is an interrupted release
        currentVersion="${currentVersion%+}"
        _versionGreater "${version}" "${currentVersion}" || \
            fail "version ${version} must be greater than the current version ${currentVersion}"
    fi

    if (( yes )); then
        show "Releasing ${ghRepo} v${version} (--yes)"
    else
        local choiceIndex
        confirm "Release ${ghRepo} v${version}?" yes no choiceIndex || bye
        (( choiceIndex == 0 )) || bye
    fi
    declare -g _releaseYes=${yes}

    showHeader "RELEASING ${project^^} v${version}" primary "${ghRepo}"

    _checkExistingRelease "${ghRepo}" "${version}" || fail
    _ensureRepoIsReadyForRelease "${version}" || fail
    _validatePkgFile || fail
    _lockOwnInputsToReleases "${ghRepo}" || fail # first, so that the tests use the released dependencies
    _runTests "${project}" || fail
    _runLint "${project}" || fail
    _checkNamespaces || fail
    _auditDocs "${project}" || fail
    _checkTestsWorkflow "${ghRepo}" || fail # after the local tests, as it runs meanwhile
    _updateFlakeDeps "${project}" || fail
    _updateExistingTagIfRequired "${ghRepo}" "${version}" || fail
    _setReleaseVersion "${version}" || fail
    _updateFlakeLock || fail
    _doRelease "${ghRepo}" "${version}" || fail
    _verifyNixBuild "${ghRepo}" "${version}" || fail
    _updateBrewFormula "${ghRepo}" "${version}" || fail
    local brewRunId=''
    _startBrewInstallTest "${ghRepo}" brewRunId
    _markPostRelease "${version}" || fail

    echo
    show bold blue "${project} ${version} release completed"
    echo
    show bold "To use the new release via Nix:"
    echo "nix run github:${ghRepo}"
    echo

    [[ -z ${brewRunId} ]] || _checkBrewInstallTest "${ghRepo}" "${version}" "${brewRunId}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/release' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_release() {
    require 'rayvn/prompt'
    require 'rayvn/dependencies'
    require 'rayvn/index'
    require 'rayvn/function-docs'
    require 'rayvn/test-harness'
    require 'rayvn/lint'
    require 'rayvn/namespace'
    require 'rayvn/config'
}

_checkNamespaces() {
    showHeader "Checking namespace collisions"
    # Ensure all known rayvn-family projects are registered for a comprehensive cross-project check
    local knownProject
    for knownProject in rayvn valt; do
        [[ -v "_rayvnProjects[${knownProject}${_projectRootSuffix}]" ]] || \
            _addRayvnProject "${knownProject}" 2> /dev/null || true
    done
    checkNamespaces || fail "Namespace collisions found — fix before releasing"
}

_runLint() {
    local project="$1"
    runLint --ask "${project}" || fail "Lint violations found — fix before releasing"
}

_auditDocs() {
    local project="$1"
    showHeader "Auditing documentation"
    if ! compgen -G 'lib/*.sh' > /dev/null; then # e.g. a project that is only a command
        echo "No libraries, so no docs to audit."
        return 0
    fi
    auditDocs --release "${project}"
}

_checkExistingRelease() {
    local ghRepo="$1"
    local version="$2"
    local versionTag="v${version}"
    showHeader "Checking if release ${versionTag} already exists"

    # Check if the release exists
    if gh release view "${versionTag}" --repo "${ghRepo}" &> /dev/null; then
        (( _releaseYes )) && fail "Release ${versionTag} already exists; delete it, or rerun without --yes to be asked"
        local choiceIndex
        confirm "Release ${versionTag} already exists. Delete it? " yes no choiceIndex || bye
        if (( choiceIndex == 0 )); then
            _deleteRelease ${version} || fail
        fi
    else
        echo "Release ${versionTag} does not exist."
    fi
}

_runTests() {
    local project="$1"
    local -a testProjects=("${project}")
    local -a matchArgs=()

    # Tests that need a missing tool (e.g. docker for the Linux test) fail rather than being skipped, except that the
    # local Linux test (in Docker) is optional when the project's tests workflow runs them on Linux runners (see
    # _checkTestsWorkflow): it is then skipped, with a note, if Docker is not available

    declare -gx rayvnTest_Release=1
    [[ -f .github/workflows/tests.yml ]] && declare -gx rayvnTest_LinuxCovered=1

    showHeader "Running tests"

    executeTests testProjects matchArgs 0 1 || fail "Tests failed"

    # rayvn's Linux test runs the tests of every project in a Linux container, so run it for other projects too

    if [[ ${project} != rayvn ]]; then
        local -a linuxProjects=(rayvn)
        local -a linuxMatchArgs=(linux)
        showHeader "Running the Linux tests"
        if ! executeTests linuxProjects linuxMatchArgs 0 0; then
            local reason; reason="${ _linuxTestFailure "${_testLogDir}/rayvn-linux.log"; }"
            fail "Linux tests failed${reason:+: ${reason}}"
        fi
    fi
    _noteSkippedLinuxTest
}

# Outputs why the Linux test failed, when it says (a "Failed: " line in its log), e.g. that Docker stopped while it ran.

_linuxTestFailure() {
    local log="$1"
    [[ -f ${log} ]] || return 0
    local failed; failed="${ grep -m 1 '^Failed: ' "${log}"; }"
    [[ -n ${failed} ]] && echo "${failed#Failed: }"
    return 0
}

# Shows a warning if the local Linux test skipped itself (as it may when the tests workflow covers Linux), since it
# still shows as passed.

_noteSkippedLinuxTest() {
    local log="${_testLogDir}/rayvn-linux.log"
    [[ -f ${log} ]] || return 0
    local skipped; skipped="${ grep -m 1 '^Skipping: ' "${log}"; }"
    [[ -n ${skipped} ]] || return 0
    show warning "The local Linux test was skipped (${skipped#Skipping: }); the tests workflow covers Linux."
}

# Sets runIdRef to the id of the tests workflow run for a commit, or to nothing if none appears within a minute. A
# failed lookup (e.g. HTTP 502 from GitHub's API) is tried again. Args: ghRepo commit runIdRef

_findTestsRun() {
    local ghRepo="$1" commit="$2"
    local -n _ftrRunIdRef=$3
    local _ftrI
    _ftrRunIdRef=''
    for (( _ftrI=0; _ftrI < 30; _ftrI++ )); do
        _ftrRunIdRef="${ gh run list --repo "${ghRepo}" --workflow tests.yml --commit "${commit}" --limit 1 \
            --json databaseId --jq '.[0].databaseId // empty' 2> /dev/null; }"
        [[ -n ${_ftrRunIdRef} ]] && return 0
        sleep 2
    done
}

# Waits for the GitHub Actions run of the project's tests workflow (.github/workflows/tests.yml) for the commit being
# released, which was pushed by now, and fails unless it passed: the tests of rayvn and valt on x86_64 and arm64
# Linux and macOS runners. Skipped for a project without that workflow.

_checkTestsWorkflow() {
    local ghRepo="$1"
    [[ -f .github/workflows/tests.yml ]] || return 0
    local commit; commit="${ git rev-parse HEAD; }" || fail
    showHeader "Checking the tests workflow run for ${commit:0:7}"

    # A run can take a few seconds to appear after a push. GitHub has also failed to start one for a push, so if none
    # appears, it is started by hand on the branch, once GitHub's copy of the branch is at the commit
    local runId=''
    _findTestsRun "${ghRepo}" "${commit}" runId
    if [[ -z ${runId} ]]; then
        local branch; branch="${ git rev-parse --abbrev-ref HEAD; }" || fail
        local remoteCommit; remoteCommit="${ git ls-remote origin "refs/heads/${branch}"; }"
        [[ ${remoteCommit%%[[:space:]]*} == "${commit}" ]] ||
            fail "no tests workflow run found for ${commit:0:7}, which is not yet on GitHub's ${branch}"
        show "No tests workflow run started for ${commit:0:7}, so starting one on" bold literal "${branch}"
        gh workflow run tests.yml --repo "${ghRepo}" --ref "${branch}" > /dev/null || fail "could not start the tests workflow"
        _findTestsRun "${ghRepo}" "${commit}" runId
        [[ -n ${runId} ]] || fail "no tests workflow run found for ${commit:0:7}, even after starting one"
    fi

    local url; url="${ gh run view "${runId}" --repo "${ghRepo}" --json url --jq .url; }"
    show "Waiting for" "${url}"

    local conclusion=''
    _waitForWorkflowRun "${ghRepo}" "${runId}" conclusion
    case $? in
        1) fail "could not get the status of the tests workflow run: ${url}" ;;
        2) fail "the tests workflow run did not finish within 2 hours: ${url}" ;;
    esac
    [[ ${conclusion} == success ]] ||
        fail "the tests workflow did not pass for ${commit:0:7} (${conclusion:-its result could not be read}): ${url}"
    echo "Tests workflow passed. ${successCheckMark}"
}

# Waits for a GitHub Actions run to finish and sets conclusionRef to its conclusion, e.g. success. Returns 1 if its
# status could not be read, or 2 if it did not finish within 2 hours. Args: ghRepo runId conclusionRef
#
# Polls the run's status, rather than using 'gh run watch', which also needs its jobs: GitHub's API has failed on those
# (HTTP 502) for as long as a run took, while answering for the run. A failed check is tried again.

_waitForWorkflowRun() {
    local ghRepo="$1" runId="$2"
    local -n _wwrConclusionRef=$3
    local _wwrStatus='' _wwrResult='' _wwrRun _wwrFailures=0 _wwrStarted=${SECONDS}
    _wwrConclusionRef=''
    while :; do
        _wwrRun="${ gh run view "${runId}" --repo "${ghRepo}" --json status,conclusion \
            --jq '"\(.status) \(.conclusion)"' 2> /dev/null; }"
        if [[ -z ${_wwrRun} ]]; then
            (( ++_wwrFailures > 20 )) && return 1
        else
            _wwrFailures=0
            read -r _wwrStatus _wwrResult <<< "${_wwrRun}"
            [[ ${_wwrStatus} == completed ]] && { _wwrConclusionRef="${_wwrResult}"; return 0; }
        fi
        (( SECONDS - _wwrStarted > 7200 )) && return 2
        sleep 30
    done
}

_updateFlakeDeps() {
    local project="$1"
    showHeader "Checking flake.nix dependencies for ${project}"
    findDependencies "${project}"
}

# Sets the release version and date in rayvn.pkg and the version in flake.nix (see _writeReleaseVersion), then commits
# and pushes them, so that the release tag includes them.
_setReleaseVersion() {
    local version="$1"
    showHeader "Setting the release version ${version} in rayvn.pkg and flake.nix"

    _writeReleaseVersion rayvn.pkg flake.nix "${version}" "${ date '+%Y-%m-%d %H:%M:%S %Z'; }"
    if [[ -n ${ git status --porcelain rayvn.pkg flake.nix; } ]]; then
        git commit -m "Release v${version}" rayvn.pkg flake.nix || fail
        git push || fail
        echo "rayvn.pkg and flake.nix set to ${version}"
    else
        echo "rayvn.pkg and flake.nix already at ${version}, nothing to commit"
    fi
}

# Writes a release version and date to a rayvn.pkg file (projectVersion, projectReleaseDate) and the version to a
# flake.nix file: only to the project's own packages, each a 'version = "..."' after a 'pname = "PROJECT"' or
# 'pname = "PROJECT-..."' (e.g. valt-recover), so that other versions in it, e.g. of a dependency built from source
# there, are left alone (changing one once broke its download). Fails if there is no such version. The project is
# rayvn.pkg's projectName.
# Args: pkgFile flakeFile version releaseDate
_writeReleaseVersion() {
    local pkgFile="$1" flakeFile="$2" version="$3" releaseDate="$4"
    local project; project="${ gawk -F"'" '/^projectName=/ { print $2; exit }' "${pkgFile}"; }"
    [[ -n ${project} ]] || fail "no projectName in" path "${pkgFile}"
    gsed -i -e "s/^projectVersion='[^']*'/projectVersion='${version}'/" \
            -e "s/^projectReleaseDate='[^']*'/projectReleaseDate='${releaseDate}'/" "${pkgFile}" || fail
    local temp="${flakeFile}.new" count
    count="${ gawk -v project="${project}" -v version="${version}" -v out="${temp}" '
        match($0, /pname = "([^"]*)"/, m) { pname = m[1] }
        /version = "[^"]*"/ && (pname == project || index(pname, project "-") == 1) {
            sub(/version = "[^"]*"/, "version = \"" version "\""); count++; pname = ""
        }
        { print > out }
        END { print count + 0 }
    ' "${flakeFile}"; }" || fail
    (( count > 0 )) || { rm -f "${temp}"; fail "no version of a ${project} package (after its pname) in" path "${flakeFile}"; }
    mv "${temp}" "${flakeFile}" || fail
}

_doRelease() {
    local ghRepo="$1"
    local version="$2"
    local versionTag="v${version}"

    showHeader "Creating release ${versionTag}"

    gh --repo ${ghRepo} release create "${versionTag}" --title "Release ${versionTag}" \
        --notes "Improvements and bug fixes for ${versionTag}" || fail "release ${versionTag} failed!"
    git fetch --tags origin || fail "failed to fetch tags"
}

_markPostRelease() {
    local version="$1"
    local pkgFile='rayvn.pkg'

    showHeader "Marking post-release version ${version}+"

    # Update rayvn.pkg with post-release version (append +) and clear date
    gsed -i -e "s/^projectVersion='[^']*'/projectVersion='${version}+'/" \
            -e "s/^projectReleaseDate='[^']*'/projectReleaseDate=''/" \
            "${pkgFile}" || fail

    if [[ -n ${ git status --porcelain "${pkgFile}"; } ]]; then
        git commit -m "Post-release v${version}+ rayvn.pkg update" "${pkgFile}" || fail
        git push || fail
        echo "rayvn.pkg updated to ${version}+"
    else
        echo "rayvn.pkg already at ${version}+, nothing to commit"
    fi
}

# Locks each flake input that is one of the owner's own GitHub projects (see _ownFlakeInputs) to that project's
# latest release, so that a release builds with released dependencies rather than whatever their default branch
# holds, including in its tests. The inputs keep their flake.nix sources; inputs with no release are left as locked.
# The change is committed and pushed at once, so that a release stopped by a later step can be rerun from a clean repo.
_lockOwnInputsToReleases() {
    local ghRepo="$1"
    local owner="${ghRepo%%/*}"
    [[ -f flake.lock ]] || return 0
    showHeader "Locking ${owner}'s flake inputs to their latest releases"

    local name repo tag output
    while read -r name repo; do
        tag=${ gh release view --repo "${owner}/${repo}" --json tagName -q .tagName 2> /dev/null; }
        if [[ -z ${tag} ]]; then
            echo "${name}: no release, left as locked"
            continue
        fi
        output=${ nix flake lock --override-input "${name}" "github:${owner}/${repo}/${tag}" 2>&1; } ||
            fail "could not lock ${name} to ${tag}: ${output}"
        echo "${name}: ${tag}"
    done < <(_ownFlakeInputs "${owner}" flake.lock)
    if [[ -n ${ git status --porcelain flake.lock; } ]]; then
        git commit -m "Lock ${owner}'s flake inputs to their latest releases" flake.lock || fail "failed to commit flake.lock"
        git push || fail "failed to push flake.lock"
        echo "flake.lock updated and pushed."
    fi
}

# Output the name and repo of each root input in a flake.lock file that is a GitHub project of the given owner, one per
# line (e.g. 'rayvn rayvn'). Inputs that follow another input are left out.
# Args: owner lockFile
_ownFlakeInputs() {
    local owner="$1" lockFile="$2"
    # lint-skip-start (jq program)
    jq -r --arg owner "${owner}" '
        .nodes as $nodes
        | .nodes.root.inputs | to_entries[]
        | select(.value | type == "string")
        | $nodes[.value].original as $original
        | select($original.type == "github" and ($original.owner | ascii_downcase) == ($owner | ascii_downcase))
        | "\(.key) \($original.repo)"
    ' "${lockFile}" || fail "could not read" path "${lockFile}"
    # lint-skip-end
}

_updateFlakeLock() {
    showHeader "Updating flake.lock"

    # Run nix build to ensure flake.lock is current
    nix build --no-link || fail "nix build failed"
    echo "Nix build succeeded."

    # Check if flake.lock changed
    if [[ -n ${ git status --porcelain flake.lock; } ]]; then
        git add flake.lock || fail "failed to stage flake.lock"
        git commit -m "Update flake.lock" flake.lock || fail "failed to commit flake.lock"
        git push || fail "failed to push flake.lock"
        echo "flake.lock updated and pushed."
    else
        echo "flake.lock unchanged."
    fi
}

_verifyNixBuild() {
    local ghRepo="$1"
    local versionTag="v$2"
    showHeader "Verifying Nix build for ${versionTag}"
    nix build "github:${ghRepo}/${versionTag}" --no-link || fail "Nix build failed for ${versionTag}"
    echo "Nix build succeeded."
}

_deleteRelease() {
    local versionTag="v$1"
    gh release delete ${versionTag} --cleanup-tag || fail "failed to delete release ${versionTag}"
}

_updateExistingTagIfRequired() {
    local ghRepo="$1"
    local versionTag="v$2"
    showHeader "Updating version tag ${versionTag} if required"

    # Ensure the tag exists before trying to move it

    if git rev-parse "${versionTag}" &> /dev/null; then
        echo "Moving tag ${versionTag} to HEAD..."
        git tag -f "${versionTag}" &> /dev/null  || fail "tagging failed"
        git push origin "${versionTag}" --force &> /dev/null || fail "push tags failed"
        echo "Tag ${versionTag} updated to HEAD."
    else
        echo "Tag ${versionTag} does not exist in ${ghRepo}."
    fi
}

# Compare two semantic versions numerically by MAJOR.MINOR.PATCH (pre-release/build
# suffixes are ignored). Returns 0 if the first is greater than the second.
_versionGreater() {
    local -a a b
    IFS='.-+' read -ra a <<< "$1"
    IFS='.-+' read -ra b <<< "$2"
    local i
    for i in 0 1 2; do
        (( ${a[i]:-0} > ${b[i]:-0} )) && return 0
        (( ${a[i]:-0} < ${b[i]:-0} )) && return 1
    done
    return 1
}

# Derive the GitHub 'account/repo' from the current directory's git 'origin' remote
# (handles HTTPS & SSH URL formats). The repo name must match the project, guarding
# against releasing the named project from the wrong directory.
_deriveGhRepo() {
    local project="$1"
    git rev-parse --is-inside-work-tree &> /dev/null || fail "This is not a Git repository."
    local remoteUrl; remoteUrl=${ git config --get remote.origin.url; }
    [[ -n "${remoteUrl}" ]] || fail "No 'origin' remote found; a GitHub remote is required to release."
    [[ "${remoteUrl}" =~ github\.com[:/]([^/]+)/([^/.]+) ]] || fail "Unable to parse GitHub repository from '${remoteUrl}'."
    local account="${BASH_REMATCH[1]}"
    local repo="${BASH_REMATCH[2]}"
    [[ "${repo}" == "${project}" ]] || fail "Current repo is '${account}/${repo}' but project is '${project}':" \
                                            "change to the correct directory and try again."
    echo "${account}/${repo}"
}

_ensureRepoIsReadyForRelease() {
    local versionTag="v$1"
    showHeader "Ensuring local repo is ready for release ${versionTag}"

    # Check for uncommitted changes

    if [[ -n ${ git status --porcelain; } ]]; then
        fail "Uncommitted changes. Please commit or stash them before proceeding."
    fi

    # Check if the local branch is behind the remote (i.e., if a push is required)

    localCommit=${ git rev-parse HEAD; }
    remoteCommit=${ git rev-parse origin/"${ git rev-parse --abbrev-ref HEAD; }"; }

    if [[ "${localCommit}" != "${remoteCommit}" ]]; then
        echo "Your local branch is behind the remote. A push is required."
        local choice=0
        (( _releaseYes )) || confirm "Do you want to push the changes now?" yes no choice || bye
        if (( choice == 0 )); then
            git push origin "${ git rev-parse --abbrev-ref HEAD; }" &> /dev/null
            echo "Changes pushed to remote."
        else
            fail "Exiting without pushing changes."
        fi
    fi

    # Check if the version tag exists in the remote but not locally

    remoteTag="${ git ls-remote --tags origin "${versionTag}"; }"
    if [[ -n ${remoteTag} ]]  && ! git rev-parse --verify "${versionTag}" &> /dev/null; then
        echo "Tag ${versionTag} exists in the remote but not locally. Pulling tag..."

        # Fetch and checkout the tag from the remote
        git fetch origin "${versionTag}" &> /dev/null
        git checkout "${versionTag}" &> /dev/null

        echo "Tag ${versionTag} pulled and checked out locally."
    else
        echo "Tag ${versionTag} either exists locally or does not exist in the remote."
    fi

    _ensureRepoIsUpToDate || fail

    echo "Repo is clean and up to date"
}

_ensureRepoIsUpToDate() {
    showHeader "Ensuring repo is up to date"

    branch=${ git rev-parse --abbrev-ref HEAD; }
    localCommit=${ git rev-parse HEAD; }
    remoteCommit=${ git rev-parse "origin/${branch}"; }

    # Make sure we have all remote tags

    git fetch --tags

    # Check if the local branch is behind the remote (i.e., if a pull is needed)

    if [[ "${localCommit}" != "${remoteCommit}" ]]; then
        echo "Your local branch '${branch}' is behind the remote. Pulling changes..."

        # Perform the pull to update the local branch
        git pull origin "${branch}" &> /dev/null  || fail

        echo "Your local branch '${branch}' has been updated."
    else
        echo "Your local '${branch}' branch is up to date with the remote."
    fi
}

# Update the Homebrew formula in the tap repo for the given project release.
# Reads formula template from formula/${project}.rb, substitutes markers, and pushes to tap.
# Args: ghRepo version
_validatePkgFile() {
    local pkgFile='rayvn.pkg'
    showHeader "Validating rayvn.pkg"
    assertFile "${pkgFile}"
    local projectDescription
    projectDescription=${ gawk -F"'" '/^projectDescription=/{print $2}' "${pkgFile}"; }
    [[ -n ${projectDescription} ]] || fail "rayvn.pkg projectDescription is not set"
    [[ ${projectDescription} != 'TODO' ]] || fail "rayvn.pkg projectDescription must be updated from 'TODO'"
    echo "rayvn.pkg is valid."
}

# Starts rayvn's Homebrew install workflow (.github/workflows/brew.yml in the owner's rayvn repo), which installs the
# released formulas from the tap on an Apple Silicon Mac and runs them, and sets runIdRef to the id of its run (see
# _checkBrewInstallTest). The release is out by then, so a failure to start it is only a warning, and runIdRef is empty.
# Args: ghRepo runIdRef

_startBrewInstallTest() {
    local rayvnRepo="${1%%/*}/rayvn"
    local -n _sbtRunIdRef=$2
    local _sbtOutput
    _sbtRunIdRef=''
    showHeader "Starting the Homebrew install test"
    if ! _sbtOutput="${ gh workflow run brew.yml --repo "${rayvnRepo}" 2>&1; }"; then
        show warning "Could not start the Homebrew install test (brew.yml in ${rayvnRepo})."
    elif [[ ${_sbtOutput} =~ /actions/runs/([0-9]+) ]]; then # older versions of gh do not say
        _sbtRunIdRef="${BASH_REMATCH[1]}"
        show "Started" url "https://github.com/${rayvnRepo}/actions/runs/${_sbtRunIdRef}"
    else
        show "See its result at" url "https://github.com/${rayvnRepo}/actions/workflows/brew.yml"
    fi
}

# Waits for the run of the Homebrew install test and reports its result. Fails if the test failed, since users then
# cannot install the release with Homebrew. A run that never got a runner, or whose result could not be read, says
# nothing about the release, so is only a warning. Args: ghRepo version runId

_checkBrewInstallTest() {
    local rayvnRepo="${1%%/*}/rayvn" version="$2" runId="$3"
    local url="https://github.com/${rayvnRepo}/actions/runs/${runId}"
    showHeader "Waiting for the Homebrew install test"
    show "The release is out, so this can be interrupted:" url "${url}"

    local conclusion=''
    if ! _waitForWorkflowRun "${rayvnRepo}" "${runId}" conclusion; then
        show warning "Could not get the result of the Homebrew install test. See" url "${url}"
        return 0
    fi
    [[ ${conclusion} == success ]] && { echo "Homebrew install test passed. ${successCheckMark}"; return 0; }

    # GitHub marks a run failed when it has no runner for a job, which is then cancelled, with no runner's name
    local ran
    ran="${ gh api "repos/${rayvnRepo}/actions/runs/${runId}/jobs" \
        --jq '[.jobs[] | select(.conclusion != "success" and (.runner_name // "") != "")] | length' 2> /dev/null; }"
    if [[ ${ran} == 0 ]]; then
        show warning "The Homebrew install test did not run, as GitHub had no Mac free. Run it again with:"
        echo "gh run rerun ${runId} --repo ${rayvnRepo} --failed"
        return 0
    fi
    fail "v${version} is released, but the Homebrew install test did not pass (${conclusion}): ${url}"
}

# Sets the named var to the formula template with its markers replaced, using projectDescription from rayvn.pkg.
# Args: templateFile project url sha256 depsBlock resultRef

_renderBrewFormula() {
    local templateFile="$1" project="$2" url="$3" sha256="$4" depsBlock="$5"
    local -n _rbfResultRef=$6
    local _rbfContent
    _rbfContent="${ cat "${templateFile}"; }" || fail "Failed to read template file" path "${templateFile}"
    _rbfContent="${_rbfContent//\{URL\}/"${url}"}"
    _rbfContent="${_rbfContent//\{SHA256\}/"${sha256}"}"
    _rbfContent="${_rbfContent//\{DEPENDS_ON\}/"${depsBlock}"}"
    _rbfContent="${_rbfContent//\$\{projectName\}/"${project}"}"
    _rbfContent="${_rbfContent//\$\{projectDescription\}/"${projectDescription}"}"
    _rbfContent="${_rbfContent//\$\{projectNameClass\}/"${project^}"}"
    _rbfResultRef="${_rbfContent}"
}

_updateBrewFormula() {
    local ghRepo="$1"
    local version="$2"
    local project="${ghRepo#*/}"
    local brewTapRepo="${rayvnBrewTap%%/*}/homebrew-${rayvnBrewTap#*/}" # the tap's GitHub repo

    showHeader "Updating Homebrew formula for ${project} v${version}"

    # Verify formula template exists
    local templateFile="formula/${project}.rb"
    [[ -f "${templateFile}" ]] || fail "Formula template not found:" path "${templateFile}"

    # Build tarball URL for the release tag
    local url="https://github.com/${ghRepo}/archive/refs/tags/v${version}.tar.gz"

    # Compute SHA256 of the release tarball
    local sha256
    sha256="${ curl -sL "${url}" | shasum -a 256 | gawk '{print $1}'; }" || fail "Failed to compute SHA256 for ${url}"
    echo "SHA256: ${sha256}"

    # Build the depends_on block from flake.nix + rayvn.pkg overrides
    local depsBlock=''
    while IFS= read -r depLine; do
        depsBlock+="${depLine}"$'\n'
    done < <( getBrewDependencies "${project}" "${PWD}" )
    depsBlock="${depsBlock%$'\n'}"  # strip trailing newline

    # Load project metadata from rayvn.pkg
    local pkgFile='rayvn.pkg'
    [[ -f "${pkgFile}" ]] || fail "rayvn.pkg not found"
    sourceConfigFile "${pkgFile}" project

    # Read formula template and substitute markers
    local formulaContent
    _renderBrewFormula "${templateFile}" "${project}" "${url}" "${sha256}" "${depsBlock}" formulaContent

    # Push to tap via GitHub API
    local tapApiPath="repos/${brewTapRepo}/contents/Formula/${project}.rb"

    # Get current file SHA (needed for update; absent for initial creation)
    local currentSha=''
    currentSha="${ gh api "${tapApiPath}" --jq '.sha' 2>/dev/null || echo ''; }"

    # Base64-encode the formula content (compatible with macOS and Linux)
    local encoded
    encoded="${ printf '%s' "${formulaContent}" | base64 | tr -d '\n'; }"

    local putArgs=(
        --method PUT
        -f "message=Update ${project}.rb for v${version}"
        -f "content=${encoded}"
    )
    [[ -n ${currentSha} ]] && putArgs+=(-f "sha=${currentSha}")

    gh api "${tapApiPath}" "${putArgs[@]}" > /dev/null || fail "Failed to update formula in tap ${brewTapRepo}"
    echo "Formula ${project}.rb updated in ${brewTapRepo}"
}

