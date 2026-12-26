#!/usr/bin/env bash

main() {
    init "$@"

    testHashStrings
    testGenerateDescriptionFromName
    testWrapCodeInBackticks
    testRenderDocMarkdownSummary
    testRenderDocMarkdownArgs
    testRenderDocMarkdownArgsWithMetavar
    testRenderDocMarkdownExample
    testRenderDocMarkdownNotes
    testRenderDocMarkdownUsage
    testFlushDocSectionArgsKnownType
    testFlushDocSectionArgsUnknownType
    testFlushDocSectionUsagePipes
    testFlushDocSectionArgsEnumType
    testTableCellText
    testLibFileNames
    testFlushDocSectionContinuationLines
    testIsDocType
    testFindInvalidDocEntries
    testFlushDocSectionPathAndEnumTypes
    testFlushDocSectionExample
    testFlushDocSectionNotes
    testSyncSharedPagesFiles
    testRefreshProjectCliPage
    testViewHelp
    testJekyllOutput
    testOpenSite
    testAddFunctionTables
    testLibraryAudience
    testHomeCategoryIntros
    testSitesIndex
    testLibraryDescriptionStopsAtNotes
    testRunPagesHook
    testIndexKeepsStaleDocs
    testCompactIndexSkipsStubs
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
}

# ============================================================================
# _hashStrings
# ============================================================================

testHashStrings() {
    local -a strings=('hello' 'hello' 'world' '' $'two\nlines\n') hashes=()
    _hashStrings strings hashes

    assertEqual 5 "${#hashes[@]}" "one hash per string"
    assertEqual "${hashes[0]}" "${hashes[1]}" "same input produces same hash"
    assertNotEqual "${hashes[0]}" "${hashes[2]}" "different input produces different hash"
    assertEqual 16 "${#hashes[0]}" "hash is 16 hex chars"

    # The first 16 hex digits of the SHA-256 digest, as stored in existing hash files

    assertEqual '2cf24dba5fb0a30e' "${hashes[0]}" "hash of 'hello'"
    assertEqual 'e3b0c44298fc1c14' "${hashes[3]}" "hash of the empty string"
    assertEqual "${ printf 'two\nlines\n' | shasum -a 256 | cut -c1-16; }" "${hashes[4]}" "trailing newlines are kept"
}

# ============================================================================
# _generateDescriptionFromName
# ============================================================================

testGenerateDescriptionFromName() {
    local result

    result=${ _generateDescriptionFromName 'assertSomething'; }
    assertContains 'assertion' "${result}" "assert* → assertion description"

    result=${ _generateDescriptionFromName 'ensureDir'; }
    assertContains 'ensure' "${result}" "ensure* → ensure description"

    result=${ _generateDescriptionFromName 'getConfig'; }
    assertContains 'retrieve' "${result}" "get* → retrieve description"

    result=${ _generateDescriptionFromName 'isEnabled'; }
    assertContains 'boolean' "${result}" "is* → boolean description"

    result=${ _generateDescriptionFromName 'makeTempFile'; }
    assertContains 'create' "${result}" "make* → create description"

    result=${ _generateDescriptionFromName 'unknownFunc'; }
    assertContains 'utility' "${result}" "unknown prefix → utility function"
}

# ============================================================================
# _wrapCodeInBackticks
# ============================================================================

testWrapCodeInBackticks() {
    local result

    result=${ _wrapCodeInBackticks 'plain text no code'; }
    assertEqual 'plain text no code' "${result}" "plain text unchanged"

    result=${ _wrapCodeInBackticks 'Use ${myVar} here'; }
    assertContains '`${myVar}`' "${result}" "wraps \${var} in backticks"

    result=${ _wrapCodeInBackticks 'call myFunc() to do it'; }
    assertContains '`myFunc()`' "${result}" "wraps func() in backticks"

    result=${ _wrapCodeInBackticks 'run ${a} and ${b}, then ${a} again with $(cmd) and f() then g()'; }
    assertEqual 'run `${a}` and `${b}`, then `${a}` again with `$(cmd)` and `f()` then `g()`' "${result}" \
        "wraps every match, including repeats"
}

