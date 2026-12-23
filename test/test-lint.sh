#!/usr/bin/env bash

# Project name and root used across all tests (unique per process)
lintTestProject="lint-test-${$}"
lintTestRoot=''

main() {
    init "$@"

    testLintCleanFile
    testLintDetectsBracedPositional
    testLintDetectsBracedSpecial
    testLintDetectsStrictMode
    testLintDetectsOldStyleCommandSub
    testLintDetectsMissingSpaces
    testLintDetectsNonCamelCase
    testLintDetectsNonCamelCaseVar
    testLintDetectsNonRefNameref
    testLintDetectsBareNamedVar
    testLintFixesBracedPositional
    testLintFixesSpacing
    testLintFixesStrictMode
    testLintFixesCommandSub
    testLintKeepsUnsafeCommandSub
    testLintSingleFile
    testLintUnregisteredProject
    testLintDetectsImplicitGlobal
    testLintDetectsImplicitLoopGlobal
    testLintAllowsDeclareGlobal
    testLintAllowsLocalVar
    testLintAllowsPrivateFunction
    testLintAllowsInitFunction
    testLintAllowsPathAssignment
    testLintImplicitGlobalLintOk
    testLintAllowsMultipleDeclareGlobals
    testLintTrailingCommentApostrophe
    testLintCommandSubstitutionApostrophe
    testLintDetectsShadowedFunction
    testLintDetectsExpansionsInDoubleQuotes
    testLintAllowsLiteralExpansions
    testLintDetectsUnquotedReplacement
}

init() {
    lintTestRoot=${ makeTempDir lint-test-XXXXXX; }
    ensureDir "${lintTestRoot}/lib"
    addRayvnProject "${lintTestProject}" "${lintTestRoot}"

    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
}

# Write a bash shebang file to the test project lib dir
_writeLintFixture() {
    local name="$1"
    local content="$2"
    local file="${lintTestRoot}/lib/${name}"
    printf '#!/usr/bin/env bash\n%s\n' "${content}" > "${file}"
    echo "${file}"
}

# ============================================================================
# Basic detection tests
# ============================================================================

