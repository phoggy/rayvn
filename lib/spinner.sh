#!/usr/bin/env bash

# Spinners.
# Use via: require 'rayvn/spinner'

# IMPORTANT: While there are active spinners, the cursor is hidden globally. Before any
# foreground terminal interaction (prompts, user input, or other tput commands), you MUST
# stop all spinners. Otherwise, the user will be typing with an invisible cursor or
# terminal state may become inconsistent.

# ◇ Populates an array with the names of all available spinner types.
#
# · ARGS
#
#   resultArray (arrayRef)  Array to populate with spinner type names.
#
# · EXAMPLE
#
#   local types
#   spinnerTypes types
#   echo "Available: ${types[*]}"

spinnerTypes() {
    (( isInteractive )) || return 0  # No-op when not interactive

    local -n spinnerTypesRef=$1
    spinnerTypesRef=("${_spinnerTypesList[@]}")
}

# ◇ Start a spinner at the current cursor position, storing its assigned ID via nameref.
#
# · ARGS
#
#   idVarName (stringRef)  Name of var holding the spinner ID (from startSpinner).
#   label (string)         Optional text displayed before the spinner.
#   type (string)          Spinner type (default: 'star').
#   color (string)         Color name (default: 'secondary').
#
# · EXAMPLE
#
#   local spinnerId
#   startSpinner spinnerId "Loading" dots primary
#   doWork
#   stopSpinner spinnerId "Done"

startSpinner() {
    (( isInteractive )) || return 0  # No-op when not interactive

    local -n startSpinnerRef=$1
    startSpinnerRef="${| _startSpinner "${@:2}"; }"
}

# ◇ Replace the label of a spinner started with one (see startSpinner), in place: the new label is drawn where the old
#   one began, with the spinner after it, and the rest of the line erased. Unlike stopping a spinner and starting
#   another, the cursor stays hidden, so nothing flashes. The label must fit on the line.
#
# · ARGS
#
#   idVarName (stringRef)  Name of var holding the spinner ID (from startSpinner).
#   label (string)         The new label.
#
# · EXAMPLE
#
#   startSpinner spinnerId "Uploading"
#   for (( i = 1; i <= total; i++ )); do
#       updateSpinner spinnerId "Uploading ${i} of ${total}"
#       upload "${i}"
#   done
#   stopSpinner spinnerId "Uploaded ${total}"

