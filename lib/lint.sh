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

    # A gawk program that reads a bash file, following its quotes, heredocs, expansions, arithmetic and =~ regexes from
    # line to line, and keeps for each line some views of it. Each has the same columns as the line, but what the view
    # leaves out is blanked, with \001 (which no check matches), or, for comments, with spaces:
    #   codes    what bash runs: no quoted text, regexes, heredocs or insides of ${...}, nor < and > in arithmetic
    #   expands  where expansions are live: also double-quoted text, regexes and heredocs, unless the word is quoted
    #   opsOf    only the (( )) and [[ ]] that are operators, not e.g. the parentheses of a regex, and white space
    #   wordsOf  only what is code at the level the line starts at, not in an expansion or a quote
    # The text view (texts) is the line itself, without single-quoted text and heredocs, but with its comments. Lines from
    # a comment "# lint-skip-start" to "# lint-skip-end" are empty in all. clean says whether a line starts in code, rather
    # than in quotes, a heredoc etc., and whole whether it ends at the level it starts at. It keeps a stack of the open
    # contexts, as quoting starts afresh in each command substitution, even in double quotes. After a program that uses
    # it, sp > 0 means that it lost its way (bash -n has passed), and skipFrom that a skipped part has no end.

    # lint-skip-start (a gawk program)
    declare -gr _lintScanner='
    # The kinds of context: T top level, C ${ ...; }, P $(...) or parentheses in one, K backquotes, A ((...)), Q
    # parentheses in one, X a subscript that is assigned to or $[...], B ${...}, D "...", S single quotes, E $-single quotes, H a heredoc, R the regex after =~
    function push(k) { sp++; kind[sp] = k; aux[sp] = ""; cases[sp] = 0 }
    function pop() { sp-- }
    function isCode(k) { return k ~ /[TCPK]/ }
    # Adds text to each view as it is, or blanked. Args: whether shown in the code, expansions and operators views
    function emit(text, inCode, inExpand, inOps,    f, spaced) {
        f = substr(FILL, 1, length(text)); spaced = text; gsub(/[^ \t]/, "\001", spaced)
        code = code (inCode ? text : f); expand = expand (inExpand ? text : f); ops = ops (inOps ? text : spaced)
        words = words (sp == lineLevel && isCode(kind[sp]) ? text : f)
        i += length(text)
    }
    function atWordStart(    p) { p = i == 1 ? " " : substr(line, i - 1, 1); return p ~ /[[:space:];&|()`]/ }
    # Reads the heredoc operator and word at i, which bash gives the body of from the next line on
    function readHeredoc(    m, word) {
        match(substr(line, i), /^<<(-?)[ \t]*(([^ \t;&|<>()\\\047"]|\\.|\047[^\047]*\047|"[^"]*")+)/, m)
        if (RLENGTH < 1) { emit("<<", 1, 1, 0); return }
        word = m[2]; heredocs++
        literal[heredocs] = word ~ /[\\\047"]/; tabs[heredocs] = m[1] == "-"
        gsub(/[\\\047"]/, "", word); ends[heredocs] = word
        emit("<<" m[1], 1, 1, 0)
        emit(substr(m[0], length(m[1]) + 3), 0, 0, 0)
    }
    # An expansion or a quote that starts at i, in any context where these are live. Returns whether there was one
    function readExpansion(    k) {
        k = kind[sp]
        if (c2 == "\\\"" && k == "D" && aux[sp] == "escaped") { emit(c2, 0, 0, 0); pop(); return 1 }
        if (c2 == "\\\"" && k == "K" && kind[sp - 1] == "D") { emit(c2, 0, 0, 0); push("D"); aux[sp] = "escaped"; return 1 } # "`a \"b\"`"
        if (c == "\\" && i == n) goesOn = isCode(k)
        if (c == "\\") { emit(substr(line, i, 2), 0, 0, 0); return 1 }
        if (c == "`") {
            if (k == "K") pop(); else { push("K") }
            emit("`", 1, 1, 0); return 1
        }
        if (c != "$") return 0
        if (substr(line, i, 3) == "$((") { emit("$", 1, 1, 0); emit("((", 1, 1, 1); push("A"); return 1 }
        if (c2 == "$(") { emit("$(", 1, 1, 0); push("P"); return 1 }
        if (c2 == "${") {
            if (substr(line, i + 2, 1) ~ /^[ \t|]?$/) { emit("${", 1, 1, 0); push("C") }
            else { emit("${", isCode(k), 1, 0); push("B") }
            return 1
        }
        if (c2 == "$[") { emit("$[", isCode(k), 1, 0); push("X"); return 1 }
        if (c2 == "$$") { emit("$", isCode(k), 1, 0); emit("$", 0, 0, 0); return 1 }
        return 0
    }
    function readQuote() {
        if (c == "\"") { emit(c, isCode(kind[sp]), 1, 0); push("D"); return 1 }
        if (c == "\047") { emit(c, isCode(kind[sp]), 0, 0); push("S"); return 1 }
        if (c2 == "$\047") { emit(c2, isCode(kind[sp]), 0, 0); push("E"); return 1 }
        return 0
    }
    # Whether what is at i can be a command, e.g. not an argument
    function atCommand() {
        return substr(line, 1, i - 1) ~ /(^|[;&|({)`]|(^|[[:space:];&|({)])(if|elif|then|else|while|until|do|!))[[:space:]]*$/
    }
    function readCode(k,    word, m) {
        if (c == "#" && atWordStart()) {
            word = substr(line, i); f = sprintf("%*s", length(word), "")
            code = code f; expand = expand f; ops = ops f; words = words f; i = n + 1
            return
        }
        if (readQuote()) return
        if (c2 == "((" && substr(line, 1, i - 1) ~ /(^|[[:space:];&|({)`])(if|elif|then|else|while|until|do|for|!)$/) {
            emit("((", 1, 1, 1); push("A"); return
        }
        if (atWordStart()) {
            if (match(substr(line, i), /^[a-zA-Z_][a-zA-Z0-9_]*\[.*\]\+?=/)) {
                match(substr(line, i), /^[a-zA-Z0-9_]+\[/); emit(substr(line, i, RLENGTH), 1, 1, 0); push("X"); return
            }
            if (c2 == "((") { emit("((", 1, 1, 1); push("A"); return }
            if (c2 == "[[" && substr(line, i + 2, 1) != ":") { emit("[[", 1, 1, 1); inTest[sp] = 1; return }
            if (k == "P" && atCommand() && match(substr(line, i), /^(case|esac)([[:space:];)]|$)/, m)) {
                if (m[1] == "case") cases[sp]++; else if (cases[sp]) cases[sp]--
                emit(m[1], 1, 1, 0)
                return
            }
        }
        if (inTest[sp] && match(substr(line, i), /^\[[!^]?([^][[:space:]$"\047\\]|\[:[a-z]+:\])+\]/)) { # e.g. [[:blank:]]
            emit(substr(line, i, RLENGTH), 1, 1, 0); return
        }
        if (inTest[sp] && c2 == "]]" && substr(line, i + 2, 1) ~ /^[[:space:];&|)}]?$/) {
            emit("]]", 1, 1, 1); inTest[sp] = 0; return
        }
        if (inTest[sp] && match(substr(line, i), /^=~[ \t]+/)) { emit(substr(line, i, RLENGTH), 1, 1, 0); push("R"); return }
        if (c2 == "<<" ) {
            if (substr(line, i, 3) == "<<<") emit("<<<", 1, 1, 0); else readHeredoc()
            return
        }
        if (k == "P" && c == "(") { emit(c, 1, 1, 0); push("P"); return }
        if (k == "P" && c == ")" && !cases[sp]) { pop(); emit(c, 1, 1, 0); return }
        if (k == "C" && c == "{") { emit(c, 1, 1, 0); push("C"); return }
        if (k == "C" && c == "}") { pop(); emit(c, 1, 1, 0); return }
        emit(c, 1, 1, 0)
    }
    function readArithmetic(k) {
        if (readQuote()) return
        if (c == "(") { emit(c, 1, 1, 0); push("Q"); return }
        if (c == ")" && k == "Q") { pop(); emit(c, 1, 1, 0); return }
        if (c2 == "))") { pop(); emit(c2, 1, 1, 1); return }
        if (c == ")") { kind[sp] = "P"; emit(c, 1, 1, 0); return } # it was ( (...) ...), not arithmetic
        emit(c, c !~ /[<>]/, 1, 0)
    }
    # Single quotes pair in ${...} even within double quotes, where they are not removed
    function readParameter() {
        if (c == "}") { pop(); emit(c, isCode(kind[sp]), 1, 0) }
        else if (!readQuote()) emit(c, 0, 1, 0)
    }
    function readSubscript() {
        if (readQuote()) return
        if (c == "]") pop()
        emit(c, c !~ /[<>]/, 1, 0)
        if (c == "[") push("X")
    }
    function readRegex() {
        if (readQuote()) return
        if (c == "(") aux[sp]++
        else if (c == ")" && aux[sp]-- == 0 || c ~ /[[:space:]]/ && !aux[sp]) { pop(); return }
        emit(c, 0, 1, 0)
    }
    function startHeredoc() {
        push("H"); aux[sp] = nextHeredoc = nextHeredoc + 1
    }
    function readLine(    k, text) {
        code = expand = ops = words = ""; i = 1; n = length(line); lineLevel = sp; textLine = ""; goesOn = 0
        while (kind[sp] == "H") {
            text = line; if (tabs[aux[sp]]) sub(/^\t+/, "", text)
            if (kind[sp - 1] == "P" && index(text, ends[aux[sp]] ")") == 1) { # bash takes this for the end too
                emit(substr(line, 1, index(line, ")") - 1), 0, 0, 0); pop()
                break
            }
            if (text != ends[aux[sp]]) break
            pop(); ended = 1
            if (nextHeredoc < heredocs) startHeredoc()
            emit(line, 0, 0, 0); return 1
        }
        inHeredoc = kind[sp] == "H"
        if (inHeredoc && literal[aux[sp]]) { emit(line, 0, 0, 0); return 1 }
        while (i <= n) {
            c = substr(line, i, 1); c2 = substr(line, i, 2); k = kind[sp]; at = i
            if (k == "S") { emit(c, c == "\047" && isCode(kind[sp - 1]), 0, 0); if (c == "\047") pop() }
            else if (k == "E") {
                if (c == "\\") { emit(c2, 0, 0, 0) } else { emit(c, c == "\047" && isCode(kind[sp - 1]), 0, 0); if (c == "\047") pop() }
            }
            else if (readExpansion()) { }
            else if (k == "D") { if (c == "\"") { pop(); emit(c, isCode(kind[sp]), 1, 0) } else emit(c, 0, 1, 0) }
            else if (k == "H") emit(c, 0, 1, 0)
            else if (k == "B") readParameter()
            else if (k == "R") readRegex()
            else if (k == "X") readSubscript()
            else if (k ~ /[AQ]/) readArithmetic(k)
            else readCode(k)
            # The text view: single-quoted text blanked, all else as it is
            if (i > at) textLine = textLine ((k ~ /[SE]/ && kind[sp] == k) ? sprintf("%*s", i - at, "") : substr(line, at, i - at))
        }
        if (kind[sp] == "R" && !aux[sp]) pop()
        if (nextHeredoc < heredocs && isCode(kind[sp]) && !goesOn) startHeredoc() # not yet if in quotes
        return inHeredoc
    }
    function isClean(    s) { for (s = 1; s <= sp; s++) if (!isCode(kind[s])) return 0; return 1 }

    BEGIN { FILL = sprintf("%*s", 100000, ""); gsub(/ /, "\001", FILL); kind[0] = "T"; sp = 0 }
    {
        line = $0; lines[FNR] = line; clean[FNR] = isClean()
        isMarker = clean[FNR] && match(line, /^[[:space:]]*# lint-skip-(start|end)/, marker)
        if (!clean[FNR] && !openedAt) openedAt = FNR - 1; else if (clean[FNR]) openedAt = 0
        level = sp
        hidden = readLine()
        whole[FNR] = sp == level
        if (isMarker && marker[1] == "start" && !skipFrom) skipFrom = FNR
        if (skipFrom || isMarker) { code = expand = ops = words = textLine = "" }
        if (isMarker && marker[1] == "end") skipFrom = 0
        codes[FNR] = code; expands[FNR] = expand; opsOf[FNR] = ops; wordsOf[FNR] = words; texts[FNR] = hidden ? "" : textLine
    }
    '
    # lint-skip-end

    # Writes the views of a file that the checks read, each to a file in dir, and prints a line for each problem.

    # lint-skip-start (a gawk program)
    declare -gr _lintViewsWriter='
    BEGIN { # so that an empty file does not keep those of the one before
        printf "" > (dir "/code"); printf "" > (dir "/expand"); printf "" > (dir "/ops"); printf "" > (dir "/text")
    }
    END {
        for (j = 1; j <= FNR; j++) {
            print codes[j] > (dir "/code"); print expands[j] > (dir "/expand"); print opsOf[j] > (dir "/ops"); print texts[j] > (dir "/text")
        }
        if (skipFrom) print skipFrom ":# lint-skip-start without a # lint-skip-end after it"
        if (sp > 0) print (openedAt ? openedAt : FNR) ":lint cannot follow the quoting from here on"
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
    # of the open contexts, as _lintScanner does; each ${...} also has the part of it that is being read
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
    declare -g _lintViewsDir='' # see _checkLintFile

    # Prints the numbers of the lines that are only a }, as the one that ends a function is, but not those in a heredoc or a
    # string. For rayvn/index.

    declare -gr _lintFunctionEndsScript='
    END { for (j = 1; j <= FNR; j++) if (lines[j] == "}" && (clean[j] || sp > 0)) print j }'

    # Fixes the problem that fix names on the lines in targets, and prints the file; or, with dryRun, prints the numbers of
    # the lines that it would change. Only the columns that a view of the line shows are changed, so never quoted text.
    #
    # Old-style command substitutions, $(...) and `...`, are converted to ${ ...; } only when that is safe: ${ ...; } runs
    # the command in the current shell rather than a subshell, so a command that changes the state of the shell (cd, exit, an
    # assignment, set, read, ...) would change that of the caller. A function can do any of these, so one that runs a function
    # (named in functions), or may do so, is left too, and the dry run prints its line as "LINE by hand".
    # Each must also end on the same line, and a backquoted one must have no backslashes. A line that cannot be converted
    # entirely is left as it is.

    # lint-skip-start (a gawk program)
    declare -gr _lintFixer='
    # Whether a command in b is, or may be, a function: one of the functions, one named by a variable or in quotes, or, if
    # commandsFile is a file of the names of the commands there are, not one of those
    function runsFunction(b,    i, n, c, c2, sp, st, atCommand, w, names) {
        if (!namesRead) { n = split(functions, names, " "); for (i = 1; i <= n; i++) isFunction[names[i]] = 1
            while (commandsFile != "" && (getline w < commandsFile) > 0) isCommand[w] = 1
            namesRead = 1 }
        n = length(b); sp = 1; st[1] = "C"; atCommand = 1
        for (i = 1; i <= n; i++) {
            c = substr(b, i, 1); c2 = substr(b, i, 2)
            if (atCommand && st[sp] == "C" && c ~ /[\\\047"]/) return 1
            if (c == "\\") { i++; atCommand = 0; continue }
            if (c2 == "$(" || c2 == "${") {
                if (atCommand && st[sp] == "C") return 1
                st[++sp] = (c2 == "$(" || substr(b, i + 2, 1) ~ /[[:space:]|]/) ? "C" : "B"; atCommand = st[sp] == "C"; i++
                continue
            }
            if (st[sp] == "B") { if (c == "}") sp--; else if (c == "\"") st[++sp] = "D"; continue }
            if (st[sp] == "D") { if (c == "\"") sp--; continue }
            if (match(substr(b, i), /^([0-9]*|&)[<>]+[&|]?[[:space:]]*/)) { # a redirection
                i += RLENGTH - 1
                if (match(substr(b, i + 1), /^[^[:space:];&|(){}`"$<>]+/)) i += RLENGTH
                else if (atCommand && substr(b, i + 1, 1) != "(") return 1 # not to a plain name, so do not look for its end
                continue
            }
            if (c == "\"") { st[++sp] = "D"; continue }
            if (c ~ /[;&|(`!\n]/) { if (c == "(") st[++sp] = "C"; atCommand = 1; continue }
            if (c ~ /[)}]/) { if (sp > 1) sp--; atCommand = 0; continue }
            if (c ~ /[[:space:]]/ || !atCommand) continue
            if (c == "$") return 1
            if (c == "{") { st[++sp] = "C"; continue }
            match(substr(b, i), /^[^[:space:];&|(){}`"$<>]+/)
            w = substr(b, i, RLENGTH); i += RLENGTH - 1
            if (w in isFunction || (commandsFile != "" && w !~ /\// && !(w in isCommand))) return 1
            atCommand = w ~ /^(if|then|elif|else|while|until|do|time|-p)$/
        }
        return 0
    }
    function unsafe(body,    b) {
        b = body
        gsub(/\047[^\047]*\047/, "\047\047", b)
        if (b ~ /^[[:space:]]*$/ || b ~ /^[[:space:]]*</ || b ~ /<</ || b ~ /\(\(/ || b ~ /\([[:space:]]*\)/) return 1
        if (b ~ /(^|[^[:alnum:]_.-])(cd|pushd|popd|exit|return|break|continue|set|shopt|trap|export|unset|declare|typeset|local|readonly|eval|source|umask|ulimit|read|mapfile|readarray|for|select|exec|shift|alias|unalias|hash|enable|builtin|let|getopts|wait|disown|bind|complete|history|fc|case|BASHPID|BASH_SUBSHELL)([^[:alnum:]_-]|$)/) return 1
        if (b ~ /(^|[;&|({[:space:]])\.[[:space:]]/) return 1
        if (b ~ /(^|[;&|({[:space:]])[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=/) return 1
        if (b ~ /\$\{[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?:?=/) return 1
        if (b ~ /printf[[:space:]].*-v/) return 1
        if (b ~ /(^|[^&>|])&([^&>]|$)/) return 1
        if (b ~ /(^|[[:space:];])#/) return 1
        if (runsFunction(b)) { byHand = 1; return 1 }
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
            if (c2 == "$\047") return 0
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
    function convertLine(t,    s, x, n, i, endAt, body, out) {
        s = lines[t]; x = expands[t]; n = length(s); out = ""
        for (i = 1; i <= n; i++) {
            if (substr(x, i, 2) == "$(" && substr(s, i + 2, 1) != "(") {
                endAt = findClose(s, i + 2)
                if (!endAt) return s
                body = substr(s, i + 2, endAt - i - 2)
                failed = unsafe(body); if (!failed) body = conv(body)
                if (failed) return s
                out = out wrap(body); i = endAt
            } else if (substr(x, i, 1) == "`") {
                endAt = index(substr(s, i + 1), "`")
                body = substr(s, i + 1, endAt - 1)
                if (!endAt || body ~ /\\/ || unsafe(body)) return s
                out = out wrap(body); i += endAt
            } else out = out substr(s, i, 1)
        }
        return out
    }
    # Whether the line before t goes on with it, e.g. it ends with &&
    function isContinued(t) {
        while (--t > 0 && lines[t] ~ /^[ \t]*(#.*)?$/) { }
        return t > 0 && (codes[t] ~ /(&&|\|)[ \t]*$/ || lines[t] ~ /\\$/)
    }
    # local x=${ ...; } becomes local x; x=${ ...; }, unless x is readonly or a nameref, more is declared, the value uses x
    # (a variable of the caller, which local x would hide), or it does not end on the line
    function splitLocal(t,    s, w, m, name, head, value, rest) {
        s = lines[t]; w = wordsOf[t]
        if (!clean[t] || !whole[t] || isContinued(t)) return s
        if (!match(w, /^([ \t]*local(([ \t]+[-+][a-zA-Z]+)*)[ \t]+)([a-zA-Z_][a-zA-Z0-9_]*)=/, m) || m[2] ~ /[rn]/) return s
        name = m[4]; head = m[1]; s = substr(s, RLENGTH + 1); w = substr(w, RLENGTH + 1)
        match(w, /^[^ \t;&|]*/)
        value = substr(s, 1, RLENGTH); rest = substr(w, RLENGTH + 1)
        if (value ~ /^\(/ || rest !~ /^[ \t]*($|;|&&|\|\|)/ || value ~ ("(^|[^a-zA-Z0-9_])" name "([^a-zA-Z0-9_]|$)")) return lines[t]
        rest = substr(s, RLENGTH + 1)
        if (value ~ /^"\$\{ .*\}"$/ && codes[t] ~ /="\$\{ [^"]*("\001*"[^"]*)*\}"/ && codes[t] !~ /}\001/) value = substr(value, 2, length(value) - 2)
        return head name "; " name "=" value rest
    }
    # The space after a redirect operator
    function spaceRedirects(t,    s, v, i, n, op, out) {
        s = lines[t]; v = codes[t]; n = length(s); out = ""
        for (i = 1; i <= n; i += length(op)) {
            if (!match(substr(v, i), /^(&>>|&>|<<<|<<|<>|<&|<\(|>>|>&|>\(|>\||>=|>|<)/)) { op = substr(s, i, 1); out = out op; continue }
            op = substr(v, i, RLENGTH); out = out op
            if (op !~ /^(<<|<&|<\(|>&|>\(|>\||>=)$/ && substr(s, i + RLENGTH, 1) ~ /^[^ \t(]$/) out = out " "
        }
        return out
    }
    # The line with each match of re in a view of it changed
    function replaceIn(view, t, re,    s, out, at, piece) {
        s = lines[t]; out = ""
        while (match(view, re)) {
            at = RSTART; piece = substr(s, at, RLENGTH)
            out = out substr(s, 1, at - 1) changed(piece); s = substr(s, at + RLENGTH); view = substr(view, at + RLENGTH)
        }
        return out s
    }
    function changed(piece) {
        if (fix == "BRACED_POSITIONAL" || fix == "BRACED_SPECIAL") return "$" substr(piece, 3, 1)
        if (fix == "SPACE_AFTER_DPARENS" || fix == "SPACE_AFTER_DBRACKET") return substr(piece, 1, 2) " " substr(piece, 3)
        if (fix == "SPACE_BEFORE_DPARENS" || fix == "SPACE_BEFORE_DBRACKET") return substr(piece, 1, 1) " " substr(piece, 2)
        if (fix == "BARE_NAMED_VAR") return "${" substr(piece, 2) "}"
        if (fix == "BRACKET_VAR_NONEMPTY") sub(/^\[\[[ \t]+/, "[[ -n ", piece)
        if (fix == "BRACKET_VAR_EMPTY") sub(/^\[\[[ \t]+![ \t]+/, "[[ -z ", piece)
        if (fix == "READARRAY") return "mapfile"
        return piece
    }
    function fixed(t) {
        switch (fix) {
            case "BRACED_POSITIONAL": return replaceIn(expands[t], t, @/\$\{[1-9]\}/)
            case "BRACED_SPECIAL": return replaceIn(expands[t], t, @/\$\{[#@?!*]\}/)
            case "BARE_NAMED_VAR": return replaceIn(expands[t], t, @/\$[a-zA-Z_][a-zA-Z0-9_]+/)
            case "SPACE_AFTER_DPARENS": return replaceIn(opsOf[t], t, @/\(\([^ \t]/)
            case "SPACE_BEFORE_DPARENS": return replaceIn(opsOf[t], t, @/[^ \t]\)\)/)
            case "SPACE_AFTER_DBRACKET": return replaceIn(opsOf[t], t, @/\[\[[^ \t]/)
            case "SPACE_BEFORE_DBRACKET": return replaceIn(opsOf[t], t, @/[^ \t]\]\]/)
            case "BRACKET_VAR_NONEMPTY": return replaceIn(codes[t], t, @/\[\[[ \t]+\$\{[^}]+\}[ \t]+\]\]/)
            case "BRACKET_VAR_EMPTY": return replaceIn(codes[t], t, @/\[\[[ \t]+![ \t]+\$\{[^}]+\}[ \t]+\]\]/)
            case "READARRAY": return replaceIn(codes[t], t, @/\<readarray\>/)
            case "REDIRECT_NO_SPACE": return spaceRedirects(t)
            case "CMD_SUB": return convertLine(t)
            case "LOCAL_CMD_SUB": return splitLocal(t)
        }
        return lines[t]
    }
    END {
        count = sp > 0 ? 0 : split(targets, target, " ") # when it lost its way, what seems code can be text
        for (k = 1; k <= count; k++) {
            t = target[k]; byHand = 0; line = fixed(t)
            if (fix == "STRICT_MODE") { # the whole line goes, so it must have nothing else
                deleted[t] = !isContinued(t) && codes[t] ~ /^[ \t]*set([ \t]+-[a-zA-Z]+([ \t]+pipefail)?)+[ \t]*$/
            }
            if (dryRun) { if (deleted[t] || line != lines[t]) print t; else if (byHand) print t " by hand" }
            else lines[t] = line
        }
        if (!dryRun) for (j = 1; j <= FNR; j++) if (!deleted[j]) print lines[j]
    }'
    # lint-skip-end
}

_lintProject() {
    local project=$1
    local -n totalRef_=$2
    local -n fixableRef_=$3
    local fixMode="${4:-}"
    local -n filesRef_=$5 # the files to lint; all of the project's when empty
    local projectRoot="${_rayvnProjects[${project}::project]}"

    [[ -n "${projectRoot}" ]] || fail "project not registered: ${project}"

    echo
    showHeader "project ${project}" "linting bash source files"

    local -a sourceFiles=("${filesRef_[@]}")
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

    (( totalRef_ += projectIssues ))
    (( fixableRef_ += projectFixable ))
}

_collectLintFiles() {
    local projectRoot=$1
    local -n filesRef_=$2
    local file

    for file in "${projectRoot}/lib/"*.sh \
                "${projectRoot}/test/"*.sh \
                "${projectRoot}/tests/"*.sh \
                "${projectRoot}/plugins/"*.sh; do
        [[ -f "${file}" ]] && filesRef_+=("${file}")
    done

    for file in "${projectRoot}/bin/"*; do
        [[ -f "${file}" && -x "${file}" ]] && \
            [[ ! "${file}" =~ \.(rb|py|js|nix)$ ]] && \
            filesRef_+=("${file}")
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
    local -n issuesRef_=$3
    local -n fixableRef_=$4
    local fixMode="${5:-}"
    local relPath="${file#${projectRoot}/}"
    local -a findings=()
    local -a fixes=()
    local shebang; read -r shebang < "${file}"
    [[ "${shebang}" == '#!'* && "${shebang}" != *bash* ]] && { show bold "  ${relPath}" dim " (skipped: not bash)"; return 0; }

    if ! bash -n "${file}" 2> /dev/null; then
        (( issuesRef_ += 1 ))
        show bold "  ${relPath}" "${errorCrossMark}" error " syntax error (skipping lint)" nl
        echo
        return 0
    fi

    _checkLintFile "${file}" "${relPath}" "${projectRoot}" findings fixes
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
            (( issuesRef_ += count ))
            return 0
        fi

        require 'rayvn/prompt'
        local choice=1
        confirm "  Fix ${ plural "${count}" issue; } in ${relPath}?" "Fix" "Skip" choice || choice=1
        echo
        if (( choice == 0 )); then
            if _fixFile "${file}" fixes; then
                _checkLintFile "${file}" "${relPath}" "${projectRoot}" findings fixes
                count=${#findings[@]}
            else
                show warning "  Fix reverted: bash syntax check failed"
                echo
            fi
        fi
    elif [[ "${fixMode}" == fix ]]; then
        if _fixFile "${file}" fixes; then
            _checkLintFile "${file}" "${relPath}" "${projectRoot}" findings fixes
            count=${#findings[@]}
        else
            show warning "  Fix reverted: bash syntax check failed"
            echo
        fi
    fi

    if (( count == 0 )); then
        show bold "  ${relPath}" "${successCheckMark}" success " (fixed)"
    else
        (( issuesRef_ += count ))
        (( fixableRef_ += ${#fixes[@]} ))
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

# Sets the findings of a file's checks, and its fixes (each LINE:TYPE), first writing the views of it that the checks read
# (see _lintScanner). Args: file relPath projectRoot findingsRef fixesRef

_checkLintFile() {
    local file_="$1" relPath_="$2" projectRoot_="$3"
    local -n checkFindingsRef_=$4
    local -n checkFixesRef_=$5
    local -a sourceLines_=() # shared with the checks, for the comments, which the views do not have
    local problem_
    checkFindingsRef_=()
    checkFixesRef_=()
    [[ -n ${_lintViewsDir} ]] || _lintViewsDir="${ makeTempDir; }" || fail
    mapfile -t -O 1 sourceLines_ < "${file_}"
    while IFS= read -r problem_; do
        checkFindingsRef_+=("    line ${problem_%%:*}  ${problem_#*:}")
    done < <(gawk -v dir="${_lintViewsDir}" "${_lintScanner}${_lintViewsWriter}" "${file_}")
    _lintRunChecks "${file_}" checkFindingsRef_ checkFixesRef_
    _lintStructureCheck "${_lintViewsDir}/text" "${relPath_}" checkFindingsRef_ "${file_}" "${projectRoot_}"
}

# Dispatch file-type-specific structure checks (lib vs executable).
# Args: textView relPath findingsRef originalFile projectRoot
_lintStructureCheck() {
    local file_=$1
    local relPath_=$2
    local -n structureFindingsRef_=$3
    local originalFile_=$4
    local projectRoot_=$5

    if [[ "${relPath_}" == lib/* || "${relPath_}" == plugins/* ]]; then
        _lintLibStructure "${file_}" structureFindingsRef_
        _lintNameClashes "${file_}" structureFindingsRef_
    elif [[ "${relPath_}" == bin/* || "${relPath_}" == test/* || "${relPath_}" == tests/* ]]; then
        _lintExecStructure "${file_}" structureFindingsRef_
        _lintShadowedFunctions "${originalFile_}" "${projectRoot_}" structureFindingsRef_
    fi
}

# Library check: a public function that is given the name of a variable cannot reach it if one of its own locals has that
# name. So each local of such a function must be named so that no caller's is: with a trailing '_', or, for a nameref, as
# the function with 'Ref' after it (e.g. indexOfRef). It is one if it uses a positional parameter, or a local set from
# one, as a name: in a nameref, ${!name}, printf -v, read, mapfile, unset, declare -p or [[ -v ]]. One that only passes
# the name on to another function is not found. Args: lintFile findingsRef

_lintNameClashes() {
    local clashScript='
        # Fills names with what the local (or declare) statements of a line declare, and values with what each is set to
        function readLocals(line,    rest, c, i, n, depth, quote, name, value) {
            delete names; delete values; count = 0
            while (match(line, /(^|[;&|{(!]|[[:space:]](then|do|else))[[:space:]]*(local|declare)([[:space:]]+[-+][a-zA-Z]+)*[[:space:]]+/, m)) {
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
    _lintGawkCheck "${clashScript}" "$1" "a caller's variable could have this local's name — end it with '_' (or split the function)" "$2"
}

# Executable check: a function that a script defines before 'source rayvn.up' is replaced, silently, when rayvn.up loads
# a library that defines one of the same name (e.g. a script's own showHeader, once rayvn/core had one). Checks the
# libraries of the script's project, of rayvn, and of the projects it names in quoted PROJECT/LIBRARY args (as in its
# source line and require calls). Reads the original file, since heredocs (e.g. a test's fake command) are skipped by
# their delimiter word, which stripping strings would blank.
_lintShadowedFunctions() {
    local file_=$1
    local projectRoot_=$2
    local -n findingsRef_=$3
    local -a defs=()
    mapfile -t defs < <(gawk "${_lintScriptFunctionsScript}" "${file_}")
    (( ${#defs[@]} )) || return 0

    local -A projects=()
    _lintProjectsUsed "${file_}" "${projectRoot_}" projects

    local project def lineNum name library
    for def in "${defs[@]}"; do
        lineNum=${def%% *}
        name=${def#* }
        for project in "${!projects[@]}"; do
            _lintLoadLibraryFunctions "${project}"
            library="${_lintLibraryFunctions[${project}::${name}]:-}"
            [[ -n ${library} ]] || continue
            findingsRef_+=("    line ${lineNum}  ${name}() is replaced by ${library}'s when rayvn.up loads it — rename it")
            break
        done
    done
}

# Adds the projects whose libraries a file can use as keys: its own, rayvn, and those it names in quoted PROJECT/LIBRARY
# args. Args: file projectRoot projectsRef

_lintProjectsUsed() {
    local file_=$1 projectRoot_=$2
    local -n usedProjectsRef_=$3
    local key_ project_
    usedProjectsRef_[rayvn]=1
    for key_ in "${!_rayvnProjects[@]}"; do
        [[ ${key_} == *::project && ${_rayvnProjects[${key_}]} == "${projectRoot_}" ]] && usedProjectsRef_[${key_%::project}]=1
    done
    for project_ in ${ grep -oE "['\"][a-zA-Z0-9_-]+/[a-zA-Z0-9_-]+['\"]" "${file_}" | tr -d "'\"" | cut -d/ -f1 | sort -u; }; do
        [[ -n ${_rayvnProjects[${project_}::project]:-} ]] && usedProjectsRef_[${project_}]=1
    done
}

# Prints the names of the functions that a file's commands can be: those it defines, and those of the libraries it can
# use, but not rayvn's echo, which does only what bash's does. Args: file

_lintFunctionsUsed() {
    local file_=$1
    local -A projects_=()
    local project_ key_
    gawk 'match($0, /^[[:space:]]*(function[[:space:]]+)?([^[:space:]()$"=;&|<>]+)[[:space:]]*\(\)/, m) { print m[2]; next }
          match($0, /^[[:space:]]*function[[:space:]]+([^[:space:]()$"=;&|<>]+)/, m) { print m[1] }' "${file_}"
    _lintProjectsUsed "${file_}" "${file_%/*/*}" projects_
    for project_ in "${!projects_[@]}"; do _lintLoadLibraryFunctions "${project_}"; done
    for key_ in "${!_lintLibraryFunctions[@]}"; do
        [[ -v projects_[${key_%%::*}] && ${key_} != rayvn::echo ]] && echo "${key_#*::}"
    done
}

# If a file sources another, other than rayvn.up, whose functions are not known, prints the path of a file with the names
# of all the commands there are, so that any other can be taken for one. Args: file

_lintCommandsIfSourcing() {
    grep -E '(^|[;&|{[:space:]])(source|\.)[[:space:]]+[^[:space:]]' "$1" | grep -vE '^[[:space:]]*#|rayvn\.up' > /dev/null || return 0
    local commandsFile="${_lintViewsDir}/commands"
    [[ -s ${commandsFile} ]] ||
        "${BASH}" --norc --noprofile -c 'compgen -k; compgen -b; compgen -c' > "${commandsFile}" || fail
    echo "${commandsFile}"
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
    local -n findingsRef_=$3

    # Test scripts generate parsers at runtime (or in fixtures); only bin/lib commit generated blocks
    [[ "${relPath}" == test/* || "${relPath}" == tests/* ]] && return 0
    grep -qE '^#[[:space:]]*(rayvn:args|rayvn:cli)[[:space:]]' "${file}" || return 0
    require 'rayvn/args'
    if ! ( updateParser --check "${file}" ) > /dev/null 2>&1; then
        local lineNum; lineNum=${ grep -n '^ARGS_PARSER_BEGIN=' "${file}" | cut -d: -f1; }
        findingsRef_+=("    line ${lineNum:-1}  generated parser or completions stale or missing — run 'rayvn args ${relPath}'")
    fi
}

# Library check: flag top-level statements that are not function definitions,
# declarations, or variable assignments.  Such "open code" runs at source time
# and almost certainly belongs inside a function or an executable instead.
_lintLibStructure() {
    local file_=$1
    local -n findingsRef_=$2
    local script_='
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
        findingsRef_+=("    line ${lineNum}  open code in library — move inside a function")
    done < <(gawk "${script_}" "${file_}" "${file_}")
}

# Executable check: flag any non-blank, non-comment line appearing after main "$@".
# source rayvn.up and main "$@" must be the last statements in an executable.
_lintExecStructure() {
    local file_=$1
    local -n findingsRef_=$2
    local script_='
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
        findingsRef_+=("    line ${lineNum}  code after main \"\$@\" — source rayvn.up and main must be last")
    done < <(gawk "${script_}" "${file_}" "${file_}")
}

_lintRunChecks() {
    local file_=$1 # only for the fixes: the checks read its views
    local -n allFindingsRef_=$2
    local -n allFixesRef_=$3

    _lintCheck expand '(?<!\\)\$\{[1-9]\}' \
        '${N} positional param with braces — use $N' BRACED_POSITIONAL allFindingsRef_ allFixesRef_
    _lintCheck expand '(?<!\\)\$\{[#@?!*]\}' \
        '${special} param with braces — use $# $@ $* $? $!' BRACED_SPECIAL allFindingsRef_ allFixesRef_
    _lintCheck code '^\s*set\s+(-[a-zA-Z]*[eu]|-o\s+pipefail)' \
        'strict mode not allowed in rayvn scripts' STRICT_MODE allFindingsRef_ allFixesRef_
    _lintCheck expand '`' \
        'backtick command substitution — use ${ cmd; }' CMD_SUB allFindingsRef_ allFixesRef_
    _lintCheck expand '(?<!\\)\$\((?!\()' \
        'old-style $() command substitution — use ${ cmd; }' CMD_SUB allFindingsRef_ allFixesRef_
    _lintCheck code '(?:^|[ \t;])\[(?!\[)[ \t]' \
        'single-bracket test — use [[ ]]' NONE allFindingsRef_ allFixesRef_
    _lintCheck code '[ \t]-(?:lt|gt|le|ge|eq|ne)[ \t]' \
        'arithmetic operator in [[ ]] — use (( ))' NONE allFindingsRef_ allFixesRef_
    _lintCheck ops '\(\([^ \t]' \
        'missing space after (( operator' SPACE_AFTER_DPARENS allFindingsRef_ allFixesRef_
    _lintCheck ops '[^ \t]\)\)' \
        'missing space before )) operator' SPACE_BEFORE_DPARENS allFindingsRef_ allFixesRef_
    _lintCheck ops '\[\[[^ \t]' \
        'missing space after [[ operator' SPACE_AFTER_DBRACKET allFindingsRef_ allFixesRef_
    _lintCheck ops '[^ \t]\]\]' \
        'missing space before ]] operator' SPACE_BEFORE_DBRACKET allFindingsRef_ allFixesRef_
    _lintCheck code '^[ \t]*(?!function[ \t])(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+[ \t]*\(' \
        'function name not camelCase' NONE allFindingsRef_ allFixesRef_ \
        '^[ \t]*\K(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+(?=[ \t]*\()'
    _lintCheck code '^[ \t]*function[ \t]+(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+' \
        'function name not camelCase' NONE allFindingsRef_ allFixesRef_ \
        'function[ \t]+\K(?!_init_)[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+(?=[ \t])'
    _lintCheck code '^[ \t]*(?:local|declare)(?:[ \t]+[-+][a-zA-Z]+)*[ \t]+[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+' \
        'variable name not camelCase' NONE allFindingsRef_ allFixesRef_ \
        '(?:local|declare)(?:[ \t]+[-+][a-zA-Z]+)*[ \t]+\K[a-zA-Z_][a-zA-Z0-9]*(?:_[a-z][a-zA-Z0-9]*)+(?=[ \t=]|$)'
    _lintCheck code '^[ \t]*(?:local|declare)[ \t]+-n[ \t]+[a-zA-Z_][a-zA-Z0-9]*_?(?<!Ref)(?<!Ref_)(?=[= \t]|$)' \
        'nameref name should end in Ref' NONE allFindingsRef_ allFixesRef_ \
        '(?:local|declare)[ \t]+-n[ \t]+\K[a-zA-Z_][a-zA-Z0-9]*_?(?<!Ref)(?<!Ref_)(?=[= \t]|$)'
    _lintCheck expand '(?<!\\)\$(?!\{)[a-zA-Z_][a-zA-Z0-9_]+' \
        'named var without ${} — use ${varName}' BARE_NAMED_VAR allFindingsRef_ allFixesRef_
    _lintCheck code '\[\[\s+\$\{[^}]+\}\s+\]\]' \
        'bare [[ ${var} ]] — use [[ -n ${var} ]]' BRACKET_VAR_NONEMPTY allFindingsRef_ allFixesRef_
    _lintCheck code '\[\[\s+!\s+\$\{[^}]+\}\s+\]\]' \
        'bare [[ ! ${var} ]] — use [[ -z ${var} ]]' BRACKET_VAR_EMPTY allFindingsRef_ allFixesRef_
    _lintCheck code '^\s*(then|do)\s*(#.*)?$' \
        'standalone then/do — use ; then or ; do on same line' NONE allFindingsRef_ allFixesRef_
    _lintCheck code '\|\s*while\b' \
        'pipe to while — use process substitution: while ... done < <(cmd)' NONE allFindingsRef_ allFixesRef_
    _lintCheck code '\breadarray\b' \
        'readarray — use mapfile instead' READARRAY allFindingsRef_ allFixesRef_
    _lintCheck code '(?:<<<(?!\s)|<>(?!\s)|[0-9]*(?:>>(?![(\s])|(?<!\\)>(?![|>&(=\s])|(?<!<)(?<!\\)<(?![<>&(=\s]))|&>>(?!\s)|&>(?![(>\s]))' \
        'redirect operator without space — e.g. 2> /dev/null not 2>/dev/null' REDIRECT_NO_SPACE allFindingsRef_ allFixesRef_

    _lintGawkCheck "${_lintUnquotedReplacementScript}" "${_lintViewsDir}/text" \
        'unquoted expansion in a replacement, where an & is special — use ${var//pattern/"${value}"}' allFindingsRef_

    # Stateful gawk check: local/declare combined with command substitution assignment.
    # Prefer: local foo; foo=${ cmd; }  so that || fail can be used on the assignment.
    # Excludes declare -g* (global/readonly) because splitting would create a readonly-empty var.
    local localCmdSubScript='
        NR == FNR { next }
        /^[[:space:]]*local([[:space:]]+[-+][a-zA-Z]+)*[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*=/ && /\$\{[[:space:]]/ {
            if (!match($0, /local([[:space:]]+[-+][a-zA-Z]+)*[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*=/)) next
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
    _lintGawkCheck "${localCmdSubScript}" "${_lintViewsDir}/text" \
        'local+cmd-sub assign — prefer: local foo; foo=${ cmd; }' \
        allFindingsRef_ LOCAL_CMD_SUB allFixesRef_

    # Stateful gawk check: implicit global — assignment inside a function to a variable not
    # declared local/declare in that function. Requires local or declare -g (explicit global).
    # Two-pass: pass 1 collects all declare -g* names (file-level globals, e.g. from _init_*);
    # pass 2 flags bare assignments to variables not in either localVars or fileGlobals.
    local implicitGlobalsScript='
        NR == FNR {
            if (match($0, /declare[[:space:]]+([-+][a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*g[a-zA-Z]*[[:space:]]+(.*)/, m)) {
                n = split(m[2], parts, " ")
                for (i = 1; i <= n; i++) {
                    if (parts[i] ~ /^[-+]/) continue
                    if (parts[i] !~ /^[a-zA-Z_]/) break
                    match(parts[i], /^[a-zA-Z_][a-zA-Z0-9_]*/)
                    fileGlobals[substr(parts[i], 1, RLENGTH)] = 1
                    if (parts[i] ~ /=/) break
                }
            }
            next
        }

        BEGIN { depth = 0; isPrivate = 0 }
        /^[[:space:]]*$/ { next }

        # Track the function we are in, which a } at the start of a line ends (strings and heredocs are blanked), and
        # whether it is a private (_*) one. These are excluded from this check: they legitimately access caller-scope
        # locals via bash dynamic scoping.
        /^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\)([[:space:]]*|.*\{[[:space:]]*)$/ ||
        /^function[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*([[:space:]]*|.*\{[[:space:]]*)$/ {
            match($0, /(function[[:space:]]+)?([a-zA-Z_][a-zA-Z0-9_]*)/, m)
            isPrivate = (m[2] ~ /^_/ || m[2] == "init"); delete localVars
            depth = 1; next
        }
        /^\}/ { depth = 0; next }

        # Track all local/declare (non-global) variable declarations in current function.
        # Handles: local foo, local -a foo, local -n fooRef=$1, local foo bar, local foo=val
        depth > 0 && /^[[:space:]]*(local|declare)[[:space:]]/ &&
        !/declare[[:space:]]+-[a-zA-Z]*g[a-zA-Z]*[[:space:]]/ {
            line = $0
            gsub(/^[[:space:]]*(local|declare)[[:space:]]+([-+][a-zA-Z]+[[:space:]]+)*/, "", line)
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
    _lintGawkCheck "${implicitGlobalsScript}" "${_lintViewsDir}/code" \
        'implicit global — use local or declare -g' allFindingsRef_

    _keepFixable "${file_}" allFixesRef_ allFindingsRef_
}

# Leaves out the fixes that would change nothing, e.g. since it would not be safe, and says so in the finding if that is
# because a function would run in another shell than before. Args: file fixesRef findingsRef

_keepFixable() {
    local -n fixableActionsRef_=$2
    local -n fixableFindingsRef_=$3
    local -A linesByType=()
    local type line functions commandsFile i
    _groupFixes fixableActionsRef_ linesByType
    fixableActionsRef_=()
    for type in "${!linesByType[@]}"; do
        functions='' commandsFile=''
        if [[ ${type} == CMD_SUB ]]; then
            functions="${ _lintFunctionsUsed "$1" | tr '\n' ' '; }"
            commandsFile="${ _lintCommandsIfSourcing "$1"; }"
        fi
        while read -r line; do
            if [[ ${line} == *' by hand' ]]; then
                for i in "${!fixableFindingsRef_[@]}"; do
                    [[ ${fixableFindingsRef_[${i}]} == "    line ${line%% *}  "*'command substitution — use'* ]] &&
                        fixableFindingsRef_[${i}]+=', by hand: it runs, or may run, a function, whose cd, exit or variables would then reach the caller'
                done
            else
                fixableActionsRef_+=("${line}:${type}")
            fi
        done < <(gawk -v fix="${type}" -v targets="${linesByType[${type}]}" -v functions="${functions}" \
            -v commandsFile="${commandsFile}" -v dryRun=1 \
            "${_lintScanner}${_lintFixer}" "$1")
    done
}

# Sets the line numbers to fix for each type of fix. Args: fixesRef mapRef

_groupFixes() {
    local -n ungroupedRef_=$1
    local -n groupsRef_=$2
    local action_
    for action_ in "${ungroupedRef_[@]}"; do
        groupsRef_[${action_#*:}]+="${action_%%:*} "
    done
}

# Applies the fixes, each to the lines it was found on, one type at a time. The one that deletes lines is last, so that the
# numbers of the others stay right. Restores the file and returns 1 if bash cannot parse the result. Args: file fixesRef

_fixFile() {
    local file="$1"
    local -n actionsRef_=$2
    local backup="${file}.lint-bak"
    local fixedFile; fixedFile="${ makeTempFile; }" || fail
    local -A linesByType=()
    local type
    cp "${file}" "${backup}" || fail "could not create backup of" path "${file}"
    _groupFixes actionsRef_ linesByType

    for type in "${!linesByType[@]}"; do
        [[ ${type} == STRICT_MODE ]] || _fixLines "${type}" "${linesByType[${type}]}"
    done
    [[ -v linesByType[STRICT_MODE] ]] && _fixLines STRICT_MODE "${linesByType[STRICT_MODE]}"

    if ! bash -n "${file}" 2> /dev/null; then
        cp "${backup}" "${file}"
        rm -f "${backup}"
        return 1
    fi
    rm -f "${backup}"
    return 0
}

# Uses _fixFile's locals. Args: type lines

_fixLines() {
    if gawk -v fix="$1" -v targets="$2" "${_lintScanner}${_lintFixer}" "${file}" > "${fixedFile}"; then
        cat "${fixedFile}" > "${file}" && return 0 # keeps its permissions
    fi
    cp "${backup}" "${file}" && rm -f "${backup}"
    fail "could not fix" path "${file}"
}

# Adds a finding, and a fix unless its type is NONE, for each line of a view (code, expand or ops: see _lintScanner) that
# matches. The extractPattern is for the text of the line to show in the message.
# Args: view pattern message fixType findingsRef fixesRef [extractPattern]

_lintCheck() {
    local view=$1
    local pattern=$2
    local message=$3
    local fixType=$4
    local -n findingsRef_=$5
    local -n fixesRef_=$6
    local extractPattern="${7:-}"
    local match lineNum lineContent displayMessage extracted

    while IFS= read -r match; do
        lineNum="${match%%:*}"
        lineContent="${sourceLines_[${lineNum}]}"
        [[ "${lineContent}" =~ '#'[[:space:]]*'lint-ok' ]] && continue
        displayMessage="${message}"
        if [[ -n "${extractPattern}" ]]; then
            extracted=${ _lintGrep "${extractPattern}" <<< "${lineContent}" | head -1; }
            [[ -n "${extracted}" ]] && displayMessage+=" '${extracted}'"
        fi
        findingsRef_+=("    line ${lineNum}  ${displayMessage}")
        [[ "${fixType}" != NONE ]] && fixesRef_+=("${lineNum}:${fixType}")
    done < <(_lintGrep "${pattern}" "${_lintViewsDir}/${view}")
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
    local -n findingsRef_=$4
    local fixType="${5:-NONE}"
    local fixesVarName_="${6:-}"
    local hasFixes_=0
    [[ "${fixType}" != NONE && -n "${fixesVarName_}" ]] && hasFixes_=1
    (( hasFixes_ )) && local -n fixesRef_=${fixesVarName_}
    local match lineNum lineContent

    while IFS= read -r match; do
        lineNum="${match%%:*}"
        lineContent="${sourceLines_[${lineNum}]}" # as it is, with its comment
        [[ "${lineContent}" =~ '#'[[:space:]]*'lint-ok' ]] && continue
        findingsRef_+=("    line ${lineNum}  ${message}")
        (( hasFixes_ )) && fixesRef_+=("${lineNum}:${fixType}")
    done < <(gawk "${awkScript}" "${file}" "${file}")
}