# ============================================================================
# _renderDocMarkdown — full doc string integration tests
# ============================================================================

testRenderDocMarkdownSummary() {
    local doc=$'◇ Do something useful.\n  Optional extra line.'
    local result; result=${ _renderDocMarkdown "${doc}"; }

    assertContains 'Do something useful.' "${result}" "summary line rendered"
}

testRenderDocMarkdownArgs() {
    local doc=$'◇ My func.\n· ARGS\n\n  name (string)  The name.\n  count (int)    How many.'
    local result; result=${ _renderDocMarkdown "${doc}"; }

    assertContains '*args*' "${result}" "Args section header rendered"
    assertContains '`name` *(string)*' "${result}" "name arg with type rendered"
    assertContains '`count` *(int)*' "${result}" "count arg with type rendered"
    assertContains 'The name.' "${result}" "arg description included"
}

testRenderDocMarkdownArgsWithMetavar() {
    local doc=$'◇ My func.\n· ARGS\n\n  --error MSG (string)  The error message.'
    local result; result=${ _renderDocMarkdown "${doc}"; }

    assertContains '`--error MSG` *(string)*' "${result}" "flag with metavar rendered in args column"
    assertContains 'The error message.' "${result}" "description in description column"
}

testRenderDocMarkdownExample() {
    local doc=$'◇ My func.\n· EXAMPLE\n\n  myFunc arg1 arg2\n  myFunc --flag'
    local result; result=${ _renderDocMarkdown "${doc}"; }

    assertContains '```bash' "${result}" "example opens code fence"
    assertContains 'myFunc arg1 arg2' "${result}" "example content included"
    assertContains '```' "${result}" "example closes code fence"
}

testRenderDocMarkdownNotes() {
    local doc=$'◇ My func.\n· NOTES\n\n  - First note.\n  - Second note.'
    local result; result=${ _renderDocMarkdown "${doc}"; }

    assertContains '*notes*' "${result}" "Notes section header rendered"
    assertContains '- First note.' "${result}" "note items rendered as plain markdown"
    # Notes should NOT be in a code fence
    [[ "${result}" != *'```'* ]] || fail "Notes should not be wrapped in code fence"
}

testRenderDocMarkdownUsage() {
    local doc=$'◇ My func.\n· USAGE\n\n  myFunc [OPTIONS] NAME\n\n  --flag  Enable the flag.\n  NAME (string)  The name.'
    local result; result=${ _renderDocMarkdown "${doc}"; }

    assertContains '`myFunc [OPTIONS] NAME`' "${result}" "usage signature rendered"
    assertContains 'usage-signature' "${result}" "usage-signature CSS class applied"
    assertContains 'usage-table' "${result}" "usage-table CSS class applied"
    assertContains '`NAME` *(string)*' "${result}" "typed param rendered in usage table"
}

# ============================================================================
# _flushDocSection — direct section tests
# ============================================================================

testFlushDocSectionArgsKnownType() {
    local -a lines=('  myArg (string)  The argument.')
    local -a out=()
    _flushDocSection ARGS lines out

    local joined="${out[*]}"
    assertContains '`myArg` *(string)*' "${joined}" "arg with known type rendered with type annotation"
    assertContains 'The argument.' "${joined}" "arg description included"
    assertContains 'args-table' "${joined}" "args-table CSS class applied"
}

testFlushDocSectionArgsUnknownType() {
    local -a lines=('  myArg someWord  The argument.')
    local -a out=()
    _flushDocSection ARGS lines out

    local joined="${out[*]}"
    assertContains '`myArg`' "${joined}" "arg name rendered"
    assertContains 'someWord  The argument.' "${joined}" "unknown type treated as description"
}

# A '|' must not end a table cell: other forms of the call signature become code, and other text is escaped.

