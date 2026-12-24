#!/usr/bin/env bash
# shellcheck disable=SC2155,SC2120

main() {
    init "$@"

    testFileAndStringInputResultsMatch
    testSourceSafeStaticVarsWithoutFilter
    testSourceSafeStaticVarsWithFilter
    testNothingRuns
    testIntegersAreNotEvaluated
    testReaderAndBashAgree
    testIgnoredValues
    testThemeIndexIsANumber
    testFilterReadsNamesNotLines
    testValuesAreGlobalAndUnchanged
    testIgnoredStatementsAreReported

    return 0
}

init() {
    local debugOptions=()
    case "$1" in
        --debug*) setDebug "$@"; shift $? ;;
    esac
    if isDebugEnabled; then
        declare -grx tempDir="${ debugDir; }"
    else
        declare -grx tempDir="${ tempDirPath; }"
    fi

    declare -grx evilEnvFilePath="${tempDir}/evil.env"
    declare -grx safeEnvFilePath="${tempDir}/safe.env"
    declare -grx safeFilteredEnvFilePath="${tempDir}/safe-filtered.env"

    # Create evilEnvFile and evilEnvVar

    local testCaseFile="${rayvnHome}/test/files/config-test-case"
    cat "${testCaseFile}" > ${evilEnvFilePath} || fail
    declare -grx evilEnvFile="${evilEnvFilePath}"
    declare -grx evilEnvVar="${ cat "${evilEnvFile}"; }"

    # Create safe files

    extractSafeStaticVars "${evilEnvFile}" > "${safeEnvFilePath}"
    extractSafeStaticVars "${evilEnvFile}" project > "${safeFilteredEnvFilePath}"
    declare -grx safeEnvFile="${safeEnvFilePath}"
    declare -grx safeFilteredEnvFile="${safeFilteredEnvFilePath}"
}

testFileAndStringInputResultsMatch() {
     local safeFromFile safeFromString safeFilteredFromFile safeFilteredFromString

     # First, test without prefix filter

     safeFromFile="${ extractSafeStaticVars "${evilEnvFile}"; }"
     safeFromString="${ extractSafeStaticVars "${evilEnvVar}"; }"

     assertEqual "${safeFromFile}" "${safeFromString}"

     # And test again with prefix filter

     safeFilteredFromFile="${ extractSafeStaticVars "${evilEnvFile}" project; }"
     safeFilteredFromString="${ extractSafeStaticVars "${evilEnvVar}" project; }"

     assertEqual "${safeFilteredFromFile}" "${safeFilteredFromString}"
}

testSourceSafeStaticVarsWithoutFilter() {

    # Do this in a subshell so we don't contaminate test env
    (

        # Ensure that none of the unexpected/unsafe functions and vars are defined

        assertNoUnsafeVarsOrFunctionsAreDefined

        # Ensure that none of the expected/safe vars are defined yet

        assertNoSafeVarsAreDefined

        # Source our evil file

        sourceConfigFile "${evilEnvFile}"

        # Ensure that none of the unexpected/unsafe functions and vars are defined

        assertNoUnsafeVarsOrFunctionsAreDefined

        # Ensure that all the expected/safe vars are defined

        assertSafeVarsAreDefined

        # Check values

        assertProjectValues
        assertNonProjectValues

    ) || exit 1
}

testSourceSafeStaticVarsWithFilter() {

    # Do this in a subshell so we don't contaminate test env
    (
        # Ensure that none of the unexpected/unsafe functions and vars are defined

        assertNoUnsafeVarsOrFunctionsAreDefined

        # Ensure that none of the expected/safe vars are defined yet

        assertNoSafeVarsAreDefined

        # Source our evil file

        sourceConfigFile "${evilEnvFile}" project

        # Ensure that none of the unexpected/unsafe functions and vars are defined

        assertNoUnsafeVarsOrFunctionsAreDefined

        # Ensure that all the expected/safe project vars are defined and none of the non project vars are

        assertOnlySafeProjectVarsAreDefined

        # Check values

        assertProjectValues

    ) || exit 1
}

assertNoUnsafeVarsOrFunctionsAreDefined() {
    assertFunctionIsNotDefined safeFunction
    assertFunctionIsNotDefined evilFunction
    assertFunctionIsNotDefined evilFunction2

    assertVarIsNotDefined evilUserName
    assertVarIsNotDefined evilUserBio
    assertVarIsNotDefined evilMessage
    assertVarIsNotDefined evilUserDetailsArray
    assertHashTableIsNotDefined evilDevelopersMap
    local name
    for name in evilTypo evilChain evilAnd evilPipe evilInteger evilIndexed evilReference evilParameter evilGlob \
                evilBrace; do
        assertVarIsNotDefined "${name}"
    done
}

