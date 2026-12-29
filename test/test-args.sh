#!/usr/bin/env bash

main() {
    init "$@"


    # Generated parser tests
    testGenParser
    testGenParserAliases
    testGenParserBoolConversion
    testGenParserWildcard
    testGenParserEmptySpec
    testGenParserTypeRejection
    testGenParserRequired
    testGenParserEnum
    testGenParserSuggestedValues
    testGenParserCustomTypeMap
    testGenParserEndOfOptions
    testGenParserEqualsValue
    testGenParserEmptyValue
    testGenParserUnknownOption
    testGenParserDashWords
    testGenParserShortOnlyOption
    testGenParserDefaults
    testGenParserMultipleAliases
    testGenParserExclusionGroups
    testGenParserVariadicOption
    testGenParserRepeatableOption
    testGenParserDashedNames
    testGenParserVersionType
    testGenCliParser
    testGenCliTwoWordCommands
    testGenCliCommonOptions
    testGenCliUsage
    testGenCliUsageExtraSection
    testGenCliNamedMissingArgMessages
    testGenParserFailRoutesToUsage
    testGenParserFailFallback
    testUpdateParser
    testUpdateParserExtraSectionEndingInParen
    testUpdateParserCheck
    testUpdateParserCompletions
    testParseArgsWithSpec

    # Performance benchmark
    benchmarkParsers
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
}

# ──────────────────────────────────────────────────────────────────────────────
# Generated parser tests
# ──────────────────────────────────────────────────────────────────────────────

testGenParser() {
    local spec=("--name|-n:str" "--force|-f" "--count:+int" "bool" "*")
    evalGeneratedParser spec

    declare -A expectedOptions=(['count']="29" ['force']="1" ['name']="Bob")
    declare -a expectedArgs=("1" "foo" "bar")

    parseArgs -f --name Bob --count 29 true foo bar
    assertExpectedParse expectedOptions expectedArgs
}

testGenParserAliases() {
    local spec=("--name|-n:str" "--force|-f" "--count|-c:+int")
    evalGeneratedParser spec

    declare -A expectedOptions=(['name']="Bob" ['force']="1" ['count']="5")
    declare -a expectedArgs=()
    parseArgs -n Bob -f -c 5
    assertExpectedParse expectedOptions expectedArgs
}

testGenParserBoolConversion() {
    local spec=("--verbose|-v:bool")
    evalGeneratedParser spec

    declare -A expected
    declare -a noArgs=()

    expected=(['verbose']="1"); parseArgs --verbose true; assertExpectedParse expected noArgs
    expected=(['verbose']="0"); parseArgs --verbose false; assertExpectedParse expected noArgs
    expected=(['verbose']="1"); parseArgs --verbose 1; assertExpectedParse expected noArgs
    expected=(['verbose']="0"); parseArgs -v 0; assertExpectedParse expected noArgs
}

testGenParserWildcard() {
    local spec=("*")
    evalGeneratedParser spec

    declare -A expectedOptions=()
    declare -a expectedArgs=("foo" "bar" "baz")
    parseArgs foo bar baz
    assertExpectedParse expectedOptions expectedArgs
}

testGenParserEmptySpec() {
    local spec=()
    evalGeneratedParser spec
    assertGenParseFailsWith "unknown argument: foo" foo
}

testGenParserTypeRejection() {
    local spec

    spec=("--count:+int")
    evalGeneratedParser spec
    assertGenParseFailsWith "must be a positive integer" --count -5
    assertGenParseFailsWith "must be a positive integer" --count abc

    spec=("--n:int")
    evalGeneratedParser spec
    assertGenParseFailsWith "must be a positive or negative integer" --n 3.14

    spec=("--name:str")
    evalGeneratedParser spec
    assertGenParseFailsWith "missing value for --name" --name
    assertGenParseFailsWith "unknown option: --bad" --name foo --bad

    spec=("str")
    evalGeneratedParser spec
    assertGenParseFailsWith "unknown argument: bar" foo bar

    spec=("--flag:bool")
    evalGeneratedParser spec
    assertGenParseFailsWith "must be boolean" --flag maybe

    spec=("--name:str" "--force|-f")
    evalGeneratedParser spec
    assertGenParseFailsWith "missing value for --name" --name --force
}

testGenParserRequired() {
    local spec

    spec=("str")
    evalGeneratedParser spec
    assertGenParseFailsWith "missing required argument"
    parseArgs foo
    declare -A expectedOptions=()
    declare -a expectedArgs=("foo")
    assertExpectedParse expectedOptions expectedArgs

    spec=("str" "str")
    evalGeneratedParser spec
    assertGenParseFailsWith "missing required arguments: expected at least 2" onlyOne

    spec=("str?")
    evalGeneratedParser spec
    parseArgs
    expectedArgs=()
    assertExpectedParse expectedOptions expectedArgs

    spec=("str" "*")
    evalGeneratedParser spec
    assertGenParseFailsWith "missing required argument"
    parseArgs foo bar
    expectedArgs=("foo" "bar")
    assertExpectedParse expectedOptions expectedArgs
}

testGenParserEnum() {
    local spec

    # Positional enum
    spec=("audit|update")
    evalGeneratedParser spec
    declare -A expectedOptions=()
    declare -a expectedArgs=("audit")
    parseArgs audit
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "must be one of: audit|update" bogus

    # Option enum
    spec=("--mode:fast|slow")
    evalGeneratedParser spec
    expectedOptions=(['mode']="slow")
    expectedArgs=()
    parseArgs --mode slow
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "must be one of: fast|slow" --mode medium

    # Several of the words, as the spec has them, are not one of them: not for an option, a positional, a list or a default

    assertGenParseFailsWith "must be one of: fast|slow" --mode 'fast|slow'
    assertGenParseFailsWith "must be one of: fast|slow" --mode='fast|slow'
    spec=("a|b|c")
    evalGeneratedParser spec
    assertGenParseFailsWith "must be one of: a|b|c" 'a|b'
    assertGenParseFailsWith "must be one of: a|b|c" -- 'b|c'
    spec=("--var:a|b|c*")
    evalGeneratedParser spec
    assertGenParseFailsWith "must be one of: a|b|c" --var a 'b|c'
    spec=("--mode:a|b|c=a|b")
    local err; err="${ ( generateParser rayvn spec ) 2>&1; }" && fail "a default of several words must be refused"
    assertContains "must be one of: a|b|c" "${err}"
}

# Suggested values (a|b|...) allow any value, for positionals, options and defaults

