#!/usr/bin/env bash
# REQUIRES: expect Runs a rayvn script in a pseudo-terminal, as when it is run interactively.

# Tests run without a terminal, so the interactive setup in rayvn/core (output to the tty, error output to
# terminalErrFd) is not otherwise exercised: run a script in a pseudo-terminal and check that what it writes arrives.

main() {
    init "$@"

    testInteractiveOutput
    testSecondCtrlC
    testPromptWithInputRedirected
    testPromptWithOutputRedirected
    testInterruptedPromptRestoresTerminal
    testPromptHonorsCallersTraps
    testOnlyOurSubshellIsEnded
    testTypingIsHiddenFromTheStart
    testPromptOnSilentTerminal
    testPromptWithoutTerminal
    testPromptWithoutSessionDir
    testExitLeavesTerminalModesAlone
    testBackgroundExitIsNotStopped
    testCtrlCInRayvnShell
    testKeysTypedEarly
    testTrapThatReturnsWhileDrawing
    testCtrlCAtNestedPrompt
    testTrapThatAsks
    testPromptsLeaveVariablesAlone
    testCompletionOffer
    testSpinnerIds
    testNewProjectOnGitHub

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

testInteractiveOutput() {
    local dir; dir="${ makeTempDir; }"
    local script="${dir}/interactive.sh"
    cat > "${script}" <<'EOF'
#!/usr/bin/env bash
main() {
    (( isInteractive )) || fail "not interactive"
    echo "plain output"
    show bold "shown output"
    warn "a warning"
    error "an error"
    fail "a failure"
}
source rayvn.up 'rayvn/core'
main "$@"
EOF
    local output
    output="${ expect -c "set timeout 30; spawn env -u rayvnTest_NonInteractive bash ${script}; expect eof; catch wait result; puts \"exit=[lindex \$result 3]\"" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    output="${output//$'\r'/}"
    assertContains 'plain output' "${output}" "echo must reach the terminal"
    assertContains 'shown output' "${output}" "show must reach the terminal"
    assertContains 'a warning' "${output}" "warn must reach the terminal"
    assertContains 'an error' "${output}" "error must reach the terminal"
    assertContains 'a failure' "${output}" "fail must reach the terminal"
    assertContains 'exit=1' "${output}" "fail must exit 1"
    [[ ${output} == *'redirect'* || ${output} == *'Bad file descriptor'* ]] && fail "terminal setup error: ${output}"
    return 0
}

# A second ctrl-c, while a slow exit handler runs, must not cut the exit short

testSecondCtrlC() {
    local dir; dir="${ makeTempDir; }"
    cat > "${dir}/slow.sh" <<'EOF'
#!/usr/bin/env bash
slow() { echo "handler started"; sleep 2; echo "handler done"; }
main() {
    echo "secret" > "${ makeTempFile secret; }"
    echo "${_rayvnTempDir}" > "$1/temp-dir"
    addExitHandler slow
    addExitHandler "echo ran > '$1/second'"
    echo "waiting"
    sleep 20
}
source rayvn.up 'rayvn/core'
main "$@"
EOF
    # lint-skip-start (an expect script)
    cat > "${dir}/ctrl-c.exp" << 'EOF'
set timeout 30
spawn env -u rayvnTest_NonInteractive bash [lindex $argv 0]/slow.sh [lindex $argv 0]
expect "waiting"
send "\x03"
expect "handler started"
send "\x03"
sleep 0.3
send "\x03"
expect eof
puts "exit=[lindex [wait] 3]"
EOF
    # lint-skip-end
    local output; output="${ expect "${dir}/ctrl-c.exp" "${dir}" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains 'handler done' "${output}" "the running handler must finish"
    assertFile "${dir}/second"
    assertContains 'exiting (ctrl-c)' "${output}"
    assertContains 'exit=1' "${output}"
    [[ ! -e ${ cat "${dir}/temp-dir"; } ]] || fail "the temp dir must be removed: ${output}"
}

# Prompts use the terminal whatever input and output are: a hidden answer is what was typed, and is never shown

testPromptWithInputRedirected() {
    local dir; dir="${ makeTempDir; }"
    printf 'from-the-file\nsecond\n' > "${dir}/input"
    local output; output="${ askOnTerminal "${dir}" "bash ask.sh secret < input" 'hunter2\r'; }"
    assertEqual 'status 0, answer <hunter2>' "${ cat "${dir}/answer"; }" "${output}"
    [[ ${output} != *hunter2* ]] || fail "the passphrase typed must not be shown: ${output}"
    assertContains 'modes: echo icanon' "${output}"

    rm "${dir}/answer"
    output="${ askOnTerminal "${dir}" "bash ask.sh loop < input" 'hunter2\r'; }"
    assertEqual $'from-the-file: hunter2\nsecond: hunter2' "${ cat "${dir}/answer"; }" "in a loop reading a file: ${output}"
    [[ ${output} != *hunter2* ]] || fail "the passphrase typed must not be shown: ${output}"
}

testPromptWithOutputRedirected() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ askOnTerminal "${dir}" "bash ask.sh secret > out" 'hunter2\r'; }"
    assertEqual 'status 0, answer <hunter2>' "${ cat "${dir}/answer"; }" "${output}"
    assertEqual 'the output' "${ cat "${dir}/out"; }" "only the program's own output goes to the file"
    [[ ${output} != *hunter2* ]] || fail "the passphrase typed must not be shown: ${output}"
    assertContains 'modes: echo icanon' "${output}"

    # A list of choices is painted on the terminal too

    rm "${dir}/answer"
    output="${ askOnTerminal "${dir}" "bash ask.sh choose > out" '\033\[B\r'; }"
    assertEqual 'status 0, answer <1>' "${ cat "${dir}/answer"; }" "${output}"
    assertEqual 'the output' "${ cat "${dir}/out"; }" "only the program's own output goes to the file"
    assertContains 'apple' "${output}" "each choice must be shown, not only the one chosen"
    [[ ${output} != *'not visible'* ]] || fail "the terminal's size must be used: ${output}"
}

