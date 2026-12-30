#!/usr/bin/env bash
# shellcheck disable=SC2155

# User input.
# Use via: require 'rayvn/prompt'

# ◇ Read user input into a variable.
#
# · USAGE
#
#   request [-n] prompt resultVar [cancelOnEmpty] [timeout] [hide]
#
#   -n                     Suppress trailing newline on completion.
#   prompt (string)        Displayed prompt text.
#   resultVar (stringRef)  Name of the variable to store the result in.
#   cancelOnEmpty (bool)   Cancel on empty input (default: true).
#   timeout (int)          Inactivity timeout in seconds (default: 30). Resets on each key press.
#   hide (bool)            Hide input (default: false).
#
# · RETURNS
#
#   0    success
#   1    empty input and cancelOnEmpty is true
#   124  timeout
#   130  user canceled (ESC)

request() {
    parseOptionalArg '-n' "$1" _promptFinalizeArg '' '-n' && shift
    _request "$1" "${@:3}" || return
    local -n requestRef=$2
    requestRef="${_promptResult}"
    _promptResult='' # it may be a secret
}

# ◇ Read user input without echoing it to the terminal.
#
# · USAGE
#
#   secureRequest [-n] prompt resultVar [cancelOnEmpty] [timeout]
#
#   -n                     Suppress trailing newline on completion.
#   prompt (string)        Displayed prompt text.
#   resultVar (stringRef)  Name of the variable to store the input.
#   cancelOnEmpty (bool)   Whether to cancel on empty input (default: true).
#   timeout (int)          Inactivity timeout in seconds (default: 30). Resets on every key press.
#
# · RETURNS
#
#   0    success
#   1    empty input and cancelOnEmpty is true
#   124  timeout
#   130  user canceled (ESC pressed)

secureRequest() {
    parseOptionalArg '-n' "$1" _promptFinalizeArg '' '-n' && shift
    _request "$1" "${3:-true}" "${4:-${_defaultPromptTimeout}}" true || return
    local -n secureRequestRef=$2
    secureRequestRef="${_promptResult}"
    _promptResult='' # it is a secret
}

# ◇ Ask the user to confirm a side-by-side choice, e.g. 'yes' or 'no'.
#
# · USAGE
#
#   confirm [-n] prompt answer1 answer2 resultVar [defaultAnswerTwo] [timeout]
#
#   -n                       Suppress trailing newline on completion.
#   prompt (string)          Displayed prompt text.
#   answer1 (string)         First choice label.
#   answer2 (string)         Second choice label.
#   resultVar (stringRef)    Name of var to receive the selected choice index.
#   defaultAnswerTwo (bool)  When true, answer2 is selected initially (default: false).
#   timeout (int)            Inactivity timeout in seconds (default: 30). Resets on every key press.
#
# · NOTES
#
#   For destructive actions, consider defaulting to the safer choice: either put the negative answer first, or
#   pass true for defaultAnswerTwo.
#
# · RETURNS
#
#   0    success
#   124  timeout
#   130  user canceled (ESC pressed)

confirm() {
    parseOptionalArg '-n' "$1" _promptFinalizeArg '' '-n' && shift
    _confirm "$1" "$2" "$3" "${@:5}" || return
    local -n confirmRef=$4
    confirmRef="${_promptResult}"
}

# ◇ Choose from a list of options using the arrow keys.
#
# · USAGE
#
#   choose [-n] prompt choicesVar resultVar [addSeparator] [startIndex] [numberChoices] [maxVisible] [timeout] [showResult]
#
#   -n                     Suppress trailing newline on completion.
#   prompt (string)        Displayed prompt text.
#   choicesVar (arrayRef)  Name of the array var containing choices.
#   resultVar (stringRef)  Name of the var to store the selected choice index.
#   addSeparator (bool)    Add a blank line between items (default: false).
#   startIndex (int)       Index of the initially selected item (default: 0).
#   numberChoices (int)    When or if to number the choices: > 0 = always; < 0 = only if 1 or more items are off-screen; 0 = never (default: 0).
#   maxVisible (int)       Max items to display. 0 = fill terminal rows; < 0 = clear screen then fill (default: 0).
#   timeout (int)          Inactivity timeout in seconds (default: 30). Resets on any keypress.
#   showResult (bool)      Write the selected item after the prompt before returning (default: true).
#
# · RETURNS
#
#   0    success
#   124  timeout (inactivity)
#   130  user canceled (ESC pressed)
#
# · EXAMPLE
#
#   local choices=("Apple" "Banana" "Cherry")
#   local chosenIndex
#   choose "Pick a fruit:" choices chosenIndex
#   echo "You picked index: ${chosenIndex}"

choose() {
    parseOptionalArg '-n' "$1" _promptFinalizeArg '' '-n' && shift
    local -n chooseChoicesRef=$2
    _promptChoices=("${chooseChoicesRef[@]}")
    _choose "$1" "${@:4}" || return
    local -n chooseRef=$3
    chooseRef="${_promptResult}"
}

# ◇ Count down before doing something, so that the user can read what is about to happen and stop it: Enter goes ahead
#   at once, ESC cancels, and when the count reaches zero it goes ahead. Use it rather than asking, when running the
#   command was itself the request (e.g. a page about to open in a browser), but the user should see what was shown
#   first.
#
# · USAGE
#
#   countdown [-n] prompt [seconds] [doneLabel]
#
#   -n                  Suppress trailing newline on completion.
#   prompt (string)     Displayed prompt text: what is about to happen, e.g. 'Opening the page in your browser'.
#   seconds (int)       Seconds to count down from (default: 10); shown in days, hours or minutes when large enough
#                       (see waitFor).
#   doneLabel (string)  Shown after the prompt in place of the count when it goes ahead (default: 'now').
#
# · RETURNS
#
#   0    go ahead (Enter, or the count reached zero)
#   130  user canceled (ESC pressed)
#
# · EXAMPLE
#
#   countdown "Opening the page in your browser" || return 0
#   openUrl "${url}"

countdown() {
    parseOptionalArg '-n' "$1" _promptFinalizeArg '' '-n' && shift
    _timedPromptDoneLabel="${3:-now}"
    _timedPromptFormat='in %s'
    _timedPromptMinimum=1 # it goes ahead as the count reaches zero, so 0 is never seen
    _prompt --prompt "$1" --hint 'Enter to go ahead now, ESC to cancel' \
            --reserveRows 2 --timeout "${2:-10}" --timeoutSucceeds \
            --init _timedPromptInit --paint _timedPromptPaint --tick _timedPromptPaint --success _timedPromptSuccess
}