testGenParserSuggestedValues() {
    local spec
    spec=("project|script|..." "--kind:lib|bin|...=widget")
    evalGeneratedParser spec
    declare -A expectedOptions=(['kind']="widget")
    declare -a expectedArgs=("backup-source")
    parseArgs backup-source
    assertExpectedParse expectedOptions expectedArgs

    expectedOptions=(['kind']="gadget")
    expectedArgs=("project")
    parseArgs --kind gadget project
    assertExpectedParse expectedOptions expectedArgs
    parseArgs --kind=gadget project
    assertExpectedParse expectedOptions expectedArgs

    # Repeatable and variadic options too

    spec=("--rep|-r:a|b|...+" "--var:x|y|...*")
    evalGeneratedParser spec
    parseArgs -r zz -r a --var m n
    assertEqual "${_optListRep[*]}" "zz a" "repeatable suggested values"
    assertEqual "${_optListVar[*]}" "m n" "variadic suggested values"
}

testGenParserCustomTypeMap() {
    declare -Ar _genCustomTypeMap=(['str4']=_assertMinStringLength4 ['str']='*' ['int']=assertInt
                                   ['+int']=assertPositiveInt ['bool']=assertBool
                                   ['file']=assertFile ['dir']=assertDirectory)
    local argsTypeMap=_genCustomTypeMap
    local spec=("--name|-n:str4" "--force|-f" "str4")
    evalGeneratedParser spec

    # Custom checker must be embedded in the generated code for both option and positional
    assertGenParseFailsWith "must be 4 characters or longer" --name bar good
    assertGenParseFailsWith "must be 4 characters or longer" --name good bar

    declare -A expectedOptions=(['name']="barf" ['force']="1")
    declare -a expectedArgs=("good")
    parseArgs -f --name barf good
    assertExpectedParse expectedOptions expectedArgs
}

testGenParserEndOfOptions() {
    local spec

    # Wildcard: everything after -- is positional, even option-like values
    spec=("--force|-f" "*")
    evalGeneratedParser spec
    declare -A expectedOptions=(['force']="1")
    declare -a expectedArgs=("--force" "-x" "foo")
    parseArgs -f -- --force -x foo
    assertExpectedParse expectedOptions expectedArgs

    # Typed positionals: checks still apply after --
    spec=("--force|-f" "+int")
    evalGeneratedParser spec
    expectedOptions=()
    expectedArgs=("42")
    parseArgs -- 42
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "must be a positive integer" -- abc
    assertGenParseFailsWith "unknown argument" -- 42 extra

    # No positionals allowed: anything after -- is unknown
    spec=("--force|-f")
    evalGeneratedParser spec
    assertGenParseFailsWith "unknown argument: foo" -- foo
    expectedOptions=(['force']="1")
    expectedArgs=()
    parseArgs -f --
    assertExpectedParse expectedOptions expectedArgs
}

testGenParserEqualsValue() {
    local spec=("--name|-n:str" "--count:+int" "--mode:fast|slow" "--verbose:bool" "--force|-f")
    evalGeneratedParser spec

    declare -A expectedOptions=(['name']="Bob" ['count']="29" ['mode']="fast" ['verbose']="0")
    declare -a expectedArgs=()
    parseArgs --name=Bob --count=29 --mode=fast --verbose=false
    assertExpectedParse expectedOptions expectedArgs

    # Option-like values are unambiguous in = form
    expectedOptions=(['name']="--weird")
    parseArgs --name=--weird
    assertExpectedParse expectedOptions expectedArgs

    # Type checks, empty values, and flags with values are rejected
    assertGenParseFailsWith "must be a positive integer" --count=abc
    assertGenParseFailsWith "must be one of: fast|slow" --mode=medium
    assertGenParseFailsWith "missing value for --name" --name=
    assertGenParseFailsWith "does not accept a value" --force=1
}

# An option takes an empty value only if its type has a '?' suffix

testGenParserEmptyValue() {
    local spec=("--sep|-s:str?" "--name:str" "--tag|-t:str?+" "--kind:lib|bin|...?=lib" "--force|-f")
    evalGeneratedParser spec
    declare -A expectedOptions=(['sep']="" ['kind']="lib")
    declare -a expectedArgs=()
    local form
    for form in '--sep=' '--sep ' '-s '; do
        if [[ ${form} == *' ' ]]; then parseArgs "${form% }" ''; else parseArgs "${form}"; fi
        assertExpectedParse expectedOptions expectedArgs
        [[ -v _opts['sep'] ]] || fail "an empty --sep must be set"
    done
    expectedOptions=(['sep']="x" ['kind']="")
    parseArgs --sep x --kind=
    assertExpectedParse expectedOptions expectedArgs
    parseArgs -t a -t '' --tag=
    assertEqual "3:a::" "${#_optListTag[@]}:${_optListTag[0]}:${_optListTag[1]}:${_optListTag[2]}"

    # No value at all is still a missing one, as is an empty one for any other option

    assertGenParseFailsWith "missing value for --sep" --sep
    assertGenParseFailsWith "missing value for --sep" --sep --force
    assertGenParseFailsWith "missing value for --name" --name ''
    assertGenParseFailsWith "missing value for --name" --name=

    # Not for types that are checked

    local type err
    for type in +int file 'a|b'; do
        spec=("--opt:${type}?")
        err="${ ( generateParser rayvn spec ) 2>&1; }" && fail "${type} must not take a '?'"
        assertContains "only a type that is not checked" "${err}"
    done
}

# A mistyped option is never taken as a positional

testGenParserUnknownOption() {
    declare -A expectedOptions=()
    declare -a expectedArgs
    local spec specs=("*" "str *" "str str?" "")
    local words
    for words in "${specs[@]}"; do
        IFS=' ' read -ra spec <<< "--force|-f ${words}"
        evalGeneratedParser spec
        assertGenParseFailsWith "unknown option: --forse" --forse in.txt
        assertGenParseFailsWith "unknown option: --forse=1" --forse=1
        assertGenParseFailsWith "unknown option: -x" -x in.txt
        assertGenParseFailsWith "unknown option: -fx" -fx in.txt
        [[ -n ${words} ]] || continue
        assertGenParseFailsWith "unknown option: --forse" in.txt --forse
        for expectedArgs in '-' '-5' ''; do
            parseArgs "${expectedArgs[0]}"
            assertExpectedParse expectedOptions expectedArgs
        done
        expectedArgs=('--forse')
        parseArgs -- --forse
        assertExpectedParse expectedOptions expectedArgs
    done
    spec=("int")
    evalGeneratedParser spec
    expectedArgs=('-42')
    parseArgs -42
    assertExpectedParse expectedOptions expectedArgs
}

# A spec that ends in '-*' lets words with a single '-' through, but still not a mistyped long option

