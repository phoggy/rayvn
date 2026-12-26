#!/usr/bin/env bash

# Project dependency checking and brew formula generation.
# Use via: require 'rayvn/dependencies'
#@internal

# ◇ Check that all required dependencies for a project are available in PATH, printing install hints and failing if
#   any are missing. Silently skips if the project root or flake.nix is not accessible.
#
# · ARGS
#
#   projectName (string)  Name of the rayvn project to check.
#
# · ENV VARS (from rayvn.pkg)
#
#   nixBinaryMap       Map of nix pkg name → binary name overrides. [R/W]
#   nixBrewMap         Map of nix pkg name → brew formula overrides. [R/W]
#   nixBrewExclude     Array of nix pkg names to skip brew checks for. [R/W]
#   nixSkipBinaryCheck Array of nix pkg names with no on-PATH binary to check (e.g. a sourced
#                      shell library like bash-completion); still included in the brew formula. [R/W]
#   gemDeps            Map of gem name → binary name for Ruby gem dependencies. [R/W]

checkProjectDependencies() {
    local projectName="$1"

    # Find the project root (silently skip if flake.nix not accessible)
    local projectRoot=''
    _depsProjectRoot "${projectName}" projectRoot || return 0

    # Load overrides from rayvn.pkg (nixBinaryMap for correct binary names, nixBrewMap for install hints)
    local pkgFile="${projectRoot}/rayvn.pkg"
    # The maps are declared even if it has none: without that, bash evaluates a key as arithmetic, which can run commands.
    unset nixBinaryMap nixBrewMap nixBrewExclude nixSkipBinaryCheck gemDeps projectFlake
    declare -gA nixBinaryMap=() nixBrewMap=()
    [[ -f "${pkgFile}" ]] && sourceConfigFile "${pkgFile}"

    # Check each dep
    local missing=() nixN binN
    local entry type name
    while IFS=: read -r type name; do
        case "${type}" in
            pkg)
                nixN="${name}"
                memberOf "${nixN}" nixBrewExclude && continue
                memberOf "${nixN}" nixSkipBinaryCheck && continue
                binN="${nixBinaryMap[${nixN}]:-${nixN}}"
                command -v "${binN}" &> /dev/null || missing+=("${nixN}:${binN}")
                ;;
            local)
                local varName="${name}"        # e.g. "mrldPkg"
                local projName="${varName%Pkg}" # e.g. "mrld"
                command -v "${projName}" &> /dev/null || missing+=("${projName}:${projName}")
                ;;
        esac
    done < <( _extractFlakeDeps "${projectRoot}" )

    if (( ${#missing[@]} )); then
        local formula
        for entry in "${missing[@]}"; do
            nixN="${entry%%:*}"
            binN="${entry##*:}"
            formula="${nixBrewMap[${nixN}]:-${nixN}}"
            if [[ ${binN} == "${nixN}" ]]; then
                show bold literal "${projectName}" "missing required dependency:" primary literal "${binN}" >&2
            else
                show bold literal "${projectName}" "missing required dependency:" primary literal "${binN}" "(${nixN} for nix)" >&2
            fi
            echo
            show "  brew envs:" primary "brew install ${formula}" >&2
            show "   nix envs:" primary "nix profile add ${ _depsFlakeRef "${projectName}" "${projectRoot}"; }" >&2
            echo
        done
        fail "required dependencies not found"
    fi

    checkGemDependencies "${projectName}" "${projectRoot}"
}

# ◇ Check that all Ruby gem dependencies for a project are available in PATH, printing install hints and failing
#   if any are missing. Reads gemDeps from rayvn.pkg. Silently succeeds if no gemDeps are declared.
#
# · ARGS
#
#   projectName (string)  Name of the rayvn project to check.
#   projectRoot (string)  Root path of the project; defaults to ${projectName}Home or PWD.
#
# · ENV VARS (from rayvn.pkg)
#
#   gemDeps  Map of gem package name → binary name (e.g. [bundler]='bundle'). [R/W]

checkGemDependencies() {
    local projectName="$1"
    local projectRoot="${2:-}"

    if [[ -z ${projectRoot} ]]; then
        local homeVar="${projectName//-/_}Home"
        projectRoot="${!homeVar:-${PWD}}"
    fi

    local pkgFile="${projectRoot}/rayvn.pkg"
    [[ -f "${pkgFile}" ]] || return 0

    unset gemDeps projectFlake
    sourceConfigFile "${pkgFile}"
    (( ${#gemDeps[@]} )) || return 0

    local missing=() gemName binName
    for gemName in "${!gemDeps[@]}"; do
        binName="${gemDeps[${gemName}]}"
        command -v "${binName}" &> /dev/null || missing+=("${gemName}:${binName}")
    done

    if (( ${#missing[@]} )); then
        local entry gemAvailable=0
        command -v gem &> /dev/null && gemAvailable=1
        for entry in "${missing[@]}"; do
            gemName="${entry%%:*}"
            binName="${entry##*:}"
            show bold "${projectName}" "missing required dependency:" primary "${binName}" >&2
            echo
            if (( gemAvailable )); then
                show "  brew envs:" primary "gem install ${gemName}" >&2
            else
                show "  brew envs:" primary "brew install ruby" dim "(then: gem install ${gemName})" >&2
            fi
            show "   nix envs:" primary "nix profile add ${ _depsFlakeRef "${projectName}" "${projectRoot}"; }" >&2
            echo
        done
        fail "required gem dependencies not found"
    fi
}

# ◇ Outputs 'depends_on' formula lines for a project's brew dependencies. Reads flake.nix deps and applies name
#   mappings and exclusions from rayvn.pkg. Other rayvn projects (e.g. rayvnPkg) are named in the tap releases publish
#   to, e.g. rayvn-central/tap/rayvn, unless nixPkgTapOverrides in rayvn.pkg names another formula.
#
# · ARGS
#
#   projectName (string)  Name of the rayvn project (e.g. 'rayvn', 'valt').
#   projectRoot (dir)     Root path of the project (default: the project's home variable, e.g. valtHome, else PWD).

getBrewDependencies() {
    local projectName="$1"
    local projectRoot="${2:-}"

    if [[ -z ${projectRoot} ]]; then
        local homeVar="${projectName//-/_}Home"
        projectRoot="${!homeVar}"
        [[ -n ${projectRoot} ]] || projectRoot="${PWD}"
    fi

    local pkgFile="${projectRoot}/rayvn.pkg"
    unset nixBrewMap nixBrewExclude nixPkgTapOverrides
    declare -gA nixBrewMap=() nixPkgTapOverrides=() # so that a key is not evaluated as arithmetic
    [[ -f "${pkgFile}" ]] && sourceConfigFile "${pkgFile}"

    local type name
    while IFS=: read -r type name; do
        case "${type}" in
            pkg)
                local nixName="${name}"
                memberOf "${nixName}" nixBrewExclude && continue
                local formula="${nixBrewMap[${nixName}]:-${nixName}}"
                echo "  depends_on \"${formula}\""
                ;;
            local)
                local varName="${name}"        # e.g. "mrldPkg"
                local projName="${varName%Pkg}" # e.g. "mrld"
                local formula
                if [[ -n ${nixPkgTapOverrides[${varName}]+defined} ]]; then
                    formula="${nixPkgTapOverrides[${varName}]}"
                else
                    formula="${rayvnBrewTap}/${projName}"
                fi
                echo "  depends_on \"${formula}\""
                ;;
        esac
    done < <( _extractFlakeDeps "${projectRoot}" )
}

# ◇ Outputs, one per line, the names of the local packages in a project's flake.nix runtimeDeps: each XxxPkg variable,
#   as Xxx, e.g. rayvn and valt. These are the other rayvn projects it depends on, and any package its flake builds
#   itself (e.g. typst), which a caller can tell apart by looking for each as a rayvn project. Fails if the project
#   has no flake.nix.
#
# · ARGS
#
#   projectRoot (string)  Root path of the project.
#
# · EXAMPLE
#
#   local name
#   for name in ${ getLocalFlakeDependencies "${projectRoot}"; }; do ...; done

getLocalFlakeDependencies() {
    local projectRoot="$1"
    assertFileExists "${projectRoot}/flake.nix" # here: a failure in the process substitution below would go unseen
    local -A seen=()
    local type name
    while IFS=: read -r type name; do
        [[ ${type} == local ]] || continue
        name="${name%Pkg}"
        [[ -v seen[${name}] ]] && continue
        seen[${name}]=1
        echo "${name}"
    done < <( _extractFlakeDeps "${projectRoot}" )
}

# ◇ Add a command to those ensureRequiredCommands checks for: an optional tool that a program needs only for some of
#   what it does (e.g. a valt backup source's), so is not one of its dependencies. Says how to install the command, for
#   each way it can be: ensureRequiredCommands offers the one that matches how rayvn was installed. A command added
#   again replaces the earlier one.
#
# · ARGS
#
#   command (string)      The command, as it is found on the PATH, e.g. bw.
#   description (string)  What it is, e.g. 'the Bitwarden CLI'.
#
# · OPTIONS
#
#   --brew FORMULA  The Homebrew formula that installs it, e.g. bitwarden-cli.
#   --nix PACKAGE   The nixpkgs package that installs it, e.g. bitwarden-cli.
#   --nix-os OS     The one OS the nixpkgs package works on: linux or macos (default: both).
#   --url URL       Where to get it by hand, when it cannot be installed for you.
#   --for WHO       What needs it, for the message when it is missing, e.g. 'the bitwarden source'.
#
# · EXAMPLE
#
#   requireCommand bw 'the Bitwarden CLI' --brew bitwarden-cli --nix bitwarden-cli --nix-os linux \
#       --url https://bitwarden.com/help/cli/ --for 'the bitwarden source'
#   ensureRequiredCommands

requireCommand() {
    local command="$1" description="$2"
    [[ -n ${command} && -n ${description} ]] || invalidArgs "a command and its description are required"
    shift 2
    local brew='' nix='' nixOs='' url='' for=''
    while (( $# )); do
        case "$1" in
            --brew) shift; brew="$1" ;;
            --nix) shift; nix="$1" ;;
            --nix-os) shift; [[ $1 == linux || $1 == macos ]] || invalidArgs "--nix-os must be linux or macos, not: $1"
                nixOs="$1" ;;
            --url) shift; url="$1" ;;
            --for) shift; for="$1" ;;
            *) invalidArgs "unknown option: $1" ;;
        esac
        shift
    done
    memberOf "${command}" _depsRequired || _depsRequired+=("${command}")
    _depsRequiredDescription[${command}]="${description}"
    _depsRequiredBrew[${command}]="${brew}"
    _depsRequiredNix[${command}]="${nix}"
    _depsRequiredNixOs[${command}]="${nixOs}"
    _depsRequiredUrl[${command}]="${url}"
    _depsRequiredFor[${command}]="${for}"
}

# ◇ Check that every command added with requireCommand is on the PATH, offering to install each one that is not, then
#   forget them. A missing command is installed the way rayvn was, if it says how (Homebrew or Nix), else with the
#   other of those that is available; each install is shown and asked about first, and checked after. Fails, saying
#   where to get each one, if any is still missing: declined, failed, or with no way to install it.

ensureRequiredCommands() {
    local -a missing=()
    local command
    for command in "${_depsRequired[@]}"; do
        type -p "${command}" > /dev/null || missing+=("${command}")
    done
    if (( ${#missing[@]} )); then
        echo
        local needs
        for command in "${missing[@]}"; do
            needs=''
            [[ -n ${_depsRequiredFor[${command}]} ]] && needs=", but ${_depsRequiredFor[${command}]} needs it"
            show "${_crossMark}" bold "${_depsRequiredDescription[${command}]}" "(${command}) is not installed${needs}."
        done
        local -a stillMissing=()
        for command in "${missing[@]}"; do
            _depsInstallCommand "${command}" || stillMissing+=("${command}")
        done
        if (( ${#stillMissing[@]} )); then
            echo
            for command in "${stillMissing[@]}"; do
                _depsShowWhereToGet "${command}"
            done
            _depsForgetRequired
            fail "not installed: ${stillMissing[*]}"
        fi
    fi
    _depsForgetRequired
    return 0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/dependencies' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_dependencies() {
    require 'rayvn/config' 'rayvn/prompt'

    # The Homebrew tap that releases publish formulas to (see 'rayvn release'), so the tap other rayvn projects'
    # formulas are in

    declare -gr rayvnBrewTap='rayvn-central/tap'

    # The commands added with requireCommand, in the order added, and how to install each

    declare -ga _depsRequired=()
    declare -gA _depsRequiredDescription=() _depsRequiredBrew=() _depsRequiredNix=() _depsRequiredNixOs=()
    declare -gA _depsRequiredUrl=() _depsRequiredFor=()
}

_depsForgetRequired() {
    _depsRequired=()
    _depsRequiredDescription=() _depsRequiredBrew=() _depsRequiredNix=() _depsRequiredNixOs=()
    _depsRequiredUrl=() _depsRequiredFor=()
}

# Outputs how rayvn was installed: nix, brew, or other (e.g. a git checkout).
_depsInstalledBy() {
    if (( inNix )); then
        echo nix
        return 0
    fi
    local prefix
    if command -v brew > /dev/null && prefix="${ brew --prefix 2> /dev/null; }" && [[ ${rayvnHome} == "${prefix}"/* ]]; then
        echo brew
    else
        echo other
    fi
}

# Outputs this OS, as requireCommand's --nix-os names it: linux or macos.
_depsOs() {
    [[ ${ uname; } == Darwin ]] && echo macos || echo linux
}

# Outputs the command that installs a required command, with the way rayvn was installed if possible, else with the
# other of Homebrew and Nix that is available, or nothing if there is no way. Args: command
_depsInstallMethod() {
    local command="$1"
    local brew="${_depsRequiredBrew[${command}]}" nix="${_depsRequiredNix[${command}]}"
    local nixOs="${_depsRequiredNixOs[${command}]}"
    [[ -n ${nix} && -n ${nixOs} && ${nixOs} != "${ _depsOs; }" ]] && nix='' # its package does not work here
    local -a order=(brew nix)
    [[ ${ _depsInstalledBy; } == nix ]] && order=(nix brew)
    local method
    for method in "${order[@]}"; do
        case ${method} in
            brew) [[ -n ${brew} ]] && command -v brew > /dev/null && { echo "brew install ${brew}"; return 0; } ;;
            nix) [[ -n ${nix} ]] && command -v nix > /dev/null && { echo "nix profile add nixpkgs#${nix}"; return 0; } ;;
        esac
    done
    return 0
}

# Offers to install a missing required command, and installs it if accepted. Succeeds if it is then on the PATH.
# Args: command
_depsInstallCommand() {
    local command="$1"
    local install; install="${ _depsInstallMethod "${command}"; }"
    [[ -n ${install} ]] || return 1
    echo
    show "${_depsRequiredDescription[${command}]^}" "can be installed with:" primary "${install}"
    local choice
    confirm "Install it now?" yes no choice || return 1
    (( choice == 0 )) || return 1
    echo
    local -a words
    read -r -a words <<< "${install}"
    "${words[@]}" || { warn "could not install ${command}"; return 1; }
    hash -r
    type -p "${command}" > /dev/null && return 0
    warn "${command} is still not on the PATH after: ${install}"
    return 1
}

# Shows how to get a required command that is still missing: the ways to install it, and where to get it by hand.
# Args: command
_depsShowWhereToGet() {
    local command="$1"
    local brew="${_depsRequiredBrew[${command}]}" nix="${_depsRequiredNix[${command}]}"
    local nixOs="${_depsRequiredNixOs[${command}]}" url="${_depsRequiredUrl[${command}]}"
    show "To use ${_depsRequiredDescription[${command}]} (${command}), install it:"
    [[ -n ${brew} ]] && show "  with Homebrew:" primary "brew install ${brew}"
    if [[ -n ${nix} ]]; then
        local only=''
        [[ ${nixOs} == linux ]] && only=' (Linux only)'
        [[ ${nixOs} == macos ]] && only=' (macOS only)'
        show "  with Nix${only}:" primary "nix profile add nixpkgs#${nix}"
    fi
    [[ -n ${url} ]] && show "  or get it from" url "${url}"
    return 0
}

# Find the project root containing flake.nix, setting the result via nameref.
# Returns 1 (silently skip) if flake.nix is not accessible.
# Args: projectName projectRootRef
_depsProjectRoot() {
    local projectName="$1"
    local -n rootRef_="$2"

    local homeVar="${projectName//-/_}Home"
    local candidateRoot="${!homeVar}"
    [[ -n ${candidateRoot} ]] || candidateRoot="${PWD}"

    if [[ -f "${candidateRoot}/flake.nix" ]]; then
        rootRef_="${candidateRoot}"
        return 0
    fi

    return 1  # flake.nix not found — Nix/Homebrew install, skip dep check
}

# Outputs the project's flake reference, e.g. github:alex/myproj/release, for install hints: from projectFlake (which a
# Nix build adds to rayvn.pkg; one of an earlier rayvn ends in the version, which is left out), else the GitHub repo of its git remote or of its flake.nix homepage.
# Args: projectName projectRoot
_depsFlakeRef() {
    local projectName="$1" projectRoot="$2"
    [[ ${projectFlake:-} =~ ^(.*)/v[0-9][^/]*$ ]] && { echo "${BASH_REMATCH[1]}"; return 0; }
    [[ -n ${projectFlake:-} ]] && { echo "${projectFlake}"; return 0; }
    local source; source="${ git -C "${projectRoot}" config --get remote.origin.url 2> /dev/null; }"
    [[ ${source} == *github.com* ]] || source="${ grep -m1 'homepage = ' "${projectRoot}/flake.nix" 2> /dev/null; }"
    if [[ ${source} =~ github\.com[:/]([^/]+)/([^/.\"]+) ]]; then
        echo "github:${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"
    else
        echo "github:OWNER/${projectName}"
    fi
}

# Parse the runtimeDeps block from flake.nix and print dep entries.
# Each line of output is either "pkg:name" (for pkgs.X) or "local:XxxPkg" (for local XxxPkg vars).
# Args: projectRoot
_extractFlakeDeps() {
    local projectRoot="$1"
    local flakeFile="${projectRoot}/flake.nix"

    [[ -f "${flakeFile}" ]] || fail "flake.nix not found at" path "${flakeFile}"

    gawk '
        /runtimeDeps[[:space:]]*=/ { inDeps=1; depth=0 }
        inDeps {
            line = $0

            # Track bracket depth to find end of runtimeDeps expression
            n = split($0, chars, "")
            for (i=1; i<=n; i++) {
                if (chars[i] == "[") depth++
                else if (chars[i] == "]") depth--
            }

            # Extract pkgs.X references (excluding utility namespaces)
            remaining = line
            while (match(remaining, /pkgs\.([a-zA-Z][a-zA-Z0-9_-]*)/, m)) { # lint-ok
                pkg = m[1]
                if (pkg != "lib" && pkg != "stdenv") {
                    print "pkg:" pkg
                }
                remaining = substr(remaining, RSTART + RLENGTH)
            }

            # Extract local XxxPkg variable references (e.g. rayvnPkg, mrldPkg)
            remaining = line
            while (match(remaining, /([a-zA-Z][a-zA-Z0-9_]*)Pkg/, m)) { # lint-ok
                print "local:" m[1] "Pkg"
                remaining = substr(remaining, RSTART + RLENGTH)
            }

            # End of runtimeDeps: bracket depth balanced and semicolon present
            if (depth == 0 && $0 ~ /;/) inDeps = 0
        }
    ' "${flakeFile}"
}