# ◇ Wait for something to happen, e.g. a file to appear, showing the time left (minutes and seconds) until it gives up,
#   and letting the user stop waiting with ESC. Like countdown, but it ends when a check succeeds, and running out of
#   time is a timeout. Enter does nothing.
#
# · USAGE
#
#   waitFor [-n] prompt seconds doneLabel checkFunction [...]
#
#   -n                      Suppress trailing newline on completion.
#   prompt (string)         Displayed prompt text: what is awaited, e.g. 'Waiting for your key info'.
#   seconds (int)           Seconds to wait before giving up. The time left is shown as seconds (45s), or minutes,
#                           hours and days when the wait is long enough for them (1:30, 2:00:00, 3d 04:00:00), in
#                           the same form throughout.
#   doneLabel (string)      Shown after the prompt in place of the time left when the check succeeds, e.g. '✔'.
#   checkFunction (fnRef)   Function called about twice a second, with the remaining args, until it succeeds. It must
#                           return at once, and runs in the caller's shell, so it can set the caller's variables (e.g.
#                           through a nameref arg). It should not both set an INT trap and show a prompt: a ctrl-c
#                           while that prompt draws a long list may then be ignored, and must be pressed again.
#   [...] (string)          Arguments for checkFunction.
#
# · RETURNS
#
#   0    the check succeeded
#   124  timeout: the time ran out first
#   130  user canceled (ESC pressed)
#
# · EXAMPLE
#
#   local file=''
#   waitFor "Waiting for the download" 600 '✔' findDownload "${dir}" file || return 1
#   echo "Downloaded ${file}"

waitFor() {
    parseOptionalArg '-n' "$1" _promptFinalizeArg '' '-n' && shift
    _timedPromptDoneLabel="$3"
    _timedPromptFormat='%s left'
    _timedPromptMinimum=0
    _waitForCheck=("${@:4}")
    _prompt --prompt "$1" --hint 'ESC to stop waiting' \
            --reserveRows 2 --timeout "$2" --ignoreEnter \
            --init _timedPromptInit --paint _timedPromptPaint --tick _waitForTick --success _timedPromptSuccess
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/prompt' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_prompt() {
    require 'rayvn/terminal' 'rayvn/config'

    declare -gr _promptCanceledMsgINT='canceled (ctrl-c)'
    declare -gr _promptCanceledMsgEmpty='canceled (no input)'
    declare -gr _promptCanceledMsgEsc='canceled (escape)'
    declare -gr _promptCanceledMsgTimeout='canceled (timeout)'
    declare -gr _promptCanceledOnEmptyError=1
    declare -gr _promptCanceledOnTimeoutError=124
    declare -gr _promptCanceledOnEscError=130
    defineSetting -p rayvn promptTimeout number "Seconds a prompt waits for a key press before it gives up." \
        --default 30 --env RAYVN_PROMPT_TIMEOUT
    local timeout; configValue -p rayvn promptTimeout timeout
    [[ ${timeout} =~ ^[0-9]+$ ]] || timeout=30
    declare -gr _defaultPromptTimeout=${timeout}

    # A prompt's state is global (safe since bash is single threaded!), and only valid during execution of a public
    # function. What is added here must be added in _withOwnPromptState too.

    # API inputs

    declare -g _promptPlain
    declare -g _promptPlainHint
    declare -g _promptHintSpace
    declare -g +x _promptResult # +x: it may be a secret, so never pass it to a program, even if it was in the environment
    declare -g _promptEcho
    declare -g _promptCancelOnEmpty
    declare -g _promptTimeoutSeconds
    declare -g _promptClearHint
    declare -g _promptReserveRows
    declare -g _promptCollectInput
    declare -ga _promptChoices
    declare -g _promptNumberChoices
    declare -g _promptChoiceIndex
    declare -g _promptFinalizeArg
    declare -g _promptShowResult
    declare -g _promptTimeoutSucceeds
    declare -g _timedPromptDoneLabel
    declare -g _timedPromptFormat
    declare -g _timedPromptMinimum
    declare -g _timedPromptShown
    declare -g _promptIgnoreEnter
    declare -g _promptDone
    declare -ga _waitForCheck

    # Callback functions

    declare -g _promptInitFunction
    declare -g _promptPaintFunction
    declare -g _promptUpKeyFunction
    declare -g _promptDownKeyFunction
    declare -g _promptLeftKeyFunction
    declare -g _promptRightKeyFunction
    declare -g _promptSuccessFunction
    declare -g _promptTickFunction

    # Internal state

    declare -g _promptText
    declare -g _promptHint
    declare -g +x _promptInput # as _promptResult
    declare -g _promptRow
    declare -g _promptCol
    declare -g _promptExtraRows
    declare -g _promptEndRow
    declare -g _promptEndCol
    declare -g _promptColumns
    declare -g _promptTimeoutCheckCount
    declare -g _promptHasChoices
    declare -ga _promptDisplayChoices
    declare -g _promptChoicesStartRow
    declare -g _promptChoicesCursor
    declare -g _promptDoNotColorChoices
    declare -g _promptMaxChoicesIndex
    declare -g _promptSuccessColor
    declare -g _promptShowAgain
    declare -g _promptFinishing

    # What all prompts share

    declare -g _promptKeysFd
    declare -g _promptCount=0 # how many were shown
    declare -g _promptSignals
    declare -g _promptNoteSignals=0
    declare -g _promptStopped # the status to end the prompt with, if a caller's trap used return
}

# Asks for a line of text, for request. Args: prompt [cancelOnEmpty] [timeout] [hide]

_request() {
    local prompt="$1"
    local cancelOnEmpty="${2:-true}"
    local timeout="${3:-${_defaultPromptTimeout}}"
    local hide=${4:-false}
    local args=()
    local hint
    [[ ${cancelOnEmpty} == true ]] && args+=('--cancelOnEmpty')
    if [[ ${hide} == true ]]; then
        hint='hidden'
        args+=('--hide')
    else
        hint='type your answer here'
        args+=('--clearHint' '--hintSpace' '  ') # the cursor is where the answer goes: on a space, not on the hint
    fi

    # Configure and run

    _prompt --prompt "${prompt}" --hint "${hint}" --timeout "${timeout}" \
            --reserveRows 4 --collect "${args[@]}" \
            --success '_textPromptSuccess'
}

# Asks which of two answers, for confirm. Args: prompt answer1 answer2 [defaultAnswerTwo] [timeout]

_confirm() {
    local prompt="$1"
    local defaultAnswerTwo="${4:-false}"
    local timeout="${5:-${_defaultPromptTimeout}}"
    local startIndex=0
    local display=() # what _confirmPaint shows
    _promptChoices=("$2" "$3")
    [[ ${defaultAnswerTwo} == true ]] && startIndex=1

    _prompt --prompt "${prompt}" --hint 'left/right arrows to switch, ESC to cancel' \
            --choices --startIndex "${startIndex}" --doNotColorChoices --clearHint \
            --reserveRows 4 --timeout "${timeout}"  \
            --init _confirmInit --paint _confirmPaint --left _confirmLeft --right _confirmRight --success _arrowPromptSuccess
}

# Asks which of _promptChoices, for choose. Args: prompt [addSeparator] [startIndex] [numberChoices] [maxVisible]
# [timeout] [showResult]

