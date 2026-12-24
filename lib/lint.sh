#!/usr/bin/env bash

# Scan rayvn project source files for bash requirement violations.
# Use via: require 'rayvn/lint'
#@internal

# ◇ Scan registered projects, or some of their files, for bash requirement violations, optionally fixing them.
#
# · USAGE
#
#   runLint [--fix | --ask] [TARGET...]
#
#   --fix            Automatically apply all auto-fixable corrections.
#   --ask            Interactively prompt whether to fix each file with violations.
#   [TARGET...]      Registered project names to scan in full, or PROJECT/NAME for a single file: the library NAME, else the script bin/NAME, else the test NAME.

runLint() {
    local fixMode=
    [[ $1 == --fix || $1 == --ask ]] && { fixMode="${1#--}"; shift; }
    local -i totalIssues=0
    local -i totalFixable=0
    local target project file
    local -a lintProjects=()
    local -A lintFiles=() # project -> newline-separated files; absent when the whole project is linted
    local -A seenFiles=()

    for target in "$@"; do
        project="${target%%/*}"
        [[ -n "${_rayvnProjects[${project}::project]:-}" ]] || fail "project not registered: ${project}"
        memberOf "${project}" lintProjects || { lintProjects+=("${project}"); [[ ${target} == */* ]] && lintFiles[${project}]=''; }
        if [[ ${target} == */* ]]; then
            file=${ _lintTargetFile "${project}" "${target#*/}"; } || fail "No library, script or test named" bold literal "${target}" glue error "."
            [[ -v seenFiles[${file}] ]] && continue
            seenFiles[${file}]=1
            [[ -v lintFiles[${project}] ]] && lintFiles[${project}]+="${file}"$'\n'
        else
            unset 'lintFiles[${project}]'
        fi
    done

    for project in "${lintProjects[@]}"; do
        local -a files=()
        [[ -v lintFiles[${project}] ]] && mapfile -t files <<< "${lintFiles[${project}]%$'\n'}"
        _lintProject "${project}" totalIssues totalFixable "${fixMode}" files
    done

    echo
    if (( totalIssues > 0 )); then
        show error "${ plural "${totalIssues}" issue; } found"
        if [[ -z "${fixMode}" ]]; then
            if (( totalFixable > 0 )); then
                show primary "Run with --fix to automatically correct fixable issues."
            else
                show primary "All remaining issues require hand editing."
            fi
            show dim "Use # lint-skip-start / # lint-skip-end to suppress false positives."
        fi
        return 1
    else
        show success bold "No issues found"
    fi
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/lint' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_lint() {

    # A gawk program that blanks what cannot expand on a line: single-quoted strings ('...' and $'...'), and
    # characters escaped by a backslash, keeping double-quoted text, where $(...), `...` and $name do expand. Within
    # a command substitution ($(...) or ${ ...; }), even inside double quotes, quoting starts afresh, so it keeps a
    # stack of the open contexts: each with its closing character, whether it was opened in double quotes, and
    # whether it is a parameter expansion (${...}), which (unlike a command) keeps the double quotes around it.

    # lint-skip-start (a gawk program)
    declare -gr _lintSingleQuotedBlanker='
    function push(closer, isParam) { sp++; closers[sp] = closer; params[sp] = isParam; saved[sp] = inDouble }
    {
        out = ""; inDouble = 0; sp = 0; n = length($0)
        for (i = 1; i <= n; i++) {
            c = substr($0, i, 1); next1 = substr($0, i + 1, 1); next2 = substr($0, i + 2, 1)
            if (c == "\\" && i < n) { out = out "  "; i++; continue }
            if (!inDouble && c == "\047") {
                j = index(substr($0, i + 1), "\047")
                if (j == 0) { out = out " "; break }
                out = out sprintf("%*s", j + 1, ""); i += j; continue
            }
            if (c == "$" && next1 == "(") { push(")", 0); inDouble = 0; out = out "$("; i++; continue }
            if (c == "$" && next1 == "{") {
                if (next2 == " " || next2 == "\t" || next2 == "|") { push("}", 0); inDouble = 0 } else push("}", 1)
                out = out "${"; i++; continue
            }
            if (sp > 0 && c == closers[sp] && (params[sp] || !inDouble)) { inDouble = saved[sp]; sp--; out = out c; continue }
            if (!inDouble && c == "(") push(")", 0)
            else if (!inDouble && c == "{") push("}", 0)
            else if (c == "\"") inDouble = !inDouble
            out = out c
        }
        print out
    }'
    # lint-skip-end

    # A gawk program that prints the line number and name of each function a script defines (at the start of a line)
    # before 'source rayvn.up' (nothing, if it has no such line, as rayvn.up itself), skipping heredocs: from <<WORD,
    # <<'WORD' or <<"WORD" (or <<- with tabs before WORD) to the line that is WORD, but not here-strings (<<<).

    # lint-skip-start (a gawk program)
    declare -gr _lintScriptFunctionsScript='
    here != "" { line = $0; if (stripTabs) sub(/^\t+/, "", line); if (line == here) here = ""; next }
    /^source[[:space:]]+rayvn\.up([[:space:]]|$)/ { printf "%s", defs; exit }
    match($0, /^(function[[:space:]]+)?([a-zA-Z_][a-zA-Z0-9_-]*)[[:space:]]*\(\)/, m) { defs = defs FNR " " m[2] "\n" }
    match($0, /(^|[^<])<<(-?)[[:space:]]*[\047"]?([a-zA-Z_][a-zA-Z0-9_]*)[\047"]?/, m) { here = m[3]; stripTabs = (m[2] == "-") }
    '
    # lint-skip-end

    # A gawk program for _lintGawkCheck that finds an unquoted expansion in the replacement of ${var/pattern/replacement},
    # where bash replaces each & with the text matched, and drops backslashes: "${text//X/${value}}" rather than
    # "${text//X/"${value}"}". An expansion that can only be a number ($#, $?, ${#name} or $((...))) is allowed. It keeps a stack
    # of the open contexts, as _lintSingleQuotedBlanker does; each ${...} also has the part of it that is being read
    # (name, subscript, pattern, replacement or other), and whether that is in double quotes of its own, which are what
    # matter here: those around the whole ${...} do not quote the replacement. Each line is read on its own.

    # lint-skip-start (a gawk program)
    declare -gr _lintUnquotedReplacementScript='
    function push(closer, part) { sp++; closers[sp] = closer; parts[sp] = part; quoted[sp] = 0; depth[sp] = 0 }
    NR == FNR || /^[[:space:]]*#/ { next }
    {
        sp = 0; quoted[0] = 0; parts[0] = ""; closers[0] = ""; n = length($0)
        for (i = 1; i <= n; i++) {
            c = substr($0, i, 1); next1 = substr($0, i + 1, 1); next2 = substr($0, i + 2, 1); part = parts[sp]
            if (c == "\\") { i++; continue }
            if (part == "name" && c !~ /[A-Za-z0-9_!@*]/) {
                if (c == "[") { parts[sp] = "subscript"; continue }
                if (c == "/") { parts[sp] = "pattern"; if (next1 ~ /[\/#%]/) i++; continue }
                part = parts[sp] = "other"
            }
            if (c == "\047" && !quoted[sp] && (part != "other" || !quoted[sp - 1])) {
                j = index(substr($0, i + 1), "\047")
                if (j) i += j
                continue
            }
            if (c == "$" && next1 ~ /[A-Za-z0-9_@*{(]/) {
                if (part == "replacement" && !quoted[sp] && next1 next2 != "((" && next1 next2 != "{#") {
                    print FNR ":" $0
                    next
                }
                if (next1 == "(") { push(")", ""); i++ }
                else if (next1 == "{") { push("}", next2 ~ /[ \t|]/ ? "" : (next2 == "#" ? "other" : "name")); i++ }
                continue
            }
            if (c == "\"") { quoted[sp] = !quoted[sp]; continue }
            if (quoted[sp]) continue
            if (part == "subscript") {
                if (c == "[") depth[sp]++
                else if (c == "]" && depth[sp]-- == 0) parts[sp] = "name"
                continue
            }
            if (sp > 0 && c == closers[sp]) { sp--; continue }
            if (part == "pattern" && c == "/") { parts[sp] = "replacement"; continue }
            if (part != "") continue
            if (c == "#" && (i == 1 || substr($0, i - 1, 1) ~ /[[:space:];]/)) next
            if (c == "(") push(")", "")
            else if (c == "{") push("}", "")
        }
    }'
    # lint-skip-end

    declare -gA _lintLibraryFunctions=() # see _lintLoadLibraryFunctions

    # A gawk program that converts the old-style command substitutions on a line, $(...) and `...`, to ${ ...; }, but
    # only when that is safe: ${ ...; } runs the command in the current shell rather than a subshell, so a command
    # that changes the shell's state (cd, exit, an assignment, set, read, ...) would change the caller's. Each must also
    # end on the same line, and a backquoted one must have no backslashes. A line that cannot be converted entirely
    # is printed unchanged, and the exit status is 1. With -v target=N, only line N of the input is converted.

    # lint-skip-start (a gawk program)
    declare -gr _lintCmdSubConverter='
    function unsafe(body,    b) {
        b = body
        gsub(/\047[^\047]*\047/, "\047\047", b)
        if (b ~ /^[[:space:]]*$/ || b ~ /^[[:space:]]*</ || b ~ /<</ || b ~ /\(\(/ || b ~ /\([[:space:]]*\)/) return 1
        if (b ~ /(^|[^[:alnum:]_.-])(cd|pushd|popd|exit|return|break|continue|set|shopt|trap|export|unset|declare|typeset|local|readonly|eval|source|umask|ulimit|read|mapfile|readarray|exec|shift|alias|unalias|hash|enable|builtin|let|getopts|wait|disown|bind|complete|history|fc|case|BASHPID|BASH_SUBSHELL)([^[:alnum:]_-]|$)/) return 1
        if (b ~ /(^|[;&|({[:space:]])\.[[:space:]]/) return 1
        if (b ~ /(^|[;&|({[:space:]])[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=/) return 1
        if (b ~ /\$\{[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?:?=/) return 1
        if (b ~ /printf[[:space:]].*-v/) return 1
        if (b ~ /(^|[^&>|])&([^&>]|$)/) return 1
        if (b ~ /(^|[[:space:];])#/) return 1
        return 0
    }
    function wrap(body) {
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", body)
        return (body ~ /;$/) ? "${ " body " }" : "${ " body "; }"
    }
    function findClose(s, i,    n, sp, st, c, c2, j) {
        n = length(s); sp = 1; st[1] = "P"
        for (; i <= n; i++) {
            c = substr(s, i, 1); c2 = substr(s, i, 2)
            if (c == "\\") { i++; continue }
            if (c == "`") return 0
            if (st[sp] == "D") {
                if (c == "\"") sp--
                else if (c2 == "$(") { st[++sp] = "P"; i++ }
                else if (c2 == "${") { st[++sp] = (substr(s, i + 2, 1) ~ /[[:space:]|]/) ? "C" : "B"; i++ }
                continue
            }
            if (c == "\047") { j = index(substr(s, i + 1), "\047"); if (!j) return 0; i += j; continue }
            if (c == "\"") { st[++sp] = "D"; continue }
            if (c2 == "${") { st[++sp] = (substr(s, i + 2, 1) ~ /[[:space:]|]/) ? "C" : "B"; i++; continue }
            if (c == "}") { if (st[sp] == "B" || st[sp] == "C") sp--; continue }
            if (st[sp] == "B") continue
            if (c == "{" && st[sp] == "C") { st[++sp] = "C"; continue }
            if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[[:space:];]/)) return 0
            if (c == "(") { st[++sp] = "P"; continue }
            if (c == ")") { if (--sp == 0) return i; continue }
        }
        return 0
    }
    function conv(s,    out, n, i, sp, st, c, c2, j, endAt, body) {
        out = ""; n = length(s); sp = 1; st[1] = "T"
        for (i = 1; i <= n; i++) {
            c = substr(s, i, 1); c2 = substr(s, i, 2)
            if (c == "\\") { out = out c2; i++; continue }
            if (c2 == "$(" && substr(s, i + 2, 1) != "(") {
                endAt = findClose(s, i + 2)
                if (!endAt) { failed = 1; return s }
                body = substr(s, i + 2, endAt - i - 2)
                if (unsafe(body)) { failed = 1; return s }
                out = out wrap(conv(body)); i = endAt; continue
            }
            if (c == "`") {
                j = index(substr(s, i + 1), "`")
                if (!j) { failed = 1; return s }
                body = substr(s, i + 1, j - 1)
                if (body ~ /\\/ || unsafe(body)) { failed = 1; return s }
                out = out wrap(body); i += j; continue
            }
            if (st[sp] != "D") {
                if (c == "\047") {
                    j = index(substr(s, i + 1), "\047")
                    if (!j) return out substr(s, i)
                    out = out substr(s, i, j + 1); i += j; continue
                }
                if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[[:space:];]/)) return out substr(s, i)
            }
            out = out c
            if (st[sp] == "D") {
                if (c == "\"") sp--
                else if (c2 == "${") { st[++sp] = (substr(s, i + 2, 1) ~ /[[:space:]|]/) ? "C" : "B"; out = out "{"; i++ }
                continue
            }
            if (c == "\"") { st[++sp] = "D"; continue }
            if (c2 == "${") { st[++sp] = (substr(s, i + 2, 1) ~ /[[:space:]|]/) ? "C" : "B"; out = out "{"; i++; continue }
            if (c == "}" && sp > 1 && (st[sp] == "B" || st[sp] == "C")) { sp--; continue }
            if (c == "{" && st[sp] == "C") st[++sp] = "C"
        }
        return out
    }
    {
        if (target && FNR != target) { print; next }
        failed = 0; line = conv($0)
        if (failed || line == $0) { rc = 1; print } else print line
    }
    END { exit rc }'
    # lint-skip-end
}

_lintProject() {
    local project=$1
    local -n _lintProjectTotalRef=$2
    local -n _lintProjectFixableRef=$3
    local fixMode="${4:-}"
    local -n _lintProjectFilesRef=$5 # the files to lint; all of the project's when empty
    local projectRoot="${_rayvnProjects[${project}::project]}"

    [[ -n "${projectRoot}" ]] || fail "project not registered: ${project}"

    echo
    showHeader "project ${project}" "linting bash source files"

    local -a sourceFiles=("${_lintProjectFilesRef[@]}")
    (( ${#sourceFiles[@]} )) || _collectLintFiles "${projectRoot}" sourceFiles

    if (( ${#sourceFiles[@]} == 0 )); then
        show primary "  No source files found"
        return 0
    fi

    local file
    local -i projectIssues=0
    local -i projectFixable=0

    for file in "${sourceFiles[@]}"; do
        _lintFile "${file}" "${projectRoot}" projectIssues projectFixable "${fixMode}"
    done

    (( _lintProjectTotalRef += projectIssues ))
    (( _lintProjectFixableRef += projectFixable ))
}

_collectLintFiles() {
    local projectRoot=$1
    local -n _lintFilesRef=$2
    local file

    for file in "${projectRoot}/lib/"*.sh \
                "${projectRoot}/test/"*.sh \
                "${projectRoot}/tests/"*.sh \
                "${projectRoot}/plugins/"*.sh; do
        [[ -f "${file}" ]] && _lintFilesRef+=("${file}")
    done

    for file in "${projectRoot}/bin/"*; do
        [[ -f "${file}" && -x "${file}" ]] && \
            [[ ! "${file}" =~ \.(rb|py|js|nix)$ ]] && \
            _lintFilesRef+=("${file}")
    done
}

# Prints the file a project's NAME refers to: lib/NAME.sh, else the executable bin/NAME, else test/NAME.sh or
# tests/NAME.sh. Returns 1 if there is none. Args: project name

_lintTargetFile() {
    local projectRoot="${_rayvnProjects[$1::project]}"
    local name="$2"
    local file
    for file in "${projectRoot}/lib/${name}.sh" "${projectRoot}/bin/${name}" \
                "${projectRoot}/test/${name}.sh" "${projectRoot}/tests/${name}.sh"; do
        if [[ -f "${file}" && ( ${file} != */bin/* || -x "${file}" ) ]]; then
            echo "${file}"
            return 0
        fi
    done
    return 1
}

_lintFile() {
    local file=$1
    local projectRoot=$2
    local -n _lintFileIssuesRef=$3
    local -n _lintFileFixableRef=$4
    local fixMode="${5:-}"
    local relPath="${file#${projectRoot}/}"
    local -a findings=()
    local -a fixes=()
    local shebang; read -r shebang < "${file}"
    [[ "${shebang}" == '#!'* && "${shebang}" != *bash* ]] && { show bold "  ${relPath}" dim " (skipped: not bash)"; return 0; }

    if ! bash -n "${file}" 2> /dev/null; then
        (( _lintFileIssuesRef += 1 ))
        show bold "  ${relPath}" "${errorCrossMark}" error " syntax error (skipping lint)" nl
        echo
        return 0
    fi

    local lintFile
    _preprocessLintFile "${file}" lintFile
    _lintRunChecks "${lintFile}" findings fixes
    _lintStructureCheck "${lintFile}" "${relPath}" findings fixes "${file}" "${projectRoot}"
    _lintParserDriftCheck "${file}" "${relPath}" findings

    if (( ${#findings[@]} == 0 )); then
        show bold "  ${relPath}" "${successCheckMark}"
        return 0
    fi

    local -i count=${#findings[@]}
    if [[ "${fixMode}" == ask ]]; then
        show bold "  ${relPath}" "${errorCrossMark}" error "${ plural "${count}" error; }" nl
        local finding
        for finding in "${findings[@]}"; do
            echo "${finding}"
        done
        echo
        if (( ${#fixes[@]} == 0 )); then
            (( _lintFileIssuesRef += count ))
            return 0
        fi

        require 'rayvn/prompt'
        local choice=1
        confirm "  Fix ${ plural "${count}" issue; } in ${relPath}?" "Fix" "Skip" choice || choice=1
        echo
        if (( choice == 0 )); then
            if _fixFile "${file}" fixes; then
                findings=()
                fixes=()
                _preprocessLintFile "${file}" lintFile
                _lintRunChecks "${lintFile}" findings fixes
                _lintStructureCheck "${lintFile}" "${relPath}" findings fixes "${file}" "${projectRoot}"
                count=${#findings[@]}
            else
                show warning "  Fix reverted: bash syntax check failed"
                echo
            fi
        fi
    elif [[ "${fixMode}" == fix ]]; then
        if _fixFile "${file}" fixes; then
            findings=()
            fixes=()
            _preprocessLintFile "${file}" lintFile
            _lintRunChecks "${lintFile}" findings fixes
            _lintStructureCheck "${lintFile}" "${relPath}" findings fixes "${file}" "${projectRoot}"
            count=${#findings[@]}
        else
            show warning "  Fix reverted: bash syntax check failed"
            echo
        fi
    fi

    if (( count == 0 )); then
        show bold "  ${relPath}" "${successCheckMark}" success " (fixed)"
    else
        (( _lintFileIssuesRef += count ))
        (( _lintFileFixableRef += ${#fixes[@]} ))
        if [[ "${fixMode}" == fix || "${fixMode}" == ask ]]; then
            show bold "  ${relPath}" "${errorCrossMark}" error "${count} remaining" nl
        else
            show bold "  ${relPath}" "${errorCrossMark}" error "${ plural "${count}" error; }" nl
        fi
        local finding
        for finding in "${findings[@]}"; do
            echo "${finding}"
        done
        echo
    fi
}

_preprocessLintFile() {
    local file=$1
    local -n _preprocessResultRef=$2

    local _ppFile="${file}"
    local _ppFilteredFile; _ppFilteredFile=${ makeTempFile; }
    gawk '/# lint-skip-start/{skip=1; print ""; next} /# lint-skip-end/{skip=0; print ""; next} skip{print ""; next} {print}' \
        "${file}" > "${_ppFilteredFile}"
    [[ -s "${_ppFilteredFile}" ]] && _ppFile="${_ppFilteredFile}"

    # Strip multi-line single-quoted string content (replace interior chars with spaces,
    # preserving line numbers) so checks don't fire on e.g. gawk programs or test fixtures
    # that contain bash-operator-like syntax inside string literals.
    # Track double-quoted strings too so a ' inside "..." does not corrupt the sq state.
    # Comments (whole-line, or trailing: a # starting a word outside a string) are passed through
    # unchanged, so that apostrophes in natural-language comments don't corrupt the sq state.
    # Backslash outside single quotes skips the next char (e.g. \' is a literal apostrophe, not
    # a string-open), matching bash escape semantics.
    # Within a command substitution ($(...) or ${ ...; }), even inside double quotes, quoting starts
    # afresh (e.g. "${ echo "it's"; }"), so, like _lintSingleQuotedBlanker, it keeps a stack of the
    # open contexts: each with its closing char, whether it was opened in double quotes, and whether
    # it is a parameter expansion (${...}), which (unlike a command) keeps the double quotes around it.
    local _ppStrippedFile; _ppStrippedFile=${ makeTempFile; }
    gawk 'function push(closer, isParam) { sp++; closers[sp] = closer; params[sp] = isParam; saved[sp] = dq }
    BEGIN { sq = 0; dq = 0; sp = 0 }
    {
        if (!sq && !dq && /^[[:space:]]*#/) { print $0; next }
        r = ""; n = length($0)
        for (i = 1; i <= n; i++) {
            c = substr($0, i, 1)
            if (sq) {
                if (c == "\047") { sq = 0; r = r c } else r = r " "
                continue
            }
            if (c == "\\") { r = r c; i++; if (i <= n) r = r substr($0, i, 1); continue }
            next1 = substr($0, i + 1, 1); next2 = substr($0, i + 2, 1)
            if (c == "$" && next1 == "(") { push(")", 0); dq = 0; r = r "$("; i++; continue }
            if (c == "$" && next1 == "{") {
                if (next2 == " " || next2 == "\t" || next2 == "|") { push("}", 0); dq = 0 } else push("}", 1)
                r = r "${"; i++; continue
            }
            if (sp > 0 && c == closers[sp] && (params[sp] || !dq)) { dq = saved[sp]; sp--; r = r c; continue }
            if (dq) {
                if (c == "\"") dq = 0
                r = r c; continue
            }
            if (c == "#" && (i == 1 || substr($0, i - 1, 1) ~ /[[:space:];]/)) { r = r substr($0, i); break }
            if (c == "\047") sq = 1
            else if (c == "\"") dq = 1
            else if (sp > 0 && c == "(") push(")", 0)
            else if (sp > 0 && c == "{") push("}", 0)
            r = r c
        }
        print r
    }' "${_ppFile}" > "${_ppStrippedFile}"
    [[ -s "${_ppStrippedFile}" ]] && _ppFile="${_ppStrippedFile}"

    _preprocessResultRef="${_ppFile}"
}

# Dispatch file-type-specific structure checks (lib vs executable).
# Args: lintFile relPath findingsRef fixesRef originalFile projectRoot
_lintStructureCheck() {
    local _lscFile=$1
    local _lscRelPath=$2
    local -n _lscFindingsRef=$3
    local -n _lscFixesRef=$4
    local _lscOriginalFile=$5
    local _lscProjectRoot=$6

    if [[ "${_lscRelPath}" == lib/* || "${_lscRelPath}" == plugins/* ]]; then
        _lintLibStructure "${_lscFile}" _lscFindingsRef
        _lintNameClashes "${_lscFile}" _lscFindingsRef
    elif [[ "${_lscRelPath}" == bin/* || "${_lscRelPath}" == test/* || "${_lscRelPath}" == tests/* ]]; then
        _lintExecStructure "${_lscFile}" _lscFindingsRef
        _lintShadowedFunctions "${_lscOriginalFile}" "${_lscProjectRoot}" _lscFindingsRef
    fi
}

# Library check: a public function that is given the name of a variable cannot reach it if one of its own locals has that
# name. So each local of such a function must be named so that no caller's is: with a trailing '_', or, for a nameref, as
# the function with 'Ref' after it (e.g. indexOfRef). It is one if it uses a positional parameter, or a local set from
# one, as a name: in a nameref, ${!name}, printf -v, read, mapfile, unset, declare -p or [[ -v ]]. One that only passes
# the name on to another function is not found. Args: lintFile findingsRef

_lintNameClashes() {
    local _clashScript='
        # Fills names with what the local (or declare) statements of a line declare, and values with what each is set to
        function readLocals(line,    rest, c, i, n, depth, quote, name, value) {
            delete names; delete values; count = 0
            while (match(line, /(^|[;&|{(!]|[[:space:]](then|do|else))[[:space:]]*(local|declare)([[:space:]]+-[a-zA-Z]+)*[[:space:]]+/, m)) {
                isRef = m[0] ~ /-[a-zA-Z]*n/
                line = substr(line, RSTART + RLENGTH)
                if (m[0] ~ /-[a-zA-Z]*g/) continue # not local
                while (match(line, /^[a-zA-Z_][a-zA-Z0-9_]*/)) {
                    name = substr(line, 1, RLENGTH); line = substr(line, RLENGTH + 1)
                    value = ""; depth = 0; quote = 0
                    if (substr(line, 1, 1) == "=") {
                        n = length(line)
                        for (i = 2; i <= n; i++) {
                            c = substr(line, i, 1)
                            if (c == "\\") { i++; continue }
                            if (c == "\"") quote = !quote
                            else if (c ~ /[{(]/) depth++
                            else if (c ~ /[})]/) { if (depth == 0) break; depth-- }
                            else if (c ~ /[[:space:];]/ && !quote && depth == 0) break
                        }
                        value = substr(line, 2, i - 2); line = substr(line, i)
                    }
                    count++; names[count] = name; values[count] = value; refs[count] = isRef
                    if (!match(line, /^[[:space:]]+/)) break
                    line = substr(line, RLENGTH + 1)
                }
            }
        }
        # Whether line uses a given name with a command that takes one
        function usesName(line,    m) {
            while (match(line, /(printf -v|(read|mapfile)( -[rast]+)*|declare -p|unset|\[\[( !)? -v|(&&|\|\|)( !)? -v) ("?\$(\{[^}]*\}|[0-9])"?)/, m)) {
                if (isGiven(m[7])) return 1
                line = substr(line, RSTART + RLENGTH)
            }
            return 0
        }
        # Whether text is a positional parameter, or a variable set from one, alone (not part of a longer name)
        function isGiven(text) {
            if (!match(text, /^"?\$(\{([a-zA-Z0-9_]+)(:?[-?][^}]*)?\}|([0-9]))"?$/, g)) return 0
            return (g[2] g[4]) ~ /^[0-9]+$/ || ((fn, g[2]) in given)
        }
        FNR == 1 { fn = held = ""; oneLine = 0 }
        /^[[:space:]]*#/ { next }
        /\\$/ { if (held == "") first = FNR; held = held substr($0, 1, length($0) - 1) " "; next } # goes on
        { if (held == "") first = FNR; $0 = held $0; held = "" }
        oneLine || /^[})]/ { fn = ""; oneLine = 0 }
        match($0, /^([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*\(\)[[:space:]]*[{(]/, f) {
            fn = f[1] ~ /^_/ ? "" : f[1]
            oneLine = $0 ~ /[;)}][[:space:]]*[})][[:space:]]*(#.*)?$/
        }
        fn == "" { next }
        { readLocals($0) }
        FNR == NR {
            if (match($0, /for ([a-zA-Z_][a-zA-Z0-9_]*) in "\$(@|\{@:[^}]*\})"/, a)) given[fn, a[1]] = 1
            for (k = 1; k <= count; k++) {
                if (refs[k]) { if (isGiven(values[k])) takesName[fn] = 1; else if (values[k] == "") emptyRef[fn, names[k]] = 1 }
                else if (isGiven(values[k])) given[fn, names[k]] = 1
            }
            if (match($0, /([a-zA-Z_][a-zA-Z0-9_]*)=("?\$(\{[^}]*\}|[0-9])"?)/, a) && isGiven(a[2])) { # e.g. after a shift
                if ((fn, a[1]) in emptyRef) takesName[fn] = 1
                else given[fn, a[1]] = 1
            }
            if (usesName($0)) takesName[fn] = 1
            if (match($0, /\$\{!([a-zA-Z_][a-zA-Z0-9_]*|[0-9])\}/, a) && (a[1] ~ /[0-9]/ || (fn, a[1]) in given)) takesName[fn] = 1
            next
        }
        fn in takesName {
            for (k = 1; k <= count; k++) {
                if (names[k] ~ /_$|^[A-Z]+$/ || names[k] == fn "Ref" || (refs[k] && index(names[k], fn) == 1 && names[k] ~ /Ref$/)) continue
                print first ":" $0
                break
            }
        }
    '
    _lintGawkCheck "${_clashScript}" "$1" "a caller's variable could have this local's name — end it with '_' (or split the function)" "$2"
}

# Executable check: a function that a script defines before 'source rayvn.up' is replaced, silently, when rayvn.up loads
# a library that defines one of the same name (e.g. a script's own showHeader, once rayvn/core had one). Checks the
# libraries of the script's project, of rayvn, and of the projects it names in quoted PROJECT/LIBRARY args (as in its
# source line and require calls). Reads the original file, since heredocs (e.g. a test's fake command) are skipped by
# their delimiter word, which stripping strings would blank.
_lintShadowedFunctions() {
    local _lsfFile=$1
    local _lsfProjectRoot=$2
    local -n _lsfFindingsRef=$3
    local -a defs=()
    mapfile -t defs < <(gawk "${_lintScriptFunctionsScript}" "${_lsfFile}")
    (( ${#defs[@]} )) || return 0

    local -A projects=([rayvn]=1)
    local key project
    for key in "${!_rayvnProjects[@]}"; do
        [[ ${key} == *::project && ${_rayvnProjects[${key}]} == "${_lsfProjectRoot}" ]] && projects[${key%::project}]=1
    done
    for project in ${ grep -oE "['\"][a-zA-Z0-9_-]+/[a-zA-Z0-9_-]+['\"]" "${_lsfFile}" | tr -d "'\"" | cut -d/ -f1 | sort -u; }; do
        [[ -n ${_rayvnProjects[${project}::project]:-} ]] && projects[${project}]=1
    done

    local def lineNum name library
    for def in "${defs[@]}"; do
        lineNum=${def%% *}
        name=${def#* }
        for project in "${!projects[@]}"; do
            _lintLoadLibraryFunctions "${project}"
            library="${_lintLibraryFunctions[${project}::${name}]:-}"
            [[ -n ${library} ]] || continue
            _lsfFindingsRef+=("    line ${lineNum}  ${name}() is replaced by ${library}'s when rayvn.up loads it — rename it")
            break
        done
    done
}

# Adds the functions that a project's libraries define to _lintLibraryFunctions, as PROJECT::NAME -> PROJECT/LIBRARY, once.
_lintLoadLibraryFunctions() {
    local project=$1
    [[ -n ${_lintLibraryFunctions[${project}::]:-} ]] && return 0
    _lintLibraryFunctions[${project}::]=1
    local root="${_rayvnProjects[${project}::project]}" file name
    for file in "${root}/lib/"*.sh; do
        [[ -f ${file} ]] || continue
        while read -r name; do
            _lintLibraryFunctions[${project}::${name}]="${project}/${ baseName "${file%.sh}"; }"
        done < <(gawk 'match($0, /^(function[[:space:]]+)?([a-zA-Z_][a-zA-Z0-9_-]*)[[:space:]]*\(\)/, m) { print m[2] }' "${file}")
    done
}

# Parser drift check: for files with a rayvn:args/rayvn:cli annotation, verify the
# committed generated parser block matches what the spec would generate now.
_lintParserDriftCheck() {
    local file=$1
    local relPath=$2
    local -n _lintDriftFindingsRef=$3

    # Test scripts generate parsers at runtime (or in fixtures); only bin/lib commit generated blocks
    [[ "${relPath}" == test/* || "${relPath}" == tests/* ]] && return 0
    grep -qE '^#[[:space:]]*(rayvn:args|rayvn:cli)[[:space:]]' "${file}" || return 0
    require 'rayvn/args'
    if ! ( updateParser --check "${file}" ) > /dev/null 2>&1; then
        local lineNum; lineNum=${ grep -n '^ARGS_PARSER_BEGIN=' "${file}" | cut -d: -f1; }
        _lintDriftFindingsRef+=("    line ${lineNum:-1}  generated parser or completions stale or missing — run 'rayvn args ${relPath}'")
    fi
}

# Library check: flag top-level statements that are not function definitions,
# declarations, or variable assignments.  Such "open code" runs at source time
# and almost certainly belongs inside a function or an executable instead.
_lintLibStructure() {
    local _llsFile=$1
    local -n _llsFindingsRef=$2
    local _llsScript='
        NR == FNR { next }
        BEGIN { depth = 0; arrDepth = 0 }
        /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }

        # Close a multi-line array body
        arrDepth > 0 && /^[[:space:]]*\)[[:space:]]*(#.*)?$/ { arrDepth--; next }
        arrDepth > 0 { next }

        # Single-line function: foo() { body }
        /^[[:space:]]*(function[[:space:]]+)?[a-zA-Z_][a-zA-Z0-9_-]*[[:space:]]*\([^)]*\).*\{.*\}[[:space:]]*(#.*)?$/ { next }

        # Multi-line function start: foo() {
        /^[[:space:]]*(function[[:space:]]+)?[a-zA-Z_][a-zA-Z0-9_-]*[[:space:]]*\([^)]*\).*\{[[:space:]]*(#.*)?$/ { depth++; next }

        # Function declaration, body on next line: foo()
        /^[[:space:]]*(function[[:space:]]+)?[a-zA-Z_][a-zA-Z0-9_-]*[[:space:]]*\([^)]*\)[[:space:]]*(#.*)?$/ { next }

        # Standalone opening/closing braces
        /^[[:space:]]*\{[[:space:]]*(#.*)?$/ { depth++; next }
        /^[[:space:]]*\}[[:space:]]*(#.*)?$/ { if (depth > 0) depth--; next }

        # Track any mid-line block openers inside function bodies: cmd && {, || {, heredoc {, etc.
        depth > 0 && /\{[[:space:]]*(#.*)?$/ { depth++; next }

        # Inside a function body
        depth > 0 { next }

        # Valid at top level: declarations (track unclosed ( for array bodies)
        /^[[:space:]]*(declare|export|readonly|typeset)[[:space:]]/ {
            if (/\([^)]*$/) arrDepth++
            next
        }

        # Valid at top level: variable assignments (track unclosed ( for array bodies)
        /^[[:space:]]*[a-zA-Z_][a-zA-Z0-9_]*[+?!]?=/ {
            if (/\([^)]*$/) arrDepth++
            next
        }

        # Everything else at top level is open code
        { print FNR ":" $0 }
    '
    local match lineNum lineContent
    while IFS= read -r match; do
        lineNum="${match%%:*}"
        lineContent="${match#*:}"
        [[ "${lineContent}" =~ '#'[[:space:]]*'lint-ok' ]] && continue
        _llsFindingsRef+=("    line ${lineNum}  open code in library — move inside a function")
    done < <(gawk "${_llsScript}" "${_llsFile}" "${_llsFile}")
}

# Executable check: flag any non-blank, non-comment line appearing after main "$@".
# source rayvn.up and main "$@" must be the last statements in an executable.
_lintExecStructure() {
    local _lesFile=$1
    local -n _lesFindingsRef=$2
    local _lesScript='
        NR == FNR {
            if (/^[[:space:]]*main[[:space:]]/) mainLine = NR
            next
        }
        mainLine > 0 && FNR > mainLine && !/^[[:space:]]*$/ && !/^[[:space:]]*#/ {
            print FNR ":" $0
        }
    '
    local match lineNum lineContent
    while IFS= read -r match; do
        lineNum="${match%%:*}"
        lineContent="${match#*:}"
        [[ "${lineContent}" =~ '#'[[:space:]]*'lint-ok' ]] && continue
        _lesFindingsRef+=("    line ${lineNum}  code after main \"\$@\" — source rayvn.up and main must be last")
    done < <(gawk "${_lesScript}" "${_lesFile}" "${_lesFile}")
}

_lintRunChecks() {
    local _lintRunChecksFile=$1
    local -n _lintRunChecksRef=$2
    local -n _lintRunChecksFixRef=$3

    _lintCheck --expands '(?<!\\)\$\{[1-9]\}'                 "${_lintRunChecksFile}" '${N} positional param with braces — use $N'         BRACED_POSITIONAL     _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck --expands '(?<!\\)\$\{[#@?!*]\}'               "${_lintRunChecksFile}" '${special} param with braces — use $# $@ $* $? $!'  BRACED_SPECIAL        _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '^\s*set\s+(-[a-zA-Z]*[eu]|-o\s+pipefail)' \
                                                    "${_lintRunChecksFile}" 'strict mode not allowed in rayvn scripts'            STRICT_MODE           _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck --expands '`'                                   "${_lintRunChecksFile}" 'backtick command substitution — use ${ cmd; }'       CMD_SUB               _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck --expands '(?<!\\)\$\([^(]'                    "${_lintRunChecksFile}" 'old-style $() command substitution — use ${ cmd; }'   CMD_SUB               _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '(?:^|[ \t;])\[(?!\[)[ \t]'         "${_lintRunChecksFile}" 'single-bracket test — use [[ ]]'                      NONE                  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '[ \t]-(?:lt|gt|le|ge|eq|ne)[ \t]'  "${_lintRunChecksFile}" 'arithmetic operator in [[ ]] — use (( ))'             NONE                  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '\(\([^ ]'                           "${_lintRunChecksFile}" 'missing space after (( operator'                     SPACE_AFTER_DPARENS   _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '[^ ]\)\)'                           "${_lintRunChecksFile}" 'missing space before )) operator'                    SPACE_BEFORE_DPARENS  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '(?:^|[ \t])\[\[[^ :]'              "${_lintRunChecksFile}" 'missing space after [[ operator'                     SPACE_AFTER_DBRACKET  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '[^ \t:\]]\]\]'                      "${_lintRunChecksFile}" 'missing space before ]] operator'                    SPACE_BEFORE_DBRACKET _lintRunChecksRef _lintRunChecksFixRef # lint-ok
    _lintCheck '^[ \t]*(?!function[ \t])(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+[ \t]*\(' \
                                                    "${_lintRunChecksFile}" 'function name not camelCase'                           NONE                  _lintRunChecksRef _lintRunChecksFixRef \
                                                    '^[ \t]*\K(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+(?=[ \t]*\()'
    _lintCheck '^[ \t]*function[ \t]+(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+' \
                                                    "${_lintRunChecksFile}" 'function name not camelCase'                           NONE                  _lintRunChecksRef _lintRunChecksFixRef \
                                                    'function[ \t]+\K(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+(?=[ \t])'
    _lintCheck '^[ \t]*(?:local|declare)(?:[ \t]+-[a-zA-Z]+)*[ \t]+[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+' \
                                                    "${_lintRunChecksFile}" 'variable name not camelCase'                           NONE                  _lintRunChecksRef _lintRunChecksFixRef \
                                                    '(?:local|declare)(?:[ \t]+-[a-zA-Z]+)*[ \t]+\K[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+(?=[ \t=]|$)'
    _lintCheck '^[ \t]*(?:local|declare)[ \t]+-n[ \t]+[a-zA-Z_][a-zA-Z0-9]*_?(?<!Ref)(?<!Ref_)(?=[= \t]|$)' \
                                                    "${_lintRunChecksFile}" 'nameref name should end in Ref'                        NONE                  _lintRunChecksRef _lintRunChecksFixRef \
                                                    '(?:local|declare)[ \t]+-n[ \t]+\K[a-zA-Z_][a-zA-Z0-9]*_?(?<!Ref)(?<!Ref_)(?=[= \t]|$)'
    _lintCheck --expands '(?<!\\)\$(?!\{)[a-zA-Z_][a-zA-Z0-9_]+' \
                                                    "${_lintRunChecksFile}" 'named var without ${} — use ${varName}'               BARE_NAMED_VAR        _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '\[\[\s+\$\{[^}]+\}\s+\]\]'         "${_lintRunChecksFile}" 'bare [[ ${var} ]] — use [[ -n ${var} ]]'             BRACKET_VAR_NONEMPTY  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '\[\[\s+!\s+\$\{[^}]+\}\s+\]\]'     "${_lintRunChecksFile}" 'bare [[ ! ${var} ]] — use [[ -z ${var} ]]'           BRACKET_VAR_EMPTY     _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '^\s*(then|do)\s*(#.*)?$'           "${_lintRunChecksFile}" 'standalone then/do — use ; then or ; do on same line'     NONE                  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '\|\s*while\b'                       "${_lintRunChecksFile}" 'pipe to while — use process substitution: while ... done < <(cmd)' \
                                                                                                                                        NONE                  _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '\breadarray\b'                      "${_lintRunChecksFile}" 'readarray — use mapfile instead'                          READARRAY             _lintRunChecksRef _lintRunChecksFixRef
    _lintCheck '(?:<<<(?!\s)|<>(?!\s)|[0-9]*(?:>>(?!\s)|(?<!\\)>(?![>&(=\s])|(?<!<)(?<!\\)<(?![<>&(=\s]))|&>>(?!\s)|&>(?![>\s]))' \
                                                    "${_lintRunChecksFile}" 'redirect operator without space — e.g. 2> /dev/null not 2>/dev/null' \
                                                                                                                                        REDIRECT_NO_SPACE     _lintRunChecksRef _lintRunChecksFixRef

    _lintGawkCheck "${_lintUnquotedReplacementScript}" "${_lintRunChecksFile}" \
        'unquoted expansion in a replacement, where an & is special — use ${var//pattern/"${value}"}' _lintRunChecksRef

    # Stateful gawk check: local/declare combined with command substitution assignment.
    # Prefer: local foo; foo=${ cmd; }  so that || fail can be used on the assignment.
    # Excludes declare -g* (global/readonly) because splitting would create a readonly-empty var.
    local _localCmdSubScript='
        NR == FNR { next }
        /^[[:space:]]*local([[:space:]]+-[a-zA-Z]+)*[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*=/ && /\$\{[[:space:]]/ {
            if (!match($0, /local([[:space:]]+-[a-zA-Z]+)*[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*=/)) next
            depth = 0; found = 0
            for (i = RSTART + RLENGTH; i <= length($0); i++) {
                c = substr($0, i, 1)
                if (c == "$" && substr($0, i+1, 2) == "{ ") { found = 1; depth++; i += 2 }
                else if (c == "{")                            { depth++ }
                else if (c == "}" && depth > 0)              { depth-- }
                else if (c == ";" && depth == 0)             { break }
            }
            if (found) print FNR ":" $0
        }
    '
    _lintGawkCheck "${_localCmdSubScript}" "${_lintRunChecksFile}" \
        'local+cmd-sub assign — prefer: local foo; foo=${ cmd; }' \
        _lintRunChecksRef LOCAL_CMD_SUB _lintRunChecksFixRef

    # Stateful gawk check: implicit global — assignment inside a function to a variable not
    # declared local/declare in that function. Requires local or declare -g (explicit global).
    # Two-pass: pass 1 collects all declare -g* names (file-level globals, e.g. from _init_*);
    # pass 2 flags bare assignments to variables not in either localVars or fileGlobals.
    local _implicitGlobalsScript='
        NR == FNR {
            if (match($0, /declare[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*g[a-zA-Z]*[[:space:]]+(.*)/, m)) {
                n = split(m[2], parts, " ")
                for (i = 1; i <= n; i++) {
                    if (parts[i] ~ /^-/) continue
                    if (parts[i] !~ /^[a-zA-Z_]/) break
                    match(parts[i], /^[a-zA-Z_][a-zA-Z0-9_]*/)
                    fileGlobals[substr(parts[i], 1, RLENGTH)] = 1
                    if (parts[i] ~ /=/) break
                }
            }
            next
        }

        BEGIN { depth = 0; isPrivate = 0 }
        /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }

        # Track function body depth and whether we are in a private (_*) function.
        # Private functions are excluded from this check: they legitimately access
        # caller-scope locals via bash dynamic scoping.
        /^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\).*\{[[:space:]]*(#.*)?$/ ||
        /^function[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*.*\{[[:space:]]*(#.*)?$/ {
            if (depth == 0) {
                match($0, /(function[[:space:]]+)?([a-zA-Z_][a-zA-Z0-9_]*)/, m)
                isPrivate = (m[2] ~ /^_/ || m[2] == "init"); delete localVars
            }
            depth++; next
        }
        /^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\)[[:space:]]*(#.*)?$/ ||
        /^function[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*(#.*)?$/ {
            if (depth == 0) {
                match($0, /(function[[:space:]]+)?([a-zA-Z_][a-zA-Z0-9_]*)/, m)
                isPrivate = (m[2] ~ /^_/ || m[2] == "init"); delete localVars
            }
            next
        }
        /^[[:space:]]*\{[[:space:]]*(#.*)?$/ { depth++; next }
        /^[[:space:]]*\}[[:space:]]*(#.*)?$/ {
            if (depth > 0) depth--
            if (depth == 0) { isPrivate = 0; delete localVars }
            next
        }

        # Track all local/declare (non-global) variable declarations in current function.
        # Handles: local foo, local -a foo, local -n fooRef=$1, local foo bar, local foo=val
        depth > 0 && /^[[:space:]]*(local|declare)[[:space:]]/ &&
        !/declare[[:space:]]+-[a-zA-Z]*g[a-zA-Z]*[[:space:]]/ {
            line = $0
            gsub(/^[[:space:]]*(local|declare)[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*/, "", line)
            n = split(line, parts, " ")
            for (i = 1; i <= n; i++) {
                if (match(parts[i], /^([a-zA-Z_][a-zA-Z0-9_]*)/, m) && m[1] != "")
                    localVars[m[1]] = 1
            }
            next
        }

        # Skip explicit declare -g* (intentional globals are fine)
        depth > 0 && /declare[[:space:]]+-[a-zA-Z]*g[a-zA-Z]*[[:space:]]/ { next }

        # Flag bare assignments in public functions to variables neither local to this
        # function nor declared global in the file. Private functions (_*) are excluded:
        # they use dynamic scoping to access caller-scope locals intentionally.
        !isPrivate && depth > 0 && /^[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[+]?=/ {
            if ($0 ~ /^[[:space:]]*(local|declare|export|readonly|function)[[:space:]]/) next
            if ($0 ~ /^[[:space:]]*[a-zA-Z_][a-zA-Z0-9_]*\[/)                          next  # array subscript
            if ($0 ~ /^[[:space:]]*(IFS|PIPESTATUS|REPLY|SECONDS|PATH)[+]?=/)             next  # special vars
            if ($0 ~ /^[[:space:]]*[A-Z_][A-Z0-9_]*=.+[[:space:]]+[a-zA-Z\/]/)        next  # inline env-var override (VAR=val cmd)
            if (match($0, /^[[:space:]]*([a-zA-Z_][a-zA-Z0-9_]*)[+]?=/, m) && m[1] != "") {
                if (!(m[1] in localVars) && !(m[1] in fileGlobals)) print FNR ":" $0
            }
        }

        # Loop variables are assigned too: for NAME in ..., and for (( NAME = ...
        !isPrivate && depth > 0 && /for/ {
            code = $0
            gsub(/"([^"\\]|\\.)*"/, "\"\"", code) # e.g. generated code in an echo
            if (match(code, /(^|[;&|[:space:]])for[[:space:]]+([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]+in([[:space:]]|;|$)/, m) ||
                match(code, /(^|[;&|[:space:]])for[[:space:]]*\(\([[:space:]]*([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*=/, m)) {
                if (!(m[2] in localVars) && !(m[2] in fileGlobals)) print FNR ":" $0
            }
        }
    '
    _lintGawkCheck "${_implicitGlobalsScript}" "${_lintRunChecksFile}" \
        'implicit global — use local or declare -g' _lintRunChecksRef
}

# Apply fixes only to the specific lines flagged by _lintRunChecks.
# Non-deletion fixes are applied first; line deletions are applied last in
# descending order so that earlier line numbers remain valid.
_fixFile() {
    local file="$1"
    local -n _fixFileActionsRef=$2
    local backup="${file}.lint-bak"

    cp "${file}" "${backup}" || fail "could not create backup of" path "${file}"

    local action lineNum fixType
    local -a toDelete=()

    for action in "${_fixFileActionsRef[@]}"; do
        lineNum="${action%%:*}"
        fixType="${action#*:}"
        if [[ "${fixType}" == STRICT_MODE ]]; then
            toDelete+=("${lineNum}")
        else
            _fixLine "${file}" "${lineNum}" "${fixType}"
        fi
    done

    if (( ${#toDelete[@]} > 0 )); then
        local -a sortedDeletes=()
        while IFS= read -r lineNum; do
            sortedDeletes+=("${lineNum}")
        done < <(printf '%s\n' "${toDelete[@]}" | sort -rn)
        for lineNum in "${sortedDeletes[@]}"; do
            gsed -i "${lineNum}d" "${file}"
        done
    fi

    if ! bash -n "${file}" 2> /dev/null; then
        cp "${backup}" "${file}"
        rm -f "${backup}"
        return 1
    fi

    rm -f "${backup}"
    return 0
}

_fixLine() {
    local file=$1
    local lineNum=$2
    local fixType=$3

    case ${fixType} in
        BRACED_POSITIONAL)
            gsed -i -E "${lineNum}"'s/\$\{([1-9])\}/\$\1/g' "${file}" ;;
        BRACED_SPECIAL)
            gsed -i -E "${lineNum}"'{s/\$\{@\}/\$@/g; s/\$\{#\}/\$#/g; s/\$\{\*\}/\$*/g; s/\$\{[?]\}/\$?/g; s/\$\{!\}/\$!/g}' "${file}" ;;
        SPACE_AFTER_DPARENS)
            gsed -i -E "${lineNum}"'s/\(\(([^ ])/\(\( \1/g' "${file}" ;;
        SPACE_BEFORE_DPARENS)
            gsed -i -E "${lineNum}"'s/([^ ])\)\)/\1 \)\)/g' "${file}" ;; # lint-ok
        SPACE_AFTER_DBRACKET)
            gsed -i -E "${lineNum}"'s/([[:blank:]])\[\[([^ :])/\1[[ \2/g' "${file}" ;;
        SPACE_BEFORE_DBRACKET)
            gsed -i -E "${lineNum}"'s/([^] [:blank:]:])\]\]/\1 \]\]/g' "${file}" ;; # lint-ok
        BARE_NAMED_VAR)
            gsed -i -E "${lineNum}"'s/\$([a-zA-Z_][a-zA-Z0-9_]+)/\${\1}/g' "${file}" ;;
        BRACKET_VAR_NONEMPTY)
            gsed -i -E "${lineNum}"'s/\[\[ (\$\{[^}]+\}) \]\]/[[ -n \1 ]]/g' "${file}" ;;
        BRACKET_VAR_EMPTY)
            gsed -i -E "${lineNum}"'s/\[\[ ! (\$\{[^}]+\}) \]\]/[[ -z \1 ]]/g' "${file}" ;;
        CMD_SUB)
            gawk -i inplace -v target="${lineNum}" "${_lintCmdSubConverter}" "${file}" ;;
        READARRAY)
            gsed -i -E "${lineNum}"'s/\breadarray\b/mapfile/g' "${file}" ;;
        REDIRECT_NO_SPACE)
            gsed -i -E "${lineNum}"'s/<<<([^ \t])/<<< \1/g' "${file}"
            gsed -i -E "${lineNum}"'s/<>([^ \t])/<> \1/g' "${file}"
            gsed -i -E "${lineNum}"'s/([0-9]*|&)(>>)([^ \t])/\1\2 \3/g' "${file}"
            gsed -i -E "${lineNum}"'s/(&>)([^ \t>])/\1 \2/g' "${file}"
            gsed -i -E "${lineNum}"'s/([0-9]*)>([^ \t>&(=])/\1> \2/g' "${file}"
            gsed -i -E "${lineNum}"'s/([0-9]*)<([^ \t<>&(=])/\1< \2/g' "${file}" ;;
        LOCAL_CMD_SUB)
            # Case 1: value is double-quoted cmd sub → drop outer quotes
            # Uses .* to handle inner " (e.g. "${ cmd "${var}"; }")
            gsed -i -E "${lineNum}"'s/^([[:space:]]*)(local([[:space:]]+-[a-zA-Z]+)*[[:space:]]+)([a-zA-Z_][a-zA-Z0-9_]*)="(\$\{.*;[[:space:]]*\})"([[:space:]].*)?$/\1\2\4; \4=\5\6/' "${file}"
            # Case 2: value is unquoted cmd sub
            gsed -i -E "${lineNum}"'s/^([[:space:]]*)(local([[:space:]]+-[a-zA-Z]+)*[[:space:]]+)([a-zA-Z_][a-zA-Z0-9_]*)=(\$\{[[:space:]].*)$/\1\2\4; \4=\5/' "${file}"
            # Case 3: value has content around the cmd sub — keep value as-is
            gsed -i -E "${lineNum}"'s/^([[:space:]]*)(local([[:space:]]+-[a-zA-Z]+)*[[:space:]]+)([a-zA-Z_][a-zA-Z0-9_]*)=(.*\$\{.*;[[:space:]]*\}.*)$/\1\2\4; \4=\5/' "${file}" ;;
    esac
}

_lintCheck() {
    local expands=0 # matches are expansions, e.g. $(...), which are live in double quotes: skip only single-quoted text
    [[ $1 == --expands ]] && { expands=1; shift; }
    local pattern=$1
    local file=$2
    local message=$3
    local fixType=$4
    local -n _lintCheckFindingsRef=$5
    local -n _lintCheckFixesRef=$6
    local extractPattern="${7:-}"
    local match lineNum lineContent

    while IFS= read -r match; do
        lineNum="${match%%:*}"
        lineContent="${match#*:}"
        [[ "${lineContent}" =~ ^[[:space:]]*\# ]] && continue
        [[ "${lineContent}" =~ '#'[[:space:]]*'lint-ok' ]] && continue
        # Skip matches inside quoted strings (single or double)
        local strippedContent
        if (( expands )); then
            strippedContent=${ printf '%s\n' "${lineContent}" | gawk "${_lintSingleQuotedBlanker}"; }
        else
            strippedContent=${ printf '%s' "${lineContent}" | gsed -e "s/'[^']*'/ /g" -e 's/"[^"]*"/ /g'; }
        fi
        _lintGrep "${pattern}" <<< "${strippedContent}" > /dev/null 2>&1 || continue
        local displayMessage="${message}"
        if [[ -n "${extractPattern}" ]]; then
            local extracted
            extracted=${ _lintGrep "${extractPattern}" <<< "${lineContent}" | head -1; }
            [[ -n "${extracted}" ]] && displayMessage+=" '${extracted}'"
        fi
        _lintCheckFindingsRef+=("    line ${lineNum}  ${displayMessage}")
        if [[ "${fixType}" == CMD_SUB ]]; then
            # Fixable only when every substitution on the line can safely be converted
            printf '%s\n' "${lineContent}" | gawk "${_lintCmdSubConverter}" > /dev/null || continue
        fi
        [[ "${fixType}" != NONE ]] && _lintCheckFixesRef+=("${lineNum}:${fixType}")
    done < <(_lintGrep "${pattern}" "${file}")
}

_lintGrep() {
    local pattern=$1
    local file="${2:-}"
    # grep -P (Perl regex) is required. On Linux and nix-wrapped rayvn, 'grep' is GNU grep.
    # On macOS without nix, fall back to ggrep (GNU grep via Homebrew).
    local grepCmd=grep
    (( onMacOS )) && ! grep -P '' /dev/null 2> /dev/null && grepCmd=ggrep
    if [[ -n "${file}" ]]; then
        ${grepCmd} -nP "${pattern}" "${file}" 2> /dev/null
    else
        ${grepCmd} -oP "${pattern}" 2> /dev/null
    fi
}

# Run a stateful gawk script against a file and collect findings. The script must output
# "lineNum:lineContent" for each violation. Optional 5th/6th args enable auto-fix support.
_lintGawkCheck() {
    local awkScript=$1
    local file=$2
    local message=$3
    local -n _lintGawkFindingsRef=$4
    local fixType="${5:-NONE}"
    local _lintGawkFixesVarName="${6:-}"
    local _hasGawkFixes=0
    [[ "${fixType}" != NONE && -n "${_lintGawkFixesVarName}" ]] && _hasGawkFixes=1
    (( _hasGawkFixes )) && local -n _lintGawkFixesRef=${_lintGawkFixesVarName}
    local match lineNum lineContent

    while IFS= read -r match; do
        lineNum="${match%%:*}"
        lineContent="${match#*:}"
        [[ "${lineContent}" =~ '#'[[:space:]]*'lint-ok' ]] && continue
        _lintGawkFindingsRef+=("    line ${lineNum}  ${message}")
        (( _hasGawkFixes )) && _lintGawkFixesRef+=("${lineNum}:${fixType}")
    done < <(gawk "${awkScript}" "${file}" "${file}")
}