# Ctrl-c at a prompt with output redirected, in the program or in a subshell of it, puts back the terminal's modes

testInterruptedPromptRestoresTerminal() {
    local dir mode output redirect='> out'
    for mode in secret subshell child slow-trap; do
        dir="${ makeTempDir; }"
        [[ ${mode} == child ]] && redirect='' # a program it runs turns echo off, not a prompt of ours
        output="${ askOnTerminal "${dir}" "bash ask.sh ${mode} ${redirect}" '\003'; }"
        [[ ! -e ${dir}/answer ]] || fail "${mode}: must be stopped: ${output}"
        assertContains 'modes: echo icanon' "${output}" "${mode}"
    done
}

# A program's own traps must work at a prompt as they do elsewhere

testPromptHonorsCallersTraps() {
    local dir output
    dir="${ makeTempDir; }"
    output="${ askOnTerminal "${dir}" "bash ask.sh return-trap" 'ab\003'; }"
    assertEqual 'status 130, answer <>' "${ cat "${dir}/answer"; }" "a trap that returns ends the prompt: ${output}"
    assertContains 'modes: echo icanon' "${output}" 'return-trap'

    dir="${ makeTempDir; }"
    output="${ askOnTerminal "${dir}" "bash ask.sh noting-trap" '\003hunter2\r'; }"
    assertEqual 'status 0 INT yes abcdefg, answer <hunter2>' "${ cat "${dir}/answer"; }" "after one that does not, it goes on: ${output}"
    [[ ${output} != *hunter2* ]] || fail "what is typed must stay hidden: ${output}"
    assertContains 'modes: echo icanon' "${output}" 'noting-trap'

    local mode
    for mode in changing-trap ignored no-trap; do
        dir="${ makeTempDir; }"
        output="${ askOnTerminal "${dir}" "bash ask.sh ${mode}" "${ [[ ${mode} != changing-trap ]] || echo '\003'; }"; }"
        [[ ! -e ${dir}/answer ]] || fail "${mode}: must be stopped: ${output}"
        assertContains 'modes: echo icanon' "${output}" "${mode}"
    done
}

# A subshell that died at a prompt leaves its pid recorded, which another program may have by the time of a ctrl-c

testOnlyOurSubshellIsEnded() {
    local other child nested
    other="${ bash -c 'sleep 20 > /dev/null & echo $!'; }" # its parent has gone, so it is not ours
    sleep 20 & child=$!
    ( sleep 20; : ) & nested=$!
    sleep 0.3
    _isOurSubshell "${other}" && fail "another program is not ours"
    _isOurSubshell "${BASHPID}" && fail "this shell is not its own subshell"
    _isOurSubshell '' && fail "no pid is not ours"
    _isOurSubshell "${child}" || fail "a child is ours"
    _isOurSubshell "${ pgrep -P ${nested}; }" || fail "a child of a subshell is ours"
    kill ${other} ${child} ${ pgrep -P ${nested}; } ${nested} 2> /dev/null
    return 0
}

# A terminal that does not say where the cursor is must not hang the prompt

testPromptOnSilentTerminal() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ askOnTerminal "${dir}" "bash ask.sh secret" '' silent; }"
    assertContains 'this terminal did not say where its cursor is' "${output}"
    assertContains 'modes: echo icanon' "${output}"
}

testPromptWithoutTerminal() {
    command -v perl > /dev/null || { echo "perl is not installed: skipped"; return 0; }
    local dir; dir="${ makeTempDir; }"
    writeAskScript "${dir}"
    # In a new session, so with no terminal, even if these tests have one
    local output; output="${ cd "${dir}" && echo 'from-the-file' | env -u rayvnTest_NonInteractive perl -MPOSIX -e \
        'exit(waitpid(fork || do { setsid; exec @ARGV }, 0) && $? >> 8)' bash ask.sh secret 2>&1; }" &&
        fail "must fail without a terminal: ${output}"
    assertContains 'cannot ask, since there is no terminal: Passphrase' "${output}"
    [[ ! -e ${dir}/answer ]] || fail "must not take an answer from its input: ${output}"
}

# The terminal's modes must be put back even if they could not be saved in the session directory