_choose() {
    local prompt="$1"
    local addSeparator="${2:-false}"
    local startIndex="${3:-0}"
    local numberChoices="${4:-0}"
    local maxVisibleItems="${5:-0}"
    local timeout="${6:-${_defaultPromptTimeout}}"
    local show; booleanAsInteger ${7:-'true'} show
    local totalVisibleItems
    local rowsPerItem
    local cursorRow
    local windowStart
    local previousCursorRow
    local previousWindowStart
    local reserveRows
    local args=()
    local hint='↑↓ arrows to move, ESC to cancel'
    local nonVisibleItems=0

    # Before calling _prompt, we need to know the correct # of rows to
    # reserve. First, get the itemCount, rowsPerItem and extraLines

    local itemCount="${#_promptChoices[@]}"
    [[ ${addSeparator} == true ]] && rowsPerItem=2 || rowsPerItem=1
    local extraLines; extraLines=${ (( rowsPerItem == 1 )) && echo 2 || echo 1; }

    # Determine totalVisibleItems

    if (( maxVisibleItems > 0 )); then
        if (( maxVisibleItems > itemCount )); then
            totalVisibleItems=${itemCount}
        else
            totalVisibleItems=${maxVisibleItems}
        fi
    else
        # Clear the screen if maxVisibleItems is negative

        (( maxVisibleItems < 0 )) && clear

        # Calculate based on terminal height and item count

        local availableRows ignoredCols
        withTerminal terminalSize availableRows ignoredCols # the terminal's, even when output is redirected
        local visibleRows=$(( availableRows - 6 ))
        totalVisibleItems=$(( visibleRows / rowsPerItem ))
        (( totalVisibleItems < 1 )) && totalVisibleItems=1
        (( totalVisibleItems > itemCount )) && totalVisibleItems=${itemCount}
    fi

    # Calculate rows to reserve

    reserveRows=$(( (totalVisibleItems * rowsPerItem) + extraLines ))

    # Count non-visible items

    (( totalVisibleItems < itemCount )) && nonVisibleItems=$(( itemCount - totalVisibleItems ))

    # Decide whether to number the items

    if (( numberChoices > 0 )); then
        args+=('--numberChoices')
    elif (( numberChoices < 0 && nonVisibleItems )); then
        args+=('--numberChoices') # we have non-visible items
    fi

    # Update hint if there are non-visible items

    (( nonVisibleItems )) && hint+=", ${nonVisibleItems} items not visible"

    # Configure and run

    _prompt --prompt "${prompt}" --hint "${hint}" \
            --choices --startIndex "${startIndex}" \
            --reserveRows "${reserveRows}" --timeout "${timeout}" "${args[@]}" --showResult "${show}" \
            --init _chooseInit --paint _choosePaint --up _chooseUp --down _chooseDown --success _arrowPromptSuccess
}

SECTION="--+-+-----+-++(-++(---++++(---+( generic support functions )+---)++++---)++-)++-+------+-+--"

# Configure and execute prompt
_prompt() {

    # Set API input defaults

    _promptPlain=
    _promptPlainHint=
    _promptHintSpace=' '
    _promptResult=
    _promptEcho=1
    _promptCancelOnEmpty=0
    _promptTimeoutSeconds="${_defaultPromptTimeout}"
    _promptClearHint=
    _promptReserveRows=0
    _promptCollectInput=0
    _promptHasChoices=0
    _promptNumberChoices=0
    _promptChoiceIndex=0
    _promptShowResult=1
    _promptTimeoutSucceeds=0
    _promptIgnoreEnter=0
    _promptDone=0
    _promptStopped=
    _promptShowAgain=0
    _promptFinishing=0
    (( _promptCount++ ))

    # Set Callback function defaults

    _promptInitFunction=
    _promptPaintFunction=
    _promptUpKeyFunction=
    _promptDownKeyFunction=
    _promptLeftKeyFunction=
    _promptRightKeyFunction=
    _promptSuccessFunction=
    _promptTickFunction=

    # Set internal state defaults

    _promptText=
    _promptHint=
    _promptInput=
    _promptRow=
    _promptCol=
    _promptExtraRows=0
    _promptEndRow=
    _promptEndCol=
    _promptTimeoutCheckCount=0
    _promptChoicesCursor=
    _promptDoNotColorChoices=0
    _promptDisplayChoices=()
    _promptChoicesStartRow=0
    _promptMaxChoicesIndex=0
    _promptSuccessColor='primary'

    # Update defaults from arguments

    while (( $# )); do
        case "$1" in
            --prompt) shift; _promptPlain="$1" ;;
            --hint) shift; _promptPlainHint="$1" ;;
            --hintSpace) shift; _promptHintSpace="$1" ;;
            --init) shift; _promptInitFunction="$1" ;;
            --paint) shift; _promptPaintFunction="$1" ;;
            --success) shift; _promptSuccessFunction="$1" ;;
            --tick) shift; _promptTickFunction="$1" ;; # called about twice a second while waiting
            --timeoutSucceeds) _promptTimeoutSucceeds=1 ;; # the timeout is success, not a cancel
            --ignoreEnter) _promptIgnoreEnter=1 ;; # only the tick function (setting _promptDone) succeeds
            --reserveRows) shift; _promptReserveRows="$1" ;;
            --up) shift; _promptUpKeyFunction="$1" ;;
            --down) shift; _promptDownKeyFunction="$1" ;;
            --left) shift; _promptLeftKeyFunction="$1" ;;
            --right) shift; _promptRightKeyFunction="$1" ;;
            --timeout) shift; _promptTimeoutSeconds="$1" ;;
            --startIndex) shift; _promptChoiceIndex="$1" ;;
            --choices) _promptHasChoices=1 ;; # already in _promptChoices
            --numberChoices) _promptNumberChoices=1  ;;
            --doNotColorChoices) _promptDoNotColorChoices=1 ;;
            --hide) _promptEcho=0 ;;
            --cancelOnEmpty) _promptCancelOnEmpty=1 ;;
            --clearHint) _promptClearHint=1 ;;
            --collect) _promptCollectInput=1 ;;
            --showResult) shift; _promptShowResult="$1" ;;
            *) fail "Unknown configuration option: $1" ;;
        esac
        shift
    done

    [[ -n ${_promptSuccessFunction} ]] || fail "success function is required"
    (( _promptHasChoices )) || _promptChoices=()

    # Prepare and execute. The timer starts before the first paint, for a prompt that shows the time left.

    SECONDS=0
    if [[ -n ${_terminalFd} && ! -v _stdinSimFile ]]; then
        _promptKeysFd=${_terminalFd}
    elif [[ -v _stdinSimFile ]] || (( rayvnTest_NonInteractive )); then
        _promptKeysFd=${stdinFd} # a test
    else
        fail "cannot ask, since there is no terminal:" literal "${_promptPlain}"
    fi
    withTerminal _runPrompt
}

# Shows the prompt and reads the answer. Everything printed goes to the terminal, never to a redirected stdout.

_runPrompt() {
    {
        _cursorTypedAhead=()

        # One shown by a function given to another prompt, or by a trap at one, shares that one's traps, and goes below it

        (( promptTrapsReplaced_ )) && { echo -n $'\r\n\e[J'; _askPrompt; return; }

        local promptStatus_=0 promptTrapsReplaced_=0 promptSignal_
        local -A promptOwnTraps_=() promptOurTraps_=()
        _promptSignals=
        _promptNoteSignals=0
        _replacePromptTraps
        promptStatus_=$?
        (( promptTrapsReplaced_ )) || _promptStopped=${promptStatus_} # a trap that uses return ended it
        _askPrompt
        promptStatus_=$?
        _restorePromptTraps
        return ${promptStatus_}
    } >&${ttyFd}
}

