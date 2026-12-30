#!/usr/bin/env bash

main() {
    init "$@"

    # Core utility tests
    testCallersVariableNames
    testAssertCommandSuccess
    testAssertCommandFailure
    testAssertCommandStderr
    testAssertCommandCustomError
    testAssertCommandQuiet
    testAssertCommandTransform
    testAssertCommandWithEval
    testAssertCommandCaptureStdout
    testTrim
    testCanOpenUrls
    testFirstRunHasThemeColors
    testSavedThemeColorOrder
    testRepeat
    testPadString
    testStripAnsi
    testContainsAnsi
    testDirName
    testBaseName
    testIndexOf
    testIsMemberOf
    testMaxArrayElementLength
    testVarDefined
    testPushPopIFS
    testNumericPlaces
    testRandomInteger
    testTempDirPath
    testConfigDirPathNonIdentifierName
    testShowCommonOptions
    testShowCommonOptionsPositional
    testNoExitLineWhenRedirected
    testExitHandlerFailureIsIsolated
    testMainExitHandler
    testEraseVarsWritesNoFile
    testScriptNameUnwrapsNixWrapper
    testMakeTempFile
    testMakeTempDir
    testAssertValidFileName
    testOutputFunctions
    testShowHeader

    # show() function tests
    # File system assertions
    testAssertFileSystemAssertions
    testAssertGitRepo
    testAssertPathWithinDirectory

    # Argument parsing and map operations
    testBooleanAsInteger
    testParseOptionalArg
    testCopyMap

    # File I/O operations
    testEnsureDirMakeDir
    testMakeTempFifo
    testReadFile
    testReadFileUnreadable
    testSetLocale
    testBinaryPath

    # Random and time utilities
    testRandomHex
    testTimeUtilities

    # Umask and process utilities
    testWithUmask
    testExecuteClean
    testEraseVars
    testErrorStream

    # Numeric output
    testPadNumber

    # test.sh assertion functions
    testAssertInFile
    testAssertInPath
    testAssertFunctionExists
    testAssertVarExists
    testAssertVarType
    testAssertVarEqualsContains
    testAssertArrayEquals
    testAssertHash
    testAssertEqualIgnoreCase
    testPathUtilities
    testEchoOverride

    testShowBasicUsage
    testShowFormatCombinations
    testShowPerTextReset
    testShowColorReplacement
    testShowCommandSubstitution
    testShowThemeColors
    testShowPathAndUrl
    testShowLiteral
    testParseCommonOptions
    testProjectVersion
    testSecureTempShortage
    testSecureTempAdvice
    testRayvnTmpMountsOnce
    testSignalTraps
    testTildePath
    testShow256Colors
    testShowRGBColors
    testShowOptions
    testShowEdgeCases
    testShowDocumentedPatterns
    testShowEscapeCodesBasicStyles
    testShowEscapeCodesBasicColors
    testShowEscapeCodesBrightColors
    testShowEscapeCodes256Colors
    testShowEscapeCodesRGBColors
    testShowEscapeCodesStyleCombinations
    testShowEscapeCodesComplexPatterns
    testSecureTempDirIsRamBackedOnMacOS
    testWithTimeLimit
    testSecureTempDirNoRamTemp
    testKilledProgramIsCleanedUp
    testOrphanedRamDiskIsIdentified
    testSecureTempDirWhenRamIsFull
    testSubshellLeavesNoTempDir
    testUsePrivateDir
    testProcessIsGone
    testReadOnlyLeftoversAreRemoved
    testIsInstalled
    testAssertIntegers
    testCaptureSecret
    testListRayvnProjects
    testDownloadsDir
    testPlural

}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
    debug "in test-core"
}

# ============================================================================
# assertCommand tests
# ============================================================================

testAssertCommandSuccess() {
    assertTrue "assertCommand passes on successful command" assertCommand true
}

testAssertCommandFailure() {
    assertFalse "assertCommand fails on command failure" eval '( assertCommand false ) 2>/dev/null'
}

testAssertCommandStderr() {
    assertFalse "assertCommand fails on stderr output" \
        eval '( assertCommand bash -c '\''echo "error" >&2; exit 0'\'' ) 2>/dev/null'
}

testAssertCommandCustomError() {
    assertFalse "assertCommand --error fails correctly" \
        eval '( assertCommand --error "Custom error" false ) 2>/dev/null'
}

testAssertCommandQuiet() {
    assertFalse "assertCommand --quiet fails on stderr" \
        eval '( assertCommand --quiet --error "Error" bash -c '\''echo "secret" >&2; exit 0'\'' ) 2>/dev/null'
}

testAssertCommandTransform() {
    _stripBracketLines() { echo "$1" | grep -v '^\[.*\]$'; }
    assertTrue "assertCommand --transform suppresses transformed stderr" \
        eval '( assertCommand --transform _stripBracketLines bash -c '\''echo "[info]" >&2; exit 0'\'' ) 2>/dev/null'
}

testAssertCommandWithEval() {
    local testFile; testFile=${ makeTempFile test-XXXXXX; }
    assertCommand eval 'echo "hello" | cat > "'"${testFile}"'"'
    local content; content=${ cat "${testFile}"; }
    assertEqual "hello" "${content}" "assertCommand with eval handles pipelines"
}

testAssertCommandCaptureStdout() {
    local result
    result="${ assertCommand echo "test output"; }"
    assertEqual "test output" "${result}" "assertCommand passes stdout through"
}

# ============================================================================
# String utilities
# ============================================================================

testTrim() {
    assertEqual "hello" "${ trim "  hello  "; }" "trim removes leading/trailing spaces"
    assertEqual "hello" "${ trim "hello"; }" "trim leaves clean string alone"
    assertEqual "" "${ trim "  "; }" "trim on only spaces returns empty"
    assertEqual "" "${ trim ""; }" "trim on empty returns empty"
    assertEqual "tab" "${ trim "	tab	"; }" "trim removes tabs"
    assertEqual "multi  word" "${ trim "  multi  word  "; }" "trim preserves internal spaces"
}

testShowCommonOptions() {
    declare -A testEnvVars=(['TEST_VAR']="A test variable.")
    local output; output="${ showCommonOptions; }"
    assertContains '-h, --help' "${output}"
    assertContains 'Debug Options' "${output}"
    assertContains 'Environment Variables' "${output}"
    [[ ${output} != *$'\nOptions\n'* ]] || fail "no header unless --header"

    output="${ showCommonOptions --header --no-debug --env-vars testEnvVars; }"
    assertEqual $'\nOptions\n' "${output:0:9}" "--header prints a header first"
    [[ ${output} != *'Debug Options'* ]] || fail "--no-debug omits the debug options"
    assertContains 'TEST_VAR' "${output}"

    output="${ showCommonOptions --no-env --column 30; }"
    [[ ${output} != *'Environment Variables'* ]] || fail "--no-env omits the environment variables"
    assertContains "    -h, --help${ repeat ' ' 16; }Print this help message." "${ stripAnsi "${output}"; }"

    ( showCommonOptions --bogus ) &> /dev/null && fail "an unknown option must fail"
    ( showCommonOptions --column x ) &> /dev/null && fail "--column requires a number"
    return 0
}

# The older positional form: [col] [includeDebug] [includeEnvVars] [envMap]

testShowCommonOptionsPositional() {
    declare -A testEnvVars=(['TEST_VAR']="A test variable.")
    assertEqual "${ showCommonOptions --column 25 --no-debug --env-vars testEnvVars; }" \
        "${ showCommonOptions 25 false true testEnvVars; }" "the positional form matches the named one"
}

testRepeat() {
    assertEqual "xxxxx" "${ repeat "x" 5; }" "repeat char 5 times"
    assertEqual "ababab" "${ repeat "ab" 3; }" "repeat string 3 times"
    assertEqual "" "${ repeat "x" 0; }" "repeat 0 times returns empty"
    assertEqual "" "${ repeat "" 5; }" "repeat empty string returns empty"
    assertEqual '&\&\' "${ repeat '&\' 2; }" "repeat keeps & and backslashes"
}

testPadString() {
    assertEqual "hi   " "${ padString "hi" 5; }" "padString default pads after"
    assertEqual "hi   " "${ padString "hi" 5 after; }" "padString after pads right"
    assertEqual "   hi" "${ padString "hi" 5 before; }" "padString before pads left"
    assertEqual " hi  " "${ padString "hi" 5 center; }" "padString center pads both"
    assertEqual "hello" "${ padString "hello" 3; }" "padString no-op when string longer"
}

testStripAnsi() {
    local colored=$'\e[31mred\e[0m'
    assertEqual "red" "${ stripAnsi "${colored}"; }" "stripAnsi removes color codes"
    assertEqual "plain" "${ stripAnsi "plain"; }" "stripAnsi leaves plain text"
    local multi=$'\e[1;32mbold green\e[0m'
    assertEqual "bold green" "${ stripAnsi "${multi}"; }" "stripAnsi handles multi-code"
    local repeated=$'\e[1ma\e[0m-\e[1mb\e[0m-\e[38;2;8;109;221mc\e[0m'
    assertEqual "a-b-c" "${ stripAnsi "${repeated}"; }" "stripAnsi removes repeated and 24-bit color codes"
    assertEqual "" "${ stripAnsi $'\e[0m'; }" "stripAnsi leaves nothing of a code alone"
    assertEqual "" "${ stripAnsi ''; }" "stripAnsi handles an empty string"
    assertEqual $'a\nb' "${ stripAnsi $'\e[1ma\e[0m\nb'; }" "stripAnsi keeps newlines"
}

testContainsAnsi() {
    local colored=$'\e[31mred\e[0m'
    assertTrue "containsAnsi detects ANSI codes" containsAnsi "${colored}"
    assertFalse "containsAnsi returns false for plain text" containsAnsi "plain"
}

# ============================================================================
# Path utilities
# ============================================================================

testDirName() {
    assertEqual "/path/to" "${ dirName "/path/to/file"; }" "dirName extracts directory"
    assertEqual "/path/to" "${ dirName "/path/to/dir/"; }" "dirName handles trailing slash"
    assertEqual "file" "${ dirName "file"; }" "dirName of bare filename is itself"
}

testBaseName() {
    assertEqual "file" "${ baseName "/path/to/file"; }" "baseName extracts filename"
    assertEqual "dir" "${ baseName "/path/to/dir/"; }" "baseName handles trailing slash"
    assertEqual "file" "${ baseName "file"; }" "baseName of bare filename is itself"
}

# ============================================================================
# Array utilities
# ============================================================================

testIndexOf() {
    local array=("apple" "banana" "cherry")
    local index

    indexOf "banana" array index || fail "indexOf did not find element"
    assertEqual 1 ${index} "indexOf finds element at index 1"

    indexOf "apple" array index || fail "indexOf did not find element"
    assertEqual 0 ${index} "indexOf finds element at index 0"

    indexOf "missing" array index && fail "indexOf found element but should not have"
    assertEqual -1 ${index} "indexOf returns -1 for missing"

    indexOf -p 'ban' array index || fail "indexOf -p did not find element"
    assertEqual 1 ${index} "indexOf -p finds element at index 1"

    indexOf -s 'ry' array index || fail "indexOf -s did not find element"
    assertEqual 2 ${index} "indexOf -s finds element at index s"
}

testIsMemberOf() {
    local arr=("apple" "banana" "cherry")
    assertTrue "memberOf finds 'banana'" memberOf "banana" arr
    assertFalse "memberOf does not find 'grape'" memberOf "grape" arr
    arr=(-r x --)
    assertTrue "memberOf finds an item that is an option of indexOf" memberOf -r arr
    assertTrue "memberOf finds '--'" memberOf -- arr
    assertFalse "memberOf does not find '-p'" memberOf -p arr
}

testMaxArrayElementLength() {
    local arr=("a" "abc" "ab")
    assertEqual "3" "${ maxArrayElementLength arr; }" "maxArrayElementLength finds longest"
    local empty=()
    assertEqual "0" "${ maxArrayElementLength empty; }" "maxArrayElementLength of empty is 0"
}

# ============================================================================
# Variable utilities
# ============================================================================

testVarDefined() {
    local definedVar="value"
    assertTrue "varDefined finds defined var" varDefined definedVar
    assertFalse "varDefined does not find undefined var" varDefined undefinedVar
    local emptyVar=""
    assertTrue "varDefined finds empty var" varDefined emptyVar
}

