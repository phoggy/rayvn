#!/usr/bin/env bash

# Tests for prompt.sh public functions: request, secureRequest, confirm, choose, countdown, waitFor
#
# Uses rayvnTest_ModifiableFunctions=1 to override terminal functions with mocks,
# and startInputSimulation/stopInputSimulation to inject keystrokes via stdinFd.

main() {
    init "$@"

    # request tests
    testRequestBasicInput
    testRequestStyledPromptColumn
    testWrappedPrompts
    testVisibleWidth
    testRequestKeepsCallerVariables
    testCallersVariableNames
    testChooseHintsAtItemsNotVisible
    testRequestEmptyInputCancelOnEmpty
    testRequestEmptyInputAllowed
    testRequestEscapeCancel
    testRequestHiddenInput
    testRequestIgnoresLongKeySequences
    testRequestTimeout
    testEarlySequenceWithPause
    testTerminalModesAreKeptUntilRestored
    testPromptStateIsAllKeptApart

    # secureRequest tests
    testSecretInputIsNotExported
    testSecureRequestBasicInput
    testSecureRequestEscapeCancel
    testSecureRequestNoNewline

    # confirm tests
    testConfirmSelectFirstAnswer
    testConfirmSelectSecondViaArrowRight
    testConfirmSelectFirstViaArrowLeft
    testConfirmApplicationCursorArrows
    testConfirmDefaultAnswerTwo
    testConfirmEscapeCancel
    testConfirmTimeout

    # choose tests
    testChooseSelectFirst
    testChooseNavigateDownAndSelect
    testChooseApplicationCursorArrows
    testChooseNavigateUpWrapsAround
    testChooseStartIndex
    testChooseEscapeCancel
    testChooseTimeout

    # countdown tests
    testCountdownEnterGoesAhead
    testCountdownEscapeCancels
    testCountdownGoesAheadAtZero
    testCountdownArrowsDoNotRestart

    # waitFor tests
    testWaitForCheckSucceeds
    testWaitForTimeout
    testWaitForEscapeCancels
    testWaitForIgnoresEnter
    testTimeLeftFormats

    # choose layout calculation tests
    testRowsPerItem
    testExtraLines
    testTotalVisibleItemsWithExplicitMax
    testTotalVisibleItemsClampsToItemCount
    testTotalVisibleItemsFromTerminalHeight
    testReserveRowsNoSeparator
    testReserveRowsWithSeparator
    testNonVisibleItemCount

    return 0
}

init() {
    _installMocks

    # process any debug args
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
}

_installMocks() {

    # Shadow /bin/stty with a no-op
    stty() { :; }

    # Return fixed cursor position via nameref params
    cursorPosition() {
        local -n _cpRowRef="$1"
        local -n _cpColRef="$2"
        _cpRowRef=10
        _cpColRef=1
    }

    # Call mocked cursorPosition instead of real terminal queries
    reserveRows() {
        cursorPosition _cursorRow _cursorCol
    }

    # All other terminal functions — no-ops
    cursorTo() { :; }
    cursorToColumn() { :; }
    cursorToColumnAndEraseToEndOfLine() { :; }
    cursorSave() { :; }
    cursorRestore() { :; }
    cursorHide() { :; }
    cursorShow() { :; }
    cursorUp() { :; }
    cursorUpOneAndEraseLine() { :; }
    cursorDownOneAndEraseLine() { :; }
    eraseToEndOfLine() { :; }
    eraseCurrentLine() { :; }
    clearTerminal() { :; }

    # Set variables that _init_rayvn_terminal skips when isInteractive=0
    declare -gi _cursorRow=10
    declare -gi _cursorCol=1
}

# --- wrapped prompt tests ---

# When the prompt and its hint wrap, the answer must go right after the prompt, on the row where the prompt ends, and
# the rows that the hint wrapped onto must be cleared. The mocks say that the cursor is on row 10 after both are shown.
# The 28 character prompt puts the answer at column 32 if it does not wrap itself.

