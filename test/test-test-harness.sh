#!/usr/bin/env bash

# Running a project's tests: how many run at once, and their results.

main() {
    init "$@"

    testRunsLimitedAtOnce
    testSlotCount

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

source rayvn.up 'rayvn/test' 'rayvn/test-harness'
main "$@"
