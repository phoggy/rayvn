#!/usr/bin/env bash
# shellcheck disable=SC2155

# Test suite for the rayvn/oauth library
# Tests constants, service key arrays, service map construction, validation, port finding, and HTML output

main() {
    init "$@"

    testServiceKeyConstants
    testServiceKeysArray
    testGoogleProviderUrls
    testAssertValidOAuthServiceValid
    testAssertValidOAuthServiceNullValue
    testProviderNameCaseInsensitive
    testServiceMapStructure
    testGetOAuthServiceGoogle
    testGetOAuthServiceWithEnvCredentials
    testGetOAuthServiceCallersVariableNames
    testFindFreePort
    testFindFreePortCustomRange
    testFindFreePortSkipsPortInUse
    testOAuthSuccessHtml
    testUnsupportedProviderFails
    testChallenge
    testParams
    testCaptureIgnoresOtherRequests
    testCaptureRefused
    testCaptureStopsIfItCannotListen
    testCaptureFromThisComputer
    testSetup
    testFailedSetupStoresNothing
    testRefusedSetupKeepsStoredClient
    testUnreadableKeychainStops
    testAccessTokenIsRefreshed
    testExpiredTokenWithoutRefreshFails
    testBadTokenResponses

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Mock the secrets functions to avoid real keychain interaction
    secretStore() { :; }
    secretRetrieve() { echo ""; }
    secretDelete() { :; }
    secretExists() { return 1; }
}

# --- Service key constants ---

testServiceKeyConstants() {
    assertEqual "${_oAuthProviderKey}" "providerName" "provider key"
    assertEqual "${_oAuthScopeKey}" "scope" "scope key"
    assertEqual "${_oAuthIdKey}" "clientId" "client ID key"
    assertEqual "${_oAuthSecretKey}" "clientSecret" "client secret key"
    assertEqual "${_oAuthUrlKey}" "authUrl" "auth URL key"
    assertEqual "${_oAuthTokenKey}" "tokenUrl" "token URL key"
}

# --- Service keys array ---