testLintCleanFile() {
    _writeLintFixture "clean.sh" 'myFunc() {
    local val="$1"
    [[ -n "${val}" ]] && echo "${val}"
}' > /dev/null
    assertTrue "runLint passes on clean file" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsBracedPositional() {
    _writeLintFixture "braced-pos.sh" 'myFunc() { echo ${1}; }' > /dev/null
    assertFalse "runLint detects \${1} braced positional param" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsBracedSpecial() {
    _writeLintFixture "braced-special.sh" 'myFunc() { echo ${@}; }' > /dev/null
    assertFalse "runLint detects \${@} braced special param" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsStrictMode() {
    _writeLintFixture "strict.sh" 'set -e' > /dev/null
    assertFalse "runLint detects set -e strict mode" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsOldStyleCommandSub() {
    _writeLintFixture "oldsub.sh" 'myFunc() { local x=$(echo hi); }' > /dev/null
    assertFalse "runLint detects old-style \$(cmd) command substitution" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsMissingSpaces() {
    _writeLintFixture "spaces.sh" 'myFunc() { if [[ ! -z "$1" ]]; then echo hi; fi; }' > /dev/null
    assertFalse "runLint detects missing space after [[ " runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsNonCamelCase() {
    _writeLintFixture "snake.sh" 'my_func() { echo hi; }' > /dev/null
    assertFalse "runLint detects snake_case function name" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsNonCamelCaseVar() {
    _writeLintFixture "snake-var.sh" $'myFunc() {\n    local my_var="x"\n}' > /dev/null
    assertFalse "runLint detects snake_case variable name" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsNonRefNameref() {
    _writeLintFixture "nameref.sh" $'myFunc() {\n    local -n target=$1\n}' > /dev/null
    assertFalse "runLint detects nameref not ending in Ref" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsBareNamedVar() {
    _writeLintFixture "bare-var.sh" 'myFunc() { local foo=1; echo $foo; }' > /dev/null
    assertFalse "runLint detects bare named var without \${}" runLint "${lintTestProject}" 2> /dev/null
}

# ============================================================================
# Auto-fix tests (write only a fixable file, verify --fix passes)
# ============================================================================

testLintFixesBracedPositional() {
    rm -f "${lintTestRoot}"/lib/*.sh
    local file; file=${ _writeLintFixture "fix-pos.sh" 'myFunc() { echo ${1}; }'; }
    assertTrue "runLint --fix corrects \${1}" runLint --fix "${lintTestProject}" 2> /dev/null
    assertInFile '$1' "${file}"
    assertNotInFile '${1}' "${file}"
}

testLintFixesSpacing() {
    rm -f "${lintTestRoot}"/lib/*.sh
    local file; file=${ _writeLintFixture "fix-space.sh" 'myFunc() { (( x=1 )); }'; }
    # lint-ok
    assertTrue "runLint --fix corrects (( spacing" runLint --fix "${lintTestProject}" 2> /dev/null
}

testLintFixesStrictMode() {
    rm -f "${lintTestRoot}"/lib/*.sh
    local file; file=${ _writeLintFixture "fix-strict.sh" $'set -e\nmyFunc() { echo hi; }'; }
    assertTrue "runLint --fix removes strict mode line" runLint --fix "${lintTestProject}" 2> /dev/null
    assertNotInFile 'set -e' "${file}"
}

testLintFixesCommandSub() {
    rm -f "${lintTestRoot}"/lib/*.sh
    local file; file=${ _writeLintFixture "fix-cmdsub.sh" $'myFunc() {\n    local x y\n    x="$( basename "$(dirname "$1")" )"\n    y=`hostname`\n    echo "${x}${y}"\n}'; }
    assertTrue "runLint --fix converts \$( ) and backticks" runLint --fix "${lintTestProject}" 2> /dev/null
    assertInFile 'x="${ basename "${ dirname "$1"; }"; }"' "${file}"
    assertInFile 'y=${ hostname; }' "${file}"
}

testLintKeepsUnsafeCommandSub() {
    rm -f "${lintTestRoot}"/lib/*.sh
    local file; file=${ _writeLintFixture "keep-cmdsub.sh" $'myFunc() {\n    local dir\n    dir="$( cd "$1" && pwd )"\n    echo "${dir}"\n}'; }
    assertFalse "runLint --fix leaves a \$( ) that changes shell state" runLint --fix "${lintTestProject}" 2> /dev/null
    assertInFile 'dir="$( cd "$1" && pwd )"' "${file}"
}

testLintSingleFile() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "good.sh" 'myFunc() { echo "$1"; }' > /dev/null
    _writeLintFixture "bad.sh" 'myFunc() { echo ${1}; }' > /dev/null
    assertTrue "runLint passes on a single clean library" runLint "${lintTestProject}/good" 2> /dev/null
    assertFalse "runLint fails on a single bad library" runLint "${lintTestProject}/bad" 2> /dev/null
    assertFalse "runLint lints every named file" runLint "${lintTestProject}/good" "${lintTestProject}/bad" 2> /dev/null
    assertFalse "runLint fails on an unknown file" eval '( runLint "${lintTestProject}/missing" ) 2> /dev/null'
}

# ============================================================================
# Error cases
# ============================================================================

testLintUnregisteredProject() {
    assertFalse "runLint fails for unregistered project" \
        eval "( runLint 'no-such-project-xyz' ) 2>/dev/null"
}

# ============================================================================
# Implicit globals check
# ============================================================================

testLintDetectsImplicitGlobal() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "implicit-global.sh" 'publicFunc() {
    implicitVar="hello"
}' > /dev/null
    assertFalse "runLint detects implicit global in public function" runLint "${lintTestProject}" 2> /dev/null
}

testLintDetectsImplicitLoopGlobal() {
    local loop
    for loop in 'for i in 1 2; do echo "$i"; done' 'for (( i = 0; i < 2; i++ )); do echo "$i"; done'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        _writeLintFixture "loop-global.sh" "publicFunc() {
    ${loop}
}" > /dev/null
        assertFalse "runLint detects an undeclared loop variable: ${loop}" runLint "${lintTestProject}" 2> /dev/null
        _writeLintFixture "loop-global.sh" "publicFunc() {
    local i
    ${loop}
    echo \"for x in generated code\"
}" > /dev/null
        assertTrue "runLint allows a local loop variable: ${loop}" runLint "${lintTestProject}" 2> /dev/null
    done
}

testLintAllowsDeclareGlobal() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "declare-g.sh" '_init_lint_test_declareG() {
    declare -g myGlobal
}
publicFunc() {
    myGlobal="hello"
}' > /dev/null
    assertTrue "runLint allows assignment to declared -g global" runLint "${lintTestProject}" 2> /dev/null
}

testLintAllowsLocalVar() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "local-var.sh" 'publicFunc() {
    local myVar
    myVar="hello"
}' > /dev/null
    assertTrue "runLint allows assignment to declared local variable" runLint "${lintTestProject}" 2> /dev/null
}

testLintAllowsPrivateFunction() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "private-func.sh" '_privateFunc() {
    bareVar="hello"
}' > /dev/null
    assertTrue "runLint allows bare assignment in private (_) function" runLint "${lintTestProject}" 2> /dev/null
}

testLintAllowsInitFunction() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "init-func.sh" 'init() {
    bareVar="hello"
}' > /dev/null
    assertTrue "runLint allows bare assignment in init() function" runLint "${lintTestProject}" 2> /dev/null
}

testLintAllowsPathAssignment() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "path-var.sh" 'publicFunc() {
    PATH="/usr/bin:${PATH}"
}' > /dev/null
    assertTrue "runLint allows PATH assignment (special shell variable)" runLint "${lintTestProject}" 2> /dev/null
}

testLintImplicitGlobalLintOk() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "implicit-global-ok.sh" 'publicFunc() {
    implicitVar="hello" # lint-ok
}' > /dev/null
    assertTrue "runLint respects # lint-ok on implicit global line" runLint "${lintTestProject}" 2>/dev/null
}

testLintAllowsMultipleDeclareGlobals() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "declare-g-multi.sh" '_init_lint_test_declareGMulti() {
    declare -g -A firstGlobal
    declare -g secondGlobal thirdGlobal
}
publicFunc() {
    firstGlobal=()
    thirdGlobal="hello"
}' > /dev/null
    assertTrue "runLint allows assignment to every name in a declare -g" runLint "${lintTestProject}" 2> /dev/null
}

# A function a script defines before 'source rayvn.up' is replaced when a library defining one of the same name loads,
# silently; one defined after it is a deliberate override, and one in a heredoc (e.g. a fake command) is not the
# script's.

testLintDetectsShadowedFunction() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "helpers.sh" 'projectHelper() {
    echo "from the library"
}' > /dev/null
    local name
    for name in showHeader projectHelper; do
        _writeBinFixture 'main() {
    '"${name}"'
}

'"${name}"'() {
    echo "mine"
}

source rayvn.up '"'rayvn/core'"'
main "$@"'
        assertFalse "runLint detects a script function replaced by the library function ${name}" \
            runLint "${lintTestProject}/shadow" 2> /dev/null
    done

    _writeBinFixture 'main() {
    showBackupHeader
    cat > fake <<'"'EOF'"'
showHeader() { echo "fake"; }
EOF
}

showBackupHeader() {
    showHeader "mine"
}

source rayvn.up '"'rayvn/core'"'
main "$@"'
    assertTrue "runLint allows other names, and functions in a heredoc" runLint "${lintTestProject}/shadow" 2> /dev/null
    rm -f "${lintTestRoot}/bin/shadow"
}

# Writes an executable script, bin/shadow, in the test project.

_writeBinFixture() {
    ensureDir "${lintTestRoot}/bin"
    printf '#!/usr/bin/env bash\n\n%s\n' "$1" > "${lintTestRoot}/bin/shadow" && chmod +x "${lintTestRoot}/bin/shadow" || fail
}

# An apostrophe in a trailing comment must not be treated as opening a string.

testLintTrailingCommentApostrophe() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "trailing-comment.sh" 'publicFunc() {
    local myVar # don'\''t flag this
    local other="${#myVar}" # length, not a comment
    myVar="hello"
}' > /dev/null
    assertTrue "runLint ignores apostrophes in trailing comments" runLint "${lintTestProject}" 2> /dev/null
}

# Quoting starts afresh in a command substitution, even within double quotes, so an apostrophe in a double-quoted
# string there is not a string-open either, and must not hide the lines after it.

testLintCommandSubstitutionApostrophe() {
    local cmdSub
    for cmdSub in '${ echo "it'\''s here"; }' '${ echo "${ printf "it'\''s"; }"; }' '${ echo "$(( 1 + 2 )) it'\''s"; }'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        _writeLintFixture "cmd-sub-apostrophe.sh" "publicFunc() {
    local myVar
    myVar=\"${cmdSub}\" || return 1
    local other
    other=\"\${myVar}\"
}" > /dev/null
        assertTrue "runLint allows an apostrophe in a quoted command substitution: ${cmdSub}" \
            runLint "${lintTestProject}" 2> /dev/null
        _writeLintFixture "cmd-sub-apostrophe.sh" "publicFunc() {
    local myVar
    myVar=\"${cmdSub}\" || return 1
"'    implicitVar="${myVar}"
}' > /dev/null
        assertFalse "runLint still checks the lines after an apostrophe in: ${cmdSub}" \
            runLint "${lintTestProject}" 2> /dev/null
    done
}

testLintDetectsExpansionsInDoubleQuotes() {
    local line
    for line in 'echo "$(ls)"' 'echo "`ls`"' 'echo "${1}"' 'echo "$HOME"' 'echo "${ jq "$(ls)"; }"'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        _writeLintFixture "double-quoted.sh" "myFunc() { ${line}; }" > /dev/null
        assertFalse "runLint detects an expansion in double quotes: ${line}" runLint "${lintTestProject}" 2> /dev/null
    done
}

testLintAllowsLiteralExpansions() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "literal.sh" 'myFunc() {
    echo '\''$(ls) `ls` $HOME ${1}'\''
    echo "\$(ls) \`ls\` \$HOME"
    local out; out="${ jq -n '\''$ARGS.positional'\'' --args "$1"; }"
    echo "${out//\`/\\\`}"
}' > /dev/null
    assertTrue "runLint ignores expansions that are single-quoted or escaped" runLint "${lintTestProject}" 2> /dev/null
}

# In ${var/pattern/replacement}, bash replaces an '&' in an unquoted expansion with what was matched

testLintDetectsUnquotedReplacement() {
    local line
    for line in 'echo "${text//foo/${value}}"' 'text=${text/foo/$1}' 'echo "${text//"${match}"/<b>${value}</b>}"' \
                'echo "${text/#\$HOME/${HOME}}"' 'echo "${map[a b]//\{X\}/${map[c]}}"' 'echo "${text// /${ cat file; }}"' \
                "echo \"\${text//'\${A}'/\${value}}\"" 'echo "${text//\//${value}}"' 'echo "${text//${pattern}/${value}}"'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        _writeLintFixture "replacement.sh" "myFunc() { ${line}; }" > /dev/null
        assertContains "unquoted expansion in a replacement" "${ runLint "${lintTestProject}" 2>&1; }" "must be found: ${line}"
    done
    for line in 'echo "${text//foo/"${value}"}"' 'text=${text/foo/"$1"}' 'echo "${text//"${match}"/<b>"${value}"</b>}"' \
                'echo "${text//${pattern}/}"' 'echo "${text//${pattern}}"' 'echo "${text//foo/bar} ${value}"' \
                'echo "${text%%/*}/${value}"' 'echo "${text:-/a/${value}}"' 'echo "${text#*/}/x/${value}"' \
                'echo "${dir}/a/${value}"' 'echo "${text//foo/\$5}"' 'echo "${text//foo/$#$?}"' "echo '\${text//foo/\${value}}'"; do
        rm -f "${lintTestRoot}"/lib/*.sh
        _writeLintFixture "replacement.sh" "myFunc() { ${line}; }" > /dev/null
        [[ ${ runLint "${lintTestProject}" 2>&1; } != *"unquoted expansion in a replacement"* ]] || fail "must be allowed: ${line}"
    done
}

source rayvn.up 'rayvn/core' 'rayvn/lint' 'rayvn/test'
main "$@"