testWrappedPrompts() {
    local prompt='Have you backed up your key?'
    _testWrappedPrompt 40 '9 32' 1 '' request "${prompt}" result
    _testWrappedPrompt 38 '10 2' 0 '' secureRequest "${prompt}" result  # keeps its hint, so ends after it
    _testWrappedPrompt 40 '9 32' 5 '' confirm "${prompt}" yes no result # 2, with the answers, and 3 below
    _testWrappedPrompt 40 '9 32' 4 12 choose "${prompt}" items result   # 1, and 3 for its items
    _testWrappedPrompt 40 '9 32' 1 '' countdown "${prompt}" 60

    # The prompt itself wraps, then its hint does too, or not

    _testWrappedPrompt 20 '9 12' 1 '' request "${prompt}" result
    _testWrappedPrompt 30 '10 2' 0 '' request "${prompt}" result

    # A recording says which row the prompt starts on, not where the cursor is

    RAYVN_CURSOR_ROW=10 _testWrappedPrompt 40 '10 32' 4 13 choose "${prompt}" items result

    # Nothing wraps

    _testWrappedPrompt 100 '10 32' 0 '' request "${prompt}" result
    _testWrappedPrompt 100 '10 32' 3 12 choose "${prompt}" items result
}

# Escape sequences take no columns, and a character takes one, even where bash counts bytes (a locale without UTF-8)

testVisibleWidth() {
    local locale width functions; functions="${ declare -f _setVisibleWidth stripAnsi; }"
    for locale in C en_US.UTF-8; do
        width="${ env LC_ALL=${locale} bash -c "${functions}"$'\n_setVisibleWidth w "$1"; echo "${w}"' _ $'\e[1m↑↓ é\e[0m x'; }"
        assertEqual 6 "${width}" "visible width in the ${locale} locale"
    done
}

# Args: columns answerPosition clearedRows firstItemRow command...

_testWrappedPrompt() {
    (
        local columns=$1 expectedPosition="$2" expectedCleared=$3 expectedItemRow=$4 result='' # used by the prompt
        local items=(yes later) position='' cleared=0
        terminalSize() { local -n _tsRowsRef=$1 _tsColsRef=$2; _tsRowsRef=24; _tsColsRef=${columns}; }
        cursorTo() { position="$1 $2"; }
        cursorDownOneAndEraseLine() { (( cleared++ )); }

        startInputSimulation $'a\n'
        "${@:5}"
        stopInputSimulation
        assertEqual "${expectedPosition}" "${position}" "$5 at ${columns} columns: answer position"
        assertEqual "${expectedCleared}" "${cleared}" "$5 at ${columns} columns: rows cleared"
        [[ -z ${expectedItemRow} ]] ||
            assertEqual "${expectedItemRow}" "${_promptChoicesStartRow}" "$5 at ${columns} columns: first item's row"
    ) || exit 1
}

# --- request tests ---

testRequestBasicInput() {
    (
        local result exitCode
        startInputSimulation $'hello\n'
        request "Name" result false
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "request basic input: exit code"
        assertEqual "hello" "${result}" "request basic input: result"
    ) || exit 1
}

# The input column counts only the visible prompt: escape sequences styling part of it take no columns.

testRequestStyledPromptColumn() {
    (
        local result plainCol
        startInputSimulation $'a\n'
        request "Name for path" result false
        stopInputSimulation
        plainCol=${_promptCol}

        startInputSimulation $'a\n'
        request $'Name for \e[1;34mpath\e[0m' result false
        stopInputSimulation
        assertEqual "${plainCol}" "${_promptCol}" "a styled prompt must put input in the same column as a plain one"
    ) || exit 1
}

# A caller's own variables are untouched, even those with the names the prompt uses internally (e.g. key).

testRequestKeepsCallerVariables() {
    (
        local result key='mine' c='mine'
        startInputSimulation $'hello\n'
        request "Name" result false
        stopInputSimulation
        assertEqual "hello" "${result}" "request keeps caller variables: result"
        assertEqual "mine" "${key}" "request must not change the caller's key"
        assertEqual "mine" "${c}" "request must not change the caller's c"
    ) || exit 1
}

# The variables a caller names can have any names, even ones that the prompts could well use themselves.

testCallersVariableNames() {
    local _name
    for _name in key prompt value result resultVarName choices promptChoices args hint timeout startIndex show display i seconds; do
        ( _testCallersVariableName ${_name} ) || exit 1
    done
}

