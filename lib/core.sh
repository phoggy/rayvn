#!/usr/bin/env bash
# shellcheck disable=SC2155,SC2207

# Common core.
# Use via: require 'rayvn/core'
#@sort

# ──────────────────────────────────────────────────────────────────────────────
# OUTPUT FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Enhanced echo with text colors, styles, and standard echo options.
#   Each FORMAT token applies to the immediately following TEXT arg only, then resets.
#   Multiple FORMAT tokens before a TEXT arg accumulate for that one TEXT arg.
#
# · USAGE
#
#   show [-n] [-e|-E] [FORMAT|TEXT]...
#
#   -n                 No trailing newline.
#   -e                 Enable backslash escape interpretation.
#   -E                 Suppress backslash escape interpretation.
#   [FORMAT] (string)  A format token (see NOTES); applies to the next [TEXT] arg.
#   [TEXT] (string)    A string to print with accumulated formats applied, then reset.
#
# · NOTES
#
#   Available formats:
#
#   - **Theme** `primary` `secondary` `accent` `success` `error` `warning` `info` `muted`
#   - **Semantic** `path` (a file system path: bright blue, with your home shown as ~, see tildePath),
#     `url` (a URL, or a path that must be shown in full, e.g. to open in a browser: bright blue)
#   - **Style** `bold` `dim` `italic` `underline` `blink` `reverse` `strikethrough`
#   - **Foreground** `black` `red` `green` `yellow` `blue` `magenta` `cyan` `white` (and `bright-*` variants)
#   - **Background** `bg-black` `bg-red` `bg-green` `bg-yellow` `bg-blue` `bg-magenta` `bg-cyan` `bg-white` (and `bg-bright-*` variants)
#   - **256-color** `IDX` \<0-255\>
#   - **true-color** `RGB` \<R:G:B\>
#   - **Special** `nl` (insert newline), `glue` (suppress space before next arg), `literal` (the next arg is text,
#     even if it is a format name or, as the first arg, starts with '-')
#
#   Any arg that is a format name is taken as a format, so put `literal` before a value that could be one: a
#   variable holding a name, a message or other data from outside your code, or a literal word such as "error".
#   The arg after `path` or `url` is always text, so it needs no `literal`.
#
#   While most modern terminals support 256-color or true-color (24 bit), stick to theme colors if
#   compatibility is a concern — they automatically fall back to 16-color. Also be aware that some terminals
#   do not support strikethrough.
#
# · EXAMPLE
#
#   show blue "blue text"
#   show bold red "bold red"
#   show -n yellow "no trailing newline"
#   show success "done"
#   show warning "check this"
#   show error "failed"
#   show italic underline green "italic underline green"
#   show bold blue "heading" "body text"                      # heading resets; body is plain
#   show cyan "colored" dim "dim, no color"                   # each arg gets its own format
#   show "Line 1" nl "Line 2"                                 # newline between args
#   show bg-blue white "white on blue"
#   show IDX 42 "256-color #42" RGB 52:208:88 "truecolor"
#   show "Wrote" path "${file}"                               # e.g. Wrote ~/notes/today.md
#   show "(default:" path "${configDir}" glue ")."            # suppress space before closing paren
#   show "Restored" bold literal "${itemName}"                # even if the name is, say, "error"
#   result="${ show bold green "ok"; }"                       # in command substitution