testPromptWithoutSessionDir() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ askOnTerminal "${dir}" "bash ask.sh no-session-dir" 'hunter2\r'; }"
    assertEqual 'status 0, answer <hunter2>' "${ cat "${dir}/answer"; }" "${output}"
    assertContains 'modes: echo icanon' "${output}"
    [[ ${output} != *'No such file'* ]] || fail "unexpected error: ${output}"
}

# A program that has not changed the terminal's modes must not put back those it found: they may have been another's, at
# a prompt since answered

testExitLeavesTerminalModesAlone() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ askOnTerminal "${dir}" \
        "stty -echo -icanon; bash ask.sh quiet & sleep 1; stty echo icanon; wait" ''; }"
    assertFile "${dir}/exited"
    assertContains 'modes: echo icanon' "${output}"
}

# Nor may it try to in the background, which would stop it before its cleanup

testBackgroundExitIsNotStopped() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ askOnTerminal "${dir}" \
        "set -m; bash ask.sh quiet < /dev/null & wait %1; jobs -s; kill -9 %1 2> /dev/null; set +m" ''; }"
    assertFile "${dir}/exited"
    [[ ${output} != *Stopped* ]] || fail "stopped: ${output}"
}

# What is typed as a prompt for a secret appears must be hidden: a key every few milliseconds, from when the prompt asks
# where the cursor is, which it does once its text is shown

testTypingIsHiddenFromTheStart() {
    local dir; dir="${ makeTempDir; }"
    writeAskScript "${dir}"
    # lint-skip-start (an expect script)
    cat > "${dir}/early.exp" <<'EOF'
cd [lindex $argv 0]
set timeout 20
spawn -noecho env -u rayvnTest_NonInteractive bash ask.sh secret
expect {
    -ex "\033\[6n" {}
    timeout { puts "no prompt"; exit 1 }
}
send "\033\[10;1R"
set timeout 0
for {set i 0} {$i < 40} {incr i} {
    after 3
    send "Z"
    expect {
        -re {.+} {}
        timeout {}
    }
}
set timeout 20
send "\r"
expect eof
EOF
    # lint-skip-end
    local output; output="${ expect "${dir}/early.exp" "${dir}" 2>&1; }"
    assertInFile 'ZZZZ' "${dir}/answer"
    [[ ${output} != *Z* ]] || fail "what is typed must be hidden: ${output}"
}

# Ctrl-c must stop a program run from a rayvn shell, and leave the shell, and rayvn, running. The marks are written in
# two parts so that the command line's echo does not match them.

testCtrlCInRayvnShell() {
    local dir; dir="${ makeTempDir; }"
    cat > "${dir}/shell.exp" <<'EOF'
set timeout 20
spawn env -u rayvnTest_NonInteractive -u RAYVN_SHELL rayvn shell --temp-home rayvn/prompt
expect {
    "to return to your own" {}
    timeout { puts "no shell"; exit 1 }
}
send "echo rea''dy\r"
expect {
    "ready" {}
    timeout { puts "no prompt"; exit 1 }
}
send "bash -c 'echo run\"\"ning; exec sleep 15'\r"
expect {
    "running" {}
    timeout { puts "not run"; exit 1 }
}
sleep 0.5
send "\003"
sleep 0.5
send "echo sta''tus=\$?\r"
set timeout 5
expect {
    -re {status=[0-9]+} {}
    timeout { puts "not stopped" }
}
set timeout 20

# At a prompt run by the shell itself, which has no traps: the terminal must show what is typed afterwards

send "secureRequest Passphrase answer true 10\r"
expect {
    -ex "\033\[6n" { send "\033\[10;1R" }
    timeout { puts "no prompt"; exit 1 }
}
set timeout 2
expect {
    NEVER {}
    timeout {}
}
send "\003"
expect {
    NEVER {}
    timeout {}
}
set timeout 20
send "stty -a | tr ' ;' '\\n\\n' | grep -xE -- '-?echo' | sed 's/^/mode=/'\r"
expect {
    -re {mode=-?echo} {}
    timeout { puts "no modes" }
}

# The same when it comes between two reads of a key, here while the function that waitFor calls runs: bash then drops
# the prompt without running any of its code

send "slow() { echo che\"\"cking; sleep 5; return 1; }; waitFor Waiting 30 done slow\r"
expect {
    -ex "\033\[6n" { send "\033\[10;1R"; exp_continue }
    "checking" {}
    timeout { puts "no check"; exit 1 }
}
set timeout 1
expect {
    NEVER {}
    timeout {}
}
send "\003"
expect {
    NEVER {}
    timeout {}
}
set timeout 20
send "stty -a | tr ' ;' '\\n\\n' | grep -xE -- '-?echo' | sed 's/^/between=/'\r"
expect {
    -re {between=-?echo} {}
    timeout { puts "no modes" }
}

# Nor may ctrl-c while a list is drawn leave our traps in place of its own

send "trap 'echo mi\"\"ne' TERM; many=(\$(seq 1 20000)); choose Item many picked\r"
expect {
    -ex "\033\[6n" { send "\033\[10;1R" }
    timeout { puts "no list"; exit 1 }
}
after 200
send "\003"
set timeout 1
expect {
    NEVER {}
    timeout {}
}
set timeout 20
send "trap -p TERM INT | sed 's/^/trap=/'; echo lis''ted\r"
expect {
    "listed" {}
    timeout { puts "no traps" }
}

# What runs at each of the shell's prompts must not count as a failed command, which would end it here

send "set -e\r"
send "echo sti''ll-here\r"
expect {
    "still-here" {}
    timeout { puts "ended" }
    eof { puts "ended"; exit 1 }
}
send "exit\r"
expect eof
EOF
    local output
    output="${ expect "${dir}/shell.exp" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains 'status=130' "${output}" "ctrl-c must stop a program run from a rayvn shell"
    assertContains 'mode=echo' "${output}" "ctrl-c at a prompt run by the shell must leave echo on"
    assertContains 'still-here' "${output}" "set -e must not end the rayvn shell at its next prompt"
    assertContains 'between=echo' "${output}" "ctrl-c between two reads of a key must leave echo on"
    assertContains "trap=trap -- 'echo mi\"\"ne' SIGTERM" "${output}" "ctrl-c while drawing must put back the traps"
    [[ ${output} != *'trap=trap -- '*' SIGINT'* ]] || fail "ctrl-c while drawing left a trap: ${output}"
    assertContains 'Left the rayvn shell' "${output}" "ctrl-c must not end the rayvn shell, or rayvn"
}