testFlushDocSectionUsagePipes() {
    local -a lines=('  encrypt [INPUT | -v NAME] (-r RECIPIENT)... [-o PATH]' '  encrypt [INPUT | -v NAME] --passphrase [-o PATH]'
                    '  -o, --output PATH  Write to PATH, or - for standard output.')
    local -a out=()
    _flushDocSection USAGE lines out

    local joined="${out[*]}"
    assertContains '| `encrypt` | `[INPUT | -v NAME] --passphrase [-o PATH]` |' "${joined}" "another usage form must be code"
    assertContains '| `-o, --output PATH` | Write to PATH, or - for standard output. |' "${joined}" "short and long option names must share a cell"
}

testFlushDocSectionArgsEnumType() {
    local -a lines=("  [useCase] ('account'|'file')  What it protects.")
    local -a out=()
    _flushDocSection ARGS lines out

    assertContains "| \`[useCase]\` *('account'\\|'file')* | What it protects. |" "${out[*]}" "an enum type's '|' must be escaped"
}

# Wrapped descriptions (lines starting with whitespace) continue the previous row, in both usage and args tables.

testFlushDocSectionContinuationLines() {
    local -a lines=('  myFunc [-o PATH]' '  -o, --output PATH  Write the result to PATH. Any existing file' '                     will be overwritten.')
    local -a out=()
    _flushDocSection USAGE lines out
    assertContains '| `-o, --output PATH` | Write the result to PATH. Any existing file will be overwritten. |' "${out[*]}"

    lines=('  name (string)  The name, which' '                 can be long.')
    out=()
    _flushDocSection ARGS lines out
    assertContains '| `name` *(string)* | The name, which can be long. |' "${out[*]}"
}

testIsDocType() {
    local type
    for type in string int bool file dir exe stringRef intRef arrayRef mapRef fnRef "'a'|'b'" "'account'|'file'|'other'"; do
        assertTrue "${type} must be a doc type" _isDocType "${type}"
    done
    for type in flag args 'string...' path "'a'" "a|b" ''; do
        assertFalse "'${type}' must not be a doc type" _isDocType "${type}"
    done
}

testFindInvalidDocEntries() {
    local file; file=${ makeTempFile; }
    cat > "${file}" << 'EOF'
# ◇ Do things.
#
# · ARGS
#
#   name (string)      The name.
#   path (path)        Not a type.
#
# · USAGE
#
#   things [--count N] [--all] [-q] name
#
#   -a, --all          A long form in the signature.
#   -q, --quiet        A short form in the signature, which is fine.
#   --count N (count)  Not a type either.
#   [-v] (bool)        A bracketed option.
#   [name] (string)    An optional positional, which is fine.
#   mode ('a'|'b')     An enum.

things() {
    : # (string)  outside a doc comment is ignored
}
EOF
    local -a found=(); mapfile -t found < <(_findInvalidDocEntries "${file}" | sort -t: -k1,1 -k2,2n)
    assertEqual 4 "${#found[@]}" "four problems: ${found[*]}"
    assertEqual "${file}:6:unknown type (path)" "${found[0]}"
    assertEqual "${file}:10:long option form in signature (--all, use -a)" "${found[1]}"
    assertEqual "${file}:14:unknown type (count)" "${found[2]}"
    assertEqual "${file}:15:bracketed option ([-v])" "${found[3]}"
}

testFlushDocSectionPathAndEnumTypes() {
    local -a lines=('  script (exe)  The script.' '  dir (dir)  The directory.' "  mode ('a'|'b')  The mode.")
    local -a out=()
    _flushDocSection ARGS lines out
    local joined="${out[*]}"
    assertContains '| `script` *(exe)* | The script. |' "${joined}"
    assertContains '| `dir` *(dir)* | The directory. |' "${joined}"
    assertContains "| \`mode\` *('a'\\|'b')* | The mode. |" "${joined}"
}