testPushPopIFS() {
    local savedIFS="${IFS}" words

    # Basic push/pop restores IFS
    pushIFS $'\n'
    assertEqual $'\n' "${IFS}" "pushIFS sets IFS to newline"
    popIFS
    assertEqual "${savedIFS}" "${IFS}" "popIFS restores prior IFS"

    # Nested push/pop
    pushIFS ':'
    pushIFS $'\n'
    assertEqual $'\n' "${IFS}" "nested pushIFS sets innermost IFS"
    popIFS
    assertEqual ':' "${IFS}" "first popIFS restores colon IFS"
    popIFS
    assertEqual "${savedIFS}" "${IFS}" "second popIFS restores original IFS"

    # Word splitting works correctly with pushed IFS
    pushIFS ':'
    read -ra words <<< "a:b:c"
    popIFS
    assertEqual 3 "${#words[@]}" "read -ra splits on pushed colon IFS"
    assertEqual "a" "${words[0]}" "first word correct"
    assertEqual "c" "${words[2]}" "third word correct"

    # Push when IFS is unset, then pop restores unset state
    local origIFS="${IFS}"
    unset IFS
    pushIFS ' '
    assertEqual ' ' "${IFS}" "pushIFS sets IFS when previously unset"
    popIFS
    assertFalse "popIFS restores unset IFS" test -v IFS
    IFS="${origIFS}"

    # Stack underflow
    assertFalse "popIFS fails on empty stack" \
        eval '( popIFS ) 2>/dev/null'
}

# ============================================================================
# Numeric utilities
# ============================================================================

testNumericPlaces() {
    assertEqual "1" "${ numericPlaces 9; }" "numericPlaces for 0-9 is 1 digit"
    assertEqual "1" "${ numericPlaces 10; }" "numericPlaces for 0-10 (adjusted to 9) is 1"
    assertEqual "2" "${ numericPlaces 11; }" "numericPlaces for 0-11 (adjusted to 10) is 2"
    assertEqual "2" "${ numericPlaces 100; }" "numericPlaces for 0-100 (adjusted to 99) is 2"
    assertEqual "2" "${ numericPlaces 10 1; }" "numericPlaces 1-10 needs 2 digits"
    assertEqual "1" "${ numericPlaces 9 1; }" "numericPlaces 1-9 needs 1 digit"
}

testRandomInteger() {
    local val
    randomInteger val 10
    assertInRange "${val}" 0 10 "randomInteger in range 0-10"
    randomInteger val
    assertInRange "${val}" 0 4294967295 "randomInteger in range 0-4294967295"
}

# ============================================================================
# Temp file utilities
# ============================================================================

testTempDirPath() {
    local path; path=${ tempDirPath; }
    assertTrue "tempDirPath returns existing directory" test -d "${path}"

    local subpath; subpath=${ tempDirPath "subfile"; }
    assertEqual "${path}/subfile" "${subpath}" "tempDirPath with arg appends"
}

testConfigDirPathNonIdentifierName() {
    local name="rayvn-test.config.$$"
    local errFile; errFile=${ makeTempFile; }
    local dir; dir=${ configDirPath -p "${name}" 2> "${errFile}"; }
    assertEqual "${HOME}/.config/${name}" "${dir}" "configDirPath returns path for dotted name"
    assertTrue "configDirPath creates directory for dotted name" test -d "${dir}"
    assertTrue "configDirPath must not write errors for dotted name" test ! -s "${errFile}"
    rm -rf "${dir}" "${errFile}"
}

# Nix wrapProgram renames a script to .NAME-wrapped; scriptName (used in usage text) must still be NAME.

testScriptNameUnwrapsNixWrapper() {
    local dir; dir=${ makeTempDir; }
    printf '%s\n' '#!/usr/bin/env bash' 'source rayvn.up "rayvn/core" || exit' 'printf "%s" "${scriptName}"' > "${dir}/.tool-wrapped"
    cp "${dir}/.tool-wrapped" "${dir}/plain-tool" || fail
    assertEqual "tool" "${ bash "${dir}/.tool-wrapped" 2> /dev/null; }" "wrapped script name must be unwrapped"
    assertEqual "plain-tool" "${ bash "${dir}/plain-tool" 2> /dev/null; }" "unwrapped script name must be unchanged"
}

testNoExitLineWhenRedirected() {
    local dir; dir=${ makeTempDir; }
    printf '%s\n' '#!/usr/bin/env bash' 'source rayvn.up "rayvn/core" || exit' "printf 'data'" > "${dir}/emit"
    env -u rayvnTest_NoEchoOnExit bash "${dir}/emit" > "${dir}/out" 2> /dev/null
    assertEqual "4" "${ wc -c < "${dir}/out" | tr -d ' '; }" "redirected stdout must not get the exit spacing line"
}

# An exit handler that fails must not keep the others from running, the temp dir from being removed, nor change the status

testExitHandlerFailureIsIsolated() {
    local dir; dir=${ makeTempDir; }
    cat > "${dir}/failing" << 'EOF'
#!/usr/bin/env bash
main() {
    echo "secret" > "${ makeTempFile secret; }"
    echo "${_rayvnTempDir}" > "$1/temp-dir"
    addExitHandler 'fail "could not close"'
    addExitHandler "echo second >> '$1/log'"
    addExitHandler --last "echo last >> '$1/log'; exit 7"
    addExitHandler "echo third >> '$1/log'"
    exit 5
}
source rayvn.up 'rayvn/core' || exit
main "$@"
EOF
    local status=0
    bash "${dir}/failing" "${dir}" > /dev/null 2>&1 || status=$?
    assertEqual 5 ${status} "the program's exit status must be kept"
    assertEqual 'second third last' "${ tr '\n' ' ' < "${dir}/log" | gsed 's/ $//'; }" "every handler must run, in order"
    [[ ! -e ${ cat "${dir}/temp-dir"; } ]] || fail "the temp dir must be removed"
}

# A handler added with --main can change the main shell, e.g. its file descriptors, for those after it

testMainExitHandler() {
    local dir; dir=${ makeTempDir; }
    cat > "${dir}/main-handler" << 'EOF'
#!/usr/bin/env bash
source rayvn.up 'rayvn/core' || exit
value=before
addExitHandler 'value=subshell'
addExitHandler --main '[[ ${BASHPID} == $$ ]] && value+=" main"'
addExitHandler --last --main 'value+=" last"; echo "${value}"'
EOF
    assertEqual 'before main last' "${ bash "${dir}/main-handler" 2> /dev/null; }"
}

# eraseVars must not write what it erases to a file, as bash does with all that ${ } captures (in TMPDIR)

testEraseVarsWritesNoFile() {
    local dir; dir=${ makeTempDir; }
    (
        declare() {
            [[ $1 == -p && -f /dev/fd/1 ]] && echo "$2" >> "${dir}/in-files"
            builtin declare "$@"
        }
        local secret='s3cret' secretList=(one two)
        local -A secretMap=([a]=one)
        eraseVars secret secretList secretMap
        [[ -v secret || -v secretList || -v secretMap ]] && echo "not erased" >> "${dir}/in-files"
        true
    )
    (
        printf() { [[ $1 == -v ]] && echo "$2" >> "${dir}/erased"; builtin printf "$@"; }
        local IFS=$'\n' # which must not matter
        local secretList=(one two)
        eraseVars secretList
    )
    assertEqual 'secretList[0] secretList[1]' "${ tr '\n' ' ' < "${dir}/erased" | gsed 's/ $//'; }"
    [[ ! -e ${dir}/in-files ]] || fail "eraseVars wrote to a file: ${ cat "${dir}/in-files"; }"
}

testMakeTempFile() {
    local file; file=${ makeTempFile test-XXXXXX; }
    assertTrue "makeTempFile creates file" test -f "${file}"
    assertContains "test-" "${file}" "makeTempFile uses template"
    rm -f "${file}"
}

testMakeTempDir() {
    local dir; dir=${ makeTempDir testdir-XXXXXX; }
    assertTrue "makeTempDir creates directory" test -d "${dir}"
    assertContains "testdir-" "${dir}" "makeTempDir uses template"
    rmdir "${dir}"
}

# ============================================================================
# Validation
# ============================================================================

testAssertValidFileName() {
    assertTrue "assertValidFileName accepts 'valid-file.txt'" assertValidFileName "valid-file.txt"
    assertTrue "assertValidFileName accepts 'file_name'" assertValidFileName "file_name"
    assertTrue "assertValidFileName accepts '123'" assertValidFileName "123"

    assertFalse "assertValidFileName rejects empty" \
        eval '( assertValidFileName "" ) 2>/dev/null'

    assertFalse "assertValidFileName rejects '.'" \
        eval '( assertValidFileName "." ) 2>/dev/null'

    assertFalse "assertValidFileName rejects '..'" \
        eval '( assertValidFileName ".." ) 2>/dev/null'

    assertFalse "assertValidFileName rejects '/'" \
        eval '( assertValidFileName "path/file" ) 2>/dev/null'

    assertFalse "assertValidFileName rejects ':'" \
        eval '( assertValidFileName "file:name" ) 2>/dev/null'
}

# ============================================================================
# Output functions
# ============================================================================

testOutputFunctions() {
    local result

    # warn: ⚠️ prefix, message, and show format args in remaining args
    result=${ warn "something wrong" 2>&1; }
    assertContains "⚠️" "${ stripAnsi "${result}"; }" "warn includes ⚠️ prefix"
    assertContains "something wrong" "${ stripAnsi "${result}"; }" "warn includes message"
    result=${ warn "first" bold "second" 2>&1; }
    assertContains "second" "${ stripAnsi "${result}"; }" "warn passes remaining args to show"

    # error: 🔺 prefix, message, and show format args
    result=${ error "bad thing" 2>&1; }
    assertContains "🔺" "${ stripAnsi "${result}"; }" "error includes 🔺 prefix"
    assertContains "bad thing" "${ stripAnsi "${result}"; }" "error includes message"
    result=${ error "msg" bold "detail" 2>&1; }
    assertContains "detail" "${ stripAnsi "${result}"; }" "error passes remaining args to show"

    # invalidArgs: exits 1, message in output, show format args
    assertFalse "invalidArgs exits 1" eval '( invalidArgs "bad input" ) 2>/dev/null'
    result=${ ( invalidArgs "bad input" ) 2>&1; }
    assertContains "bad input" "${ stripAnsi "${result}"; }" "invalidArgs includes message"
    result=${ ( invalidArgs "msg" bold "detail" ) 2>&1; }
    assertContains "detail" "${ stripAnsi "${result}"; }" "invalidArgs passes remaining args to show"

    # fail: exits 1, message, --trace adds stack, show format args
    assertFalse "fail exits 1" eval '( fail "broken" ) 2>/dev/null'
    result=${ ( fail "broken" ) 2>&1; }
    assertContains "broken" "${ stripAnsi "${result}"; }" "fail includes message"
    result=${ ( fail "msg" bold "detail" ) 2>&1; }
    assertContains "detail" "${ stripAnsi "${result}"; }" "fail passes remaining args to show"
    result=${ ( fail ) 2>&1; }
    assertEqual '' "${ stripAnsi "${result}"; }" "fail without a message prints nothing"
    assertFalse "fail without a message exits 1" eval '( fail ) 2>/dev/null'
    result=${ ( fail --trace "traced" ) 2>&1; }
    assertContains "traced" "${ stripAnsi "${result}"; }" "fail --trace includes message"
    assertContains "->" "${ stripAnsi "${result}"; }" "fail --trace includes stack"

    # bye: exits 0, or 1 with an (error) message, show format args
    assertTrue "bye exits 0" eval '( bye ) > /dev/null 2>&1'
    assertFalse "bye with a message exits 1" eval '( bye "unknown argument: x" ) > /dev/null 2>&1'
    result=${ ( bye "farewell" ) 2>&1; }
    assertContains "farewell" "${ stripAnsi "${result}"; }" "bye includes message"
    result=${ ( bye "msg" bold "detail" ) 2>&1; }
    assertContains "detail" "${ stripAnsi "${result}"; }" "bye passes remaining args to show"

    # stackTrace: stack in output with and without message, show format args
    result=${ ( stackTrace ) 2>&1; }
    assertContains "->" "${ stripAnsi "${result}"; }" "stackTrace outputs stack"
    result=${ ( stackTrace "trace message" ) 2>&1; }
    assertContains "trace message" "${ stripAnsi "${result}"; }" "stackTrace includes message"
    assertContains "->" "${ stripAnsi "${result}"; }" "stackTrace with message still shows stack"
    result=${ ( stackTrace "msg" bold "detail" ) 2>&1; }
    assertContains "detail" "${ stripAnsi "${result}"; }" "stackTrace passes remaining args to show"
}

testShowHeader() {
    local output

    output=${ showHeader "My Title"; }
    assertContains "My Title" "${output}" "header includes title"

    output=${ showHeader -u "lowercase title"; }
    assertContains "LOWERCASE TITLE" "${output}" "header -u uppercases title"

    output=${ showHeader "Title" "Subtitle line"; }
    assertContains "Subtitle line" "${output}" "header includes subtitle"

    output=${ showHeader "Title" "plain" bold "styled"; }
    assertContains "plain" "${output}" "header subtitle first arg present"
    assertContains "styled" "${output}" "header subtitle passes remaining args to show"

    output=${ showHeader 0 "colored header"; }
    assertContains "colored header" "${output}" "header with colorIndex 0"

    output=${ showHeader 99 "clamped header"; }
    assertContains "clamped header" "${output}" "header with out-of-range colorIndex is clamped"
}

# ============================================================================
# show() function tests
# ============================================================================

