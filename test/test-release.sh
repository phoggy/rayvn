#!/usr/bin/env bash

# Writing the release version, finding the flake inputs to lock to releases, reporting why the Linux test failed, and
# the Homebrew install test.

main() {
    init "$@"

    testWriteReleaseVersion
    testOwnFlakeInputs
    testRenderBrewFormula
    testAuditDocsWithoutLibraries
    testLinuxTestFailure
    testBrewInstallTest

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

# Every marker in the formula template is replaced, keeping an & or a backslash in the description

testRenderBrewFormula() {
    local dir; dir="${ makeTempDir; }"
    printf '%s\n' 'class ${projectNameClass} < Formula' '  desc "${projectDescription}"' '  url "{URL}"' \
        '  sha256 "{SHA256}"' '{DEPENDS_ON}' '  # ${projectName}' > "${dir}/demo.rb"
    local projectDescription='Encrypt & sign C:\files' formula
    _renderBrewFormula "${dir}/demo.rb" demo 'https://example.com/v1.tar.gz?a=1&b=2' abc123 '  depends_on "age"' formula
    assertEqual $'class Demo < Formula\n  desc "Encrypt & sign C:\\files"\n  url "https://example.com/v1.tar.gz?a=1&b=2"\n  sha256 "abc123"\n  depends_on "age"\n  # demo' \
        "${formula}"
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

# The Homebrew install test's run is found, and a failed install fails, but not one that GitHub had no runner for

testBrewInstallTest() {
    local runId output
    declare -ga ghRuns=()
    declare -g ghRan=0
    _startBrewInstallTest alex/demo runId > /dev/null
    assertEqual 123 "${runId}" "the run's id is found"

    declare -ga ghRuns=('' 'queued ' 'completed success')
    output="${ ( _checkBrewInstallTest alex/demo 1.2.3 123 ) 2>&1; }"
    assertEqual 0 $? "a pass must succeed: ${output}"
    assertContains 'install test passed' "${output}"

    declare -ga ghRuns=('completed failure')
    output="${ ( _checkBrewInstallTest alex/demo 1.2.3 123 ) 2>&1; }"
    assertEqual 0 $? "no runner must not fail the release: ${output}"
    assertContains 'gh run rerun 123 --repo alex/rayvn --failed' "${output}"

    declare -g ghRan=1
    output="${ ( _checkBrewInstallTest alex/demo 1.2.3 123 ) 2>&1; }"
    assertNotEqual 0 $? "a failed install must fail"
    assertContains 'v1.2.3 is released, but the Homebrew install test did not pass' "${output}"

    declare -g ghRan='' # the jobs could not be read
    assertFalse "an unexplained failure must fail" eval '( _checkBrewInstallTest alex/demo 1.2.3 123 ) &> /dev/null'
}

# Stand-ins for gh, whose answers about a run are those in ghRuns, in turn (the last one repeats), and for sleep

gh() {
    case "$1 $2" in
        'workflow run') echo 'https://github.com/alex/rayvn/actions/runs/123' ;;
        'run view')
            echo "${ghRuns[0]}"
            (( ${#ghRuns[@]} > 1 )) && ghRuns=("${ghRuns[@]:1}")
            ;;
        'api '*) echo "${ghRan}" ;;
        *) fail "unexpected: gh $*" ;;
    esac
    return 0
}

sleep() { :; }

source rayvn.up 'rayvn/test' 'rayvn/release'
main "$@"
