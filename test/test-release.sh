#!/usr/bin/env bash

# Writing the release version, finding the flake inputs to lock to releases, reporting why the Linux test failed, and
# the Homebrew install test; and whole releases of a demo project, to a local repo in place of GitHub, with stand-ins for
# gh, nix and curl.

main() {
    init "$@"

    testWriteReleaseVersion
    testOwnFlakeInputs
    testRenderBrewFormula
    testAuditDocsWithoutLibraries
    testLinuxTestFailure
    testBrewInstallTest
    testVersions
    testRunLintDoesNotFix
    testReleaseIgnoresExcludes

    testRelease
    testReleaseIsRefused
    testReleaseSyncsBranch
    testExistingReleaseIsKept
    testNothingPublishedIfTagIsBad
    testInterruptedRelease
    testChangedDuringChecks
    testPreRelease
    testReleaseNotes
    testSignedTag
    testReleaseBranchInUse
    testReplacedRelease
    testLastPushFails
    testLockNeedsAnswer

    return 0
}

init() {
    # Git may only use local repos, and has only the identity that rayvn test gives it

    export GIT_ALLOW_PROTOCOL=file GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME='alex' GIT_AUTHOR_EMAIL='alex@example.com'
    export GIT_COMMITTER_NAME='alex' GIT_COMMITTER_EMAIL='alex@example.com'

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

testVersions() {
    local version pair new current
    for version in 1.2.3 0.10.0 1.0.0-rc1 1.0.0-rc.1 2026.08.1; do
        _isReleaseVersion "${version}" || fail "must be a version: ${version}"
    done
    for version in v1.2.3 1.2 1.2.3.4 1.2.3+ 1.2.3- 1.2.3-a..b '1.2.3 ' "1.2.3'" ''; do
        _isReleaseVersion "${version}" && fail "must not be a version: ${version}"
    done
    for pair in '0.11.0 0.10.0' '0.10.1 0.10.0' '1.0.0 0.99.99' '1.0.0 1.0.0-rc1' '1.0.0-rc.10 1.0.0-rc.9' '1.0.0-rc.1 1.0.0-rc' \
                '1.0.0-rc.1 1.0.0-beta.2' '1.0.0-rc 1.0.0-1' '2026.08.1 2026.07.1' '1.0.1-rc1 1.0.0'; do
        read -r new current <<< "${pair}"
        _versionGreater "${new}" "${current}" || fail "${new} must be greater than ${current}"
        _versionGreater "${current}" "${new}" && fail "${current} must not be greater than ${new}"
    done
    _versionGreater 1.2.3 1.2.3 && fail "a version is not greater than itself"
    return 0
}

testRunLintDoesNotFix() {
    local lintArgs=''
    runLint() { lintArgs="$*"; return 1; }
    assertFalse "a lint issue must stop the release" eval '( _runLint demo ) 2> /dev/null'
    runLint() { lintArgs="$*"; }
    _runLint demo
    assertEqual demo "${lintArgs}" "lint must not be run in a mode that changes files"
}

# test.excludes skips a test, but not for a release

testReleaseIgnoresExcludes() {
    local dir; dir="${ makeTempDir; }"
    mkdir -p "${dir}/demo/test" "${dir}/demo/bin" "${dir}/home/.config/demo"
    printf "projectName='demo'\n" > "${dir}/demo/rayvn.pkg"
    printf '#!/usr/bin/env bash\nexit 1\n' > "${dir}/demo/test/test-bad.sh"
    echo bad > "${dir}/home/.config/demo/test.excludes"
    local output
    output="${ cd "${dir}/demo" && HOME="${dir}/home" rayvnTest_Release=0 rayvn test 2>&1; }"
    assertEqual 0 $? "an excluded test is skipped: ${output}"
    output="${ cd "${dir}/demo" && HOME="${dir}/home" rayvnTest_Release=1 rayvn test 2>&1; }"
    assertNotEqual 0 $? "but not for a release: ${output}"
}

testRelease() {
    newDemo
    local output head; output="${ releaseDemo 1.3.0; }"
    assertEqual 0 $? "${output}"
    assertEqual 1.3.0+ "${ demoVersion; }"
    head="${ git -C "${demoOrigin}" rev-parse main~1; }" # before the post-release commit
    assertEqual "${head}" "${ git -C "${demoOrigin}" rev-parse v1.3.0; }" "the tag must be at the release commit"
    assertContains "projectVersion='1.3.0'" "${ git -C "${demoOrigin}" show v1.3.0:rayvn.pkg; }"

    # What a user would get is built and hashed before it is published, and the hash is the tarball's

    assertEqual $'tests\nnix build\nnix tag\ncurl\ngh create\nformula\npost-release' "${ demoSteps; }" "${output}"
    git -C "${demoOrigin}" archive --format=tar.gz --prefix=demo/ -o "${demoDir}/expected.tgz" v1.3.0
    assertContains "sha256 \"${ shasum -a 256 "${demoDir}/expected.tgz" | gawk '{ print $1 }'; }\"" "${ cat "${demoDir}/formula"; }"
    assertInFile '--verify-tag' "${demoDir}/calls"
    assertInFile '--notes Improvements and bug fixes for v1.3.0' "${demoDir}/calls"

    # Nix installs from the release branch, which the next release moves

    assertEqual "${head}" "${ git -C "${demoOrigin}" rev-parse release; }" "the release branch must be at the tag"
    commitDemo later
    output="${ releaseDemo 1.4.0; }"
    assertEqual 0 $? "${output}"
    assertEqual "${ git -C "${demoOrigin}" rev-parse v1.4.0; }" "${ git -C "${demoOrigin}" rev-parse release; }"
}

# The notes are those of a file, read before anything is done, which must have some

testReleaseNotes() {
    local output notes; notes="${ makeTempFile; }"
    newDemo; printf '# What is new\n\n- It says "hello".\n' > "${notes}"
    demoDuringTests() { echo 'changed' > "${notes}"; }
    output="${ releaseDemo --notes "${notes}" 1.3.0; }"
    assertEqual 0 $? "${output}"
    assertContains $'--notes # What is new\n\n- It says "hello".' "${ cat "${demoDir}/calls"; }"

    newDemo; printf ' \n\n' > "${notes}"
    output="${ releaseDemo --notes "${notes}" 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'no release notes in' "${output}"
    assertEqual '' "${ demoSteps; }"
}

# With a signing key, the tag is signed, and the release still finds the tag's commit

testSignedTag() {
    local output head
    newDemo
    ssh-keygen -q -t ed25519 -N '' -f "${demoDir}/signing" || fail
    git config gpg.format ssh; git config user.signingKey "${demoDir}/signing.pub"
    echo "alex@example.com ${ cat "${demoDir}/signing.pub"; }" > "${demoDir}/signers"
    output="${ releaseDemo 1.3.0; }"
    assertEqual 0 $? "${output}"
    head="${ git -C "${demoOrigin}" rev-parse main~1; }"
    assertEqual "${head}" "${ git -C "${demoOrigin}" rev-parse 'v1.3.0^{commit}'; }"
    assertEqual "${head}" "${ git -C "${demoOrigin}" rev-parse release; }"
    output="${ git -C "${demoOrigin}" -c gpg.ssh.allowedSignersFile="${demoDir}/signers" tag -v v1.3.0 2>&1; }" ||
        fail "the tag must be signed: ${output}"
}

# A branch named release with commits of its own is not overwritten. Once it is out of the way, the rest is done

testReleaseBranchInUse() {
    local output other
    newDemo; git switch -q -c release; commitDemo other; git push -q origin release
    other="${ git rev-parse release; }"
    git switch -q main; commitDemo mine
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'branch release of alex/demo could not be moved' "${output}"
    assertEqual "${other}" "${ git -C "${demoOrigin}" rev-parse release; }"

    git push -q origin --delete release
    output="${ releaseDemo 1.3.0; }"
    assertEqual 0 $? "${output}"
    assertEqual "${ git -C "${demoOrigin}" rev-parse v1.3.0; }" "${ git -C "${demoOrigin}" rev-parse release; }"
    assertFile "${demoDir}/formula"
}

# Each of these must stop the release before the tests, and change nothing on the remote

testReleaseIsRefused() {
    local output

    newDemo; git switch -q -c fix-1; git push -q origin fix-1
    refusedDemo 'releases are made from branch main, not fix-1'

    newDemo; git checkout -q --detach
    refusedDemo 'releases are made from branch main'

    newDemo; echo change >> rayvn.pkg
    refusedDemo 'Uncommitted changes'

    newDemo; _rayvnProjects[demo::project]="${demoDir}/other"; mkdir "${demoDir}/other"
    refusedDemo 'the demo that would be checked is'

    newDemo; output="${ releaseDemo v1.3.0; }"
    assertNotEqual 0 $?
    assertContains 'not a version: v1.3.0' "${output}"

    newDemo; echo 'HTTP 502' > "${demoDir}/gh-view-error"
    refusedDemo 'could not find out if release v1.3.0 of alex/demo exists'

    # The version is checked against what is pulled

    newDemo
    git clone -q "file://${demoOrigin}" "${demoDir}/clone" || fail
    ( cd "${demoDir}/clone" && gsed -i 's/1\.2\.0+/1.4.0+/' rayvn.pkg && git commit -q -a -m newer && git push -q origin main ) || fail
    refusedDemo 'must be greater than the current version 1.4.0'

    # Diverged, and a push that the remote refuses

    newDemo; otherCommit; commitDemo mine
    refusedDemo 'have diverged'

    newDemo; commitDemo mine
    printf '#!/bin/sh\nexit 1\n' > "${demoOrigin}/hooks/pre-receive"; chmod +x "${demoOrigin}/hooks/pre-receive"
    refusedDemo 'could not push main'
}

testReleaseSyncsBranch() {
    local output
    newDemo; commitDemo mine
    output="${ releaseDemo 1.3.0; }"
    assertEqual 0 $? "${output}"
    git -C "${demoOrigin}" show v1.3.0:mine > /dev/null || fail "commits not yet pushed must be in the release"

    newDemo; otherCommit
    output="${ releaseDemo 1.3.0; }"
    assertEqual 0 $? "${output}"
    git -C "${demoOrigin}" show v1.3.0:other > /dev/null || fail "commits not yet pulled must be in the release"
}

# A release of the version from another commit stops the release, with --yes and when it is not to be deleted

testExistingReleaseIsKept() {
    local output tag answer
    for answer in yes no; do
        newDemo; git tag v1.3.0; git push -q origin v1.3.0; touch "${demoDir}/releases/v1.3.0"
        tag="${ git rev-parse v1.3.0; }"
        commitDemo later; git push -q origin main
        if [[ ${answer} == yes ]]; then
            refusedDemo 'Release v1.3.0 already exists'
        else
            confirm() { local -n choiceRef=$4; [[ $1 == *Delete* ]] && choiceRef=0 || choiceRef=${ [[ $2 == yes ]] && echo 0 || echo 1; }; }
            output="${ releaseDemo --ask 1.3.0; }"
            assertNotEqual 0 $? "no must stop the release: ${output}"
            assertContains 'nothing was released' "${output}"
            assertEqual '' "${ demoSteps; }"
        fi
        assertEqual "${tag}" "${ git -C "${demoOrigin}" rev-parse v1.3.0; }" "its tag must not be moved"
        assertFile "${demoDir}/releases/v1.3.0"
    done

    # Nor may the tag be moved if a release appears while the checks run

    newDemo; git tag v1.3.0; git push -q origin v1.3.0
    tag="${ git rev-parse v1.3.0; }"
    commitDemo later; git push -q origin main
    demoDuringTests() { touch "${demoDir}/releases/v1.3.0"; }
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'its tag must not be moved' "${output}"
    assertEqual "${tag}" "${ git -C "${demoOrigin}" rev-parse v1.3.0; }"
}

# If the tag does not build, or its tarball cannot be had, nothing is published

testNothingPublishedIfTagIsBad() {
    local output bad
    for bad in nix-tag-fails curl-fails curl-error-page curl-other-commit; do
        newDemo; touch "${demoDir}/${bad}"
        output="${ releaseDemo 1.3.0; }"
        assertNotEqual 0 $? "${bad}: ${output}"
        [[ ! -e ${demoDir}/releases/v1.3.0 ]] || fail "${bad}: must not be published: ${output}"
        [[ ! -e ${demoDir}/formula ]] || fail "${bad}: must not update the formula: ${output}"

        # Once that is fixed, with a new commit, the release can be run again: its tag has no release, so is moved

        rm "${demoDir}/${bad}"; commitDemo fixed
        output="${ releaseDemo 1.3.0; }"
        assertEqual 0 $? "${bad}, fixed: ${output}"
        git -C "${demoOrigin}" show v1.3.0:fixed > /dev/null || fail "${bad}: the tag must be moved"
    done
}

# A release that stopped after it was published goes on from there

testInterruptedRelease() {
    local output tag
    newDemo; echo 'HTTP 502' > "${demoDir}/gh-formula-error"
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'could not read the formula in tap' "${output}"
    assertFile "${demoDir}/releases/v1.3.0"
    tag="${ git -C "${demoOrigin}" rev-parse v1.3.0; }"

    rm "${demoDir}/gh-formula-error"; : > "${demoDir}/calls"
    local notes; notes="${ makeTempFile; }"; echo 'Forgotten the first time' > "${notes}"
    output="${ releaseDemo --notes "${notes}" 1.3.0; }"
    assertEqual 0 $? "${output}"
    assertInFile 'release edit v1.3.0 --notes Forgotten the first time' "${demoDir}/calls"
    assertEqual $'curl\nformula\npost-release' "${ demoSteps; }" "only what is left must be done: ${output}"
    assertEqual "${tag}" "${ git -C "${demoOrigin}" rev-parse v1.3.0; }"
    assertEqual 1.3.0+ "${ demoVersion; }"
}

# What is released must be what was checked

testChangedDuringChecks() {
    local output
    newDemo; demoDuringTests() { echo '# changed' >> rayvn.pkg; }
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'files changed while they were checked' "${output}"

    newDemo; demoDuringTests() { commitDemo later; }
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'run the release again' "${output}"
    assertEqual '' "${ git -C "${demoOrigin}" tag; }"
}

# A pre-release is marked as one, and leaves the Homebrew formula alone

testPreRelease() {
    local output
    newDemo; output="${ releaseDemo 1.3.0-rc.1; }"
    assertEqual 0 $? "${output}"
    assertContains '--prerelease' "${ grep 'release create' "${demoDir}/calls"; }"
    [[ ! -e ${demoDir}/formula ]] || fail "a pre-release must not be published to Homebrew: ${output}"
    assertEqual 1.3.0-rc.1+ "${ demoVersion; }"
    assertEqual '' "${ git -C "${demoOrigin}" branch --list release; }" "Nix must not install a pre-release"

    # Nor is it published to Homebrew when continued after it was published

    git reset -q --hard v1.3.0-rc.1; git push -q --force origin main
    output="${ releaseDemo 1.3.0-rc.1; }"
    assertEqual 0 $? "${output}"
    assertContains 'was already made from this commit' "${output}"
    [[ ! -e ${demoDir}/formula ]] || fail "a continued pre-release must not be published to Homebrew: ${output}"
    assertEqual 1.3.0-rc.1+ "${ demoVersion; }"

    output="${ releaseDemo 1.3.0; }"
    assertEqual 0 $? "${output}"
    grep 'release create v1.3.0 ' "${demoDir}/calls" | grep -q -e --prerelease && fail "a release is not a pre-release"
    assertFile "${demoDir}/formula"
}

# A release that the user agrees to delete is only deleted once the checks have passed

testReplacedRelease() {
    local output tag
    newDemo; git tag v1.3.0; git push -q origin v1.3.0; touch "${demoDir}/releases/v1.3.0"
    tag="${ git rev-parse v1.3.0; }"
    commitDemo later; git push -q origin main
    confirm() { local -n choiceRef=$4; [[ $1 == *Delete* ]] && choiceRef=1 || choiceRef=0; }

    demoDuringTests() { fail 'Tests failed'; }
    output="${ releaseDemo --ask 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertFile "${demoDir}/releases/v1.3.0"
    assertEqual "${tag}" "${ git -C "${demoOrigin}" rev-parse v1.3.0; }"

    demoDuringTests() { :; }
    output="${ releaseDemo --ask 1.3.0; }"
    assertEqual 0 $? "${output}"
    assertInFile 'gh release delete v1.3.0' "${demoDir}/calls"
    git -C "${demoOrigin}" show v1.3.0:later > /dev/null || fail "the new release must be from the new commit"
}

# If only the last push fails, the message and a rerun say that it is all that is left

testLastPushFails() {
    local output
    newDemo
    printf '%s\n' '#!/bin/sh' 'while read -r old new ref; do' \
        '    git show "${new}:rayvn.pkg" | grep -q "1.3.0+" && exit 1' 'done' 'exit 0' > "${demoOrigin}/hooks/pre-receive"
    chmod +x "${demoOrigin}/hooks/pre-receive"
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'only git push is left to do' "${output}"
    output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'version 1.3.0 was already released' "${output}"
}

# An input is only left as locked if it has no release, not if GitHub could not say

testLockNeedsAnswer() {
    local output
    newDemo
    printf '%s' '{"nodes":{"dep":{"original":{"owner":"alex","repo":"dep","type":"github"}},"root":{"inputs":{"dep":"dep"}}}}' > flake.lock
    git add flake.lock; git commit -q -m lock
    output="${ ( _lockOwnInputsToReleases alex/demo ) 2>&1; }"
    assertEqual 0 $? "${output}"
    assertContains 'dep: no release, left as locked' "${output}"
    echo 'HTTP 502' > "${demoDir}/gh-view-error"
    output="${ ( _lockOwnInputsToReleases alex/demo ) 2>&1; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'could not find out if release' "${output}"
}

# Makes a demo project at version 1.2.0+, with a local repo as its origin, whose URL is that of a GitHub repo, and changes
# to its directory. Sets demoDir and demoOrigin.

newDemo() {
    declare -g demoDir demoOrigin
    demoDir="${ makeTempDir; }"
    demoOrigin="${demoDir}/origin.git"
    mkdir -p "${demoDir}/demo/formula" "${demoDir}/releases"
    : > "${demoDir}/calls"
    cd "${demoDir}/demo" || fail
    printf "projectName='demo'\nprojectDescription='A demo'\nprojectVersion='1.2.0+'\nprojectReleaseDate=''\n" > rayvn.pkg
    printf '{\n  pname = "demo";\n  version = "1.2.0";\n}\n' > flake.nix
    printf '%s\n' 'url "{URL}"' 'sha256 "{SHA256}"' '{DEPENDS_ON}' > formula/demo.rb
    git init -q -b main . && git add . && git commit -q -m 'First' || fail
    git init -q --bare -b main "${demoOrigin}" || fail
    git remote add origin https://github.com/alex/demo.git
    git config "url.file://${demoOrigin}.insteadOf" https://github.com/alex/demo.git
    git push -q -u origin main || fail
    _rayvnProjects[demo::project]="${PWD}"
    demoDuringTests() { :; }
    declare -ga ghRuns=('completed success')
}

# Runs a release of the demo project, with --yes unless --ask, and with --notes FILE if given. Its checks, which have
# their own tests, do nothing.

releaseDemo() {
    local -a yes=(--yes)
    [[ $1 == --ask ]] && { yes=(); shift; }
    [[ $1 == --notes ]] && { yes+=(--notes "$2"); shift 2; }
    (
        _runTests() { demoCall tests; demoDuringTests; }
        _runLint() { :; }
        _checkNamespaces() { :; }
        _auditDocs() { :; }
        _updateFlakeDeps() { :; }
        getBrewDependencies() { echo '  depends_on "age"'; }
        release "${yes[@]}" demo "$1"
    ) 2>&1 | { local text; text="${ cat; }"; stripAnsi "${text}"; }
    return ${PIPESTATUS[0]}
}

# Checks that a release of the demo project fails with a message, before its tests, and changes nothing on the remote

refusedDemo() {
    local before; before="${ git -C "${demoOrigin}" show-ref; }"
    local output; output="${ releaseDemo 1.3.0; }"
    assertNotEqual 0 $? "must be refused ($1): ${output}"
    assertContains "$1" "${output}"
    assertEqual '' "${ demoSteps; }" "must stop before the tests: ${output}"
    assertEqual "${before}" "${ git -C "${demoOrigin}" show-ref; }" "the remote must not change: ${output}"
}

commitDemo() { echo "$1" > "$1"; git add "$1"; git commit -q -m "$1"; }

# Pushes a commit to the demo project's origin from another clone

otherCommit() {
    git clone -q "file://${demoOrigin}" "${demoDir}/clone" && ( cd "${demoDir}/clone" && commitDemo other && git push -q origin main ) || fail
}

demoVersion() { git -C "${demoOrigin}" show main:rayvn.pkg | gawk -F"'" '/^projectVersion=/ { print $2 }'; }
demoCall() { echo "$*" >> "${demoDir}/calls"; }

# Outputs the steps taken so far, one per line

demoSteps() {
    gawk '/^tests/ { print "tests" }
          /^nix build --no-link$/ { print "nix build" }
          /^nix build github:/ { print "nix tag" }
          /^curl / { print "curl" }
          /^gh .*release create/ { print "gh create" }
          /^gh api .*PUT/ { print "formula" }' "${demoDir}/calls"
    [[ ${ demoVersion; } != 1.3.0+ ]] || echo 'post-release'
}

# Stand-ins for the commands that would use the network

nix() {
    demoCall "nix $*"
    [[ $2 == github:* && -e ${demoDir}/nix-tag-fails ]] && return 1
    return 0
}

curl() {
    demoCall "curl $*"
    local file='' tag="${*: -1}"
    tag="${tag##*/}"; tag="${tag%.tar.gz}"
    while (( $# )); do [[ $1 == --output ]] && file="$2"; shift; done
    [[ -e ${demoDir}/curl-fails ]] && return 22
    [[ -e ${demoDir}/curl-error-page ]] && { echo '<html>' > "${file}"; return 0; }
    [[ -e ${demoDir}/curl-other-commit ]] && tag="${tag}~1"
    git -C "${demoOrigin}" archive --format=tar.gz --prefix=demo/ -o "${file}" "${tag}^{commit}"
}

# gh's answers about a run are those in ghRuns, in turn (the last one repeats)

gh() {
    [[ -n ${demoDir:-} ]] && demoCall "gh $*"
    [[ $1 == --repo ]] && shift 2
    case "$1 $2" in
        'workflow run') echo 'https://github.com/alex/rayvn/actions/runs/123' ;;
        'run view')
            echo "${ghRuns[0]}"
            (( ${#ghRuns[@]} > 1 )) && ghRuns=("${ghRuns[@]:1}")
            ;;
        'release view')
            [[ -e ${demoDir}/gh-view-error ]] && { cat "${demoDir}/gh-view-error" >&2; return 1; }
            [[ -e ${demoDir}/releases/$3 ]] || { echo 'release not found' >&2; return 1; }
            ;;
        'release create') touch "${demoDir}/releases/$3" ;;
        'release edit') : ;;
        'release delete') rm "${demoDir}/releases/$3"; git -C "${demoOrigin}" tag -d "$3" > /dev/null ;;
        'api repos/'*/contents/*)
            [[ -e ${demoDir}/gh-formula-error ]] && { cat "${demoDir}/gh-formula-error" >&2; return 1; }
            [[ $* == *PUT* ]] || { echo 'gh: Not Found (HTTP 404)' >&2; return 1; }
            local arg
            for arg in "$@"; do [[ ${arg} == content=* ]] && base64 -d <<< "${arg#content=}" > "${demoDir}/formula"; done
            ;;
        'api '*) echo "${ghRan}" ;;
        *) fail "unexpected: gh $*" ;;
    esac
    return 0
}

sleep() { :; }

rayvnTest_ModifiableFunctions=1 # the demo releases replace the checks
source rayvn.up 'rayvn/test' 'rayvn/release'
main "$@"