testGenParserDashWords() {
    local spec=("--force|-f" "str" "-*")
    evalGeneratedParser spec
    declare -A expectedOptions=(['force']="1")
    declare -a expectedArgs=("a" "-C" "dir" "-linux" "-")
    parseArgs a -C dir -f -linux -
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "unknown option: --forse" a --forse
    assertGenParseFailsWith "unknown option: --forse=1" --forse=1

    # Not for the next spec parsed

    spec=("*")
    evalGeneratedParser spec
    assertGenParseFailsWith "unknown option: -linux" -linux
}

testGenParserShortOnlyOption() {
    local spec=("-f" "-c:+int")
    evalGeneratedParser spec

    declare -A expectedOptions=(['f']="1" ['c']="5")
    declare -a expectedArgs=()
    parseArgs -f -c 5
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "must be a positive integer" -c abc
}

testGenParserDefaults() {
    local spec=("--count|-c:+int=5" "--mode:fast|slow=slow" "--verbose:bool=false" "--name:str")
    evalGeneratedParser spec

    # Unsupplied options arrive pre-populated (bool default converted to 0/1)
    declare -A expectedOptions=(['count']="5" ['mode']="slow" ['verbose']="0")
    declare -a expectedArgs=()
    parseArgs
    assertExpectedParse expectedOptions expectedArgs

    # Supplied values override defaults, in either form
    expectedOptions=(['count']="9" ['mode']="fast" ['verbose']="1")
    parseArgs -c 9 --mode=fast --verbose true
    assertExpectedParse expectedOptions expectedArgs

    # Invalid defaults are rejected at generation time
    local badSpec=("--mode:fast|slow=medium")
    local err; err=${ ( generateParser rayvn badSpec ) 2>&1; }
    assertContains "must be one of: fast|slow" "${err}"

    badSpec=("--force|-f=1")
    err=${ ( generateParser rayvn badSpec ) 2>&1; }
    assertContains "cannot have a default" "${err}"
}

testGenParserMultipleAliases() {
    local spec=("--name|--nm|-n|-N:str" "--force|--frc|-f")
    evalGeneratedParser spec

    declare -A expectedOptions=(['name']="Bob" ['force']="1")
    declare -a expectedArgs=()
    parseArgs -N Bob --frc
    assertExpectedParse expectedOptions expectedArgs

    # The = form works through any long alias; the first name provides the _opts key
    parseArgs --nm=Bob --force
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "does not accept a value" --frc=1
}

testGenParserExclusionGroups() {
    local spec err

    # A group of undeclared simple flags declares them and makes them exclusive
    spec=("[--fix|--ask]" "*")
    evalGeneratedParser spec
    declare -A expectedOptions=(['fix']="1")
    declare -a expectedArgs=("foo")
    parseArgs --fix foo
    assertExpectedParse expectedOptions expectedArgs
    assertGenParseFailsWith "at most one of --fix | --ask" --fix --ask

    # Members may reference declared options by any alias; typed options participate
    spec=("--fix|-f" "--mode:fast|slow" "[-f|--mode]")
    evalGeneratedParser spec
    assertGenParseFailsWith "at most one of --fix | --mode" -f --mode fast
    expectedOptions=(['mode']="fast")
    expectedArgs=()
    parseArgs --mode fast
    assertExpectedParse expectedOptions expectedArgs

    # Three-way group
    spec=("[--setup|--record|--publish]")
    evalGeneratedParser spec
    assertGenParseFailsWith "at most one of --setup | --record | --publish" --setup --publish
    expectedOptions=(['publish']="1")
    parseArgs --publish
    assertExpectedParse expectedOptions expectedArgs

    # The check is waived when --help is parsed
    spec=("[--fix|--ask]" "--help|-h")
    evalGeneratedParser spec
    parseArgs --fix --ask --help
    (( _opts['help'] )) || fail "help should be set"

    # A member with a default is rejected at generation time
    spec=("--mode:fast|slow=slow" "[--mode|--other]")
    err=${ ( generateParser rayvn spec ) 2>&1; }
    assertContains "cannot be in an exclusion group" "${err}"

    # Single-member groups are rejected
    spec=("[--fix]")
    err=${ ( generateParser rayvn spec ) 2>&1; }
    assertContains "must name at least two options" "${err}"
}

testGenParserVariadicOption() {
    local spec err

    # Basic consumption: greedily collects values, stopping at the next option-like token;
    # _opts still marks presence, the values land in a dedicated _optListName array
    spec=("--record:str*" "--force|-f")
    evalGeneratedParser spec
    declare -A expectedOptions=(['record']="1" ['force']="1")
    declare -a expectedArgs=()
    parseArgs --record id1 id2 --force
    assertExpectedParse expectedOptions expectedArgs
    assertEqual "${_optListRecord[*]}" "id1 id2" "variadic values"

    # Bare invocation: present, but with an empty list
    parseArgs --record
    assertEqual "${_opts['record']}" "1" "bare --record sets presence"
    assertEqual "${#_optListRecord[@]}" "0" "bare --record collects nothing"

    # The '=' form sets a single-element list
    parseArgs --record=onlyone
    assertEqual "${_optListRecord[*]}" "onlyone" "= form single value"

    # Resets on every parse, even when the option isn't supplied at all (no stale values
    # left over from a previous call)
    parseArgs --force
    assertEqual "${#_optListRecord[@]}" "0" "_optListRecord reset when --record absent"

    # An empty value is a missing one, unless the type has a '?' suffix
    assertGenParseFailsWith "missing value for --record" --record id1 ''
    assertGenParseFailsWith "missing value for --record" --record=
    spec=("--record:str?*")
    evalGeneratedParser spec
    parseArgs --record a '' b
    assertEqual "3:a::b" "${#_optListRecord[@]}:${_optListRecord[0]}:${_optListRecord[1]}:${_optListRecord[2]}"

    # Each value is type-checked, same as a scalar option
    spec=("--nums:int*")
    evalGeneratedParser spec
    parseArgs --nums 1 2 3
    assertEqual "${_optListNums[*]}" "1 2 3" "typed variadic values"
    assertGenParseFailsWith "must be a positive or negative integer" --nums 1 abc

    # Enum types work too
    spec=("--mode:fast|slow*")
    evalGeneratedParser spec
    parseArgs --mode fast slow
    assertEqual "${_optListMode[*]}" "fast slow" "enum variadic values"
    assertGenParseFailsWith "must be one of: fast|slow" --mode fast bogus

    # Dashes in the option name become underscores in the array's variable name
    spec=("--exclude-pattern:str*")
    evalGeneratedParser spec
    parseArgs --exclude-pattern a b
    assertEqual "${_optListExcludePattern[*]}" "a b" "dashed variadic option array name"

    # A variadic option cannot have a default
    spec=("--record:str*=x")
    err=${ ( generateParser rayvn spec ) 2>&1; }
    assertContains "cannot have a default value" "${err}"
}