testServiceKeysArray() {
    local expectedCount=6
    local actualCount=${#_oAuthServiceKeys[@]}
    assertEqual "${actualCount}" "${expectedCount}" "service keys array should have ${expectedCount} entries"

    # Verify all expected keys are present
    memberOf "providerName" _oAuthServiceKeys || fail "'providerName' not in _oAuthServiceKeys"
    memberOf "scope" _oAuthServiceKeys || fail "'scope' not in _oAuthServiceKeys"
    memberOf "clientId" _oAuthServiceKeys || fail "'clientId' not in _oAuthServiceKeys"
    memberOf "clientSecret" _oAuthServiceKeys || fail "'clientSecret' not in _oAuthServiceKeys"
    memberOf "authUrl" _oAuthServiceKeys || fail "'authUrl' not in _oAuthServiceKeys"
    memberOf "tokenUrl" _oAuthServiceKeys || fail "'tokenUrl' not in _oAuthServiceKeys"
}

# --- Google provider URLs ---

testGoogleProviderUrls() {
    assertEqual "${_googleAuthUrl}" "https://accounts.google.com/o/oauth2/v2/auth" "Google auth URL"
    assertEqual "${_googleTokenUrl}" "https://oauth2.googleapis.com/token" "Google token URL"
}

# --- _assertValidOAuthService ---

testAssertValidOAuthServiceValid() {
    local -A validService=(
        [providerName]="google"
        [scope]="https://www.googleapis.com/auth/gmail.readonly"
        [clientId]="test-client-id"
        [clientSecret]="test-client-secret"
        [authUrl]="https://accounts.google.com/o/oauth2/v2/auth"
        [tokenUrl]="https://oauth2.googleapis.com/token"
    )
    _assertValidOAuthService validService
}

testAssertValidOAuthServiceNullValue() {
    local -A nullService=(
        [providerName]="google"
        [scope]="https://www.googleapis.com/auth/gmail.readonly"
        [clientId]="null"
        [clientSecret]="test-client-secret"
        [authUrl]="https://accounts.google.com/o/oauth2/v2/auth"
        [tokenUrl]="https://oauth2.googleapis.com/token"
    )
    local caught=0
    ( rayvnTest_NonInteractive=1; _assertValidOAuthService nullService ) &> /dev/null 3>&1 || caught=1
    (( caught == 1 )) || fail "validation should fail when a key has value 'null'"
}

# --- Provider validation ---

testProviderNameCaseInsensitive() {
    # getOAuthService lowercases the provider name, so the auth/token URL vars
    # should resolve correctly regardless of input case
    local upperVarName; upperVarName="_${ echo "GOOGLE" | tr '[:upper:]' '[:lower:]'; }AuthUrl"
    assertEqual "${upperVarName}" "_googleAuthUrl" "lowercased provider var name"
    varDefined "${upperVarName}" || fail "lowercased Google auth URL var should be defined"
}

# --- Service map structure ---

testServiceMapStructure() {
    # Manually construct a service map as getOAuthService would and verify its structure
    local -A service=(
        [${_oAuthProviderKey}]="google"
        [${_oAuthScopeKey}]="https://www.googleapis.com/auth/gmail.readonly"
        [${_oAuthIdKey}]="test-id"
        [${_oAuthSecretKey}]="test-secret"
        [${_oAuthUrlKey}]="${_googleAuthUrl}"
        [${_oAuthTokenKey}]="${_googleTokenUrl}"
    )

    # Validate using the library's own validator
    _assertValidOAuthService service

    # Verify values match expected keys
    assertEqual "${service[providerName]}" "google" "provider via key constant"
    assertEqual "${service[authUrl]}" "${_googleAuthUrl}" "auth URL via key constant"
    assertEqual "${service[tokenUrl]}" "${_googleTokenUrl}" "token URL via key constant"

    # Verify all keys are present
    local key
    for key in "${_oAuthServiceKeys[@]}"; do
        [[ -n "${service[${key}]}" ]] || fail "key '${key}' should have a value"
    done
}

# --- getOAuthService ---

testGetOAuthServiceGoogle() {
    local -A myService=()
    getOAuthService "google" myService \
        "https://www.googleapis.com/auth/gmail.readonly" \
        "test-client-id" \
        "test-client-secret"

    assertEqual "${myService[providerName]}" "google" "provider should be 'google'"
    assertEqual "${myService[scope]}" "https://www.googleapis.com/auth/gmail.readonly" "scope"
    assertEqual "${myService[clientId]}" "test-client-id" "client ID"
    assertEqual "${myService[clientSecret]}" "test-client-secret" "client secret"
    assertEqual "${myService[authUrl]}" "${_googleAuthUrl}" "auth URL"
    assertEqual "${myService[tokenUrl]}" "${_googleTokenUrl}" "token URL"

    # Verify the resulting map passes validation
    _assertValidOAuthService myService
}

testGetOAuthServiceCallersVariableNames() {
    local _name
    for _name in service serviceRef clientId providerName scope key resultMapVarName; do
        ( _testGetOAuthServiceVariableName ${_name} ) || exit 1
    done
}

_testGetOAuthServiceVariableName() {
    local -A $1; local -n _mapRef=$1
    getOAuthService google $1 scope id secret
    assertEqual 'id' "${_mapRef[clientId]}" "getOAuthService with a map named $1"
    _assertValidOAuthService $1
}

testGetOAuthServiceWithEnvCredentials() {
    # Test that environment variables are picked up when no explicit credentials given
    local -A myService=()
    GOOGLE_CLIENT_ID="env-client-id" GOOGLE_CLIENT_SECRET="env-client-secret" \
        getOAuthService "google" myService "https://www.googleapis.com/auth/gmail.readonly"

    assertEqual "${myService[clientId]}" "env-client-id" "client ID from env"
    assertEqual "${myService[clientSecret]}" "env-client-secret" "client secret from env"
}

# --- _findFreePort ---

testFindFreePort() {
    local port
    port=${ _findFreePort; }
    [[ -n "${port}" ]] || fail "_findFreePort should return a port"
    (( port >= 8080 && port <= 8180 )) || fail "port ${port} should be in range 8080-8180"
}

testFindFreePortCustomRange() {
    local port
    port=${ _findFreePort 9090 9100; }
    [[ -n "${port}" ]] || fail "_findFreePort should return a port in custom range"
    (( port >= 9090 && port <= 9100 )) || fail "port ${port} should be in range 9090-9100"
}

# --- _oAuthSuccessHtml ---

testOAuthSuccessHtml() {
    local html
    html=${ _oAuthSuccessHtml; }
    [[ -n "${html}" ]] || fail "HTML should not be empty"
    [[ ${html} == *"<!DOCTYPE html>"* ]] || fail "HTML should start with DOCTYPE"
    [[ ${html} == *"Authorization Received"* ]] || fail "HTML should contain 'Authorization Received'"
    [[ ${html} == *"close this window"* ]] || fail "HTML should instruct user to close window"
    [[ ${html} == *"</html>"* ]] || fail "HTML should contain closing html tag"
}

testFindFreePortSkipsPortInUse() {
    command -v nc > /dev/null || { echo "skipped: no nc"; return 0; }
    local first port listener i
    first="${ _findFreePort 19080 19180; }"
    nc -l 127.0.0.1 "${first}" < /dev/null > /dev/null 2>&1 &
    listener=$!
    # Not checked by connecting, which would end it
    for (( i=0; i < 50; i++ )); do
        port="${ _findFreePort "${first}" $(( first + 20 )); }"
        (( port != first )) && break
        sleep 0.1
    done
    kill "${listener}" 2> /dev/null; wait "${listener}" 2> /dev/null
    (( port > first )) || fail "port ${first} is in use, but was taken to be free"
}

testUnsupportedProviderFails() {
    local output
    output="${ ( local -A map=(); getOAuthService nosuch map scope id secret ) 2>&1; }" && fail "it must fail"
    assertContains "not supported" "${output}"
}

# The example in RFC 7636, appendix B

testChallenge() {
    assertEqual 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM' \
        "${ _oAuthChallenge 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'; }"
    local a b; _randomUrlText a; _randomUrlText b
    [[ ${a} =~ ^[A-Za-z0-9_-]{43}$ && ${a} != "${b}" ]] || fail "not random text for a URL: ${a} ${b}"
}