# Runs a command that uses ask.sh, in a directory, on a terminal that says where its cursor is unless 'silent', typing
# keys at each prompt; outputs what the terminal shows, then which of echo and icanon are on afterwards.
# Args: dir command keys [silent]

askOnTerminal() {
    local dir="$1"
    writeAskScript "${dir}"
    # lint-skip-start (an expect script)
    cat > "${dir}/ask.exp" << 'EOF'
set timeout 30
lassign $argv dir command keys silent
cd $dir
set env(PS1) ""
spawn -noecho env -u rayvnTest_NonInteractive bash -c "stty rows 40 cols 120; trap : INT; $command; stty -a < /dev/tty | tr ' ;' '\n\n' | grep -xE 'echo|icanon' | sort | tr '\n' ' ' > modes; echo modes: \$(cat modes)"
expect {
    -ex "\033\[6n" {
        if {$silent eq ""} {
            send "\033\[10;1R"
            # Wait until it is at its prompt: it hides the cursor (if the prompt does), then turns echo off. Wait by
            # reading, not with sleep: on macOS stty waits for its terminal's output to be read, so the program would
            # still be in it when the keys arrive. If the program ends meanwhile, there is nothing to type, and on macOS
            # its terminal is gone, so stty fails
            set timeout 2
            expect {
                -ex "\033\[?25l" {}
                timeout {}
                eof { exit }
            }
            set timeout 1
            for {set tries 0} {$tries < 20} {incr tries} {
                expect {
                    NEVER {}
                    timeout {}
                    eof { exit }
                }
                set modes ""
                catch { exec stty -a < $spawn_out(slave,name) } modes
                if {[string match "* -echo *" $modes]} { break }
            }
            set timeout 30
            send [subst -nocommands -novariables $keys]
        }
        exp_continue
    }
    eof
}
EOF
    # lint-skip-end
    expect "${dir}/ask.exp" "$1" "$2" "$3" "${4:-}" 2>&1
}

