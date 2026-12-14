#!/usr/bin/env bash

# Writing the release version, finding the flake inputs to lock to releases, and reporting why the Linux test failed.

main() {
    init "$@"

    testWriteReleaseVersion
    testOwnFlakeInputs
    testAuditDocsWithoutLibraries
    testLinuxTestFailure

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
}

# The post-release version and empty date in rayvn.pkg, and the version in flake.nix, become the release's

testWriteReleaseVersion() {
    local dir; dir="${ makeTempDir; }"
    printf "projectName='demo'\nprojectVersion='0.4.0+'\nprojectReleaseDate=''\n" > "${dir}/rayvn.pkg"
    printf '%s\n' '{' '  dep = pkgs.dep.overrideAttrs (old: rec {' '    version = "2.0.0";' '  });' \
        '  demo = mkDerivation {' '    pname = "demo";' '    version = "0.4.0";' '  };' \
        '  demoRecover = mkDerivation {' '    pname = "demo-recover";' '    version = "0.4.0";' '  };' \
        '  tool = mkDerivation {' '    pname = "tool";' '    version = "1.2.3";' '  };' '}' > "${dir}/flake.nix"

    _writeReleaseVersion "${dir}/rayvn.pkg" "${dir}/flake.nix" '0.5.0' '2026-11-08 12:00:00 PST'

    assertInFile "projectVersion='0.5.0'" "${dir}/rayvn.pkg"
    assertInFile "projectReleaseDate='2026-11-08 12:00:00 PST'" "${dir}/rayvn.pkg"
    assertInFile "projectName='demo'" "${dir}/rayvn.pkg"
    assertEqual 2 "${ grep -c 'version = "0.5.0";' "${dir}/flake.nix"; }" "the project's packages get the version"
    assertInFile 'version = "2.0.0";' "${dir}/flake.nix"   # a dependency's own version is left alone
    assertInFile 'version = "1.2.3";' "${dir}/flake.nix"   # as is another package's

    printf '{\n  version = "0.4.0";\n}\n' > "${dir}/flake.nix"
    assertFalse "a flake with no version of the project's package must fail" \
        eval '( _writeReleaseVersion "${dir}/rayvn.pkg" "${dir}/flake.nix" 0.5.0 today ) 2> /dev/null'
}

# Only root inputs that are the owner's GitHub projects are listed, not other owners' or followed inputs

testOwnFlakeInputs() {
    local lockFile; lockFile="${ makeTempDir; }/flake.lock"
    cat > "${lockFile}" <<'LOCK'
{
  "nodes": {
    "nixpkgs": { "original": { "owner": "NixOS", "repo": "nixpkgs", "type": "github" } },
    "rayvn": { "original": { "owner": "phoggy", "repo": "rayvn", "type": "github" } },
    "valt": { "inputs": { "rayvn": ["rayvn"] }, "original": { "owner": "Phoggy", "repo": "valt", "type": "github" } },
    "local": { "original": { "path": "/tmp/x", "type": "path" } },
    "root": { "inputs": { "nixpkgs": "nixpkgs", "rayvn": "rayvn", "valt": "valt", "local": "local", "other": ["valt", "rayvn"] } }
  },
  "root": "root",
  "version": 7
}
LOCK
    assertEqual $'rayvn rayvn\nvalt valt' "${ _ownFlakeInputs phoggy "${lockFile}"; }"
}

# The reason the Linux test gives for failing (its first "Failed: " line) is shown, and nothing when it gives none

testLinuxTestFailure() {
    local dir; dir="${ makeTempDir; }"
    printf 'Preparing rayvn dependencies...\nunexpected EOF\nFailed: Docker stopped while the Linux tests ran\n' \
        > "${dir}/with-reason.log"
    printf 'Preparing rayvn dependencies...\nrayvn test core failed\n' > "${dir}/without-reason.log"

    assertEqual 'Docker stopped while the Linux tests ran' "${ _linuxTestFailure "${dir}/with-reason.log"; }"
    assertEqual '' "${ _linuxTestFailure "${dir}/without-reason.log"; }"
    assertEqual '' "${ _linuxTestFailure "${dir}/missing.log"; }" "a missing log gives no reason"
}

# A project with no libraries has no docs to audit, which must not stop its release

testAuditDocsWithoutLibraries() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ ( cd "${dir}" && _auditDocs demo ) 2>&1; }"
    assertEqual 0 $? "a project without libraries must pass: ${output}"
    assertContains 'No libraries' "${output}"
}

source rayvn.up 'rayvn/test' 'rayvn/release'
main "$@"