testTableCellText() {
    assertEqual 'Use `--armor` or `-a` (default: `-o`).' "${ _tableCellText 'Use --armor or -a (default: -o).'; }"
    assertEqual 'a \| b and `c|d`' "${ _tableCellText 'a | b and `c|d`'; }"
    assertEqual 'x-ray and well-known' "${ _tableCellText 'x-ray and well-known'; }"
    assertEqual '`-a` and `-a` again, [`--b`], (`-c`)' "${ _tableCellText '-a and -a again, [--b], (-c)'; }"
    assertEqual 'see `--x` or `-y`, not a--b' "${ _tableCellText 'see `--x` or -y, not a--b'; }"
}

testLibFileNames() {
    local projectName libraryName
    _libFileNames /path/to/valt/lib/keys.sh projectName libraryName
    assertEqual 'valt' "${projectName}"
    assertEqual 'keys' "${libraryName}"
}

testFlushDocSectionExample() {
    local -a lines=('' '  myFunc arg1' '' '  myFunc arg2' '')
    local -a out=()
    _flushDocSection EXAMPLE lines out

    local joined="${out[*]}"
    assertContains '```bash' "${joined}" "code fence opened"
    assertContains 'myFunc arg1' "${joined}" "first example line included"
    assertContains 'myFunc arg2' "${joined}" "second example line included"
    assertContains '```' "${joined}" "code fence closed"
}

testFlushDocSectionNotes() {
    local -a lines=('  - First note.' '  - Second note.')
    local -a out=()
    _flushDocSection NOTES lines out

    local joined="${out[*]}"
    assertContains '- First note.' "${joined}" "first note rendered"
    assertContains '- Second note.' "${joined}" "second note rendered"
    [[ "${joined}" != *'```'* ]] || fail "Notes should not produce code fence"
}

# ============================================================================
# _syncSharedPagesFiles
# ============================================================================

testSyncSharedPagesFiles() {
    local site; site=${ makeTempDir; }
    local sharedDir="${rayvnHome}/etc/pages"
    local output; output=${ _syncSharedPagesFiles "${site}"; }
    assertContains "Created _sass/custom/custom.scss" "${output}"
    assertEqual '' "${ diff -r "${sharedDir}" "${site}"; }" "every shared file must be copied"
    [[ -w "${site}/_includes/head_custom.html" ]] || fail "copies must be writable, even from a read-only source (e.g. the Nix store)"

    output=${ _syncSharedPagesFiles "${site}"; }
    assertEqual '' "${output}" "an up to date site must not be changed"

    echo 'edited by hand' >> "${site}/_includes/head_custom.html"
    echo 'site specific' > "${site}/_includes/site_only.html"
    output=${ _syncSharedPagesFiles "${site}"; }
    assertEqual "Updated _includes/head_custom.html" "${output}"
    assertEqual '' "${ diff "${sharedDir}/_includes/head_custom.html" "${site}/_includes/head_custom.html"; }" "a changed copy must be restored"
    assertEqual 'site specific' "${ cat "${site}/_includes/site_only.html"; }" "site-specific files must be left alone"
}

# ============================================================================
# _showJekyllOutput, _showViewHelp
# ============================================================================

testViewHelp() {
    assertContains 'browser reloads by itself' "${ _showViewHelp 3; }"
    local output; output="${ _showViewHelp 0; }"
    assertContains 'reload the page in your browser' "${output}"
    assertContains 'then run it again' "${output}"
}