testShowBasicUsage() {
    echo ""
    echo "Testing show() Basic Usage"
    echo "=========================="

    local result

    result=${ show blue "text"; }
    assertEqualStripped "text" "${result}" "Color only: blue"

    result=${ show bold "text"; }
    assertEqualStripped "text" "${result}" "Style only: bold"

    result=${ show italic "text"; }
    assertEqualStripped "text" "${result}" "Style only: italic"

    result=${ show dim "text"; }
    assertEqualStripped "text" "${result}" "Style only: dim"

    result=${ show bold blue "text"; }
    assertEqualStripped "text" "${result}" "Combined: bold blue"

    result=${ show italic green "text"; }
    assertEqualStripped "text" "${result}" "Combined: italic green"

    result=${ show "plain text"; }
    assertEqualStripped "plain text" "${result}" "Plain text"

    result=${ show "word1" "word2" "word3"; }
    assertEqualStripped "word1 word2 word3" "${result}" "Multiple plain arguments"
}

testShowFormatCombinations() {
    echo ""
    echo "Testing show() Format Combinations"
    echo "==================================="

    local result

    result=${ show bold italic "text"; }
    assertEqualStripped "text" "${result}" "Multiple styles: bold italic"

    result=${ show bold italic underline "text"; }
    assertEqualStripped "text" "${result}" "Triple style: bold italic underline"

    result=${ show bold italic blue "text"; }
    assertEqualStripped "text" "${result}" "Color + styles: bold italic blue"

    result=${ show dim underline red "text"; }
    assertEqualStripped "text" "${result}" "Styles + color: dim underline red"
}

testShowPerTextReset() {
    echo ""
    echo "Testing show() Per-Text Reset"
    echo "=============================="

    local result

    result=${ show italic "starts italic" blue "blue only"; }
    assertEqualStripped "starts italic blue only" "${result}" "Auto-reset: italic does not carry to next arg"

    result=${ show bold "bold start" "plain continues" "still plain"; }
    assertEqualStripped "bold start plain continues still plain" "${result}" "Auto-reset: bold does not carry to next arg"

    result=${ show italic "one" bold "two" underline "three"; }
    assertEqualStripped "one two three" "${result}" "Each arg gets only its own format"
}

testShowColorReplacement() {
    echo ""
    echo "Testing show() Color Replacement"
    echo "================================="

    local result

    result=${ show blue "blue" red "red (replaces blue)"; }
    assertEqualStripped "red (replaces blue)" "${result}" "Color replacement: blue to red"

    result=${ show green "green" yellow "yellow" magenta "magenta"; }
    assertEqualStripped "" "${result}" "Multiple color replacements"

    result=${ show bold blue "bold blue" red "bold red (color replaced)"; }
    assertEqualStripped "bold blue bold red (color replaced)" "${result}" "Color replacement preserves style"
}


testShowCommandSubstitution() {
    echo ""
    echo "Testing show() Command Substitution"
    echo "===================================="

    local result message

    message="${ show bold "text" ;}"
    assertEqualStripped "text" "${message}" "Command substitution: basic"

    message="${ show bold green "styled text" ;}"
    assertEqualStripped "styled text" "${message}" "Command substitution: styled"

    message="${ show "Start" cyan "middle" "end" ;}"
    assertEqualStripped "Start middle end" "${message}" "Command substitution: multiple formats"

    result="${ show green "success" ;}"
    assertEqualStripped "" "${result}" "Assignment from substitution"
}

testShowPathAndUrl() {
    local result
    result=${ show "Wrote" path "${HOME}/notes/today.md" "and" url "${HOME}/page.html"; }
    assertEqualStripped "Wrote ~/notes/today.md and ${HOME}/page.html" "${result}" "path shows ~ for your home; url does not"
    assertEqual "${ show bright-blue "x"; }" "${ show path "x"; }" "path is bright blue"
    assertEqual "${ show bright-blue "x"; }" "${ show url "x"; }" "url is bright blue"
    result=${ show path "/tmp/a" "${HOME}/plain"; }
    assertEqualStripped "/tmp/a ${HOME}/plain" "${result}" "only the next text gets ~"
    result=${ error "could not keep" path "${HOME}/a.key" error "as" path "${HOME}/b.key" 2>&1; }
    assertEqualStripped "🔺 could not keep ~/a.key as ~/b.key" "${result}" "in error, then continuing in its color"
    result=${ show path "bold" url "error"; }
    assertEqualStripped "bold error" "${result}" "the arg after path or url is text, even a format name"
}

testSignalTraps() {
    local traps
    traps="${ bash --norc -ic 'source rayvn.up > /dev/null 2>&1; trap -p INT TERM HUP' 2> /dev/null < /dev/null; }"
    [[ ${traps} == *_onRayvn* ]] && # not empty: signals ignored by the test harness stay ignored
        fail "in an interactive shell, ctrl-c (and TERM, HUP) must do what the shell does, not: ${traps}"
    traps="${ bash -c 'source rayvn.up > /dev/null 2>&1; trap -p TERM' 2> /dev/null < /dev/null; }"
    assertContains "_onRayvnTerm" "${traps}" "a script must still handle signals" # not INT: the harness ignores it,
                                                                                    # and a script cannot trap it then
}

# parseCommonOptions must stay: the argument parsers rayvn generated before 0.6 call it, so scripts released with them
# (e.g. valt 0.3.6) break without it. It handles -v and --version, and returns how many args it handled.

testParseCommonOptions() {
    assertEqual "${ projectVersion rayvn; }" "${ ( parseCommonOptions rayvn -v ) 2>&1; }" "-v must show the version"
    assertEqual "${ projectVersion rayvn true; }" "${ ( parseCommonOptions rayvn --version ) 2>&1; }" \
        "--version must show the version and date"
    local handled=0
    parseCommonOptions rayvn list all || handled=$?
    assertEqual 0 "${handled}" "with no common options, no args are handled"
}

# --version says what code runs: the release's date, or that it is not a release, and the commit, if known: in a Nix build's
# rayvn.pkg, or checked out

testProjectVersion() {
    local dir; dir="${ makeTempDir; }"
    mkdir -p "${dir}/bin" "${dir}/lib"
    versionOf() {
        printf '%s\n' "projectName='verdemo'" "$@" > "${dir}/rayvn.pkg"
        ( _addRayvnProject verdemo "${dir}"; stripAnsi "${ projectVersion verdemo true; }" )
    }
    local release=("projectVersion='1.2.0'" "projectReleaseDate='2026-12-01 10:00:00 PST'")
    local later=("projectVersion='1.2.0+'" "projectReleaseDate=''")
    local build=("projectBuildRev='abc1234'" "projectBuildDate='2026-12-20'")

    assertEqual 'verdemo 1.2.0 (released 2026-12-01 10:00:00 PST)' "${ versionOf "${release[@]}"; }"
    assertEqual 'verdemo 1.2.0 (released 2026-12-01 10:00:00 PST, commit abc1234)' "${ versionOf "${release[@]}" "${build[@]}"; }"
    assertEqual 'verdemo 1.2.0+ (development)' "${ versionOf "${later[@]}"; }"
    assertEqual 'verdemo 1.2.0+ (development)' "${ versionOf "${later[@]}" "projectBuildRev=''" "projectBuildDate='1970-01-01'"; }"
    assertEqual 'verdemo 1.2.0+ (development, commit abc1234 of 2026-12-20)' "${ versionOf "${later[@]}" "${build[@]}"; }"

    git -C "${dir}" init -q && git -C "${dir}" -c user.name=alex -c user.email=alex@example.com commit -q --allow-empty -m one || fail
    local commit; commit="${ git -C "${dir}" log -1 --format='%h of %cs'; }"
    assertEqual "verdemo 1.2.0+ (development, commit ${commit})" "${ versionOf "${later[@]}"; }"
}

# On a Mac without rayvn-tmp's tmpfs, the advice is to install it, once and only where that would help, and its status must
# not say that secrets are on disk

testSecureTempAdvice() {
    local script='source rayvn.up; showSecureTempAdvice 5000; echo large >&2; showSecureTempAdvice; showSecureTempAdvice'
    local -a missing=(env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp)
    local output; output="${ "${missing[@]}" bash -c "${script}" 2>&1 > /dev/null; }"
    if (( onMacOS && ! inNix )); then
        assertEqual 'large' "${output%%$'\n'*}" "it must say nothing if more space is needed than it provides"
        assertEqual 1 "${ grep -c 'rayvn-tmp install' <<< "${output}"; }" "it must be said once"
        output="${ "${missing[@]}" rayvn-tmp status < /dev/null 2>&1; }"
        assertContains 'RAM disks, each made when it is needed' "${ stripAnsi "${output}"; }"
        [[ ${output} != *'disk-backed'* ]] || fail "it must not say that secrets are on disk: ${output}"
    else
        assertEqual 'large' "${output}" "there is nothing to install here"
    fi
}

# The tmpfs must be mounted once: installing must wait for the service that mounts it, and uninstalling must unmount one
# that an earlier version mounted twice. Uses stand-ins for sudo and mount, which only note what is mounted.

testRayvnTmpMountsOnce() {
    (( onMacOS )) || return 0
    local dir; dir="${ makeTempDir; }"
    local mounts="${dir}/mounts" tmp="${dir}/tmp"
    mkdir "${dir}/bin" "${tmp}" || fail
    : > "${mounts}"
    # lint-skip-start (scripts for other programs to run)
    printf '#!/bin/bash\ncat "%s"\n' "${mounts}" > "${dir}/bin/mount"
    cat > "${dir}/bin/sudo" << EOF
#!/bin/bash
echo "\$*" >> "${dir}/log"
add() { echo "tmpfs on ${tmp} (tmpfs, local)" >> "${mounts}"; }
case "\$*" in
    "launchctl load "*) ( sleep 1; add ) > /dev/null 2>&1 & ;; # the service mounts it a moment later
    */mount_tmpfs*) add ;;
    "umount "*) /usr/bin/sed -i '' '\$d' "${mounts}" ;;
    "cp "*) cp "\$2" "\$3" ;;
    "rm "*) rm "\$2" ;;
esac
EOF
    # lint-skip-end
    chmod +x "${dir}/bin/mount" "${dir}/bin/sudo" || fail
    assertEqual "${dir}/bin/sudo ${dir}/bin/mount" \
        "${ env PATH="${dir}/bin:${PATH}" bash -c 'type -P sudo mount' | tr '\n' ' ' | gsed 's/ $//'; }" \
        "the real ones must never be run"
    local -a run=(env PATH="${dir}/bin:${PATH}" RAYVN_TMP_PATH="${tmp}" rayvnTest_TmpPlist="${dir}/service.plist" rayvn-tmp)
    local output; output="${ "${run[@]}" install 2>&1; }" || fail "install must work: ${output}"
    sleep 1.5
    assertEqual 1 "${ grep -c tmpfs "${mounts}"; }" "install must mount it once"
    assertContains '/sbin/mount |' "${ cat "${dir}/service.plist"; }" "the service must not mount it if it is"
    /usr/bin/plutil -lint -s "${dir}/service.plist" || fail "the service's file must be valid"

    echo "tmpfs on ${tmp} (tmpfs, local)" >> "${mounts}"
    output="${ "${run[@]}" uninstall 2>&1; }" || fail "uninstall must work: ${output}"
    assertEqual '' "${ cat "${mounts}"; }" "uninstall must unmount both"
    assertFileDoesNotExist "${dir}/service.plist"
}

# When there is too little RAM-backed storage, the reason says how much is needed and free, and otherwise there is none

testSecureTempShortage() {
    local output; output="${ env rayvnTest_ModifiableFunctions=1 bash -c '
        source rayvn.up
        eval "${ declare -f secureTempShortage | gsed s/_secureTempBase/testBase/g; }" # which is readonly
        testBase=/dev/shm
        _availableMb() { echo 64; }
        secureTempShortage 65
        echo "[${ secureTempShortage; }] [${ rayvnTest_NoRamTemp=1 secureTempShortage 65; }] [${ testBase= secureTempShortage 65; }]"
    ' 2>&1; }"
    assertEqual $'it needs 65 MB, but only 64 MB is free in /dev/shm\n[] [] []' "${output}"
}

testShowLiteral() {
    local result
    result=${ show bright-blue literal "error" "writes to stderr"; }
    assertEqualStripped "error writes to stderr" "${result}" "a format name after literal is text"
    assertEqual "${ show bright-blue "word"; }" "${ show bright-blue literal "word"; }" "formats before literal apply to it"
    result=${ show "Item:" literal "${ echo bold; }" "done"; }
    assertEqualStripped "Item: bold done" "${result}" "literal on a variable holding a format name"
    result=${ show literal literal; }
    assertEqualStripped "literal" "${result}" "literal escapes itself"
    result=${ show literal "-n"; }
    assertEqualStripped "-n" "${result}" "literal makes a leading '-' text, not an option"
    result=${ show "" "-e" "x"; }
    assertEqualStripped "-e x" "${result}" "output starting with '-' is not taken as an echo option"
    result=${ show -n literal "-1"; echo "|"; }
    assertEqualStripped "-1|" "${result}" "show -n still applies when the output starts with '-'"
    result=${ show "a" literal "" "b"; }
    assertEqualStripped "a b" "${result}" "literal on an empty arg prints nothing"
    result=${ show "the" literal; }
    assertEqualStripped "the literal" "${result}" "a trailing literal is text"
    result=${ showHeader "path" 2>&1; }
    assertContains "path" "${ stripAnsi "${result}"; }" "header text is literal"
}