assertNoSafeVarsAreDefined() {
    assertVarIsNotDefined projectName
    assertVarIsNotDefined projectVersion
    assertVarIsNotDefined projectReleaseDate
    assertHashTableIsNotDefined projectDependencies
    assertVarIsNotDefined projectHasNoSuchVariable

    assertVarIsNotDefined user1Details
    assertVarIsNotDefined user2Details
    assertVarIsNotDefined userCount
    assertVarIsNotDefined userBio
    assertVarIsNotDefined notes
    assertVarIsNotDefined nickname
    assertVarIsNotDefined greeting
}

assertSafeVarsAreDefined() {
    assertVarIsDefined projectName
    assertVarIsDefined projectVersion
    assertVarIsDefined projectReleaseDate
    assertHashTableIsDefined projectDependencies
    assertVarIsDefined projectHasNoSuchVariable

    assertVarIsDefined user1Details
    assertVarIsDefined user2Details
    assertVarIsDefined userCount
    assertVarIsDefined userBio
    assertVarIsDefined notes
    assertVarIsDefined nickname
    assertVarIsDefined greeting
    assertVarIsDefined theme

    assertVarIsDefined expectedSafeVars
}

assertOnlySafeProjectVarsAreDefined() {
    assertVarIsDefined projectName
    assertVarIsDefined projectVersion
    assertVarIsDefined projectReleaseDate
    assertHashTableIsDefined projectDependencies
    assertVarIsDefined projectHasNoSuchVariable

    assertVarIsNotDefined user1Details
    assertVarIsNotDefined user2Details
    assertVarIsNotDefined userCount
    assertVarIsNotDefined userBio
    assertVarIsNotDefined notes
    assertVarIsNotDefined nickname
    assertVarIsNotDefined greeting

    assertVarIsNotDefined expectedSafeVars
}

assertProjectValues() {
    assertVarEquals projectName foo
    assertVarEquals projectVersion '0.1.0'
    assertVarEquals projectReleaseDate ''
    assertVarEquals projectHasNoSuchVariable true
    assertHashValue projectDependencies 'awk_min' '20250116'
    assertHashValue projectDependencies 'awk_brew' 'true'
    assertHashValue projectDependencies 'awk_extract' '2'
}

# The statements that would run a command (evilCommand) or change PATH or IFS are left out, and none runs.

testNothingRuns() {
    (
        local marker="${tempDir}/evil-command-ran"
        evilCommand() { touch "${marker}"; }
        local path="${PATH}" ifs="${IFS}"
        sourceConfigFile "${evilEnvFile}" 2> /dev/null
        assertFileDoesNotExist "${marker}" "a statement in the config file ran a command"
        assertEqual "${path}" "${PATH}" "PATH must not be set by a config file"
        assertEqual "${ifs}" "${IFS}" "IFS must not be set by a config file"
        assertVarEquals quotedHash 'a#b'
        assertVarEquals urlWithFragment 'https://example.com/page#section'
    ) || exit 1
}

# Bash evaluates a value given to an integer as arithmetic, following names to strings, which can run a command.

testIntegersAreNotEvaluated() {
    local marker="${tempDir}/evil-integer-ran"
    local note="note='a[\$(touch ${marker})]'"
    local -a configs=(
        $'declare -i count=1\ncount=note'
        $'declare -i count=1\ndeclare count=note'
        $'declare -ai count=(1)\ncount=(note)'
        $'declare -ai count=(1)\ndeclare -a count=(2 note)'
        $'declare -i count\ncount=note'
        $'declare -i count=1\ncount=([0]=note)'
    )
    local config output
    for config in "${configs[@]}"; do
        output="${ ( sourceConfigFile "${note}"$'\n'"${config}"$'\nafter=yes'; echo "after=${after}" ) 2>&1; }"
        assertFileDoesNotExist "${marker}" "a command ran: ${config}"
        assertContains "count ignored: the value of an integer (declare -i) must be a number" "${output}"
        assertContains "after=yes" "${output}" "what follows must still be read"
    done

    # An integer of the program: a global, a caller's local, and a global that a caller's local hides

    (
        declare -gi count=1
        sourceConfigFile "${note}"$'\ncount=note' 2> /dev/null; assertEqual 1 "${count}"
        sourceConfigFile 'count=5'; count+=1; assertEqual 6 "${count}" "it must stay an integer"
        hide() { local count=x; sourceConfigFile "${note}"$'\ndeclare count=note'; }
        hide; assertEqual note "${count}"
        callerLocal() { local -i total=1; sourceConfigFile "${note}"$'\ntotal=note' 2> /dev/null; assertEqual 1 "${total}"; }
        callerLocal
        assertFileDoesNotExist "${marker}"
    ) || exit 1

    # A reference of the program

    (
        local -n someRef=target; local target=unchanged
        output="${ sourceConfigFile 'someRef=changed' 2>&1; }"
        assertEqual unchanged "${target}"
        assertContains "someRef ignored: it is a reference" "${output}"
    ) || exit 1
}