writeAskScript() {
    cat > "$1/ask.sh" << 'EOF'
#!/usr/bin/env bash
main() {
    local mode="$1" answer='' status line
    case "${mode}" in
        secret) secureRequest "Passphrase" answer true 10; status=$? ;;
        choose-with-globals)
            declare -g offset=4096 promptIndex=7
            local colors=(red green)
            choose "Color" colors answer; status=$?
            echo "status ${status}, answer <${answer}>, offset ${offset}, promptIndex ${promptIndex}" > answer
            return 0 ;;
        no-session-dir) rm -rf "${_rayvnTempDir}"; secureRequest "Passphrase" answer true 10; status=$? ;;
        return-trap)
            trap 'return 130' INT
            secureRequest "Passphrase" answer true 5; status=$? ;;
        noting-trap)
            trap 'signal=INT ended=yes signal_=a status_=b sent_=c ended_=d key_=e c=f code=g' INT # names our functions might use too
            secureRequest "Passphrase" answer true 5; status="$? ${signal} ${ended} ${signal_}${status_}${sent_}${ended_}${key_}${c}${code}" ;;
        no-trap) # though another's names it
            trap - TERM
            trap 'kill -s SIGTERM 0' INT
            { sleep 1; kill -TERM $$; } &
            secureRequest "Passphrase" answer true 5; status=$? ;;
        changing-trap) # the second must run what the first one set
            trap 'trap _onRayvnInt INT; { sleep 0.5; kill -INT $$; } &' INT
            secureRequest "Passphrase" answer true 5; status=$? ;;
        ignored) # must not hide one that is not
            trap '' HUP
            { sleep 1; kill -TERM $$; kill -HUP $$; } &
            secureRequest "Passphrase" answer true 5; status=$? ;;
        slow-trap) # takes longer than a prompt waits for a key, which must not cut it short
            trap 'sleep 0.3; _onRayvnInt' INT
            secureRequest "Passphrase" answer true 10; status=$? ;;
        child) bash -c 'stty -echo; printf "\e[6n"; sleep 20' ;;
        quiet) addExitHandler "echo > exited"; sleep 2; return 0 ;;
        choose) local fruit=(apple pear); choose "Fruit" fruit answer; status=$? ;;
        after-a-while) sleep 1; echo ready; sleep 1; secureRequest "Passphrase" answer true 10; status=$? ;;
        long-list)
            trap 'return 130' INT
            local items; mapfile -t items < <(seq 1 20000)
            choose "Item" items answer false 0 0 0 4; status=$? ;;
        silent-return)
            trap 'return 130' INT
            secureRequest "Passphrase" answer true 10; status=$?
            echo "status ${status}, answer <${answer}>, left <${_promptInput}>" >> answer
            return 0 ;;
        slow-check)
            trap 'return 130' INT
            slowly() { echo -n checking; sleep 1; return 1; }
            waitFor "Waiting" 6 "done" slowly; status=$? ;;
        nested | nested-return | nested-noting) # a prompt in a function given to another; only the inner asks for the cursor
            [[ ${mode} == nested-return ]] && trap 'return 130' INT
            [[ ${mode} == nested-noting ]] && trap 'noted+=x' INT
            askAgain() { unset RAYVN_CURSOR_ROW; secureRequest "Inner" answer true 10; }
            export RAYVN_CURSOR_ROW=5
            waitFor "Waiting" 6 "done" askAgain; status="$?${noted}" ;;
        quit-secret) # nothing asks for the cursor in these
            export RAYVN_CURSOR_ROW=5
            trap 'confirm "Quit?" yes no quit; (( quit )) || exit 3' INT
            secureRequest "Passphrase" answer true 10; status="$? ${quit}" ;;
        quit-subshell)
            export RAYVN_CURSOR_ROW=5
            trap 'quit=$(confirm "Quit?" yes no quit; echo ${quit}); (( quit )) || exit 3' INT
            secureRequest "Passphrase" answer true 10; status="$? ${quit}" ;;
        quit-early) # only the first asks for the cursor
            trap 'RAYVN_CURSOR_ROW=5 confirm "Quit?" yes no quit; (( quit )) || exit 3' INT
            secureRequest "Passphrase" answer true 10; status="$? ${quit}" ;;
        quit-request)
            export RAYVN_CURSOR_ROW=5
            trap 'confirm "Quit?" yes no quit; (( quit )) || exit 3' INT
            request "Passphrase" answer true 10; status="$? ${quit}" ;;
        quit-choose)
            export RAYVN_CURSOR_ROW=5
            local fruit=(apple pear plum fig)
            trap 'confirm "Quit?" yes no quit; (( quit )) || exit 3' INT
            choose "Passphrase" fruit answer; status="$? ${quit}" ;;
        subshell) cat <(secureRequest "Passphrase" answer true 10); status=$? ;;
        loop)
            while read -r line; do
                secureRequest "Passphrase" answer true 10
                echo "${line}: ${answer}" >> answer
            done
            return 0 ;;
    esac
    echo "status ${status}, answer <${answer}>" >> answer
    echo "the output"
}
source rayvn.up 'rayvn/core' 'rayvn/prompt'
main "$@"
EOF
}

# Runs ask.sh in a mode on a terminal that says where its cursor is, typing keys once it shows some text, before the
# terminal's reply. Outputs what it shows. Args: dir mode text keysBeforeReply keysAfter [earlyText earlyKeys]

askWithKeys() {
    writeAskScript "$1"
    # lint-skip-start (an expect script)
    cat > "$1/keys.exp" << 'EOF'
set timeout 25
lassign $argv dir mode before after earlyText earlyKeys
cd $dir
spawn -noecho env -u rayvnTest_NonInteractive bash ask.sh $mode
if {$earlyText ne ""} {
    expect $earlyText
    send [subst -nocommands -novariables $earlyKeys]
}
expect -ex "\033\[6n"
send [subst -nocommands -novariables $before]
if {$mode eq "silent-return"} { expect eof; exit }
after 200
send "\033\[10;1R"
if {$mode eq "slow-check"} { expect "checking" } else { expect -ex "\033\[?25l" }
after 200
send [subst -nocommands -novariables $after]
expect eof
EOF
    # lint-skip-end
    expect "$1/keys.exp" "$@" 2>&1
}

# choose must not change variables of the program that have everyday names

testPromptsLeaveVariablesAlone() {
    local dir output; dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" choose-with-globals '' '\r'; }"
    assertEqual 'status 0, answer <0>, offset 4096, promptIndex 7' "${ cat "${dir}/answer"; }" "${output}"
}

# Runs a rayvn program at a terminal with a new home, in which the caller has put files, answering the offer to turn on tab
# completion, if there is one, with keys. Outputs what it shows. The program is on the PATH, i.e. installed: with Nix, one
# that is not is only being tried, so there is no offer. TERM is set as there may be none (e.g. on GitHub's
# runners), and without colors no theme is saved. Args: home keys [command]