testTildePath() {
    assertEqual '~' "${ tildePath "${HOME}"; }"
    assertEqual '~/a/b' "${ tildePath "${HOME}/a/b"; }"
    assertEqual "${HOME}2/x" "${ tildePath "${HOME}2/x"; }" "a sibling of home is not under it"
    assertEqual '/etc/hosts' "${ tildePath /etc/hosts; }"
    assertEqual 'lib/a.sh' "${ tildePath lib/a.sh; }"
    local dir; dir="${ makeTempDir; }"
    dir="${ realpath "${dir}"; }"
    mkdir "${dir}/real" && ln -s real "${dir}/link" || fail
    local HOME="${dir}/link"
    assertEqual '~/a' "${ tildePath "${dir}/link/a"; }"
    assertEqual '~/a' "${ tildePath "${dir}/real/a"; }" "home's path has a symlink, resolved in the path shown"
    assertEqual '~' "${ tildePath "${dir}/real"; }"
    assertEqual "${dir}/real2/a" "${ tildePath "${dir}/real2/a"; }"
    HOME='/Users/a*b'
    assertEqual '/Users/axyzb/c' "${ tildePath '/Users/axyzb/c'; }" "a pattern character in home is literal"
    assertEqual '~/c' "${ tildePath '/Users/a*b/c'; }"
}

testShowThemeColors() {
    require 'rayvn/theme'
    echo ""
    echo "Testing show() Theme Colors"
    echo "============================"

    local result

    local themeColor
    for themeColor in "${_themeColors[@]}"; do
        result=${ show ${themeColor} "themed text"; }
        assertEqualStripped "themed text" "${result}" "Theme color: ${themeColor}"
    done

    result=${ show bold success "bold success"; }
    assertEqualStripped "bold success" "${result}" "Theme + style: bold success"

    result=${ show italic error "italic error"; }
    assertEqualStripped "italic error" "${result}" "Theme + style: italic error"
}

testShow256Colors() {
    echo ""
    echo "Testing show() 256 Colors"
    echo "========================="

    local result

    result=${ show IDX 196 "red via 256"; }
    assertEqualStripped "red via 256" "${result}" "256 color: 196 (red)"

    result=${ show IDX 46 "green via 256"; }
    assertEqualStripped "green via 256" "${result}" "256 color: 46 (green)"

    result=${ show IDX 0 "color 0"; }
    assertEqualStripped "color 0" "${result}" "256 color: 0"

    result=${ show IDX 255 "color 255"; }
    assertEqualStripped "color 255" "${result}" "256 color: 255"

    result=${ show bold IDX 196 "bold red 256"; }
    assertEqualStripped "bold red 256" "${result}" "256 color with style"

    result=${ show "Start" IDX 196 "'red'" IDX 46 "'green'" "end"; }
    assertEqualStripped "Start 'red' 'green' end" "${result}" "256 colors interleaved"

    result=${ show IDX 256 "text"; }
    assertEqualStripped "IDX 256 text" "${result}" "Invalid 256 color (256)"

    result=${ show IDX 999 "text"; }
    assertEqualStripped "IDX 999 text" "${result}" "Invalid 256 color (999)"

    result=${ show "The answer is" 42 "!"; }
    assertEqualStripped "The answer is 42 !" "${result}" "Numeric value as text"

    result=${ show bold 100 "not a color"; }
    assertEqualStripped "100 not a color" "${result}" "Numeric with style as text"
}

testShowRGBColors() {
    echo ""
    echo "Testing show() RGB Colors"
    echo "========================="

    local result

    result=${ show RGB 52:208:88 "rgb green"; }
    assertEqualStripped "rgb green" "${result}" "RGB color: green"

    result=${ show RGB 215:58:73 "rgb red"; }
    assertEqualStripped "rgb red" "${result}" "RGB color: red"

    result=${ show bold RGB 52:208:88 "bold rgb"; }
    assertEqualStripped "bold rgb" "${result}" "RGB with style"
}

testShowOptions() {
    echo ""
    echo "Testing show() Options"
    echo "======================"

    local result

    result=${ show -n "no newline"; }
    assertEqualStripped "no newline" "${result}" "Option -n"

    result=${ show -n blue "colored no newline"; }
    assertEqualStripped "colored no newline" "${result}" "Option -n with color"

    result=${ show -n -e "options"; }
    assertEqualStripped "options" "${result}" "Multiple options"

    result=${ show -n bold red "formatted no newline"; }
    assertEqualStripped "formatted no newline" "${result}" "Options with formats"
}

testShowEdgeCases() {
    echo ""
    echo "Testing show() Edge Cases"
    echo "========================="

    local result

    result=${ show; }
    assertEqualStripped "" "${result}" "No arguments"

    result=${ show ""; }
    assertEqualStripped "" "${result}" "Empty string"

    result=${ show bold red; }
    assertEqualStripped "" "${result}" "Format only, no text"

    local longText="This is a very long text string that contains many words and should be handled correctly"
    result=${ show green "${longText}"; }
    assertEqualStripped "${longText}" "${result}" "Very long text"

    result=${ show red "text with \$special @chars!"; }
    assertEqualStripped "text with \$special @chars!" "${result}" "Special characters"

    result=${ show red "valid" notaformat "text"; }
    assertEqualStripped "valid notaformat text" "${result}" "Invalid format as text"

    result=${ show bold italic underline dim reverse "all styles"; }
    assertEqualStripped "all styles" "${result}" "Many consecutive formats"

    result=${ show red "A" blue "B" green "C" yellow "D"; }
    assertEqualStripped "A B C D" "${result}" "Alternating formats/text"

    result=${ show "The word red" red "is now red"; }
    assertEqualStripped "The word red is now red" "${result}" "Format name in text"
}

testShowDocumentedPatterns() {
    echo ""
    echo "Testing show() Documented Patterns"
    echo "==================================="

    local result

    result=${ show blue "This is blue text"; }
    assertEqualStripped "This is blue text" "${result}" "Doc example: blue text"

    result=${ show bold red "Bold red text"; }
    assertEqualStripped "Bold red text" "${result}" "Doc example: bold red"

    result=${ show success "Operation completed"; }
    assertEqualStripped "Operation completed" "${result}" "Doc example: success"

    result=${ show italic underline green "Italic underline green text"; }
    assertEqualStripped "Italic underline green text" "${result}" "Doc example: multi-style green"

    result=${ show "Plain text" italic bold blue "italic bold blue text" red "italic bold red" blue "blue text"; }
    assertEqualStripped "Plain text italic bold blue text italic bold red blue text" "${result}" "Doc example: style continuation"

    result=${ show cyan "colored text" dim "dim text (no color)"; }
    assertEqualStripped "colored text dim text (no color)" "${result}" "Doc pattern: cyan to dim"

    result=${ show bold green "Note" "Regular text continues here"; }
    assertEqualStripped "Note Regular text continues here" "${result}" "Doc pattern: reset after combo"

    result=${ show bold blue "heading" "text" italic "emphasis"; }
    assertEqualStripped "heading text emphasis" "${result}" "Doc pattern: transitions"
}

testShowEscapeCodesBasicStyles() {
    echo ""
    echo "Testing show() Basic Style Escape Codes"
    echo "========================================"

    local result expected

    result=${ show bold "text"; }
    expected=$'\e[1m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bold escape code"

    result=${ show dim "text"; }
    expected=$'\e[2m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Dim escape code"

    result=${ show italic "text"; }
    expected=$'\e[3m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Italic escape code"

    result=${ show underline "text"; }
    expected=$'\e[4m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Underline escape code"

    result=${ show blink "text"; }
    expected=$'\e[5m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Blink escape code"

    result=${ show reverse "text"; }
    expected=$'\e[7m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Reverse escape code"
}

testShowEscapeCodesBasicColors() {
    echo ""
    echo "Testing show() Basic Color Escape Codes"
    echo "========================================"

    local result expected

    result=${ show black "text"; }
    expected=$'\e[30m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Black escape code"

    result=${ show red "text"; }
    expected=$'\e[31m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Red escape code"

    result=${ show green "text"; }
    expected=$'\e[32m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Green escape code"

    result=${ show yellow "text"; }
    expected=$'\e[33m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Yellow escape code"

    result=${ show blue "text"; }
    expected=$'\e[34m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Blue escape code"

    result=${ show magenta "text"; }
    expected=$'\e[35m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Magenta escape code"

    result=${ show cyan "text"; }
    expected=$'\e[36m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Cyan escape code"

    result=${ show white "text"; }
    expected=$'\e[37m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "White escape code"
}

testShowEscapeCodesBrightColors() {
    echo ""
    echo "Testing show() Bright Color Escape Codes"
    echo "========================================="

    local result expected

    result=${ show bright-black "text"; }
    expected=$'\e[90m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-black escape code"

    result=${ show bright-red "text"; }
    expected=$'\e[91m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-red escape code"

    result=${ show bright-green "text"; }
    expected=$'\e[92m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-green escape code"

    result=${ show bright-yellow "text"; }
    expected=$'\e[93m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-yellow escape code"

    result=${ show bright-blue "text"; }
    expected=$'\e[94m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-blue escape code"

    result=${ show bright-magenta "text"; }
    expected=$'\e[95m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-magenta escape code"

    result=${ show bright-cyan "text"; }
    expected=$'\e[96m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-cyan escape code"

    result=${ show bright-white "text"; }
    expected=$'\e[97m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bright-white escape code"
}

testShowEscapeCodes256Colors() {
    echo ""
    echo "Testing show() 256 Color Escape Codes"
    echo "======================================"

    local result expected

    result=${ show IDX 0 "text"; }
    expected=$'\033[38;5;0m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "256 color: 0"

    result=${ show IDX 196 "text"; }
    expected=$'\033[38;5;196m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "256 color: 196"

    result=${ show IDX 46 "text"; }
    expected=$'\033[38;5;46m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "256 color: 46"

    result=${ show IDX 255 "text"; }
    expected=$'\033[38;5;255m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "256 color: 255"

    result=${ show IDX 256 "text"; }
    expected="IDX 256 text"
    assertEqualEscapeCodes "${expected}" "${result}" "Invalid 256 color (256) treated as text"

    result=${ show IDX 999 "text"; }
    expected="IDX 999 text"
    assertEqualEscapeCodes "${expected}" "${result}" "Invalid 256 color (999) treated as text"

    result=${ show 42 "text"; }
    expected="42 text"
    assertEqualEscapeCodes "${expected}" "${result}" "Numeric value without IDX treated as text"
}

testShowEscapeCodesRGBColors() {
    echo ""
    echo "Testing show() RGB Color Escape Codes"
    echo "======================================"

    local result expected

    result=${ show RGB 52:208:88 "text"; }
    expected=$'\e[38;2;52;208;88m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "RGB color: green (52:208:88)"

    result=${ show RGB 215:58:73 "text"; }
    expected=$'\e[38;2;215;58;73m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "RGB color: red (215:58:73)"

    result=${ show RGB 0:0:0 "text"; }
    expected=$'\e[38;2;0;0;0m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "RGB color: black (0:0:0)"

    result=${ show RGB 255:255:255 "text"; }
    expected=$'\e[38;2;255;255;255m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "RGB color: white (255:255:255)"
}

testShowEscapeCodesStyleCombinations() {
    echo ""
    echo "Testing show() Style Combination Escape Codes"
    echo "=============================================="

    local result expected

    result=${ show bold italic "text"; }
    expected=$'\e[1m\e[3m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bold + Italic"

    result=${ show bold red "text"; }
    expected=$'\e[1m\e[31m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bold + Red"

    result=${ show italic underline green "text"; }
    expected=$'\e[3m\e[4m\e[32m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Italic + Underline + Green"

    result=${ show bold italic underline "text"; }
    expected=$'\e[1m\e[3m\e[4m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bold + Italic + Underline"

    result=${ show bold IDX 196 "text"; }
    expected=$'\e[1m\033[38;5;196m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Bold + 256 color (196)"

    result=${ show italic RGB 52:208:88 "text"; }
    expected=$'\e[3m\e[38;2;52;208;88m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Italic + RGB color"

    result=${ show bold italic underline dim reverse "text"; }
    expected=$'\e[1m\e[3m\e[4m\e[2m\e[7m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "All styles: bold+italic+underline+dim+reverse"
}