# Configs that bash would read otherwise than the reader could: none may run a command, however it is loaded. Declare and
# local read '(...)' again, as an array's value, and only space, tab and newline separate words, so only after one of
# them does '#' start a comment.

testReaderAndBashAgree() {
    local marker="${tempDir}/evil-form-ran" space config
    local run="\$(touch ${marker})"
    local -a configs=(
        "declare -a x='(${run})'"
        "declare -A x='([k]=${run})'"
        "declare -a x=\"(\\${run})\""
        "declare -a x=\$'\\x28${run})'"
        "declare -a x=\\('${run}'\\)"
        "declare -au x='(${run})'"
        $'x=(1)\n'"declare x='(${run})'"
        $'x=(1)\n'"declare -x x='(${run})'"
        $'x=(1)\n'"x='(${run})'"
        $'declare -A x=([a]=1)\n'"x='([k]=${run})'"
        "declare -a x=('(${run})' '[a[${run}]]=1')"
        $'x=(1)\n'"declare -A x=(['a[${run}]']=1)"
        $'x=1\n'"declare -A x=(['a[${run}]']=1)"
        $'declare -A x=([k]=1)\n'"declare -a x=('a[${run}]')"
        "declare -A x=(['${run}']='(${run})')"
    )
    for space in $'\r' $'\v' $'\f' $'\u3000' $'\u2003' $'\u00a0' $'\u0085'; do
        configs+=("x=(a${space}# ); touch ${marker} ; y=("$'\n)' "x=(a ${space}# ); touch ${marker} ; y=("$'\n)'
                  "x=1${space}# ; touch ${marker}" "x=1${space}; touch ${marker}" "${space}x=1 touch ${marker}")
    done
    [[ ${HOME} == "${testHome}" ]] || fail "HOME must be the test's temp HOME"
    local confFile; confFile="${ _cfgConfigFile evil; }"; mkdir -p "${confFile%/*}" || fail
    for config in "${configs[@]}"; do
        ( sourceConfigFile "${config}" ) &> /dev/null
        assertFileDoesNotExist "${marker}" "a command ran: ${config}"
        ( sourceConfigFile "${config}" x ) &> /dev/null
        assertFileDoesNotExist "${marker}" "a command ran, with a prefix filter: ${config}"
        printf '%s\n' "${config}" > "${confFile}"
        ( unset '_configLoaded[evil]'; _cfgLoadConfig evil ) &> /dev/null
        assertFileDoesNotExist "${marker}" "a command ran in the settings reader: ${config}"
    done

    # Such a value is kept as it is without declare, and can be a setting's

    (
        sourceConfigFile "x='(a b)'"; assertVarEquals x '(a b)'
        printf '%s\n' "x=(1)" "x='(a b)'" > "${confFile}"; _cfgLoadConfig evil
        assertEqual '(a b)' "${_configValues[evil/x]%%$'\x1f'*}"
    ) || exit 1
    assertContains "cannot follow 'declare'" "${ sourceConfigFile "declare x='(a b)'" 2>&1; }"
}

testIgnoredValues() {
    (
        local output name
        sourceConfigFile $'declare -i fixedNum=1\ndeclare -rx fixedNum' || fail
        assertVarType fixedNum rxi
        sourceConfigFile $'declare -i total=1\ntotal=\'\'' || fail
        assertVarEquals total 0
        output="${ sourceConfigFile $'declare -i other=1\nother=text' 2>&1; }" || fail "an ignored value must not be a failure"
        assertContains "other ignored" "${output}"
        sourceConfigFile $'declare -ai nums=(1 2)\ndeclare -ai nums=(3 4)' || fail; assertArrayEquals nums 3 4
        sourceConfigFile 'nums=(5 "6")' || fail; assertArrayEquals nums 5 6
        output="${ sourceConfigFile $'rayvnTest_TraceFail=1\ndeclare -x GIT_PAGER=x\ndeclare -x EDITOR=x\nhttps_proxy=x\nresult_=x' 2>&1; }"
        for name in rayvnTest_TraceFail GIT_PAGER EDITOR https_proxy result_; do
            assertContains "${name} cannot be set by a config file" "${output}"
        done
        declare -gn aRef=target; declare -g target=1
        sourceConfigFile 'aRef=5' 2> /dev/null; assertEqual 1 "${target}" "a number must not go through a reference"
    ) || exit 1
}