updateSpinner() {
    (( isInteractive )) || return 0  # No-op when not interactive

    (( $# == 2 )) || invalidArgs "id varName and label required"
    local -n updateSpinnerRef=$1
    _requestSpinnerUpdate "${updateSpinnerRef}" "$2"
}

# ◇ Stop a spinner, optionally replacing it with the given text.
#
# · ARGS
#
#   idVarName (stringRef)  Name of var holding the spinner ID (from startSpinner).
#   replacement (string)   Text to display in place of the spinner (default: space).
#
# · NOTES
#
#   The -n flag suppresses the trailing newline, as in echo -n.
#
# · EXAMPLE
#
#   stopSpinner spinnerId "Done"
#   stopSpinner -n spinnerId

stopSpinner() {
    (( isInteractive )) || return 0  # No-op when not interactive

    local newline_=true
    if [[ $1 == -n ]]; then
        newline_=false; shift
    fi
    (( $# )) || invalidArgs "id varName required"
    local -n stopSpinnerRef=$1; shift
    _requestSpinnerRemoval "${stopSpinnerRef}" "${*:- }" ${newline_} 1 # backup one char for space added in start
}

# ◇ Add a spinner at a specific terminal position, storing its assigned id via nameref.
#
# · ARGS
#
#   idRef (stringRef)  Name of var to receive the spinner id.
#   type (string)      Spinner type.
#   row (int)          Terminal row (1-based).
#   col (int)          Terminal column (1-based).
#   color (string)     Color name for the spinner (default: 'secondary').
#   labelCol (int)     Column its label starts at, so that updateSpinner can replace it (default: 0, no label).

addSpinner() {
    (( isInteractive )) || return 0  # No-op when not interactive

    (( $# )) || invalidArgs "result id varName required"
    local -n addSpinnerRef=$1
    addSpinnerRef="${| _requestSpinner "${@:2}"; }"
}

# ◇ Remove a spinner by id; prefer stopSpinner for typical use.
#
# · ARGS
#
#   idVarName (stringRef)  Name of var holding the spinner id (from addSpinner).
#   replacement (string)   Text to display in place of the spinner (default: space).
#   newline (bool)         Emit a newline after replacement (default: true).
#   backup (int)           Characters to back up before writing replacement (default: 0).

removeSpinner() {
    (( isInteractive )) || return 0  # No-op when not interactive

    [[ -n $1 ]] || invalidArgs "id varName required"
    local -n removeSpinnerRef=$1
    _requestSpinnerRemoval "${removeSpinnerRef}" "${@:2}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/spinner' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_spinner() {
    require 'rayvn/process' 'rayvn/terminal'
    local fifo type

    # Request and response fifos

    fifo="${ makeTempFifo; }"
    declare -gr _spinnerRequestFifo="${fifo}"
    fifo="${ makeTempFifo; }"
    declare -gr _spinnerResponseFifo="${fifo}"

    # Enable client/server init on first request

    declare -g _spinnerFirstRequest=1

    # Spinner type list and map

    declare -gra _spinnerTypesList=('star' 'drop' 'dots' 'line' 'circle' 'arrow' 'box' 'bounce' 'pulse' 'grow' 'moon')
    declare -gA _spinnerTypesMap=()
    for type in "${_spinnerTypesList[@]}"; do
        _spinnerTypesMap+=([${type}]=1)
    done
    declare -grA _spinnerTypesMap

    # Add shutdown handler

    addExitHandler --main _spinnerShutdown # compares BASHPID
}

_spinnerShutdown() {
    # Only shutdown if we are the owning process
    [[ ${BASHPID} == "${_spinnerOwnerPid}" ]] && _shutdownSpinnerServer
}

_initSpinnerClient() {

    # Start the server in the background

    _spinnerServerMain &
    declare -g _spinnerServerPid=$!

    # Open our file descriptors

    declare -g _spinnerClientRequestFd=
    declare -g _spinnerClientResponseFd=

    exec {_spinnerClientRequestFd}> ${_spinnerRequestFifo}
    exec {_spinnerClientResponseFd}< ${_spinnerResponseFifo}

    # Normal response wait seconds

    declare -gr _spinnerMaxResponseWait=2

    # Record the owning process so children don't shut down the server on exit

    declare -gr _spinnerOwnerPid=${BASHPID}

    # Don't come back here again

    _spinnerFirstRequest=0
}

_initSpinnerServer() {

    # NOTE: This initialization is isolated so that all state is local to the server.
    #       Name collisions are not an issue, but the convention is followed for consistency.

    # Open fifos with fds assigned to fd vars.

    declare -g _spinnerServerRequestFd
    declare -g _spinnerServerResponseFd

    exec {_spinnerServerRequestFd}< ${_spinnerRequestFifo}
    exec {_spinnerServerResponseFd}> ${_spinnerResponseFifo}

    # Spinner state

    declare -gr _spinnerDelaySeconds=.25
    declare -g _spinnerTick=0
    declare -g _activeSpinnerCount=0
    declare -ga _spinnerIsActive=()
    declare -ga _spinnerFreeList=()

    # Spinner registry

    declare -ga _spinnerTypes=()
    declare -ga _spinnerColors=()
    declare -ga _spinnerRows=()
    declare -ga _spinnerCols=()
    declare -ga _spinnerLabelCols=() # where each one's label starts, or 0 if it has none (see updateSpinner)

    # Spinners

    declare -gra _starSpinner=('✴' '❈' '❀' '❁' '❂' '❃' '❄' '❆' '❈' '✦' '✧' '✱' '✲' '✳' '✴' '✵' '✶' '✷' '✸' '✹' '✺' '✻' '✼' '✽' '✾' '✿')
    declare -gra _dotsSpinner=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
    #declare -gra _dots2Spinner=('⠁' '⠁' '⠉' '⠙' '⠚' '⠒' '⠂' '⠂' '⠒' '⠲' '⠴' '⠤' '⠄' '⠄' '⠤' '⠠' '⠠' '⠤' '⠦' '⠖' '⠒' '⠐' '⠐' '⠒' '⠓' '⠋' '⠉' '⠈' '⠈')
    declare -gra _dropSpinner=('⢹' '⢺' '⢼' '⣸' '⣇' '⡧' '⡗' '⡏')
    declare -gra _lineSpinner=('-' '\' '|' '/')
    declare -gra _circleSpinner=('◐' '◓' '◑' '◒')
    declare -gra _arrowSpinner=('←' '↖' '↑' '↗' '→' '↘' '↓' '↙')
    declare -gra _boxSpinner=('◰' '◳' '◲' '◱')
    declare -gra _bounceSpinner=('⠁' '⠂' '⠄' '⠂')
    declare -gra _pulseSpinner=('∙' '●' '◉' '●' '∙')
    declare -gra _growSpinner=('▁' '▃' '▅' '▇' '█' '▇' '▅' '▃')
    declare -gra _moonSpinner=('🌑' '🌒' '🌓' '🌔' '🌕' '🌖' '🌗' '🌘')

    # TODO: even more spinners, and... intervals: https://raw.githubusercontent.com/sindresorhus/cli-spinners/45cef9dff64ac5e36b46a194c68bccba448899ac/spinners.json
    # TODO: consider progress bars like the one shown here: https://cli.r-lib.org/index.html

    # Override signal handlers: clear the inherited EXIT trap (we are a background server
    # and must not restore the terminal or emit output on exit), and handle TERM/INT/HUP
    # ourselves to cleanly erase any active spinners before exiting.

    trap '' EXIT
    trap "_stopSpinnerServer" TERM INT HUP
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ CLIENT ⚠️ )+---)++++---)++-)++-+------+-+--"

_assertSpinnerServer() {
    [[ -n  ${_spinnerServerPid}  ]] || invalidArgs "no spinners have been added"
}

# Close the inherited spinner client fds in a subshell forked from the spinner owner. Call this at the start of any
# ( ) & subshell that inherits these fds, to prevent accidental writes that would corrupt the spinner FIFO protocol.
# Used by rayvn/test-harness.

_spinnerCloseInheritedFds() {
    (( _spinnerFirstRequest )) && return  # Not initialized; nothing to close
    exec {_spinnerClientRequestFd}>&- 2> /dev/null
    exec {_spinnerClientResponseFd}<&- 2> /dev/null
}

# Shows a spinner after a label, if given, and sets REPLY to its id. Args: [label [type [color]]]

_startSpinner() {
    local labelWidth=0
    if (( $# )); then
        echo -n "$1 " # Add space, will remove in stopSpinner
        local plain; plain="${ stripAnsi "$1"; }"
        labelWidth=$(( ${#plain} + 1 ))
        shift
    fi
    local type=${1:-'star'} color=${2:-'secondary'} row col
    cursorPosition row col
    local labelCol=0
    (( labelWidth )) && labelCol=$(( col > labelWidth ? col - labelWidth : 1 )) # 1 if it wrapped
    _requestSpinner ${type} ${row} ${col} ${color} ${labelCol}
}

# Adds a spinner and sets REPLY to its id. Args: type row col [color] [labelCol]

_requestSpinner() {
    local type=$1 row=$2 col=$3 color=${4:-'secondary'} labelCol=${5:-0} response=()
    [[ -n ${type} ]] || invalidArgs "type required"
    [[ -n ${row} ]] || invalidArgs "row required"
    [[ -n ${col} ]] || invalidArgs "col required"
    [[ -v _spinnerTypesMap[${type}] ]] || invalidArgs "unknown type: ${type}"
    [[ -v _textFormats[${color}] ]] || invalidArgs "unknown color: ${color}"

    if _spinnerRequest add "${type}" "${color}" "${row}" "${col}" "${labelCol}"; then
        REPLY=${response[1]}
    fi
}

# Args: id label

_requestSpinnerUpdate() {
    local id="$1" label="$2" response=()
    [[ ${id} =~ ^[0-9]+$ ]] || invalidArgs "invalid id: must be a positive integer"
    _assertSpinnerServer
    _spinnerRequest update "${id}" "${label}" > /dev/null
}

# Args: id [replacement] [newline] [backup]

_requestSpinnerRemoval() {
    local id="$1" replacement=${2:-' '} newline=${3:-true} backup=${4:-0} response=()
    [[ ${id} =~ ^[0-9]+$ ]] || invalidArgs "invalid id: must be a positive integer"

    _assertSpinnerServer # In case no other request has occurred
    _spinnerRequest remove "${id}" "${replacement}" ${newline} ${backup} > /dev/null
}

# Sends a request to the server, and sets the caller's response array to its reply. Args: request [arg...]

_spinnerRequest() {
    local delay=${_spinnerMaxResponseWait}
    local count readResult mapfileResult=1

    # Initialize if first request

    if (( _spinnerFirstRequest )); then
        _initSpinnerClient
        delay=1 # wait a little longer on first request
    fi

    # Send the request as a single atomic write (prevents framing corruption if a signal
    # is delivered between writes, since bash signals fire between commands)

    local req_
    printf -v req_ '%d\n' $#
    local arg_
    for arg_ in "$@"; do
        req_+="${arg_}"$'\n'
    done
    printf '%s' "${req_}" >&${_spinnerClientRequestFd}

    # Read the response (save exit codes explicitly to avoid $? staleness from if/fi)

    read -t ${delay} count <&${_spinnerClientResponseFd}
    readResult=$?
    if (( readResult == 0 )); then
        mapfile -t -n "${count}" response <&${_spinnerClientResponseFd}
        mapfileResult=$?
    fi

    # Process the response

    if (( readResult == 0 && mapfileResult == 0 )); then
        if [[ ${response[0]} == "ok" ]]; then
            return 0
        else
            fail "${response[0]}"
        fi
    else
        # Timeout or read error: non-fatal — caller continues without spinner update
        return 1
    fi
}

_spinnerExit() {
    if (( _spinnerServerPid )); then
        # Abnormal exit, clean up
        _shutdownSpinnerServer
        echo - >&${ttyFd} # Ensure not buffered in stdout
    fi
}

_shutdownSpinnerServer() {
    if (( _spinnerServerPid )); then
        kill -TERM "${_spinnerServerPid}" 2> /dev/null
        if ! waitForProcessExit "${_spinnerServerPid}" 4000 10 500; then
            error "spinner process ${_spinnerServerPid} didn't exit"
        fi
    fi
    _spinnerServerPid=0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ SERVER ⚠️ )+---)++++---)++-)++-+------+-+--"

_spinnerServerMain() {
    local request
    _initSpinnerServer
    while kill -0 $$; do
        request=()
        if _readSpinnerRequest; then
            case "${request[0]}" in
                add) _addSpinner "${request[1]}" "${request[2]}" "${request[3]}" "${request[4]}" "${request[5]:-0}" ;;
                update) _updateSpinner "${request[1]}" "${request[2]}" ;;
                remove) _removeSpinner "${request[1]}" "${request[2]}" "${request[3]}" "${request[4]}";;
                stop) _stopSpinnerServer ;;
            esac
        fi
        _renderSpinners
    done
}

_readSpinnerRequest() {
    local count delay readResult

    # Wait only for our spinner update delay if active, block on read if not active

    (( _activeSpinnerCount )) && delay="${_spinnerDelaySeconds}" || delay=100

    # Save read exit code explicitly: elif chain reuses $? which gets overwritten by (( )) tests
    read -t "${delay}" count <&${_spinnerServerRequestFd}
    readResult=$?
    if (( readResult == 0 )); then
        if [[ ! "${count}" =~ ^[0-9]+$ ]] || (( count == 0 )); then
            # Stray write to request FIFO — do NOT send an error response. There is no
            # corresponding client waiting for one, and sending to the response FIFO would
            # corrupt the next real client exchange by leaving a stale response in it.
            return 1
        fi
        local i
        for (( i=0; i < count; i++ )); do
            # Use read with a short timeout per arg: if args don't arrive promptly, this is a
            # partial stray write (not a real client request), so ignore it without responding.
            if ! IFS= read -r -t 1 "request[${i}]" <&${_spinnerServerRequestFd}; then
                return 1
            fi
        done
    elif (( readResult <= 128 )); then
        _spinnerResponse "read request count failed with: ${readResult}"
        return 1
    else
        return "${readResult}"
    fi
    return 0
}

_addSpinner() {
    local type=$1 color=$2 row=$3 col=$4 labelCol=$5
    local id

    _newSpinnerId id

    _spinnerActive[id]=1
    _spinnerTypes[id]="${type}"
    _spinnerColors[id]="${_textFormats[${color}]}"
    _spinnerRows[id]="${row}"
    _spinnerCols[id]="${col}"
    _spinnerLabelCols[id]="${labelCol}"
    _spinnerResponse 'ok' "${id}"

    # hide cursor of this is our first active spinner then increment

    (( _activeSpinnerCount )) || cursorHide
    (( _activeSpinnerCount++ ))
}

_removeSpinner() {
    local id=$1 replacement="$2" newline=$3 backupCount=$4 echoArg='' padding

    if (( _spinnerActive[id] )); then

        [[ ${newline} == false ]] && echoArg='-n'
        if (( backupCount )); then
            printf -v padding '%*s' "${backupCount}" ''
            replacement+="${padding}"
        fi

        cursorTo ${_spinnerRows[id]} $(( ${_spinnerCols[id]} - backupCount ))
        builtin echo ${echoArg} "${replacement}" >&${ttyFd}
        freeList+=("${id}")
        _spinnerActive[id]=0
        _spinnerResponse 'ok'

        # decrement active counter and show cursor if we reach zero

        (( _activeSpinnerCount-- ))
        (( _activeSpinnerCount )) || cursorShow

    else
        _spinnerResponse "inactive id: ${id}"
    fi
}

_updateSpinner() {
    local id=$1 label="$2" plain
    if (( ! _spinnerActive[id] )); then
        _spinnerResponse "inactive id: ${id}"
    elif (( ! _spinnerLabelCols[id] )); then
        _spinnerResponse "spinner ${id} has no label to update"
    else
        plain="${ stripAnsi "${label}"; }"
        cursorTo ${_spinnerRows[id]} ${_spinnerLabelCols[id]}
        eraseToEndOfLine
        builtin echo -n "${label} " >&${ttyFd}
        _spinnerCols[id]=$(( _spinnerLabelCols[id] + ${#plain} + 1 ))
        _spinnerResponse 'ok'
    fi
}

_spinnerResponse() {
    { printf '%d\n' $#; printf '%s\n' "$@"; } >&${_spinnerServerResponseFd}
}

_stopSpinnerServer() {
    # erase any active spinners
    for (( i=0; i < ${#_spinnerTypes}; i++ )); do
        if (( _spinnerActive[i] )); then
            cursorTo "${_spinnerRows[i]}" "${_spinnerCols[i]}"
            builtin echo -n ' ' >&${ttyFd}
        fi
    done
    exit 0
}

_renderSpinners() {
    (( _activeSpinnerCount )) || return 0
    local i spinnerIndex
    {
        for (( i=0; i < ${#_spinnerActive[@]}; i++ )); do
            if (( _spinnerActive[i] )); then
                printf '\e[%i;%iH' "${_spinnerRows[i]}" "${_spinnerCols[i]}"
                local -n spinnerRef="_${_spinnerTypes[i]}Spinner"
                spinnerIndex=$(( _spinnerTick % ${#spinnerRef[@]} ))
                builtin echo -n "${_spinnerColors[i]}${spinnerRef[spinnerIndex]}${_textReset}"
            fi
        done
    } >&${ttyFd}
    (( _spinnerTick++ ))
}

_newSpinnerId() {
    local -n idRef=$1
    if (( ${#freeList[@]} )); then
        idRef="${freeList[-1]}"
        unset 'freeList[-1]'
    else
        idRef=${#_spinnerRows[@]}
    fi
}