_askPrompt() {
    local promptAskStatus_
    [[ -n ${_promptStopped} ]] || _preparePrompt
    [[ -n ${_promptStopped} ]] || _executePrompt
    promptAskStatus_=$?
    if [[ -n ${_promptStopped} ]]; then
        promptAskStatus_=${_promptStopped}
        _promptFinishing=1
        _restoreTerminalModes
        cursorShow
    fi
    _forgetTyped
    return ${promptAskStatus_}
}

# Forgets what was typed at a prompt, which may be a secret

_forgetTyped() {
    _promptInput=''
    _cursorTypedAhead=()
}

# Drops the keys typed before the prompt is shown, which cannot be meant as its answer, e.g. a second Enter

_dropEarlierKeys() {
    local ignored
    (( _promptKeysFd == stdinFd )) && return 0
    while IFS= read -r -t 0 -u ${_promptKeysFd}; do
        IFS= read -r -d '' -n1 -t 0.1 -u ${_promptKeysFd} ignored || break
    done 2> /dev/null
    return 0
}

# While a prompt is shown, replaces the caller's traps, so that one that uses return ends the prompt, not just the function
# of ours that it interrupts: that ends too, as it would have, and _promptStopped is set, which one that calls others
# should check. While _promptNoteSignals is set, ours only note a signal in _promptSignals (see _readPromptKey). The
# caller's see the local variables of the functions here, so those must not have names that a trap may use: they start
# with prompt. If INT has no trap, e.g. at a prompt run directly in an interactive shell, it makes bash drop all of this
# without running the rest of it, so nothing is replaced, as it would not be put back. In a subshell, traps are not
# inherited.

_replacePromptTraps() {
    local promptTrap_ promptTrapAgain_
    if (( BASHPID == $$ )) && [[ -n ${ trap -p INT; } ]]; then
        for promptSignal_ in TERM HUP INT; do

            # A trap that runs during the substitution may change its output, so do it until it is the same twice, or
            # end it, if it uses return

            while true; do
                promptTrap_="${ trap -P ${promptSignal_}; }" || return
                promptTrapAgain_="${ trap -P ${promptSignal_}; }" || return
                [[ ${promptTrap_} == "${promptTrapAgain_}" ]] && break
            done
            [[ -n ${promptTrap_} ]] && promptOwnTraps_[${promptSignal_}]="${promptTrap_}" # else none, or ignored
        done
        for promptSignal_ in "${!promptOwnTraps_[@]}"; do
            promptTrap_="if (( _promptNoteSignals )); then _promptSignals+=' ${promptSignal_}'; else"
            promptTrap_+=" _onPromptSignal ${promptSignal_}; "'[[ -z ${_promptStopped} ]] || return ${_promptStopped}; fi'
            promptOurTraps_[${promptSignal_}]="${promptTrap_}"
            trap "${promptTrap_}" ${promptSignal_}
        done
    fi
    promptTrapsReplaced_=1
}

# Puts the caller's traps back, other than one that a trap, or a function given to the prompt, has set meanwhile. Signals
# that arrive before all are back are sent again afterwards.

_restorePromptTraps() {
    _promptSignals=
    _promptNoteSignals=1
    for promptSignal_ in "${!promptOurTraps_[@]}"; do
        _isOurPromptTrap ${promptSignal_} && trap -- "${promptOwnTraps_[${promptSignal_}]}" ${promptSignal_}
    done
    _promptNoteSignals=0
    for promptSignal_ in ${_promptSignals}; do
        kill -s ${promptSignal_} ${BASHPID}
    done
}

_isOurPromptTrap() {
    [[ -n ${promptOurTraps_[$1]} && ${ trap -P $1; } == "${promptOurTraps_[$1]}" ]]
}

_onPromptSignal() {
    local promptTrapReturned_=1 promptTrapStatus_ promptBefore_="${_promptCount} ${SECONDS} ${EPOCHSECONDS}"
    _withOwnPromptState _runPromptTrap $1
    promptTrapStatus_=$?
    (( promptTrapReturned_ )) && _promptStopped=${promptTrapStatus_}
    _afterCallersCode ${promptBefore_}
}

_runPromptTrap() {
    eval "${promptOwnTraps_[$1]}"
    promptTrapReturned_=0 # our caller's
}

# Runs code of the caller's at a prompt, with its arguments. That may show another prompt, which must not change the state
# of this one, so it has its own: local variables hide ours. Those of cursorPosition too.

_withOwnPromptState() {
    local _promptPlain _promptPlainHint _promptHintSpace _promptResult _promptEcho _promptCancelOnEmpty
    local _promptTimeoutSeconds _promptClearHint _promptReserveRows _promptCollectInput _promptNumberChoices
    local _promptChoiceIndex _promptFinalizeArg _promptShowResult _promptTimeoutSucceeds _timedPromptDoneLabel
    local _timedPromptFormat _timedPromptMinimum _timedPromptShown _promptIgnoreEnter _promptDone _promptInitFunction
    local _promptPaintFunction _promptUpKeyFunction _promptDownKeyFunction _promptLeftKeyFunction
    local _promptRightKeyFunction _promptSuccessFunction _promptTickFunction _promptText _promptHint _promptInput
    local _promptRow _promptCol _promptExtraRows _promptEndRow _promptEndCol _promptColumns _promptTimeoutCheckCount
    local _promptHasChoices _promptChoicesStartRow _promptChoicesCursor _promptDoNotColorChoices
    local _promptMaxChoicesIndex _promptSuccessColor _promptShowAgain _promptFinishing _cursorRow _cursorCol
    local _cursorKeepsTyped
    local -a _promptChoices _waitForCheck _promptDisplayChoices _cursorTypedAhead
    "$@"
}

# After code of the caller's ran at a prompt, which goes on: if that showed another, the terminal's modes are no longer
# ours, so hide what is typed at once, and have the prompt shown again. One that shows the time left does not start over.
# If it was in a subshell, we only know that the modes were put back there, as the file that keeps them is empty.
# Args: _promptCount, SECONDS and EPOCHSECONDS from before it ran

_afterCallersCode() {
    if (( $1 == _promptCount )); then
        [[ -n ${_savedTerminalModes} && -e ${_rayvnTempDir}/.stty && ! -s ${_rayvnTempDir}/.stty ]] || return
        _savedTerminalModes=''
        (( _promptCount++ )) # for our caller, if it does this too
    fi
    (( _promptFinishing )) && return # the modes stay as they are put back
    if (( _promptIgnoreEnter || _promptTimeoutSucceeds )); then
        SECONDS=$(( $2 + EPOCHSECONDS - $3 ))
    else
        SECONDS=0
    fi
    [[ -n ${_promptStopped} ]] && return
    (( _promptKeysFd == stdinFd )) || _setTerminalModes cbreak -echo
    _promptShowAgain=1
}

# Shows a prompt again, with what was typed so far, below another that was shown meanwhile

_showPromptAgain() {
    _promptShowAgain=0
    (( _promptCollectInput && _promptEcho )) && _promptClearHint=1 # shown again too
    _preparePrompt
    [[ -n ${_promptStopped} ]] && return
    if (( _promptCollectInput && _promptEcho )) && [[ -n ${_promptInput} ]]; then
        _promptClearHint=0
        _paintAfterPrompt "${_promptInput}"
    fi
}