testParams() {
    local text decoded
    _encodeParams text scope 'https://x.y/a b' code '4/0A+&=%é'
    assertEqual 'scope=https%3A%2F%2Fx.y%2Fa%20b&code=4%2F0A%2B%26%3D%25%C3%A9' "${text}"
    _urlDecode '4%2F0A%2B%26%3D%25%C3%A9+\x41' decoded
    assertEqual '4/0A+&=%é \x41' "${decoded}"
    for text in 'a%zzb' 'a%4' 'a%' 'a%4g'; do
        assertEqual '' "${ _urlDecode "${text}" decoded 2>&1; echo "${decoded}"; }" "not valid: ${text}"
    done
}

# Runs _captureOAuthCode, with an nc that outputs each of the requests in turn, and sets the named var to the code

captureFrom() {
    local -n _cfResultRef=$1
    shift
    declare -g requestDir; requestDir="${ makeTempDir; }"
    local i=0 request
    for request; do
        printf '%s\r\nHost: localhost\r\nReferer: http://x/?code=refererCode&state=good\r\n\r\n' "${request}" > "${requestDir}/$(( i++ ))"
    done
    nc() {
        cat > /dev/null
        echo "$*" >> "${requestDir}/args"
        local n; n=$(( ${ wc -l < "${requestDir}/args"; } - 1 ))
        [[ -f ${requestDir}/${n} ]] || { kill -TERM "${BASHPID}"; return 1; }
        cat "${requestDir}/${n}"
    }
    local captured=''
    _captureOAuthCode 8080 good captured
    _cfResultRef="${captured}"
}

testCaptureIgnoresOtherRequests() {
    (
        local code=''
        captureFrom code 'GET /favicon.ico HTTP/1.1' 'GET /?code=evil HTTP/1.1' 'GET /?code=evil&state=bad HTTP/1.1' \
            'GET /?code=evil&state= HTTP/1.1' 'POST /?code=evil&state=good HTTP/1.1' 'GET /?state=good HTTP/1.1' \
            'GET /?error=evil HTTP/1.1' 'GET /?state=good&code=4%2F0Ab&scope=x HTTP/1.1' 'GET /?code=late&state=good HTTP/1.1'
        assertEqual '4/0Ab' "${code}"
        assertEqual 8 "${ wc -l < "${requestDir}/args" | tr -d ' '; }" "requests taken"
        [[ ${ sort -u "${requestDir}/args"; } == '-l 127.0.0.1 8080' ]] || fail "it must listen only to this computer"
    ) || fail
}

testCaptureRefused() {
    local output
    output="${ ( local code; captureFrom code 'GET /?error=access_denied&state=good HTTP/1.1' ) 2>&1; }" && fail "it must fail"
    assertContains "access_denied" "${output}"
}

testCaptureStopsIfItCannotListen() {
    local output
    output="${ ( nc() { cat > /dev/null; return 1; }; local code; _captureOAuthCode 8080 good code ) 2>&1; }" &&
        fail "it must fail"
    assertContains "could not listen" "${output}"
}

# With the real nc and curl

