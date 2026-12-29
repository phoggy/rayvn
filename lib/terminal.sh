#!/usr/bin/env bash

# shellcheck disable=SC2120,SC2155

# Terminal operations.
# Use via: require 'rayvn/terminal'

# ◇ Hide the terminal cursor.

cursorHide() {
    echo -n $'\e[?25l' >&${ttyFd}
}

# ◇ Show the terminal cursor.

cursorShow() {
    echo -n $'\e[?25h' >&${ttyFd}
}

# ◇ Read the current terminal size.
#
# · ARGS
#
#   rowsVarRef (stringRef)  Receives the 1-based row size.
#   colsVarRef (stringRef)  Receives the 1-based column size.
#
# · EXAMPLE
#
#   terminalSize rows cols
#   echo "Terminal is ${rows} rows by ${cols} columns"

terminalSize() {
    local -n rowsRef_="$1"
    local -n colsRef_="$2"
    read -r rowsRef_ colsRef_ < <(stty size <&${ttyFd})
}

# ◇ Run a command that asks for input at the terminal, or shows something there, so that it works even when the program's
#   output is redirected (e.g. 'program > file'). While it runs, this library's functions, and output sent to ${ttyFd},
#   use the terminal rather than being discarded. If there is no terminal, only runs the command. The prompts in
#   'rayvn/prompt' do this themselves.
#
# · ARGS
#
#   command (string)  The command, usually a function, to run in this shell.
#   [arg...]          Its arguments.
#
# · NOTES
#
#   Returns the command's status.

withTerminal() {
    # No local variables: they could hide the caller's from the command
    if (( isInteractive )) || [[ -z ${_terminalFd} ]]; then
        "$@"
    else
        eval '"$@"'" ${ttyFd}>&${_terminalFd}"
    fi
}

# ◇ Read the current cursor position. Fails if the terminal does not reply within about 5 seconds, or is gone.
#
# · ARGS
#
#   rowVarRef (stringRef)  Receives the 1-based row number.
#   colVarRef (stringRef)  Receives the 1-based column number.
#
# · ENV VARS
#
#   RAYVN_CURSOR_ROW  If set, the terminal is not asked: the row is this value, and the column 1. For recordings.
#
# · NOTES
#
#   Keys typed before the terminal replies are read and dropped, except when a prompt in rayvn/prompt calls this.
#
# · EXAMPLE
#
#   local row col
#   cursorPosition row col
#   echo "Cursor is at row $row, col $col"