_testCallersVariableName() {
    local _case="with a variable named $1" _items=(a b c) _checkCalls=0
    local $1=''; local -n _varRef=$1

    startInputSimulation $'hello\n'; request 'Name' $1; stopInputSimulation
    assertEqual 'hello' "${_varRef}" "request ${_case}"
    assertEqual '' "${_promptResult}" "the answer must not be kept"
    startInputSimulation $'hidden\n'; secureRequest 'Name' $1; stopInputSimulation
    assertEqual 'hidden' "${_varRef}" "secureRequest ${_case}"
    assertEqual '' "${_promptResult}${_promptInput}" "a secret must not be kept"
    startInputSimulation $'\e'; request 'Name' $1; stopInputSimulation
    assertEqual 'hidden' "${_varRef}" "a cancelled request must not change it, ${_case}"
    startInputSimulation $'\e[C\n'; confirm 'Sure?' yes no $1; stopInputSimulation
    assertEqual 1 "${_varRef}" "confirm ${_case}"
    startInputSimulation $'\e[B\e[B\n'; choose 'Pick' _items $1 false 0 0 3; stopInputSimulation
    assertEqual 2 "${_varRef}" "choose ${_case}"
    startInputSimulation ''; waitFor 'Waiting' 30 '✔' _secondCallSucceeds $1; stopInputSimulation
    assertEqual 'found it' "${_varRef}" "waitFor's check ${_case}"

    unset -n _varRef; unset $1
    local -a $1; local -n _arrayRef=$1; _arrayRef=(a b c)
    local _picked=''
    startInputSimulation $'\e[B\n'; choose 'Pick' $1 _picked false 0 0 3; stopInputSimulation
    assertEqual 1 "${_picked}" "choose ${_case}, the choices"
}

# Choose says how many items do not fit, and leaves a caller's hint alone.

testChooseHintsAtItemsNotVisible() {
    (
        local hint='mine' items=(a b c d e) picked shown
        shown="${ startInputSimulation $'\n'; choose 'Pick' items picked false 0 0 3 2>&1; stopInputSimulation; }"
        assertEqual 'mine' "${hint}" "choose must not change the caller's hint"
        assertContains '2 items not visible' "${_promptHint}${shown}" "choose must say how many items do not fit"
    ) || exit 1
}

testRequestEmptyInputCancelOnEmpty() {
    (
        local exitCode
        startInputSimulation $'\n'
        request "Name" result true
        exitCode=$?
        stopInputSimulation
        assertEqual "1" "${exitCode}" "request empty input cancel on empty: exit code"
    ) || exit 1
}

testRequestEmptyInputAllowed() {
    (
        local result exitCode
        startInputSimulation $'\n'
        request "Name" result false
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "request empty input allowed: exit code"
        assertEqual "" "${result}" "request empty input allowed: result"
    ) || exit 1
}

testRequestEscapeCancel() {
    (
        local exitCode
        startInputSimulation $'\e'
        request "Name" result false
        exitCode=$?
        stopInputSimulation
        assertEqual "130" "${exitCode}" "request escape cancel: exit code"
    ) || exit 1
}

testRequestHiddenInput() {
    (
        local result exitCode
        startInputSimulation $'secret\n'
        request "Password" result false 30 true
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "request hidden input: exit code"
        assertEqual "secret" "${result}" "request hidden input: result"
    ) || exit 1
}

# Keys that send a sequence with parameters must leave none of it in the answer

testRequestIgnoresLongKeySequences() {
    (
        local keys result
        for keys in '3~' '5~' '15~' '1;5A' '1;2D' '[A' 'H'; do # Delete, Page Up, F5, ctrl-up, shift-left, F1, Home
            startInputSimulation $'hun\e['"${keys}"$'ter2\n'
            request "Name" result false
            stopInputSimulation
            assertEqual 'hunter2' "${result}" "after ESC [ ${keys}"
        done
    ) || exit 1
}

testRequestTimeout() {
    (
        local exitCode
        startInputSimulation ''
        request "Name" result false 1
        exitCode=$?
        stopInputSimulation
        assertEqual "124" "${exitCode}" "request timeout: exit code"
    ) || exit 1
}

# --- secureRequest tests ---

# What is typed must not be passed on to other programs, even if the prompt's variables are in the environment

testSecretInputIsNotExported() {
    local output; output="${ _promptResult='' _promptInput='' bash -c '
        source rayvn.up rayvn/prompt
        _promptResult=typed _promptInput=typed
        env | grep -c "=typed$" || true' 2>&1; }"
    assertEqual 0 "${output}"
}