# The index in the saved theme is used in arithmetic

testThemeIndexIsANumber() {
    local home; home="${ makeTempDir; }"; mkdir -p "${home}/.config/rayvn" || fail
    local script="${home}/colors.sh" index output
    printf '%s\n' '#!/usr/bin/env bash' 'main() { show bold x; (( _currentThemeIndex == 0 )); echo "index=${_currentThemeIndex}"; }' \
        'rayvnTest_Force24BitColor=1' "source rayvn.up 'rayvn/core'" main > "${script}"
    for index in "'a[\$(touch ${home}/ran)]'" 2; do
        echo "declare -a theme=(Dark ${index} 1 2 3 4 5 6 7 8)" > "${home}/.config/rayvn/current.theme"
        output="${ HOME="${home}" XDG_CONFIG_HOME='' bash "${script}" 2>&1; }"
        assertFileDoesNotExist "${home}/ran" "a command in the theme ran"
    done
    assertContains "index=2" "${output}" "a saved theme must still be used"
}

# A line inside a string that looks like an assignment is part of the string.

testFilterReadsNamesNotLines() {
    local marker="${tempDir}/evil-line-ran" output
    local config=$'projectName=demo\nnotes=\'\nprojectVersion=1; touch '"${marker}"$' #\'\nmyproject=no'
    config+=$'\ndeclare -a projectList=(\n  one # (first\n  "two)"\n)\nprojectLast=yes' # lint-ok
    output="${ extractSafeStaticVars "${config}" project; }"
    assertEqual $'projectName=demo\ndeclare -a projectList=(\n  one # (first\n  "two)"\n)\nprojectLast=yes' "${output}"
    (
        sourceConfigFile "${config}" project
        assertFileDoesNotExist "${marker}" "a line of a string ran as a command"
        assertVarIsNotDefined projectVersion
        assertVarIsNotDefined notes
        assertArrayEquals projectList one 'two)'
        assertVarEquals projectLast yes
    ) || exit 1
}

testValuesAreGlobalAndUnchanged() {
    (
        load() { sourceConfigFile $'text=\'\ndeclare -x inner=1\n\'\n  declare -A map=(["a b"]=1)\ndeclare -xr fixed="x=y"\ndeclare plain=z
input=in\nprefixFilter=filter'; }
        load
        assertVarEquals text $'\ndeclare -x inner=1\n' "a string must not change"
        assertHashValue map 'a b' 1
        assertVarEquals fixed 'x=y'
        assertVarType fixed rx
        assertVarEquals plain z
        assertVarEquals input in
        assertVarEquals prefixFilter filter
    ) || exit 1
}

# Each statement left out is reported, with its line number and why.

testIgnoredStatementsAreReported() {
    local errors; errors="${ extractSafeStaticVars "${evilEnvFile}" 2>&1 > /dev/null; }"
    assertContains "line 27 ignored: it is a function" "${errors}"
    assertContains "line 38 ignored: it is not a variable assignment" "${errors}"
    assertContains "line 106 ignored: a value cannot expand anything" "${errors}"
    assertContains "ignored: something other than a comment follows the value" "${errors}"
    assertContains "ignored: declare -n is not allowed" "${errors}"
    assertContains "ignored: PATH cannot be set by a config file" "${errors}"
    assertContains "ignored: the key of an array that is not associative (declare -A) must be a number" "${errors}"
}

assertNonProjectValues() {
    assertArrayEquals user1Details John Doe 25
    assertArrayEquals user2Details Billy Bob 17
    assertVarEquals userCount 17
    assertVarType userCount rxi
    assertVarEquals userBio "I am a passionate developer who loves to solve complex problems and build efficient software."
    assertVarEquals nickname freddy
    assertVarEquals greeting hello
    assertArrayEquals notes "This is the first line of my note." \
                            "This is the second line of my note." \
                            "This is a paragraph. It should be multiple lines and can be split across multiple lines: don't end quote, just continue with backslashes inside the same quoted string. This is a test of the emergency broadcast system. It is only a test! Yes, really. It is a pretty boring test, but a test nonetheless."
}

testHome="${ mktemp -d; }" || exit 1 # so that the real config is never written
export HOME="${testHome}"
unset XDG_CONFIG_HOME
source rayvn.up 'rayvn/core' 'rayvn/test' 'rayvn/debug' 'rayvn/config'

main "$@"
