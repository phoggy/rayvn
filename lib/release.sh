#!/usr/bin/env bash

# Create GitHub releases.
# Use via: require 'rayvn/release'
#@internal

# ◇ Perform a full release pipeline for a GitHub project: run tests, update flake.nix and flake.lock, push the version tag,
#   verify its Nix build and hash its tarball, create the GitHub release, update the Homebrew formula, and set the
#   post-release version. Run it in the project's root directory, on the default branch. The GitHub 'account/repo' is
#   derived from the git 'origin' remote, whose repo name must match the project. The release commit sets the
#   version and release date in rayvn.pkg (and the version in flake.nix), so that the tagged release reports itself as
#   that release; afterwards rayvn.pkg is marked as the post-release version (VERSION+, no date). Flake inputs that
#   are the same owner's GitHub projects (e.g. rayvn, for valt) are locked to their latest releases first, before the
#   tests. Rerunning the release of a version that rayvn.pkg already holds (an interrupted release) continues it: if the
#   GitHub release was already made from the current commit, only the steps after that are run. Last, it waits for a test
#   install with Homebrew on GitHub, and fails if that fails, though the release is out by then. A pre-release is marked
#   as one on GitHub, so is not its latest release, and is not published to Homebrew.
#
#   The repo's 'release' branch is moved to the release, unless it is a pre-release, so that Nix installs the latest one
#   from github:OWNER/PROJECT/release. The branch is created by the first release, and is never moved to a commit that
#   does not follow the one it is at.
#
# · USAGE
#
#   release [--yes] [--notes FILE] project version
#
#   --yes             Answer yes to the questions (release, push), e.g. to run without a terminal; an existing
#                     GitHub release of the version from another commit is then not deleted, but stops the release.
#   --notes FILE      The release's notes, as Markdown (default: a line saying only that it has improvements and fixes).
#   project (string)  The project name; must match the current repo's name.
#   version (string)  Version to release: MAJOR.MINOR.PATCH, with -SUFFIX for a pre-release (e.g. '1.2.3', '2.0.0-rc.1').

release() {
    local yes=0 notesFile=''
    while [[ $1 == --* ]]; do
        case "$1" in
            --yes) yes=1; shift ;;
            --notes) notesFile="$2"; shift 2 ;;
            *) fail "unknown option:" literal "$1" ;;
        esac
    done
    local project="$1"
    local version="$2"

    [[ -n ${project} ]] || fail "project required"
    [[ -n ${version} ]] || fail "version required"
    _isReleaseVersion "${version}" || fail "not a version:" literal "${version}" error "(use e.g. 1.2.3, or 1.2.3-rc.1)"
    command -v nix > /dev/null 2>&1 || fail "'rayvn release' requires Nix. See https://github.com/phoggy/rayvn#installing-nix"

    # Read now, as the file could be changed or moved while the checks run

    declare -g _releaseNotes="Improvements and bug fixes for v${version}"
    if [[ -n ${notesFile} ]]; then
        assertFile "${notesFile}"
        readFile "${notesFile}" _releaseNotes
        [[ ${_releaseNotes} == *[^[:space:]]* ]] || fail "no release notes in" path "${notesFile}"
    fi

    local ghRepo; ghRepo=${ _deriveGhRepo "${project}"; }

    _checkNewVersion "${version}"

    if (( yes )); then
        show "Releasing ${ghRepo} v${version} (--yes)"
    else
        local choiceIndex
        confirm "Release ${ghRepo} v${version}?" yes no choiceIndex || bye
        (( choiceIndex == 0 )) || bye
    fi
    declare -g _releaseYes=${yes} _releaseReplaces=0

    showHeader "RELEASING ${project^^} v${version}" primary "${ghRepo}"

    _ensureRepoIsReadyForRelease "${project}" || fail
    _checkNewVersion "${version}" # again, as that may have pulled a later one
    local isPublished=0
    _checkExistingRelease "${ghRepo}" "${version}" isPublished || fail
    _validatePkgFile || fail
    if (( ! isPublished )); then
        _checkAndPublish "${project}" "${ghRepo}" "${version}" || fail
    elif [[ -n ${notesFile} ]]; then
        gh --repo "${ghRepo}" release edit "v${version}" --notes "${_releaseNotes}" > /dev/null || fail "could not set the release's notes"
        echo "Set the notes of release v${version}."
    fi
    local brewRunId=''
    if [[ ${version} == *-* ]]; then
        echo; echo "A pre-release, so the release branch and the Homebrew formula are left as they are."
    else
        _moveReleaseBranch "${ghRepo}" "${version}" || fail
        (( isPublished )) && { _prepareBrewFormula "${ghRepo}" "${version}" || fail; }
        _updateBrewFormula "${ghRepo}" "${version}" || fail
        _startBrewInstallTest "${ghRepo}" brewRunId
    fi
    _markPostRelease "${version}" || fail

    echo
    show bold blue "${project} ${version} release completed"
    echo
    show bold "To use the new release via Nix:"
    [[ ${version} == *-* ]] && echo "nix run github:${ghRepo}/v${version}" || echo "nix run github:${ghRepo}/release"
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