testSecureRequestBasicInput() {
    (
        local result exitCode
        startInputSimulation $'password\n'
        secureRequest "Password" result
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "secureRequest basic input: exit code"
        assertEqual "password" "${result}" "secureRequest basic input: result"
    ) || exit 1
}

testSecureRequestNoNewline() {
    (
        local result
        startInputSimulation $'typed\e'
        secureRequest -n 'Name' result
        stopInputSimulation
        assertEqual '-n' "${_promptFinalizeArg}" "secureRequest must pass on -n"
        assertEqual '' "${_promptInput}" "what was typed before a cancel must not be kept"
    ) || exit 1
}

testSecureRequestEscapeCancel() {
    (
        local exitCode
        startInputSimulation $'\e'
        secureRequest "Password" result
        exitCode=$?
        stopInputSimulation
        assertEqual "130" "${exitCode}" "secureRequest escape cancel: exit code"
    ) || exit 1
}

# --- confirm tests ---

testConfirmSelectFirstAnswer() {
    (
        local result exitCode
        startInputSimulation $'\n'
        confirm "Continue?" "yes" "no" result
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "confirm select first answer: exit code"
        assertEqual "0" "${result}" "confirm select first answer: result"
    ) || exit 1
}

testConfirmSelectSecondViaArrowRight() {
    (
        local result exitCode
        startInputSimulation $'\e[C\n'
        confirm "Continue?" "yes" "no" result
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "confirm select second via arrow right: exit code"
        assertEqual "1" "${result}" "confirm select second via arrow right: result"
    ) || exit 1
}

testConfirmSelectFirstViaArrowLeft() {
    (
        local result exitCode
        startInputSimulation $'\e[C\e[D\n'
        confirm "Continue?" "yes" "no" result
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "confirm select first via arrow left: exit code"
        assertEqual "0" "${result}" "confirm select first via arrow left: result"
    ) || exit 1
}

# In application cursor mode, terminals send arrow keys as ESC O C rather than ESC [ C

testConfirmApplicationCursorArrows() {
    (
        local result exitCode
        startInputSimulation $'\eOC\n'
        confirm "Continue?" "yes" "no" result
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "confirm with an application cursor arrow: exit code"
        assertEqual "1" "${result}" "confirm with an application cursor arrow: result"
    ) || exit 1
}

testConfirmDefaultAnswerTwo() {
    (
        local result exitCode
        startInputSimulation $'\n'
        confirm "Continue?" "yes" "no" result true
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "confirm default answer two: exit code"
        assertEqual "1" "${result}" "confirm default answer two: result"
    ) || exit 1
}

testConfirmEscapeCancel() {
    (
        local exitCode
        startInputSimulation $'\e'
        confirm "Continue?" "yes" "no" result
        exitCode=$?
        stopInputSimulation
        assertEqual "130" "${exitCode}" "confirm escape cancel: exit code"
    ) || exit 1
}

testConfirmTimeout() {
    (
        local exitCode
        startInputSimulation ''
        confirm "Continue?" "yes" "no" result false 1
        exitCode=$?
        stopInputSimulation
        assertEqual "124" "${exitCode}" "confirm timeout: exit code"
    ) || exit 1
}

# --- countdown tests ---

testCountdownEnterGoesAhead() {
    (
        local exitCode start=${EPOCHSECONDS}
        startInputSimulation $'\n'
        countdown "Opening the page" 30
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "countdown enter: exit code"
        (( EPOCHSECONDS - start < 10 )) || fail "countdown enter: must go ahead at once, not wait for the count"
    ) || exit 1
}

testCountdownEscapeCancels() {
    (
        local exitCode
        startInputSimulation $'\e'
        countdown "Opening the page" 30
        exitCode=$?
        stopInputSimulation
        assertEqual "130" "${exitCode}" "countdown escape: exit code"
    ) || exit 1
}

testCountdownGoesAheadAtZero() {
    (
        local exitCode
        startInputSimulation ''
        countdown "Opening the page" 1
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "countdown at zero: exit code (goes ahead, not a timeout)"
    ) || exit 1
}

testCountdownArrowsDoNotRestart() {
    (
        local exitCode start=${EPOCHSECONDS}
        startInputSimulation $'\e[A\e[B'
        countdown "Opening the page" 2
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "countdown arrows: exit code"
        (( EPOCHSECONDS - start < 6 )) || fail "countdown arrows: must not restart the count"
    ) || exit 1
}

