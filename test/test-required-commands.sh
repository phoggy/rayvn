#!/usr/bin/env bash

# Required commands (requireCommand, ensureRequiredCommands): a missing command is offered to be installed, the way
# rayvn was installed if possible. How rayvn was installed, the OS, the answer to the question, and brew and nix are
# all stand-ins, so functions must be modifiable; an "install" puts a script on the PATH, in a temp dir.

main() {
    init "$@"

    testPresentCommandNeedsNothing
    testInstallsWithBrew
    testNixInstallPrefersNix
    testNixPackageForOtherOsIsSkipped
    testDeclinedInstallFails
    testNoWayToInstallFails
    testFailedInstallFails
    testRequiredCommandsAreForgotten

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Stand-ins, each set per test

    declare -g installedBy=brew os=linux answer=0 failInstall=0 installLog
    installLog="${ makeTempFile 'install-XXXXXX.log'; }"
    declare -g binDir; binDir="${ makeTempDir 'bin-XXXXXX'; }"
    PATH="${binDir}:${PATH}"

    _depsInstalledBy() { echo "${installedBy}"; }
    _depsOs() { echo "${os}"; }
    confirm() {
        local -n _mockChoiceRef=$4
        _mockChoiceRef=${answer}
        return 0
    }
    brew() { _fakeInstall brew "$@"; }
    nix() { _fakeInstall nix "$@"; }
}

# Logs the install, and puts the command on the PATH (unless failInstall is set). The command is the package name
# with 'pkg-' removed. Args: tool args...
_fakeInstall() {
    echo "$*" >> "${installLog}"
    (( failInstall )) && return 1
    local package="${*: -1}"
    package="${package#nixpkgs#}"
    printf '#!/usr/bin/env bash\n' > "${binDir}/${package#pkg-}"
    chmod +x "${binDir}/${package#pkg-}"
}

# Sets up one test: an empty install log, and no stand-in commands installed. Args: installedBy os answer [failInstall]
_reset() {
    installedBy="$1" os="$2" answer="$3" failInstall="${4:-0}"
    : > "${installLog}"
    rm -f "${binDir:?}"/*
}

# Runs ensureRequiredCommands in a subshell (it fails if a command is still missing), setting the named var to its
# output and exit status, as 'STATUS|OUTPUT'. Args: resultVarName
_ensure() {
    local -n _ensureResultRef=$1
    local output status
    output="${ ( ensureRequiredCommands ) 2>&1; }"
    status=$?
    _ensureResultRef="${status}|${output}"
    _depsForgetRequired # the subshell forgot them, not this shell
}

testPresentCommandNeedsNothing() {
    _reset brew linux 0
    requireCommand bash 'bash' --brew bash
    local result; _ensure result
    assertEqual 0 "${result%%|*}" "a command on the PATH must need nothing"
    assertEqual '' "${ cat "${installLog}"; }" "nothing must be installed"
}

testInstallsWithBrew() {
    _reset brew linux 0
    requireCommand rvtool1 'the test tool' --brew pkg-rvtool1 --nix pkg-rvtool1 --for 'the test source'
    local result; _ensure result
    assertEqual 0 "${result%%|*}" "an accepted install must succeed: ${result}"
    assertContains 'the test source needs it' "${result}" "it must say what needs the command"
    assertEqual 'brew install pkg-rvtool1' "${ cat "${installLog}"; }" "a Homebrew install of rayvn must install with brew"
}

testNixInstallPrefersNix() {
    _reset nix linux 0
    requireCommand rvtool2 'the test tool' --brew pkg-rvtool2 --nix pkg-rvtool2
    local result; _ensure result
    assertEqual 0 "${result%%|*}" "an accepted install must succeed: ${result}"
    assertEqual 'nix profile add nixpkgs#pkg-rvtool2' "${ cat "${installLog}"; }" "a Nix install of rayvn must install with nix"
}

testNixPackageForOtherOsIsSkipped() {
    _reset nix macos 0
    requireCommand rvtool3 'the test tool' --brew pkg-rvtool3 --nix pkg-rvtool3 --nix-os linux
    local result; _ensure result
    assertEqual 0 "${result%%|*}" "an accepted install must succeed: ${result}"
    assertEqual 'brew install pkg-rvtool3' "${ cat "${installLog}"; }" "a Linux-only Nix package must not be used on macOS"
}

testDeclinedInstallFails() {
    _reset brew linux 1
    requireCommand rvtool4 'the test tool' --brew pkg-rvtool4 --nix pkg-rvtool4 --nix-os linux \
        --url https://example.com/rvtool4
    local result; _ensure result
    assertNotEqual 0 "${result%%|*}" "a declined install must fail"
    assertEqual '' "${ cat "${installLog}"; }" "nothing must be installed"
    assertContains 'brew install pkg-rvtool4' "${result}" "it must say how to install it with Homebrew"
    assertContains 'nix profile add nixpkgs#pkg-rvtool4' "${result}" "it must say how to install it with Nix"
    assertContains 'Linux only' "${result}" "it must say the Nix package is for Linux only"
    assertContains 'https://example.com/rvtool4' "${result}" "it must say where to get it"
}

testNoWayToInstallFails() {
    _reset other linux 0
    requireCommand rvtool5 'the test tool' --url https://example.com/rvtool5
    local result; _ensure result
    assertNotEqual 0 "${result%%|*}" "a command with no way to install it must fail"
    assertEqual '' "${ cat "${installLog}"; }" "nothing must be installed"
    assertContains 'https://example.com/rvtool5' "${result}" "it must say where to get it"
}

testFailedInstallFails() {
    _reset brew linux 0 1
    requireCommand rvtool6 'the test tool' --brew pkg-rvtool6
    local result; _ensure result
    assertNotEqual 0 "${result%%|*}" "a failed install must fail"
    assertContains 'could not install rvtool6' "${result}" "it must say the install failed"
}

testRequiredCommandsAreForgotten() {
    _reset brew linux 0
    requireCommand rvtool7 'the test tool' --brew pkg-rvtool7
    ensureRequiredCommands > /dev/null 2>&1
    assertEqual 0 "${#_depsRequired[@]}" "the commands must be forgotten once checked"
}

rayvnTest_ModifiableFunctions=1
source rayvn.up 'rayvn/test' 'rayvn/dependencies'
main "$@"