testJekyllOutput() {
    local input output expected
    input=$'Configuration file: x\n Incremental build: disabled. Enable with --incremental\n      Generating... \n'
    input+=$'LiveReload address: http://127.0.0.1:35729\n    Server address: http://127.0.0.1:4000/demo/\n'
    input+=$'  Server running... press ctrl-c to stop.\n      Regenerating: a\\b [x]\nlast'
    output="${ ( _showJekyllOutput 1 0 ) <<< "${input}"; }"
    output="${ stripAnsi "${output}"; }"
    expected=$'Configuration file: x\n      Generating... \n    Server address: http://127.0.0.1:4000/demo/\n'
    expected+=$'  Server running... press ctrl-c to stop.\n\nTo see your changes\n'
    assertEqual "${expected}" "${output:0:${#expected}}"
    assertContains $'\n      Regenerating: a\\b [x]\nlast' "${output}" "the rest must be shown as it is"

    # The site is opened once the server is ready, unless told not to

    local dir; dir="${ makeTempDir; }"
    serve() { echo "${input}"; sleep "$1"; } # as Jekyll, which goes on until it is stopped
    ( _openSite() { echo "$1" > "${dir}/opened"; }; _showJekyllOutput 1 0 < <(serve 1) ) > /dev/null
    assertFileDoesNotExist "${dir}/opened"
    ( _openSite() { echo "$1" > "${dir}/opened"; }; _showJekyllOutput 1 1 < <(serve 2) ) > /dev/null
    assertEqual 'http://127.0.0.1:4000/demo/' "${ cat "${dir}/opened"; }"

    # It must not be opened once the server has ended, e.g. if macOS was asking for permission until then

    rm "${dir}/opened"
    ( _openSite() { echo > "${dir}/started"; bash -c 'sleep 2'; echo > "${dir}/opened"; }
        _showJekyllOutput 1 1 < <(serve 1) ) > /dev/null
    assertFile "${dir}/started"
    sleep 2
    assertFileDoesNotExist "${dir}/opened"
}

# A tab that shows the site is used again if the browser can be asked, and otherwise a new one is opened. Uses stand-ins
# for osascript and openUrl, so that nothing is opened.

testOpenSite() {
    local dir; dir="${ makeTempDir; }"
    local prefs="${dir}/home/Library/Preferences/com.apple.LaunchServices"
    mkdir -p "${prefs}" || fail
    openIt() { # Args: status of osascript
        : > "${dir}/log"
        (
            local HOME="${dir}/home" status=$1
            canOpenUrls() { return 0; }
            openUrl() { echo "new $1" >> "${dir}/log"; }
            osascript() { cat > "${dir}/script"; echo "ask $2" >> "${dir}/log"; return "${status}"; }
            _openSite http://127.0.0.1:4000/demo/
        ) || fail
        tr '\n' ' ' < "${dir}/log"
    }
    local url='http://127.0.0.1:4000/demo/'
    if (( ! onMacOS )); then
        assertEqual "new ${url} " "${ openIt 0; }"
        return 0
    fi
    setBrowser() {
        printf '{"LSHandlers":[{"LSHandlerURLScheme":"http","LSHandlerRoleAll":"%s"}]}' "$1" > "${dir}/prefs.json"
        plutil -convert binary1 -o "${prefs}/com.apple.launchservices.secure.plist" "${dir}/prefs.json" || fail
    }
    assertEqual "ask ${url} " "${ openIt 0; }"
    assertContains 'com.apple.safari' "${ cat "${dir}/script"; }" "it is Safari if none was chosen"
    setBrowser com.google.Chrome
    assertEqual "ask ${url} " "${ openIt 0; }" "a tab that has it must be used"
    assertContains 'com.google.chrome' "${ cat "${dir}/script"; }"
    assertEqual 'reload set' "${ gawk '/reload t|set index of w/ { print $1 }' "${dir}/script" | tr '\n' ' ' | gsed 's/ $//'; }" \
        "it must reload the tab before the windows change places, or another is reloaded"
    assertEqual "ask ${url} new ${url} " "${ openIt 1; }" "a new tab must be opened if there is none"
    setBrowser org.mozilla.firefox
    assertEqual "new ${url} " "${ openIt 0; }" "a browser that cannot be asked must open a new tab"
}

# ============================================================================
# _refreshProjectCliPage
# ============================================================================

# Help blocks are refreshed, the rest of the page kept, commands in the cliSpec that are missing added under Other
# Commands (before Recovery), and the help run with a temporary home, so that it shows no local settings