# --- waitFor tests ---

# A waitFor check that succeeds on its second call, setting the named var

_secondCallSucceeds() {
    local -n foundRef=$1
    (( ++_checkCalls >= 2 )) || return 1
    foundRef='found it'
}

testWaitForCheckSucceeds() {
    (
        local exitCode found='' _checkCalls=0
        startInputSimulation ''
        waitFor "Waiting" 30 '✔' _secondCallSucceeds found
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "waitFor success: exit code"
        assertEqual 'found it' "${found}" "waitFor success: the check sets the caller's variable"
        assertEqual 2 ${_checkCalls} "waitFor success: checks until it succeeds"
    ) || exit 1
}

testWaitForTimeout() {
    (
        local exitCode
        startInputSimulation ''
        waitFor "Waiting" 1 '✔' false
        exitCode=$?
        stopInputSimulation
        assertEqual "124" "${exitCode}" "waitFor timeout: exit code"
    ) || exit 1
}

testWaitForEscapeCancels() {
    (
        local exitCode
        startInputSimulation $'\e'
        waitFor "Waiting" 30 '✔' false
        exitCode=$?
        stopInputSimulation
        assertEqual "130" "${exitCode}" "waitFor escape: exit code"
    ) || exit 1
}

testWaitForIgnoresEnter() {
    (
        local exitCode
        startInputSimulation $'\n'
        waitFor "Waiting" 1 '✔' false
        exitCode=$?
        stopInputSimulation
        assertEqual "124" "${exitCode}" "waitFor enter: must not end the wait"
    ) || exit 1
}

# The time left, in the form the whole time calls for: seconds, minutes, hours or days

testTimeLeftFormats() {
    local left
    _promptTimeLeft 5 5 left; assertEqual '5s' "${left}" "time left: seconds"
    _promptTimeLeft 60 60 left; assertEqual '60s' "${left}" "time left: a minute, as seconds"
    _promptTimeLeft 90 90 left; assertEqual '1:30' "${left}" "time left: minutes"
    _promptTimeLeft 5 90 left; assertEqual '0:05' "${left}" "time left: minutes, near the end"
    _promptTimeLeft 3600 3600 left; assertEqual '60:00' "${left}" "time left: an hour, as minutes"
    _promptTimeLeft 7200 7200 left; assertEqual '2:00:00' "${left}" "time left: hours"
    _promptTimeLeft 59 7200 left; assertEqual '0:00:59' "${left}" "time left: hours, near the end"
    _promptTimeLeft 86400 86400 left; assertEqual '24:00:00' "${left}" "time left: a day, as hours"
    _promptTimeLeft 273600 273600 left; assertEqual '3d 04:00:00' "${left}" "time left: days"
    _promptTimeLeft 61 273600 left; assertEqual '0d 00:01:01' "${left}" "time left: days, near the end"
}

# --- choose tests ---

testChooseSelectFirst() {
    (
        local choices=("Option A" "Option B" "Option C")
        local result exitCode
        startInputSimulation $'\n'
        choose "Pick" choices result false 0 0 3
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "choose select first: exit code"
        assertEqual "0" "${result}" "choose select first: result"
    ) || exit 1
}

testChooseNavigateDownAndSelect() {
    (
        local choices=("Option A" "Option B" "Option C")
        local result exitCode
        startInputSimulation $'\e[B\e[B\n'
        choose "Pick" choices result false 0 0 3
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "choose navigate down and select: exit code"
        assertEqual "2" "${result}" "choose navigate down and select: result"
    ) || exit 1
}

testChooseApplicationCursorArrows() {
    (
        local choices=("Option A" "Option B" "Option C")
        local result exitCode
        startInputSimulation $'\eOB\eOB\eOA\n'
        choose "Pick" choices result false 0 0 3
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "choose with application cursor arrows: exit code"
        assertEqual "1" "${result}" "choose with application cursor arrows: result"
    ) || exit 1
}

testChooseNavigateUpWrapsAround() {
    (
        local choices=("Option A" "Option B" "Option C")
        local result exitCode
        startInputSimulation $'\e[A\n'
        choose "Pick" choices result false 0 0 3
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "choose navigate up wraps around: exit code"
        assertEqual "2" "${result}" "choose navigate up wraps around: result"
    ) || exit 1
}

