#!/usr/bin/env bash

# OAuth.
# Use via: require 'rayvn/oauth'

# ◇ Build and populate an OAuth service map for the given provider.
#   Credentials resolve in order: caller args → env vars → keychain → interactive prompt.
#
# · ARGS
#
#   providerName (string)  Name of the OAuth provider (e.g. 'google').
#   resultMapRef (mapRef)  Associative array to populate with service config.
#   serviceScope (string)  OAuth scope string.
#   clientId (string)      Optional client ID; if empty, resolved automatically.
#   clientSecret (string)  Optional client secret; if empty, resolved automatically.

getOAuthService() {
    local providerName="${1,,}" # e.g. 'google'
    local resultMapVarName="$2"
    local serviceScope="$3"
    local clientId="${4:-}" # optional: client ID from caller
    local clientSecret="${5:-}" # optional: client secret from caller

    # First, make sure we know about this provider

    local authUrlVarName="_${providerName}AuthUrl"
    local tokenUrlVarName="_${providerName}TokenUrl"
    if ! varDefined "${authUrlVarName}" || ! varDefined "${tokenUrlVarName}"; then
        fail "OAuth service '${providerName}' not supported"
    fi

    # If not provided by caller, try environment variables
    if [[ -z "${clientId}" ]]; then
        local -n clientIdEnvVarRef="${providerName^^}_CLIENT_ID"
        clientId="${clientIdEnvVarRef:-}"
    fi
    if [[ -z "${clientSecret}" ]]; then
        local -n clientSecretEnvVarRef="${providerName^^}_CLIENT_SECRET"
        clientSecret="${clientSecretEnvVarRef:-}"
    fi

    # Ensure we have credentials (checks provided → env → keychain → prompt)
    _ensureClientIdAndSecret "${providerName}" clientId clientSecret
    local -n authUrlRef=${authUrlVarName}
    local -n tokenUrlRef=${tokenUrlVarName}

    # Build the service map

    local -A _oAuthServiceMap=() # named to avoid collisions with caller vars
    _oAuthServiceMap+=([${_oAuthProviderKey}]="${providerName}")
    _oAuthServiceMap+=([${_oAuthScopeKey}]="${serviceScope}")
    _oAuthServiceMap+=([${_oAuthIdKey}]="${clientId}")
    _oAuthServiceMap+=([${_oAuthSecretKey}]="${clientSecret}")
    _oAuthServiceMap+=([${_oAuthUrlKey}]="${authUrlRef}")
    _oAuthServiceMap+=([${_oAuthTokenKey}]="${tokenUrlRef}")

    # Copy to the callers map variable

    copyMap _oAuthServiceMap "${resultMapVarName}"
}

# ◇ Run the full OAuth authorization code flow and store tokens in the keychain. What was
#   stored before is replaced only once authorization has succeeded.
#
# · ARGS
#
#   serviceVarName (mapRef)  Name of an OAuth service map populated by getOAuthService.

setupOAuthService() {
    local serviceVarName="$1"
    _assertValidOAuthService "${serviceVarName}"
    _setupOAuthService "${serviceVarName}"
}

# ◇ Outputs a valid access token for the service, refreshing it automatically if expired. Fails if there is none, or if it
#   cannot be refreshed. Use captureSecret to get it in a variable, and check its status.
#
# · ARGS
#
#   serviceVarName (mapRef)  Name of an OAuth service map populated by getOAuthService.

getOAuthAccessToken() {
    local serviceVarName="$1"
    _assertValidOAuthService "${serviceVarName}"
    _getOAuthAccessToken "${serviceVarName}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/oauth' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_oauth() {
    require 'rayvn/prompt' 'rayvn/secrets'

    # Define our service keys so we can validate

    declare -grx _oAuthProviderKey='providerName'
    declare -grx _oAuthScopeKey='scope'
    declare -grx _oAuthIdKey='clientId'
    declare -grx _oAuthSecretKey='clientSecret'
    declare -grx _oAuthUrlKey='authUrl'
    declare -grx _oAuthTokenKey='tokenUrl'

    declare -garx _oAuthServiceKeys=("${_oAuthProviderKey}" "${_oAuthScopeKey}" "${_oAuthIdKey}" "${_oAuthSecretKey}" \
                                     "${_oAuthUrlKey}" "${_oAuthTokenKey}" )

    # Google provider constants

    declare -grx _googleAuthUrl="https://accounts.google.com/o/oauth2/v2/auth"
    declare -grx _googleTokenUrl="https://oauth2.googleapis.com/token"

    # Add other provider urls here
}