show() {
    if (( ! $# )); then
        echo
        return
    fi

    local options=()
    if [[ $1 == -* ]]; then
        options+=("$1"); shift
        while (( $# )) && [[ $1 == -* ]]; do
            options+=("$1"); shift
        done
    fi

    local output='' currentFormat='' addSpace=0 tilde=0 literal=0 nextLiteral=0 text
    while (( $# )); do

        # The arg after 'literal', path or url is always text, even if it is a format name

        literal=${nextLiteral}; nextLiteral=0
        [[ $1 == literal ]] && (( $# >= 2 )) && { literal=1; shift; }
        if [[ -n $1 ]]; then
            if (( ! literal )) && [[ $1 == nl ]]; then
                output+=$'\n' # at once, so that no space comes before it
                addSpace=0
            elif (( ! literal )) && [[ -v _textFormats[$1] ]]; then
                currentFormat+=${_textFormats[$1]}
                [[ $1 == path ]] && tilde=1
                [[ $1 == path || $1 == url ]] && nextLiteral=1
            elif (( ! literal )) && [[ $1 == IDX ]] && (( $# >= 2 )) && (( terminalColorBits >= 8 )); then
                shift
                if [[ -z "${1//[0-9]/}" ]] && (( $1 <= 255 )); then
                    currentFormat+=$'\033[38;5;'"$1m"    # 256 color
                else
                    # Invalid color value, treat IDX and value as text
                    (( addSpace )) && output+=' '
                    output+=${currentFormat}"IDX $1"
                    [[ -n ${currentFormat} ]] && output+=$'\e[0m'
                    currentFormat=''
                    addSpace=1
                fi
            elif (( ! literal )) && [[ $1 == RGB ]] && (( $# >= 2 )) && (( terminalColorBits >= 24 )); then
                shift; currentFormat+=$'\e[38;2;'"${1//:/;}m" # truecolor
            elif (( ! literal )) && [[ $1 == 'glue' ]]; then
                addSpace=0
            else
                text=$1
                (( tilde )) && { text="${ tildePath "${text}"; }"; tilde=0; }
                (( addSpace )) && output+=' '
                output+=${currentFormat}${text}
                [[ -n ${currentFormat} ]] && output+=$'\e[0m'
                currentFormat=''
                addSpace=1
            fi
        fi
        shift
    done
    [[ -n ${currentFormat} ]] && output+=${currentFormat}$'\e[0m'
    if [[ ${output} == -* ]]; then
        _showDashed "${output}" "${options[@]}"
    else
        echo "${options[@]}" "${output}"
    fi
}

# ◇ Like the builtin echo, but writes to rayvn's terminal device when stdout is a terminal, so that tests can capture it.
#   It replaces the builtin, routing to the terminal device only when stdout is a TTY and rayvn is interactive; see
#   startTtyCapture(). When not interactive (e.g. rayvnTest_NonInteractive with stdout a TTY, as in a container started
#   with a tty), it writes to stdout. Pass '-' as the first arg to write to stdout directly (bypasses TTY routing, e.g.
#   when redirecting to another fd).

echo() {
    if [[ $1 == '-' ]]; then
        shift; builtin echo "$@"
    elif [[ -t 1 ]] && (( isInteractive )); then
        builtin echo "$@" >&${ttyFd}
    else
        builtin echo "$@"
    fi
}

# ◇ Print a styled section header with an optional subtitle.
#
# · USAGE
#
#   showHeader [-u] [colorIndex] header [subtitle...]
#
#   -u                   Convert header to uppercase.
#   colorIndex (int)     Color index: 0=bold, 1=primary, 2=accent, 3=secondary, 4=success, 5=warning, 6=error, 7=bold info.
#   header (string)      Header text printed in index color.
#   [subtitle] (string)  Subtitle text/formats printed via show.
#
# · EXAMPLE
#
#   showHeader "my header"                         # default bold header, no subtitle
#   showHeader -u "${text}" "my subtitle"          # uppercase bold header, plain subtitle
#   showHeader 1 "my header" italic "my subtitle"  # primary header, italic subtitle

showHeader() {
    local toUpper=0 colorIndex=0
    local maxIndex=$(( ${#_headerColors[@]} - 1 ))
    parseOptionalArg '-u' "$1" toUpper 0 1 && shift

    if [[ -z "${1//[0-9]/}" ]]; then
        colorIndex="$1"
        (( colorIndex > maxIndex )) && colorIndex=${maxIndex}
        shift
    fi

    local header="$1"
    (( toUpper )) && header="${header^^}"
    show nl dim ${_headerBlock} ${_headerColors[${colorIndex}]} literal "${header}"
    if (( $# > 1 )); then
        show dim ${_headerBlock} "${@:2}"
    fi
    echo
}

# ◇ Prints the common CLI options (version and help), then the debug options and environment variables sections.
#   The older positional form, showCommonOptions [col] [includeDebug] [includeEnvVars] [envMap], still works.
#
# · USAGE
#
#   showCommonOptions [--header] [--column N] [--no-debug] [--no-env] [--env-vars MAP]
#
#   --header                 First print an "Options" header, as the debug and environment variables sections have;
#                            omit it to add the common options to the end of your own options.
#   --column N (int)         Column width for option alignment (default: 21).
#   --no-debug               Do not print the debug options section.
#   --no-env                 Do not print the environment variables section.
#   --env-vars VARS (arrayRef)  Your program's environment variables, listed before rayvn's: an indexed array of
#                            names and descriptions in turn, listed in that order (see configEnvVars in rayvn/config),
#                            or an associative array (name → description), listed sorted by name.
#
# · EXAMPLE
#
#   showCommonOptions --header --column 25 --env-vars myEnvVars

showCommonOptions() {
    local column_=21 includeDebug_=true includeEnvVars_=true varsName_='' header_=0
    if [[ ${1:-} =~ ^[0-9]+$ ]]; then  # the older positional form
        column_=$1
        includeDebug_="${2:-true}"
        includeEnvVars_="${3:-true}"
        varsName_="${4:-}"
    else
        while (( $# )); do
            case "$1" in
                --header) header_=1 ;;
                --column) shift; [[ ${1:-} =~ ^[0-9]+$ ]] || invalidArgs "--column requires a number"; column_=$1 ;;
                --no-debug) includeDebug_=false ;;
                --no-env) includeEnvVars_=false ;;
                --env-vars) shift; [[ -n ${1:-} ]] || invalidArgs "--env-vars requires an array name"; varsName_=$1 ;;
                *) invalidArgs "unknown option: $1" ;;
            esac
            shift
        done
    fi
    (( header_ )) && { echo; echo "Options"; echo; }
    showOption "-v"               "Print the version." ${column_}
    showOption "--version"        "Print the version and release date." ${column_}
    showOption "-h, --help"       "Print this help message." ${column_}
    [[ ${includeDebug_} == true ]] && showDebugOptions ${column_}
    [[ ${includeEnvVars_} == true ]] && showEnvVarOptions ${column_} "${varsName_}"
}

# ◇ Prints debug options section.
#
# · ARGS
#
#   col (int)  Column width for option alignment (default: 21).

showDebugOptions() {
    local column=${1:-21}
    echo
    echo "Debug Options"
    echo
    showOption "--debug"          "Enable debug, write output to log file and show on exit." ${column}
    showOption "--debug-new"      "Enable debug, clear log file, write output to log file and show on exit." ${column}
    showOption "--debug-out"      "Enable debug, write output to the current terminal." ${column}
    showOption "--debug-tty TTY"  "Enable debug, write output to the specified TTY (e.g., /dev/ttys001)." ${column}
    showOption "--debug-tty ."    "Enable debug, write output to the TTY path read from the '~/.debug.tty' file." ${column}
}

# ◇ Prints the environment variables section: your program's, then rayvn's own.
#
# · ARGS
#
#   col (int)            Column width for option alignment (default: 21).
#   [vars] (arrayRef)    Your program's environment variables: an indexed array of names and descriptions in turn,
#                        listed in that order, or an associative array (name → description), listed sorted by name.

showEnvVarOptions() {
    local column_=${1:-21}
    local varsName_="${2:-}"
    local -a names_=() descriptions_=()
    local -A seen_=()
    local key_ i_
    if [[ -n ${varsName_} ]]; then
        local -n varsRef_=${varsName_}
        if [[ ${varsRef_@a} == *A* ]]; then
            local -a sorted_=()
            mapfile -t sorted_ < <(printf '%s\n' "${!varsRef_[@]}" | sort)
            for key_ in "${sorted_[@]}"; do
                names_+=("${key_}"); descriptions_+=("${varsRef_[${key_}]}"); seen_[${key_}]=1
            done
        else
            for (( i_=0; i_ < ${#varsRef_[@]}; i_+=2 )); do
                key_="${varsRef_[i_]}"
                [[ -v seen_[${key_}] ]] && continue
                names_+=("${key_}"); descriptions_+=("${varsRef_[i_+1]}"); seen_[${key_}]=1
            done
        fi
    fi
    for key_ in "${!_rayvnEnvVars[@]}"; do
        [[ -v seen_[${key_}] ]] || { names_+=("${key_}"); descriptions_+=("${_rayvnEnvVars[${key_}]}"); }
    done
    echo
    echo "Environment Variables"
    echo
    local maxLen_; maxLen_=$(( ${ maxArrayElementLength names_; } + 4 ))
    (( maxLen_ >= column_+1 )) && column_="$(( maxLen_ + 2 ))"
    for (( i_=0; i_ < ${#names_[@]}; i_++ )); do
        showOption "${names_[i_]}" "${descriptions_[i_]}" "${column_}"
    done
}

# ◇ Prints a formatted option line with the option name padded to a description column.
#
# · ARGS
#
#   option (string)          The option name or flag to display.
#   description (string)     The description text to print after padding.
#   descriptionColumn (int)  Column position for the description (default: 21).
#
# · NOTES
#
#   A description that would pass column 100 is wrapped at a word break, its continuation lines aligned with it.

showOption() {
    local option="$1"
    local description="$2"
    local descriptionColumn="${3:-21}"
    local -i width=$(( 100 - descriptionColumn ))
    (( width < 40 )) && width=40
    local -a words=()
    read -ra words <<< "${description}"
    local word line='' indent=''
    padString "    ${option}" ${descriptionColumn}
    for word in "${words[@]}"; do
        if [[ -z ${line} ]]; then
            line="${word}"
        elif (( ${#line} + 1 + ${#word} <= width )); then
            line+=" ${word}"
        else
            echo "${indent}${line}"
            printf -v indent '%*s' ${descriptionColumn} ''
            line="${word}"
        fi
    done
    echo "${indent}${line}"
}

# ◇ Prints a numbered list of items, with right-aligned numbers padded to a consistent width.
#
# · USAGE
#
#   showList [--indent N] ...
#
#   --indent N (int)  Leading spaces before each item (default: 4).
#   ... (string)      Items to list; each is numbered, and any lines after its first (e.g. from show's nl) are
#                     indented to line up under its text.

showList() {
    local indent=4
    [[ $1 == --indent ]] && { indent=$2; shift 2; }
    local -a items=("$@")
    local count=${#items[@]}
    (( count == 0 )) && return 0
    local places; places=${ numericPlaces ${count} 1; }
    local pad; pad=${ printf '%*s' "${indent}" ''; }
    local num item
    local -i i
    for (( i = 0; i < count; i++ )); do
        num=${ padNumber $(( i + 1 )) ${places}; }
        item="${items[${i}]//$'\n'/$'\n'"${pad}${num//?/ }  "}" # an item's later lines, under its first
        echo "${pad}${num}. ${item}"
    done
}

# ──────────────────────────────────────────────────────────────────────────────
# ERROR FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Print a warning message to stderr with a ⚠️ prefix.
#
# · USAGE
#
#   warn message [FORMAT|TEXT]...
#
#   message (string)   Warning message text.
#   [FORMAT] (string)  A show format token; applies to the next [TEXT] arg.
#   [TEXT] (string)    Text to print with the preceding format applied.

warn() {
    local msg; msg=${ show warning "⚠️ $1" "${@:2}"; }
    builtin echo "${msg}" >&${terminalErrFd}
}

# ◇ Print an error message to stderr with a 🔺 prefix.
#
# · USAGE
#
#   error message [FORMAT|TEXT]...
#
#   message (string)   Error message text.
#   [FORMAT] (string)  A show format token; applies to the next [TEXT] arg.
#   [TEXT] (string)    Text to print with the preceding format applied.

error() {
    local msg; msg=${ show error "🔺 $1" "${@:2}"; }
    builtin echo "${msg}" >&${terminalErrFd}
}

# ◇ Fail with a stack trace. Shorthand for fail --trace on invalid arguments.
#
# · USAGE
#
#   invalidArgs message [FORMAT|TEXT]...
#
#   message (string)   Error message text.
#   [FORMAT] (string)  A show format token; applies to the next [TEXT] arg.
#   [TEXT] (string)    Text to print with the preceding format applied.

invalidArgs() {
    fail --trace "$@"
}

# ◇ Print an error and exit 1, optionally with a stack trace if in debug mode
#   or explicitly with --trace. If _failHandler names a function (e.g. a command's
#   usage function), the message is delegated to it instead: rayvn/args generated
#   parsers set _failHandler for the duration of argument parsing so any failure —
#   including one raised by an assert* type checker — shows usage text instead of
#   a bare error. Callers wanting this behavior in other contexts may set
#   _failHandler themselves; it is always restored, never left dangling, by the
#   generated parsers.
#
# · USAGE
#
#   fail [--trace] [message] [FORMAT|TEXT]...
#
#   --trace             Force a stack trace regardless of debug mode.
#   [message] (string)  Error message text. Without one nothing is printed (other than a stack trace), as in
#                       'cmd || fail' where cmd has already reported the error.
#   [FORMAT] (string)   A show format token; applies to the next [TEXT] arg.
#   [TEXT] (string)     Text to print with the preceding format applied.

fail() {

    # Determine if we should generate a stack trace

    local trace=0
    if [[ $1 == '--trace' ]]; then
        trace=1; shift
    elif (( _debug || rayvnTest_TraceFail )); then
        trace=1
    fi

    # If spinner is running, stop it

    if varDefined _spinnerServerPid; then
        local inRayvnFail=1
        _spinnerExit
    fi

    # Delegate to a registered fail handler instead of the default error + exit

    if [[ -n "${_failHandler}" ]]; then
        local handler_="${_failHandler}"
        _failHandler=''
        "${handler_}" "$@"
        exit 1
    fi

    # Write trace and/or error; without a message, the error was already reported

    if (( trace )); then
        stackTrace "$@" >&${terminalErrFd}
    elif (( $# )); then
        error "$@"
    fi

    # See ya

    exit 1
}

# ◇ Fail with "unknown argument: ARG".
#
# · ARGS
#
#   arg (string)  The unrecognized argument value.

unknownArg() {
    fail "unknown argument: $1"
}

# ◇ Exit, showing the stack if in debug mode: with status 0, or with an error message and status 1. This is how usage
#   functions end, so that 'usage' (help) succeeds and 'usage "unknown argument: x"' fails.
#
# · USAGE
#
#   bye [message [FORMAT|TEXT]...]
#
#   [message] (string)   Error message text; if given, the exit status is 1.
#   [FORMAT] (string)    A show format token; applies to the next [TEXT] arg.
#   [TEXT] (string)      Text to print with the preceding format applied.

bye() {
    local status=0
    if (( $# )); then
        show error literal "$1" "${@:2}"
        status=1
    fi
    debugStack
    exit ${status}
}

# ◇ Print a formatted call stack, optionally preceded by a message.
#
# · USAGE
#
#   stackTrace [message [FORMAT|TEXT]...]
#
#   [message] (string)   Message text.
#   [FORMAT] (string)    A show format token; applies to the next [TEXT] arg.
#   [TEXT] (string)      Text to print with the preceding format applied.

stackTrace() {
    local message=("$@")
    local caller=${FUNCNAME[1]}
    declare -i start=1
    declare -i depth=${#FUNCNAME[@]}
    local function line arrow called script

    (( ${#message[@]} )) && error "$@"
    if (( depth > 2 )); then
        [[ ${caller} == "fail" || ${caller} == "bye" ]] && start=2
    fi

    local i
    for (( i = start; i < depth; i++ )); do
        function="${FUNCNAME[${i}]}"
        line="${ show bold blue "${BASH_LINENO[${i} - 1]}" ;}"
        arrow="${ show cyan "->" ;}"
        called=${FUNCNAME[${i} - 1]}
        script="${ show dim "${BASH_SOURCE[${i}]}" ;}"
        (( i == start )) && function="${ show red "${function}()" ;}" || function="${ show blue "${function}()" ;}"
        builtin echo "   ${function} ${script}:${line} ${arrow} ${called}()"
    done
}

# ◇ Print each line of a piped stream in error color to stderr.
#
# · EXAMPLE
#
#   someCommand 2> >( errorStream )

errorStream() {
    local error
    while read error; do
        local msg; msg=${ show red literal "${error}"; }
        builtin echo "${msg}"
    done
} >&${terminalErrFd}

# ──────────────────────────────────────────────────────────────────────────────
# ARGUMENT FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Parse and handle the common CLI options, help, version and debug, for scripts whose argument parsers were generated
#   by rayvn before 0.6, which call it; parsers generated since handle them themselves, so new code should not. Help
#   and version do not return: help calls your usage() function, which is assumed to exit, as it is when no args
#   remain. Returns the number of args it handled, so call shift $? immediately on return.
#
# · ARGS
#
#   projectName (string)  The project name, used to show the version.
#
# · EXAMPLE
#
#   parseCommonOptions myProject "$@"; shift $?

parseCommonOptions() {
    local projectName=$1; shift
    (( $# )) || usage
    local argCount=$#
    while (( $# > 0 )); do
        case "$1" in
            -h | --help) usage ;;
            -v) projectVersion "${projectName}"; exit 0 ;;
            --version) projectVersion "${projectName}" true; exit 0 ;;
            --debug*) setDebug "$@"; shift $(( $? + 1 )) ;;
            *) break ;;
        esac
    done
    (( $# )) || usage
    return $(( argCount - $# ))
}

# ◇ Check if an argument matches an expected value, setting a result var via nameref.
#
# · ARGS
#
#   argMatch (string)               Expected argument value to match against (e.g. -n).
#   argValue (string)               Actual argument value to test.
#   argResultRef (stringRef)        Name of var to set to result value on match.
#   argNoMatchResultValue (string)  Value to assign when no match.
#   argMatchResultValue (string)    Value to assign when match.
#
# · RETURNS
#
#   0  matched
#   1  not matched
#
# · EXAMPLE
#
#   local flag; parseOptionalArg '-n' "$1" flag 0 1 && shift          # sets flag to 1 and shifts on match, else sets to 0
#   local bool; parseOptionalArg '-n' "$1" bool false true && shift   # sets bool to 'true' and shifts on match, else sets to 'false'

parseOptionalArg() {
    local -n parseOptionalArgRef=$3
    if [[ $2 == "$1" ]]; then
        parseOptionalArgRef="${5:-}"
        return 0
    else
        parseOptionalArgRef="${4:-}"
        return 1
    fi
}

# ◇ Maps a boolean argument to 1 for true, 0 for false so that it can subsequently be tested using (( flag )).
#
# · ARGS
#
#   arg (bool)             The boolean argument: 'true' or 'false' (case in-sensitive), 1 or 0.
#   resultRef (stringRef)  Name of var to set result.
#
# · EXAMPLE
#
#   local doX; booleanAsInteger "$1" doX           # Set doX
#   local doY; booleanAsInteger "${1:-true}" doY   # Set doY with default value.

booleanAsInteger() {
    local -n booleanAsIntegerRef=$2
    if [[ $1 == 1 || ${1,,} == true ]]; then
        booleanAsIntegerRef=1
    elif [[ $1 == 0 || ${1,,} == false ]]; then
        booleanAsIntegerRef=0
    else
        fail "boolean argument required, got: $1"
    fi
}

# ──────────────────────────────────────────────────────────────────────────────
# VARIABLE FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Return 0 if a variable with the given name is defined, including empty or null-value vars.

varDefined() {
    declare -p "$1" &> /dev/null
}

# ◇ Overwrite one or more security sensitive variables with spaces then unset.
#   Handles scalar variables, indexed arrays, and associative arrays (maps).
#
# · ARGS
#
#   varName (stringRef)  Name of a variable to erase; may be repeated, silently ignored if unset.

eraseVars() {
    local varName_ flags_ i_ k_ elemLen_ value_
    while (( $# > 0 )); do
        varName_="$1"
        if declare -p "${varName_}" &> /dev/null; then

            # Only its flags, from a pipe: ${ declare -p ...; } would hold its value, and bash writes what ${ } captures
            # to a file in TMPDIR (on macOS, where that is on disk)

            IFS=' ' read -r _ flags_ _ < <(declare -p "${varName_}")
            if [[ ${flags_} == *a* ]]; then
                local -n eraseVarsRef="${varName_}"
                for i_ in "${!eraseVarsRef[@]}"; do
                    elemLen_="${#eraseVarsRef[${i_}]}"
                    printf -v "${varName_}[${i_}]" '%*s' "${elemLen_}" ''
                done
            elif [[ ${flags_} == *A* ]]; then
                local -n eraseVarsRef="${varName_}"
                for k_ in "${!eraseVarsRef[@]}"; do
                    elemLen_="${#eraseVarsRef[${k_}]}"
                    eraseVarsRef["${k_}"]=${ printf '%*s' "${elemLen_}" ''; }
                done
            else
                value_="${!varName_}"
                printf -v "${varName_}" '%*s' "${#value_}" ''
            fi
            unset "${varName_}"
        fi
        shift
    done
}

# ◇ Register one or more associative arrays (passed by name) for export to child processes.
#   Bash cannot export associative arrays directly; this serializes them into an internal
#   exported variable. When a child process sources rayvn.up, the map(s) will be restored.
#   Needed when a script spawns a child process (e.g. via bash or exec) that sources rayvn.up
#   and calls functions that depend on the map. Not needed for subshells (${ } and $( )),
#   which inherit variables automatically. Call from a library _init function.
#
# · ARGS
#
#   varName (mapRef)  Name of an associative array to register; may be repeated.
#
# · NOTES
#
#   Child processes get the map as it was when registered. After changing it, register it again: that replaces what was
#   registered for it before, here or in a parent process.
#
# · EXAMPLE
#
#   # In 'myproject/mylib' _init_myproject_mylib(),  build a lookup table, then register it so that
#   # child processes launched by the user's script (e.g. bash myOtherScript) see the populated map.
#   declare -gA myLookup=([foo]=1 [bar]=2)
#   exportGlobalMaps myLookup

exportGlobalMaps() {
    [[ -v _rayvnGlobalMaps ]] || declare -gx _rayvnGlobalMaps=''

    while (( $# )); do
        local declaration_; declaration_=${ declare -p "$1"; }
        # Normalize to 'declare -gA varname=(...)' — strips extra flags (-r, -x, -i, etc.)
        # so that _restoreGlobalMaps can use a simple fixed-format regex and eval.
        [[ "${declaration_}" =~ ^declare[[:space:]]+-[a-zA-Z]*A[a-zA-Z]*([[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*)=(.*) ]] \
            || fail "'$1' is not a map (associative array)"

        # Replace what this process or a parent registered for the same map

        local prefix_="declare -gA${BASH_REMATCH[1]}=" value_="${BASH_REMATCH[2]}" line_ kept_=''
        while IFS= read -r line_; do
            [[ -z ${line_} || ${line_} == "${prefix_}"* ]] || kept_+="${line_}"$'\n'
        done <<< "${_rayvnGlobalMaps}"
        _rayvnGlobalMaps="${kept_}${prefix_}${value_}"$'\n'
        shift
    done
}

# ──────────────────────────────────────────────────────────────────────────────
# ASSERTION FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Fail with an error if not running interactively.

assertIsInteractive() {
    (( isInteractive )) || fail "must be run interactively"
}

# ◇ Fail if the given argument is not a positive or negative integer. One with a leading 0 is refused, since bash
#   arithmetic would take it as octal: 030 as 24.

assertInt() {
    [[ $1 =~ ^-?(0|[1-9][0-9]*)$ ]] || fail "'$1' must be a positive or negative integer${ _leadingZeroNote "$1"; }"
}

# ◇ Fail if the given argument is not a positive integer or 0. A leading 0 is refused, as assertInt does.

assertPositiveInt() {
    [[ $1 =~ ^(0|[1-9][0-9]*)$ ]] || fail "'$1' must be a positive integer${ _leadingZeroNote "$1"; }"
}

# ◇ Fail if the given argument is not "true", "false", 1 or 0.

assertBool() {
    [[ $1 == true || $1 == false || $1 == 1 || $1 == 0 ]] || fail "$1 must be boolean: true|false|1|0"
}

# ◇ Fail if the given argument is not a semantic version: MAJOR.MINOR.PATCH with optional
#   pre-release and/or build metadata suffixes (e.g. 1.2.3, 1.2.3-alpha.1, 1.2.3+build.5).

assertVersion() {
    [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]] || \
        fail "$1 must be a semantic version, e.g. 1.2.3"
}

# ◇ Fails if the given path does not exist.

assertFileExists() {
    [[ -e $1 ]] || fail "$1 not found"
}

# ◇ Fail if the given path does not exist or is not a regular file.
#
# · ARGS
#
#   file (string)         Path that must exist and be a regular file.
#   description (string)  Label used in the error message (default: "file").

assertFile() {
    local file="$1"
    local description="${2:-file}"
    assertFileExists "${file}"
    [[ -f $1 ]] || fail "$1 is not an ${description}"
}

# ◇ Fail if the given path does not exist or is not a directory.

assertDirectory() {
    assertFileExists "$1"
    [[ -d $1 ]] || fail "$1 is not a directory"
}

# ◇ Fail if the given value is neither an executable file path nor the name of an executable
#   found on PATH — a path (containing '/') is checked with assertFile plus the executable
#   bit; a bare name is resolved via PATH, which only ever finds executables. Lets a CLI
#   argument accept either a script path (e.g. bin/rayvn) or a plain executable name (e.g.
#   rayvn), matching how projects are named everywhere else.
#
# · ARGS
#
#   value (string)  A file path or bare executable name.

assertExecutable() {
    local value="$1"
    if [[ "${value}" == */* ]]; then
        assertFile "${value}"
        [[ -x "${value}" ]] || fail "$1 is not executable"
    else
        type -P "${value}" &> /dev/null || fail "$1 not found on PATH"
    fi
}

# ◇ Fail if the given path already exists.

assertFileDoesNotExist() {
    [[ ! -e "$1" ]] || fail "$1 already exists"
}

# ◇ Fails if filePath is not located within dirPath, resolving symlinks before checking.
#
# · ARGS
#
#   filePath (string)    Path to verify.
#   dirPath (string)     Directory that must contain filePath.

assertPathWithinDirectory() {
    local filePath=$1
    local dirPath=$2
    local absoluteFile absoluteDir
    absoluteFile=${ realpath "${filePath}" 2> /dev/null;} || fail
    absoluteDir=${ realpath "${dirPath}" 2> /dev/null;} || fail
    [[ "${absoluteFile}" == ${absoluteDir}/* ]] || fail "not within" path "${dirPath}" glue error ":" path "${filePath}"
}

# ◇ Fail if name is not a valid cross-platform filename component.
#
# · ARGS
#
#   name (string)  Filename component to validate (not a full path).
#
# · NOTES
#
#   Rejects: empty string, . .. / control characters <>:"\|?*

assertValidFileName() {
    local name="$1"

    # Reject empty, ".", or ".."
    [[ -z ${name} || ${name} == "." || ${name} == ".." ]] &&
        fail "Invalid filename: '${name}' is reserved or empty"

    # Reject slash
    [[ ${name} == *"/"* ]] &&
        fail "Invalid filename: '${name}' contains forbidden character '/'"

    # Reject control characters
    [[ ${name} =~ [[:cntrl:]] ]] &&
        fail "Invalid filename: '${name}' contains control characters"

    # Reject reserved characters (Windows-unsafe or problematic cross-platform)
    [[ ${name} =~ [\<\>\:\"\\\|\?\*] ]] &&
        fail "Invalid filename: '${name}' contains reserved characters like <>:\"\\|?*"

    return 0
}

# ◇ Fail if the given directory (or PWD) is not within a git repository.
#
# · ARGS
#
#   dir (string)  Directory to check (default: ${PWD}).

assertGitRepo() {
    local dir="${1:-${PWD}}"
    git -C "${dir}" rev-parse --git-dir &> /dev/null || fail "not a git repository:" path "${dir}"
}

# ◇ Run a command and fail if it exits non-zero or produces any stderr output.
#
# · USAGE
#
#   assertCommand [--transform FUNC] [--quiet] [--error MSG] command...
#
#   --transform FUNC (string)  Function name called as FUNC "stderr" to transform stderr before use in failure messages.
#   --quiet                    Suppress stderr content from the failure message.
#   --error MSG (string)       Custom failure message (default: stderr output or generic exit code message).
#   ... (string)               The command and arguments to execute.
#
# · EXAMPLE
#
#   session="${ assertCommand --error "Failed to unlock" bw unlock --raw; }"
#
#   # For pipelines, wrap in eval:
#   assertCommand --transform myStderrTransform --error "Failed" eval 'cmd1 | cmd2 > "${file}"'

assertCommand() {
    local transformFunc='' quiet=0 message=""

    while [[ "$1" == --* ]]; do
        case "$1" in
            --transform) transformFunc="$2"; shift 2 ;;
            --quiet) quiet=1; shift ;;
            --error) message="$2"; shift 2 ;;
            *) break ;;
        esac
    done

    local stderrFile; stderrFile=${ makeTempFile 'stderr-XXXXXX'; }
    "$@" 2> "${stderrFile}"
    local result=$?

    local stderr=""
    if [[ -s "${stderrFile}" ]]; then
        stderr="${ cat "${stderrFile}"; }"
        [[ -n ${transformFunc} ]] && stderr="${ ${transformFunc} "${stderr}"; }"
    fi

    if (( result != 0 )) || [[ -n "${stderr}" ]]; then
        if [[ -n "${message}" ]]; then
            if (( quiet )) || [[ -z "${stderr}" ]]; then
                fail "${message}"
            else
                fail "${message}: ${stderr}"
            fi
        elif [[ -n "${stderr}" ]]; then
            fail "${stderr}"
        else
            fail "command failed with exit code ${result}"
        fi
    fi
}

# ◇ Fail if a variable with the given name is not defined.

assertVarDefined() {
    varDefined "$1" || fail "var $1 not defined"
}

# ──────────────────────────────────────────────────────────────────────────────
# STRING FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Outputs a string with leading and trailing whitespace removed.

trim() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}" # remove leading whitespace
    value="${value%"${value##*[![:space:]]}"}" # remove trailing whitespace
    echo "${value}"
}

# ◇ Outputs a string repeated N times, without a trailing newline.
#
# · ARGS
#
#   str (string)  String to repeat.
#   count (int)   Number of repetitions.

repeat() {
    local str=$1
    local count=$2
    local result
    printf -v result "%*s" "${count}" ""
    result=${result// /"${str}"} # quoted, so that an & is kept
    echo -n "${result}"
}

# ◇ Outputs a string padded to a given width, measuring visible length by stripping ANSI codes.
#
# · ARGS
#
#   string (string)    Target string.
#   width (int)        Minimum visible character width.
#   position (string)  Optional padding side: 'after'/'left' (default), 'before'/'right', or 'center'.

padString() {
    local string="$1"
    local width="$2"
    local position="${3:-after}"

    local strippedString; strippedString=${ stripAnsi "${string}"; }
    local currentLength=${#strippedString}
    local paddingNeeded=$(( width - currentLength ))

    (( paddingNeeded <= 0 )) && echo -n "${string}" && return 0

    case "${position}" in
    before|right) printf '%*s' "${width}" "${string}" ;;
    after|left)   printf '%-*s' "${width}" "${string}" ;;
    center)
        local leftPad=$(( paddingNeeded / 2 ))
        local rightPad=$(( paddingNeeded - leftPad ))
        printf '%*s%s%*s' "${leftPad}" '' "${string}" "${rightPad}" ''
        ;;
    *) fail "Invalid position: ${position}" ;;
    esac
}

# ◇ Outputs a count and a noun, singular only if the count is 1, e.g. '1 item', '3 items', '0 items'.
#
# · USAGE
#
#   plural [-n] count noun [pluralNoun]
#
#   -n                     Output only the noun, e.g. when the count is shown formatted.
#   count (int)            How many.
#   noun (string)          The singular noun.
#   pluralNoun (string)    The plural, if not the noun with an 's' added, e.g. 'entries'.
#
# · EXAMPLE
#
#   echo "Uploaded ${ plural "${count}" attachment; }"   # Uploaded 1 attachment
#   echo "${ plural 2 entry entries; }"                    # 2 entries
#   echo "${ printf "%'d" 1200; } ${ plural -n 1200 breach breaches; }"  # 1,200 breaches

plural() {
    local nounOnly=0
    [[ $1 == -n ]] && { nounOnly=1; shift; }
    local count=$1 noun="$2"
    (( count == 1 )) || noun="${3:-${noun}s}"
    (( nounOnly )) && echo "${noun}" || echo "${count} ${noun}"
}

# ◇ Outputs a string with any ANSI escape sequences removed.

stripAnsi() {
    local text="$1"
    local pattern=$'\e\\[[0-9;]*m'

    # Remove each distinct sequence everywhere at once; strings use only a few, so this loops little and starts no
    # process (unlike gsed, which takes several ms)

    while [[ ${text} =~ ${pattern} ]]; do
        text="${text//"${BASH_REMATCH[0]}"/}"
    done
    printf '%s' "${text}" # not echo, which would take text such as -n as an option
}

# ◇ Return 0 if a string contains ANSI escape sequences, 1 otherwise.

containsAnsi() {
    [[ "$1" =~ $'\e[' ]]
}

# ──────────────────────────────────────────────────────────────────────────────
# ARRAY FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Find the index of a matching element in an array, storing the result in resultRef (-1 if not found).
#
# · ARGS
#
#   match (string)         Match value; prefix with -p for prefix match, -s for suffix match, -r for regex, or -- if the
#                          value could be one of these.
#   arrayRef (arrayRef)    Name of the indexed array to search.
#   resultRef (stringRef)  Name of the variable to store the found index.
#
# · RETURNS
#
#   0  match found
#   1  no match found

indexOf() {
    local regex_=0 match_ prefix_='' suffix_='' i_
    case $1 in
        -p) shift; match_="$1"; suffix_='*' ;;
        -s) shift; match_="$1"; prefix_='*' ;;
        -r) shift; match_="$1"; regex_=1 ;;
        --) shift; match_="$1" ;;
        *) match_="$1"
    esac
    local -n arrayRef_=$2
    local -n resultRef_=$3
    local max_="${#arrayRef_[@]}"
    for (( i_=0; i_ < max_; i_++ )); do
        if (( regex_ )); then
            if [[ ${arrayRef_[i_]} =~ ${match_} ]]; then
                resultRef_=${i_}; return 0
            fi
        else
            if [[ ${arrayRef_[i_]} == ${prefix_}"${match_}"${suffix_} ]]; then
                resultRef_=${i_}; return 0
            fi
        fi
    done
    resultRef_=-1; return 1
}

# ◇ Return 0 if item is a member of an array, 1 otherwise.
#
# · ARGS
#
#   item (string)        Value to search for: any text, matched exactly, also if it starts with '-'.
#   arrayRef (arrayRef)  Name of the indexed array to search.

memberOf() {
    local index_
    indexOf -- "$1" "$2" index_
}

# ◇ Outputs the length of the longest element in an array.
#
# · ARGS
#
#   arrayRef (arrayRef)  Name of the indexed array to measure.

maxArrayElementLength() {
    local -n arrayRef_="$1"
    local max_=0 len_ element_
    for element_ in "${arrayRef_[@]}"; do
        len_="${#element_}"
        (( len_ > max_ )) && max_=${len_}
    done
    echo -n "${max_}"
}

# ◇ Copy all key-value pairs from one associative array to another.
#
# · ARGS
#
#   src (mapRef)   Name of the source map.
#   dest (mapRef)  Name of the destination map (must already be declared with -A).

copyMap() {
    local -n srcRef_="$1"
    local -n destRef_="$2"
    local key_
    for key_ in "${!srcRef_[@]}"; do
        destRef_[${key_}]="${srcRef_[${key_}]}"
    done
}

# ──────────────────────────────────────────────────────────────────────────────
# NUMBER & RANDOM VALUE FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Outputs the number of decimal digits needed to represent integers up to maxValue.
#
# · ARGS
#
#   maxValue (int)    Largest value to represent; must be a positive integer.
#   startValue (int)  Index base: 0 (zero-indexed, default) or 1 (one-indexed).

numericPlaces() {
    local maxValue="$1"
    local startValue="${2:-0}"

    [[ -z "${maxValue}" ]] && fail "numericPlaces: max value required"
    (( maxValue == 0 )) && fail "numericPlaces: max value must be at least 1"
    [[ ! "${maxValue}" =~ ^[0-9]+$ ]] && fail "numericPlaces: max value must be a positive integer"
    [[ ! "${startValue}" =~ ^[0-1]$ ]] && fail "numericPlaces: start value must be 0 or 1"
    local maxValue=$(( maxValue + (startValue - 1) )) # adjust count by -1 if startValue == 0 and by 0 if startValue == 1
    echo "${#maxValue}" # return count of digits
}

# ◇ Outputs a number right-aligned, with leading spaces, in a field of at least the given width.
#
# · ARGS
#
#   number (int)  Number to output.
#   places (int)  Minimum field width (default: 1).

padNumber() {
    local number="$1"
    local places=${2:-1}
    printf '%*s' "${places}" "${number}"
}

# ◇ Set a variable to a random integer, optionally capped at maxValue (inclusive).
#
# · ARGS
#
#   intResult (stringRef)  Variable to receive the result.
#   maxValue (int)         Optional inclusive upper bound; omits for full SRANDOM range.

randomInteger() {
    local -n randomIntegerRef=$1
    if (( ${2:-0} )); then
        randomIntegerRef=$(( SRANDOM % ($2 + 1) ))
    else
        randomIntegerRef="${SRANDOM}"
    fi
}

# ◇ Set a random hex character (0–9, a–f) via nameref.
#
# · ARGS
#
#   resultRef (stringRef)  Name of the variable to receive the result.

randomHexChar() {
    local -n randomHexCharRef=$1
    randomHexCharRef=${_hexChars[SRANDOM % 16]}
}

# ◇ Generate a random hex string of count characters, stored via nameref.
#
# · ARGS
#
#   count (int)            Number of hex characters to generate.
#   resultRef (stringRef)  Name of the variable to receive the result.

randomHexString() {
    local -n randomHexStringRef=$2
    randomHexStringRef="${| _randomHexString "$1"; }"
}

# ◇ Replace every occurrence of a placeholder character in a string with random hex chars, in-place.
#
# · ARGS
#
#   replaceChar (string)    The placeholder character to replace.
#   replaceRef (stringRef)  Name of the variable to modify in-place.
#
# · EXAMPLE
#
#   myStr="XXXX-XXXX"
#   replaceRandomHex "X" myStr  # myStr becomes e.g. "3a7f-c209"

replaceRandomHex() {
    local -n replaceRandomHexRef=$2
    local text_="${replaceRandomHexRef}" # read here, as within ${| } the caller's REPLY is hidden
    replaceRandomHexRef="${| _replaceRandomHex "$1" "${text_}"; }"
}

# ──────────────────────────────────────────────────────────────────────────────
# TIME FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Outputs the current timestamp as a sortable string: YYYY-MM-DD_HH.MM.SS_TZ
#
# · ARGS
#
#   timeZone (string)  Optional time zone: 'local' (the system time zone), 'UTC', or a zone name such as
#                      'America/Los_Angeles' (default: UTC). Fails for an unknown zone name, rather than silently using
#                      UTC as date does (e.g. for an abbreviation such as 'PDT').

timeStamp() {
    local timeZone="${1:-UTC}"
    local format='+%Y-%m-%d_%H.%M.%S_%Z'
    if [[ ${timeZone} == local ]]; then
        date "${format}"
        return
    fi
    if [[ ${timeZone} != UTC ]]; then
        local zoneInfoDir="${TZDIR:-/usr/share/zoneinfo}"
        [[ ! -d ${zoneInfoDir} || -f ${zoneInfoDir}/${timeZone} ]] || \
            fail "unknown time zone: '${timeZone}' (use 'local', 'UTC' or a name such as 'America/Los_Angeles')"
    fi
    TZ="${timeZone}" date "${format}"
}

# ◇ Outputs the current epoch time with microsecond precision via EPOCHREALTIME.

epochSeconds() {
    echo "${EPOCHREALTIME}"
}

# ◇ Outputs elapsed seconds since a previously captured EPOCHREALTIME value (6 decimal places).
#
# · ARGS
#
#   startTime (string)  Value previously captured from EPOCHREALTIME.

elapsedEpochSeconds() {
    local startTime="$1"
    echo "${ gawk "BEGIN {printf \"%.6f\", ${EPOCHREALTIME} - ${startTime}}"; }"
}

# ──────────────────────────────────────────────────────────────────────────────
# FILE SYSTEM FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Execute a command with umask 0022 (files readable by all, writable only by owner).

withDefaultUmask() {
    withUmask 0022 "$@"
}

# ◇ Execute a command with a temporary umask, restoring the original afterward.
#
# · ARGS
#
#   newUmask (string)  Umask to set for the duration (e.g. 0022, 0077).
#   command (string)   Command and arguments to execute.

withUmask() {
    local newUmask="$1"
    local oldUmask status
    shift

    # Save umask and set to new

    oldUmask="${ umask; }"
    umask "${newUmask}"

    # execute the command and save the status

    "$@"
    status=$?

    # Restore the original umask and return command status
    umask "${oldUmask}"
    return "${status}"
}

# ◇ Outputs the path to a binary, or fails with an optional custom error message if not found.
#
# · ARGS
#
#   name (string)    Name of the binary to locate in PATH.
#   errMsg (string)  Error message if not found; defaults to "'${name}' not found".

binaryPath() {
    local name="$1"
    local errMsg="${2:-"'${name}' not found"}"
    type -p "${name}" || fail "${errMsg}"
}

# ◇ Outputs the session temp directory path, optionally appended with a file name. Does not create the file or dir.
#
# · USAGE
#
#   tempDirPath [-r] [fileName]
#
#   -r                   Replace 'X' chars in fileName with random hex chars, or generate an 8-char hex name if
#                        fileName is omitted. Ensures that no name collisions occur, regenerating name up to 16
#                        times if required.
#   fileName (string)    Optional file name to append to the temp dir path.

tempDirPath() {
    _ensureRayvnTempDir || fail "could not create a temp directory"
    if [[ $1 == '-r' ]]; then
        shift
        local template="${1:-}" fileName i
        for i in {0..15}; do
            fileName="${template}"
            if [[ -n "${template}" ]]; then
                replaceRandomHex X fileName
            else
                randomHexString 8 fileName
            fi
            if [[ ! -e "${_rayvnTempDir}/${fileName}" ]]; then
                echo "${_rayvnTempDir}/${fileName}"
                return 0
            fi
        done
        fail "could not create unique random path in the session temp directory"

    elif [[ -n "$1" ]]; then
        echo "${_rayvnTempDir}/$1"
    else
        echo "${_rayvnTempDir}"
    fi
}

# ◇ Runs a command and stores its output, without trailing newlines, in a variable, like var="${ command; }", but without
#   writing it to a file. Use it when the output is or contains a secret: bash 5.3 keeps what ${ } captures in an unnamed
#   file in TMPDIR, which is on disk on macOS.
#
# · ARGS
#
#   resultVar (stringRef)  Name of the variable to receive the output.
#   command (string)       The command or function to run. For a pipeline, write a function.
#   [arg...]               Its arguments.
#
# · NOTES
#
#   Returns the command's status.
#
#   The command runs in a subshell, so variables it sets are lost, and if it fails with fail(), the caller must check the
#   status. Do not pass secrets to external commands as arguments, where other processes can see them.
#
# · EXAMPLE
#
#   captureSecret passphrase phraze --words 5 || fail

captureSecret() {
    local -n captureSecretRef=$1
    captureSecretRef="$("${@:2}")" # lint-ok ($( ) uses a pipe)
}

# ◇ Creates a unique temp file in the session temp dir, outputting its path.
#
# · ARGS
#
#   fileName (string)  Optional; see tempDirPath -r.

makeTempFile() {
    local filePath; filePath=${ tempDirPath -r "$1"; }
    touch "${filePath}"
    chmod 600 "${filePath}"
    echo "${filePath}"
}

# ◇ Creates a unique named pipe (FIFO) in the session temp dir, outputting its path.
#
# · ARGS
#
#   fileName (string)  Optional; see tempDirPath -r.

makeTempFifo() {
    local fifoPath; fifoPath=${ tempDirPath -r "$1"; }
    mkfifo -m 600 "${fifoPath}" || fail "could not create fifo:" path "${fifoPath}"
    echo "${fifoPath}"
}

# ◇ Create a unique temp directory in the session temp directory, outputting its path.
#
# · ARGS
#
#   dirName (string)  Optional; see tempDirPath -r.

makeTempDir() {
    local dirPath; dirPath=${ tempDirPath -r "$1"; }
    mkdir "${dirPath}" || fail "could not create directory:" path "${dirPath}"
    chmod 700 "${dirPath}"
    echo "${dirPath}"
}

# ◇ Create a unique temp directory backed by RAM when possible, storing the path in dirRef.
#
# · ARGS
#
#   dirRef (stringRef)          Variable to receive the directory path.
#   isRamBackedRef (stringRef)  Optional variable name; receives 1 if RAM-backed, 0 if disk-backed (default temp).
#   sizeMb (int)                Optional space needed in MB (default: 64), which is also the size of an hdiutil RAM disk.
#
# · NOTES
#
#   Strategy, in order of preference:
#     1. Existing tmpfs/shm (set by rayvn-tmp or Linux /dev/shm), if sizeMb is free there: zero overhead.
#     2. hdiutil RAM disk (macOS only, no sudo required): well under a second to format and mount. It is APFS, which
#        keeps file names as given, and at least 8 MB. It is mounted in the session temp directory, where no other user
#        can reach it, and detached when the process (or subshell) that made it exits, or, if that was killed, when the
#        next rayvn program starts. Making it is given 30 seconds a step; if a step takes longer, 3. is used.
#     3. A directory on disk: no overhead, but not RAM-backed; isRamBackedRef receives 0.
#
#   Callers that require RAM-backing (e.g. to ensure sensitive data never touches disk) should
#   check isRamBackedRef and warn or abort when it is 0. rayvnTest_NoRamTemp skips 1 and 2, so that
#   callers' handling of disk-backed storage can be tried and tested.

makeSecureTempDir() {
    local -n resultDirRef_=$1
    local isRamBackedVar_=${2:-}
    local dirSizeMb_="${3:-64}"
    local resultDir_='' isRamBacked_=0

    if [[ -n ${rayvnTest_NoRamTemp:-} ]]; then
        : # to try or test what happens without RAM-backed storage

    elif _sessionIsInRam && (( ${ _availableMb "${_secureTempBase}"; } >= dirSizeMb_ )); then
        resultDir_=${ makeTempDir; }
        isRamBacked_=1

    elif (( onMacOS )) && _makeRamDisk ${dirSizeMb_} resultDir_; then
        isRamBacked_=1

    elif _sessionIsInRam; then
        resultDir_=${ _makeDiskTempDir; } || fail # not in the session directory, which has too little space
    fi

    # Fallback to regular temp directory
    if [[ -z ${resultDir_} ]]; then
        resultDir_=${ makeTempDir; }
    fi

    resultDirRef_="${resultDir_}"
    if [[ -n ${isRamBackedVar_} ]]; then
        local -n isRamBackedRef_=${isRamBackedVar_}
        isRamBackedRef_=${isRamBacked_}
    fi
}

# ◇ Outputs why makeSecureTempDir did not use RAM-backed storage, if that is because too little of it is free, as a phrase
#   to put in parentheses, e.g. 'it needs 164 MB, but only 64 MB is free in /dev/shm'. Outputs nothing otherwise.
#
# · ARGS
#
#   sizeMb (int)  Optional space needed in MB, as given to makeSecureTempDir (default: 64).

secureTempShortage() {
    local neededMb="${1:-64}" freeMb
    [[ -n ${_secureTempBase} && -z ${rayvnTest_NoRamTemp:-} ]] || return 0
    freeMb="${ _availableMb "${_secureTempBase}"; }"
    [[ ${freeMb} =~ ^[0-9]+$ ]] && (( freeMb < neededMb )) || return 0
    echo "it needs ${neededMb} MB, but only ${freeMb} MB is free in ${_secureTempBase}"
}

# ◇ After a warning that makeSecureTempDir did not use RAM-backed storage, says on stderr, once, that 'rayvn-tmp install'
#   would avoid that. Says nothing where it would not: on Linux, if it is installed already, if more space was needed than it
#   provides, or with Nix, which does not put rayvn-tmp on the user's PATH.
#
# · ARGS
#
#   sizeMb (int)  Optional space needed in MB, as given to makeSecureTempDir (default: 64).

showSecureTempAdvice() {
    local neededMb="${1:-64}"
    (( onMacOS && ! inNix && neededMb <= 1000 )) && [[ -z ${_secureTempBase} && -z ${_secureTempAdvised:-} ]] || return 0
    command -v rayvn-tmp > /dev/null || return 0
    declare -g _secureTempAdvised=1
    show "To avoid this, run" bold blue "rayvn-tmp install" "once. It sets aside storage in memory each time your Mac" \
         "starts, so" nl "it needs an administrator's password." >&2
}

# ◇ Outputs the config directory path for the current or specified project, creating it if needed,
#   optionally joined with fileName.
#
# · ARGS
#
#   -p PROJECT (string)  Specify project name (default: ${currentProjectName})
#   fileName (string)    Optional name of a file to append to the config dir path.

configDirPath() {
    local projectName="${currentProjectName}"
    [[ $1 == '-p' ]] && { projectName="$2"; shift 2; }
    local fileName="${1:-}"
    local configDir="${_systemConfigDir}/${projectName}"

    # Make sure we create the directory if needed. Do it only once by using a global variable

    local configVarName="_${projectName//[^a-zA-Z0-9_]/_}ConfigDir" # convert non-identifier chars to underscores
    local -n configRef="${configVarName}"
    if [[ -z ${configRef:-} ]]; then
        configRef="${configDir}"
        withUmask 0077 ensureDir "${configDir}"
    fi

    # Return the path

    [[ -n ${fileName} ]] && echo "${configDir}/${fileName}" || echo "${configDir}"
}

# ◇ Create directory if it does not already exist.

ensureDir() {
    local dir="$1"
    if [[ ! -d ${dir} ]]; then
        makeDir "${dir}" > /dev/null
    fi
}

# ◇ Create a directory (and any missing parents), outputting the final path.
#
# · ARGS
#
#   dir (string)     Base directory path.
#   subDir (string)  Optional subdirectory to append before creating.

makeDir() {
    local dir="$1"
    local subDir="${2:-}"
    [[ -z ${subDir} ]] || dir="${dir}/${subDir}"
    mkdir -p "${dir}" || fail "could not create directory" path "${dir}"
    echo "${dir}"
}

# ◇ Outputs the directory component of a path, equivalent to dirname.

dirName() {
    local path=${1%/}
    echo "${path%/*}"
}

# ◇ Outputs the final component of a path, equivalent to basename.

baseName() {
    local path=${1%/}
    echo "${path##*/}"
}

# ◇ Outputs a path with the home directory prefix replaced by '~'. If the home directory's path has a symlink in it, a path
#   in which that is resolved, as by realpath, is recognized too.

tildePath() {
    local home="${HOME}"
    [[ $1 == /* && $1 != "${home}" && $1 != "${home}"/* ]] && { _setResolvedHome; home="${_resolvedHome}"; }
    if [[ -n ${home} && ${home} != / && ( $1 == "${home}" || $1 == "${home}"/* ) ]]; then
        echo "~${1#"${home}"}"
    else
        echo "$1"
    fi
}

# ◇ Read the entire contents of a file into a variable, without forking a subprocess.
#   Trailing newlines are stripped, matching command substitution behavior. Fails if the file does not exist or cannot
#   be read. For text only: reading stops at the first NUL byte.
#
# · USAGE
#
#   readFile [-p] file resultVar
#
#   -p                     Preserve trailing newlines instead of stripping them.
#   file (file)            Path to the file to read.
#   resultVar (stringRef)  Name of variable to receive the file contents.

readFile() {
    local preserve_=0
    [[ $1 == -p ]] && { preserve_=1; shift; }
    assertFile "$1"
    [[ -r $1 ]] || fail "could not read" path "$1"
    local -n readFileRef=$2
    IFS= read -r -d '' readFileRef < "$1" || true
    if (( ! preserve_ )); then
        while [[ "${readFileRef}" == *$'\n' ]]; do
            readFileRef="${readFileRef%$'\n'}"
        done
    fi
}

# ◇ Set a nameref variable to the realpath of a file, failing if the path is not a regular file.
#
# · ARGS
#
#   resultVar (stringRef)  Name of variable to receive the resolved file path.
#   filePath (string)      Path to the file (must exist and be a regular file).
#   description (string)   Label used in error messages.

setFileVar() {
    local -n setFileVarRef=$1
    setFileVarRef="${| _existingPath "$2" "$3" false; }"
}

# ◇ Set a nameref variable to the realpath of a directory, failing if the path is not a directory.
#
# · ARGS
#
#   resultVar (stringRef)  Name of variable to receive the resolved directory path.
#   dirPath (string)       Path to the directory (must exist and be a directory).
#   description (string)   Label used in error messages.

setDirVar() {
    local -n setDirVarRef=$1
    setDirVarRef="${| _existingPath "$2" "$3" true; }"
}

# ──────────────────────────────────────────────────────────────────────────────
# PROCESS FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Push a new value onto the IFS stack and set IFS to that value.
#   Use popIFS to restore the previous value.
#
# · ARGS
#
#   newIFS (string)  The new IFS value.
#
# · EXAMPLE
#
#   pushIFS $'\n'
#   for item in ${list}; do ...
#   popIFS

pushIFS() {
    [[ -v IFS ]] && _ifsStack+=("${IFS}") || _ifsStack+=("${_ifsUnset}")
    IFS="$1"
}

# ◇ Pop a previously pushed IFS value, restoring IFS to its prior state.
#
# · EXAMPLE
#
#   pushIFS $'\n'
#   popIFS

popIFS() {
    (( ${#_ifsStack[@]} )) || invalidArgs "IFS stack underflow"
    local saved="${_ifsStack[-1]}"
    unset '_ifsStack[-1]'
    [[ "${saved}" == "${_ifsUnset}" ]] && unset IFS || IFS="${saved}"
}

# ◇ Register a shell command to be executed at exit, in registration order; with --last, after all the others (in
#   registration order among those), e.g. to close a log that the others may still write to.
#
# · USAGE
#
#   addExitHandler [--last] [--main] command
#
#   --last              Run it after the handlers registered without --last.
#   --main              Run it in the main shell rather than in a subshell (see NOTES). It must not exit or fail.
#   command (string)    The command to run.
#
# · NOTES
#
#   Each command runs in a subshell, so that if it fails or exits, the handlers after it still run, the session's temp
#   files are still removed, and the program's exit status is kept. It sees the program's variables, but cannot change
#   them for a later handler, nor its file descriptors: one that must do so needs --main, as does one that compares
#   BASHPID. Handlers cannot use spinners, which have already been stopped, and run with INT, TERM and HUP ignored, so
#   that a second ctrl-c does not cut the cleanup short: they should not wait for long.

addExitHandler() {
    local last=0 mode=sub
    while (( $# > 1 )); do
        case "$1" in
            --last) last=1 ;;
            --main) mode=main ;;
            *) invalidArgs "unknown option: $1" ;;
        esac
        shift
    done
    if (( last )); then
        _rayvnLastExitTasks+=("${mode} $1")
    else
        _rayvnExitTasks+=("${mode} $1")
    fi
}

# ◇ Execute a command with rayvn internal variables unset, simulating a clean environment.

executeClean() {
    env "${_unsetVars[@]}" "$@"
}

# ◇ Enable debug mode.
#
# · USAGE
#
#   setDebug [OPTIONS]
#
#   --debug                   Enable debug, write output to log file and show on exit.
#   --debug-new               Enable debug, clear log file, write output to log file and show on exit.
#   --debug-out               Enable debug, write output to the current terminal.
#   --debug-tty TTY (string)  Enable debug, write output to the specified TTY (e.g., /dev/ttys001).
#   --debug-tty .   (string)  Enable debug, write output to the TTY path read from ~/.debug.tty.

setDebug() {
    local options=() extraShift=0 args=("$1")
    case "$1" in
        --debug)     options=('--showLogOnExit') ;;
        --debug-new) options=('--clearLog' '--showLogOnExit') ;;
        --debug-out) options=('--tty'); (( isInteractive )) && options+=("${ tty; }") || options+=("${terminal}") ;;
        --debug-tty) shift; options=('--tty' "$1"); args+=("$1"); extraShift=1 ;;
        --debug*) fail "unknown debug option: $1" ;;
    esac
    if (( ${#options[@]} )); then
        require 'rayvn/debug'
        _setDebug "${options[@]}"
        declare -ga debugArgs=("${args[@]}")
    fi
    return ${extraShift}
}

# namespace-skip-start: placeholder stubs replaced by rayvn/debug when debug mode is enabled.
debug() { :; }

debugEnabled() { return 0; }

debugDir() { :; }

debugBinary() { :; }

debugVar() { :; }

debugVars() { :; }

debugVarIsSet() { :; }

debugVarIsNotSet() { :; }

debugFile() { :; }

debugJson() { :; }

debugStack() { :; }

debugTraceOn() { :; }

debugTraceOff() { :; }

debugEscapes() { :; }

debugEnvironment() { :; }

debugFileDescriptors() { :; }
# namespace-skip-end

# ──────────────────────────────────────────────────────────────────────────────
# ENVIRONMENT FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# ◇ Outputs the version string for a rayvn project, reading its rayvn.pkg file.
#
# · ARGS
#
#   projectName (string)  Name of the project (e.g. 'rayvn', 'valt').
#   verbose (string)      If non-empty, appends the release date, or "development", and the commit, if known: that a Nix
#                         build was made from, or that is checked out.

projectVersion() {
    local projectName="$1"
    local verbose="${2:-}"
    _addRayvnProject "${projectName}"

    local -n projectHomeRef="${projectName//-/_}Home"
    local pkgFile="${projectHomeRef}/rayvn.pkg"
    assertFileExists "${pkgFile}"
    (
        require 'rayvn/config'
        sourceConfigFile "${pkgFile}" project
        local description=''
        if [[ -n ${verbose} ]]; then
            local commit="${projectBuildRev:-}" commitDate="${projectBuildDate:-}"
            if [[ -z ${commit} && -e ${projectHomeRef}/.git ]]; then
                read -r commit commitDate < <(git -C "${projectHomeRef}" log -1 --format='%h %cs' 2> /dev/null)
            fi
            if [[ -n ${projectReleaseDate} ]]; then
                description=" (released ${projectReleaseDate}${commit:+, commit ${commit}})"
            else
                description=" (development${commit:+, commit ${commit}${commitDate:+ of ${commitDate}}})"
            fi
        fi
        show bold "${projectName}" "${projectVersion}${description}"
    )
}

# ◇ Set the named associative array to the rayvn projects found from the PATH, as each project's name to the directory
#   holding its rayvn.pkg and lib. A project is found from a PATH directory DIR as a checkout (DIR/../rayvn.pkg) or as
#   installed by Homebrew or Nix (DIR/../share/NAME/rayvn.pkg). One found more than once keeps the first, as the PATH
#   would find its command.
#
# · USAGE
#
#   listRayvnProjects [-c] projectsRef
#
#   -c                    Only checkouts, not installed projects.
#   projectsRef (mapRef)  The associative array to set.
#
# · EXAMPLE
#
#   local -A projects=()
#   listRayvnProjects projects
#   for name in "${!projects[@]}"; do echo "${name}: ${projects[${name}]}"; done

listRayvnProjects() {
    local checkoutsOnly_=0
    [[ $1 == -c ]] && { checkoutsOnly_=1; shift; }
    local -n projectsRef_=$1
    projectsRef_=()
    local dir_ pkg_ root_ name_ line_
    local -a dirs_ pkgs_; IFS=':' read -ra dirs_ <<< "${PATH}"
    for dir_ in "${dirs_[@]}"; do # in bash alone, as PATH may be any directories
        [[ -n ${dir_} && -d ${dir_} ]] || continue
        pkgs_=("${dir_}/../rayvn.pkg")
        (( checkoutsOnly_ )) || pkgs_+=("${dir_}/../share/"*/rayvn.pkg)
        for pkg_ in "${pkgs_[@]}"; do
            [[ -f ${pkg_} ]] || continue
            root_="${ ( cd "${pkg_%/*}" && pwd -P ); }" || continue # a subshell, so the cd stays there
            name_=''
            while IFS= read -r line_; do
                [[ ${line_} =~ ^projectName=[\'\"]?([^\'\"]*) ]] && { name_="${BASH_REMATCH[1]}"; break; }
            done < "${pkg_}"
            [[ -n ${name_} ]] || name_="${root_##*/}"
            [[ ${name_} =~ ^[a-z][a-z0-9-]*$ ]] || continue
            [[ -v projectsRef_[${name_}] ]] || projectsRef_[${name_}]="${root_}"
        done
    done
    return 0
}

# ◇ Outputs your downloads directory, where browsers and file transfers put files (it may not exist): on macOS,
#   ~/Downloads; on Linux, XDG_DOWNLOAD_DIR, from the environment or else from ~/.config/user-dirs.dirs, where desktops
#   set it (e.g. with a name in your language), and otherwise ~/Downloads. The file is read, never run.

downloadsDir() {
    local dir=''
    if [[ ${OSTYPE} != darwin* ]]; then
        dir="${XDG_DOWNLOAD_DIR:-}"
        local file="${XDG_CONFIG_HOME:-${HOME}/.config}/user-dirs.dirs" line
        if [[ -z ${dir} && -f ${file} ]]; then
            while IFS= read -r line; do
                [[ ${line} =~ ^[[:space:]]*XDG_DOWNLOAD_DIR=\"(.*)\"[[:space:]]*$ ]] && { dir="${BASH_REMATCH[1]}"; break; }
            done < "${file}"
        fi
        dir="${dir/#\$\{HOME\}/"${HOME}"}"
        dir="${dir/#\$HOME/"${HOME}"}"
        dir="${dir%/}"
        [[ ${dir} == /* && ${dir} != "${HOME%/}" ]] || dir='' # not a path, or the home directory, which turns it off
    fi
    echo "${dir:-${HOME}/Downloads}"
}

# ◇ Succeeds if a URL or file can be opened for the user to see (see openUrl): not in an SSH session, where it would
#   open on the remote machine's screen if anywhere, and on Linux only with a graphical display and xdg-open. Setting
#   rayvnTest_NoDisplay makes it fail, as without a display.

canOpenUrls() {
    [[ -n ${rayvnTest_NoDisplay:-} ]] && return 1 # to try or test what happens without a display
    [[ -n ${SSH_CONNECTION:-} || -n ${SSH_TTY:-} ]] && return 1
    case "${OSTYPE}" in
        darwin*) return 0 ;;
        linux*) [[ -n ${DISPLAY:-} || -n ${WAYLAND_DISPLAY:-} ]] && command -v xdg-open > /dev/null 2>&1 ;;
        *) return 1 ;;
    esac
}

# ◇ Open a URL in the default browser (macOS: open, Linux: xdg-open). Fails if it cannot be opened for the user to see
#   (see canOpenUrls), e.g. in an SSH session.
#
# · ARGS
#
#   url (string)  The URL to open.

openUrl() {
    local url="$1"
    canOpenUrls || fail "cannot open ${url} here: there is no display to show it on (e.g. in an SSH session)"

    case "${OSTYPE}" in
        darwin*)
            open "${url}" || fail "failed to open URL"
            ;;
        linux*)
            if command -v xdg-open > /dev/null 2>&1; then
                xdg-open "${url}" || fail "failed to open URL"
            else
                fail "xdg-open not found - install xdg-utils package"
            fi
            ;;
        *)
            fail "unsupported operating system: ${OSTYPE}"
            ;;
    esac
}


# ──────────────────────────────────────────────────────────────────────────────
# COMPATIBILITY FUNCTIONS
# ──────────────────────────────────────────────────────────────────────────────

# The old names of functions renamed in rayvn 0.7, for scripts released before it (e.g. valt 0.4.0 and wardn 0.3.0,
# whose generated parsers call option), which Homebrew may run with a newer rayvn. New code uses the new names.

# ◇ Deprecated: the name of showOption before rayvn 0.7. Use showOption.

option() { showOption "$@"; }

# ◇ Deprecated: the name of showHeader before rayvn 0.7. Use showHeader.

header() { showHeader "$@"; }

# ◇ Deprecated: the name of showList before rayvn 0.7. Use showList.

printList() { showList "$@"; }

# ◇ Deprecated: the name of padNumber before rayvn 0.7. Use padNumber.

printNumber() { padNumber "$@"; }

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/core' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

# Sets LC_ALL to the first of the given locales that is a UTF-8 one and that the system has. Returns 1, leaving it as it
# was, if there is none. Args: locale...

_setLocale() {
    local previous="${LC_ALL:-}" char=$'\xc3\xa9' name
    for name in "$@"; do
        [[ ${name,,} == *utf-8* || ${name,,} == *utf8* ]] || continue
        LC_ALL=C # kept by bash, with a warning, if it cannot set the locale
        { LC_ALL="${name}"; } 2> /dev/null
        (( ${#char} == 1 )) && return 0
    done
    { LC_ALL="${previous}"; } 2> /dev/null
    [[ -n ${previous} ]] || unset LC_ALL
    return 1
}

_init_rayvn_core() {

    # Ensure we are being invoked from rayvn.up

    if ! (( onMacOS || onLinux )); then
        echo -e "\033[0;31m🔺 Run 'source rayvn.up' to initialize rayvn\033[0m"; exit 1
    fi

    # Restrict file creation permissions to owner only

    umask 0077

    # IFS stack for pushIFS/popIFS

    declare -ga _ifsStack=()
    declare -gr _ifsUnset=$'\x01'

    # Name of a function to delegate to instead of the default fail() behavior (see fail())

    declare -g _failHandler=''

    # Setup exit handling

    declare -g _rayvnExitTasks=() # MODE COMMAND, where MODE is sub or main (see addExitHandler)
    declare -g _rayvnLastExitTasks=() # run after those (see addExitHandler --last)
    trap '_onRayvnExit' EXIT
    if [[ $- != *i* ]]; then # a script; in a shell rayvn was sourced into, signals do what the shell does (ctrl-c
                             # cancels the command line, rather than exiting the shell)
        trap '_onRayvnTerm' TERM
        trap '_onRayvnHup' HUP
        trap '_onRayvnInt' INT
    fi

    # Try to ensure UTF-8: with en_US.UTF-8, or if the system lacks it (e.g. a container), C.UTF-8 or the user's own locale

    if _setLocale en_US.UTF-8 C.UTF-8 "${LC_ALL:-}" "${LC_CTYPE:-}" "${LANG:-}"; then
        declare -grx LC_ALL LANG="${LC_ALL}"
        unset LANGUAGE # on Linux it would still choose the language of messages, including those that programs match
        declare -gr _hasUTF8=1
    else
        echo "Warning: UTF-8 locale not detected. Unicode may not render correctly." >&2
        declare -gr _hasUTF8=0
    fi

    # We need to set ${terminal} so that it can be used as a redirect.
    # Are stdout and stderr both terminals AND the NonInteractive flag is not set?

    if [[ -t 1 && -t 2 ]] && (( ! rayvnTest_NonInteractive )); then

        # Yes, so set terminal to the tty and remember that we are interactive

        declare -gr terminal="/dev/tty"
        declare -gr terminalErr="/dev/tty"
        declare -gri isInteractive=1

        # Determine the # of bits of color supported

        local bits=0
        if [[ -z "${NO_COLOR}" ]]; then
            if [[ "${COLORTERM}" == "truecolor" ]] || [[ "${COLORTERM}" == "24bit" ]]; then
                bits=24
            elif [[ "${TERM_PROGRAM}" =~ ^(iTerm\.app|vscode|Hyper|WezTerm|Alacritty|Kitty)$ ]]; then
                bits=24
            elif [[ "${TERM}" =~ 256col ]]; then
                bits=8
            elif [[ "${TERM_PROGRAM}" == "Apple_Terminal" ]]; then
                bits=8
            elif [[ "${TERM}" =~ color ]]; then
                bits=4
            fi
        fi
        declare -gri terminalColorBits=${bits}

    else

        # No. Discard terminal output in non-interactive mode.

        declare -gr terminal="/dev/null"
        declare -gr terminalErr="/dev/stderr"
        declare -gri isInteractive=0

        # Turn off colors unless the test flag is set

        if (( rayvnTest_Force24BitColor )); then
            declare -gri terminalColorBits=24
        else
            declare -gri terminalColorBits=0
        fi
    fi

    # Open a pre-allocated fd for terminal I/O to avoid per-write open/close overhead

    exec {ttyFd}<> "${terminal}"
    declare -gr ttyFd

    # The terminal itself, for prompts (see withTerminal in 'rayvn/terminal') and its modes, which are needed even when
    # output is redirected (e.g. 'program > file'). Empty if there is none, e.g. in a cron job.

    declare -g _terminalFd=''
    if (( rayvnTest_NonInteractive )) || ! { exec {_terminalFd}<> /dev/tty; } 2> /dev/null; then
        _terminalFd=''
    fi
    declare -gr _terminalFd
    declare -g _savedTerminalModes='' # see _setTerminalModes
    declare -g _startTerminalModes='' # see _onRayvnInt
    declare -g _exitTerminalModes=''  # see _restoreTerminalOnSignal
    (( isInteractive )) && [[ -n ${_terminalFd} ]] && _startTerminalModes="${ stty -g <&${_terminalFd} 2> /dev/null; }"

    # Write error output with >&${terminalErrFd}, not to ${terminalErr}: the terminal when interactive, else fd 2. On
    # Linux, opening /dev/stderr reopens the file stderr is redirected to, with its own position, so output written to
    # it and to stdout can overwrite each other (on macOS it only duplicates the descriptor); fd 2 follows any later
    # redirection.

    if (( isInteractive )); then
        declare -gri terminalErrFd=${ttyFd}
    else
        declare -gri terminalErrFd=2
    fi

    exec {stdinFd}<&0
    declare -gr stdinFd

    # Misc global vars and constants

    declare -gi _debug=0
    declare -gr _checkMark='✔' # U+2714 Check mark
    declare -gr _crossMark='✘' # U+2718 Heavy ballot X
    declare -gr _hexChars=( '0' '1' '2' '3' '4' '5' '6' '7' '8' '9' 'a' 'b' 'c' 'd' 'e' 'f' )
    declare -gr _headerBlock='▊' # '█' '▉' '▊' '▋' '▌' '▍' '▎' '▏'
    declare -gar _headerColors=('bold' 'primary' 'accent' 'secondary' 'success' 'warning' 'error' 'bold info' 'muted')
    declare -gr inContainer=${ [[ -f /.dockerenv || -f /run/.containerenv ]] && echo 1 || echo 0; }
    declare -gr inNix=${ [[ ${rayvnHome} == /nix/store/* ]] && echo 1 || echo 0; }
    declare -ga _rayvnStartMessage=()
    declare -g _rayvnExitMessage=''
    declare -gAr _rayvnEnvVars=(
        ['RAYVN_PROMPT_TIMEOUT']="Seconds a prompt waits for a key press before it gives up. Overrides 'rayvn config promptTimeout'."
    )

    # Detect the best available RAM-backed temp storage strategy.
    # linux_shm:   /dev/shm (tmpfs, standard on Linux)
    # macos_tmpfs: user-mounted tmpfs (mount_tmpfs, macOS 10.15+)
    # secure_temp: regular mktemp with mode 600 (fallback)

    if (( onLinux )) && [[ -d /dev/shm && -w /dev/shm ]]; then
        declare -gr _secureTempStrategy='linux_shm'
        declare -gr _secureTempBase='/dev/shm'
    elif (( onMacOS )); then
        local tmpBase
        tmpBase="${RAYVN_TMP_PATH:-/private/var/rayvn-tmp}"
        local userTmpDir="${tmpBase}/${UID}" isTmpfs=0
        [[ -d "${tmpBase}" ]] && /sbin/mount | grep -q " on ${tmpBase} (tmpfs" && isTmpfs=1
        if (( isTmpfs )) && _usePrivateDir "${userTmpDir}"; then
            declare -gr _secureTempStrategy='macos_tmpfs'
            declare -gr _secureTempBase="${userTmpDir}"
        else
            (( isTmpfs )) && printf 'Warning: not using %s for temp files, since it is not yours.\n' "${userTmpDir}" >&2
            declare -gr _secureTempStrategy='secure_temp'
            declare -gr _secureTempBase=''
        fi
    else
        declare -gr _secureTempStrategy='secure_temp'
        declare -gr _secureTempBase=''
    fi

    # Where session temp directories go without RAM-backed storage

    local diskTmp="${TMPDIR:-/tmp}"
    declare -gr _diskTempBase="${diskTmp%/}/rayvn-${UID}"

    # Clean up what processes that were SIGKILL'd or crashed left, then make this one's directory. If it cannot be made,
    # that only matters to a program that needs it, which will fail then.

    _cleanupOrphanedTempDirs
    _ensureRayvnTempDir

    # Ensure system and rayvn config dirs set to valid directories

    declare -gr _systemConfigDir="${HOME}/.config"
    declare -gr _rayvnConfigDir="${_systemConfigDir}/rayvn"
    [[ -d ${_systemConfigDir} ]] || withUmask 0077 ensureDir "${_systemConfigDir}"
    [[ -d ${_rayvnConfigDir} ]] || withUmask 0077 ensureDir "${_rayvnConfigDir}"

    # Set color/style constants if terminal supports them

    if (( isInteractive )); then
        if (( terminalColorBits >= 4 )); then
            _init_colors
        else
            _init_noColors
        fi
    elif (( rayvnTest_Force24BitColor )); then
        _init_colors
    else
        _init_noColors
    fi

    # Show startup message if needed

    (( ${#_rayvnStartMessage} )) && show "${_rayvnStartMessage[@]}"

    # Create success check mark and error cross mark

    declare -gr successCheckMark="${ show success ${_checkMark}; }"
    declare -gr errorCrossMark="${ show error ${_crossMark}; }"

    # Force these functions readonly since we have to handle them specially in rayvn.up

    (( _rayvnReadOnlyFunctions )) && declare -fr fail printStack

    # Collect the names of all existing lowercase and underscore prefixed vars if we have not already done so.
    # This allows executeWithCleanVars to exclude all vars set by rayvn.up and core, which ensures that those
    # run as if started from the command line. Manually add vars that are created lazily after init.

    local var unsetVars=('-u' '_rayvnCoreInitialized' '-u' '_rayvnTempDir' '-u' 'rayvnIsUp' '-u' '_rayvnGlobalMaps' '-u' '_unsetChildVars')
    while IFS= read -r var; do
        unsetVars+=("-u")
        unsetVars+=("${var}")
    done < <(compgen -v | grep -E '^([a-z]|_[^_])')
    declare -ga _unsetVars=("${unsetVars[@]}")

    # Remove our init helper functions. The current function will be removed by rayvn.up

    unset _init_theme _init_colors _init_noColors

    # Remember that we've completed this initialization

    declare -gr _rayvnCoreInitialized=1
}

_init_theme() {
    declare -gr _themeConfigFile="${_rayvnConfigDir}/current.theme"
    local index=0

    # load theme config file if it exists

    if [[ -e "${_themeConfigFile}" ]]; then
        require 'rayvn/config'
        sourceConfigFile "${_themeConfigFile}" theme
    fi

    # create it if theme var not defined

    if [[ ! -v theme ]]; then
        require 'rayvn/theme'
        if (( terminalColorBits < 24 )); then
            index=0  # Basic
        else
            index=3  # Dark Vibrant
        fi
        _setTheme ${index}
        require 'rayvn/config'
        sourceConfigFile "${_themeConfigFile}" theme # _setTheme only saves it: load it, so this run has its colors too
        if _isInstalled rayvn; then
            _rayvnStartMessage=( nl italic secondary "tip:" "The current" primary "${_themeNames[${index}]}" \
                                 "theme can be changed using" path "rayvn theme" glue "." nl )
        fi
    else
        index="${theme[1]}"
        [[ ${index} =~ ^(0|[1-9][0-9]{0,3})$ ]] || index=0 # it is used in arithmetic, which can run commands
    fi

    declare -gr _currentThemeIndex=${index}
}

_init_colors() {
    _init_theme
    declare -gr _textReset=$'\e[0m'
    # Paths and URLs: bright blue, not a theme color, since paths are common and the theme's info color is often too bright
    # for them; as a terminal palette color, its shade suits the terminal's own background
    local pathColor=$'\e[94m'
    declare -grA _textFormats=(

       # Styles

        ['bold']=$'\e[1m'
        ['dim']=$'\e[2m'
        ['italic']=$'\e[3m'
        ['underline']=$'\e[4m'
        ['blink']=$'\e[5m'
        ['reverse']=$'\e[7m'
        ['strikethrough']=$'\e[9m' # often not supported!

        # Basic Foreground Colors

        ['black']=$'\e[30m'
        ['red']=$'\e[31m'
        ['green']=$'\e[32m'
        ['yellow']=$'\e[33m'
        ['blue']=$'\e[34m'
        ['magenta']=$'\e[35m'
        ['cyan']=$'\e[36m'
        ['white']=$'\e[37m'
        ['bright-black']=$'\e[90m'
        ['bright-red']=$'\e[91m'
        ['bright-green']=$'\e[92m'
        ['bright-yellow']=$'\e[93m'
        ['bright-blue']=$'\e[94m'
        ['bright-magenta']=$'\e[95m'
        ['bright-cyan']=$'\e[96m'
        ['bright-white']=$'\e[97m'

        # Basic Background Colors

        ['bg-black']=$'\e[40m'
        ['bg-red']=$'\e[41m'
        ['bg-green']=$'\e[42m'
        ['bg-yellow']=$'\e[43m'
        ['bg-blue']=$'\e[44m'
        ['bg-magenta']=$'\e[45m'
        ['bg-cyan']=$'\e[46m'
        ['bg-white']=$'\e[47m'
        ['bg-bright-black']=$'\e[100m'
        ['bg-bright-red']=$'\e[101m'
        ['bg-bright-green']=$'\e[102m'
        ['bg-bright-yellow']=$'\e[103m'
        ['bg-bright-blue']=$'\e[104m'
        ['bg-bright-magenta']=$'\e[105m'
        ['bg-bright-cyan']=$'\e[106m'
        ['bg-bright-white']=$'\e[107m'

        # Theme colors
        # The saved theme's colors, in the order _setTheme saves them (see _themeSavedColors in rayvn/theme)

        ['success']=${theme[2]}
        ['error']=${theme[3]}
        ['warning']=${theme[4]}
        ['info']=${theme[5]}
        ['muted']=${theme[6]}
        ['accent']=${theme[7]}
        ['primary']=${theme[8]}
        ['secondary']=${theme[9]}

        # Semantic formats

        ['path']=${pathColor}
        ['url']=${pathColor}

        # Special formats

        ['nl']=$'\n'
    )

#    ─ U+2500 BOX DRAWINGS LIGHT HORIZONTAL — ──────────────
#    ━ U+2501 BOX DRAWINGS HEAVY HORIZONTAL — ━━━━━━━━━━━━━━
#    ▬ U+25AC BLACK RECTANGLE — ▬▬▬▬▬▬▬▬
#    — U+2014 EM DASH — ——————————
}

_init_noColors() {
    declare -gr _textReset=''
    declare -grA _textFormats=(

        # Styles

        ['bold']=''
        ['dim']=''
        ['italic']=''
        ['underline']=''
        ['blink']=''
        ['reverse']=''
        ['strikethrough']=''

        # Basic Foreground Colors

        ['black']=''
        ['red']=''
        ['green']=''
        ['yellow']=''
        ['blue']=''
        ['magenta']=''
        ['cyan']=''
        ['white']=''
        ['bright-black']=''
        ['bright-red']=''
        ['bright-green']=''
        ['bright-yellow']=''
        ['bright-blue']=''
        ['bright-magenta']=''
        ['bright-cyan']=''
        ['bright-white']=''

        # Basic Background Colors

        ['bg-black']=''
        ['bg-red']=''
        ['bg-green']=''
        ['bg-yellow']=''
        ['bg-blue']=''
        ['bg-magenta']=''
        ['bg-cyan']=''
        ['bg-white']=''
        ['bg-bright-black']=''
        ['bg-bright-red']=''
        ['bg-bright-green']=''
        ['bg-bright-yellow']=''
        ['bg-bright-blue']=''
        ['bg-bright-magenta']=''
        ['bg-bright-cyan']=''
        ['bg-bright-white']=''

        # Semantic colors

        ['path']=''
        ['url']=''

        # Theme colors

        ['success']=''
        ['error']=''
        ['warning']=''
        ['info']=''
        ['accent']=''
        ['muted']=''
        ['primary']=''
        ['secondary']=''

        # Special formats

        ['nl']=$'\n'
    )
}

# Print show output that starts with '-', which echo would take as an option, honoring show's echo options.

_showDashed() {
    local output="$1" option newline=$'\n'
    for option in "${@:2}"; do
        [[ ${option} == -*n* ]] && newline=''
        [[ ${option} == -*e* ]] && printf -v output '%b' "${output}"
    done
    if [[ -t 1 ]] && (( isInteractive )); then
        printf '%s' "${output}${newline}" >&${ttyFd}
    else
        printf '%s' "${output}${newline}"
    fi
}

# Runs a command, killing it if it has not finished in the given seconds (by the clock, so a busy machine does not
# stretch it). Returns its status, or 143 (TERM) or 137 (KILL, if it ignores TERM) if it was killed. Polls rather than
# starting a timer process, so that nothing is left running. Args: seconds command [arg...]

_withTimeLimit() {
    local deadline=$(( EPOCHSECONDS + $1 )) pid status=0
    shift
    "$@" &
    pid=$!
    while kill -0 "${pid}" 2> /dev/null; do
        if (( EPOCHSECONDS >= deadline )); then
            # On exit, TERM is ignored (see _onRayvnExit), by what is run then too
            kill -TERM "${pid}" 2> /dev/null; sleep 0.2; kill -KILL "${pid}" 2> /dev/null
            break
        fi
        sleep 0.1
    done
    { wait "${pid}"; } 2> /dev/null || status=$?
    return ${status}
}

# Sets REPLY to the real path of an existing file or directory; fails if there is none. Args: path description isDir

_existingPath() {
    local file="$1"
    local description="$2"
    local isDir="$3"

    [[ -n ${file} ]] || fail "${description} path is required"
    [[ -e ${file} ]] || fail "not found:" path "${file}"
    if [[ ${isDir} == true ]]; then
        [[ -d ${file} ]] || fail "not a directory:" path "${file}"
    else
        [[ -f ${file} ]] || fail "not a file:" path "${file}"
    fi
    REPLY="${ realpath "${file}" 2> /dev/null || fail; }"
}

# Sets REPLY to a number of random hex digits. Args: count

_randomHexString() {
    local digit i
    REPLY=''
    for (( i=0; i < $1; i++ )); do
        randomHexChar digit
        REPLY+="${digit}"
    done
}

# Sets REPLY to text with each of a character replaced by a random hex digit. Args: replaceChar text

_replaceRandomHex() {
    local digit
    REPLY="$2"
    while [[ ${REPLY} == *$1* ]]; do
        randomHexChar digit
        REPLY="${REPLY/$1/"${digit}"}"
    done
}

# Succeeds if the session temp directory is in RAM-backed storage.

_sessionIsInRam() {
    [[ -n ${_secureTempBase} ]] && _ensureRayvnTempDir && [[ ${_rayvnTempDir} == "${_secureTempBase}"/* ]]
}

_availableMb() {
    df -m "$1" | gawk 'NR==2 {print $4}'
}

# Makes a unique directory on disk, outputting its path, when the session temp directory is in RAM. Its parent is named
# for that, so that the main shell can remove it on exit even if a subshell made it.

_makeDiskTempDir() {
    local parent="${_diskTempBase}/${_rayvnTempDir##*/}-disk"
    _usePrivateDir "${_diskTempBase}" || fail "could not use" path "${_diskTempBase}" error "for temp files"
    _usePrivateDir "${parent}" || fail "could not create temp directory" path "${parent}" # or a parallel subshell has
    [[ -s ${parent}/.pid ]] || builtin echo $$ > "${parent}/.pid"
    withUmask 0077 mktemp -d "${parent}/XXXXXXXX" || fail "could not create a temp directory in" path "${parent}"
}

# Makes a RAM disk (macOS) and a directory on it, setting the named var to its path. All about it is kept in a
# directory in the session temp directory, .ram-disk-PID-N, so that it can be detached on exit, or by a later program
# if this one is killed: 'sectors', its size; 'pid', hdiutil's; 'device', what it attached; and 'mnt', where the
# volume is mounted. There, only this user can reach it: macOS mounts it in /Volumes ignoring ownership, so that its
# files would be open to every user. Returns 1, leaving no disk, if it cannot. Args: sizeMb dirRef

_makeRamDisk() {
    local sizeMb=$1
    local -n dirRef_=$2
    local disk device volume='' mountPoint deadline sectors
    _ensureRayvnTempDir || return 1
    (( sizeMb < 8 )) && sizeMb=8 # the least APFS takes
    sectors=$(( sizeMb * 2048 + SRANDOM % 2048 * 8 )) # up to 8 MB more, so that its size tells it from other RAM disks
    disk="${_rayvnTempDir}/.ram-disk-${BASHPID}-${SRANDOM}" # BASHPID: a subshell shares $$
    mountPoint="${disk}/mnt"
    withUmask 0077 mkdir -p "${mountPoint}" || return 1

    # The main shell detaches every disk when it exits. A subshell, which does not run its EXIT trap, needs its own.

    (( BASHPID == $$ )) || trap '_detachRamDisks "${BASHPID}-"' EXIT

    # Each step has a time limit, since diskutil has been seen to hang (once, on a CI runner). APFS keeps file names as
    # given; HFS+ would decompose accented letters (e.g. ñ into n and a combining ~), so a file copied through it would
    # come back with a different name. newfs_apfs does not mount the volume, as diskutil would, but takes a moment to
    # appear.

    if _withTimeLimit 30 _attachRamDisk ${sectors} "${disk}" && _ramDiskDevice "${disk}" device &&
       _withTimeLimit 30 /sbin/newfs_apfs -v "rayvn-s-${BASHPID}" "${device}" > /dev/null 2>&1; then
        deadline=$(( EPOCHSECONDS + 30 ))
        while (( EPOCHSECONDS < deadline )); do
            volume="${ _withTimeLimit 30 hdiutil info 2> /dev/null | _ramDiskInfo "${device}" volume; }"
            [[ -n ${volume} ]] && break
            sleep 0.05
        done
        if [[ -n ${volume} ]] &&
           _withTimeLimit 30 /sbin/mount_apfs -o nobrowse,nodev,nosuid "${volume}" "${mountPoint}" > /dev/null 2>&1; then
            dirRef_="${ withUmask 0077 mktemp -d "${mountPoint}/tmp.XXXXXX"; }" && return 0
        fi
    fi
    debug "could not make a RAM disk; using a regular temp directory"
    _detachRamDisk "${disk}"
    dirRef_=''
    return 1
}

# Attaches a RAM disk, recording it first. Run in the background, so a ctrl-c does not stop it. Args: sectors disk

_attachRamDisk() {
    builtin echo "$1" > "$2/sectors"
    builtin echo ${BASHPID} > "$2/pid"
    exec hdiutil attach -nomount "ram://$1" > "$2/device" 2> /dev/null
}

# Sets the named var to the device of a RAM disk of ours, given its directory. Fails if it has none.

_ramDiskDevice() {
    local -n deviceRef_=$2
    { read -r deviceRef_ _ < "$1/device"; } 2> /dev/null # hdiutil pads the name with spaces and tabs
    [[ ${deviceRef_} =~ ^/dev/disk[0-9]+$ ]]
}

# Reads hdiutil info's output, and outputs, for a RAM disk's device: its size in sectors, the device of its APFS volume,
# or where that is mounted. Outputs nothing if the device is not a RAM disk. Args: device sectors|volume|mounts

_ramDiskInfo() {
    gawk -F '\t' -v device="$1" -v wanted="$2" '
        function finish(i) {
            if (isRam && isOurs) for (i = 1; i <= count; i++) print found[i]
            isRam = isOurs = count = 0
        }
        /^=+$/ { finish() }
        /^image-path *: ram:\/\// { isRam = 1 }
        /^blockcount *: / && wanted == "sectors" { sub(/.*: */, ""); found[++count] = $0 }
        /^\/dev\// {
            name = $1; gsub(/ +$/, "", name)
            if (name == device) isOurs = 1
            if (wanted == "volume" && name ~ /s[0-9]+$/) found[++count] = name
            if (wanted == "mounts" && $3 != "") found[++count] = $3
        }
        END { finish() }'
}

# Detaches a RAM disk, given its directory, and removes that. If a ctrl-c came while it was being attached, waits for
# that to finish, or it would be left behind.

_detachRamDisk() {
    local disk="$1" pid='' device tries
    for (( tries = 0; tries < 100; tries++ )); do
        _ramDiskDevice "${disk}" device && break
        { read -r pid < "${disk}/pid"; } 2> /dev/null
        if [[ -n ${pid} ]]; then
            kill -0 "${pid}" 2> /dev/null || break
        elif (( tries >= 10 )); then
            break # it never started
        fi
        sleep 0.1
    done
    _ramDiskDevice "${disk}" device && { _withTimeLimit 30 hdiutil detach "${device}" -force > /dev/null 2>&1 || return 1; }
    rm -rf -- "${disk}" 2> /dev/null
}

# Detaches the RAM disks in the session temp directory, or only those whose names start with a prefix: PID-.

_detachRamDisks() {
    local disk
    [[ -n ${_rayvnTempDir} ]] || return 0
    for disk in "${_rayvnTempDir}/.ram-disk-$1"*; do
        [[ -d ${disk} ]] && _detachRamDisk "${disk}"
    done
}

# Detaches the RAM disks of a program that was killed, given its session temp directory. Returns 1 if one is, or may
# be, still attached, so that the directory, the only record of it, must be kept for a later program to try again. The
# device may have been detached since, and its name given to another disk, so it must still be a RAM disk of the size
# recorded, mounted where ours was or nowhere.

_detachOrphanedRamDisks() {
    local dir="$1" disk device pid sectors info mounts result=0
    for disk in "${dir}"/.ram-disk-*; do
        [[ -d ${disk} ]] || continue
        if ! _ramDiskDevice "${disk}" device; then
            { read -r pid < "${disk}/pid"; } 2> /dev/null || pid=''
            if [[ -n ${pid} ]]; then
                _processIsGone "${pid}" || result=1 # hdiutil is still attaching it
            elif [[ -n ${ find "${disk}" -maxdepth 0 -mmin -1 2> /dev/null; } ]]; then
                result=1 # it may be about to
            fi
            continue
        fi
        { read -r sectors < "${disk}/sectors"; } 2> /dev/null || sectors=''
        info="${ _withTimeLimit 10 hdiutil info 2> /dev/null; }" || { result=1; continue; }
        [[ -n ${sectors} && ${ _ramDiskInfo "${device}" sectors <<< "${info}"; } == "${sectors}" ]] || continue
        mounts="${ _ramDiskInfo "${device}" mounts <<< "${info}"; }"
        [[ -z ${mounts} || ${mounts} == *"/${dir##*/}/${disk##*/}/mnt" ]] || continue
        _withTimeLimit 10 hdiutil detach "${device}" -force > /dev/null 2>&1 || result=1
    done
    return ${result}
}

# Succeeds only if there is no such process: being refused (another user's, or in a sandbox) does not mean that. On
# Linux, the message that says which it was can be in another language.

_processIsGone() {
    kill -0 "$1" 2> /dev/null && return 1
    if [[ -d /proc/self ]]; then
        [[ ! -d /proc/$1 ]]
    else
        [[ ${ kill -0 "$1" 2>&1; } == *'No such process'* ]]
    fi
}

# Removes a session temp directory, with any directory in it that its owner cannot write in, e.g. one unpacked with the
# modes of a read-only tree. Only directories are changed: a file can be a hard link to one elsewhere.

_removeSessionDir() {
    rm -rf -- "$1" 2> /dev/null && return 0
    find "$1" -type d ! -perm -700 -exec chmod u+rwx {} \; 2> /dev/null # each before find reads what is in it
    rm -rf -- "$1" 2> /dev/null
}

# Prints what is wrong with a number that is one but for its leading 0, for assertInt and assertPositiveInt.

_leadingZeroNote() {
    [[ $1 =~ ^-?0[0-9]+$ ]] && echo ', without a leading 0'
}

# Sets _resolvedHome to HOME with any symlinks in it resolved (empty if it is not a directory), once for each HOME

_setResolvedHome() {
    [[ -v _resolvedHome && ${_resolvedHomeOf} == "${HOME}" ]] && return 0
    declare -g _resolvedHomeOf="${HOME}" _resolvedHome=''
    [[ -n ${HOME} ]] && _resolvedHome="${ ( cd -P -- "${HOME}" 2> /dev/null && pwd -P ); }" # a subshell, so the cd stays there
    return 0
}

# Succeeds if the user can run a command by name. With Nix, a program's own PATH also has the tools it was built with,
# straight from the store, which the user's does not. Args: command

_isInstalled() {
    local path
    while IFS= read -r path; do
        [[ ${path} == /nix/store/* ]] || return 0
    done < <(type -aP -- "$1")
    return 1
}

# Makes sure that a directory exists, is this user's and is closed to others, so that no one else can have put
# anything in it, or replace what is. Fails if it is another user's, e.g. made first by them in a directory everyone
# can write to.

_usePrivateDir() {
    local dir="$1"
    [[ -e ${dir} || -L ${dir} ]] || withUmask 0077 mkdir "${dir}" 2> /dev/null
    [[ -d ${dir} && ! -L ${dir} && -O ${dir} ]] && chmod 700 "${dir}" 2> /dev/null
}

# Makes the session temp directory, if it has not been made: in RAM-backed storage if there is some, or else on disk,
# where a later program can find it if this one is killed (see _cleanupOrphanedTempDirs). Called in the main shell at
# init, since one made by a subshell would be unknown to the main shell, and never removed.

_ensureRayvnTempDir() {
    [[ -z ${_rayvnTempDir} ]] || return 0
    local dir=''
    [[ -n ${_secureTempBase} ]] && dir="${ withUmask 0077 mktemp -d "${_secureTempBase}/rayvn-XXXXXX" 2> /dev/null; }"
    [[ -z ${dir} ]] && _usePrivateDir "${_diskTempBase}" &&
        dir="${ withUmask 0077 mktemp -d "${_diskTempBase}/rayvn-XXXXXX" 2> /dev/null; }"
    [[ -n ${dir} ]] || dir="${ withUmask 0077 mktemp -d 2> /dev/null; }"
    [[ -n ${dir} ]] || return 1
    declare -gr _rayvnTempDir="${dir}"
    declare -gr _rayvnTempDirOwner=${BASHPID}
    builtin echo ${BASHPID} > "${_rayvnTempDir}/.pid"
}

# Removes session temp directories, and detaches RAM disks, left by processes that were killed.

_cleanupOrphanedTempDirs() {
    local base dir pid
    for base in "${_secureTempBase}" "${_diskTempBase}"; do
        [[ -n ${base} && -d ${base} && ! -L ${base} ]] || continue
        [[ ${base} == "${_diskTempBase}" && ! -O ${base} ]] && continue
        for dir in "${base}"/rayvn-*; do
            [[ -d ${dir} && ! -L ${dir} && -O ${dir} ]] || continue
            { read -r pid < "${dir}/.pid"; } 2> /dev/null || pid='' # the braces silence a missing file too
            if [[ -n ${pid} ]]; then
                _processIsGone "${pid}" || continue
            else
                # No .pid file; only remove if old enough to avoid racing a concurrent init
                [[ -n ${ find "${dir}" -maxdepth 0 -mmin +60 2> /dev/null; } ]] || continue
            fi
            _detachOrphanedRamDisks "${dir}" || continue
            _removeSessionDir "${dir}"
        done
    done

    # RAM disks made by rayvn 0.10 and earlier, which were mounted in /Volumes and named for their process

    for dir in /Volumes/rayvn-s-*; do
        [[ -d ${dir} && ${dir} =~ /rayvn-s-([0-9]+)-[0-9]+$ ]] || continue
        _processIsGone "${BASH_REMATCH[1]}" && _withTimeLimit 10 hdiutil detach "${dir}" -force > /dev/null 2>&1
    done
}

# Changes the terminal's modes, saving them first unless they are already. They are saved in a file too, so that if a
# subshell is stopped at a prompt, the main shell can put them back. Args: as stty

_setTerminalModes() {
    [[ -n ${_terminalFd} ]] || return 0
    if ! _terminalModesSaved; then
        _savedTerminalModes="${ stty -g <&${_terminalFd} 2> /dev/null; }"
        [[ -n ${_savedTerminalModes} ]] || return 1
        { printf '%s\n' "${_savedTerminalModes}" ${BASHPID} > "${_rayvnTempDir}/.stty"; } 2> /dev/null
    fi
    stty "$@" <&${_terminalFd} 2> /dev/null
}

_terminalModesSaved() {
    [[ -n ${_savedTerminalModes} || ( -n ${_rayvnTempDir} && -s ${_rayvnTempDir}/.stty ) ]]
}

# Puts back the terminal's modes if _setTerminalModes changed them, and only then: another program may have changed them
# since, and a background job is stopped if it tries.

_restoreTerminalModes() {
    _terminalModesSaved || return 0
    local modes="${_savedTerminalModes}"
    [[ -n ${modes} ]] || read -r modes < "${_rayvnTempDir}/.stty"
    stty "${modes}" <&${_terminalFd} 2> /dev/null
    (( $? > 128 )) && return 1 # ended by a signal, e.g. ctrl-c, so try again on exit. On macOS, GNU's fails though it works
    _savedTerminalModes=''
    [[ -n ${_rayvnTempDir} && -e ${_rayvnTempDir}/.stty ]] && { : > "${_rayvnTempDir}/.stty"; } 2> /dev/null
    return 0
}

_restoreTerminal() {
    if (( isInteractive )); then
        _restoreTerminalModes
        (( ${_rayvnAlternateScreen:-0} )) && _leaveAlternateScreen
        printf '\e[0K\e[?25h' >&${ttyFd}
    elif _terminalModesSaved; then # output is redirected, and the program was stopped at a prompt
        _restoreTerminalModes
        printf '\e[0K\e[?25h\n' >&${_terminalFd}
    fi
}

# Erases the alternate screen (see enterAlternateScreen), then leaves it. GNU screen has none by default, nor does tmux if
# told so: what was shown is then on the normal screen, and would stay there. It is erased from the bottom right back
# to the start, since tmux keeps what a clear of the whole screen ('2J') erases in its scrollback.

_leaveAlternateScreen() {
    printf '\e[999;999H\e[1J\e[H\e[?1049l' >&${ttyFd}
    _rayvnAlternateScreen=0
}

# Restores the terminal when a signal ends the program, and has _onRayvnExit put its modes back again: a signal that
# arrives during a 'read -n' is handled inside it, and read then puts back the modes it found, those of the prompt. If
# a subshell is at the prompt, its reads would do so too, and it may not have been stopped (bash has some ignore ctrl-c),
# so end it first, waiting for that, though not for long.

_restoreTerminalOnSignal() {
    if [[ -n ${_savedTerminalModes} ]]; then
        _exitTerminalModes="${_savedTerminalModes}"
    elif _terminalModesSaved; then
        local pid='' tries
        { IFS= read -r _exitTerminalModes; IFS= read -r pid; } < "${_rayvnTempDir}/.stty"
        if _isOurSubshell "${pid}" && kill ${pid} 2> /dev/null; then
            for (( tries=0; tries < 20; tries++ )); do
                kill -0 ${pid} 2> /dev/null || break
                sleep 0.05
            done
        fi
    fi
    _restoreTerminal
}

# Succeeds if a process was started by this shell, or by one that was: a pid recorded by a subshell that has since died
# may be another program's by now. Args: pid

_isOurSubshell() {
    local pid="$1"
    [[ ${pid} == "${BASHPID}" ]] && return 1
    while [[ ${pid} =~ ^[0-9]+$ ]] && (( pid > 1 )); do
        pid="${ ps -o ppid= -p ${pid} 2> /dev/null; }"
        pid="${pid//[[:space:]]/}"
        [[ ${pid} == "${BASHPID}" ]] && return 0
    done
    return 1
}

_onRayvnTerm() {
    trap '' INT TERM HUP # see _onRayvnExit
    _restoreTerminalOnSignal
    _rayvnExitMessage="${ show italic red "🔺 killed" ;}"
    exit 1
}

_onRayvnHup() {
    trap '' INT TERM HUP
    _restoreTerminalOnSignal
    _rayvnExitMessage="${ show italic red "🔺 killed (SIGHUP)" ;}"
    exit 1
}

_onRayvnInt() {
    trap '' INT TERM HUP
    printf '\n' >&${ttyFd}
    _terminalModesSaved || _savedTerminalModes="${_startTerminalModes}" # a program we ran may have changed them
    _restoreTerminalOnSignal
    _rayvnExitMessage="${ show italic red "🔺 exiting (ctrl-c)" ;}"
    exit 1
}

_onRayvnExit() {
    local exitStatus=$? # first, before anything changes it

    # From here on, an exit would end the shell at once, before the cleanup is done, so ignore the signals whose traps
    # exit (e.g. a second ctrl-c)

    trap '' INT TERM HUP
    _restoreTerminal
    [[ -n ${_exitTerminalModes} ]] && stty "${_exitTerminalModes}" <&${_terminalFd} 2> /dev/null

    # Run any added tasks first (they may reposition the cursor and need the temp dir), each in a subshell unless it
    # asked not to be, so that one that exits cannot skip the rest

    local task
    for task in "${_rayvnExitTasks[@]}" "${_rayvnLastExitTasks[@]}"; do
        if [[ ${task} == 'main '* ]]; then
            eval "${task#main }"
        else
            ( eval "${task#sub }" )
        fi
    done

    # Add a line and any deferred signal message after exit tasks have repositioned the cursor. The line
    # is only for terminal spacing, so skip it when stdout is redirected to avoid corrupting the output.

    (( rayvnTest_NoEchoOnExit )) || { [[ -t 1 ]] && echo; }
    [[ -n ${_rayvnExitMessage} ]] && show "${_rayvnExitMessage}" >&${ttyFd}

    # Delete temp dir if we created it

    if [[ -n ${_rayvnTempDir} ]] && (( BASHPID == _rayvnTempDirOwner )); then
        _detachRamDisks # first, since they are mounted in it
        _removeSessionDir "${_rayvnTempDir}"
        _removeSessionDir "${_diskTempBase}/${_rayvnTempDir##*/}-disk"
    fi
    exit ${exitStatus}
}
