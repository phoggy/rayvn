#!/usr/bin/env bash
# REQUIRES: nix
# shellcheck disable=SC2155

# Tests for nix build output structure and nix profile install

main() {
    init "$@"

    testNixBuild
    testNixProfileInstall

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Use the real Nix settings: rayvn test gives us an empty HOME, and they may be what enables the nix commands

    local realConfig="${rayvnTest_RealHome:-}/.config/nix/nix.conf"
    [[ -z ${NIX_USER_CONF_FILES:-} && -f ${realConfig} ]] && export NIX_USER_CONF_FILES="${realConfig}"

    declare -grx testProfile="${ tempDirPath; }/nix-test-profile"
}

testNixBuild() {
    echo "nix build path:${rayvnHome}"
    local storePath errors; errors="${ makeTempFile; }"
    storePath=${ nix build "path:${rayvnHome}" --no-link --print-out-paths 2> "${errors}"; }
    [[ -n "${storePath}" ]] || { tail -20 "${errors}"; fail "nix build should produce a store path"; }
    echo "store path: ${storePath}"

    # Assert expected layout
    assertFileExists "${storePath}/bin/rayvn"
    assertFileExists "${storePath}/bin/rayvn.up"
    assertDirectory "${storePath}/share/rayvn/lib"
    assertDirectory "${storePath}/share/rayvn/etc/templates"
    assertDirectory "${storePath}/share/rayvn/etc"
    assertFileExists "${storePath}/share/rayvn/rayvn.pkg"

    # git, which 'rayvn new', 'release' and others run, comes with it, as does rayvn-tmp, for macOS only

    grep -q -- '-git-[0-9]' "${storePath}/bin/rayvn" || fail "git must be on the PATH of the installed rayvn"
    if (( onMacOS )); then
        assertContains 'rayvn' "${ "${storePath}/bin/rayvn-tmp" --version 2>&1; }"
    else
        assertFileDoesNotExist "${storePath}/bin/rayvn-tmp"
    fi
    echo "nix build layout verified"
}

testNixProfileInstall() {
    echo "nix profile install path:${rayvnHome} --profile ${testProfile}"
    local errors; errors="${ makeTempFile; }"
    nix profile install "path:${rayvnHome}" --profile "${testProfile}" 2> "${errors}" \
        || { tail -20 "${errors}"; fail "nix profile install should succeed"; }

    assertFileExists "${testProfile}/bin/rayvn"

    local version
    version=${ "${testProfile}/bin/rayvn" -v 2>&1; }
    [[ "${version}" == rayvn* ]] || fail "rayvn -v should start with 'rayvn', got: ${version}"
    echo "nix profile install verified: ${version}"
}

source rayvn.up 'rayvn/core' 'rayvn/test'
main "$@"