_ensureClientIdAndSecret() {
    local providerName="$1"
    local clientIdVarName="$2"
    local clientSecretVarName="$3"
    local -n clientIdRef="${clientIdVarName}"
    local -n clientSecretRef="${clientSecretVarName}"

    # Those not already provided come from the keychain, or else are asked for. They are stored only once they have worked
    # (see _setupOAuthService), so that a wrong one is asked for again.

    [[ -n ${clientIdRef} ]] || _loadSecret 'client_id' "${clientIdVarName}"
    [[ -n ${clientSecretRef} ]] || _loadSecret 'client_secret' "${clientSecretVarName}"

    if [[ -z "${clientIdRef}" ]]; then
        request "Enter your ${providerName^} API OAuth client ID" clientIdRef true || bye 'client ID is required'
    fi
    if [[ -z "${clientSecretRef}" ]]; then
        secureRequest "Enter your ${providerName^} API OAuth client secret" clientSecretRef true || bye 'client secret is required'
    fi
}

_assertValidOAuthService() {
    local serviceVarName="$1"
    local -n serviceRef="${serviceVarName}"
    local key
    for key in "${_oAuthServiceKeys[@]}"; do
        if [[ ${serviceRef[${key}]} == null ]]; then
            fail "service map ${serviceVarName} is not valid"
        fi
    done
}

_storeSecret() {
    local key="$1"
    local -n valueRef="$2"
    secretStore "oauth_${providerName}" "${key}" "${valueRef}"
}

# Sets the named var to a stored secret, or to nothing if there is none. Args: key resultVar

_loadSecret() {
    captureSecret "$2" secretRetrieve "oauth_${providerName}" "$1"
    (( $? != 2 )) || fail
}

# Waits for the browser to be redirected to a port of this computer with the authorization code, and sets the named var to
# it. Only a request with the state that was put in the authorization URL counts: any page open in the browser can make a
# request to the port. Args: port state resultRef

_captureOAuthCode() {
    local port="$1" state="$2"
    local -n _cocResultRef=$3
    local html request failures=0
    html="${ _oAuthSuccessHtml; }"
    local length; length="${ printf '%s' "${html}" | wc -c; }"
    local -A params

    while true; do

        # The reply is sent whatever the request is, since nc cannot wait to see it. Only this computer can connect.

        captureSecret request _answerOneRequest "${port}" "${html}" $(( length ))
        if (( $? != 0 )) && [[ -z ${request} ]]; then
            (( failures += 1 ))
            (( failures < 5 )) || fail "could not listen for the authorization on port ${port}"
            sleep 0.2
            continue
        fi
        failures=0
        _parseOAuthCallback "${request}" params || continue
        [[ ${params[state]} == "${state}" ]] || continue
        [[ -z ${params[error]} ]] || fail "authorization was refused:" literal "${params[error]}"
        [[ -n ${params[code]} ]] || continue
        _cocResultRef="${params[code]}"
        return 0
    done
}

# Answers one HTTP request to a port with a page, and outputs the request. Args: port html length

_answerOneRequest() {
    printf '%s\r\n' 'HTTP/1.1 200 OK' 'Content-Type: text/html; charset=utf-8' "Content-Length: $3" 'Connection: close' '' "$2" |
        nc -l 127.0.0.1 "$1" 2> /dev/null
}

# Sets the named map to the query parameters of an HTTP GET request; returns 1 if it is not one or has none

_parseOAuthCallback() {
    local requestLine="${1%%$'\n'*}" query pair
    local -n _pocParamsRef=$2
    _pocParamsRef=()
    [[ ${requestLine} =~ ^GET\ [^?\ ]*\?([^\ ]+)\ HTTP/ ]] || return 1
    local pairs; IFS='&' read -r -a pairs <<< "${BASH_REMATCH[1]}"
    for pair in "${pairs[@]}"; do
        [[ ${pair} == ?*=* ]] || continue
        _urlDecode "${pair#*=}" query
        _pocParamsRef["${pair%%=*}"]="${query}"
    done
    return 0
}

_uriEncode() {
    printf '%s' "$1" | jq -sRr '@uri'
}

# Sets the named var to decoded text, or to nothing if it is not valid. Args: text resultRef

_urlDecode() {
    local text="${1//+/ }"
    local -n _udResultRef=$2
    local invalid='%($|[^0-9a-fA-F]|[0-9a-fA-F]($|[^0-9a-fA-F]))' # a % without two hex digits
    [[ ${text} =~ ${invalid} ]] && text=''
    text="${text//\\/\\\\}"
    printf -v _udResultRef '%b' "${text//%/\\x}"
}

# Sets the named var to names and values encoded as a URL's query or a form. Args: resultRef [name value]...