testChooseStartIndex() {
    (
        local choices=("Option A" "Option B" "Option C")
        local result exitCode
        startInputSimulation $'\n'
        choose "Pick" choices result false 2 0 3
        exitCode=$?
        stopInputSimulation
        assertEqual "0" "${exitCode}" "choose start index: exit code"
        assertEqual "2" "${result}" "choose start index: result"
    ) || exit 1
}

testChooseEscapeCancel() {
    (
        local choices=("Option A" "Option B" "Option C")
        local exitCode
        startInputSimulation $'\e'
        choose "Pick" choices result false 0 0 3
        exitCode=$?
        stopInputSimulation
        assertEqual "130" "${exitCode}" "choose escape cancel: exit code"
    ) || exit 1
}

testChooseTimeout() {
    (
        local choices=("Option A" "Option B" "Option C")
        local exitCode
        startInputSimulation ''
        choose "Pick" choices result false 0 0 3 1
        exitCode=$?
        stopInputSimulation
        assertEqual "124" "${exitCode}" "choose timeout: exit code"
    ) || exit 1
}

# --- choose layout calculation tests ---
#
# The interactive terminal parts of choose() (cursor, keyboard, stty) cannot easily
# be tested in an automated way since those functions are readonly and write directly
# to /dev/tty. These tests verify the reserveRows/totalVisibleItems calculation logic.

# Replicate the choose() calculation to test it
_calculateLayout() {
    local itemCount="$1"
    local addSeparator="$2"
    local maxVisibleItems="$3"
    local availableRows="$4"

    [[ ${addSeparator} == true ]] && _rowsPerItem=2 || _rowsPerItem=1
    _extraLines=${ (( _rowsPerItem == 1 )) && echo 2 || echo 1; }

    if (( maxVisibleItems > 0 )); then
        if (( maxVisibleItems > itemCount )); then
            _totalVisibleItems=${itemCount}
        else
            _totalVisibleItems=${maxVisibleItems}
        fi
    else
        local visibleRows=$(( availableRows - 6 ))
        _totalVisibleItems=$(( visibleRows / _rowsPerItem ))
        (( _totalVisibleItems > itemCount )) && _totalVisibleItems=${itemCount}
    fi

    _reserveRows=$(( (_totalVisibleItems * _rowsPerItem) + _extraLines ))
    _nonVisibleItems=0
    (( _totalVisibleItems < itemCount )) && _nonVisibleItems=$(( itemCount - _totalVisibleItems ))
}

testRowsPerItem() {
    _calculateLayout 10 false 0 50
    assertEqual 1 "${_rowsPerItem}" "rowsPerItem should be 1 without separator"

    _calculateLayout 10 true 0 50
    assertEqual 2 "${_rowsPerItem}" "rowsPerItem should be 2 with separator"
}

testExtraLines() {
    _calculateLayout 10 false 0 50
    assertEqual 2 "${_extraLines}" "extraLines should be 2 without separator"

    _calculateLayout 10 true 0 50
    assertEqual 1 "${_extraLines}" "extraLines should be 1 with separator"
}

testTotalVisibleItemsWithExplicitMax() {
    # maxVisibleItems=5, itemCount=10: should show 5
    _calculateLayout 10 false 5 50
    assertEqual 5 "${_totalVisibleItems}" "should respect maxVisibleItems"

    # maxVisibleItems=5, itemCount=3: should clamp to 3
    _calculateLayout 3 false 5 50
    assertEqual 3 "${_totalVisibleItems}" "should clamp to itemCount when fewer items than max"
}

testTotalVisibleItemsClampsToItemCount() {
    # Large terminal, few items: should clamp to itemCount
    _calculateLayout 3 false 0 100
    assertEqual 3 "${_totalVisibleItems}" "should clamp to itemCount with large terminal"

    # With separator
    _calculateLayout 4 true 0 100
    assertEqual 4 "${_totalVisibleItems}" "should clamp to itemCount with separator and large terminal"
}