_preparePrompt() {

    # Hide what is typed from before the prompt is shown. Changing the modes later leaves a moment when it is not, and
    # a long one if the terminal is slow to take output, since GNU's stty waits for that

    (( _promptKeysFd == stdinFd )) || _setTerminalModes cbreak -echo
    [[ -n ${_promptStopped} ]] && return
    _dropEarlierKeys
    [[ -n ${_promptStopped} ]] && return

    # Initialize/show hint and prompt

    _promptHint="${_promptHintSpace}${ show -n muted italic "[${_promptPlainHint}]" ;}"
    _promptText="${ show -n bold success "?" bold literal "${_promptPlain}" ;}${_promptHint} "
    echo -n "${_promptText}" >&${ttyFd}

    # Reserve rows below prompt and set prompt row/col

    _cursorKeepsTyped=1 # what is typed until the terminal has said where the cursor is, for _readPromptKey
    reserveRows "${_promptReserveRows}"
    [[ -n ${_promptStopped} ]] && return
    (( _promptShowAgain )) && return
    _setPromptPosition

    # Move the cursor before the hint if it is supposed to be overwritten

    (( _promptClearHint )) && cursorTo "${_promptRow}" "${_promptCol}"

    # Do we have choices?

    if (( _promptHasChoices )); then

        # Yes, hide the cursor, prepare choices and set start row

        cursorHide
        _preparePromptChoices
        [[ -n ${_promptStopped} ]] && return
        _promptChoicesStartRow=$(( _cursorRow + 2 )) # ignored in confirm()

    elif (( _promptEcho == 0 )); then

        # No, but we are hiding the input so hide the cursor

        cursorHide
    fi

    # Call init function if provided

    [[ -n ${_promptInitFunction} ]] && "${_promptInitFunction}"

    # Call paint if function is set

    [[ -n ${_promptPaintFunction} ]] && "${_promptPaintFunction}"
}

# Sets where the answer goes, after the prompt and its trailing space, and where the hint ends, from the cursor's row
# after both were shown. In a narrow terminal they wrap, so the answer may be on an earlier row than the cursor.
# Only what is visible counts: callers may style part of the prompt (e.g. a path in blue), and its escape sequences
# take no columns.

_setPromptPosition() {
    local ignoredRows promptWidth textWidth
    terminalSize ignoredRows _promptColumns
    (( _promptColumns > 0 )) || _promptColumns=10000 # not known, so assume that nothing wraps
    _setVisibleWidth promptWidth "${_promptPlain}"
    _setVisibleWidth textWidth "${_promptText}"
    local answerOffset=$(( promptWidth + 3 )) # after '? ' and the trailing space
    local endOffset=$(( textWidth - 1 ))      # of the last character, the space after the hint
    _promptCol=$(( answerOffset % _promptColumns + 1 ))
    _promptEndCol=$(( endOffset % _promptColumns + 1 ))
    _promptExtraRows=$(( endOffset / _promptColumns - answerOffset / _promptColumns ))
    (( _promptExtraRows < 0 )) && _promptExtraRows=0 # no hint, and the answer starts the next row
    if [[ -n ${RAYVN_CURSOR_ROW:-} ]]; then # a recording: this is the row where the prompt starts (see cursorPosition)
        (( _cursorRow += endOffset / _promptColumns ))
    fi
    _promptEndRow=${_cursorRow}
    _promptRow=$(( _cursorRow - _promptExtraRows ))
}

# Sets the named var to the number of columns that text takes, without its escape sequences. In a locale without
# UTF-8 (e.g. a minimal container), bash counts bytes, so count only the first of each character.
# Args: widthVar text

_setVisibleWidth() {
    local -n widthRef_=$1
    local visible arrow='↑'
    visible="${ stripAnsi "$2"; }"
    (( ${#arrow} > 1 )) && visible="${visible//[$'\x80'-$'\xBF']/}"
    widthRef_=${#visible}
}

# Shows text after the prompt, replacing what was there, including any rows it wrapped onto. Args: text

_paintAfterPrompt() {
    local text="$1" width row rows
    _setVisibleWidth width "${text}"
    rows=$(( (_promptCol + width - 2) / _promptColumns ))
    cursorTo "${_promptRow}" "${_promptCol}"
    builtin echo -n "${text}" >&${ttyFd}
    eraseToEndOfLine
    for (( row=${rows}; row < _promptExtraRows; row++ )); do
        cursorDownOneAndEraseLine
    done
    _promptExtraRows=${rows}
}

_preparePromptChoices() {
    _promptMaxChoicesIndex=$(( ${#_promptChoices[@]} - 1 ))
    _promptChoicesCursor="${ show bold '>'; }"

    # Set reserve rows if not set already

    (( ! _promptReserveRows )) && _promptReserveRows=$(( _promptMaxChoicesIndex + 3 ))

    # Were we explicitly told not to color choices?

    if (( _promptDoNotColorChoices )); then

        _promptDisplayChoices=("${_promptChoices[@]}")
        _promptSuccessColor='primary'

    elif containsAnsi "${_promptChoices[0]}"; then

        # No but they are already colored, so don't color the display choices or the finalized prompt

        _promptDisplayChoices=("${_promptChoices[@]}")
        _promptSuccessColor=''

    else

        # No, so color the display choices and the finalized prompt

        local promptIndex
        for (( promptIndex=0; promptIndex <= _promptMaxChoicesIndex; promptIndex++  )); do
            [[ -n ${_promptStopped} ]] && return
            _promptDisplayChoices[${promptIndex}]="${ show primary "${_promptChoices[${promptIndex}]}"; }"
        done
        _promptSuccessColor='primary'
    fi

    # Number the choices if we are supposed to

    if (( _promptNumberChoices && _promptMaxChoicesIndex )); then
        local number promptIndex
        local places; places=${ numericPlaces $(( _promptMaxChoicesIndex + 1 )) 1; }
        for (( promptIndex=0; promptIndex <= _promptMaxChoicesIndex; promptIndex++ )); do
            [[ -n ${_promptStopped} ]] && return
            number="${ padNumber $(( ${promptIndex} +1 )) ${places} ; }"
            _promptDisplayChoices[${promptIndex}]="${ show dim "${number}." "${_promptDisplayChoices[${promptIndex}]}"; }"
        done
    fi
}

_executePrompt() {
    local promptKey_ promptGotKey_ # a trap, or a function given to waitFor, sees these
    SECONDS=0 # Reset seconds counter

    while true; do
        (( _promptShowAgain )) && _showPromptAgain
        [[ -n ${_promptStopped} ]] && return ${_promptStopped}
        _readPromptKey promptKey_ 0.1 && promptGotKey_=1 || promptGotKey_=0
        [[ -n ${_promptStopped} ]] && return ${_promptStopped}
        if (( promptGotKey_ )); then
            (( _promptClearHint )) && _clearHint

            case "${promptKey_}" in
                '' | $'\n' | $'\r') # Enter
                    if (( _promptIgnoreEnter )); then
                        :
                    elif (( _promptCancelOnEmpty )) && [[ -z "${_promptInput// /}" ]]; then
                        _finalizePrompt _promptCanceledMsgEmpty italic warning
                        return "${_promptCanceledOnEmptyError}"
                    else
                        ${_promptSuccessFunction}
                        return 0
                    fi
                    ;;

            $'\e') # Escape, maybe a sequence

                if _readPromptEscapeSequence promptKey_; then
                    case "${promptKey_}" in
                        'u') [[ -v _promptUpKeyFunction ]] && ${_promptUpKeyFunction} ;;    # up arrow
                        'd') [[ -v _promptDownKeyFunction ]] && ${_promptDownKeyFunction} ;;  # down arrow
                        'l') [[ -v _promptLeftKeyFunction ]] && ${_promptLeftKeyFunction} ;;  # left arrow
                        'r') [[ -v _promptRightKeyFunction ]] && ${_promptRightKeyFunction} ;; # right arrow
                        *) ;; # ignore others
                    esac
                    [[ -n ${_promptStopped} ]] && return ${_promptStopped}
                    (( _promptTimeoutSucceeds )) || SECONDS=0 # Reset timer, unless it is a countdown
                elif [[ -n ${_promptStopped} ]]; then
                    return ${_promptStopped}
                else
                    _finalizePrompt _promptCanceledMsgEsc italic warning
                    return "${_promptCanceledOnEscError}"
                fi
                ;;

            $'\177' | $'\b') # Backspace
                if (( _promptCollectInput )) && [[ -n "${_promptInput}" ]]; then
                    _promptInput="${_promptInput%?}"
                    (( _promptEcho )) && printf '\b \b'
                    SECONDS=0 # Reset timer
                fi
                ;;

            *)
                if (( _promptCollectInput )) && [[ "${promptKey_}" =~ [[:print:]] ]]; then
                    _promptInput+="${promptKey_}"
                    (( _promptEcho )) && echo -n "${promptKey_}" >&${ttyFd}
                    SECONDS=0 # Reset timer
                fi
                ;;
            esac
        fi

        if _hasPromptTimerExpired; then
            [[ -n ${_promptStopped} ]] && return ${_promptStopped}
            (( _promptTimeoutSucceeds || _promptDone )) && return 0
            return "${_promptCanceledOnTimeoutError}"
        fi
    done
}