runInHome() {
    local home="$1"
    printf '%s\n' '#!/usr/bin/env bash' 'confirm() { echo "my own confirm"; }' "source rayvn.up 'rayvn/core'" \
        'echo "program ran: ${ confirm; }"' > "${home}/program"
    chmod +x "${home}/program" || fail
    # lint-skip-start (an expect script)
    cat > "${home}/offer.exp" << 'EOF'
set timeout 25
lassign $argv home keys command
spawn -noecho env -u rayvnTest_NonInteractive -u rayvnIsUp -u _rayvnGlobalMaps TERM=xterm-256color PATH=$home:$env(PATH) HOME=$home XDG_CONFIG_HOME=$home/.config XDG_DATA_HOME=$home/.local/share bash -c "stty rows 40 cols 120; $command"
expect {
    -ex "\033\[6n" {
        after 200
        send "\033\[10;1R"
        expect -ex "\033\[?25l"
        after 200
        send [subst -nocommands -novariables $keys]
        exp_continue
    }
    eof
}
puts "exit=[lindex [wait] 3]"
EOF
    # lint-skip-end
    stripAnsi "${ expect "${home}/offer.exp" "${home}" "$2" "${3:-bash ${home}/program}" 2>&1; }"
}

# Shell start-up files are changed only if the user says yes, having seen the lines; they are asked once

testCompletionOffer() {
    local home output before answer
    local offered='.config/rayvn/.completions-offered'

    # No, by Enter alone, ESC or an answer

    for answer in '\r' '\033'; do
        home="${ makeTempDir; }"
        echo 'alias ll="ls -l"' > "${home}/.zshrc"; before="${ cat "${home}/.zshrc"; }"
        output="${ runInHome "${home}" "${answer}"; }"
        assertContains 'In ~/.zshrc:' "${output}"
        assertContains 'autoload -Uz compinit && compinit' "${output}"
        assertContains 'Nothing was changed' "${output}"
        assertContains 'program ran: my own confirm' "${output}" "the program must run, with its own functions"
        assertEqual "${before}" "${ cat "${home}/.zshrc"; }" "must not be changed"
        assertEqual no "${ cat "${home}/${offered}"; }"
        output="${ runInHome "${home}" "${answer}"; }"
        [[ ${output} != *'Tab completion'* ]] || fail "asked again: ${output}"
        assertContains 'program ran' "${output}"
    done

    # Yes

    home="${ makeTempDir; }"
    printf 'alias ll="ls -l"' > "${home}/.zshrc" # no newline at the end
    mkdir -p "${home}/.local/share/rayvn/zsh-completions" && : > "${home}/.local/share/rayvn/zsh-completions/_demo" || fail
    output="${ runInHome "${home}" '\033\[D\r'; }"
    assertContains 'Added to ~/.zshrc' "${output}"
    assertEqual $'alias ll="ls -l"\n# Tab completion (added by rayvn)\nfpath=("${XDG_DATA_HOME:-$HOME/.local/share}/rayvn/zsh-completions" $fpath)\nautoload -Uz compinit && compinit' \
        "${ cat "${home}/.zshrc"; }"
    assertEqual yes "${ cat "${home}/${offered}"; }"
    local configWithTheme="${home}/.config/rayvn"

    # Installed with Nix, whose directory of completions is not on zsh's fpath, unless the system's zshrc puts it there

    if ! grep -qsE 'NIX_PROFILES|nix.*site-functions' /etc/zshrc /etc/zsh/zshrc; then
        home="${ makeTempDir; }"
        echo 'autoload -Uz compinit && compinit' > "${home}/.zshrc"
        mkdir -p "${home}/.nix-profile/share/zsh/site-functions" || fail
        : > "${home}/.nix-profile/share/zsh/site-functions/_program" || fail
        local command="NIX_PROFILES='/nonexistent ${home}/.nix-profile' bash ${home}/program"
        output="${ runInHome "${home}" '\033\[D\r' "${command}"; }"
        assertEqual $'autoload -Uz compinit && compinit\n\n# Tab completion (added by rayvn)\nfpath=("$HOME/.nix-profile/share/zsh/site-functions" $fpath)\nautoload -Uz compinit && compinit' \
            "${ cat "${home}/.zshrc"; }" "${output}"
        rm "${home}/${offered}" || fail
        output="${ runInHome "${home}" '' "${command}"; }"
        [[ ${output} == *'program ran'* && ${output} != *'Tab completion'* ]] || fail "it has the Nix line: ${output}"
    fi

    # Ctrl-c ends the program too, and is a no

    home="${ makeTempDir; }"
    : > "${home}/.zshrc"
    output="${ runInHome "${home}" '\003'; }"
    [[ ${output} != *'program ran'* && ! -s ${home}/.zshrc && ${ cat "${home}/${offered}"; } == no ]] ||
        fail "after ctrl-c: ${output}"

    # Nothing to ask: no start-up file, or one that has it, or that cannot be changed; nor when its input is not a terminal

    home="${ makeTempDir; }"
    output="${ runInHome "${home}" ''; }"
    [[ ${output} == *'program ran'* && ${output} != *'Tab completion'* ]] || fail "no start-up files: ${output}"
    [[ ! -e ${home}/.zshrc && ! -e ${home}/.bashrc ]] || fail "made a start-up file"
    output="${output//$'\r'/}"
    output="${output//$'\e[0K\e[?25h'/}" # on exit, to restore the terminal
    [[ ${output} == *$'rayvn theme.\n\nprogram ran'* ]] || fail "one blank line must follow the tip: ${output@Q}"
    home="${ makeTempDir; }"
    echo 'source $ZSH/oh-my-zsh.sh' > "${home}/.zshrc"
    output="${ runInHome "${home}" ''; }"
    [[ ${output} == *'program ran'* && ${output} != *'Tab completion'* ]] || fail "oh-my-zsh: ${output}"
    home="${ makeTempDir; }"
    : > "${home}/.zshrc"
    mkdir -p "${home}/.config/rayvn" && cp "${configWithTheme}/current.theme" "${home}/.config/rayvn" || fail
    chmod 500 "${home}/.config/rayvn"
    output="${ runInHome "${home}" ''; }"
    chmod 700 "${home}/.config/rayvn"
    (( UID == 0 )) || [[ ${output} != *'Tab completion'* && ${output} != *'ermission denied'* ]] || fail "cannot be saved: ${output}"
    home="${ makeTempDir; }"
    : > "${home}/.zshrc"
    output="${ runInHome "${home}" '' "bash ${home}/program < /dev/null"; }"
    [[ ${output} == *'program ran'* && ${output} != *'Tab completion'* ]] || fail "input not a terminal: ${output}"

    # With Nix, not for a program that is only being tried, e.g. with 'nix run'

    if (( inNix )); then
        home="${ makeTempDir; }"
        : > "${home}/.zshrc"
        output="${ runInHome "${home}" '' "chmod -x ${home}/program; bash ${home}/program"; }"
        [[ ${output} == *'program ran'* && ${output} != *'Tab completion'* ]] || fail "not installed: ${output}"
    fi
}