testTotalVisibleItemsFromTerminalHeight() {
    # availableRows=30, -6 = 24 visible rows, rowsPerItem=1: 24 items fit
    _calculateLayout 50 false 0 30
    assertEqual 24 "${_totalVisibleItems}" "should calculate from terminal height without separator"

    # availableRows=30, -6 = 24 visible rows, rowsPerItem=2: 12 items fit
    _calculateLayout 50 true 0 30
    assertEqual 12 "${_totalVisibleItems}" "should calculate from terminal height with separator"

    # Small terminal: availableRows=10, -6 = 4 visible rows, rowsPerItem=1: 4 items
    _calculateLayout 50 false 0 10
    assertEqual 4 "${_totalVisibleItems}" "should handle small terminal"
}

testReserveRowsNoSeparator() {
    # 5 items visible, rowsPerItem=1, extraLines=2: (5*1)+2 = 7
    _calculateLayout 5 false 0 50
    assertEqual 7 "${_reserveRows}" "reserveRows for 5 items, no separator"

    # 10 items visible (explicit max), rowsPerItem=1, extraLines=2: (10*1)+2 = 12
    _calculateLayout 20 false 10 50
    assertEqual 12 "${_reserveRows}" "reserveRows for 10 visible items, no separator"
}

testReserveRowsWithSeparator() {
    # 5 items visible, rowsPerItem=2, extraLines=1: (5*2)+1 = 11
    _calculateLayout 5 true 0 50
    assertEqual 11 "${_reserveRows}" "reserveRows for 5 items, with separator"

    # 10 items visible (explicit max), rowsPerItem=2, extraLines=1: (10*2)+1 = 21
    _calculateLayout 20 true 10 50
    assertEqual 21 "${_reserveRows}" "reserveRows for 10 visible items, with separator"
}

testNonVisibleItemCount() {
    # All items visible
    _calculateLayout 5 false 0 50
    assertEqual 0 "${_nonVisibleItems}" "no non-visible items when all fit"

    # 50 items, 24 visible rows: 50-24 = 26 non-visible
    _calculateLayout 50 false 0 30
    assertEqual 26 "${_nonVisibleItems}" "should report correct non-visible count"

    # Explicit max: 20 items, show 5: 15 non-visible
    _calculateLayout 20 false 5 50
    assertEqual 15 "${_nonVisibleItems}" "should report non-visible with explicit max"
}

# Boot

[[ -t 1 && -t 2 ]] || declare -gx rayvnTest_Force24BitColor=1
# A sequence typed before the terminal said where its cursor is may arrive in parts, but ESC and a pause is only ESC

testEarlySequenceWithPause() {
    local sequence
    declare -ga _cursorTypedAhead=('[' '' B '' x)
    _readPromptEscapeSequence sequence || fail "not taken as a sequence"
    assertEqual 'd' "${sequence}"
    assertEqual ' x' "${_cursorTypedAhead[*]}" "what follows it must be left"
    declare -ga _cursorTypedAhead=('' '[' B)
    _readPromptEscapeSequence sequence && fail "must be only ESC"
    declare -ga _cursorTypedAhead=()
}

# If the program that puts them back is ended, e.g. by a ctrl-c, they are put back on exit

testTerminalModesAreKeptUntilRestored() {
    (
        eval "${ declare -f _restoreTerminalModes | gsed 's/<&${_terminalFd}//'; }" # there is no terminal
        declare -g _savedTerminalModes='saved' restored=''
        stty() { return 130; }
        _restoreTerminalModes && fail "must fail"
        assertEqual 'saved' "${_savedTerminalModes}"
        stty() { restored="$1"; return 1; } # as GNU's does on macOS, though it works
        _restoreTerminalModes || fail
        assertEqual 'saved, now ' "${restored}, now ${_savedTerminalModes}"
    ) || fail
}

# All of a prompt's state must be hidden from another that a program's code shows at it

testPromptStateIsAllKeptApart() {
    local own name names
    own=" ${ declare -f _withOwnPromptState; } "
    own="${own//[;$'\n']/ }"
    names="${ gsed -nE 's/^ *declare -ga? (_[A-Za-z]+).*/\1/p' "${BASH_SOURCE[0]%/*}/../lib/prompt.sh"; }"
    assertContains '_promptInput' "${names}"
    for name in ${names}; do
        case ${name} in
            _promptKeysFd | _promptCount | _promptSignals | _promptNoteSignals | _promptStopped) ;; # shared
            *) assertContains " ${name} " "${own}" "_withOwnPromptState must have ${name}" ;;
        esac
    done
}

rayvnTest_ModifiableFunctions=1
source rayvn.up 'rayvn/prompt' 'rayvn/test'
main "$@"
