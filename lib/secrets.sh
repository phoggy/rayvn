#!/usr/bin/env bash

# Secure credential storage library using system keychains.
# Use via: require 'rayvn/secrets'

# ◇ Store a secret in the system keychain (macOS Keychain or Linux secret-tool), replacing any there. It is never in the
#   arguments of a process, which other users can see. Fails if it cannot be stored: on macOS, that includes a secret of
#   more than about 4000 characters, or half that if it has any that are not printable ASCII.
#
# · ARGS
#
#   service (string)  Service name identifying the credential group.
#   account (string)  Account name (key) within the service.
#   secret (string)   Secret value to store.

secretStore() {
    local service="$1"
    local account="$2"
    local secret="$3"

    if (( onMacOS )); then
        _secretStoreMacOS "${service}" "${account}" "${secret}"
    elif (( onLinux )); then
        _secretStoreLinux "${service}" "${account}" "${secret}"
    else
        fail "Unsupported platform for secret storage"
    fi
}

# ◇ Retrieve a secret from the system keychain for the given service and account. Use captureSecret to
#   get it in a variable.
#
# · ARGS
#
#   service (string)  Service name identifying the credential group.
#   account (string)  The account name (key) within the service.
#
# · RETURNS
#
#   0  the secret was output
#   1  there is no such secret
#   2  the keychain cannot be read, after a message that says why

secretRetrieve() {
    local service="$1"
    local account="$2"

    if (( onMacOS )); then
        _secretRetrieveMacOS "${service}" "${account}"
    elif (( onLinux )); then
        _secretRetrieveLinux "${service}" "${account}"
    else
        error "Unsupported platform for secret retrieval"
        return 2
    fi
}

# ◇ Delete a secret from the system keychain.
#
# · ARGS
#
#   service (string)  Service name identifying the credential group.
#   account (string)  Account name (key) within the service.

secretDelete() {
    local service="$1"
    local account="$2"

    if (( onMacOS )); then
        _secretDeleteMacOS "${service}" "${account}"
    elif (( onLinux )); then
        _secretDeleteLinux "${service}" "${account}"
    else
        fail "Unsupported platform for secret deletion"
    fi
}

# ◇ Return 0 if a secret that is not empty exists in the system keychain for the given service and account. Fails if the
#   keychain cannot be read.
#
# · ARGS
#
#   service (string)  Service name used to identify the credential group.
#   account (string)  Account name (key) within the service.

secretExists() {
    local service="$1"
    local account="$2"

    local secret
    captureSecret secret secretRetrieve "${service}" "${account}"
    (( $? != 2 )) || fail
    [[ -n "${secret}" ]]
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/secrets' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_secrets() {
    declare -gri _maxSecurityCommand=4095 # the longest line that macOS's 'security -i' reads whole
}

# macOS keychain operations using security command. A test sets rayvnTest_Keychain to the path of a keychain of its own,
# so that the user's login keychain is never used (nor looked for, under a test's temp HOME).

_secretStoreMacOS() {
    local service="$1"
    local account="$2"
    local secret="$3"

    # The command is given to 'security -i' on standard input, so that the secret is not in any process's arguments. It
    # splits a line as a shell does, except that only \ and " are special within double quotes.
    local data='-w' value="${secret}"
    if [[ ${secret} == *[![:ascii:]]* || ${secret} == *[[:cntrl:]]* ]]; then
        data='-X' # in hex
        captureSecret value _textToHex "${secret}" || fail
    fi
    _assertKeychainReadable || fail # with none, security would wait on a dialog
    local command='add-generic-password -U' arg
    for arg in -a "${account}" -s "${service}" "${data}" "${value}" ${rayvnTest_Keychain:+"${rayvnTest_Keychain}"}; do
        [[ ${arg} != *$'\n'* ]] || fail "a keychain service or account name cannot contain a line break"
        arg="${arg//\\/\\\\}"
        command+=" \"${arg//\"/\\\"}\""
    done

    # It would cut a longer line short, and run what is left of it
    local length; length="${ printf '%s' "${command}" | wc -c; }" # in bytes
    (( length < _maxSecurityCommand )) || fail "the secret is too long to store in the macOS keychain"
    printf '%s\n' "${command}" | security -i > /dev/null 2>&1 || fail "Failed to store secret in macOS keychain"
}

