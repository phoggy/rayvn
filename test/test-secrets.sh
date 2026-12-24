#!/usr/bin/env bash

main() {
    init "$@"

    testStoreAndRetrieve
    testSecretExists
    testDeleteSecret
    testRetrieveNonexistent
    testOverwriteSecret
    testEmptySecret
    testAnySecretComesBackUnchanged
    testSecretStoredBefore
    testSecretIsNotAnArgument
    testTooLongSecretFails
    testUnreadableKeychainFails
    testUnreadableKeyringFails

    return 0
}

init() {

    # Process args

    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Use a unique test service name to avoid conflicts
    declare -gx testService="rayvn_test_secrets_${ date +%s; }"
    declare -gx testAccount="test_account"

    # On macOS, use a keychain of our own rather than the user's login keychain (see lib/secrets.sh)

    if [[ ${OSTYPE} == darwin* ]]; then
        declare -gx rayvnTest_Keychain; rayvnTest_Keychain="${ makeTempDir; }/test.keychain-db"
        security create-keychain -p '' "${rayvnTest_Keychain}" || fail "could not create a test keychain"
        addExitHandler removeTestKeychain
        security unlock-keychain -p '' "${rayvnTest_Keychain}" || fail "could not unlock the test keychain"
    fi

    # Clean up any existing test secrets
    secretDelete "${testService}" "${testAccount}" 2> /dev/null || true
}

# Deletes the test keychain, which also removes it from the keychain search list (an exit handler).

removeTestKeychain() {
    security delete-keychain "${rayvnTest_Keychain}" 2> /dev/null
    return 0
}

testStoreAndRetrieve() {
    local testSecret="myTestSecret123"

    # Store the secret
    secretStore "${testService}" "${testAccount}" "${testSecret}"

    # Retrieve and verify
    local retrieved
    retrieved=${ secretRetrieve "${testService}" "${testAccount}"; }
    assertEqual "${retrieved}" "${testSecret}" "Retrieved secret should match stored secret"

    # Clean up
    secretDelete "${testService}" "${testAccount}"
}

testSecretExists() {
    local testSecret="existsTest"

    # Secret should not exist initially
    if secretExists "${testService}" "${testAccount}"; then
        fail "Secret should not exist before storing"
    fi

    # Store the secret
    secretStore "${testService}" "${testAccount}" "${testSecret}"

    # Now it should exist
    if ! secretExists "${testService}" "${testAccount}"; then
        fail "Secret should exist after storing"
    fi

    # Clean up
    secretDelete "${testService}" "${testAccount}"

    # Should not exist after deletion
    if secretExists "${testService}" "${testAccount}"; then
        fail "Secret should not exist after deletion"
    fi
}

testDeleteSecret() {
    local testSecret="deleteTest"

    # Store a secret
    secretStore "${testService}" "${testAccount}" "${testSecret}"

    # Verify it exists
    if ! secretExists "${testService}" "${testAccount}"; then
        fail "Secret should exist before deletion"
    fi

    # Delete it
    secretDelete "${testService}" "${testAccount}"

    # Verify it's gone
    local retrieved
    retrieved=${ secretRetrieve "${testService}" "${testAccount}"; }
    assertEqual "${retrieved}" "" "Retrieved secret should be empty after deletion"
}

testRetrieveNonexistent() {
    local nonexistentService="rayvn_test_nonexistent"
    local nonexistentAccount="nonexistent_account"

    # Retrieve non-existent secret should return empty string
    local retrieved
    retrieved=${ secretRetrieve "${nonexistentService}" "${nonexistentAccount}"; }
    assertEqual "${retrieved}" "" "Non-existent secret should return empty string"
}

testOverwriteSecret() {
    local testSecret1="firstSecret"
    local testSecret2="secondSecret"

    # Store first secret
    secretStore "${testService}" "${testAccount}" "${testSecret1}"

    # Verify first secret
    local retrieved
    retrieved=${ secretRetrieve "${testService}" "${testAccount}"; }
    assertEqual "${retrieved}" "${testSecret1}" "First secret should be stored"

    # Overwrite with second secret
    secretStore "${testService}" "${testAccount}" "${testSecret2}"

    # Verify second secret
    retrieved=${ secretRetrieve "${testService}" "${testAccount}"; }
    assertEqual "${retrieved}" "${testSecret2}" "Second secret should overwrite first"

    # Clean up
    secretDelete "${testService}" "${testAccount}"
}

testEmptySecret() {
    local emptySecret=""

    # Store empty secret
    secretStore "${testService}" "${testAccount}" "${emptySecret}"

    # Retrieve and verify it's empty
    local retrieved
    retrieved=${ secretRetrieve "${testService}" "${testAccount}"; }
    assertEqual "${retrieved}" "${emptySecret}" "Empty secret should be retrievable"

    # Clean up
    secretDelete "${testService}" "${testAccount}"
}