cursorPosition() {
    local -n rowRef_="$1"
    local -n colRef_="$2"

    # Allow asciinema recordings to pre-set the row so the CPR query/response
    # cycle can be skipped, avoiding a non-deterministic race between expect's
    # injected response and asciinema's own auto-response to \e[6n.
    if [[ -n ${RAYVN_CURSOR_ROW:-} ]]; then
        rowRef_=${RAYVN_CURSOR_ROW}
        colRef_=1
        return 0
    fi

    # Read until the reply is complete: it may follow keys typed ahead. A terminal that cannot reply must not hang us.

    local response_='' char_ status_ wasSaved_=0 deadline_=$(( EPOCHSECONDS + 5 )) now_ last_=${EPOCHREALTIME/[.,]/}
    local keepTyped_=${_cursorKeepsTyped}
    local -A pauseBefore_=()
    local -a typedAhead_=()
    (( keepTyped_ )) && { typedAhead_=("${_cursorTypedAhead[@]}"); _cursorTypedAhead=(); }
    _cursorKeepsTyped=0
    _terminalModesSaved && wasSaved_=1
    _setTerminalModes -icanon -echo min 1 time 0
    if (( keepTyped_ )) && [[ -n ${_promptStopped} ]]; then # by a signal, so do not wait for the terminal
        (( wasSaved_ )) || _restoreTerminalModes
        return 1
    fi
    echo -n $'\e[6n' >&${ttyFd}
    while (( EPOCHSECONDS < deadline_ )); do
        if (( keepTyped_ )); then

            # As a prompt does, and for a short time: a ctrl-c just before read waits is only seen once its time runs out,
            # and may then be lost if its trap runs

            _readPromptKey char_ 0.1
            status_=$?
            [[ -n ${_promptStopped} ]] && break
            (( _promptShowAgain )) && break # a trap showed another prompt, which may have had the reply
            (( status_ > 128 )) && continue # none yet
            (( status_ )) && break # the terminal is gone
            char_="${char_:-$'\n'}"
        else
            IFS= read -r -d '' -n1 -t $(( deadline_ - EPOCHSECONDS )) char_ <&${ttyFd} || break
        fi
        now_=${EPOCHREALTIME/[.,]/}
        (( now_ - last_ >= 100000 )) && pauseBefore_[${#response_}]=1
        last_=${now_}
        response_+="${char_}"
        [[ ${response_} =~ ${_cursorParsePattern} ]] && break
    done
    (( wasSaved_ )) || _restoreTerminalModes
    (( keepTyped_ )) && [[ -n ${_promptStopped} ]] && return 1

    # Parse ESC[row;colR

    if [[ ${response_} =~ ${_cursorParsePattern} ]]; then
        rowRef_=${BASH_REMATCH[1]}
        colRef_=${BASH_REMATCH[2]}
    elif ! (( keepTyped_ && _promptShowAgain )); then
        _restoreTerminalModes # a prompt's, since fail may end only a subshell
        fail "this terminal did not say where its cursor is, which is needed to ask for input"
    fi
    (( keepTyped_ )) || return 0

    # A prompt reads what was typed before the reply later: each key, and '' for a pause, which tells ESC from a sequence

    local i_ typed_="${response_%"${BASH_REMATCH[0]}"}"
    _cursorTypedAhead=("${typedAhead_[@]}")
    for (( i_ = 0; i_ < ${#typed_}; i_++ )); do
        [[ -v pauseBefore_[${i_}] ]] && _cursorTypedAhead+=('')
        _cursorTypedAhead+=("${typed_:${i_}:1}")
    done
    [[ -v pauseBefore_[${i_}] ]] && _cursorTypedAhead+=('')
    return 0
}

# ◇ Save the current cursor position. Note: save/restore does not work correctly if scrolling
#   occurs between the save and restore; use reserveRows() first to prevent scrolling.

cursorSave() {
    echo -n $'\e[s' >&${ttyFd}
}

# ◇ Restore the cursor to the position saved by cursorSave().

cursorRestore() {
    echo -n $'\e[u' >&${ttyFd}
}

# ◇ Move the cursor up N rows (default: 1).

cursorUp() {
    printf '\e[%dA' "${1:-1}" >&${ttyFd}
}

# ◇ Move cursor up N rows and back to line start (default: 1).

cursorUpToLineStart() {
    printf '\e[%dA\r' "${1:-1}" >&${ttyFd}
}

# ◇ Move the cursor up N rows and place it at a 1-based column.
#
# · ARGS
#
#   rows (int)  Number of rows to move up.
#   col (int)   1-based column to move to.

cursorUpToColumn() {
    printf '\e[%dA\e[%dG' "$1" "$2" >&${ttyFd}
}

# ◇ Move the cursor down by the given number of rows (default: 1).

cursorDown() {
    printf '\e[%dB' "${1:-1}" >&${ttyFd}
}

# ◇ Move the cursor down N rows and to the start of the line (default: 1).

cursorDownToLineStart() {
    printf '\e[%dB\r' "${1:-1}" >&${ttyFd}
}

# ◇ Move the cursor down N rows then to a 1-based column position.
#
# · ARGS
#
#   rows (int)  Number of rows to move down.
#   col (int)   1-based column to place the cursor at.

cursorDownToColumn() {
    printf '\e[%dB\e[%dG' "$1" "$2" >&${ttyFd}
}

# ◇ Move the cursor to an absolute terminal position.
#
# · ARGS
#
#   row (int)  1-based row to move to.
#   col (int)  1-based column to move to (default: 0).

cursorTo() {
    printf '\e[%i;%iH' $1 ${2:-0} >&${ttyFd}
}

# ◇ Move the cursor to an absolute 1-based column on the current row.

cursorToColumn() {
    printf '\e[%dG' "$1" >&${ttyFd}
}

# ◇ Move the cursor to column 1 of the current row.

cursorToLineStart() {
    printf '\r' >&${ttyFd}
}

# ◇ Move cursor to column N (1-based) and erase to end of line.

cursorToColumnAndEraseToEndOfLine() {
    printf '\e[%dG\e[K' "$1" >&${ttyFd}
}

# ◇ Move the cursor up one row and erase the entire line.

cursorUpOneAndEraseLine() {
    echo -n $'\e[A\e[2K\r' >&${ttyFd}
}

# ◇ Move the cursor down one row and erase the entire line.

cursorDownOneAndEraseLine() {
    echo -n $'\e[B\e[2K\r' >&${ttyFd}
}

# ◇ Erase from the cursor position to the end of the current line.

eraseToEndOfLine() {
    echo -n $'\e[0K' >&${ttyFd}
}

# ◇ Erase the entire current line and move the cursor to column 1.

eraseCurrentLine() {
    echo -n $'\e[2K\r' >&${ttyFd}
}

# ◇ Switch to the terminal's alternate screen, as less and vim do, clear it and move the cursor to the top-left. What is
#   shown there never goes into the scrollback, and leaveAlternateScreen puts the screen back as it was: e.g. to show
#   something sensitive only for as long as it is needed. If the program exits first, the screen is put back then.
#   Where the terminal has no alternate screen (e.g. GNU screen, by default), what is shown is erased instead, so show no
#   more than fits: what scrolls off the top would stay in the scrollback. Does nothing when not interactive.

enterAlternateScreen() {
    (( isInteractive )) || return 0
    echo -n $'\e[?1049h\e[2J\e[H' >&${ttyFd}
    declare -g _rayvnAlternateScreen=1 # for _restoreTerminal, on exit
}

# ◇ Leave the alternate screen (see enterAlternateScreen), putting back the screen and the cursor as they were. Does
#   nothing if it is not in use.

leaveAlternateScreen() {
    (( isInteractive && ${_rayvnAlternateScreen:-0} )) || return 0
    _leaveAlternateScreen
}

# ◇ Clear the entire terminal and move the cursor to the top-left.

clearTerminal() {
    echo -n $'\e[2J\e[H' >&${ttyFd}
}

# ◇ Scroll the terminal to ensure requiredRows are available below the cursor,
#   adjusting the cursor position to account for any scrolling that occurred.
#
# · ARGS
#
#   requiredRows (int)  Rows needed below the cursor (default: 2).

reserveRows() {
    local requiredRows="${1:-2}"
    local terminalHeight ignoredCols
    terminalSize terminalHeight ignoredCols
    local remainingRows

    cursorPosition _cursorRow _cursorCol
    remainingRows=$(( terminalHeight - _cursorRow ))

    if (( requiredRows > remainingRows )); then

        # Need to scroll. Determine how many lines and adjust the
        # row we need to go back to

        local scrollRows=$(( requiredRows - remainingRows ))
        (( _cursorRow -= scrollRows ))

        # Move to the last line and force scrolling

        cursorTo ${terminalHeight} 0
        printf '\n%.0s' ${ seq 1 ${scrollRows}; } >&${ttyFd}

        # Restore cursor to adjusted row and original column

        cursorTo ${_cursorRow} ${_cursorCol}
    fi
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/terminal' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_terminal() {
    declare -g _cursorRow=
    declare -g _cursorCol=
    declare -g _cursorKeepsTyped=0 # set by a prompt, for one call of cursorPosition
    declare -ga _cursorTypedAhead=() # what it kept: keys, and '' for a pause
    declare -gr _cursorParsePattern=$'\e\\[([0-9]+);([0-9]+)R'
}