testCaptureFromThisComputer() {
    command -v nc > /dev/null || { echo "skipped: no nc"; return 0; }
    local port result page code i; result="${ makeTempFile; }"
    port="${ _findFreePort 19080 19180; }"
    ( _captureOAuthCode "${port}" good code; echo "${code}" > "${result}" ) &
    for (( i=0; i < 50; i++ )); do
        page="${ curl -s -m 5 "http://localhost:${port}/?code=evil&state=bad"; }" && break
        sleep 0.1
    done
    assertContains "Authorization Received" "${page}"
    for (( i=0; i < 50; i++ )); do
        curl -s -m 5 "http://localhost:${port}/?code=4%2Fgood&state=good" > /dev/null && break
        sleep 0.1
    done
    wait
    assertEqual '4/good' "${ cat "${result}"; }"
}

# Replaces what setup and refresh use: stored secrets are files in storeDir, and curl outputs tokenResponse, recording
# what it was sent. The arguments of every command are recorded, to check that no secret is in them.

mockTokenCommands() {
    declare -g storeDir; storeDir="${ makeTempDir; }"
    secretStore() { printf '%s' "$3" > "${storeDir}/$2"; }
    secretRetrieve() { [[ -f ${storeDir}/$2 ]] && cat "${storeDir}/$2"; }
    secretDelete() { rm -f "${storeDir}/$2"; }
    curl() { echo "curl $*" >> "${storeDir}/args"; cat > "${storeDir}/sent"; printf '%s' "${tokenResponse}"; }
    jq() { echo "jq $*" >> "${storeDir}/args"; command jq "$@"; }
    canOpenUrls() { return 0; }
    openUrl() { echo "$1" > "${storeDir}/url"; }
    _captureOAuthCode() { local -n codeRef=$3; codeRef='4/theCode'; echo "$2" > "${storeDir}/state"; }
    nc() { :; }
    declare -gA mockService=([providerName]=google [scope]='https://x/gmail.modify' [clientId]=theId [clientSecret]=theSecret
        [authUrl]="${_googleAuthUrl}" [tokenUrl]="${_googleTokenUrl}")
}

assertNoSecretArguments() {
    [[ -s ${storeDir}/args ]] || fail "no command was recorded"
    ! grep -E 'theSecret|theCode|Access|Refresh' "${storeDir}/args" || fail "a secret is an argument"
}

testSetup() {
    (
        mockTokenCommands
        declare -g tokenResponse='{"access_token":"newAccess","refresh_token":"newRefresh","expires_in":3599}'
        setupOAuthService mockService > /dev/null || fail
        local url sent challenge; url="${ cat "${storeDir}/url"; }"; sent="${ cat "${storeDir}/sent"; }"
        assertContains "state=${ cat "${storeDir}/state"; }&" "${url}"
        assertContains 'scope=https%3A%2F%2Fx%2Fgmail.modify&access_type=offline&prompt=consent' "${url}"
        assertContains 'client_secret=theSecret&code=4%2FtheCode&code_verifier=' "${sent}"
        [[ ${sent} =~ code_verifier=([^&]+) ]] || fail
        challenge="${ _oAuthChallenge "${BASH_REMATCH[1]}"; }"
        assertContains "code_challenge=${challenge}&code_challenge_method=S256" "${url}"
        assertNoSecretArguments
        assertEqual 'newAccess' "${ getOAuthAccessToken mockService; }" "the new token must be used"
        assertEqual 'theSecret' "${ cat "${storeDir}/client_secret"; }"
    ) || fail
}

testFailedSetupStoresNothing() {
    (
        mockTokenCommands
        echo old > "${storeDir}/token"; echo old > "${storeDir}/client_id"; echo old > "${storeDir}/client_secret"
        declare -g tokenResponse='{"error":"invalid_grant","error_description":"Bad Request"}'
        local output; output="${ ( setupOAuthService mockService ) 2>&1; }" && fail "it must fail"
        assertContains "invalid_grant Bad Request" "${output}"
        assertEqual 'old old old' "${ cat "${storeDir}"/{token,client_id,client_secret} | tr '\n' ' ' | gsed 's/ $//'; }"
    ) || fail
}

# A new client ID and secret must replace those stored only once they have worked