# Fails unless a version to release is greater than that in rayvn.pkg, or the same, without '+': an interrupted release.
# Args: version

_checkNewVersion() {
    local version="$1" currentVersion
    [[ -f rayvn.pkg ]] || fail "no rayvn.pkg in the current directory; run from the project root"
    currentVersion=${ gawk -F"'" '/^projectVersion=/{print $2; exit}' rayvn.pkg; }
    [[ -n "${currentVersion}" ]] || fail "projectVersion not found in rayvn.pkg"
    [[ ${currentVersion} == "${version}" ]] && return 0
    [[ ${currentVersion} == "${version}+" ]] &&
        fail "version ${version} was already released. If rayvn.pkg has not been committed and pushed since, only that is left to do"
    currentVersion="${currentVersion%+}"
    _versionGreater "${version}" "${currentVersion}" ||
        fail "version ${version} must be greater than the current version ${currentVersion}"
}

# Runs the checks, pushes the release commit and its tag, checks what a user of the tag would get, and only then
# publishes the release. Args: project ghRepo version

_checkAndPublish() {
    local project="$1" ghRepo="$2" version="$3"
    _lockOwnInputsToReleases "${ghRepo}" || fail # first, so that the tests use the released dependencies
    local checkedCommit; checkedCommit="${ git rev-parse HEAD; }" || fail
    _updateFlakeDeps "${project}" || fail # before the tests, as it is quick
    _runTests "${project}" || fail
    _runLint "${project}" || fail
    _checkNamespaces || fail
    _auditDocs "${project}" || fail
    _checkTestsWorkflow "${ghRepo}" || fail # after the local tests, as it runs meanwhile
    _ensureUnchanged "${checkedCommit}"
    _setReleaseVersion "${version}" || fail
    _updateFlakeLock || fail
    _pushReleaseTag "${ghRepo}" "${version}" || fail
    _verifyNixBuild "${ghRepo}" "${version}" || fail
    _prepareBrewFormula "${ghRepo}" "${version}" || fail
    _doRelease "${ghRepo}" "${version}" || fail
}

# Fails unless the repo is still at the commit that was checked, with no changes to its files: the checks take a while,
# and what is released must be what they checked. Args: commit