testRefreshProjectCliPage() {
    local root; root=${ makeTempDir; }
    mkdir -p "${root}/bin" || fail
    cat > "${root}/bin/demo" <<'DEMO'
#!/usr/bin/env bash
declare -gA cliSpec=(
    ['go']='go(--help|-h)'
    ['stop']='stop(--help|-h)'
)
case "$1" in
    --help) echo; echo "Usage: demo COMMAND (home ${HOME}, user ${USER})"; echo; echo Commands; echo; echo '    go    Go now.'; echo '    stop  Stop.'; echo ;;
    go) echo "Usage: demo go" ;;
    stop) echo "Usage: demo stop" ;;
esac
DEMO
    chmod +x "${root}/bin/demo" || fail
    declare -gA _rayvnProjects["demo::project"]="${root}"
    local page="${root}/cli.md"
    printf '%s\n' '# demo CLI' '' 'Written by hand.' '' '## Usage' '' '```' 'old usage' '```' '' '## Commands' '' '| | |' '|---|---|' \
        '| [**go**](#demo-go) | Go now. |' '{: .list-table}' '' '### demo go' '' '```' 'old' \
        '```' '' '### demo gone' '' '```' '```' '' '## Recovery' '' 'Kept.' > "${page}"

    local output; output=${ _refreshProjectCliPage demo "${page}" 2>&1; }
    local content; content=${ cat "${page}"; }
    assertContains 'Written by hand.' "${content}"
    assertContains $'```\nUsage: demo COMMAND (home ~, user alex)\n\nCommands\n\n    go    Go now.\n    stop  Stop.\n```' "${content}" "the help, run with a temporary home"
    assertContains $'| [**go**](#demo-go) | Go now. |\n| [**stop**](#demo-stop) | Stop. |\n{: .list-table}' "${content}" \
        "a row added for a command missing from the Commands table"
    assertContains $'### demo go\n\n```\nUsage: demo go\n```' "${content}"
    assertContains $'## Other Commands\n\n### demo stop\n\n```\nUsage: demo stop\n```\n\n## Recovery' "${content}"
    assertContains 'Kept.' "${content}"
    assertContains 'demo gone' "${output}" "a command no longer in the cliSpec must be reported"
    unset "_rayvnProjects[demo::project]"
}

# A library page gets a table of each section's functions, with each doc's first sentence (or, for a long one, its
# first clause), and a table of the sections when it has more than one; functions are in source order, or with --sort
# (#@sort in the library's header) sorted by name, in the tables and the docs alike

testAddFunctionTables() {
    local functions=$'## Output & Error Functions\n\n### show()\n\nShow text. More detail.\n\n### fail()\n\nPrint an error\nand exit.\n\n'
    functions+=$'## Time Functions\n\n### timeStamp()\n\nOutputs a timestamp, e.g. now | later: as a string, which is long enough to be cut at its first clause break, '
    functions+=$'as this one is, being well over the limit.\n'
    local page; page=${ _addFunctionTables "${functions}"; }
    assertContains $'| [**Output & Error Functions**](#output--error-functions) | 2 functions |\n' "${page}"
    assertContains $'## Output & Error Functions\n\n| | |\n|---|---|\n| [**show**](#show) | Show text. |\n| [**fail**](#fail) | Print an error and exit. |\n{: .list-table}\n\n### show()' "${page}" "source order"
    assertContains '| [**timeStamp**](#timestamp) | Outputs a timestamp, e.g. now \| later. |' "${page}"
    page=${ _addFunctionTables --sort "${functions}"; }
    assertContains $'|---|---|\n| [**fail**](#fail) | Print an error and exit. |\n| [**show**](#show) | Show text. |\n{: .list-table}\n\n### fail()\n\nPrint an error\nand exit.\n\n### show()\n\nShow text. More detail.\n\n## Time Functions' "${page}" "sorted, docs too"
    page=${ _addFunctionTables $'## Functions\n\n### timeStamp()\n\nOutputs a timestamp.\n'; }
    assertContains $'## Functions\n\n| | |\n|---|---|\n| [**timeStamp**](#timestamp) | Outputs a timestamp. |\n{: .list-table}' "${page}"
    [[ ${page} != *'1 function |'* ]] || fail "a single section needs no table of sections"

    local lib; lib=${ makeTempFile; }
    printf '%s\n' '# A library.' '#@sort' '' 'one() {' '}' '#@other' > "${lib}"
    assertTrue "#@sort in the header" _libraryHeaderHas "${lib}" sort
    assertFalse "a directive after the first function is not in the header" _libraryHeaderHas "${lib}" other
}

