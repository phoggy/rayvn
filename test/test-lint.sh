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
    testLintKeepsCommandSubOfFunction
    testLintSingleFile
    testLintUnregisteredProject
    testLintDetectsImplicitGlobal
    testLintDetectsImplicitLoopGlobal
    testLintAllowsDeclareGlobal
    testLintAllowsLocalVar
    testLintAllowsPrivateFunction
    testLintAllowsInitFunction
    testLintAllowsPathAssignment
    testLintKnowsPlusFlags
    testLintImplicitGlobalLintOk
    testLintAllowsMultipleDeclareGlobals
    testLintTrailingCommentApostrophe
    testLintCommandSubstitutionApostrophe
    testLintDetectsShadowedFunction
    testLintDetectsExpansionsInDoubleQuotes
    testLintAllowsLiteralExpansions
    testLintDetectsUnquotedReplacement
    testLintDetectsNameClashes
    testLintAllowsClashFreeNames
    testLintFollowsQuoting
    testLintIgnoresText
    testLintEmptyFile
    testLintDetectsAfterBlock
    testLintDetectsUnclosedSkip
    testLintFixesOnlyCode
    testLintKeepsWhatIsNotSafeToFix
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

# lint-skip-start (fixtures)
# In ${ ...; }, what a function does to its shell would reach the caller, so --fix leaves it, and says why