_secretRetrieveMacOS() {
    local service="$1"
    local account="$2"

    # With -g, unlike -w, a secret output in hex can be told from one that looks like hex: the output (on stderr) is
    # password: "TEXT", or password: 0xHEX "ESCAPED TEXT" if not all of it is printable ASCII, or nothing after the colon
    local output status
    captureSecret output _findKeychainItem "${service}" "${account}"
    status=$?
    if (( status == 44 )); then
        _assertKeychainReadable || return 2 # since the status is the same if it is not
        return 1
    elif (( status != 0 )); then
        error "could not read the macOS keychain:" literal "${output}"
        return 2
    fi

    local secret=$'\n'"${output}"
    [[ ${secret} == *$'\npassword: '* ]] || { error "could not read a secret in the macOS keychain"; return 2; }
    secret="${secret#*$'\npassword: '}"
    secret="${secret%%$'\n'*}"
    if [[ ${secret} == 0x* ]]; then
        secret="${secret#0x}"
        _hexToText "${secret%% *}" secret
    else
        secret="${secret#\"}"
        secret="${secret%\"}"
    fi
    printf '%s\n' "${secret}"
}

_findKeychainItem() {
    security find-generic-password -g \
        -a "$2" \
        -s "$1" \
        ${rayvnTest_Keychain:+"${rayvnTest_Keychain}"} 2>&1 > /dev/null
}

# Returns 1, after a message, if the keychain that secrets are kept in is missing, or cannot be read

_assertKeychainReadable() {
    local keychain="${rayvnTest_Keychain:-}"
    if [[ -z ${keychain} ]]; then
        keychain="${ security default-keychain 2> /dev/null; }" || { error "there is no default macOS keychain"; return 1; }
        keychain="${keychain#*\"}" # it is indented, and in quotes
        keychain="${keychain%\"*}"
    fi
    [[ -r ${keychain} ]] || { error "could not read the macOS keychain" path "${keychain}"; return 1; }
}

_textToHex() {
    printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n'
}

_hexToText() {
    local hex="$1" escaped='' i
    local -n _httResultRef=$2
    for (( i=0; i < ${#hex}; i+=2 )); do
        escaped+="\\x${hex:${i}:2}"
    done
    printf -v _httResultRef '%b' "${escaped}"
}

_secretDeleteMacOS() {
    local service="$1"
    local account="$2"

    security delete-generic-password \
        -a "${account}" \
        -s "${service}" \
        ${rayvnTest_Keychain:+"${rayvnTest_Keychain}"} > /dev/null 2>&1 || true
}

# Linux secret-tool operations using libsecret

_secretStoreLinux() {
    local service="$1"
    local account="$2"
    local secret="$3"

    # Check if secret-tool is available
    if ! command -v secret-tool > /dev/null 2>&1; then
        fail "secret-tool not found. Install libsecret-tools package"
    fi

    # Store secret (will replace if exists)
    printf '%s' "${secret}" | secret-tool store \
        --label="${service}:${account}" \
        service "${service}" \
        account "${account}" || fail "Failed to store secret in Linux keyring"
}

_secretRetrieveLinux() {
    local service="$1"
    local account="$2"

    # Check if secret-tool is available
    if ! command -v secret-tool > /dev/null 2>&1; then
        error "secret-tool not found. Install libsecret-tools package"
        return 2
    fi

    # Its status is 1 both when there is no such secret and when it cannot look, but only then does it say anything

    local secret status errorFile message
    errorFile="$(makeTempFile)" || return 2 # lint-ok (with ${ } its fail would exit, with status 1)
    captureSecret secret secret-tool lookup \
        service "${service}" \
        account "${account}" 2> "${errorFile}"
    status=$?
    readFile "${errorFile}" message
    rm -f "${errorFile}"
    if (( status != 0 )); then
        [[ -n ${message} ]] || return 1
        error "could not read the Linux keyring:" literal "${message}"
        return 2
    fi
    printf '%s\n' "${secret}"
}

_secretDeleteLinux() {
    local service="$1"
    local account="$2"

    # Check if secret-tool is available
    if ! command -v secret-tool > /dev/null 2>&1; then
        return 0  # Silently succeed if tool not available
    fi

    secret-tool clear \
        service "${service}" \
        account "${account}" \
        2> /dev/null || true
}