# #@internal and #@audience in a library's header: a note on its page and in the indexes, and (internal) in the compact
# index, whose descriptions are each function's own, not the library's header

testLibraryAudience() {
    local lib; lib=${ makeTempFile; }
    printf '%s\n' '# A library that mentions ◇ docs.' "# Use via: require 'proj/lib'" '#@internal' '' '# ◇ Does foo.' '' \
        'foo() {' '    :; echo' '}' > "${lib}"
    assertContains "**Internal:** this library is part of proj's own implementation." "${ _libraryAudienceNote "${lib}" proj; }"
    assertEqual 'foo - proj/lib (internal) - Does foo.' "${ _extractFunctionsCompact "${lib}" proj lib; }"

    printf '%s\n' '# A library.' '#@audience For writing plugins: the hooks.' '' 'foo() {' '    :; echo' '}' > "${lib}"
    assertEqual 'For writing plugins: the hooks.' "${ _libraryHeaderValue "${lib}" audience; }"
    assertEqual '**For writing plugins:** the hooks.' "${ _libraryAudienceNote "${lib}" proj; }"
    assertEqual 'foo - proj/lib - foo' "${ _extractFunctionsCompact "${lib}" proj lib | gsed 's/ - [^-]*$/ - foo/'; }"

    printf '%s\n' '# A library.' '' 'foo() {' '    :; echo' '}' > "${lib}"
    assertEqual '' "${ _libraryAudienceNote "${lib}" proj; }" "a library for any script has no note"
}

# A paragraph between a category heading and its table on a site's home page introduces the category

testHomeCategoryIntros() {
    local dir; dir=${ makeTempDir; }
    printf '%s\n' '## Libraries' '' '### Scripting' '' '| Library | Description |' '|---|---|' '| [p/a](/p/api/p-a) | A. |' '' \
        '### Internals' '' 'These implement p.' 'Not for scripts.' '' '| Library | Description |' '|---|---|' \
        '| [p/b](/p/api/p-b) | B. |' > "${dir}/index.md"
    local _idxDocsDir="${dir}"
    _loadHomePageDescriptions
    assertEqual 'Scripting Internals' "${_idxHomeCategoryList[*]}"
    assertEqual 'Internals' "${_idxHomePageCategories[p/b]}"
    assertEqual '' "${_idxHomeCategoryIntros[Scripting]:-}"
    assertEqual 'These implement p. Not for scripts.' "${_idxHomeCategoryIntros[Internals]}"
}

# The index page that viewSites serves at / lists each site

testSitesIndex() {
    local file; file=${ makeTempFile; }
    _writeSitesIndex "${file}" '<li><a href="/a/">a</a><span>A.</span></li>' '<li><a href="/b/">b</a><span>B.</span></li>'
    local html; readFile "${file}" html
    assertContains '<title>rayvn sites</title>' "${html}"
    assertContains $'<ul>\n<li><a href="/a/">a</a><span>A.</span></li>\n<li><a href="/b/">b</a><span>B.</span></li>\n</ul>' "${html}"
    assertContains 'prefers-color-scheme: dark' "${html}"
}

# A library's description is the header before any #@notes block, not the notes' last paragraph, and without its
# Use via line.

testLibraryDescriptionStopsAtNotes() {
    local lib; lib="${ makeTempDir; }/lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' '' '# Does things.' "# Use via: require 'x/lib'" '' '#@notes' '# ## Notes' '#' \
        '# The last paragraph of the notes.' '#@end' '' 'doThings() { :; }' > "${lib}"
    assertEqual "Does things." "${ _extractLibraryDescription "${lib}"; }" "the Use via line is left out too"
}