_ensureUnchanged() {
    [[ ${ git rev-parse HEAD; } == "$1" ]] ||
        fail "the repo is no longer at ${1:0:7}, which was checked: run the release again"
    local changed; changed="${ git status --porcelain --untracked-files=no; }" || fail
    [[ -z ${changed} ]] || fail "files changed while they were checked: commit or restore them, and run the release again:" \
                                nl literal "${changed}"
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

# Stops on any issue, without offering to fix it: a fix would be neither tested nor in the release.

_runLint() {
    local project="$1"
    runLint "${project}" || fail "Lint violations found — fix, test and commit before releasing"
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

# Sets isPublishedRef to 1 if the GitHub release of the version exists and was made from the current commit, i.e. a
# release that was interrupted after that. One made from another commit stops the release, unless the user agrees to
# delete it, which _pushReleaseTag then does: after the tests, but before the checks that need the new tag.
# Args: ghRepo version isPublishedRef

_checkExistingRelease() {
    local ghRepo="$1"
    local version="$2"
    local -n publishedRef_=$3
    local versionTag="v${version}"
    publishedRef_=0
    showHeader "Checking if release ${versionTag} already exists"

    if ! _releaseExists "${ghRepo}" "${versionTag}"; then
        echo "Release ${versionTag} does not exist."
        return 0
    fi

    local tagCommit; _remoteTagCommit "${versionTag}" tagCommit
    if [[ -n ${tagCommit} && ${tagCommit} == "${ git rev-parse HEAD; }" ]]; then
        echo "Release ${versionTag} was already made from this commit, so continuing with what comes after it."
        publishedRef_=1
        return 0
    fi

    (( _releaseYes )) && fail "Release ${versionTag} already exists; delete it, or rerun without --yes to be asked"
    local choiceIndex
    confirm "Release ${versionTag} already exists, from another commit. Delete it, once the tests pass?" no yes choiceIndex || bye
    (( choiceIndex == 1 )) || fail "Release ${versionTag} already exists, so nothing was released"
    declare -g _releaseReplaces=1
}

# Succeeds if a GitHub release exists. Fails the release if that is not known (e.g. GitHub could not be reached), rather
# than taking it for no release. Without a tag, looks for the latest release. Args: ghRepo [versionTag]

_releaseExists() {
    local output
    output="${ gh release view ${2:+"$2"} --repo "$1" --json tagName 2>&1; }" && return 0
    [[ ${output,,} == *'release not found'* ]] || fail "could not find out if release ${2:-(latest)} of $1 exists:" literal "${output}"
    return 1
}

# Sets the named var to the commit that a tag on the remote points to, or to nothing if there is no such tag.
# Args: versionTag commitRef

_remoteTagCommit() {
    local -n commitRef_=$2
    local tags_ commit_ name_
    commitRef_=''
    tags_="${ git ls-remote origin "refs/tags/$1" "refs/tags/$1^{}"; }" || fail "could not read the tags of origin"
    while read -r commit_ name_; do
        [[ -n ${commit_} ]] && commitRef_="${commit_}" # an annotated tag's commit, NAME^{}, comes last
    done <<< "${tags_}"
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

# Shows a warning if the local Linux test skipped itself (as it may when the tests workflow covers Linux), since a
# release goes on without it.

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
    local -n runIdRef_=$3
    local i_
    runIdRef_=''
    for (( i_=0; i_ < 30; i_++ )); do
        runIdRef_="${ gh run list --repo "${ghRepo}" --workflow tests.yml --commit "${commit}" --limit 1 \
            --json databaseId --jq '.[0].databaseId // empty' 2> /dev/null; }"
        [[ -n ${runIdRef_} ]] && return 0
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
    local -n conclusionRef_=$3
    local status_='' result_='' run_ failures_=0 started_=${SECONDS}
    conclusionRef_=''
    while :; do
        run_="${ gh run view "${runId}" --repo "${ghRepo}" --json status,conclusion \
            --jq '"\(.status) \(.conclusion)"' 2> /dev/null; }"
        if [[ -z ${run_} ]]; then
            (( ++failures_ > 20 )) && return 1
        else
            failures_=0
            read -r status_ result_ <<< "${run_}"
            [[ ${status_} == completed ]] && { conclusionRef_="${result_}"; return 0; }
        fi
        (( SECONDS - started_ > 7200 )) && return 2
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

    # Without a tag, gh would make one from whatever GitHub's default branch then holds, so make sure of ours

    local tagCommit; _remoteTagCommit "${versionTag}" tagCommit
    [[ -n ${tagCommit} && ${tagCommit} == "${ git rev-parse HEAD; }" ]] ||
        fail "tag ${versionTag} on GitHub is not at the commit being released"
    local -a preRelease=()
    [[ ${version} == *-* ]] && preRelease=(--prerelease)
    gh --repo "${ghRepo}" release create "${versionTag}" --verify-tag "${preRelease[@]}" --title "Release ${versionTag}" \
        --notes "${_releaseNotes}" || fail "release ${versionTag} failed!"
}

# Moves the 'release' branch on GitHub, from which Nix installs, to the release's tag, creating it if need be. It is not
# forced, so a branch of that name that is used for something else is left alone. Args: ghRepo version

_moveReleaseBranch() {
    local ghRepo="$1" versionTag="v$2"
    showHeader "Moving branch release to ${versionTag}"
    local commit; _remoteTagCommit "${versionTag}" commit
    [[ -n ${commit} ]] || fail "no tag ${versionTag} on GitHub"
    git push origin "${commit}:refs/heads/release" ||
        fail "${versionTag} is released, but branch release of ${ghRepo} could not be moved to it (see above)." \
             "Once that is fixed, run the release again to do the rest"
    echo "Nix now installs ${versionTag} from github:${ghRepo}/release."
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
        git commit -m "Post-release v${version}+ rayvn.pkg update" "${pkgFile}" ||
            fail "v${version} is released, but rayvn.pkg could not be committed: only committing and pushing it is left to do"
        git push || fail "v${version} is released, but the last commit could not be pushed: only" bold "git push" error "is left to do, and to see the result of any Homebrew install test started above"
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
        if ! _releaseExists "${owner}/${repo}"; then
            echo "${name}: no release, left as locked"
            continue
        fi
        tag=${ gh release view --repo "${owner}/${repo}" --json tagName -q .tagName; }
        [[ -n ${tag} ]] || fail "could not get the latest release of ${owner}/${repo}"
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
    # --refresh: a tag moved since an interrupted release may still be cached at its old commit
    nix build "github:${ghRepo}/${versionTag}" --no-link --refresh || fail "Nix build failed for ${versionTag}"
    echo "Nix build succeeded."
}

_deleteRelease() {
    local ghRepo="$1" versionTag="v$2"
    gh release delete "${versionTag}" --repo "${ghRepo}" --cleanup-tag --yes ||
        fail "failed to delete release ${versionTag}"
}

# Tags the current commit, which has been pushed, and pushes the tag. One left by a release that was interrupted before
# it was published is moved, but never one that has a release, unless the user agreed to delete that. The tag is signed
# if git has a signing key (user.signingKey), so that others can check who made the release.
# Args: ghRepo version

_pushReleaseTag() {
    local ghRepo="$1"
    local versionTag="v$2"
    showHeader "Pushing version tag ${versionTag}"

    local commit tagCommit; commit="${ git rev-parse HEAD; }" || fail
    _remoteTagCommit "${versionTag}" tagCommit
    if [[ ${tagCommit} != "${commit}" ]]; then
        if _releaseExists "${ghRepo}" "${versionTag}"; then
            (( _releaseReplaces )) || fail "release ${versionTag} exists, so its tag must not be moved"
            _deleteRelease "${ghRepo}" "$2"
        fi
        local -a sign=()
        [[ -n ${ git config --get user.signingKey; } ]] && sign=(--sign --message "Release ${versionTag}")
        git tag -f "${sign[@]}" "${versionTag}" > /dev/null || fail "tagging failed"
        git push --force origin "refs/tags/${versionTag}" || fail "failed to push tag ${versionTag}"
    fi
    echo "Tag ${versionTag} is at ${commit:0:7}."
}

# Succeeds if a version is MAJOR.MINOR.PATCH, or that with a pre-release suffix, e.g. 1.2.3 or 1.2.3-rc.1.

_isReleaseVersion() {
    [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z]+(\.[0-9A-Za-z]+)*)?$ ]]
}