# What is typed once a prompt is shown, but before the terminal has said where its cursor is (e.g. on a slow
# connection), is part of the answer, but not what was typed before that

testKeysTypedEarly() {
    local dir output; dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" secret 'hunt' 'er2\r'; }"
    assertEqual 'status 0, answer <hunter2>' "${ cat "${dir}/answer"; }" "${output}"

    dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" secret 'all\r' ''; }"
    assertEqual 'status 0, answer <all>' "${ cat "${dir}/answer"; }" "with Enter: ${output}"

    dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" choose '\033\[B' '\r'; }"
    assertEqual 'status 0, answer <1>' "${ cat "${dir}/answer"; }" "an arrow key: ${output}"

    dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" secret '\033' '\r'; }"
    assertEqual 'status 130, answer <>' "${ cat "${dir}/answer"; }" "ESC, a pause and Enter: ${output}"

    dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" after-a-while 'mine' '\r' ready 'old\rolder'; }"
    assertEqual 'status 0, answer <mine>' "${ cat "${dir}/answer"; }" "not what was typed before: ${output}"
}

# A ctrl-c trap that uses return ends the prompt, also while it draws a long list, or runs the function given to waitFor

testTrapThatReturnsWhileDrawing() {
    local dir mode output
    for mode in long-list slow-check; do
        dir="${ makeTempDir; }"
        output="${ askWithKeys "${dir}" ${mode} '' '\003'; }"
        assertContains 'status 130,' "${ cat "${dir}/answer"; }" "${mode}: ${output}"
    done

    # Before the terminal says where its cursor is, even if it never does

    dir="${ makeTempDir; }"
    output="${ askWithKeys "${dir}" silent-return '\003' ''; }"
    assertEqual 'status 130, answer <>, left <>' "${ cat "${dir}/answer"; }" "${output}"
}

# Ctrl-c at a prompt that a function given to another prompt runs ends both, or neither if the program's trap only notes it

testCtrlCAtNestedPrompt() {
    local dir output
    dir="${ makeTempDir; }"
    output="${ askOnTerminal "${dir}" "bash ask.sh nested" '\003'; }"
    [[ ! -e ${dir}/answer ]] || fail "must be stopped: ${output}"
    assertContains 'exiting (ctrl-c)' "${output}"
    assertContains 'modes: echo icanon' "${output}"

    dir="${ makeTempDir; }"
    output="${ askOnTerminal "${dir}" "bash ask.sh nested-return" '\003'; }"
    assertEqual 'status 130, answer <>' "${ cat "${dir}/answer"; }" "nested-return: got ${ cat "${dir}/answer"; }: ${output}"
    assertContains 'modes: echo icanon' "${output}"

    dir="${ makeTempDir; }"
    output="${ askOnTerminal "${dir}" "bash ask.sh nested-noting" '\003hunter2\r'; }"
    assertEqual 'status 0x, answer <hunter2>' "${ cat "${dir}/answer"; }" "nested-noting: got ${ cat "${dir}/answer"; }: ${output}"
    assertContains 'modes: echo icanon' "${output}"
}

# If a program's ctrl-c trap asks whether to quit, and the answer is no, the prompt goes on as it was: what is typed is
# still hidden if it was, and the answer is its own

