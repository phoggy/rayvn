#!/usr/bin/env bash

# Manages rayvn-central project registration.
# Use via: require 'rayvn/central'
#@internal

# ◇ Request registration of a rayvn project name on rayvn-central.
#
# · ARGS
#
#   projectName (string)  Name to register; fails if already taken in the central registry.
#
# · SIDE EFFECTS
#
#   Creates a GitHub issue in the rayvn-central/registry repo with project name, description,
#   public GitHub URL, and earliest commit date (or current timestamp if no commits exist).
#
# · NOTES
#
#   PWD must be the root of the project, in a git repo whose origin is on github.com. Its rayvn.pkg must have the same
#   projectName, and a projectDescription. Fails if not. Only the https URL of the repo is sent, without any user name
#   or token that is in the origin's URL.

registerProjectOnRayvnCentral() {
    local registryFile pkgFile pkgProjectName projectDescription entryFile projectUrl registeredDate title issueUrl
    local projectName="$1"
    [[ -n ${projectName} ]] || fail "project name required"

    # Fail if already registered

    registryFile="${ getProjectRegistryPath "${projectName}"; }"
    if [[ -f "${registryFile}" ]]; then
        projectUrl=${ cat "${registryFile}" | grep projectUrl | cut -d'=' -f2 | tr -d "'"; }
        fail "project name '${projectName}' is taken, registered to ${projectUrl}"
    fi

    # Make sure we are in a rayvn project dir

    pkgFile='rayvn.pkg'
    [[ -f "${pkgFile}" ]] || fail "${PWD} is not a rayvn project"

    # Make sure the PWD is in a git repo with a remote

    assertGitRepo
    projectUrl="${ git remote get-url origin 2> /dev/null; }" || fail "repo must have a remote origin URL"
    _setPublicGitHubUrl projectUrl || fail "the repo's origin must be on github.com"

    # Make sure the project name in the rayvn.pkg matches the one specified

    pkgProjectName=${ gawk -F"'" '/^projectName=/{print $2}' "${pkgFile}"; }
    [[ "${pkgProjectName}" == "${projectName}" ]] || \
        fail "rayvn.pkg projectName '${pkgProjectName:-<not found>}' does not match '${projectName}'"

    projectDescription=${ gawk -F"'" '/^projectDescription=/{print $2}' "${pkgFile}"; }
    [[ -n ${projectDescription} ]] || fail "rayvn.pkg projectDescription is not set"
    [[ ${projectDescription} != 'TODO' ]] || fail "rayvn.pkg projectDescription must be updated from 'TODO'"

    # OK, we're good to go. Are there any commits?

    if git rev-parse --verify HEAD > /dev/null 2>&1; then

        # Yes, so use the date of the first one for the registered date

        registeredDate=${ git log --reverse --format="%at" | head -1; } || fail
        # Platform-agnostic date formatting: try GNU date first, fall back to BSD date
        registeredDate=${ date -d "@${registeredDate}" "+%Y-%m-%d_%H.%M.%S_%Z" 2> /dev/null || date -r "${registeredDate}" "+%Y-%m-%d_%H.%M.%S_%Z"; }

    else

        # No, so use the current date

        registeredDate=${ timeStamp; }
    fi

    # Generate the registry entry for the issue body

    entryFile=${ makeTempFile; }
    {
        echo '#!/usr/bin/env bash'
        echo
        echo '# Project Registration'
        echo
        echo "projectName=${projectName}"
        echo "projectDescription='${projectDescription}'"
        echo "projectUrl=${projectUrl}"
        echo "projectRegisteredDate='${registeredDate}'"

    } > "${entryFile}"

    # Create the issue in the registry repo

    (
        cd "${_rayvnCentralRegistryRepoDir}" || fail
        title="REGISTRATION REQUEST: project '${projectName}'"
        issueUrl=${ gh issue create --title "${title}" --body-file "${entryFile}" | grep github.com; } || fail
        show bold "Track your registration request here:" url "${issueUrl}"
    )
}

# ◇ Returns the path to a project's registry file in the rayvn-central registry repo (may not exist).

getProjectRegistryPath() {
    local projectName="$1"
    echo "${_rayvnCentralRegistryRepoDir}/${projectName}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/central' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

# Changes the GitHub remote URL (HTTPS or SSH) in a variable to its repo's https URL, which has no user, password or
# token. Returns 1 if it is not one. Args: urlVar

_setPublicGitHubUrl() {
    local -n urlRef_=$1
    local host_='(www\.|ssh\.)?[Gg][Ii][Tt][Hh][Uu][Bb]\.[Cc][Oo][Mm]'
    [[ ${urlRef_} =~ ^((https?|ssh|git)://)?([^/@]*@)?${host_}(:[0-9]+/|[:/])/?([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)/?$ ]] || return 1
    local owner_="${BASH_REMATCH[6]}" repo_="${BASH_REMATCH[7]%.git}"
    [[ -n ${repo_} ]] || return 1
    urlRef_="https://github.com/${owner_}/${repo_}"
}

_init_rayvn_central() {
    require 'rayvn/prompt'
    local configDir

    # We need the rayvn-central registry repo cloned locally.

    configDir="${ configDirPath; }"
    declare -gr _rayvnCentralReposDir="${configDir}/rayvn-central"
    declare -gr _rayvnCentralRegistryRepoDir="${_rayvnCentralReposDir}/registry"
    declare -gr _rayvnCentralRegistryDir="${_rayvnCentralRegistryRepoDir}/registry"

    # Do we already have the repo? The directory alone does not mean so: a clone that failed can leave it.

    if [[ ! -d "${_rayvnCentralRegistryRepoDir}/.git" ]]; then

        # Nope, so clone it. If that is stopped partway, git removes what it made, or, if it was killed, leaves the
        # partial one, so make it under another name.
        (
            local partialDir="${_rayvnCentralReposDir}/registry.partial"
            ensureDir "${_rayvnCentralReposDir}"
            rm -rf "${partialDir}" || fail "could not remove" path "${partialDir}"
            rmdir "${_rayvnCentralRegistryRepoDir}" 2> /dev/null
            echo "Cloning rayvn-central registry repo"
            git clone --quiet "https://github.com/rayvn-central/registry" "${partialDir}" ||
                fail "could not clone the registry: check your network connection, then try again"
            mv "${partialDir}" "${_rayvnCentralRegistryRepoDir}" ||
                fail "could not make" path "${_rayvnCentralRegistryRepoDir}"
        ) || exit 1
    else

        # Yes, ensure it is current
        (
            cd "${_rayvnCentralRegistryRepoDir}" || fail
            git pull --quiet > /dev/null ||
                fail "could not update the registry: check your network connection, then try again"
        ) || exit 1
    fi
}