testRefusedSetupKeepsStoredClient() {
    (
        mockTokenCommands
        echo old > "${storeDir}/token"; echo old > "${storeDir}/client_id"; echo old > "${storeDir}/client_secret"
        _captureOAuthCode() { fail "authorization was refused"; }
        local output
        output="${ (
            local -A service=()
            GOOGLE_CLIENT_ID=new GOOGLE_CLIENT_SECRET=new getOAuthService google service scope
            assertEqual new "${service[clientSecret]}"
            setupOAuthService service
        ) 2>&1; }" && fail "it must fail"
        assertContains "authorization was refused" "${output}"
        assertEqual 'old old old' "${ cat "${storeDir}"/{token,client_id,client_secret} | tr '\n' ' ' | gsed 's/ $//'; }"
    ) || fail
}

# If the keychain cannot be read, it must not ask for what may be there

testUnreadableKeychainStops() {
    (
        mockTokenCommands
        secretRetrieve() { echo "cannot read it" >&2; return 2; }
        request() { echo "asked"; }
        secureRequest() { echo "asked"; }
        local output
        output="${ ( unset GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET; local -A service=(); getOAuthService google service scope
            echo "went on" ) 2>&1; }" && fail "it must fail"
        [[ ${output} != *asked* && ${output} != *"went on"* ]] || fail "it must stop: ${output}"
        output="${ ( getOAuthAccessToken mockService ) 2>&1; }" && fail "it must fail"
        [[ ${output} != *"is stored"* ]] || fail "it is not known that there is no token: ${output}"
    ) || fail
}

testAccessTokenIsRefreshed() {
    (
        mockTokenCommands
        echo '{"access_token":"oldAccess","refresh_token":"oldRefresh","expiration_timestamp":1000}' > "${storeDir}/token"
        declare -g tokenResponse='{"access_token":"newAccess","expires_in":3599}'
        assertEqual 'newAccess' "${ getOAuthAccessToken mockService; }"
        assertContains 'refresh_token=oldRefresh&grant_type=refresh_token' "${ cat "${storeDir}/sent"; }"
        assertEqual 'newAccess oldRefresh' "${ jq -r '.access_token + " " + .refresh_token' "${storeDir}/token"; }"
        declare -g tokenResponse='{"access_token":"nextAccess","refresh_token":null,"expires_in":3599}'
        echo '{"access_token":"oldAccess","refresh_token":"oldRefresh","expiration_timestamp":1000}' > "${storeDir}/token"
        assertEqual 'nextAccess' "${ getOAuthAccessToken mockService; }"
        assertEqual 'nextAccess oldRefresh' "${ jq -r '.access_token + " " + .refresh_token' "${storeDir}/token"; }"
        rm "${storeDir}/sent"
        assertEqual 'nextAccess' "${ getOAuthAccessToken mockService; }"
        [[ ! -f ${storeDir}/sent ]] || fail "a token that has not expired must not be refreshed"
        assertNoSecretArguments
    ) || fail
}

testExpiredTokenWithoutRefreshFails() {
    (
        mockTokenCommands
        local output
        output="${ ( getOAuthAccessToken mockService ) 2>&1; }" && fail "it must fail with no token"
        assertContains "no OAuth token is stored" "${output}"
        echo '{"access_token":"oldAccess","expiration_timestamp":1000}' > "${storeDir}/token"
        output="${ ( getOAuthAccessToken mockService ) 2>&1; }" && fail "it must fail with an expired one"
        assertContains "has expired" "${output}"
        [[ ${output} != *oldAccess* ]] || fail "an expired token must not be output"
    ) || fail
}

testBadTokenResponses() {
    (
        mockTokenCommands
        local output expected ran="${storeDir}/ran"
        local stored='{"access_token":"oldAccess","refresh_token":"oldRefresh","expiration_timestamp":1000}'
        printf '%s' "${stored}" > "${storeDir}/token"
        while IFS='|' read -r tokenResponse expected; do
            output="${ ( getOAuthAccessToken mockService ) 2>&1; }" && fail "it must fail: ${tokenResponse}"
            assertContains "${expected}" "${output}"
            assertEqual "${stored}" "${ cat "${storeDir}/token"; }" "the stored token must be kept"
        done << EOT
{"access_token":"newAccess","expires_in":"a[\$(touch ${ran})]"}|no valid expiry
{"access_token":"newAccess","expires_in":-5}|no valid expiry
{"expires_in":3599}|no access token
Bad gateway|not valid
EOT
        [[ ! -e ${ran} ]] || fail "the response was run as a command"
        curl() { cat > /dev/null; return 6; }
        output="${ ( getOAuthAccessToken mockService ) 2>&1; }" && fail "it must fail"
        assertContains "could not reach" "${output}"
    ) || fail
}

rayvnTest_ModifiableFunctions=1
source rayvn.up 'rayvn/test' 'rayvn/oauth'
main "$@"
