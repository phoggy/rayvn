#!/usr/bin/env bash

# Running a project's tests: how many run at once, and their results.

main() {
    init "$@"

    testRunsLimitedAtOnce
    testSlotCount
    testExcludedByName
    testNameWithoutTests
    testPathWithSpace
    testResultsShown
    testAssertionsFail
    testKilledRunEndsItsTests
    testEndProcessTrees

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

# No more tests than there are slots run at once, all of them run (even with a TMOUT, the default time limit of read,
# shorter than some wait), and one that fails gives its slot back

testRunsLimitedAtOnce() {
    local dir; dir="${ makeTempDir; }"
    mkdir -p "${dir}/demo/test" "${dir}/demo/bin" "${dir}/running" "${dir}/home"
    printf "projectName='demo'\n" > "${dir}/demo/rayvn.pkg"
    local i
    for i in 1 2 3 4 5 6; do
        # Each waits until two have been seen at once, since on a slow machine one could end before the next starts
        printf '%s\n' '#!/usr/bin/env bash' "touch '${dir}/running/${i}'" 'for (( i = 0; i < 200; i++ )); do' \
            "    (( \$(ls '${dir}/running' | wc -l) >= 2 )) && touch '${dir}/two'" "    [[ -e '${dir}/two' ]] && break" \
            '    sleep 0.1' 'done' "touch '${dir}/two'" "ls '${dir}/running' | wc -l >> '${dir}/counts'" 'sleep 0.8' \
            "rm '${dir}/running/${i}'" "exit $(( i <= 3 ))" > "${dir}/demo/test/test-t${i}.sh"
        chmod +x "${dir}/demo/test/test-t${i}.sh"
    done

    local output; output="${ HOME="${dir}/home" TMOUT=1 rayvnTest_ModifiableFunctions=1 bash -c '
        source rayvn.up "rayvn/test-harness"
        _testSlotCount() { echo 2; }
        _addRayvnProject demo "$1"
        projects=(demo) matches=()
        executeTests projects matches' run-demo "${dir}/demo" 2>&1; }"
    assertNotEqual 0 $? "the failures must be reported: ${output}"
    assertEqual 6 "${ wc -l < "${dir}/counts" | gawk '{ print $1 }'; }" "every test must run: ${output}"
    assertEqual 2 "${ sort -n "${dir}/counts" | tail -1 | gawk '{ print $1 }'; }" "two must run at once, and no more (${ tr -s " \n" " " < "${dir}/counts"; }): ${output}"
    assertEqual 3 "${ grep -c "${successCheckMark}" <<< "${ stripAnsi "${output}"; }"; }" "${output}"
}

testSlotCount() {
    local count; count="${ _testSlotCount; }"
    [[ ${count} =~ ^[1-9][0-9]*$ ]] || fail "not a number of tests: ${count}"
}

# 'rayvn test PROJECT -NAME' runs all but NAME, while a mistyped option is not taken for a name

testExcludedByName() {
    local dir name output; dir="${ makeTempDir; }"
    mkdir -p "${dir}/demo/test" "${dir}/demo/bin" "${dir}/home"
    printf "projectName='demo'\n" > "${dir}/demo/rayvn.pkg"
    for name in bin/demo test/test-one.sh test/test-two.sh; do
        printf '%s\n' '#!/usr/bin/env bash' "echo '${name}' >> '${dir}/ran'" > "${dir}/demo/${name}"
        chmod +x "${dir}/demo/${name}"
    done
    output="${ HOME="${dir}/home" PATH="${dir}/demo/bin:${PATH}" rayvn test demo -two 2>&1; }"
    assertEqual 0 $? "${output}"
    assertEqual 'test/test-one.sh' "${ cat "${dir}/ran"; }" "${output}"

    rm "${dir}/ran"
    output="${ HOME="${dir}/home" PATH="${dir}/demo/bin:${PATH}" rayvn test demo --two 2>&1; }"
    assertNotEqual 0 $? "${output}"
    assertContains "unknown option: --two" "${output}"
    [[ ! -e "${dir}/ran" ]] || fail "no test must run: ${output}"
}

# A mistyped name must not seem to pass, by running nothing, nor may others then run

testNameWithoutTests() {
    local dir args output; dir="${ makeTempDir; }"
    _writeDemoProject "${dir}" one "echo ran > '${dir}/ran'" two "echo ran > '${dir}/ran'"
    for args in 'demo three' 'demo one three' 'three demo'; do
        output="${ _runDemoTests "${dir}" ${args}; }"
        assertNotEqual 0 $? "${args}: ${output}"
        assertContains "matches three" "${ stripAnsi "${output}"; }" "${args}"
        [[ ! -e ${dir}/ran ]] || fail "no test must run: ${args}"
    done
    output="${ _runDemoTests "${dir}" demo one tw; }"
    assertEqual 0 $? "${output}"
}

# A test that skips itself is shown as skipped, one that cannot run says why, and only one that was stopped as timed out

testResultsShown() {
    local dir output; dir="${ makeTempDir; }"
    _writeDemoProject "${dir}" skips 'echo "Skipping: no tool"; exit ${rayvnTest_SkipStatus:-0}'
    output="${ _runDemoTests "${dir}" demo; }"
    assertEqual 0 $? "${output}"
    assertContains 'skipped, no tool' "${output}"
    [[ ${output} != *"${ stripAnsi "${successCheckMark}"; }"* ]] || fail "must not seem to pass: ${output}"

    _writeDemoProject "${dir}" exits124 'exit 124' exits77 'exit 77' notrun 'exit 0' passes 'exit 0'
    chmod -x "${dir}/demo/test/test-notrun.sh"
    output="${ _runDemoTests "${dir}" demo; }"
    assertNotEqual 0 $? "${output}"
    [[ ${output} != *'timed out'* ]] || fail "none timed out: ${output}"
    assertEqual 3 "${ grep -c "${ stripAnsi "${errorCrossMark}"; }" <<< "${ stripAnsi "${output}"; }"; }" "${output}"
    assertInFile 'is not executable' "${dir}/home/.config/rayvn/tests/demo-notrun.log"

    _writeDemoProject "${dir}" hangs 'sleep 60'
    output="${ HOME="${dir}/home" bash -c '
        source rayvn.up "rayvn/test-harness"
        _addRayvnProject demo "$1"
        projects=(demo) matches=(hangs)
        executeTests projects matches 0 0 0' run-demo "${dir}/demo" 2>&1; }"
    assertNotEqual 0 $? "${output}"
    assertContains 'timed out' "${output}"
}

# These once passed for a file that is not there, a value that is not a number, and one that differs in its spaces

testAssertionsFail() {
    local file args; file="${ makeTempFile; }"
    echo abc > "${file}"
    local -A map=([key]='a  *')
    assertNotInFile z "${file}"
    assertInRange -1 -2 0
    assertHashValue map key 'a  *'
    ( assertNotInFile b "${file}" ) &> /dev/null && fail "it is in the file"
    ( assertNotInFile z "${file}.none" ) &> /dev/null && fail "there is no such file"
    ( assertNotInFile '\(' "${file}" ) &> /dev/null && fail "the pattern is not valid"
    ( assertHashValue map key 'a *' ) &> /dev/null && fail "the value differs"
    for args in '' x 11 -1; do
        ( assertInRange "${args}" 0 10 ) &> /dev/null && fail "not in the range: '${args}'"
    done
    return 0
}

# In a project whose path has a space, each test has its own name and log, and can be run by name

testPathWithSpace() {
    local dir output; dir="${ makeTempDir; }/My Projects"
    mkdir "${dir}" || fail
    _writeDemoProject "${dir}" alpha 'echo alpha ran' beta 'echo beta ran; exit 1'
    output="${ _runDemoTests "${dir}" demo; }" && fail "beta must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains 'demo test alpha' "${output}"
    assertContains 'demo test beta' "${output}"
    assertInFile 'alpha ran' "${dir}/home/.config/rayvn/tests/demo-alpha.log"
    assertInFile 'beta ran' "${dir}/home/.config/rayvn/tests/demo-beta.log"
    output="${ _runDemoTests "${dir}" demo alpha; }" || fail "alpha alone must pass: ${output}"
}

# Args: dir [testName command]...

_writeDemoProject() {
    local dir="$1/demo"; shift
    mkdir -p "${dir}/test" "${dir}/bin" "${dir%/*}/home"
    printf "projectName='demo'\n" > "${dir}/rayvn.pkg"
    printf '#!/usr/bin/env bash\n' > "${dir}/bin/demo"
    chmod +x "${dir}/bin/demo"
    while (( $# )); do
        printf '%s\n' '#!/usr/bin/env bash' "$2" > "${dir}/test/test-$1.sh"
        chmod +x "${dir}/test/test-$1.sh"
        shift 2
    done
}

# Args: dir [arg...]

_runDemoTests() {
    local dir="$1"; shift
    HOME="${dir}/home" PATH="${dir}/demo/bin:${PATH}" rayvn test "$@" 2>&1
}

# A run that is killed, here with no terminal, whose ctrl-c would reach them all, must take its tests with it: one that
# cleans up is given the time to, and one that ignores the signal, and what it started, is killed

testKilledRunEndsItsTests() {
    local dir pid i name; dir="${ makeTempDir; }"
    mkdir -p "${dir}/demo/test" "${dir}/demo/bin" "${dir}/home"
    printf "projectName='demo'\n" > "${dir}/demo/rayvn.pkg"
    printf '%s\n' '#!/usr/bin/env bash' "trap 'sleep 1; touch ${dir}/cleaned; exit 1' TERM" "echo \$\$ > '${dir}/polite'" \
        'while :; do sleep 0.2; done' > "${dir}/demo/test/test-polite.sh"
    printf '%s\n' '#!/usr/bin/env bash' "trap '' TERM" 'sleep 60 &' "echo \$! > '${dir}/child'" \
        "echo \$\$ > '${dir}/stubborn'" 'sleep 2' '(trap - TERM; exec sleep 61) &' "echo \$! > '${dir}/late'" 'wait' > "${dir}/demo/test/test-stubborn.sh"
    chmod +x "${dir}/demo/test/"*.sh
    HOME="${dir}/home" rayvnTest_ModifiableFunctions=1 bash -c '
        source rayvn.up "rayvn/test-harness"
        eval "real${ declare -f _endProcessTrees; }"
        _endProcessTrees() { real_endProcessTrees 3 "${@:2}"; } # rather than 15 seconds
        _addRayvnProject demo "$1"
        projects=(demo) matches=()
        executeTests projects matches' run-demo "${dir}/demo" > "${dir}/output" 2>&1 < /dev/null &
    pid=$!
    for (( i = 0; i < 100; i++ )); do
        [[ -s ${dir}/polite && -s ${dir}/stubborn ]] && break
        sleep 0.1
    done
    [[ -s ${dir}/polite && -s ${dir}/stubborn ]] || fail "the tests did not start: ${ cat "${dir}/output"; }"
    kill "${pid}"
    wait "${pid}"
    assertFileExists "${dir}/cleaned"
    for name in polite stubborn child late; do
        kill -0 "${ cat "${dir}/${name}"; }" 2> /dev/null && fail "${name} is still running"
    done
    return 0
}

# Without ps, which a small system can lack, the given processes are still ended, but never those of others

testEndProcessTrees() {
    local other mine
    other="${ bash -c 'sleep 30 > /dev/null & echo $!'; }" # its parent has gone, so it is not ours
    sleep 30 & mine=$!
    _endProcessTrees 1 ${mine} ${other}
    kill -0 ${mine} 2> /dev/null && fail "still running"
    kill -0 ${other} 2> /dev/null || fail "one that is not ours was ended"
    kill ${other}
    sleep 30 & mine=$!
    ( ps() { return 127; }; _endProcessTrees 1 ${mine} )
    kill -0 ${mine} 2> /dev/null && fail "still running, without ps"

    # One that ended, but that its parent has not waited for, is not running

    sleep 30 & mine=$!
    assertEqual "${mine}" "${ ( ps() { echo "${mine} 1 S"; echo "1 0 Z"; }; _processTrees tree '' ${mine} 1; echo "${tree[*]}" ); }"
    kill ${mine}
    return 0
}

source rayvn.up 'rayvn/test' 'rayvn/test-harness'
main "$@"