testGenParserRepeatableOption() {
    local spec err

    # One value per occurrence, collected across occurrences; positionals are never consumed
    spec=("str?" "--recipient|-r:str+" "--force|-f")
    evalGeneratedParser spec
    declare -A expectedOptions=(['recipient']="1" ['force']="1")
    declare -a expectedArgs=("notes.txt")
    parseArgs -r a notes.txt --recipient b -f
    assertExpectedParse expectedOptions expectedArgs
    assertEqual "${_optListRecipient[*]}" "a b" "repeatable values"

    # The '=' form adds one value
    parseArgs --recipient=a --recipient=b
    assertEqual "${_optListRecipient[*]}" "a b" "= form values"

    # Resets on every parse, even when the option isn't supplied
    parseArgs notes.txt
    assertEqual "${#_optListRecipient[@]}" "0" "_optListRecipient reset when --recipient absent"
    assertEqual "${_opts['recipient']:-}" "" "absent repeatable option not marked present"

    # Each occurrence requires a value
    assertGenParseFailsWith "missing value for --recipient" -r
    assertGenParseFailsWith "missing value for --recipient" -r -f

    # Each value is type-checked
    spec=("--count:+int+")
    evalGeneratedParser spec
    parseArgs --count 3 --count 4
    assertEqual "${_optListCount[*]}" "3 4" "typed repeatable values"
    assertGenParseFailsWith "must be a positive integer" --count 3 --count x

    # A repeatable option cannot have a default
    spec=("--recipient:str+=x")
    err=${ ( generateParser rayvn spec ) 2>&1; }
    assertContains "cannot have a default value" "${err}"
}

testGenParserVersionType() {
    local spec=("version")
    evalGeneratedParser spec

    declare -A expectedOptions=()
    declare -a expectedArgs=("1.2.3")
    parseArgs 1.2.3
    assertExpectedParse expectedOptions expectedArgs

    expectedArgs=("1.2.3-alpha.1+build.5")
    parseArgs 1.2.3-alpha.1+build.5
    assertExpectedParse expectedOptions expectedArgs

    assertGenParseFailsWith "must be a semantic version" 1.2
    assertGenParseFailsWith "must be a semantic version" v1.2.3
    assertGenParseFailsWith "must be a semantic version" abc
}

testGenParserDashedNames() {
    # Dashed long names must produce distinct _opts keys ('no-compact', not 'compact')
    local spec=("--compact:str" "--no-compact" "--hash-file:str")
    evalGeneratedParser spec

    declare -A expectedOptions=(['compact']="a" ['no-compact']="1" ['hash-file']="b")
    declare -a expectedArgs=()
    parseArgs --compact a --no-compact --hash-file b
    assertExpectedParse expectedOptions expectedArgs
}

testGenCliParser() {
    declare -A cliSpec=(['list']='list(--verbose|-v *)' ['add']='add(--name|-n:str str)')
    local parser; parser="${ generateParser rayvn cliSpec; }"
    eval "${parser}"

    declare -F parseCommand > /dev/null || fail "parseCommand was not generated"
    declare -F parseListArgs > /dev/null || fail "parseListArgs was not generated"
    declare -F parseAddArgs > /dev/null || fail "parseAddArgs was not generated"

    # Define command handlers and dispatch

    local listCalled=0 addCalled=0
    listCmd() { listCalled=1; }
    listCmdUsage() { fail "listCmdUsage should not be called"; }
    addCmd() { addCalled=1; }
    addCmdUsage() { fail "addCmdUsage should not be called"; }

    parseCommand list --verbose foo bar
    (( listCalled )) || fail "listCmd was not called"
    declare -A expectedOptions=(['verbose']="1")
    declare -a expectedArgs=("foo" "bar")
    assertExpectedParse expectedOptions expectedArgs

    parseCommand add -n widget thing
    (( addCalled )) || fail "addCmd was not called"
    expectedOptions=(['name']="widget")
    expectedArgs=("thing")
    assertExpectedParse expectedOptions expectedArgs
}

testGenCliTwoWordCommands() {
    declare -A cliSpec=(
        ['docs audit']='docsAudit(--release --help|-h *)'
        ['docs update']='docsUpdate(--dry-run --help|-h *)'
        ['new | create']='new(str str --help|-h)'
    )
    declare -A argsCliDocs_=(
        ['docs audit']=$'Report missing/stale docs.\n  PROJECT...  Projects to audit.\n  --release  Exit 1 if missing.'
        ['docs update']=$'Generate or fix docs.\n  PROJECT...  Projects to update.\n  --dry-run  Print without writing.'
    )
    local parser; parser="${ generateParser rayvn cliSpec; }"
    eval "${parser}"

    declare -F docsCmdUsage > /dev/null || fail "docsCmdUsage (group overview) was not generated"

    declare -F parseCommand > /dev/null || fail "parseCommand was not generated"
    declare -F parseDocsAuditArgs > /dev/null || fail "parseDocsAuditArgs was not generated"
    declare -F parseDocsUpdateArgs > /dev/null || fail "parseDocsUpdateArgs was not generated"
    declare -F parseNewArgs > /dev/null || fail "parseNewArgs was not generated"

    local auditCalled=0 updateCalled=0 newCalled=0
    docsAuditCmd() { auditCalled=1; }
    docsAuditCmdUsage() { fail "docsAuditCmdUsage should not be called"; }
    docsUpdateCmd() { updateCalled=1; }
    docsUpdateCmdUsage() { fail "docsUpdateCmdUsage should not be called"; }
    newCmd() { newCalled=1; }
    newCmdUsage() { fail "newCmdUsage should not be called"; }

    # Two-word dispatch: "$1 $2" is matched literally and both words are shifted
    parseCommand docs audit --release proj1 proj2
    (( auditCalled )) || fail "docsAuditCmd was not called"
    declare -A expectedOptions=(['release']="1")
    declare -a expectedArgs=("proj1" "proj2")
    assertExpectedParse expectedOptions expectedArgs

    parseCommand docs update --dry-run
    (( updateCalled )) || fail "docsUpdateCmd was not called"
    expectedOptions=(['dry-run']="1")
    expectedArgs=()
    assertExpectedParse expectedOptions expectedArgs

    # Single-word (possibly aliased) commands are unaffected by two-word commands existing
    parseCommand create a b
    (( newCalled )) || fail "newCmd was not called"
    expectedOptions=()
    expectedArgs=("a" "b")
    assertExpectedParse expectedOptions expectedArgs

    # A bare or misspelled subcommand under a known two-word prefix routes to the group's
    # generated overview usage (docsCmdUsage), with a "requires a subcommand" error appended,
    # rather than a bare "unknown command: docs"
    usage() { echo "USAGE: $*"; bye "$@"; }
    local out
    out=${ ( parseCommand docs ) 2>&1; }
    assertContains "Subcommands:" "${out}"
    assertContains "audit" "${out}"
    assertContains "Report missing/stale docs." "${out}"
    assertContains "docs requires a subcommand: audit, update" "${out}"
    out=${ ( parseCommand docs bogus ) 2>&1; }
    assertContains "docs requires a subcommand: audit, update" "${out}"

    # -h/--help immediately after the prefix (the reported bug) shows the same overview
    # cleanly, with no "requires a subcommand" error
    out=${ ( parseCommand docs -h ) 2>&1; }
    assertContains "Subcommands:" "${out}"
    [[ "${out}" == *"requires a subcommand"* ]] && fail "docs -h should not show a 'requires a subcommand' error: ${out}"
    out=${ ( parseCommand docs --help ) 2>&1; }
    assertContains "Subcommands:" "${out}"
    [[ "${out}" == *"requires a subcommand"* ]] && fail "docs --help should not show a 'requires a subcommand' error: ${out}"

    out=${ ( parseCommand bogus ) 2>&1; }
    assertContains "unknown command: bogus" "${out}"
    unset -f usage
}