_encodeParams() {
    local -n _epResultRef=$1
    local _epEncoded _epValue
    shift
    _epEncoded=''
    while (( $# )); do
        captureSecret _epValue _uriEncode "$2" || fail
        _epEncoded+="${_epEncoded:+&}$1=${_epValue}"
        shift 2
    done
    _epResultRef="${_epEncoded}"
}

# Sets the named var to 43 random characters that need no encoding in a URL

_randomUrlText() {
    local -n _rutResultRef=$1
    captureSecret _rutResultRef _randomBase64Url
    (( ${#_rutResultRef} == 43 )) || fail "could not get random data"
}

_randomBase64Url() {
    head -c 32 /dev/urandom | _base64Url
}

_base64Url() {
    base64 | tr '+/' '-_' | tr -d '=\n'
}

# Outputs the PKCE challenge for a verifier: only who has the verifier can then use the authorization code

_oAuthChallenge() {
    local -a hash=(sha256sum)
    command -v sha256sum > /dev/null || hash=(shasum -a 256)
    local digest; digest="${ printf '%s' "$1" | "${hash[@]}"; }"
    digest="${digest%% *}"
    [[ ${digest} =~ ^[0-9a-f]{64}$ ]] || fail "could not hash the authorization verifier"
    local escaped='' i
    for (( i=0; i < 64; i+=2 )); do
        escaped+="\\x${digest:${i}:2}"
    done
    printf '%b' "${escaped}" | _base64Url
}

# Requests a token, and sets the named var to the response, with the time it expires added. What is sent is given to curl
# on standard input, so that no secret is in the arguments of a process. Args: resultRef url what [name value]...

_requestOAuthToken() {
    local -n _rotResultRef=$1
    local url="$2" what="$3" body response errorText accessToken expiresIn
    _encodeParams body "${@:4}"
    captureSecret response _postForm "${url}" "${body}" ||
        fail "OAuth token ${what} failed: could not reach" url "${url}"

    captureSecret errorText _jsonValue "${response}" \
        'if .error then "\(.error) \(.error_description // "")" else empty end' 2> /dev/null ||
        fail "OAuth token ${what} failed: the response is not valid"
    if [[ -n ${errorText} ]]; then
        local hint="Run with --setup to re-authenticate"
        [[ ${errorText} == *_client* ]] && # setup would use the stored ones again
            hint="Run with --setup, with ${providerName^^}_CLIENT_ID and ${providerName^^}_CLIENT_SECRET set to the right ones"
        fail "OAuth token ${what} failed:" literal "${errorText}" nl "${hint}"
    fi
    captureSecret accessToken _jsonValue "${response}" '.access_token // empty'
    [[ -n ${accessToken} ]] || fail "OAuth token ${what} returned no access token. Run with --setup to re-authenticate"
    captureSecret expiresIn _jsonValue "${response}" '.expires_in // 0'
    [[ ${expiresIn} =~ ^[0-9]{1,10}$ ]] || fail "OAuth token ${what} failed: the response has no valid expiry"

    local expires; expires=$(( ${ date +%s; } + 10#${expiresIn} ))
    captureSecret _rotResultRef _jsonValue "${response}" ". + {expiration_timestamp: ${expires}}" || fail
}

_postForm() {
    printf '%s' "$2" | curl -sS -X POST --data @- "$1"
}

# Outputs the result of a jq filter on JSON text, on one line. Args: json filter

_jsonValue() {
    printf '%s' "$1" | jq -rc "$2"
}

# Perform OAuth setup
_setupOAuthService() {

    local serviceVarName="$1"
    local -n serviceRef="${serviceVarName}"
    local providerName="${serviceRef[${_oAuthProviderKey}]}" # Required for secrets
    local authUrl="${serviceRef[${_oAuthUrlKey}]}"
    local tokenUrl="${serviceRef[${_oAuthTokenKey}]}"
    local clientId="${serviceRef[${_oAuthIdKey}]}"
    local clientSecret="${serviceRef[${_oAuthSecretKey}]}"
    local authScope="${serviceRef[${_oAuthScopeKey}]}"

    command -v nc > /dev/null || fail "netcat (nc) is required but not found. Please install netcat."

    # Generate authorization URL. Without prompt=consent, Google gives a refresh token only the first time.
    local redirectPort state verifier challenge query
    redirectPort="${ _findFreePort; }"
    local redirectUri="http://localhost:${redirectPort}"
    _randomUrlText state
    _randomUrlText verifier
    challenge="${ _oAuthChallenge "${verifier}"; }"
    _encodeParams query client_id "${clientId}" redirect_uri "${redirectUri}" response_type code scope "${authScope}" \
        access_type offline prompt consent state "${state}" code_challenge "${challenge}" code_challenge_method S256
    local authUrlWithParams="${authUrl}?${query}"

    debug "Starting local OAuth callback server on port ${redirectPort}"
    if canOpenUrls; then
        show "Opening browser for authorization..."
        openUrl "${authUrlWithParams}"
    else
        show "Open this URL in a browser to authorize (redirecting to port ${redirectPort} here, e.g. forwarded over ssh):"
        show url "${authUrlWithParams}"
    fi

    # Capture the authorization code from the callback
    local authCode
    show -n "Waiting for authorization callback"
    _captureOAuthCode "${redirectPort}" "${state}" authCode
    echo " ${successCheckMark}"

    # Exchange authorization code for tokens
    local token
    _requestOAuthToken token "${tokenUrl}" exchange client_id "${clientId}" client_secret "${clientSecret}" \
        code "${authCode}" code_verifier "${verifier}" redirect_uri "${redirectUri}" grant_type authorization_code

    # Replace what was stored, now that there is something to replace it with
    _storeSecret 'token' token
    _storeSecret 'client_id' clientId
    _storeSecret 'client_secret' clientSecret

    show success "Setup complete!"
}

# Get valid access token (refresh if needed)
_getOAuthAccessToken() {
    local serviceVarName="$1"
    local -n serviceRef="${serviceVarName}"
    local providerName="${serviceRef[${_oAuthProviderKey}]}"
    local clientId="${serviceRef[${_oAuthIdKey}]}"
    local clientSecret="${serviceRef[${_oAuthSecretKey}]}"
    local token accessToken refreshToken expirationTimestamp
    _loadSecret 'token' token
    [[ -n ${token} ]] || fail "no OAuth token is stored. Run with --setup to authenticate"
    captureSecret accessToken _jsonValue "${token}" '.access_token // empty'
    captureSecret refreshToken _jsonValue "${token}" '.refresh_token // empty'
    captureSecret expirationTimestamp _jsonValue "${token}" '.expiration_timestamp // 0'
    [[ ${expirationTimestamp} =~ ^[0-9]{1,15}$ ]] || expirationTimestamp=0

    if [[ -z ${accessToken} ]] || (( ${ date +%s; } >= 10#${expirationTimestamp} )); then
        [[ -n ${refreshToken} ]] || fail "the OAuth token has expired. Run with --setup to re-authenticate"
        _ensureClientIdAndSecret "${providerName}" clientId clientSecret

        local refreshed
        _requestOAuthToken refreshed "${serviceRef[${_oAuthTokenKey}]}" refresh client_id "${clientId}" \
            client_secret "${clientSecret}" refresh_token "${refreshToken}" grant_type refresh_token

        # The response has no refresh token, unless it is to replace the one we have
        captureSecret token _mergeTokens "${token}" "${refreshed}" || fail
        captureSecret accessToken _jsonValue "${token}" '.access_token'
        _storeSecret 'token' token
    fi

    echo "${accessToken}"
}

_mergeTokens() {
    printf '%s\n' "$1" "$2" | jq -cs '.[0] + (.[1] | with_entries(select(.value != null and .value != "")))'
}

# Outputs the first port in a range that nothing on this computer listens on. The browser may take localhost as either of
# its addresses, so both must be free. Connecting to a closed port of this computer fails at once.

_findFreePort() {
    local port
    local startPort="${1:-8080}"
    local maxPort="${2:-8180}"

    for (( port=startPort; port <= maxPort; port++ )); do
        if ! ( : <> "/dev/tcp/127.0.0.1/${port}" ) 2> /dev/null && ! ( : <> "/dev/tcp/::1/${port}" ) 2> /dev/null; then
            echo "${port}"
            return 0
        fi
    done

    fail "Could not find a free port in range ${startPort}-${maxPort}"
}

_oAuthSuccessHtml() {
    # lint-skip-start
    cat <<'EOF'
<!DOCTYPE html>
<html>
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Authorization Received</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Oxygen, Ubuntu, Cantarell, sans-serif;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            min-height: 100vh;
            display: flex;
            align-items: center;
            justify-content: center;
            padding: 20px;
        }
        .container {
            background: white;
            border-radius: 16px;
            padding: 48px 40px;
            box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
            text-align: center;
            max-width: 440px;
            width: 100%;
        }
        h1 {
            color: #1a202c;
            font-size: 28px;
            font-weight: 600;
            margin-bottom: 12px;
        }
        p {
            color: #718096;
            font-size: 16px;
            line-height: 1.6;
        }
    </style>
</head>
<body>
    <div class="container">
        <h1>Authorization Received</h1>
        <p>You can close this window and return to the terminal, which shows whether it succeeded.</p>
    </div>
</body>
</html>
EOF
    # lint-skip-end
}