# Reads a key into the named var; fails if none is typed within a number of seconds (with a status over 128), if the
# terminal is gone, or if the prompt must stop, with _promptStopped set. Args: keyVar seconds
#
# Bash runs a trap that a signal triggers during read inside that read, and if its time then runs out, it jumps out of
# the trap, wherever that is. Our traps first ignore further signals, so a ctrl-c could be lost, and every later one with
# it. So only note signals while reading, and send them again afterwards. Our traps can do that; one that is not ours (see
# _replacePromptTraps, but a callback, or a trap, may also have set another) is replaced meanwhile. Leave ignored ones
# ignored. In a subshell, traps are not inherited.

_readPromptKey() {
    local -n promptKeyRef_=$1
    local promptReadStatus_ promptRestoreTraps_='' promptSignal_
    local -A promptTraps_=()
    if (( ${#_cursorTypedAhead[@]} )); then
        promptKeyRef_="${_cursorTypedAhead[0]}"
        _cursorTypedAhead=("${_cursorTypedAhead[@]:1}")
        [[ -n ${promptKeyRef_} ]] # else a pause
        return
    fi
    if (( BASHPID != $$ )); then
        IFS= read -r -u ${_promptKeysFd} -n1 -t $2 promptKeyRef_ 2> /dev/null
        return
    fi
    _promptSignals=
    _promptNoteSignals=1
    for promptSignal_ in INT TERM HUP; do
        _isOurPromptTrap ${promptSignal_} && { promptTraps_[${promptSignal_}]='ours'; continue; }
        promptTraps_[${promptSignal_}]="${ trap -p ${promptSignal_}; }"
        [[ ${promptTraps_[${promptSignal_}]} == "trap -- '' "* ]] && continue
        # INT last, as it may end us
        promptRestoreTraps_="${promptTraps_[${promptSignal_}]:-trap - ${promptSignal_}}"$'\n'"${promptRestoreTraps_}"
        trap "_promptSignals+=' ${promptSignal_}'" ${promptSignal_}
    done
    IFS= read -r -u ${_promptKeysFd} -n1 -t $2 promptKeyRef_ 2> /dev/null
    promptReadStatus_=$?
    eval "${promptRestoreTraps_}"
    _promptNoteSignals=0
    [[ -n ${_promptSignals} ]] && _resendPromptSignals
    [[ -z ${_promptStopped} ]] && return ${promptReadStatus_}
    return 1
}

# Sends the signals noted by _readPromptKey again, now that the caller's own traps are back. If one has no trap, the
# terminal is put back first, since nothing may do so afterwards (e.g. at a prompt run directly in an interactive shell).
# Otherwise it is not, unless the trap stops the prompt, since what is typed meanwhile must stay hidden. The traps run in
# these functions, so the names of their local variables must not be ones that a trap may use: they start with prompt.

_resendPromptSignals() {
    local promptSignalsSent_=' ' promptTerminalRestored_=0
    for promptSignal_ in ${_promptSignals}; do
        [[ ${promptSignalsSent_} == *" ${promptSignal_} "* ]] && continue
        promptSignalsSent_+="${promptSignal_} "
        [[ -n ${promptTraps_[${promptSignal_}]} ]] || { _restoreTerminalModes; cursorShow; promptTerminalRestored_=1; }
        if [[ -z ${promptTraps_[${promptSignal_}]} && ${promptSignal_} == INT ]]; then
            _forgetTyped
            declare -g _promptInput='' # and that of a prompt that this one was shown at (see _withOwnPromptState)
            declare -ga _cursorTypedAhead=() # namespace-ok: rayvn/terminal's, which keeps it for prompts
        fi
        _resendPromptSignal ${promptSignal_}
    done
    if [[ -n ${_promptStopped} ]]; then
        _restoreTerminalModes
        cursorShow
    elif (( promptTerminalRestored_ )); then # e.g. TERM, which an interactive shell ignores
        (( _promptKeysFd == stdinFd )) || _setTerminalModes cbreak -echo
        (( _promptEcho && _promptMaxChoicesIndex == 0 )) || cursorHide
    fi
}

# Sends a signal to this shell. A trap that uses return ends _sendPromptSignal early, which is how we know to stop the
# prompt, with its status, as it would if it had run in the prompt itself.

_resendPromptSignal() {
    local promptTrapReturned_=1 promptTrapStatus_ promptBefore_="${_promptCount} ${SECONDS} ${EPOCHSECONDS}"
    _withOwnPromptState _sendPromptSignal $1 # as a trap that is not ours may run
    promptTrapStatus_=$?
    (( promptTrapReturned_ )) && _promptStopped=${promptTrapStatus_}
    _afterCallersCode ${promptBefore_}
}

_sendPromptSignal() {
    kill -s $1 ${BASHPID}
    promptTrapReturned_=0 # our caller's
}

_readPromptEscapeSequence() {
    local -n promptSequenceRef_="$1"
    local promptChar_

    # Is there more input?

    if _readPromptKey promptChar_ 0.1; then

        # Yes, it is an escape sequence

        case "${promptChar_}" in

            '[') # CSI sequence: parameters (e.g. the 3 that Delete sends), ignored, then a final character. All of it
                 # must be read, or the rest would be taken as typed. The pause allowed is longer, since more must come.

                local promptCharCode_
                promptSequenceRef_='?'
                while true; do
                    # A pause in what was typed early does not end it
                    [[ -v _cursorTypedAhead[0] && -z ${_cursorTypedAhead[0]} ]] && _cursorTypedAhead=("${_cursorTypedAhead[@]:1}")
                    _readPromptKey promptChar_ 1 || break
                    printf -v promptCharCode_ '%d' "'${promptChar_}"
                    (( promptCharCode_ >= 0x20 && promptCharCode_ <= 0x3F )) || break # not a parameter, so the final one
                done
                case "${promptChar_}" in
                    'A') promptSequenceRef_='u' ;;  # Up
                    'B') promptSequenceRef_='d' ;;  # Down
                    'C') promptSequenceRef_='r' ;;  # Right
                    'D') promptSequenceRef_='l' ;;  # Left
                    '[') _readPromptKey promptChar_ 1 ;; # F1 to F5 on the Linux console send one more
                esac
                ;;

            'O') # SS3 sequence: arrow keys when the terminal is in application cursor mode (e.g. left on by a shell or
                 # editor), which sends ESC O A rather than ESC [ A

                promptSequenceRef_='?'
                if _readPromptKey promptChar_ 0.1; then
                    case "${promptChar_}" in
                        'A') promptSequenceRef_='u' ;;  # Up
                        'B') promptSequenceRef_='d' ;;  # Down
                        'C') promptSequenceRef_='r' ;;  # Right
                        'D') promptSequenceRef_='l' ;;  # Left
                    esac
                fi
                ;;

            *)  # Non-CSI escape sequence, consume and log it if debug is enabled.
                    #
                    # NOTE: it is certainly possible that reading these extra characters will
                    # break subsequent input, but ctrl-c is always available. Could simply
                    # fail here if it becomes an issue.

                local debugBuffer="${promptChar_}"
                while _readPromptKey promptChar_ 0.05; do
                    debugBuffer+="${promptChar_}"
                done
                debugBinary "Unknown keyboard ESC sequence: " "${debugBuffer}"
                promptSequenceRef_='?'
                ;;
            esac
        return 0
    else
        return 1 # No, so ESC
    fi
}