testAnySecretComesBackUnchanged() {
    local secret retrieved account
    for secret in 'contraseña-señal' $'line one\nline two' ' spaces ' '-n' '0x41 "A"' '616263' 'a "b" \c \" $HOME `id` '"'f'" \
        'end' $'tab\there' '{"access_token":"ya29.a0-_","expires":1}' "${ printf 'x%.0s' {1..3000}; }"; do
        for account in "${testAccount}" 'an "odd" \ one'; do
            secretStore "${testService}" "${account}" "${secret}"
            retrieved="${ secretRetrieve "${testService}" "${account}"; }" || fail "not found: ${secret}"
            assertEqual "${secret}" "${retrieved}"
            secretDelete "${testService}" "${account}"
        done
    done
}

# Secrets stored by earlier versions, with 'security ... -w SECRET', must stay readable, and be replaced

testSecretStoredBefore() {
    (( onMacOS )) || return 0
    local secret='{"access_token":"a\\b","n":1}'
    security add-generic-password -a "${testAccount}" -s "${testService}" -w "${secret}" -U "${rayvnTest_Keychain}" || fail
    assertEqual "${secret}" "${ secretRetrieve "${testService}" "${testAccount}"; }"
    secretStore "${testService}" "${testAccount}" 'new'
    assertEqual 'new' "${ secretRetrieve "${testService}" "${testAccount}"; }"
    secretDelete "${testService}" "${testAccount}"
}

testSecretIsNotAnArgument() {
    local log; log="${ makeTempFile; }"
    (
        security() { echo "security $*" >> "${log}"; command security "$@"; }
        secret-tool() { echo "secret-tool $*" >> "${log}"; command secret-tool "$@"; }
        secretStore "${testService}" "${testAccount}" 'do-not-show'
    ) || fail
    assertEqual 'do-not-show' "${ secretRetrieve "${testService}" "${testAccount}"; }"
    [[ -s ${log} ]] || fail "no command was recorded"
    ! grep -q 'do-not-show' "${log}" || fail "the secret is an argument: ${ cat "${log}"; }"
    secretDelete "${testService}" "${testAccount}"
}

# 'security -i' would cut the command short, losing the keychain's name, so it must not be run

testTooLongSecretFails() {
    (( onMacOS )) || return 0
    local log output; log="${ makeTempFile; }"
    output="${ (
        security() { echo "$*" >> "${log}"; }
        secretStore "${testService}" "${testAccount}" "${ printf 'x%.0s' {1..5000}; }"
    ) 2>&1; }" && fail "a secret that is too long must fail"
    assertContains "too long" "${output}"
    [[ ! -s ${log} ]] || fail "security must not be run"
}

testUnreadableKeychainFails() {
    (( onMacOS )) || return 0
    local output
    output="${ ( rayvnTest_Keychain="${rayvnTest_Keychain}.none"; secretRetrieve "${testService}" x ) 2>&1; }"
    assertContains "could not read the macOS keychain" "${output}" "a missing keychain is not a missing secret"

    output="${ ( rayvnTest_Keychain="${rayvnTest_Keychain}.none"; secretExists "${testService}" x ) 2>&1; }"
    assertContains "could not read the macOS keychain" "${output}"

    output="${ (
        security() { echo "security: User interaction is not allowed." >&2; return 36; } # e.g. locked, over ssh
        secretRetrieve "${testService}" x
    ) 2>&1; }"
    assertEqual 2 $? "it must be told from a missing secret"
    assertContains "User interaction is not allowed" "${output}"

    output="${ ( rayvnTest_Keychain="${rayvnTest_Keychain}.none"; secretStore "${testService}" x y ) 2>&1; }" &&
        fail "storing in a missing keychain must fail"
    assertContains "could not read the macOS keychain" "${output}"

    secretRetrieve "${testService}" x > /dev/null; assertEqual 1 $? "a missing secret must return 1"
}

testUnreadableKeyringFails() {
    local output
    output="${ (
        secret-tool() { echo "secret-tool: Cannot autolaunch D-Bus" >&2; return 1; }
        _secretRetrieveLinux "${testService}" x
    ) 2>&1; }"
    assertEqual 2 $? "it must be told from a missing secret"
    assertContains "could not read the Linux keyring" "${output}"
    assertContains "Cannot autolaunch" "${output}"
    (
        secret-tool() { return 1; }
        makeTempFile() { fail "no temp file"; }
        captureSecret output _secretRetrieveLinux "${testService}" x; exit $?
    ) 2> /dev/null
    assertEqual 2 $? "without a temp file, the keyring cannot be read"
    ( secret-tool() { return 1; }; _secretRetrieveLinux "${testService}" x > /dev/null )
    assertEqual 1 $? "a missing secret must return 1"
}

rayvnTest_ModifiableFunctions=1 # to replace makeTempFile
source rayvn.up 'rayvn/secrets' 'rayvn/test'
main "$@"