testTrapThatAsks() {
    local mode dir output keys
    # lint-skip-start (an expect script)
    local script; script="${ makeTempFile; }"
    cat > "${script}" << 'EOF'
set timeout 20
lassign $argv dir mode before after
cd $dir
spawn -noecho env -u rayvnTest_NonInteractive bash ask.sh $mode
# By reading, not with sleep, as in askOnTerminal
proc settle {} { set timeout 1; expect { NEVER {} timeout {} } }
if {$mode eq "quit-early"} { expect -ex "\033\[6n" } else { expect Passphrase }
settle
send [subst $before]; settle
send "\003"
expect Quit; settle
send "\033\[C\r"
expect Passphrase
if {$mode eq "quit-early"} { expect -ex "\033\[6n"; send "\033\[10;1R" }
settle
send [subst $after]
expect eof
EOF
    # lint-skip-end
    for mode in quit-secret quit-request quit-choose quit-subshell quit-early; do
        dir="${ makeTempDir; }"
        writeAskScript "${dir}"
        keys=(hun 'ter2\r')
        [[ ${mode} == quit-choose ]] && keys=('\033\[B' '\033\[B\r')
        output="${ expect "${script}" "${dir}" ${mode} "${keys[@]}" 2>&1; }"
        case ${mode} in
            quit-choose) assertEqual 'status 0 1, answer <2>' "${ cat "${dir}/answer"; }" "${mode}: ${output}" ;;
            *) assertEqual 'status 0 1, answer <hunter2>' "${ cat "${dir}/answer"; }" "${mode}: ${output}" ;;
        esac
        [[ ${mode} != quit-@(request|choose) && ( ${output} == *hun* || ${output} == *ter2* ) ]] && fail "must stay hidden: ${output}"
    done
    return 0
}

# A spinner's id must reach the caller's variable, and be read from it, whatever its name is. RAYVN_CURSOR_ROW is set as
# nothing here answers when asked for the cursor's position.

testSpinnerIds() {
    local dir; dir="${ makeTempDir; }"
    cat > "${dir}/spinner.sh" <<'EOF'
#!/usr/bin/env bash
main() {
    local _name _ids=''
    for _name in id idRef resultVarName response type row col label labelWidth plain newline replacement; do
        spin ${_name}
    done
    echo "ids=${_ids}"
}
spin() {
    local $1=''; local -n _idRef=$1
    startSpinner $1 'Working' dots primary
    [[ ${_idRef} =~ ^[0-9]+$ ]] || fail "startSpinner, id in $1: '${_idRef}'"
    updateSpinner $1 'Still working'
    stopSpinner $1 'done'
    _idRef=''; addSpinner $1 star 5 1
    [[ ${_idRef} =~ ^[0-9]+$ ]] || fail "addSpinner, id in $1: '${_idRef}'"
    removeSpinner $1 'gone'
    _ids+=x
}
source rayvn.up 'rayvn/core' 'rayvn/spinner'
main "$@"
EOF
    local output
    output="${ expect -c "set timeout 30; spawn env -u rayvnTest_NonInteractive RAYVN_CURSOR_ROW=5 bash ${dir}/spinner.sh; expect eof; catch wait result; puts \"exit=[lindex \$result 3]\"" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains 'ids=xxxxxxxxxxxx' "${output}" "every spinner must have an id"
    assertContains 'exit=0' "${output}" "the script must succeed"
}

# With a new GitHub repo, the project's files are created in its clone and pushed

testNewProjectOnGitHub() {
    (
        local workDir fakeBin; workDir="${ makeTempDir; }"; fakeBin="${ makeTempDir; }"
        local remote="${workDir}/onhub.git"
        cd "${workDir}" || fail
        export GIT_AUTHOR_NAME=Alex GIT_AUTHOR_EMAIL=alex@example.com GIT_COMMITTER_NAME=Alex GIT_COMMITTER_EMAIL=alex@example.com
        git init -q --bare --initial-branch=main "${remote}" || fail
        cat > "${fakeBin}/gh" <<- EOF
			#!/usr/bin/env bash
			case "\$1 \$2" in
			    'repo create') git clone -q "${remote}" "\$3" && git -C "\$3" switch -q -c main ;;
			    'api user') echo alex ;;
			    'auth status') ;;
			    *) echo "unexpected: gh \$*" >&2; exit 1 ;;
			esac
		EOF
        chmod +x "${fakeBin}/gh"
        local output; output="${ PATH="${fakeBin}:${PATH}" expect -c '
            set timeout 40
            spawn env -u rayvnTest_NonInteractive rayvn new project onhub
            expect "\033\\\[6n"
            send "\033\[1;1R"
            sleep 1
            send "\r"
            expect eof
            exit [lindex [wait] 3]' 2>&1; }" || fail "rayvn new project failed: ${output}"
        assertInFile "projectName='onhub'" "${workDir}/onhub/rayvn.pkg"
        git -C "${remote}" show main:bin/onhub > /dev/null || fail "the files must be pushed"
        assertContains 'rayvn register onhub' "${ stripAnsi "${output}"; }"
    ) || fail
}

source rayvn.up 'rayvn/test'
main "$@"