_clearHint() {
    _promptClearHint=0
    _paintAfterPrompt ''
    cursorTo "${_promptRow}" "${_promptCol}"
}

_hasPromptTimerExpired() {
    if (( ++_promptTimeoutCheckCount >= 5 )); then # about twice a second, so that a shown time left skips no second
        if (( SECONDS >= _promptTimeoutSeconds )); then
            if (( _promptTimeoutSucceeds )); then
                ${_promptSuccessFunction}
            else
                _finalizePrompt _promptCanceledMsgTimeout italic warning
            fi
            return 0
        fi
        _promptTimeoutCheckCount=0
        [[ -n ${_promptTickFunction} ]] && ${_promptTickFunction}
        [[ -n ${_promptStopped} ]] && return 0
        (( _promptDone )) && return 0 # the tick function succeeded
    fi
    return ${_promptCanceledOnTimeoutError}
}

_promptSuccess() {
    _promptResult="$1" # for the public function, which sets the caller's variable
    _finalizePrompt _promptInput "${_promptSuccessColor}"
    return 0
}

_finalizePrompt() {
    local messageVarName="$1"
    local formats=("${@:2}")
    local -n resultMessageRef="${messageVarName}"
    local isError isSecure promptIndex
    local row=${_promptRow} column=${_promptCol} rowsBelow=${_promptExtraRows}

    if [[ ${messageVarName} =~ _promptCancel ]]; then
        isError=1
        isSecure=0 # Force it so we overwrite hint and echo error msg
    else
        isError=0
        isSecure=${ (( _promptEcho )) && echo 0 || echo 1; }
    fi

    # If this was hidden input, we want to keep the hint.
    # Reposition cursor to after the prompt/hint and save it.

    (( isSecure )) && { row=${_promptEndRow}; column=${_promptEndCol}; rowsBelow=0; }
    cursorTo ${row} ${column}
    cursorSave

    # Clear any text after the prompt, including any rows it wrapped onto

    eraseToEndOfLine
    (( _promptMaxChoicesIndex )) && (( rowsBelow += _promptReserveRows - 1 ))
    for (( promptIndex=0; promptIndex < rowsBelow; promptIndex++ )); do
        cursorDownOneAndEraseLine
    done

    # Restore cursor and update result message if we're supposed to and it is not hidden

    cursorRestore
    if (( _promptShowResult )); then
        if (( ! isSecure )); then
            show ${_promptFinalizeArg} "${formats[@]}" literal "${resultMessageRef}" >&${ttyFd}
        elif [[ ! -n ${_promptFinalizeArg} ]]; then
            echo ${_promptFinalizeArg} >&${ttyFd}
        fi
    fi

    # Restore terminal settings, and the cursor if the prompt hid it (choices, hidden input, countdown, waitFor)

    _promptFinishing=1
    cursorShow
    _restoreTerminalModes

    _promptInput='' # it may be a secret
}


SECTION="--+-+-----+-++(-++(---++++(---+( text input support )+---)++++---)++-)++-+------+-+--"

_textPromptSuccess() {
    _promptSuccess "${_promptInput}"
}

SECTION="--+-+-----+-++(-++(---++++(---+( arrow key selection support )+---)++++---)++-)++-+------+-+--"

_arrowPromptSuccess() {
    _promptInput="${_promptChoices[${_promptChoiceIndex}]}"
    _promptSuccess "${_promptChoiceIndex}"
}

SECTION="--+-+-----+-++(-++(---++++(---+( confirm() support )+---)++++---)++-)++-+------+-+--"

_confirmInit() {
    display[0]="${ show -n success literal "${_promptDisplayChoices[0]}"; } ${_promptDisplayChoices[1]}${_promptHint}"
    display[1]="${_promptDisplayChoices[0]} ${ show -n success literal "${_promptDisplayChoices[1]}"; }${_promptHint}"
    _promptClearHint=0
}

_confirmPaint() {
    _paintAfterPrompt "${display[${_promptChoiceIndex}]} "
}

_confirmLeft() {
    (( _promptChoiceIndex == 1 )) && _promptChoiceIndex=0
    _confirmPaint
}

_confirmRight() {
    (( _promptChoiceIndex == 0 )) && _promptChoiceIndex=1
    _confirmPaint
}

SECTION="--+-+-----+-++(-++(---++++(---+( choose() support )+---)++++---)++-)++-+------+-+--"