testShowEscapeCodesComplexPatterns() {
    echo ""
    echo "Testing show() Per-Text Reset Escape Codes"
    echo "==========================================="

    local result expected

    result=${ show italic "text1" blue "text2"; }
    expected=$'\e[3m'"text1"$'\e[0m'' '$'\e[34m'"text2"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Style per-text reset with color change"

    result=${ show bold blue "text1" red "text2"; }
    expected=$'\e[1m\e[34m'"text1"$'\e[0m'' '$'\e[31m'"text2"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Color replacement, style resets"

    result=${ show "text1" bold "text2" italic "text3"; }
    expected="text1"' '$'\e[1m'"text2"$'\e[0m'' '$'\e[3m'"text3"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Styles reset per text arg"

    result=${ show bold green "text1" dim "text2"; }
    expected=$'\e[1m\e[32m'"text1"$'\e[0m'' '$'\e[2m'"text2"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Style after reset"

    result=${ show cyan "colored text" dim "dim text"; }
    expected=$'\e[36m'"colored text"$'\e[0m'' '$'\e[2m'"dim text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Cyan to dim auto-reset"

    result=${ show red "A" blue "B" green "C"; }
    expected=$'\e[31m'"A"$'\e[0m'' '$'\e[34m'"B"$'\e[0m'' '$'\e[32m'"C"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Multiple color changes"

    result=${ show bold red "text"; }
    expected=$'\e[1m\e[31m'"text"$'\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Single text arg resets after itself"

    result=${ show; }
    expected=''
    assertEqualEscapeCodes "${expected}" "${result}" "No arguments produces empty output"

    result=${ show bold red; }
    expected=$'\e[1m\e[31m\e[0m'
    assertEqualEscapeCodes "${expected}" "${result}" "Format only (no text) produces format and reset"
}

# Helper: assertTrue/assertFalse cannot use [[ ]] directly (it's a keyword).
# Use these wrappers for pattern and glob matching.
_matchesPattern() { [[ "$1" =~ $2 ]]; }
_matchesGlob() { [[ "$1" == $2 ]]; }

# ============================================================================
# File system assertions
# ============================================================================

testAssertFileSystemAssertions() {
    local tmpFile; tmpFile=${ makeTempFile test-XXXXXX; }
    local tmpDir; tmpDir=${ makeTempDir test-XXXXXX; }

    assertTrue "assertFile accepts a regular file" assertFile "${tmpFile}"
    assertFalse "assertFile rejects a directory" eval "( assertFile '${tmpDir}' ) 2>/dev/null"
    assertFalse "assertFile rejects missing path" eval "( assertFile '/no/such/path-xyz' ) 2>/dev/null"

    assertTrue "assertDirectory accepts a directory" assertDirectory "${tmpDir}"
    assertFalse "assertDirectory rejects a regular file" eval "( assertDirectory '${tmpFile}' ) 2>/dev/null"
    assertFalse "assertDirectory rejects missing path" eval "( assertDirectory '/no/such/dir-xyz' ) 2>/dev/null"

    assertTrue "assertFileExists accepts a file" assertFileExists "${tmpFile}"
    assertTrue "assertFileExists accepts a directory" assertFileExists "${tmpDir}"
    assertFalse "assertFileExists rejects missing path" eval "( assertFileExists '/no/such/path-xyz' ) 2>/dev/null"

    assertTrue "assertFileDoesNotExist passes for missing path" assertFileDoesNotExist "/no/such/path-xyz"
    assertFalse "assertFileDoesNotExist fails for existing file" eval "( assertFileDoesNotExist '${tmpFile}' ) 2>/dev/null"
    assertFalse "assertFileDoesNotExist fails for existing dir" eval "( assertFileDoesNotExist '${tmpDir}' ) 2>/dev/null"

    rm -f "${tmpFile}"
    rmdir "${tmpDir}"
}

testAssertGitRepo() {
    local tmpRepo; tmpRepo=${ makeTempDir test-git-XXXXXX; }
    git init "${tmpRepo}" > /dev/null 2>&1
    assertTrue "assertGitRepo succeeds in a git repo" assertGitRepo "${tmpRepo}"
    assertFalse "assertGitRepo fails outside a git repo" eval "( assertGitRepo '/tmp' ) 2>/dev/null"
    rm -rf "${tmpRepo}"
}

testAssertPathWithinDirectory() {
    local tmpDir; tmpDir=${ makeTempDir test-XXXXXX; }
    local tmpFile="${tmpDir}/file.txt"
    touch "${tmpFile}"

    assertTrue "assertPathWithinDirectory accepts path within dir" \
        assertPathWithinDirectory "${tmpFile}" "${tmpDir}"
    assertFalse "assertPathWithinDirectory rejects path outside dir" \
        eval "( assertPathWithinDirectory '/tmp' '${tmpDir}' ) 2>/dev/null"

    rm -f "${tmpFile}"
    rmdir "${tmpDir}"
}

# ============================================================================
# Argument parsing and map operations
# ============================================================================

testBooleanAsInteger() {
    local result
    booleanAsInteger 'true' result;  assertEqual 1 "${result}" "true → 1"
    booleanAsInteger 'True' result;  assertEqual 1 "${result}" "True → 1"
    booleanAsInteger 'TRUE' result;  assertEqual 1 "${result}" "TRUE → 1"
    booleanAsInteger '1' result;     assertEqual 1 "${result}" "1 → 1"
    booleanAsInteger 'false' result; assertEqual 0 "${result}" "false → 0"
    booleanAsInteger 'False' result; assertEqual 0 "${result}" "False → 0"
    booleanAsInteger 'FALSE' result; assertEqual 0 "${result}" "FALSE → 0"
    booleanAsInteger '0' result;     assertEqual 0 "${result}" "0 → 0"

    assertFalse "rejects 'yes'"     eval "( booleanAsInteger 'yes' _unused ) 2>/dev/null"
    assertFalse "rejects 'enabled'" eval "( booleanAsInteger 'enabled' _unused ) 2>/dev/null"
    assertFalse "rejects empty"     eval "( booleanAsInteger '' _unused ) 2>/dev/null"
    assertFalse "rejects '1x'"      eval "( booleanAsInteger '1x' _unused ) 2>/dev/null"
}

testParseOptionalArg() {
    local result

    assertTrue "parseOptionalArg returns 0 on match" parseOptionalArg '--flag' '--flag' result '' '--flag'
    assertEqual '--flag' "${result}" "parseOptionalArg sets match value on match"

    assertFalse "parseOptionalArg returns 1 on non-match" parseOptionalArg '--flag' '--other' result '' '--flag'
    assertEqual '' "${result}" "parseOptionalArg sets no-match value on non-match"

    parseOptionalArg '--flag' '--flag' result 'default' 'custom'
    assertEqual 'custom' "${result}" "parseOptionalArg uses custom match value"

    parseOptionalArg '--flag' '--other' result 'default' 'custom'
    assertEqual 'default' "${result}" "parseOptionalArg uses no-match value on non-match"

    # EXAMPLE 1: local flag; parseOptionalArg '-n' "$1" flag 0 1 && shift

    local flag arg
    arg=''; parseOptionalArg '-n' "${arg}" flag 0 1; result=$?
    assertEqual "${flag}" 0 "flag is not 0"
    assertEqual "${result}" 1 "result is not 1, would shift!"

    arg='-n'; parseOptionalArg '-n' "${arg}" flag 0 1; result=$?
    assertEqual "${flag}" 1 "flag is not 1"
    assertEqual "${result}" 0 "result is not 0; would NOT shift!"

    # EXAMPLE 2: local bool; parseOptionalArg '-n' "$1" bool false true && shift

    local bool
    arg=''; parseOptionalArg '-n' "${arg}" bool false true; result=$?
    assertEqual "${bool}" false "bool is not false"
    assertEqual "${result}" 1 "result is not 1, would shift!"

    arg='-n'; parseOptionalArg '-n' "${arg}" bool false true; result=$?
    assertEqual "${bool}" true "bool is not true"
    assertEqual "${result}" 0 "result is not 0; would NOT shift!"
}

testCopyMap() {
    local -A src=([key1]="val1" [key2]="val2")
    local -A dest=()

    copyMap src dest

    assertEqual "val1" "${dest[key1]}" "copyMap copies key1"
    assertEqual "val2" "${dest[key2]}" "copyMap copies key2"
    assertEqual "${#src[@]}" "${#dest[@]}" "copyMap produces same-size map"
}

# ============================================================================
# File I/O operations
# ============================================================================

testEnsureDirMakeDir() {
    local baseDir; baseDir=${ makeTempDir test-XXXXXX; }

    local newDir; newDir=${ makeDir "${baseDir}/sub"; }
    assertTrue "makeDir creates directory" test -d "${newDir}"
    assertEqual "${baseDir}/sub" "${newDir}" "makeDir returns created path"

    local subDir; subDir=${ makeDir "${baseDir}" "nested"; }
    assertTrue "makeDir with subDir creates nested dir" test -d "${subDir}"
    assertEqual "${baseDir}/nested" "${subDir}" "makeDir with subDir returns correct path"

    ensureDir "${baseDir}/ensure-test"
    assertTrue "ensureDir creates missing directory" test -d "${baseDir}/ensure-test"
    assertTrue "ensureDir is idempotent" ensureDir "${baseDir}/ensure-test"

    rm -rf "${baseDir}"
}

testMakeTempFifo() {
    local fifo; fifo=${ makeTempFifo test-XXXXXX; }
    assertTrue "makeTempFifo creates a named pipe" test -p "${fifo}"
    rm -f "${fifo}"
}

testReadFile() {
    local tmpFile; tmpFile=${ makeTempFile test-XXXXXX; }
    printf 'line one\nline two' > "${tmpFile}"

    local content
    readFile "${tmpFile}" content
    assertEqual "line one
line two" "${content}" "readFile reads file contents"

    printf 'trailing\n' > "${tmpFile}"
    readFile "${tmpFile}" content
    assertEqual "trailing" "${content}" "readFile strips trailing newline by default"

    readFile -p "${tmpFile}" content
    assertEqual "trailing"$'\n' "${content}" "readFile -p preserves trailing newline"

    rm -f "${tmpFile}"
}

testBinaryPath() {
    local path; path=${ binaryPath bash; }
    assertTrue "binaryPath finds bash" test -x "${path}"
    assertContains "bash" "${path}" "binaryPath returns path containing binary name"

    assertFalse "binaryPath fails for nonexistent binary" \
        eval "( binaryPath no-such-binary-xyz ) 2>/dev/null"
}

# ============================================================================
# Random and time utilities
# ============================================================================

testRandomHex() {
    local hex
    randomHexChar hex
    assertTrue "randomHexChar produces a single hex char" _matchesPattern "${hex}" '^[0-9a-f]$'

    randomHexString 8 hex
    assertEqual 8 "${#hex}" "randomHexString produces correct length"
    assertTrue "randomHexString produces only hex chars" _matchesPattern "${hex}" '^[0-9a-f]+$'

    local template="XXXXXXXX"
    replaceRandomHex X template
    assertEqual 8 "${#template}" "replaceRandomHex preserves length"
    assertTrue "replaceRandomHex produces hex chars" _matchesPattern "${template}" '^[0-9a-f]+$'
    assertFalse "replaceRandomHex replaces all placeholders" _matchesGlob "${template}" '*X*'
}

testTimeUtilities() {
    local epoch; epoch=${ epochSeconds; }
    assertTrue "epochSeconds returns a decimal number" _matchesPattern "${epoch}" '^[0-9]+\.[0-9]+'

    local stamp; stamp=${ timeStamp; }
    assertTrue "timeStamp matches YYYY-MM-DD_ format" _matchesPattern "${stamp}" '^[0-9]{4}-[0-9]{2}-[0-9]{2}_'
    assertTrue "timeStamp defaults to UTC" _matchesPattern "${stamp}" '_UTC$'
    assertTrue "timeStamp local must use the system time zone" _matchesPattern "${ timeStamp local; }" "_${ date '+%Z'; }\$"
    assertTrue "timeStamp accepts a zone name" _matchesPattern "${ timeStamp America/New_York; }" '_E[SD]T$'
    local output; output=${ ( timeStamp PDT ) 2>&1; }
    assertContains "unknown time zone: 'PDT'" "${output}" "an abbreviation must be rejected rather than silently using UTC"

    local start; start=${ epochSeconds; }
    local elapsed; elapsed=${ elapsedEpochSeconds "${start}"; }
    assertTrue "elapsedEpochSeconds returns a decimal number" _matchesPattern "${elapsed}" '^[0-9]+\.[0-9]+'
}

# ============================================================================
# Umask and process utilities
# ============================================================================

testWithUmask() {
    local tmpDir; tmpDir=${ makeTempDir test-XXXXXX; }

    local privFile="${tmpDir}/private"
    withUmask 0077 touch "${privFile}"
    local perms; perms=${ ls -la "${privFile}" | awk '{print substr($1,2,9)}'; }
    assertEqual "rw-------" "${perms}" "withUmask 0077 creates file with 0600 permissions"

    local pubFile="${tmpDir}/public"
    withDefaultUmask touch "${pubFile}"
    perms=${ ls -la "${pubFile}" | awk '{print substr($1,2,9)}'; }
    assertEqual "rw-r--r--" "${perms}" "withDefaultUmask creates file with 0644 permissions"

    rm -rf "${tmpDir}"
}