testLintKeepsCommandSubOfFunction() {
    local text file after output out; out="${ makeTempFile; }"
    local functions=$'inDir() { cd / && pwd; }\ndies() { exit 3; }\n'
    for text in 'x=$(inDir)' 'x=$(dies) || echo handled' 'x=$( ls | inDir )' 'x=$(true && inDir)' 'x=$(if inDir; then ls; fi)' \
                'x=$(ls "$(inDir)")' 'x=$("${cmd}" a)' 'x=$(${cmd})' 'x=`inDir`' 'x=$(! inDir)' 'x=$( { inDir; } )' \
                'x=$(ls "${ inDir; }")' 'x=$(makeTempDir)' 'x=$(> /dev/null inDir)' 'x=$(2>&1 inDir)' 'x=$(time -p inDir)' \
                $'x=$(\'inDir\')' 'x=$("inDir")' 'x=$(\inDir)' 'x=$(in.dir)' \
                'x=$(inDir>/dev/null)' 'x=$(inDir</dev/null)' 'x=$(2> "${log}" inDir)' 'x=$(ls 2>&1 | inDir)' \
                'x=$(&> /dev/null inDir)' 'x=$(cat <(inDir))'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        file="${ _writeLintFixture "function.sh" "${functions}"$'in.dir() { cd /; }\nmyFunc() {\n    local x cmd=ls\n    '"${text}"$'\n}'; }"
        runLint --fix "${lintTestProject}" > "${out}" 2>&1 && fail "must be reported: ${text}"
        output="${ stripAnsi "${ cat "${out}"; }"; }"
        readFile "${file}" after
        [[ ${after} != *'x=${'* && ${after// /} == *"${text// /}"* ]] || # a space may be added, after a < or >
            fail "must be left as it is: ${text}: ${after}"
        assertContains 'by hand: it runs, or may run, a function' "${output}" "for: ${text}"
    done
    for text in 'x=$(ls inDir)' 'x=$(echo "a; inDir")' "x=\$(echo 'a | inDir')" 'x=$(ls "$x" inDir | wc -l)' 'x=$(echo "${x}" "$x")'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        file="${ _writeLintFixture "function.sh" "${functions}"$'myFunc() {\n    local x\n    '"${text}"$'\n}'; }"
        runLint --fix "${lintTestProject}" > "${out}" 2>&1 || fail "must be fixed: ${text}: ${ cat "${out}"; }"
        assertInFile 'x=${ ' "${file}"
    done

    # One from a file that it sources is not known, so only what is known to be a command is converted

    rm -f "${lintTestRoot}"/lib/*.sh
    file="${ _writeLintFixture "function.sh" $'myFunc() {\n    local x\n    source "$1/helpers.sh"\n    x=$(ls 2>&1 | wc -l)\n    x=$(inRoot)\n    x=$(inRoot>/dev/null)\n}'; }"
    runLint --fix "${lintTestProject}" > "${out}" 2>&1 && fail "must be reported"
    assertInFile 'x=${ ls 2>&1 | wc -l; }' "${file}"
    assertInFile 'x=$(inRoot>' "${file}"
    assertInFile 'x=$(inRoot)' "${file}"
}
# lint-skip-end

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

# A declaration may take an attribute away, e.g. local +x, so that the variable is never exported

testLintKnowsPlusFlags() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "plus-flags.sh" 'publicFunc() {
    local +x secret other=1
    secret="hello"
    other=2
    sharedVar=3
}
_init_plus() {
    declare -g +x sharedVar=
}' > /dev/null
    assertTrue "runLint knows variables declared with +x" runLint "${lintTestProject}" 2> /dev/null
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

# A public library function that takes a variable's name must not have a local that a caller's could be named as.

testLintDetectsNameClashes() {
    local body bodies=() output i
    for body in 'local value="$1"; local -n myFuncRef=$2; myFuncRef="${value}"' 'local -n resultRef=$1; resultRef=1' \
                'local value_="$1"; local -n valueRef_="$2"; local i; for i in 1 2; do valueRef_+=$i; done' \
                'local name_="$1" count; local -n myFuncRef="${name_}"; myFuncRef=${count}' \
                'local name="$1"; echo "${!name}"' 'local -n myFuncRef=${1:-foo}; local -a words=(a b)' \
                'local a_="${ echo "x y"; }" b; local -n myFuncRef=$1; myFuncRef="${a_}${b}"' \
                'local name line; for name in "$@"; do local -n itemRef_=${name}; line=1; done' \
                'local value=1; local -n myFuncRef; myFuncRef=$1' 'local value=1; local -n myFuncRef="${1:?a name}"' \
                'local value=1; printf -v "$1" %s "${value}"' 'local name="$1"; IFS= read -r "${name}"' \
                'local name="$1"; [[ -v ${name} ]]' 'local name="$1"; echo "${ declare -p "${name}"; }"'; do
        bodies+=("${body}")
    done
    output="${ _lintBodies "${bodies[@]}"; }"
    for (( i = 0; i < ${#bodies[@]}; i++ )); do
        assertContains "line $(( i * 3 + 3 ))  a caller's variable could have" "${output}" "must be found: ${bodies[${i}]}"
    done
}

# Lints a library with a function for each body, on the third line and every third one after it. In a body, myFunc stands
# for the function's name. Args: body...

_lintBodies() {
    local body name text='' i=0
    for body in "$@"; do
        name="myFunc$(( i++ ))x"
        text+="${name}() {"$'\n'"    ${body//myFunc/"${name}"}"$'\n'"}"$'\n'
    done
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "clash.sh" "${text}" > /dev/null
    runLint "${lintTestProject}" 2>&1
}

testLintAllowsClashFreeNames() {
    local body bodies=() output
    for body in 'local -n myFuncRef=$2; myFuncRef="${| _myFunc "$1"; }"' 'local value="$1"; echo "${value}"' \
                'local value_="$1" i_ words_=(a b); local -n itemsRef_=$2; itemsRef_=("${value_}")' \
                'local value="$1"; local -n globalRef="_${value}Count"; echo "${globalRef}"' \
                'local -n myFuncRef=$1; local IFS=:; myFuncRef="$*"' 'local -n myFuncRef=$1; declare -g myGlobal=1' \
                'local -n myFuncRef=$1; local seen=1 # lint-ok' \
                'local -n myFuncRef=$1; fail "no local copy of it"' 'local dir="$1"; printf -v dir %s "${dir}"' \
                'local text="$1"; [[ -n ${text} ]] && grep -v "${text}" /dev/null' 'local fd="$1" line; read -r -u "${fd}" line'; do
        bodies+=("${body}")
    done
    output="${ _lintBodies "${bodies[@]}"; }"
    [[ ${output} != *"caller's variable could have"* ]] || fail "must be allowed: ${output}"

    # Private functions, and scripts, are not checked

    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "clash.sh" $'_myFunc() {\n    local value=$1; local -n resultRef=$2; resultRef="${value}"\n}' > /dev/null
    [[ ${ runLint "${lintTestProject}" 2>&1; } != *"caller's variable could have"* ]] || fail "a private function must be allowed"

    # Nor one that follows a function on one line, but a function with a space after its name is, and a continued line

    _writeLintFixture "clash.sh" $'foo() { local -n fooRef=$1; fooRef=1; }\n_bar() {\n    local value="$1"\n}\nbar() {\n    local value="$1"\n}' > /dev/null
    [[ ${ runLint "${lintTestProject}" 2>&1; } != *"caller's variable could have"* ]] || fail "a function after one on one line must be allowed"
    _writeLintFixture "clash.sh" $'foo () {\n    local -n fooRef=$1; local value=1\n}\nbar() {\n    local a_ \\\n        value\n    local -n barRef=$1\n}' > /dev/null
    local output; output="${ runLint "${lintTestProject}" 2>&1; }"
    assertContains "line 3  a caller's variable" "${output}" "a space before () must not matter"
    assertContains "line 6  a caller's variable" "${output}" "a continued line must be read"
}

# Sets the numbers of the lines that lint finds something in. Args: text resultVar

_findingLines() {
    local text_="$1" line_
    local -n linesRef_=$2
    linesRef_=''
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "scan.sh" "${text_}" > /dev/null
    while read -r line_; do linesRef_+="${line_} "; done < <(runLint "${lintTestProject}" 2>&1 | gsed -nE 's/^ +line ([0-9]+) .*/\1/p' | sort -nu)
}

# What follows any of these must still be checked

# lint-skip-start (fixtures)
testLintFollowsQuoting() {
    local text lines
    for text in $'cat << EOF\nDon\'t panic\nEOF' $'cat << \'E F\'\nDon\'t "$(\nE F' $'cat <<- EOF\n\tDon\'t\n\tEOF' \
                $'cat << A << \\B\nDon\'t\nA\nIt\'s ${\nB' $'local s=$\'it\\\'s\'\n:\n:' $'echo "# lint-skip-start"\n:\n:' \
                $'echo "${1//\'"\'/x}"\n:\n:' $'echo "${1:-\'}\'}"\n:\n:' $'echo "a\nit\'s\nb"' $'echo $(( 1 << 2 ))\n:\n:' \
                $'echo "${ case x in x) echo "it\'s" ;; esac; }"\n:\n:' $'[[ $1 =~ (\'|\\") ]]\n:\n:' $'echo "`echo "it\'s"`" # lint-ok\n:\n:' \
                $'a[n<<1]=5\n:\n:' $'if((x<<2)); then # lint-ok\n:\nfi' $'x=$[1<<2]\n:\n:' \
                $'cat <<EOF | gawk \'{\n  print "it" }\'\nDon\'t }\nEOF' $'cat <<EOF \\\n    > x\nDon\'t\nEOF' \
                $'echo "`echo \\"it\'s\\"`" # lint-ok\n:\n:' $'x=${ git log --grep case; }\n:\n:' \
                $'x="$(git log --grep case)" # lint-ok\n:\n:' $'x="$(cat <<EOF # lint-ok\nDon\'t\nEOF\n)"'; do
        text=$'myFunc() {\n'"${text}"$'\n}\nnext() {\n    [ -f x ]\n}'
        [[ ${text} == *$'=~ (\'|'* ]] && text="${text/"('|"/"('|'|"}"
        bash -n <<< "${text}" || fail "not valid: ${text}"
        _findingLines "${text}" lines
        assertEqual "${ grep -nF '[ -f x ]' <<< "${text}" | cut -d: -f1 | { read -r n; echo "$(( n + 1 )) "; }; }" "${lines}" "for: ${text}"
    done
}

# Whatever is in an empty file, it is not what is in the one before

testLintEmptyFile() {
    rm -f "${lintTestRoot}"/lib/*.sh
    _writeLintFixture "a.sh" 'myFunc() { [ -f x ]; }' > /dev/null
    : > "${lintTestRoot}/lib/b.sh"
    assertContains '1 issue found' "${ stripAnsi "${ runLint "${lintTestProject}" 2>&1; }"; }"
    rm -f "${lintTestRoot}"/lib/*.sh
    echo 'set -e' > "${lintTestRoot}/lib/a.sh"
    runLint --fix "${lintTestProject}" > /dev/null 2>&1 || fail "a file may be empty once fixed"
    assertEqual 'a.sh' "${ ls "${lintTestRoot}/lib"; }"
}

testLintIgnoresText() {
    local text lines
    for text in $'cat << \'EOF\'\n<p>Total: $total (see [ 1 ]) `x` >y</p>\n    count=5\n}\nEOF\n' '[[ $1 =~ ^(a|(b))$ ]]' \
                '(( (1+(2)) > 1 ))' '(( $# < 3 && 1<2 )) # was: [ $foo ] >x' 'echo "a >b [ c ] ((d))"' '[[ $1 == [[:blank:]] ]]' \
                'echo ${1//>/<} ${#1}' 'echo $$ && ls >& /dev/null && ls >| /dev/null' '[[ ${map[a[0]]} == b ]]'; do
        _findingLines $'myFunc() {\n    '"${text}"$'\n}' lines
        assertEqual '' "${lines}" "for: ${text}"
    done
}

testLintDetectsAfterBlock() {
    local lines
    _findingLines $'myFunc() {\n    [[ -n $1 ]] && {\n        echo set\n    }\n    leaked=5\n}' lines
    assertEqual '6 ' "${lines}"
    _findingLines $'myFunc() {\n    local x\n    x="${ echo "\n    }"; }"\n    leaked=5\n}' lines
    assertEqual '6 ' "${lines}"
}

testLintDetectsUnclosedSkip() {
    local lines
    _findingLines $'one() { :; }\n# lint-skip-start\nmyFunc() { [ -f x ]; }' lines
    assertEqual '3 ' "${lines}"
}

# Only the code may change, not text on the same line

testLintFixesOnlyCode() {
    local file before after i
    local cases=(
        'for((i=0;i<3;i++)); do if((i)); then ls; fi; done'                'for(( i=0;i<3;i++ )); do if(( i )); then ls; fi; done'
        $'echo $line | gawk \'{ print $NF }\''                            $'echo ${line} | gawk \'{ print $NF }\''
        'ls >/dev/null || fail "expected <name>=<value>, e.g. a->b"'       'ls > /dev/null || fail "expected <name>=<value>, e.g. a->b"'
        '((1>0)) && [[ $1 =~ ^(a|(b))$ ]]'                                 '(( 1>0 )) && [[ $1 =~ ^(a|(b))$ ]]'
        '[[ ${x} ]] && echo "[[ ${x} ]] ${2}"'                             '[[ -n ${x} ]] && echo "[[ ${x} ]] $2"'
        'readarray -t x < <(echo "readarray")'                             'mapfile -t x < <(echo "readarray")'
        $'echo "$(ls "$1")" \'$(ls)\' `ls`'                               $'echo "${ ls "$1"; }" \'$(ls)\' ${ ls; }'
        'ls &>>x 2>>"${y}" <<<z'                                           'ls &>> x 2>> "${y}" <<< z'
        'local foo="${ ls "a b"; }" # local foo="${ ls; }"'                'local foo; foo=${ ls "a b"; } # local foo="${ ls; }"'
        'local foo="${ ls; } ${ ls; }" || fail'                            'local foo; foo="${ ls; } ${ ls; }" || fail'
        $'cat << EOF\n$(ls) ${1} $foo \\$foo it\'s >x\nEOF'                $'cat << EOF\n${ ls; } $1 ${foo} \\$foo it\'s >x\nEOF'
    )
    for (( i = 0; i < ${#cases[@]}; i += 2 )); do
        rm -f "${lintTestRoot}"/lib/*.sh
        file="${ _writeLintFixture "fix.sh" $'myFunc() {\n'"${cases[i]}"$'\n}'; }"
        chmod 700 "${file}"
        runLint --fix "${lintTestProject}" > /dev/null 2>&1
        readFile "${file}" after
        assertEqual $'#!/usr/bin/env bash\nmyFunc() {\n'"${cases[i + 1]}"$'\n}' "${after}" "fixing: ${cases[i]}"
        [[ -x ${file} ]] || fail "the file's permissions must be kept"
    done
}

testLintKeepsWhatIsNotSafeToFix() {
    local text file after output
    for text in 'local -r host="${ echo x; }"' 'local first="${ echo 1; }" second=2' 'local -n fooRef=${ echo x; }' \
                'local name="${ echo "${name}"; }"' $'true &&\n    local x=${ ls; }' $'local x=${ ls\n}' 'set -e; echo hi' \
                $'false &&\n    set -e' 'local x; x="$(cd /; ls)"' $'local x; x=$(\nls)' 'local x; x="$(for f in 1 2; do ls; done)"'; do
        rm -f "${lintTestRoot}"/lib/*.sh
        text=$'#!/usr/bin/env bash\nmyFunc() {\n'"${text}"$'\n}'
        file="${ _writeLintFixture "keep.sh" ''; }"
        echo "${text}" > "${file}"
        output="${ stripAnsi "${ runLint "${lintTestProject}" 2>&1; }"; }"
        assertContains '1 issue found' "${output}" "must be found: ${text}"
        assertContains 'hand editing' "${output}" "must not be offered: ${text}"
        runLint --fix "${lintTestProject}" > /dev/null 2>&1
        readFile "${file}" after
        assertEqual "${text}" "${after}" "must be left as it is"
    done
}
# lint-skip-end

source rayvn.up 'rayvn/core' 'rayvn/lint' 'rayvn/test'
main "$@"