# The debug options are taken anywhere before a '--', not only before the command; help and version only first

testGenCliCommonOptions() {
    declare -A cliSpec=(['list']='list(--verbose|-v --help|-h *)')
    local parser; parser="${ generateParser rayvn cliSpec; }"
    eval "${parser}"
    listCmd() { echo "ARGS: ${_args[*]} VERBOSE: ${_opts['verbose']:-0}"; }
    listCmdUsage() { echo "LIST_USAGE"; }
    usage() { echo "USAGE: $*"; bye; }
    local tty; tty="${ makeTempFile; }"
    local out

    out=${ ( parseCommand list a --debug-tty "${tty}" b -v; echo "DEBUG: ${debugArgs[*]}" ) 2>&1; }
    assertContains "ARGS: a b VERBOSE: 1" "${out}" "debug options at the end, with a command option after them"
    assertContains "DEBUG: --debug-tty ${tty}" "${out}"
    out=${ ( parseCommand --debug-tty "${tty}" list a; echo "DEBUG: ${debugArgs[*]}" ) 2>&1; }
    assertContains "ARGS: a VERBOSE: 0" "${out}" "debug options first"
    assertContains "DEBUG: --debug-tty ${tty}" "${out}"
    out=${ ( parseCommand list a -- --debug-tty x; echo "DEBUG: ${debugArgs[*]:-none}" ) 2>&1; }
    assertContains "ARGS: a --debug-tty x" "${out}" "nothing after '--' is taken"
    assertContains "DEBUG: none" "${out}"
    out=${ ( parseCommand list a --debug-tty ) 2>&1; }
    assertContains "USAGE: missing value for --debug-tty" "${out}"
    out=${ ( parseCommand --debug-tty "${tty}" ) 2>&1; }
    assertContains "USAGE:" "${out}" "a command is required"
    out=${ ( parseCommand -v ) 2>&1; }
    assertContains "rayvn" "${out}" "version first"
    out=${ ( parseCommand list -h ) 2>&1; }
    assertContains "LIST_USAGE" "${out}" "help after the command is the command's"
    unset -f usage listCmd listCmdUsage
}

