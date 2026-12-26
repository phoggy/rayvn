#!/usr/bin/env bash
# shellcheck disable=SC2155

# Tests for 'rayvn/central', with a stand-in for gh and a local registry repo.

main() {
    init "$@"

    testPublicGitHubUrl
    testRegister
    testRegisterAfterFailedClone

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

testPublicGitHubUrl() {
    local functions; functions="${ gsed -n '/^_setPublicGitHubUrl()/,/^}/p' "${rayvnHome}/lib/central.sh"; }"
    eval "${functions}"
    local origin url
    for origin in https://github.com/alex/fresh.git https://github.com/alex/fresh https://alex:ghp_x@github.com/alex/fresh.git \
                  https://ghp_x@github.com/alex/fresh/ git@github.com:alex/fresh.git ssh://git@github.com/alex/fresh.git \
                  ssh://git@ssh.github.com:443/alex/fresh.git https://GitHub.com/alex/fresh; do
        url="${origin}"
        _setPublicGitHubUrl url || fail "not recognized: ${origin}"
        assertEqual 'https://github.com/alex/fresh' "${url}" "${origin}"
    done
    url='git@github.com:alex/my.site.git'
    _setPublicGitHubUrl url || fail
    assertEqual 'https://github.com/alex/my.site' "${url}"
    for origin in https://gitlab.com/alex/fresh https://alex:x@notgithub.com/alex/fresh /tmp/github.com/alex/fresh \
                  https://example.com/github.com/alex/fresh https://github.com/alex \
                  https://github.com/alex/.git 'https://github.com/alex/fresh?token=ghp_x' 'https://github.com/alex/fresh#ghp_x'; do
        url="${origin}"
        ! _setPublicGitHubUrl url || fail "must not be recognized: ${origin} (${url})"
    done
}

# The issue it creates is public, so it must not have the user, password or token that the origin's URL can have

testRegister() {
    (
        local home fakeBin project; home="${ makeTempDir; }"; fakeBin="${ makeTempDir; }"; project="${ makeTempDir; }"
        export HOME="${home}" XDG_CONFIG_HOME="${home}/.config" GIT_ALLOW_PROTOCOL=file
        git config --global user.name Alex && git config --global user.email alex@example.com || fail

        # The registry, and rayvn's clone of it

        git init -q --initial-branch=main "${home}/registry" || fail
        printf "projectName=taken\nprojectUrl=https://github.com/bob/taken\n" > "${home}/registry/taken"
        git -C "${home}/registry" add . && git -C "${home}/registry" commit -qm first || fail
        mkdir -p "${home}/.config/rayvn/rayvn-central" || fail
        git clone -q "${home}/registry" "${home}/.config/rayvn/rayvn-central/registry" || fail

        cat > "${fakeBin}/gh" <<- EOF
			#!/usr/bin/env bash
			while (( \$# )); do [[ \$1 == --body-file ]] && cat "\$2" > "${home}/body"; shift; done
			echo https://github.com/rayvn-central/registry/issues/1
		EOF
        chmod +x "${fakeBin}/gh"
        PATH="${fakeBin}:${PATH}"

        cd "${project}" && git init -q --initial-branch=main || fail
        git remote add origin 'https://alex:ghp_secret@github.com/alex/fresh.git' || fail
        printf "projectName='fresh'\nprojectDescription='Something new'\n" > rayvn.pkg
        local output; output="${ rayvn register fresh 2>&1; }" || fail "rayvn register failed: ${output}"
        assertInFile 'projectUrl=https://github.com/alex/fresh' "${home}/body"
        ! grep -qE 'ghp_secret|alex:' "${home}/body" || fail "the token was published"

        # An origin elsewhere is refused, without showing the token, as is a name that is taken

        rm "${home}/body"
        git remote set-url origin 'https://alex:ghp_secret@example.com/alex/fresh.git' || fail
        output="${ rayvn register fresh 2>&1; }" && fail "an origin that is not on GitHub must be refused"
        assertContains 'must be on github.com' "${output}"
        [[ ${output} != *ghp_secret* ]] || fail "the token is shown"
        output="${ rayvn register taken 2>&1; }" && fail "a name that is taken must be refused"
        assertContains "is taken, registered to https://github.com/bob/taken" "${output}"
        [[ ! -e ${home}/body ]] || fail "an issue was created"
    ) || fail
}

# The first time, without a network, the clone fails: the next time, with one, it must work

testRegisterAfterFailedClone() {
    (
        local home fakeBin project; home="${ makeTempDir; }"; fakeBin="${ makeTempDir; }"; project="${ makeTempDir; }"
        export HOME="${home}" XDG_CONFIG_HOME="${home}/.config" GIT_ALLOW_PROTOCOL=file
        git config --global user.name Alex && git config --global user.email alex@example.com || fail
        git init -q --initial-branch=main "${home}/registry" || fail
        git -C "${home}/registry" commit -qm first --allow-empty || fail
        printf '#!/usr/bin/env bash\necho https://github.com/rayvn-central/registry/issues/1\n' > "${fakeBin}/gh"
        chmod +x "${fakeBin}/gh"
        PATH="${fakeBin}:${PATH}"
        cd "${project}" && git init -q --initial-branch=main || fail
        git remote add origin https://github.com/alex/fresh.git || fail
        printf "projectName='fresh'\nprojectDescription='Something new'\n" > rayvn.pkg

        local output i
        for i in 1 2; do # https is not allowed here, so nothing is sent
            output="${ rayvn register fresh 2>&1; }" && fail "it must fail without the registry"
            assertContains 'could not clone the registry: check your network connection' "${output}"
        done
        git config --global url."${home}/registry".insteadOf https://github.com/rayvn-central/registry || fail
        output="${ rayvn register fresh 2>&1; }" || fail "it must work once the registry can be cloned: ${output}"
        assertContains 'registry/issues/1' "${output}"
        output="${ rayvn register fresh 2>&1; }" || fail "and again: ${output}"
        [[ ${output} != *Cloning* ]] || fail "it must be cloned only once"
    ) || fail
}

source rayvn.up 'rayvn/core' 'rayvn/test'
main "$@"