testExecuteClean() {
    local result; result=${ executeClean bash -c 'echo "${rayvnIsUp:-UNSET}"'; }
    assertEqual "UNSET" "${result}" "executeClean unsets rayvnIsUp"

    local output; output=${ executeClean echo "hello"; }
    assertEqual "hello" "${output}" "executeClean passes through command output"
}

testEraseVars() {
    # Scalar variable
    declare -g _testEraseScalar="secret-value"
    assertTrue "scalar exists before eraseVars" varDefined _testEraseScalar
    eraseVars _testEraseScalar
    assertFalse "eraseVars unsets scalar" varDefined _testEraseScalar

    # Indexed array
    declare -g -a _testEraseArr=("secret1" "secret2" "secret3")
    assertEqual 3 "${#_testEraseArr[@]}" "indexed array has 3 elements before erase"
    eraseVars _testEraseArr
    assertFalse "eraseVars unsets indexed array" varDefined _testEraseArr

    # Associative array (map)
    declare -g -A _testEraseMap=([key1]="secret1" [key2]="secret2")
    assertEqual 2 "${#_testEraseMap[@]}" "map has 2 entries before erase"
    eraseVars _testEraseMap
    assertFalse "eraseVars unsets associative array" varDefined _testEraseMap

    # Multiple variables erased in one call (mixed types)
    declare -g _testEraseA="value-a"
    declare -g -a _testEraseMixed=("elem1" "elem2")
    eraseVars _testEraseA _testEraseMixed
    assertFalse "eraseVars unsets first of multiple" varDefined _testEraseA
    assertFalse "eraseVars unsets second of multiple" varDefined _testEraseMixed

    # Silently ignores unset variable
    assertTrue "eraseVars silently ignores unset var" eraseVars _testEraseNeverDefined
}

testErrorStream() {
    local tmpIn; tmpIn=${ makeTempFile test-XXXXXX; }
    printf 'err1\nerr2\n' > "${tmpIn}"
    assertTrue "errorStream processes stdin and exits 0" errorStream < "${tmpIn}" > /dev/null
    rm -f "${tmpIn}"
}

# ============================================================================
# Numeric output
# ============================================================================

testReadFileUnreadable() {
    local file content='before'; file="${ makeTempFile; }"
    chmod 000 "${file}"
    [[ ! -r ${file} ]] || return 0 # as root
    ( readFile "${file}" content ) 2> /dev/null && fail "readFile must fail if the file cannot be read"
    return 0
}

# en_US.UTF-8 is not on every system, e.g. in a container, so this uses the locale that rayvn found

testSetLocale() {
    local functions; functions="${ declare -f _setLocale; }"
    _localeAfter() {
        env -u LANG LC_ALL="$1" bash -c "${functions}"$'\n_setLocale "${@:2}"; echo "$? ${LC_ALL-unset}"' _ "$@" 2>&1
    }
    assertEqual "0 ${LC_ALL}" "${ _localeAfter C "${LC_ALL}" yy_YY.UTF-8; }"
    assertEqual "0 ${LC_ALL}" "${ _localeAfter C xx_XX.UTF-8 '' C "${LC_ALL}"; }" "the first that works"
    assertEqual '1 C' "${ _localeAfter C xx_XX.UTF-8 yy_YY.utf8; }" "none works"
    assertEqual '1 unset' "${ _localeAfter '' xx_XX.UTF-8; }"
    unset -f _localeAfter
}

testPadNumber() {
    local result; result=${ padNumber 5 3; }
    assertEqual "  5" "${result}" "padNumber right-pads to width"

    result=${ padNumber 42 5; }
    assertEqual "   42" "${result}" "padNumber pads multi-digit number"

    assertEqual "7" "${ padNumber 7; }" "padNumber's width is 1 by default"
}

# ============================================================================
# test.sh: file assertions
# ============================================================================

testAssertInFile() {
    local tmpFile; tmpFile=${ makeTempFile test-XXXXXX; }
    echo "hello world" > "${tmpFile}"

    assertTrue "assertInFile finds present pattern" assertInFile "hello" "${tmpFile}"
    assertFalse "assertInFile fails for absent pattern" \
        eval "( assertInFile 'xyz-not-present' '${tmpFile}' ) 2>/dev/null"

    assertTrue "assertNotInFile passes for absent pattern" assertNotInFile "xyz-not-present" "${tmpFile}"
    assertFalse "assertNotInFile fails for present pattern" \
        eval "( assertNotInFile 'hello' '${tmpFile}' ) 2>/dev/null"

    rm -f "${tmpFile}"
}

# ============================================================================
# test.sh: path assertions
# ============================================================================

testAssertInPath() {
    assertTrue "assertInPath finds bash" assertInPath bash
    assertFalse "assertInPath fails for nonexistent binary" \
        eval "( assertInPath 'no-such-binary-xyz' ) 2>/dev/null"

    assertTrue "assertNotInPath passes for nonexistent binary" assertNotInPath "no-such-binary-xyz"
    assertFalse "assertNotInPath fails for binary in PATH" \
        eval "( assertNotInPath bash ) 2>/dev/null"
}

# ============================================================================
# test.sh: function and variable existence
# ============================================================================

testAssertFunctionExists() {
    assertTrue "assertFunctionIsDefined finds existing function" assertFunctionIsDefined show
    assertFalse "assertFunctionIsDefined fails for undefined" \
        eval "( assertFunctionIsDefined _no_such_fn_xyz ) 2>/dev/null"

    assertTrue "assertFunctionIsNotDefined passes for undefined" assertFunctionIsNotDefined _no_such_fn_xyz
    assertFalse "assertFunctionIsNotDefined fails for defined function" \
        eval "( assertFunctionIsNotDefined show ) 2>/dev/null"
}

testAssertVarExists() {
    local myVar="value"
    assertTrue "assertVarIsDefined finds defined var" assertVarIsDefined myVar
    assertFalse "assertVarIsDefined fails for undefined var" \
        eval "( assertVarIsDefined _no_such_var_xyz ) 2>/dev/null"

    assertTrue "assertVarIsNotDefined passes for undefined var" assertVarIsNotDefined _no_such_var_xyz
    assertFalse "assertVarIsNotDefined fails for defined var" \
        eval "( assertVarIsNotDefined myVar ) 2>/dev/null"
}

# ============================================================================
# test.sh: variable type and value assertions
# ============================================================================

testAssertVarType() {
    local -a myArr=()
    local -A myHash=()

    assertTrue "assertVarType detects array" assertVarType myArr a
    assertTrue "assertVarType detects hash" assertVarType myHash A
    assertFalse "assertVarType fails for undefined var" \
        eval "( assertVarType _no_such_var_xyz r ) 2>/dev/null"

    declare -g -a _testVarTypeArr=()
    assertFalse "assertVarType fails for wrong type" \
        eval "( assertVarType _testVarTypeArr A ) 2>/dev/null"
    unset _testVarTypeArr
}

testAssertVarEqualsContains() {
    local myVar="hello world"

    assertTrue "assertVarEquals passes for matching value" assertVarEquals myVar "hello world"
    assertFalse "assertVarEquals fails for non-matching value" \
        eval "( assertVarEquals myVar 'other' ) 2>/dev/null"

    assertTrue "assertVarContains passes for substring" assertVarContains myVar "hello"
    assertTrue "assertVarContains passes for full match" assertVarContains myVar "hello world"
    assertFalse "assertVarContains fails for non-substring" \
        eval "( assertVarContains myVar 'xyz' ) 2>/dev/null"
}

testAssertArrayEquals() {
    local myArr=("a" "b" "c")

    assertTrue "assertArrayEquals passes for matching array" assertArrayEquals myArr "a" "b" "c"
    assertFalse "assertArrayEquals fails for different values" \
        eval "( assertArrayEquals myArr 'a' 'x' 'c' ) 2>/dev/null"
    assertFalse "assertArrayEquals fails for different length" \
        eval "( assertArrayEquals myArr 'a' 'b' ) 2>/dev/null"
}

# ============================================================================
# test.sh: hash table assertions
# ============================================================================

testAssertHash() {
    local -A myHash=([key1]="val1" [key2]="val2")

    assertTrue "assertHashTableIsDefined finds hash" assertHashTableIsDefined myHash
    assertTrue "assertHashTableIsNotDefined passes for undefined" \
        assertHashTableIsNotDefined _no_such_hash_xyz

    assertTrue "assertHashKeyIsDefined finds existing key" assertHashKeyIsDefined myHash key1
    assertFalse "assertHashKeyIsDefined fails for missing key" \
        eval "( assertHashKeyIsDefined myHash missingKey ) 2>/dev/null"

    assertTrue "assertHashKeyIsNotDefined passes for missing key" \
        assertHashKeyIsNotDefined myHash missingKey
    assertFalse "assertHashKeyIsNotDefined fails for existing key" \
        eval "( assertHashKeyIsNotDefined myHash key1 ) 2>/dev/null"

    assertTrue "assertHashValue passes for correct value" assertHashValue myHash key1 "val1"
    assertFalse "assertHashValue fails for wrong value" \
        eval "( assertHashValue myHash key1 'wrong' ) 2>/dev/null"
}

# ============================================================================
# test.sh: case-insensitive equality
# ============================================================================

testAssertEqualIgnoreCase() {
    assertTrue "assertEqualIgnoreCase passes for same case" assertEqualIgnoreCase "hello" "hello"
    assertTrue "assertEqualIgnoreCase passes for all-caps" assertEqualIgnoreCase "hello" "HELLO"
    assertTrue "assertEqualIgnoreCase passes for mixed case" assertEqualIgnoreCase "Hello" "hELLO"
    assertFalse "assertEqualIgnoreCase fails for different values" \
        eval "( assertEqualIgnoreCase 'hello' 'world' ) 2>/dev/null"
}

# ============================================================================
# test.sh: PATH management
# ============================================================================

testPathUtilities() {
    local testDir="/tmp/rayvn-test-path-$$"
    local savedPath="${PATH}"

    prependPath "${testDir}"
    assertTrue "prependPath adds to PATH" _matchesGlob ":${PATH}:" "*:${testDir}:*"
    assertEqual "${testDir}" "${PATH%%:*}" "prependPath puts directory at front"

    removePath "${testDir}"
    assertFalse "removePath removes from PATH" _matchesGlob ":${PATH}:" "*:${testDir}:*"

    appendPath "${testDir}"
    assertTrue "appendPath adds to PATH" _matchesGlob ":${PATH}:" "*:${testDir}:*"
    assertEqual "${testDir}" "${PATH##*:}" "appendPath puts directory at back"

    removePath "${testDir}"
    assertFalse "removePath removes appended dir" _matchesGlob ":${PATH}:" "*:${testDir}:*"

    PATH="${savedPath}"
}

# ============================================================================
# echo() override
# ============================================================================

testEchoOverride() {
    # In command substitution: echo always writes to stdout (captured), never to ttyFd
    local result
    result=${ echo "captured line"; }
    assertEqual "captured line" "${result}" "echo captured in command substitution"

    result=${ echo "first"; echo "second"; }
    assertEqual $'first\nsecond' "${result}" "multiple echo calls captured in sequence"

    result=${ echo -n "no newline"; echo " appended"; }
    assertEqual "no newline appended" "${result}" "echo -n + echo captured"

    # Empty echo produces a blank line
    result=${ echo ""; }
    assertEqual "" "${result}" "echo empty string captured as empty"

    # In terminal context: echo routes to ttyFd (only testable when stdout is a tty)
    if [[ -t 1 ]]; then
        startTtyCapture
        echo "tty output"
        assertTtyContains "tty output" "direct echo routes to ttyFd in terminal context"
        echo -n "no newline"
        assertTtyContains "no newline" "echo -n routes to ttyFd in terminal context"
        stopTtyCapture
    fi
}

# Force 24-bit color mode if not running in a terminal
[[ -t 1 && -t 2 ]] || declare -gx rayvnTest_Force24BitColor=1

# The first run in a new HOME picks a default theme, and must use its colors at once, not only from the next run (prompts
# showed no highlighted choice, so arrow keys seemed to do nothing).

testFirstRunHasThemeColors() {
    local home; home="${ makeTempDir; }"
    local output; output="${ env HOME="${home}" rayvnTest_Force24BitColor=1 bash -c \
        'source rayvn.up; show primary "colored"' 2>&1; }"
    assertContains "theme can be changed" "${ stripAnsi "${output}"; }"
    [[ ${output} == *$'\e[38;2;'*"colored"* ]] || fail "the first run must show theme colors: ${ debugEscapes "${output}" 2>&1; }"
}

# A saved theme holds its colors in the order rayvn reads them back: each style must get its own color.

testSavedThemeColorOrder() {
    local home; home="${ makeTempDir; }"
    env HOME="${home}" rayvnTest_Force24BitColor=1 bash -c 'source rayvn.up' > /dev/null 2>&1 # saves the default theme
    local output; output="${ env HOME="${home}" rayvnTest_Force24BitColor=1 bash -c '
        source rayvn.up "rayvn/theme"
        declare -n expectedRef="${_themeVarNames[${theme[1]}]}"
        for name in "${_themeColors[@]}"; do # lint-ok (in a bash -c script)
            [[ ${_textFormats[${name}]} == "${expectedRef[${name}]}" ]] ||
                echo "${name}: expected ${expectedRef[${name}]@Q}, got ${_textFormats[${name}]@Q} (theme ${theme[1]})"
        done' 2>&1; }"
    [[ -z ${output} ]] || fail "every style must have its theme color; saved theme: ${ cat "${home}/.config/rayvn/current.theme" \
        2> /dev/null || echo none; }"$'\n'"${output}"
}