_chooseInit() {
    # Don't show more items than exist (prevents duplicates)
    local totalItems=$(( _promptMaxChoicesIndex + 1 ))
    if (( totalVisibleItems > totalItems )); then
        totalVisibleItems=${totalItems}
    fi

    # Clamp _promptChoiceIndex to valid range
    if (( _promptChoiceIndex < 0 )); then
        _promptChoiceIndex=0
    elif (( _promptChoiceIndex > _promptMaxChoicesIndex )); then
        _promptChoiceIndex=${_promptMaxChoicesIndex}
    fi

    # Initialize cursor and window position based on startIndex
    if (( _promptChoiceIndex < totalVisibleItems )); then
        # Item fits in first window - no scrolling needed
        cursorRow=${_promptChoiceIndex}
        windowStart=0
    else
        # Need to scroll - position item at top of window
        # But clamp windowStart so we don't scroll past the list end
        local maxWindowStart=$(( _promptMaxChoicesIndex - totalVisibleItems + 1 ))
        if (( maxWindowStart < 0 )); then maxWindowStart=0; fi

        if (( _promptChoiceIndex <= maxWindowStart )); then
            # Can show item at top without scrolling past end
            windowStart=${_promptChoiceIndex}
            cursorRow=0
        else
            # Would scroll past end - position window at end, adjust cursor
            windowStart=${maxWindowStart}
            cursorRow=$(( _promptChoiceIndex - windowStart ))
        fi
    fi
    previousCursorRow=-1
    previousWindowStart=-1
}

_choosePaint() {
    # Check if we need full repaint (window scrolled) or just cursor move
    if (( windowStart != previousWindowStart )); then
        # Window scrolled - redraw all items without clearing all to reduce flicker
        local row=${_promptChoicesStartRow} offset

        for (( offset=0; offset < totalVisibleItems; offset++ )); do
            [[ -n ${_promptStopped} ]] && return
            local promptIndex=$(( (windowStart + offset) % (_promptMaxChoicesIndex + 1) ))

            cursorTo ${row} 0
            eraseToEndOfLine
            if (( offset == cursorRow )); then
                echo -n "  ${_promptChoicesCursor} ${_promptDisplayChoices[${promptIndex}]}"
            else
                echo -n "    ${_promptDisplayChoices[${promptIndex}]}"
            fi

            (( row++ ))

            # Add separator line if needed
            if [[ ${addSeparator} == true ]] && (( offset < totalVisibleItems - 1 )); then
                cursorTo ${row} 0
                eraseToEndOfLine
                echo -n ""
                (( row++ ))
            fi
        done
    else
        # Partial update - only cursor moved within window
        if (( previousCursorRow >= 0 )); then
            # Calculate row position accounting for separators
            local rowOffset=$(( previousCursorRow * rowsPerItem ))
            local row=$(( _promptChoicesStartRow + rowOffset ))

            # Redraw old cursor line (remove cursor)
            local i=$(( (windowStart + previousCursorRow) % (_promptMaxChoicesIndex + 1) ))
            cursorTo ${row} 0
            eraseToEndOfLine
            echo -n "    ${_promptDisplayChoices[${i}]}"
        fi

        # Calculate new row position
        local rowOffset=$(( cursorRow * rowsPerItem ))
        local row=$(( _promptChoicesStartRow + rowOffset ))

        # Redraw new cursor line (add cursor)
        local i=$(( (windowStart + cursorRow) % (_promptMaxChoicesIndex + 1) ))
        cursorTo ${row} 0
        eraseToEndOfLine
        echo -n "  ${_promptChoicesCursor} ${_promptDisplayChoices[${i}]}"
    fi

    # Update previous positions
    previousCursorRow=${cursorRow}
    previousWindowStart=${windowStart}
}

_chooseUp() {
    if (( cursorRow > 0 )); then
        # Move cursor up within window
        (( cursorRow-- ))
        (( _promptChoiceIndex-- ))
    else
        # Cursor at top, scroll window up
        (( _promptChoiceIndex-- ))
        if (( _promptChoiceIndex < 0 )); then
            _promptChoiceIndex=${_promptMaxChoicesIndex}
        fi
        windowStart=$(( (_promptChoiceIndex + (_promptMaxChoicesIndex + 1 )) % (_promptMaxChoicesIndex + 1) ))
    fi
    _choosePaint
}

_chooseDown() {
    if (( cursorRow < totalVisibleItems - 1 && _promptChoiceIndex < _promptMaxChoicesIndex )); then
        # Move cursor down within window
        (( cursorRow++ ))
        (( _promptChoiceIndex++ ))
    else
        # Cursor at bottom, scroll window down
        (( _promptChoiceIndex++ ))
        if (( _promptChoiceIndex > _promptMaxChoicesIndex )); then
            _promptChoiceIndex=0
        fi
        windowStart=$(( (_promptChoiceIndex - cursorRow + (_promptMaxChoicesIndex + 1 )) % (_promptMaxChoicesIndex + 1) ))
    fi
    _choosePaint
}

SECTION="--+-+-----+-++(-++(---++++(---+( countdown() and waitFor() support )+---)++++---)++-)++-+------+-+--"

_timedPromptInit() {
    _promptClearHint=0 # the hint stays, after the time
    _timedPromptShown=''
    cursorHide # nothing is typed, and a cursor jumping about as the time is painted is distracting
}

# Paints the time left after the prompt, in _timedPromptFormat (e.g. 'in %s'), never below _timedPromptMinimum

_timedPromptPaint() {
    local remaining=$(( _promptTimeoutSeconds - SECONDS ))
    (( remaining < _timedPromptMinimum )) && remaining=${_timedPromptMinimum}
    local left time; _promptTimeLeft ${remaining} ${_promptTimeoutSeconds} left
    printf -v time "${_timedPromptFormat}" "${left}"
    [[ ${time} == "${_timedPromptShown}" ]] && return 0 # unchanged since the last paint
    _timedPromptShown="${time}"
    _paintAfterPrompt "${ show -n bold "${time}"; }${_promptHint} "
}

# Sets the named var to a time left in seconds, as the whole time calls for, so that its form does not change as it
# counts down: 45s, else 1:30, else 2:00:00, else 3d 04:00:00. A unit is used once the whole time is more than one of
# it, so that an hour counts down from 60:00, not 1:00:00. Args: seconds totalSeconds resultVar

_promptTimeLeft() {
    local seconds=$1 total=$2
    local -n timeLeftRef=$3
    local days=$(( seconds / 86400 )) hours=$(( seconds % 86400 / 3600 )) minutes=$(( seconds % 3600 / 60 ))
    local secs=$(( seconds % 60 ))
    if (( total > 86400 )); then
        printf -v timeLeftRef '%dd %02d:%02d:%02d' ${days} ${hours} ${minutes} ${secs}
    elif (( total > 3600 )); then
        printf -v timeLeftRef '%d:%02d:%02d' $(( seconds / 3600 )) ${minutes} ${secs}
    elif (( total > 60 )); then
        printf -v timeLeftRef '%d:%02d' $(( seconds / 60 )) ${secs}
    else
        timeLeftRef="${seconds}s"
    fi
}

_timedPromptSuccess() {
    _promptInput="${_timedPromptDoneLabel}"
    _promptSuccess 0
}

# waitFor's tick: run the check, and end the prompt if it succeeds, else paint the time left

_waitForTick() {
    local promptCheckStatus_ promptBefore_="${_promptCount} ${SECONDS} ${EPOCHSECONDS}"
    _withOwnPromptState "${_waitForCheck[@]}"
    promptCheckStatus_=$?
    _afterCallersCode ${promptBefore_}
    (( _promptShowAgain )) && _showPromptAgain
    [[ -n ${_promptStopped} ]] && return
    if (( promptCheckStatus_ == 0 )); then
        _timedPromptSuccess
        _promptDone=1
    else
        _timedPromptPaint
    fi
}