# A project's pagesHook, set in its rayvn.pkg, is run from the project root with the pages dir; a failing one fails.

testRunPagesHook() {
    local root; root="${ makeTempDir; }"
    local pages; pages="${ makeTempDir; }"
    printf '%s\n' '#!/usr/bin/env bash' 'pwd > "$1/hook-ran"' > "${root}/hook" && chmod +x "${root}/hook" || fail
    echo "pagesHook='hook'" > "${root}/rayvn.pkg"
    ( _runPagesHook x "${root}" "${pages}" ) > /dev/null 2>&1 || fail "the pages hook must succeed"
    assertEqual "${ cd "${root}" && pwd -P; }" "${ cd "${ cat "${pages}/hook-ran"; }" && pwd -P; }" \
        "the hook must run from the project root"

    printf '%s\n' '#!/usr/bin/env bash' 'exit 3' > "${root}/hook"
    ( _runPagesHook x "${root}" "${pages}" ) > /dev/null 2>&1 && fail "a failing pages hook must fail"

    echo "pagesHook='missing'" > "${root}/rayvn.pkg"
    ( _runPagesHook x "${root}" "${pages}" ) > /dev/null 2>&1 && fail "a missing pages hook must fail"

    rm "${root}/rayvn.pkg"
    ( _runPagesHook x "${root}" "${pages}" ) > /dev/null 2>&1 || fail "no rayvn.pkg must mean no hook"
    return 0
}

# Indexing after the body of a documented function changed must not make its doc seem current, also when the change is
# after a } in a heredoc; only a change of the doc does

testIndexKeepsStaleDocs() {
    local lib; lib="${ makeTempDir; }/demo/lib/sample.sh"
    ensureDir "${lib%/*}"
    _writeSampleLibrary "${lib}"
    _initIndex --hash-file "${ makeTempFile; }" -o "${ makeTempFile; }" -c "${ makeTempFile; }"
    _indexSample "${lib}"
    assertEqual '' "${_idxStaleDocs[*]}"

    gsed -i 's/beta tail/BETA tail/' "${lib}"
    local i
    for i in 1 2 3; do
        _indexSample "${lib}"
        assertEqual 'demo/sample:beta' "${_idxStaleDocs[*]}" "run ${i}"
    done
    gsed -i 's/Writes a config/Writes the config/' "${lib}"
    _indexSample "${lib}"
    assertEqual '' "${_idxStaleDocs[*]}" "a changed doc"
    _indexSample "${lib}"
    assertEqual '' "${_idxStaleDocs[*]}${_idxChangedFunctions[*]}" "then nothing changed"
}

# As runIndex does, for one library

_indexSample() {
    local sampleLib="$1"
    _initIndex() { :; }
    _collectLibFiles() { local -n libFilesRef=$1; libFilesRef=("${sampleLib}"); }
    runIndex > /dev/null
}

testCompactIndexSkipsStubs() {
    local lib; lib="${ makeTempDir; }/demo/lib/sample.sh"
    ensureDir "${lib%/*}"
    _writeSampleLibrary "${lib}"
    assertEqual 'alpha beta gamma ' "${ _extractFunctionsCompact "${lib}" demo sample | cut -d' ' -f1 | tr '\n' ' '; }"
}

_writeSampleLibrary() {
    cat > "$1" << 'SAMPLE'
#!/usr/bin/env bash

# Sample library.

# ◇ Prints alpha.

alpha() {
    echo "$(( 1 << alpha ))" # as with: cat << EOF
}

# ◇ Writes a config block.

beta() {
    cat << EOF
{
}
EOF
    cat <<- 'END-TEXT'
	{
}
	END-TEXT
    echo "beta tail"
}

stub() { :; }

# ◇ Prints gamma.

gamma() { echo gamma; }
SAMPLE
}

rayvnTest_ModifiableFunctions=1 # see _indexSample
source rayvn.up 'rayvn/core' 'rayvn/index' 'rayvn/test'
main "$@"