# URLs cannot be opened for the user in an SSH session, nor on Linux without a display.

testCanOpenUrls() {
    ( unset SSH_CONNECTION SSH_TTY; OSTYPE=darwin24; canOpenUrls ) || fail "macOS outside SSH must open URLs"
    ( SSH_CONNECTION='1.2.3.4 5 6.7.8.9 22'; OSTYPE=darwin24; canOpenUrls ) && fail "an SSH session must not open URLs"
    ( unset SSH_CONNECTION; SSH_TTY=/dev/ttys001; OSTYPE=darwin24; canOpenUrls ) && fail "an SSH tty must not open URLs"
    ( unset SSH_CONNECTION SSH_TTY DISPLAY WAYLAND_DISPLAY; OSTYPE=linux-gnu; canOpenUrls ) \
        && fail "Linux without a display must not open URLs"
    ( unset SSH_CONNECTION SSH_TTY; rayvnTest_NoDisplay=1; OSTYPE=darwin24; canOpenUrls ) \
        && fail "rayvnTest_NoDisplay must act as no display"
    ( SSH_CONNECTION='1.2.3.4 5 6.7.8.9 22'; OSTYPE=darwin24; openUrl https://example.com ) &> /dev/null \
        && fail "openUrl must fail when URLs cannot be opened"
    return 0
}

# Without rayvn-tmp's tmpfs, a secure temp dir on macOS is an hdiutil RAM disk, detached when the process (or subshell)
# that made it exits. (The device name hdiutil printed was padded with tabs as well as spaces, so it never worked, and
# the disks leaked; disks made in subshells leaked too, and shared the main shell's volume name.)

testSecureTempDirIsRamBackedOnMacOS() {
    (( onMacOS )) || return 0
    local output; output="${ env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp bash -c '
        source rayvn.up
        makeSecureTempDir dir isRamBacked 16
        ( makeSecureTempDir dir isRamBacked 16; echo "${isRamBacked} ${dir}"; mount | grep -F "${dir%/*}" ) # lint-ok
        mount | grep -cF "${_rayvnTempDir}"
        echo "${isRamBacked} ${dir}"
        mount | grep -F "${dir%/*}"
        find "${_rayvnTempDir%/*}" "${_rayvnTempDir}" -maxdepth 0 -perm 700 | wc -l' 2>&1; }"
    local isRamBacked subDir dir subMount mount count private
    { read -r isRamBacked subDir; read -r subMount; read -r count; read -r _ dir; read -r mount; read -r private; } <<< "${output}"
    assertEqual 1 "${isRamBacked}" "the secure temp dir must be RAM backed: ${output}"
    [[ ${subDir%/*} != "${dir%/*}" ]] || fail "the main shell must not use the subshell's disk: ${output}"
    assertEqual 1 "${count}" "a subshell's RAM disk must be detached when it exits, and only that: ${output}"

    # Only this user may reach the files. The parents are closed to others, in case the volume ignores ownership

    [[ ${mount} == /dev/disk*nobrowse* && ${mount} != *noowners* ]] || fail "not mounted privately: ${output}"
    assertEqual 2 "${private}" "the directories it is mounted in must have mode 700: ${output}"
    assertEqual '' "${ mount | grep -F -e "${dir%/*}" -e "${subDir%/*}"; }" "the RAM disks must be detached on exit"

    # File names are kept as given (APFS, unlike HFS+, does not decompose accented letters, e.g. ñ into n and a
    # combining ~), and a size too small for APFS (under 8 MB) still gives a RAM disk
    local name=$'ñandú.txt' listed
    output="${ env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp NAME="${name}" bash -c '
        source rayvn.up
        makeSecureTempDir dir isRamBacked 1
        touch "${dir}/${NAME}" && echo "${isRamBacked}" && ls "${dir}"' 2>&1; }"
    { read -r isRamBacked; read -r listed; } <<< "${output}"
    assertEqual 1 "${isRamBacked}" "a small secure temp dir must be RAM backed: ${output}"
    assertEqual "${name}" "${listed}" "a file name on the RAM disk must be kept as given"
    return 0
}

# What a killed program leaves (its session directory, and a RAM disk on macOS) is removed by the next one. One stopped
# while a RAM disk is being made leaves nothing.

testKilledProgramIsCleanedUp() {
    local dir; dir="${ makeTempDir; }"
    local -a env=(env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp TMPDIR="${dir}")
    (( onLinux )) && return 0 # /dev/shm is always used
    "${env[@]}" bash -c 'source rayvn.up
        makeSecureTempDir dir isRamBacked 16
        echo secret > "${dir}/file"
        echo "${dir}/file" > "${TMPDIR}/ready"
        sleep 30' &
    local pid=$! i
    for (( i = 0; i < 200; i++ )); do [[ -s ${dir}/ready ]] && break; sleep 0.1; done
    { kill -9 "${pid}"; wait "${pid}"; } 2> /dev/null
    local file; file="${ cat "${dir}/ready"; }"
    assertFile "${file}"
    for (( i = 0; i < 5; i++ )); do # if hdiutil takes too long, as on a busy machine, the next program tries again
        "${env[@]}" bash -c 'source rayvn.up'
        [[ -z ${ ls -A "${dir}/rayvn-${UID}"; } ]] && break
    done
    [[ ! -e ${file} ]] || fail "still there: ${file}"
    assertEqual '' "${ mount | grep -F "${dir}"; }" "the RAM disk must be detached"
    assertEqual '' "${ ls -A "${dir}/rayvn-${UID}"; }" "nothing must be left"

    # Stopped with TERM, then killed, as soon as hdiutil starts. The next program may come while it is still attaching the
    # disk, and must not forget it. An odd size, as other tests make RAM disks at the same time

    local signal
    for signal in TERM KILL; do
        "${env[@]}" bash -c 'source rayvn.up
            makeSecureTempDir dir isRamBacked 41
            sleep 30' > /dev/null 2>&1 &
        pid=$!
        for (( i = 0; i < 1000; i++ )); do compgen -G "${dir}/rayvn-${UID}/*/.ram-disk-*/pid" > /dev/null && break; sleep 0.01; done
        { kill -${signal} "${pid}"; wait "${pid}"; } 2> /dev/null
        for (( i = 0; i < 20; i++ )); do
            [[ ${signal} == KILL ]] && "${env[@]}" bash -c 'source rayvn.up'
            [[ -z ${ ls -A "${dir}/rayvn-${UID}"; } ]] && break
            sleep 0.2
        done
        assertEqual '' "${ ls -A "${dir}/rayvn-${UID}"; }" "${signal}: nothing must be left"
        assertEqual '' "${ hdiutil info | gawk '/^blockcount/ && $3 >= 83968 && $3 < 100352'; }" "${signal}: no RAM disk must be left"
    done
}

# An hdiutil disk is only taken for one that a killed program left if it is a RAM disk of the same size, mounted where
# that was or nowhere. Its record is kept until it is known to be gone.

testOrphanedRamDiskIsIdentified() {
    (
        local dir; dir="${ makeTempDir; }"
        local detached="${dir}/detached" infoStatus=0 detachStatus=0
        hdiutil() {
            [[ $1 == detach ]] && { echo "$2" >> "${detached}"; return ${detachStatus}; }
            printf '================================================\nimage-path      : %s\nblockcount      : %s\n' "${image}" "${size}"
            printf '/dev/disk9\t\t\n'
            [[ -n ${volume} ]] && printf '%s\tGUID\t%s\n' "${volume}" "${mountedAt}"
            return ${infoStatus}
        }
        sweep() { # expected detach count, expected status, description
            rm -f "${detached}"; local status=0
            _detachOrphanedRamDisks "${dir}" || status=$?
            local count=0; [[ -f ${detached} ]] && count=${ grep -cx /dev/disk9 "${detached}"; }
            assertEqual "$1 $2" "${count} ${status}" "$3"
        }
        local disk="${dir}/.ram-disk-1-2" image='ram://32776' size=32776 volume=/dev/disk10s1 mountedAt="/private${dir}/.ram-disk-1-2/mnt"
        mkdir "${disk}" && printf '/dev/disk9   \t\n' > "${disk}/device" && echo 32776 > "${disk}/sectors" || fail
        sweep 1 0 "ours, mounted"
        mountedAt=''; sweep 1 0 "ours, not mounted yet"
        volume=''; sweep 1 0 "ours, with no volume yet"
        detachStatus=1; sweep 1 1 "it could not be detached"; detachStatus=0
        infoStatus=1; sweep 0 1 "hdiutil failed"; infoStatus=0
        size=32784; sweep 0 0 "another RAM disk now has its name"; size=32776
        volume=/dev/disk10s1; mountedAt='/Volumes/Other'; sweep 0 0 "mounted elsewhere"; mountedAt=''
        image='/Users/alex/backup.dmg'; sweep 0 0 "not a RAM disk"
        : > "${disk}/device"; sweep 0 1 "hdiutil may be about to start"
        echo $$ > "${disk}/pid"; sweep 0 1 "hdiutil is still attaching it"
        ( exit 0 ) & echo $! > "${disk}/pid"; wait $!; sweep 0 0 "hdiutil attached nothing"
    ) || exit 1
}

testProcessIsGone() {
    _processIsGone $$ && fail "this process is not gone"
    _processIsGone 1 && fail "another user's process is not gone"
    ( exit 0 ) & wait $!
    _processIsGone $! || fail "a finished process is gone"
    (( onLinux )) || return 0 # on macOS the message is always in English
    ( kill() { echo "kill: ($2) - Aucun processus ayant ce numéro" >&2; return 1; }; _processIsGone $! ) ||
        fail "a finished process is gone, whatever the language"
    ( kill() { echo "kill: ($2) - Opération non permise" >&2; return 1; }; _processIsGone $$ ) && fail "this one is not"
    return 0
}

# A directory in the session's that its owner cannot write in, e.g. unpacked from a read-only tree, is removed too, by
# the program that made it or, if that was killed, by the next one

testReadOnlyLeftoversAreRemoved() {
    local dir how; dir="${ makeTempDir; }"
    for how in 'exit 0' 'kill -KILL $$'; do
        env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp TMPDIR="${dir}" bash -c 'source rayvn.up
            sub="${ makeTempDir; }"; mkdir "${sub}/in" && echo secret > "${sub}/in/file"
            : > "$1/elsewhere"; chmod 400 "$1/elsewhere"; ln "$1/elsewhere" "${sub}/link" 2> /dev/null # which can be on another disk
            chmod 500 "${sub}/in" "${sub}"; echo "${_rayvnTempDir}" > "$1/session"
            '"${how}" program "${dir}" > /dev/null 2>&1
        [[ ${how} == exit* || -d ${ cat "${dir}/session"; } ]] || fail "a killed program cannot clean up"
        [[ ${how} == exit* ]] ||
            env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp TMPDIR="${dir}" bash -c 'source rayvn.up' > /dev/null 2>&1
        [[ ! -e ${ cat "${dir}/session"; } ]] || fail "must be removed after: ${how}"
        [[ -n ${ find "${dir}/elsewhere" -perm 400; } ]] || fail "a file elsewhere must keep its mode"
        rm -f "${dir}/elsewhere"
    done
}

# With Nix, a tool that is only on a program's own PATH, straight from the store, is not one the user can run

testIsInstalled() {
    _isInstalled ls || fail "ls is installed"
    _isInstalled no-such-command && fail "no such command"
    type() { printf '%s\n' "${typeOutput[@]}"; }
    local typeOutput=(/nix/store/abc-rayvn/bin/rayvn)
    _isInstalled rayvn && fail "only in the store"
    typeOutput+=(/home/alex/.nix-profile/bin/rayvn)
    _isInstalled rayvn || fail "in the profile too"
    unset -f type
}

# Bash arithmetic would take a number with a leading 0 as octal, or fail

testAssertIntegers() {
    local value
    for value in 0 7 10 305; do assertPositiveInt "${value}"; assertInt "${value}"; assertInt "-${value}"; done
    for value in '' 030 08 00 -5 1.5 x; do
        ( assertPositiveInt "${value}" ) > /dev/null 2>&1 && fail "must be refused: '${value}'"
    done
    for value in '' 030 -08 00 1.5 x; do
        ( assertInt "${value}" ) > /dev/null 2>&1 && fail "must be refused: '${value}'"
    done
    assertContains 'without a leading 0' "${ ( assertPositiveInt 030 ) 2>&1; }"
}

# captureSecret stores a command's output without giving it a file to write to, and passes on its status

testCaptureSecret() {
    local dir; dir="${ makeTempDir; }"
    local result status=0 _result name
    describe() { [[ -f /dev/fd/1 ]] && echo "${dir}" > "${dir}/in-file"; printf '%s|' "$@"; cat; printf '\n\n'; return 3; }
    captureSecret result describe 'a b' '*' < <(echo "input") || status=$?
    assertEqual 'a b|*|input' "${result}"
    assertEqual 3 "${status}"
    [[ ! -e ${dir}/in-file ]] || fail "the output went to a file"
    captureSecret _result echo x; captureSecret name echo y
    assertEqual 'x y' "${_result} ${name}"
}

# With too little space in RAM, the directory is on a RAM disk (macOS), or else really is on disk, and is removed

testSecureTempDirWhenRamIsFull() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ env rayvnTest_ModifiableFunctions=1 TMPDIR="${dir}" bash -c '
        source rayvn.up
        _sessionIsInRam() { :; }
        _availableMb() { echo 5; }
        _makeRamDisk() { return 1; }
        makeSecureTempDir small ramSmall 5
        makeSecureTempDir large ramLarge 6
        for i in 1 2 3 4 5 6; do ( makeSecureTempDir large ramLarge 6 ) & done; wait # at the same time
        echo "${ramSmall} ${ramLarge}"
        [[ ${small} == "${_rayvnTempDir}"/* && ${large} != "${_rayvnTempDir}"/* && -d ${large} ]] && echo "placed" # lint-ok
        echo "${large}"' 2>&1; }"
    assertContains $'1 0\nplaced\n'"${dir}/rayvn-${UID}/" "${output}"
    assertEqual '' "${ ls -A "${dir}/rayvn-${UID}"; }" "nothing must be left on disk"
}

# A session directory made by a subshell would never be removed

testSubshellLeavesNoTempDir() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ env RAYVN_TMP_PATH=/nonexistent-rayvn-tmp TMPDIR="${dir}" bash -c 'source rayvn.up
        file="${ cat <(makeTempFile); }"
        [[ -n ${_rayvnTempDir} && ${file} == "${_rayvnTempDir}"/* ]] && echo "in the main shell'"'"'s directory"' 2>&1; }"
    assertContains "in the main shell's directory" "${output}"
    assertEqual '' "${ find "${dir}" -name 'rayvn-*' ! -name "rayvn-${UID}"; }"
}

# A directory for temp files must be the user's own: not another's, nor a link

testUsePrivateDir() {
    local dir; dir="${ makeTempDir; }"
    _usePrivateDir "${dir}/new" || fail "must make it"
    mkdir "${dir}/open" && chmod 777 "${dir}/open" && ln -s "${dir}/new" "${dir}/link" || fail
    _usePrivateDir "${dir}/open" || fail "must close it to others"
    assertEqual 2 "$(( ${ find "${dir}/new" "${dir}/open" -maxdepth 0 -perm 700 | wc -l; } ))" "both must have mode 700"
    _usePrivateDir "${dir}/link" && fail "must not use a link"
    (( UID != 0 )) && _usePrivateDir /etc && fail "must not use another user's"
    return 0
}

# _withTimeLimit (used for the RAM disk's hdiutil and diskutil, which have hung) stops a command that runs too long,
# quietly, and otherwise passes on its output and status

testWithTimeLimit() {
    local start=${EPOCHREALTIME} messages status=0
    messages="${ { _withTimeLimit 1 sleep 30; } 2>&1; }" || status=$?
    (( status )) || fail "a command stopped by the time limit must fail"
    assertEqual "" "${messages}" "stopping it must not print anything (e.g. bash's 'Terminated')"
    gawk -v s="${start}" -v e="${EPOCHREALTIME}" 'BEGIN { exit !(e - s < 10) }' || # generous, for a busy CI runner
        fail "the command must be stopped at its time limit, not run on"
    assertEqual "hi" "${ _withTimeLimit 5 echo hi; }" "the command's output must be passed on"
    status=0; _withTimeLimit 5 bash -c 'exit 3' || status=$?
    assertEqual 3 "${status}" "the command's status must be passed on"

    # On exit, TERM is ignored, by commands run then too

    start=${EPOCHREALTIME}
    ( trap '' TERM; _withTimeLimit 1 sleep 30 )
    gawk -v s="${start}" -v e="${EPOCHREALTIME}" 'BEGIN { exit !(e - s < 10) }' || fail "a command that ignores TERM must be stopped"
}

# rayvnTest_NoRamTemp makes a secure temp dir an ordinary (disk-backed) one, as when no RAM-backed storage is available

testSecureTempDirNoRamTemp() {
    local rayvnTest_NoRamTemp=1 dir isRamBacked=1
    makeSecureTempDir dir isRamBacked 16
    assertEqual 0 "${isRamBacked}" "rayvnTest_NoRamTemp must give disk-backed storage"
    [[ -d ${dir} && ${dir} != */.ram-disk-* ]] || fail "expected an ordinary temp dir: ${dir}"
}

# Finds checkouts and installed projects from the PATH, the first of a name winning; -c finds only checkouts

testListRayvnProjects() {
    local root; root="${ realpath "${ makeTempDir; }"; }"
    mkdir -p "${root}/alpha/bin" "${root}/beta/bin" "${root}/prefix/bin" "${root}/prefix/share/gamma" \
        "${root}/prefix/share/alpha" "${root}/prefix/share/nopkg" "${root}/empty" || fail
    printf "projectName='alpha'\n" > "${root}/alpha/rayvn.pkg" || fail
    printf "projectName='Bad Name'\n" > "${root}/beta/rayvn.pkg" || fail
    printf "projectName='gamma'\n" > "${root}/prefix/share/gamma/rayvn.pkg" || fail
    printf "projectName='alpha'\n" > "${root}/prefix/share/alpha/rayvn.pkg" || fail
    local searchPath="${root}/empty:${root}/alpha/bin:${root}/beta/bin:${root}/missing:${root}/prefix/bin:${root}/alpha/bin"

    local -A projects=()
    PATH="${searchPath}" listRayvnProjects projects
    local -a names; mapfile -t names < <(printf '%s\n' "${!projects[@]}" | sort)
    assertEqual "alpha gamma" "${names[*]}" "names"
    assertEqual "${root}/alpha" "${projects[alpha]}" "the checkout is first on the PATH"
    assertEqual "${root}/prefix/share/gamma" "${projects[gamma]}"

    PATH="${searchPath}" listRayvnProjects -c projects
    assertEqual "alpha" "${!projects[*]}" "-c finds only checkouts"

    PATH="${root}/empty" listRayvnProjects projects
    assertEqual 0 "${#projects[@]}" "none found"
}

# ~/Downloads on macOS; on Linux XDG_DOWNLOAD_DIR, from the environment or user-dirs.dirs, else ~/Downloads

testPlural() {
    assertEqual '1 item' "${ plural 1 item; }"
    assertEqual '3 items' "${ plural 3 item; }"
    assertEqual '0 items' "${ plural 0 item; }"
    assertEqual '1 entry' "${ plural 1 entry entries; }"
    assertEqual '2 entries' "${ plural 2 entry entries; }"
    assertEqual 'breaches' "${ plural -n 1200 breach breaches; }"
    assertEqual 'breach' "${ plural -n 1 breach breaches; }"
    assertEqual 'days' "${ plural -n 7 day; }"
}

testDownloadsDir() {
    local HOME; HOME="${ makeTempDir; }"
    local XDG_CONFIG_HOME="${HOME}/.config" XDG_DOWNLOAD_DIR=''
    mkdir -p "${XDG_CONFIG_HOME}" || fail
    local dirsFile="${XDG_CONFIG_HOME}/user-dirs.dirs"
    printf '# a comment\nXDG_DESKTOP_DIR="$HOME/Desktop"\nXDG_DOWNLOAD_DIR="$HOME/Téléchargements"\n' > "${dirsFile}" || fail

    local OSTYPE=darwin24
    assertEqual "${HOME}/Downloads" "${ downloadsDir; }" "macOS"

    OSTYPE=linux-gnu
    assertEqual "${HOME}/Téléchargements" "${ downloadsDir; }" "from user-dirs.dirs"
    printf 'XDG_DOWNLOAD_DIR="${HOME}/dl/"\n' > "${dirsFile}" || fail
    assertEqual "${HOME}/dl" "${ downloadsDir; }" "\${HOME} and a trailing slash"
    XDG_DOWNLOAD_DIR=/data/incoming
    assertEqual "/data/incoming" "${ downloadsDir; }" "from the environment"
    XDG_DOWNLOAD_DIR=''
    printf 'XDG_DOWNLOAD_DIR="$HOME/"\n' > "${dirsFile}" || fail
    assertEqual "${HOME}/Downloads" "${ downloadsDir; }" "\$HOME/ turns it off"
    printf 'XDG_DOWNLOAD_DIR="$(touch %s/ran)"\n' "${HOME}" > "${dirsFile}" || fail
    assertEqual "${HOME}/Downloads" "${ downloadsDir; }" "not a path"
    assertFileDoesNotExist "${HOME}/ran"
    rm "${dirsFile}" || fail
    assertEqual "${HOME}/Downloads" "${ downloadsDir; }" "no user-dirs.dirs"
}

# Functions that take a variable's name must work whatever the name is, even one that they could well use themselves.

testCallersVariableNames() {
    local _name
    for _name in value name result resultRef index i key match array arrayRef max file dir flags varName count var text \
                 declaration path pathVariable paths newPath line prefix header column REPLY; do
        unset ${_name} # e.g. Nix's shell has a global 'name', which would show once the local is unset
        _testCallersVariableName ${_name} || fail
    done
}

_testCallersVariableName() {
    local _case="with a variable named $1" _file _items=(a b c) _status
    local -A _map=([x]=1)
    _file="${ makeTempFile; }"; echo 'text' > "${_file}"
    local $1=''; local -n _varRef=$1

    indexOf b _items $1; assertEqual 1 "${_varRef}" "indexOf ${_case}"
    readFile "${_file}" $1; assertEqual 'text' "${_varRef}" "readFile ${_case}"
    setFileVar $1 "${_file}" 'a file'; assertEqual "${ realpath "${_file}"; }" "${_varRef}" "setFileVar ${_case}"
    setDirVar $1 "${_file%/*}" 'a dir'; assertEqual "${ realpath "${_file%/*}"; }" "${_varRef}" "setDirVar ${_case}"
    booleanAsInteger true $1; assertEqual 1 "${_varRef}" "booleanAsInteger ${_case}"
    parseOptionalArg -x -x $1 no yes; assertEqual yes "${_varRef}" "parseOptionalArg ${_case}"
    captureSecret $1 echo 'text'; assertEqual 'text' "${_varRef}" "captureSecret ${_case}"
    randomInteger $1 0; [[ ${_varRef} =~ ^[0-9]+$ ]] || fail "randomInteger ${_case}: '${_varRef}'"
    randomHexString 8 $1; [[ ${_varRef} =~ ^[0-9a-f]{8}$ ]] || fail "randomHexString ${_case}: '${_varRef}'"
    _varRef='X-X'; replaceRandomHex X $1; [[ ${_varRef} =~ ^[0-9a-f]-[0-9a-f]$ ]] || fail "replaceRandomHex ${_case}: '${_varRef}'"
    makeSecureTempDir $1; assertDirectory "${_varRef}"
    eraseVars $1; [[ -z ${!1:-} ]] || fail "eraseVars ${_case}: still set"

    unset -n _varRef; unset $1
    ( assertVarIsNotDefined $1 ) || fail "assertVarIsNotDefined ${_case}"
    ( assertHashTableIsNotDefined $1 ) || fail "assertHashTableIsNotDefined ${_case}"
    ( assertVarIsDefined $1 ) 2> /dev/null && fail "assertVarIsDefined ${_case}, not set"
    ( unset -v $1; declare -g $1='/a:/b'; prependPath /z $1; assertEqual '/z:/a:/b' "${!1}" "prependPath ${_case}"
      appendPath /a $1; assertEqual '/z:/b:/a' "${!1}" "appendPath ${_case}"
      removePath /b $1; assertEqual '/z:/a' "${!1}" "removePath ${_case}"
      assertContains '/z' "${ printPath $1; }" "printPath ${_case}"
      assertVarEquals $1 '/z:/a'; assertVarContains $1 '/z' ) || fail
    local -a $1; local -n _arrayRef=$1; _arrayRef=(a b long)
    indexOf b $1 _status; assertEqual 1 ${_status} "indexOf ${_case}, the array"
    memberOf b $1 || fail "memberOf ${_case}"
    assertEqual 4 "${ maxArrayElementLength $1; }" "maxArrayElementLength ${_case}"

    unset -n _arrayRef; unset $1
    local -A $1
    copyMap _map $1
    local -n _copyRef=$1; assertEqual 1 "${_copyRef[x]:-}" "copyMap ${_case}"
    assertHashValue $1 x 1
    ( exportGlobalMaps $1 ) || fail "exportGlobalMaps ${_case}"
    _copyRef=([MY_VAR]='mine'); assertContains 'MY_VAR' "${ showCommonOptions --env-vars $1; }" "showCommonOptions ${_case}"
}

source rayvn.up 'rayvn/core' 'rayvn/test'
main "$@"