# Succeeds if the first version is greater than the second, comparing MAJOR.MINOR.PATCH, then any pre-release suffix as
# semantic versioning does: a release is greater than its pre-releases, and their dot separated parts are compared in
# turn, as numbers if both are, numbers coming before others.

_versionGreater() {
    local -a a b
    IFS='.' read -ra a <<< "${1%%-*}"
    IFS='.' read -ra b <<< "${2%%-*}"
    local i
    for i in 0 1 2; do
        (( 10#${a[i]:-0} == 10#${b[i]:-0} )) || { (( 10#${a[i]:-0} > 10#${b[i]:-0} )); return; } # 10#: 08 is not octal
    done

    [[ $2 == *-* ]] || return 1
    [[ $1 == *-* ]] || return 0
    IFS='.' read -ra a <<< "${1#*-}"
    IFS='.' read -ra b <<< "${2#*-}"
    for (( i=0; i < ${#a[@]}; i++ )); do
        (( i < ${#b[@]} )) || return 0
        [[ ${a[i]} == "${b[i]}" ]] && continue
        if [[ ${a[i]} =~ ^[0-9]+$ && ${b[i]} =~ ^[0-9]+$ ]]; then
            (( 10#${a[i]} == 10#${b[i]} )) && continue
            (( 10#${a[i]} > 10#${b[i]} )); return
        fi
        [[ ${a[i]} =~ ^[0-9]+$ ]] && return 1
        [[ ${b[i]} =~ ^[0-9]+$ ]] && return 0
        [[ ${a[i]} > "${b[i]}" ]]; return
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

# Fails unless the current directory is the root of the project that the checks will use, on the repo's default branch,
# with no uncommitted changes, and the same as that branch on GitHub, pulling or pushing first if need be. Args: project

_ensureRepoIsReadyForRelease() {
    local project="$1"
    showHeader "Ensuring local repo is ready for release"

    # The tests, lint and docs audit use the registered project, which for rayvn is the one that is running, so that in
    # another checkout of it they would check something else than is released

    local projectRoot="${_rayvnProjects[${project}${_projectRootSuffix}]:-}"
    [[ ${projectRoot} -ef ${PWD} ]] ||
        fail "the ${project} that would be checked is" path "${projectRoot:-unknown}" error "but the current directory is" path "${PWD}"
    [[ ${ git rev-parse --show-toplevel; } -ef ${PWD} ]] || fail "not the root of a git repo:" path "${PWD}"

    # Releases are made from the default branch

    local branch defaultBranch
    branch="${ git rev-parse --abbrev-ref HEAD; }" || fail
    defaultBranch="${ git ls-remote --symref origin HEAD; }" || fail "could not read the default branch of origin"
    [[ ${defaultBranch} =~ ^ref:\ refs/heads/([^[:space:]]+) ]] || fail "origin did not say what its default branch is"
    defaultBranch="${BASH_REMATCH[1]}"
    [[ ${branch} == "${defaultBranch}" ]] ||
        fail "releases are made from branch" bold literal "${defaultBranch}" glue error ", not" bold literal "${branch}"

    [[ -z ${ git status --porcelain; } ]] ||
        fail "Uncommitted changes. Please commit or stash them before proceeding."

    _syncWithRemote "${branch}"
    echo "Repo is clean and up to date"
}

# Makes a branch the same as on the remote: pulls if it is behind, asks to push if it is ahead, and fails if it is both,
# or if either does not work. Args: branch

_syncWithRemote() {
    local branch="$1" ahead behind
    _compareWithRemote "${branch}" ahead behind
    (( ahead && behind )) && fail "your ${branch} and GitHub's have diverged: merge or rebase, then test again"
    if (( behind )); then
        echo "Your ${branch} is ${ plural ${behind} commit; } behind GitHub's. Pulling..."
        git merge --ff-only "refs/remotes/origin/${branch}" > /dev/null || fail "could not update ${branch}"
    elif (( ahead )); then
        echo "Your ${branch} is ${ plural ${ahead} commit; } ahead of GitHub's. A push is required."
        local choice=0
        (( _releaseYes )) || confirm "Do you want to push the changes now?" yes no choice || bye
        (( choice == 0 )) || fail "Exiting without pushing changes."
        git push origin "${branch}" || fail "could not push ${branch}"
    fi
    _compareWithRemote "${branch}" ahead behind
    (( ahead == 0 && behind == 0 )) || fail "your ${branch} is still not the same as GitHub's"
}

# Sets the named vars to the number of commits that a branch has which the remote's does not, and the reverse, after
# fetching it. Args: branch aheadRef behindRef

_compareWithRemote() {
    local branch="$1" counts
    local -n aheadRef_=$2 behindRef_=$3
    git fetch --quiet origin "+refs/heads/${branch}:refs/remotes/origin/${branch}" || fail "could not fetch ${branch} from origin"
    counts="${ git rev-list --left-right --count "HEAD...refs/remotes/origin/${branch}"; }" || fail
    read -r aheadRef_ behindRef_ <<< "${counts}"
}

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
    local -n runIdRef_=$2
    local output_
    runIdRef_=''
    showHeader "Starting the Homebrew install test"
    if ! output_="${ gh workflow run brew.yml --repo "${rayvnRepo}" 2>&1; }"; then
        show warning "Could not start the Homebrew install test (brew.yml in ${rayvnRepo})."
    elif [[ ${output_} =~ /actions/runs/([0-9]+) ]]; then # older versions of gh do not say
        runIdRef_="${BASH_REMATCH[1]}"
        show "Started" url "https://github.com/${rayvnRepo}/actions/runs/${runIdRef_}"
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
    local -n resultRef_=$6
    local content_
    content_="${ cat "${templateFile}"; }" || fail "Failed to read template file" path "${templateFile}"
    content_="${content_//\{URL\}/"${url}"}"
    content_="${content_//\{SHA256\}/"${sha256}"}"
    content_="${content_//\{DEPENDS_ON\}/"${depsBlock}"}"
    content_="${content_//\$\{projectName\}/"${project}"}"
    content_="${content_//\$\{projectDescription\}/"${projectDescription}"}"
    content_="${content_//\$\{projectNameClass\}/"${project^}"}"
    resultRef_="${content_}"
}

# Sets _brewFormula to the Homebrew formula for a release: the template formula/PROJECT.rb with its markers replaced,
# among them the hash of the tag's tarball. The tag must have been pushed; the release need not exist yet.
# Args: ghRepo version

_prepareBrewFormula() {
    local ghRepo="$1"
    local version="$2"
    local project="${ghRepo#*/}"
    showHeader "Preparing Homebrew formula for ${project} v${version}"

    # Verify formula template exists
    local templateFile="formula/${project}.rb"
    [[ -f "${templateFile}" ]] || fail "Formula template not found:" path "${templateFile}"

    # Build tarball URL for the release tag
    local url="https://github.com/${ghRepo}/archive/refs/tags/v${version}.tar.gz"

    # Compute SHA256 of the release tarball
    local commit sha256; commit="${ git rev-parse HEAD; }" || fail
    _hashReleaseTarball "${url}" "${commit}" sha256
    echo "SHA256: ${sha256}"

    # Build the depends_on block from flake.nix + rayvn.pkg overrides
    local depsBlock
    depsBlock="${ getBrewDependencies "${project}" "${PWD}"; }" || fail "could not find the formula's dependencies"

    # Load project metadata from rayvn.pkg
    local pkgFile='rayvn.pkg'
    [[ -f "${pkgFile}" ]] || fail "rayvn.pkg not found"
    sourceConfigFile "${pkgFile}" project

    # Read formula template and substitute markers
    declare -g _brewFormula=''
    _renderBrewFormula "${templateFile}" "${project}" "${url}" "${sha256}" "${depsBlock}" _brewFormula
}

# Sets the named var to the SHA-256 hash of a tag's tarball on GitHub, once it is a tarball of the commit: GitHub can take
# a moment to have that of a new tag, or answer with an error. Args: url commit sha256Ref

_hashReleaseTarball() {
    local url="$1" commit="$2"
    local -n hashRef_=$3
    local file_ try_ commit_='' output_
    file_="${ makeTempFile; }" || fail
    for (( try_=0; try_ < 10; try_++ )); do
        (( try_ )) && sleep 3
        curl --fail --silent --location --output "${file_}" "${url}" || continue
        commit_="${ gzip -dc "${file_}" 2> /dev/null | git get-tar-commit-id 2> /dev/null; }" # git archive adds it
        [[ ${commit_} == "${commit}" ]] && break
    done
    [[ ${commit_} == "${commit}" ]] || fail "could not download a tarball of ${commit:0:7} from" url "${url}"
    output_="${ shasum -a 256 "${file_}"; }" || fail "could not hash the tarball"
    hashRef_="${output_%% *}"
    [[ ${hashRef_} =~ ^[0-9a-f]{64}$ ]] || fail "could not hash the tarball"
}

# Updates the formula in the Homebrew tap to the one that _prepareBrewFormula made. Args: ghRepo version

_updateBrewFormula() {
    local ghRepo="$1"
    local version="$2"
    local project="${ghRepo#*/}"
    local brewTapRepo="${rayvnBrewTap%%/*}/homebrew-${rayvnBrewTap#*/}" # the tap's GitHub repo
    showHeader "Updating Homebrew formula for ${project} v${version}"
    [[ -n ${_brewFormula} ]] || fail "the formula was not prepared"

    # Push to tap via GitHub API
    local tapApiPath="repos/${brewTapRepo}/contents/Formula/${project}.rb"

    # Get current file SHA (needed for update; absent for initial creation)
    local currentSha errors; errors="${ makeTempFile; }" || fail
    if ! currentSha="${ gh api "${tapApiPath}" --jq '.sha' 2> "${errors}"; }"; then
        grep -q 'HTTP 404' "${errors}" || fail "could not read the formula in tap ${brewTapRepo}:" literal "${ cat "${errors}"; }"
        currentSha=''
    fi

    # Base64-encode the formula content (compatible with macOS and Linux)
    local encoded
    encoded="${ printf '%s' "${_brewFormula}" | base64 | tr -d '\n'; }"

    local putArgs=(
        --method PUT
        -f "message=Update ${project}.rb for v${version}"
        -f "content=${encoded}"
    )
    [[ -n ${currentSha} ]] && putArgs+=(-f "sha=${currentSha}")

    gh api "${tapApiPath}" "${putArgs[@]}" > /dev/null || fail "Failed to update formula in tap ${brewTapRepo}"
    echo "Formula ${project}.rb updated in ${brewTapRepo}"
}