testGenCliUsage() {
    local dir; dir=${ makeTempDir; }
    local script="${dir}/usage.sh"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:cli usageSpec
declare -gA usageSpec=(
    # Scan things for problems.
    #   PROJECT...   Project names (default: current).
    #   --fix        Auto-fix problems.
    #   --ask        Prompt per file.
    ['lint']='lint([--fix|--ask] --help|-h *)'

    # Create a new thing (e.g. a file). Says "$HOME" when done.
    #   TYPE         One of a, b or c.
    #   NAME         The name to create.
    #   --repo|-r    Target repo.
    ['new']='new(a|b|c str --repo|-r:str=my/repo --help|-h)'

    # Rank things.
    #   --level  How hard.
    #   --mode   Which way.
    #   --shade  Which color.
    ['rank']='rank(--level:casual|motivated|professional|nation-state=casual --mode:up|down --shade:light|dark|... --help|-h)'

    # Show a thing.
    ['show-thing']='showThing(--help|-h)'

    # Talk.
    #   --loud   Loudly.
    #   --quiet  Quietly.
    ['talk']='talk(--loud|-l --quiet [--loud|--quiet] --help|-h)'

    # Take many options, so that the synopsis wraps.
    #   --alpha     A.
    #   --bravo     B.
    #   --charlie   C.
    #   --delta     D.
    #   --echo      E.
    #   --foxtrot   F.
    #   --golf-course  G.
    #   --hotel-room   H.
    ['wide']='wide(--alpha|-a:str --bravo|-b:str+ --charlie|-c:str --delta|-d:str+ --echo|-e:str --foxtrot|-f:str+ --golf-course|-g:str+ --hotel-room|-H:str+ --help|-h)'

    # rayvn:usage hand-written
    ['manual']='manual(--help|-h *)'
)
EOF
    updateParser "${script}" > /dev/null
    eval "${ gawk '/^ARGS_PARSER_BEGIN=/{f=1} f{print} /^ARGS_PARSER_END=/{f=0}' "${script}"; }"

    # Rendered output: synopsis, summary, aligned entries, default text, auto --help
    local out
    out=${ ( newCmdUsage ) 2>&1; }
    assertContains "new TYPE NAME [-r REPO]" "${out}" "the synopsis uses an option's short form"
    assertContains 'Create a new thing (e.g. a file). Says "$HOME" when done.' "${ stripAnsi "${out}"; }"
    assertInFile 'show bold "Create a new thing (e.g. a file)." literal "Says ' "${script}" # only the first sentence
    assertEqual 2 "${ _firstSentenceWords 'One (two.) Three. four'; }"
    assertEqual 4 "${ _firstSentenceWords 'One, i.e. two three'; }" "one without an end is all of it"
    assertContains "-r, --repo REPO" "${out}" "the option list shows the short form first"
    assertContains "(default: my/repo)" "${out}"
    assertContains "-h, --help" "${out}"

    # A long enum shows a placeholder and lists its alternatives; a short one stays inline
    out=${ ( rankCmdUsage ) 2>&1; }
    assertContains "rank [--level LEVEL] [--mode up|down]" "${out}" "options without a short form use the long one"
    assertContains "--level LEVEL" "${out}"
    assertContains "How hard. One of: casual, motivated, professional, nation-state." "${out}"
    assertContains "--mode up|down" "${out}"

    # Suggested values show a placeholder, and are given as examples, not as the only values allowed
    assertContains "[--shade SHADE]" "${out}"
    assertContains "Which color. For example: light, dark." "${out}"
    [[ ${out} != *'...'* ]] || fail "suggested values must not show their '...': ${out}"

    # An exclusion group shows its options' short forms, and they are not repeated elsewhere
    out=${ ( talkCmdUsage ) 2>&1; }
    assertContains "talk [-l | --quiet]" "${ stripAnsi "${out}"; }"
    [[ ${ stripAnsi "${out}"; } != *"] [-l]"* ]] || fail "a grouped option must not be repeated: ${out}"

    # The usage shows the command as typed, not the handler name
    out=${ ( showThingCmdUsage ) 2>&1; }
    assertContains "show-thing" "${ stripAnsi "${out}"; }" "usage must show the command name"
    [[ ${ stripAnsi "${out}"; } != *"showThing"* ]] || fail "usage must not show the handler name: ${out}"

    # A wrapped synopsis never breaks inside a bracketed group
    out=${ ( wideCmdUsage ) 2>&1; }
    local -a synopsisLines; mapfile -t synopsisLines < <(gsed -n '/Usage:/,/^$/p' <<< "${ stripAnsi "${out}"; }" | gsed '/^$/d')
    (( ${#synopsisLines[@]} > 1 )) || fail "the wide synopsis must wrap: ${out}"
    local synopsisLine opens closes
    for synopsisLine in "${synopsisLines[@]}"; do
        opens="${synopsisLine//[^\[]/}"; closes="${synopsisLine//[^\]]/}"
        assertEqual "${#opens}" "${#closes}" "synopsis line must not split a group: '${synopsisLine}'"
    done

    out=${ ( lintCmdUsage ) 2>&1; }
    assertContains "lint [PROJECT...] [--fix | --ask]" "${out}"
    assertContains "Auto-fix problems." "${out}"

    # The 'rayvn:usage hand-written' marker suppresses generation
    grep -q 'manualCmdUsage()' "${script}" && fail "usage function should not be generated for hand-written marker"

    # The Extra hook is called when defined
    lintCmdUsageExtra() { echo "EXTRA CONTENT"; }
    out=${ ( lintCmdUsage ) 2>&1; }
    assertContains "EXTRA CONTENT" "${out}"
    unset -f lintCmdUsageExtra

    # Doc validation errors at generation time
    declare -A argsCliDocs_
    declare -A errSpec=(['list']='list(--verbose --help|-h)')
    local err

    argsCliDocs_=(['list']=$'Summary.\n  --bogus  Nope.')
    err=${ ( generateParser rayvn errSpec ) 2>&1; }
    assertContains "unknown option '--bogus'" "${err}"

    argsCliDocs_=(['list']=$'Summary.')
    err=${ ( generateParser rayvn errSpec ) 2>&1; }
    assertContains "is not documented" "${err}"

    declare -A posSpec=(['add']='add(str --help|-h)')
    argsCliDocs_=(['add']=$'Summary.')
    err=${ ( generateParser rayvn posSpec ) 2>&1; }
    assertContains "must name all 1 positional" "${err}"
}

testGenCliUsageExtraSection() {
    local dir; dir=${ makeTempDir; }
    local script="${dir}/extra.sh"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:cli extraSpec
declare -gA extraSpec=(
    # Re-record casts.
    #   ID...    Cast IDs to re-record; all if omitted.
    #   --force  Overwrite without confirmation.
    #
    # Record markup (in any .md file):
    #
    #   <!-- record id="NAME" cmd="COMMAND" -->
    #   {% include asciinema.html id="NAME" %}
    #
    #   id=   Cast identifier.
    #   cmd=  Command to record.
    ['rec']='rec(--force --help|-h *)'
)
EOF
    updateParser "${script}" > /dev/null
    eval "${ gawk '/^ARGS_PARSER_BEGIN=/{f=1} f{print} /^ARGS_PARSER_END=/{f=0}' "${script}"; }"

    local out
    out=${ ( recCmdUsage ) 2>&1; }

    # Structured part unaffected: still validated/rendered as before
    assertContains "rec [ID...] [--force]" "${out}"
    assertContains "Cast IDs to re-record; all if omitted." "${out}"

    # Extra part: echoed verbatim, blank lines preserved, no wrapping applied even though
    # a line here exceeds the normal usage width
    assertContains "Record markup (in any .md file):" "${out}"
    assertContains '<!-- record id="NAME" cmd="COMMAND" -->' "${out}"
    assertContains "id=   Cast identifier." "${out}"

    # No trailing blank line leaking in from doc-block extraction/splitting (regression
    # check for the bash <<< always-appends-a-newline quirk)
    local lastLine="${out##*$'\n'}"
    [[ -n "${lastLine}" ]] || fail "trailing blank line leaked into generated usage output"

    # The runtime CmdUsageExtra hook still works alongside the spec-driven extra section
    recCmdUsageExtra() { echo "HOOK CONTENT"; }
    out=${ ( recCmdUsage ) 2>&1; }
    assertContains "Record markup" "${out}"
    assertContains "HOOK CONTENT" "${out}"
    unset -f recCmdUsageExtra
}

testGenCliNamedMissingArgMessages() {
    local dir; dir=${ makeTempDir; }
    local script="${dir}/named.sh"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:cli namedSpec
declare -gA namedSpec=(
    # Single required positional.
    #   SCRIPT  Single required positional.
    ['one']='one(file --help|-h)'

    # Two required positionals.
    #   TYPE  First of two required positionals.
    #   NAME  Second of two required positionals.
    ['two']='two(str str --help|-h)'
)
EOF
    updateParser "${script}" > /dev/null
    eval "${ gawk '/^ARGS_PARSER_BEGIN=/{f=1} f{print} /^ARGS_PARSER_END=/{f=0}' "${script}"; }"

    oneCmd() { :; }
    twoCmd() { :; }

    local out
    out=${ ( parseCommand one ) 2>&1; }
    assertContains "missing required argument: SCRIPT" "${out}"

    out=${ ( parseCommand two ) 2>&1; }
    assertContains "missing required arguments: TYPE NAME" "${out}"

    out=${ ( parseCommand two first ) 2>&1; }
    assertContains "missing required argument: NAME" "${out}"

    # Standalone argument-spec parsers have no doc-derived names, so the message stays generic
    local spec=("str" "str")
    evalGeneratedParser spec
    local err; err=${ ( parseArgs ) 2>&1; }
    assertContains "missing required arguments: expected at least 2" "${err}"
}

testGenParserFailRoutesToUsage() {
    declare -A cliSpec=(['rel']='rel(version --help|-h)')
    local parser; parser="${ generateParser rayvn cliSpec; }"
    eval "${parser}"

    local relCalled=0
    relCmd() { relCalled=1; }
    relCmdUsage() { echo "USAGE_MARKER"; echo "rayvn rel VERSION"; bye "$@"; }

    # Missing required positional routes to the command's usage, not a bare fail
    local out
    out=${ ( parseCommand rel ) 2>&1; }
    assertContains "USAGE_MARKER" "${out}"
    assertContains "missing required argument" "${out}"

    # A type-check failure (the 'version' type calls assertVersion, a shared core.sh
    # function that calls fail() itself) also routes — the hook lives in fail(), so it
    # catches this without any special-casing in the generator
    out=${ ( parseCommand rel abc ) 2>&1; }
    assertContains "USAGE_MARKER" "${out}"
    assertContains "must be a semantic version" "${out}"

    (( relCalled == 0 )) || fail "relCmd should not have been called on a parse failure"

    # A successful parse must restore _failHandler, not leave it set for unrelated
    # later fail() calls in the command's own body
    parseCommand rel 1.2.3
    (( relCalled )) || fail "relCmd was not called on successful parse"
    [[ -z "${_failHandler}" ]] || fail "_failHandler leaked after a successful parse: '${_failHandler}'"

    # Standalone argument-spec parsers route to the script's own usage() if one is defined
    local spec=("str")
    evalGeneratedParser spec
    usage() { echo "TOP_USAGE_MARKER"; bye "$@"; }
    out=${ ( parseArgs ) 2>&1; }
    assertContains "TOP_USAGE_MARKER" "${out}"
    assertContains "missing required argument" "${out}"
    unset -f usage
}

testGenParserFailFallback() {
    # Without a usage() function defined, standalone parsers fall back to the default
    # fail() behavior (a bare error) rather than crashing on an undefined function call
    local spec=("str")
    evalGeneratedParser spec
    unset -f usage 2> /dev/null
    local err
    err=${ ( parseArgs ) 2>&1; }
    assertContains "missing required argument" "${err}"
    [[ "${err}" != *"command not found"* ]] || fail "calling undefined usage() crashed: ${err}"
}

testUpdateParser() {
    local dir; dir=${ makeTempDir; }
    local script="${dir}/example.sh"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:args exampleSpec example
declare -a exampleSpec=("--name|-n:str" "--force|-f" "+int")

main() { parseExampleArgs "$@"; }
EOF

    # Initial generation inserts a marked block after the spec

    updateParser "${script}" > /dev/null
    grep -q '^ARGS_PARSER_BEGIN=' "${script}" || fail "ARGS_PARSER_BEGIN marker not found"
    grep -q '^ARGS_PARSER_END=' "${script}" || fail "ARGS_PARSER_END marker not found"
    grep -q 'parseExampleArgs()' "${script}" || fail "generated parseExampleArgs() not found"

    # Regeneration must replace the block, not duplicate it

    updateParser "${script}" > /dev/null
    local count; count=${ grep -c '^ARGS_PARSER_BEGIN=' "${script}"; }
    (( count == 1 )) || fail "expected 1 ARGS_PARSER_BEGIN marker after regen, got ${count}"
    count=${ grep -c 'parseExampleArgs()' "${script}"; }
    (( count == 1 )) || fail "expected 1 parseExampleArgs() after regen, got ${count}"

    # Generated parser must work

    local block; block=${ gawk '/^ARGS_PARSER_BEGIN=/{f=1} f{print} /^ARGS_PARSER_END=/{f=0}' "${script}"; }
    eval "${block}"
    declare -A expectedOptions=(['name']="Bob" ['force']="1")
    declare -a expectedArgs=("42")
    parseExampleArgs -f --name Bob 42
    assertExpectedParse expectedOptions expectedArgs
}

testUpdateParserExtraSectionEndingInParen() {
    # A doc-block extra-section line quoting example code that ends in ')' (e.g.
    # 'parseCommand()') must not be mistaken for the cliSpec array's own closing paren —
    # regression test for a spec-extraction bug the blank-line extra-section feature exposed
    local dir; dir=${ makeTempDir; }
    local script="${dir}/paren.sh"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:cli parenSpec
declare -gA parenSpec=(
    # Do a thing.
    #   --force  Skip confirmation.
    #
    # Example code:
    #
    #   someFunction()
    ['thing']='thing(--force --help|-h)'
)
EOF
    updateParser "${script}" > /dev/null
    grep -q "\['thing'\]=" "${script}" || fail "array entry was truncated by the extraction bug"
    grep -q '^)$' "${script}" || fail "array closing paren missing after extraction"

    eval "${ gawk '/^ARGS_PARSER_BEGIN=/{f=1} f{print} /^ARGS_PARSER_END=/{f=0}' "${script}"; }"
    thingCmd() { :; }
    declare -A expectedOptions=(['force']="1")
    declare -a expectedArgs=()
    parseCommand thing --force
    assertExpectedParse expectedOptions expectedArgs

    local out; out=${ ( thingCmdUsage ) 2>&1; }
    assertContains "someFunction()" "${out}"
}

testUpdateParserCheck() {
    local dir; dir=${ makeTempDir; }
    local script="${dir}/checked.sh"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:args checkedSpec checked
declare -a checkedSpec=("--name|-n:str" "str?")

main() { parseCheckedArgs "$@"; }
EOF

    # Missing block reports drift
    ( updateParser --check "${script}" ) > /dev/null 2>&1 && fail "check should fail with no parser block"

    # Freshly generated block is in sync
    updateParser "${script}" > /dev/null
    ( updateParser --check "${script}" ) > /dev/null 2>&1 || fail "check should pass on fresh block"

    # Editing the spec makes the block stale
    gsed -i 's/--name|-n:str/--name|-n:str --force|-f/' "${script}"
    ( updateParser --check "${script}" ) > /dev/null 2>&1 && fail "check should fail on stale block"

    # Regeneration restores sync
    updateParser "${script}" > /dev/null
    ( updateParser --check "${script}" ) > /dev/null 2>&1 || fail "check should pass after regen"
}

# No existing test exercises completions-file generation at all: testUpdateParser and
# testUpdateParserCheck use rayvn:args scripts with no rayvn.pkg above them, so
# _argsDetectProjectRoot never resolves and the completions path is skipped even for bash.
# This test gives updateParser a real project root so both completions/<project>.bash and
# completions/<project>.zsh get generated and checked, covering that gap for both shells.
testUpdateParserCompletions() {
    local dir; dir=${ makeTempDir; }
    echo "projectName='compproj'" > "${dir}/rayvn.pkg"
    local script="${dir}/bin/compproj"
    ensureDir "${dir}/bin"
    cat > "${script}" << 'EOF'
#!/usr/bin/env bash

# rayvn:cli compprojSpec
declare -gA compprojSpec=(
    # Scan things for problems.
    #   PROJECT...  Project names (default: current).
    #   --fix       Auto-fix problems.
    ['lint']='lint(--fix --help|-h *)'

    # Make a thing.
    #   TYPE    What to make.
    #   --kind  Its kind.
    #   --dir   A suggestion that is also a type's name.
    ['make']='make(project|script|... --kind:lib|bin|... --dir:dir|... --help|-h)'
)
EOF
    updateParser "${script}" > /dev/null

    local bashFile="${dir}/completions/compproj.bash"
    local zshFile="${dir}/completions/compproj.zsh"
    [[ -f "${bashFile}" ]] || fail "bash completions file was not generated"
    [[ -f "${zshFile}" ]] || fail "zsh completions file was not generated"
    assertContains "complete -F" "${ cat "${bashFile}"; }"
    assertContains "#compdef compproj" "${ cat "${zshFile}"; }"
    assertContains "Auto-fix problems." "${ cat "${zshFile}"; }"

    # Suggested values complete as an enum's do, without their '...'
    assertContains 'compgen -W "project script"' "${ cat "${bashFile}"; }"
    assertContains 'compgen -W "lib bin"' "${ cat "${bashFile}"; }"
    assertContains '(project script)' "${ cat "${zshFile}"; }"
    assertContains '(lib bin)' "${ cat "${zshFile}"; }"

    # A single suggestion completes as itself, not as the type it happens to name
    assertContains '--dir) COMPREPLY=($(compgen -W "dir"' "${ cat "${bashFile}"; }"
    assertContains ':dir:(dir)' "${ cat "${zshFile}"; }"
    local completions; completions="${ cat "${bashFile}" "${zshFile}"; }"
    [[ ${completions} != *'script ...'* && ${completions} != *'bin ...'* && ${completions} != *'|...'* ]] ||
        fail "completions must not offer '...'"

    # Freshly generated completions are in sync
    ( updateParser --check "${script}" ) > /dev/null 2>&1 || fail "check should pass on fresh completions"

    # A hand-edited (or merely stale) completions file is caught by --check even though the
    # parser block and spec are untouched — drift detection compares each file independently
    echo "# stale" > "${zshFile}"
    ( updateParser --check "${script}" ) > /dev/null 2>&1 && fail "check should fail on stale zsh completions"

    # Regeneration restores sync
    updateParser "${script}" > /dev/null
    ( updateParser --check "${script}" ) > /dev/null 2>&1 || fail "check should pass after regen"
}

testParseArgsWithSpec() {
    local spec=("--name|-n:str" "--force|-f" "audit|update" "str?")

    declare -A expectedOptions=(['name']="Bob" ['force']="1")
    declare -a expectedArgs=("audit" "x")
    parseArgsWithSpec spec -f --name Bob audit x
    assertExpectedParse expectedOptions expectedArgs

    # Enum, required, and unknown arg checks all apply
    assertGenParseFailsWith "must be one of: audit|update" bogus
    local err
    err=${ ( parseArgsWithSpec spec ) 2>&1; }
    assertContains "missing required argument" "${err}"
    err=${ ( parseArgsWithSpec spec audit x y ) 2>&1; }
    assertContains "unknown argument: y" "${err}"
}

# ──────────────────────────────────────────────────────────────────────────────
# Performance benchmark
# ──────────────────────────────────────────────────────────────────────────────

benchmarkParsers() {
    local spec=("--name|-n:str" "--force|-f" "--count|-c:+int" "bool" "*")
    evalGeneratedParser spec

    local iterations=500
    local args=(--force --name Bob --count 29 true foo bar)

    echo
    echo "=== Parser Performance Benchmark ==="
    echo
    benchmark _benchWithSpec  ${iterations} "generate+parse" "${args[@]}"
    benchmark parseArgs       ${iterations} "generated"      "${args[@]}"
    benchmark _benchHandCoded ${iterations} "hand-coded"     "${args[@]}"
    echo
}

_benchWithSpec() {
    local spec=("--name|-n:str" "--force|-f" "--count|-c:+int" "bool" "*")
    parseArgsWithSpec spec "$@"
}

_benchHandCoded() {
    _opts=()
    _args=()
    local argIndex=0 value
    while (( $# )); do
        case "$1" in
            --name | -n) [[ -z "$2" ]] && fail "missing value for --name"; _opts+=(['name']="$2"); shift 2 ;;
            --force | -f) _opts+=(['force']="1"); shift ;;
            --count | -c) [[ -z "$2" ]] && fail "missing value for --count"; assertPositiveInt "$2"; _opts+=(['count']="$2"); shift 2 ;;
            *)
                value="$1"
                if (( argIndex == 0 )); then
                    assertBool "${value}"
                    booleanAsInteger "${value}" value
                fi
                _args+=("${value}")
                (( argIndex++ ))
                shift
                ;;
        esac
    done
}

# ──────────────────────────────────────────────────────────────────────────────
# Helpers
# ──────────────────────────────────────────────────────────────────────────────

evalGeneratedParser() {
    local parser; parser="${ generateParser rayvn $1; }"
    eval "${parser}"
}

assertGenParseFailsWith() {
    local expectedError="$1"
    shift
    local err
    err=${ ( parseArgs "$@" ) 2>&1; }
    [[ -n "${err}" ]] || fail "parse should have failed but produced no error"
    assertContains "${expectedError}" "${err}"
}

assertExpectedParse() {
    local -n expectedOptionsRef="$1"
    local -n expectedArgsRef="$2"
    local option i

    (( ${#_opts[@]} == ${#expectedOptionsRef[@]} )) || \
        fail "expected ${#expectedOptionsRef[@]} options, got ${#_opts[@]}: ${ declare -p _opts; }"

    (( ${#_args[@]} == ${#expectedArgsRef[@]} )) || \
        fail "expected ${#expectedArgsRef[@]} args, got ${#_args[@]}: ${ declare -p _args; }"

    for option in "${!expectedOptionsRef[@]}"; do
        local expectedValue=${expectedOptionsRef["${option}"]}
        local value=${_opts["${option}"]}
        assertEqual "${value}" "${expectedValue}" "option '${option}': expected '${expectedValue}', got '${value}'"
    done

    for (( i = 0; i < ${#expectedArgsRef[@]}; i++ )); do
        local expectedValue=${expectedArgsRef[i]}
        local value=${_args[i]}
        assertEqual "${value}" "${expectedValue}" "argument '${i}': expected '${expectedValue}', got '${value}'"
    done
}

_assertMinStringLength4() {
    (( ${#1} > 3 )) || fail "$1 must be 4 characters or longer"
}

source rayvn.up 'rayvn/test' 'rayvn/args'
main "$@"
