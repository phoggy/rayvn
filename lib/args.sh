#!/usr/bin/env bash

# Argument parsing.
# Use via: require 'rayvn/args'

#@notes
# ## Argument Specification
#
# An argument spec is an array declaring named/typed options (e.g. `--count 5 --file /etc/passwd`), named/boolean flags (e.g. `-f`)
# and typed or untyped positional arguments. Parse results land in the `_opts` map, keyed by option name without leading
# dashes (e.g. `_opts['count']`), and in the `_args` array (positional values in order).
#
# For example:
#
#     local argSpec=( "--name|-n:str" "--force|-f"  "--count:+int"  "bool" '*' )
#
# The `*` wildcard positional argument allows any number of untyped values to follow. Use `-*` instead to also let words
# that start with a single `-` through, e.g. for `tar` args with `-C dir` interspersed: the caller must then validate them.
#
# ```
#      type: str | int | +int | bool | file | dir | exe | version | a|b|c (inline enum: value must be one of the alternatives)
#            | a|b|c|... (suggested values: completion offers the alternatives, but any value is allowed)
#    option: --name[|alias...]:type[=default]       e.g. --count|-c:+int=5
#  variadic: --name[|alias...]:type*                e.g. --record:str* — see below
#  repeated: --name[|alias...]:type+                e.g. --recipient|-r:str+ — see below
#     empty: --name[|alias...]:type?[=default]      e.g. --separator|-s:str? — the value may be empty; see below
#      flag: --name[|alias...]
#     group: [--a|--b|...]                          mutually exclusive: at most one may be supplied
#  argument: type[?]                                positional; required unless the '?' suffix is present (e.g. str?)
#      spec: [option | flag | argument | group]... [* | -*]
# ```
#
# Typed positional arguments are REQUIRED by default: the parser fails if fewer arguments are supplied than the
# number of positionals without a `?` suffix. The `*` wildcard is always optional.
#
# A word that starts with `-` and is not a declared option fails the parse as an unknown option, so that a mistyped one
# is never taken as a positional, except for `-` alone and a negative integer, e.g. `-5`. Use `--` before a positional
# that starts with `-`. A spec ending in `-*` lets words with a single `-` through, but still not those with `--`.
#
# Options and flags may declare any number of aliases; the FIRST name is canonical and provides the `_opts` key.
# An option with a `=default` pre-populates `_opts` with that value, so it is always set even when the option is
# not supplied. Defaults are validated at generation time for `int`, `+int`, `bool` (converted to `0`/`1`) and enum types;
# `str`, `file`, `dir`, and custom-typed defaults are the author's responsibility. Flags cannot take a default.
#
# An exclusion group `[--a|--b|...]` fails the parse when more than one member is supplied. Members may reference
# options declared elsewhere in the spec (by any alias); a simple flag name not declared elsewhere is declared
# by the group itself, so `[--fix|--ask]` both declares the two flags and makes them exclusive. Members may not
# have default values. The check is waived when `--help` is parsed.
#
# A variadic option (type suffix `*`, e.g. `--record:str*`) greedily consumes zero or more following tokens as its
# value, stopping at the next token starting with `-` or at end of args. `_opts[name]` is still set to `"1"` when the
# option is supplied at all (regardless of how many values followed); the collected values land in a dedicated
# global array `_optList<Name>` (camelCase from the option name, e.g. `--record` → `_optListRecord`, `--exclude-pattern`
# → `_optListExcludePattern`), reset to empty at the start of every parse whether or not the option was given. The
# `=` form (`--record=id`) sets a single-element list. Each value is validated against the declared type, same as
# a scalar option. Variadic options cannot have a default.
#
# A repeatable option (type suffix `+`, e.g. `--recipient|-r:str+`) takes exactly one value per occurrence and may be
# given any number of times; unlike a variadic option it never consumes following positional arguments, so
# `-r a FILE -r b` collects `a` and `b` and leaves `FILE` positional. Values land in the same kind of `_optList<Name>`
# global array as a variadic option (reset on every parse) and `_opts[name]` is set to `"1"` when supplied. Each value
# is validated against the declared type. Repeatable options cannot have a default.
#
# The `int` type accepts both positive and negative values; use the `+int` type to accept only positive integers.
#
# The `bool` type accepts `true`/`1`/`false`/`0` as input and maps it to `1` or `0` for simpler tests `(( myFlag ))`. Flags are
# implicitly `bool`.
#
# Options and flags accept an optional name as alias and each must be prefixed with one or more `-`.
#
# An empty spec means no arguments are allowed. A `*` (or `-*`) in a spec must be the last item and means that all
# remaining arguments are allowed and are untyped.
#
# Parsers accept both `--opt value` and `--opt=value` forms for long options. In the space form, a value that names
# another option is rejected as a missing value; use the `=` form when a value could look like an option (e.g.
# `--name=--weird`). An empty value (`--name ''` or `--name=`, e.g. from a variable that is not set) is rejected as a
# missing one too, unless the option's type has a `?` suffix. That is only for types that are not checked: `str`,
# suggested values, and custom types mapped to `*`. Flags reject an `=` value. A bare `--` ends option processing: everything after it is treated
# as positional (type and arity checks still apply).
#
# Specs are turned into parser code by `generateParser` (usually regenerated in-place via `rayvn args SCRIPT`
# and `updateParser`). For low-ceremony scripts, `parseArgsWithSpec` generates and runs the parser in one call,
# trading a ~ms generation cost per run for zero build step and no spec/parser drift.
#
# Generated output is deterministic (options and commands are emitted in sorted order), so a committed block can be
# compared against its spec: `rayvn args SCRIPT --check` (`updateParser --check`) reports a stale or missing block
# without modifying the file, and `rayvn lint` runs this check automatically for annotated `bin/` and `lib/` files.
#
# For CLI specs whose project root is detectable (a `rayvn.pkg` above the script), `updateParser` also (re)generates
# `completions/<project>.bash` and `completions/<project>.zsh` — shell completion for the whole command tree, driven
# by the same spec tables and doc-comment blocks used for parsing and usage text. The zsh completion additionally
# surfaces each option's and positional's doc-comment description in the completion menu (via `_arguments`'
# `[description]` syntax), which bash's `compgen`-based completion has no way to show. Both are covered by
# `--check`/`rayvn lint` the same way the parser block is. The zsh file starts with `#compdef <project>` and ends
# with a `compdef` call, so it works either sourced directly or, like the bash file, via a dynamic-load symlink
# `updateParser` maintains — for zsh this is `_<project>` in rayvn's own shared `zsh-completions` directory
# (there's no bash-completion-v2-equivalent standardized zsh fpath convention to target, so rayvn defines its
# own and `rayvn.up` offers, once, to put it on `$fpath`, via `etc/offer-completions.sh`).
#
# For CLI specs, a comment block directly above a `cliSpec` entry generates a `${handler}CmdUsage()` function.
# Plain comment lines form the command summary; indented `key  description` lines document options (keyed by any
# alias, or the alias list as written in the spec) and, in order, provide display names for the positionals.
# All options and positionals must be documented — generation fails otherwise — except `--help`, which is
# documented automatically. Option defaults are appended to their descriptions.
#
# A blank comment line ends that structured, validated part. Anything after it is appendix material — not
# describing the command's arguments, not validated, not wrapped — echoed verbatim, blank lines included. This
# keeps free-form reference content (e.g. a markup syntax the command reads from files) in the same spec comment
# as the rest of a command's documentation instead of a separate hand-written function. If `${handler}CmdUsageExtra()`
# is defined at runtime it is called after the generated content, before `bye`; the two may be combined; use the
# runtime hook for anything computed rather than static text.
#
# Commands without a doc block do not get a generated usage function and keep their hand-written one; mark such
# entries with a `# rayvn:usage hand-written` comment line so the split is visible when reading the spec.
#
# Generated parsers never call `fail()` directly for a parse error; instead they set core's
# `_failHandler` for the duration of the parse (see `fail()`), so any failure — a missing value,
# an unknown argument, an exclusion group violation, or an `assert*` type check like `assertVersion`
# — shows the command's usage text with the error rather than a bare message. CLI subcommand
# parsers route to their `${handler}CmdUsage`; standalone argument-spec parsers (`parseArgs`, or a
# custom name) route to the script's own `usage()` if one is defined, else parsing behaves exactly
# as if no handler were set. The previous handler is always restored before the parser returns.
#
# Type checking is performed via a map of type name to a type check function (single arg). A `*` type is unchecked. The default
# map is:
#
# ```
#    declare -gAr _argsDefaultTypeMap=( ['str']='*' ['int']=assertInt ['+int']=assertPositiveInt ['bool']=assertBool
#                                       ['file']=assertFile ['dir']=assertDirectory ['version']=assertVersion
#                                       ['exe']=assertExecutable )
# ```
#
# Custom types can be supported by creating a custom map and setting `argsTypeMap` to the name of the custom map var:
#
# ```
#    declare -gAr myTypeMap=( ['str4']=assertString4 ['str']='*' ['int']=assertInt ['+int']=assertPositiveInt ['bool']=assertBool
#                             ['file']=assertFile ['dir']=assertDirectory )
#    argsTypeMap=myTypeMap
#
#    assertString4() {
#       (( ${#1} > 3 )) || fail "$1 must be 4 characters or longer" # or whatever
#    }
# ```
#
# Custom types also work with generated parsers: the checker function name is resolved from argsTypeMap at
# generation time and embedded in the generated code, so the function must be defined wherever the parser runs.
#@end


# ◇ Generate a parser for an argument spec and parse the args with it, in one call. Convenient for
#   scripts that don't want a 'rayvn args' regeneration step: the parser is generated on every run,
#   so it can never drift from the spec. The ~ms generation cost is irrelevant for CLI use; scripts
#   that care should embed a generated parser via 'rayvn args SCRIPT' instead. Fills _opts and _args.
#
# · ARGS
#
#   specVar (arrayRef)  The name of the arguments specification array.
#   ... (string)        The arguments to parse.

parseArgsWithSpec() {
    local specVar=$1; shift
    declare -A argsOptionNames_
    declare -A argsOptionTypes_
    declare -A argsOptionDefaults_
    declare -A argsOptionVariadic_
    declare -A argsOptionRepeatable_
    declare -a argsGroups_
    declare -a argsArgumentTypes_
    declare -i argsMinArgs_=0
    declare -A argsOptionEmptyOk_
    declare -i argsDashWords_=0
    local specType; specType=${ _getSpecType; }
    [[ ${specType} == argument ]] || fail "CLI specification not supported"
    eval "${ _genParseFunction "${specVar}"; }"
    parseArgs "$@"
}

# ◇ Generate a parser from an argument or CLI spec. Use 'rayvn args SCRIPT' to regenerate in-place
#   when the spec changes. For argument specs, generates parse${name^}Args(). For CLI specs, generates
#   parseCommand() plus a parse${Handler^}Args() for each subcommand.
#
# · ARGS
#
#   project (string)    The project name, used to handle the -v and --version arguments.
#   specVar (arrayRef)  The name of the arguments specification array or CLI specification map.
#   name (string)       Optional function name infix for argument specs (default: parseArgs).

generateParser() {
    local project=$1
    local specVar=$2
    local name="${3:-}"
    local specType; specType=${ _getSpecType true; }
    local generator; [[ ${specType} == argument ]] && generator=_genArgumentParser || generator=_genCommandParser

    echo "${_beginParseSection}"; echo
    ${generator} "${project}" "${specVar}" "${name}"
    echo "${_endParseSection}"
}

# ◇ Regenerate parser block in a script file in-place. Reads either a '# rayvn:args specVar [funcName]'
#   or '# rayvn:cli specVar' annotation and the named spec definition from the file, generates a new
#   parser, and replaces the content between the ARGS_PARSER_BEGIN and ARGS_PARSER_END markers.
#
#   With --check, does not modify the file: returns 0 if the committed block matches what would be
#   generated, or prints a message and returns 1 if it is stale or missing.
#
#   The spec must be defined at global scope in the script (not inside a function).
#
#   Annotation formats:
#     # rayvn:args specVar [funcName]   argument spec array  → parse${funcName^}Args() (default: parseArgs)
#     # rayvn:cli  specVar              CLI spec map         → parseCommand() + per-command parsers
#
# · USAGE
#
#   updateParser [--check] scriptFile
#
#   --check            Report drift instead of updating.
#   scriptFile (exe)   Path to the script to update, or the bare name of an executable on PATH
#                      (e.g. 'rayvn' resolves the same as 'bin/rayvn' would from its project root).

updateParser() {
    local checkOnly=0
    [[ $1 == '--check' ]] && { checkOnly=1; shift; }
    local scriptFile="$1"
    [[ "${scriptFile}" == */* ]] || scriptFile=${ type -P "${scriptFile}"; }
    assertFile "${scriptFile}"

    # Find annotation (either rayvn:args or rayvn:cli)
    local annotation; annotation=${ gawk '/^#[[:space:]]*(rayvn:args|rayvn:cli)[[:space:]]/{print; exit}' "${scriptFile}"; }
    [[ -n "${annotation}" ]] || fail "no '# rayvn:args specVar [funcName]' or '# rayvn:cli specVar' annotation found in" path "${scriptFile}"

    local annotationType specVar funcName
    read -r _ annotationType specVar funcName <<< "${annotation}"
    [[ -n "${specVar}" ]] || fail "specVar missing from the ${annotationType} annotation in" path "${scriptFile}"
    [[ "${annotationType}" == 'rayvn:cli' ]] && funcName=

    # Detect project from rayvn.pkg
    local project; project=${ _argsDetectProject "${scriptFile}"; }

    # Extract spec array definition via static parsing. A comment line is never the array's
    # closing paren, even if its text happens to end in one (e.g. a doc comment's extra
    # section quoting example code like 'parseCommand()') — exclude comment lines from that check.
    local specDef; specDef=${ gawk -v spec="${specVar}" '
        BEGIN { pattern = "^(declare[^=]* )?" spec "=" }
        $0 ~ pattern { in_spec=1 }
        in_spec { print }
        in_spec && !/^[[:space:]]*#/ && /\)[[:space:]]*$/ { in_spec=0; exit }
    ' "${scriptFile}"; }
    [[ -n "${specDef}" ]] || fail "spec array '${specVar}' not found at global scope in" path "${scriptFile}"

    # Load spec into current shell
    eval "${specDef}" || fail "failed to eval spec '${specVar}' in" path "${scriptFile}"

    # For CLI specs, collect doc comment blocks above each entry (used to generate usage functions)

    declare -A argsCliDocs_=()
    if [[ "${annotationType}" == 'rayvn:cli' ]]; then
        local docBlock='' line key content handWritten=0
        while IFS= read -r line; do
            if [[ "${line}" =~ ^[[:space:]]*#[[:space:]]?(.*)$ ]]; then
                content="${BASH_REMATCH[1]}"
                [[ "${content}" =~ ^rayvn:usage[[:space:]]+hand-written[[:space:]]*$ ]] && handWritten=1
                docBlock+="${content}"$'\n'
            elif [[ "${line}" =~ ^[[:space:]]*\[\'([^\']+)\'\]= ]]; then
                key="${BASH_REMATCH[1]}"
                [[ -n "${docBlock}" ]] && (( ! handWritten )) && argsCliDocs_[${key}]="${docBlock}"
                docBlock=''
                handWritten=0
            else
                docBlock=''
                handWritten=0
            fi
        done <<< "${specDef}"
    fi

    # Generate new parser and write to temp file
    local contentFile; contentFile=${ makeTempFile; }
    generateParser "${project}" "${specVar}" "${funcName:-}" > "${contentFile}" || fail "parser generation failed"

    # For CLI specs with a known project root, also (re)generate the project's completions
    # file. Unlike the parser, this is a whole standalone file (no BEGIN/END markers needed).

    local completionsFile=''
    local newCompletionsFile=''
    local zshCompletionsFile=''
    local newZshCompletionsFile=''
    if [[ "${annotationType}" == 'rayvn:cli' ]]; then
        local projectRoot; projectRoot=${ _argsDetectProjectRoot "${scriptFile}"; } || true
        if [[ -n "${projectRoot}" ]]; then
            completionsFile="${projectRoot}/completions/${project}.bash"
            zshCompletionsFile="${projectRoot}/completions/${project}.zsh"

            # Use a project-relative path in the header comment (not whatever form scriptFile
            # was passed in, relative or absolute) so the generated content — and therefore
            # drift detection — doesn't depend on the caller's invocation style

            local scriptRealPath; scriptRealPath=${ realpath "${scriptFile}"; }
            local scriptRelPath="${scriptRealPath#"${projectRoot}"/}"

            newCompletionsFile=${ makeTempFile; }
            {
                echo "#!/usr/bin/env bash"
                echo
                echo "# Generated bash completion for the ${project} CLI — DO NOT EDIT."
                echo "# Regenerate via 'rayvn args ${scriptRelPath}'."
                echo
                _generateCompletions "${project}" "${specVar}"
            } > "${newCompletionsFile}" || fail "completions generation failed"

            newZshCompletionsFile=${ makeTempFile; }
            {
                # '#compdef' must be the file's literal first line for zsh's compinit to
                # recognize it when autoload-scanning a fpath directory (e.g. if this file is
                # later copied/symlinked in as '_<project>'); the DO-NOT-EDIT header goes after.
                echo "#compdef ${project}"
                echo
                echo "# Generated zsh completion for the ${project} CLI — DO NOT EDIT."
                echo "# Regenerate via 'rayvn args ${scriptRelPath}'."
                echo
                _generateZshCompletions "${project}" "${specVar}"
            } > "${newZshCompletionsFile}" || fail "zsh completions generation failed"
        fi
    fi

    # Check mode: compare the committed block(s) against what would be generated

    if (( checkOnly )); then
        local ok=1
        if ! grep -q '^ARGS_PARSER_BEGIN=' "${scriptFile}"; then
            show warning "no generated parser block" "in" path "${scriptFile}" "— run" bold "rayvn args ${scriptFile}"
            ok=0
        else
            local blockFile; blockFile=${ makeTempFile; }
            gawk '/^ARGS_PARSER_BEGIN=/{f=1} f{print} /^ARGS_PARSER_END=/{f=0}' "${scriptFile}" > "${blockFile}"
            if ! diff -q "${contentFile}" "${blockFile}" > /dev/null; then
                show warning "generated parser block is stale" "in" path "${scriptFile}" "— run" bold "rayvn args ${scriptFile}"
                ok=0
            fi
        fi
        if [[ -n "${completionsFile}" ]]; then
            if [[ ! -f "${completionsFile}" ]]; then
                show warning "no generated completions file" "at" path "${completionsFile}" "— run" bold "rayvn args ${scriptFile}"
                ok=0
            elif ! diff -q "${newCompletionsFile}" "${completionsFile}" > /dev/null; then
                show warning "generated completions file is stale" "at" path "${completionsFile}" "— run" bold "rayvn args ${scriptFile}"
                ok=0
            fi
        fi
        if [[ -n "${zshCompletionsFile}" ]]; then
            if [[ ! -f "${zshCompletionsFile}" ]]; then
                show warning "no generated zsh completions file" "at" path "${zshCompletionsFile}" "— run" bold "rayvn args ${scriptFile}"
                ok=0
            elif ! diff -q "${newZshCompletionsFile}" "${zshCompletionsFile}" > /dev/null; then
                show warning "generated zsh completions file is stale" "at" path "${zshCompletionsFile}" "— run" bold "rayvn args ${scriptFile}"
                ok=0
            fi
        fi
        (( ok )) && { show path "${scriptFile}" success "is up-to-date"; return 0; } || return 1
    fi

    # Replace block in-place using temp file
    local tmpFile; tmpFile=${ makeTempFile; }
    if grep -q '^ARGS_PARSER_BEGIN=' "${scriptFile}"; then
        grep -q '^ARGS_PARSER_END=' "${scriptFile}" || fail "ARGS_PARSER_BEGIN found but no ARGS_PARSER_END marker in" path "${scriptFile}"
        gawk -v contentFile="${contentFile}" '
            /^ARGS_PARSER_BEGIN=/ {
                while ((getline line < contentFile) > 0) print line
                close(contentFile)
                skip=1; next
            }
            /^ARGS_PARSER_END=/ { skip=0; next }
            !skip { print }
        ' "${scriptFile}" > "${tmpFile}" || fail "failed to rewrite" path "${scriptFile}"
    else
        local insertAfter; insertAfter=${ gawk -v spec="${specVar}" '
            BEGIN { pattern = "^(declare[^=]* )?" spec "=" }
            $0 ~ pattern { in_spec=1 }
            in_spec && !/^[[:space:]]*#/ && /\)[[:space:]]*$/ { print NR; exit }
        ' "${scriptFile}"; }
        [[ -n "${insertAfter}" ]] || fail "could not locate the end of spec '${specVar}' in" path "${scriptFile}"
        gawk -v n="${insertAfter}" -v contentFile="${contentFile}" '
            NR == n { print; print ""; while ((getline line < contentFile) > 0) print line; close(contentFile); next }
            { print }
        ' "${scriptFile}" > "${tmpFile}" || fail "failed to rewrite" path "${scriptFile}"
    fi

    # Replace via a new inode (not in-place) so a currently executing script
    # (e.g. 'rayvn args bin/rayvn') keeps reading its original content

    local newFile="${scriptFile}.new.$$"
    cp -p "${scriptFile}" "${newFile}" || fail "failed to create" path "${newFile}"
    cat "${tmpFile}" > "${newFile}" || fail "failed to write" path "${newFile}"
    mv "${newFile}" "${scriptFile}" || fail "failed to replace" path "${scriptFile}"
    show "Updated parser in" path "${scriptFile}"

    # Write the completions file, if one was generated above

    if [[ -n "${completionsFile}" ]]; then
        ensureDir "${completionsFile%/*}"
        local newCompFile="${completionsFile}.new.$$"
        cp "${newCompletionsFile}" "${newCompFile}" || fail "failed to create" path "${newCompFile}"
        chmod 644 "${newCompFile}" || fail "failed to set permissions on" path "${newCompFile}"
        mv "${newCompFile}" "${completionsFile}" || fail "failed to replace" path "${completionsFile}"
        show "Updated completions in" path "${completionsFile}"

        # Symlink into bash-completion's dynamic-load directory (XDG_DATA_HOME-aware, bare
        # project name per its v2 lazy-loading convention) so its own loader discovers this
        # project's completions the first time it's tab-completed in a shell — no registry,
        # no custom loader script, and it stays current automatically on every regeneration
        # since it's a symlink rather than a copy.

        local dynamicDir="${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion/completions"
        ensureDir "${dynamicDir}"
        local dynamicLink="${dynamicDir}/${project}"
        if [[ ! -L "${dynamicLink}" || "${ readlink "${dynamicLink}"; }" != "${completionsFile}" ]]; then
            ln -sf "${completionsFile}" "${dynamicLink}" || fail "failed to link ${dynamicLink}"
        fi
    fi

    # Write the zsh completions file, if one was generated above, and symlink it into rayvn's
    # own shared zsh-completions directory (XDG_DATA_HOME-aware) under its '_<project>' autoload
    # name — zsh's compinit convention, unlike bash-completion's, cares about the link's
    # filename, not just its containing directory. The first link makes this directory worth
    # having on the user's $fpath, so have rayvn.up offer that (see etc/offer-completions.sh),
    # unless they have said no.

    if [[ -n "${zshCompletionsFile}" ]]; then
        ensureDir "${zshCompletionsFile%/*}"
        local newZshCompFile="${zshCompletionsFile}.new.$$"
        cp "${newZshCompletionsFile}" "${newZshCompFile}" || fail "failed to create" path "${newZshCompFile}"
        chmod 644 "${newZshCompFile}" || fail "failed to set permissions on" path "${newZshCompFile}"
        mv "${newZshCompFile}" "${zshCompletionsFile}" || fail "failed to replace" path "${zshCompletionsFile}"
        show "Updated zsh completions in" path "${zshCompletionsFile}"

        local zshDynamicDir="${XDG_DATA_HOME:-${HOME}/.local/share}/rayvn/zsh-completions"
        ensureDir "${zshDynamicDir}"
        local zshDynamicLink="${zshDynamicDir}/_${project}"
        local offered; offered="${ configDirPath -p rayvn .completions-offered; }"
        [[ -z ${ compgen -G "${zshDynamicDir}/_*"; } && -f ${offered} && ${ cat "${offered}"; } != no ]] && rm -f "${offered}"
        if [[ ! -L "${zshDynamicLink}" || "${ readlink "${zshDynamicLink}"; }" != "${zshCompletionsFile}" ]]; then
            ln -sf "${zshCompletionsFile}" "${zshDynamicLink}" || fail "failed to link ${zshDynamicLink}"
        fi
    fi
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/args' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_args() {

    # Generated code delimiters

    declare -gr _beginParseSection="ARGS_PARSER_BEGIN=\"━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ 🚫 BEGIN generated code: DO NOT EDIT 🚫 ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\""
    declare -gr     _endParseSection="ARGS_PARSER_END=\"━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ 🚫 END generated code: DO NOT EDIT 🚫 ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\""

    # Default type map

    declare -gAr _argsDefaultTypeMap=( ['str']='*' ['int']=assertInt ['+int']=assertPositiveInt ['bool']=assertBool
                                       ['file']=assertFile ['dir']=assertDirectory ['version']=assertVersion
                                       ['exe']=assertExecutable )

    # Selected type map. User can override

    declare -g argsTypeMap=_argsDefaultTypeMap

    # Maximum rendered width for generated usage text

    declare -gi _argsUsageWidth=100

    # Parse results

    declare -gA _opts
    declare -ga _args
}

_argsDetectProject() {
    local scriptFile="$1"
    local dir; dir=${ _argsDetectProjectRoot "${scriptFile}"; }
    if [[ -n "${dir}" ]]; then
        gawk -F"'" '/^projectName=/{print $2; exit}' "${dir}/rayvn.pkg"
    else
        echo "unknown"
    fi
}

# Walk up from scriptFile's directory looking for a rayvn.pkg file, echoing its containing
# directory (the project root) if found, nothing otherwise. Used both to derive the project
# name (_argsDetectProject) and to locate where a generated completions/<project>.bash file
# belongs.
_argsDetectProjectRoot() {
    local scriptFile="$1"
    local dir; dir=${ dirName "${scriptFile}"; }
    dir=${ realpath "${dir}"; }
    while [[ -n "${dir}" && "${dir}" != '/' ]]; do
        if [[ -f "${dir}/rayvn.pkg" ]]; then
            echo "${dir}"
            return 0
        fi
        dir="${dir%/*}"
    done
    return 1
}

_getSpecType() {
    [[ -n ${specVar} ]] || invalidArgs "parser specification required"
    local type_; type_="${ declare -p "${specVar}" 2> /dev/null | cut -d' ' -f2; }"
    if [[ -z "${type_}" ]]; then
        fail "${specVar} var is not defined"
    elif [[ ${type_} == -a* ]]; then
        echo "argument"
    elif [[ ${type_} == -A* ]]; then
        echo "CLI"
    else
        fail "unsupported parser specification type: ${specVar}"
    fi
}

_genArgumentParser() {
    declare -A argsOptionNames_
    declare -A argsOptionTypes_
    declare -A argsOptionDefaults_
    declare -A argsOptionVariadic_
    declare -A argsOptionRepeatable_
    declare -a argsGroups_
    declare -a argsArgumentTypes_
    declare -i argsMinArgs_=0
    declare -A argsOptionEmptyOk_
    declare -i argsDashWords_=0
    _genParseFunction "$2" "$3"
}

# Classify a CLI spec's command keys into one/two-word groups and compute group-prefix
# subcommand lists. Shared by the parser dispatcher generator and the completion generator so
# both agree on which keys are two-word commands (e.g. 'docs audit', dispatched on "$1 $2") vs
# single-word ones (which may themselves alias multiple names via '|', e.g. 'new | create',
# dispatched on "$1" alone) and which prefixes (e.g. 'docs') need a group overview. Populates
# the caller's already-declared commands_, twoWordCommands_, oneWordCommands_,
# groupSubcommands_, sortedPrefixes_ locals via bash's dynamic scoping, exactly like the rest
# of this file's generators.
_genClassifyCommands() {
    local -n classifySpecRef_="$1"
    (( ${#classifySpecRef_[@]} )) && mapfile -t commands_ <<< "${ printf '%s\n' "${!classifySpecRef_[@]}" | sort; }"

    local command
    for command in "${commands_[@]}"; do
        if [[ "${command}" == *' '* && "${command}" != *'|'* ]]; then
            twoWordCommands_+=("${command}") # lint-ok: mutates caller's local via dynamic scoping
        else
            oneWordCommands_+=("${command}") # lint-ok: mutates caller's local via dynamic scoping
        fi
    done

    local prefix sub
    for command in "${twoWordCommands_[@]}"; do
        prefix="${command%% *}"
        sub="${command#* }"
        groupSubcommands_[${prefix}]+="${groupSubcommands_[${prefix}]:+ }${sub}"
    done

    (( ${#groupSubcommands_[@]} )) && mapfile -t sortedPrefixes_ <<< "${ printf '%s\n' "${!groupSubcommands_[@]}" | sort; }"
}

_genCommandParser() {
    local project="$1"
    local -n commandSpecRef_="$2"
    declare -A argsOptionNames_
    declare -A argsOptionTypes_
    declare -A argsOptionDefaults_
    declare -A argsOptionVariadic_
    declare -A argsOptionRepeatable_
    declare -a argsGroups_
    declare -a argsArgumentTypes_
    declare -i argsMinArgs_=0
    declare -A argsOptionEmptyOk_
    declare -i argsDashWords_=0
    local command handler cmdName fnSpec tmpSpec prefix
    local -a argsSpec

    local -a commands_=() twoWordCommands_=() oneWordCommands_=() sortedPrefixes_=()
    declare -A groupSubcommands_=()
    _genClassifyCommands "$2"

    # Needed here (not just in the per-command loop below) so the group-overview usage
    # functions generated next can read each subcommand's doc block for its summary line

    declare -p argsCliDocs_ &> /dev/null || local -A argsCliDocs_=()

    # Gen main dispatcher

    echo "parseCommand() {"
    echo "    _opts=()"
    echo "    _args=()"
    echo "    case \"\${1:-}\" in"
    echo "        -h | --help) usage ;;"
    echo "        -v) projectVersion ${project}; exit 0 ;;"
    echo "        --version) projectVersion ${project} true; exit 0 ;;"
    echo "    esac"
    echo "    local -a parseCommandArgs_=() # not args: the command handlers run inside parseCommand"
    echo "    while (( \$# )); do # the debug options, anywhere before a '--'"
    echo "        case \"\$1\" in"
    echo "            --) parseCommandArgs_+=(\"\$@\"); break ;;"
    echo "            --debug-tty) (( \$# > 1 )) || usage \"missing value for --debug-tty\"; setDebug \"\$1\" \"\$2\"; shift 2 ;;"
    echo "            --debug*) setDebug \"\$1\"; shift ;;"
    echo "            *) parseCommandArgs_+=(\"\$1\"); shift ;;"
    echo "        esac"
    echo "    done"
    echo "    set -- \"\${parseCommandArgs_[@]}\""
    echo "    (( \$# )) || usage"
    if (( ${#twoWordCommands_[@]} )); then
        echo "    case \"\$1 \${2:-}\" in"
        for command in "${twoWordCommands_[@]}"; do
            fnSpec="${commandSpecRef_[${command}]}"
            cmdName="${fnSpec%(*}"
            handler="parse${cmdName^}Args"
            echo "        \"${command}\") shift 2; ${handler} \"\$@\"; (( _opts['help'] )) && ${cmdName}CmdUsage || ${cmdName}Cmd ;;"
        done
        echo "        *)"
        echo "            case \"\$1\" in"
        for command in "${oneWordCommands_[@]}"; do
            fnSpec="${commandSpecRef_[${command}]}"
            cmdName="${fnSpec%(*}"
            handler="parse${cmdName^}Args"
            echo "                ${command}) shift; ${handler} \"\$@\"; (( _opts['help'] )) && ${cmdName}CmdUsage || ${cmdName}Cmd ;;"
        done
        for prefix in "${sortedPrefixes_[@]}"; do
            echo "                ${prefix})"
            echo "                    case \"\${2:-}\" in"
            echo "                        -h | --help) ${prefix}CmdUsage ;;"
            echo "                        *) ${prefix}CmdUsage \"${prefix} requires a subcommand: ${groupSubcommands_[${prefix}]// /, }\" ;;"
            echo "                    esac"
            echo "                    ;;"
        done
        echo "                *) usage \"unknown command: \$1\" ;;"
        echo "            esac"
        echo "            ;;"
        echo "    esac"
    else
        echo "    case \"\$1\" in"
        for command in "${oneWordCommands_[@]}"; do
            fnSpec="${commandSpecRef_[${command}]}"
            cmdName="${fnSpec%(*}"
            handler="parse${cmdName^}Args"
            echo "        ${command}) shift; ${handler} \"\$@\"; (( _opts['help'] )) && ${cmdName}CmdUsage || ${cmdName}Cmd ;;"
        done
        echo "        *) usage \"unknown command: \$1\" ;;"
        echo "    esac"
    fi
    echo "}"
    echo

    # Gen a ${prefix}CmdUsage() overview for each group prefix, listing its subcommands with
    # their doc block's first summary line, so 'rayvn docs -h'/'rayvn docs'/'rayvn docs bogus'
    # show something useful instead of a bare "unknown command: docs"

    for prefix in "${sortedPrefixes_[@]}"; do
        _genGroupUsageFunction "${project}" "${prefix}" "${groupSubcommands_[${prefix}]}"
        echo
    done

    # Gen per-command parsers, plus a usage function for each command that has a doc comment block

    local -a docPosNames_
    for command in "${commands_[@]}"; do
        fnSpec="${commandSpecRef_[${command}]}"
        handler="${fnSpec%(*}"
        tmpSpec="${fnSpec#*(}"
        IFS=' ' read -ra argsSpec <<< "${tmpSpec%*)}"

        docPosNames_=()
        if [[ -n "${argsCliDocs_[${command}]+x}" ]]; then
            _parseArgumentSpec argsSpec
            local mainDocBlock_ extraDocBlock_
            _genSplitDocBlock "${argsCliDocs_[${command}]}" mainDocBlock_ extraDocBlock_
            _genDocPositionalNames "${mainDocBlock_}" docPosNames_
        fi

        _genParseFunction argsSpec "${handler}" false docPosNames_
        echo
        if [[ -n "${argsCliDocs_[${command}]+x}" ]]; then
            # Show the command as typed (the first name, for aliases like 'new | create'), not the handler name

            local displayName="${command%%|*}"
            displayName="${displayName% }"
            _genUsageFunction "${project}" "${handler}" "${argsCliDocs_[${command}]}" "${displayName}"
            echo
        fi
    done
}

# Generate a bash completion script for a CLI spec: a __${project}Complete() function plus its
# 'complete -F' registration, meant to be installed as completions/<project>.bash and
# discovered by bash-completion's dynamic loader (see updateParser, which symlinks it into
# ~/.local/share/bash-completion/completions/<project>) — sourced lazily, independently, and
# in no guaranteed order relative to any other project's completions file. The '__' prefix
# (rather than rayvn's usual single-underscore 'private function' convention) is deliberate:
# this file is sourced directly into the user's interactive shell, outside rayvn.up's
# require()/collision-detection machinery, so a name that happened to collide with some
# library's own _-prefixed private function could silently clobber it or trip a spurious
# "already defined" error the next time that library loads in the same shell. Nothing in
# rayvn/valt uses '__' as a prefix, so this reserves a namespace that's collision-free
# by convention. Command-name completion covers one-word commands (including '|'-joined
# aliases) and two-word group prefixes, with subcommands completing at the next word.
# Per-command, option name completion is always generated; value completion is added for
# enum, bool, file and dir typed options and leading positionals. A positional's (or the
# trailing wildcard's) doc-block display name of exactly 'PROJECT' or 'PROJECT...' is treated
# as a hint to complete project names — not part of this file's spec grammar, just a naming
# convention already used throughout bin/rayvn's own doc comments, so 'ARGS...'-documented
# catch-alls (e.g. test, functions, which mix project names with other tokens) are correctly
# left without project completion. When at least one command needs it, a
# __rayvnCompletionProjects helper is embedded directly in the generated file (not defined
# once in a shared file some loader sources first, since there is no such loader anymore and
# no reliable load order to depend on), so every generated file is fully self-contained.
_generateCompletions() {
    local project="$1"
    local -n commandSpecRef_="$2"
    _genCompletionScript "${project}" "$2"
}

_genCompletionScript() {
    local project="$1"
    local -n commandSpecRef_="$2"
    declare -A argsOptionNames_
    declare -A argsOptionTypes_
    declare -A argsOptionDefaults_
    declare -A argsOptionVariadic_
    declare -A argsOptionRepeatable_
    declare -a argsGroups_
    declare -a argsArgumentTypes_
    declare -i argsMinArgs_=0
    declare -A argsOptionEmptyOk_
    declare -i argsDashWords_=0
    declare -p argsCliDocs_ &> /dev/null || local -A argsCliDocs_=()

    local -a commands_=() twoWordCommands_=() oneWordCommands_=() sortedPrefixes_=()
    declare -A groupSubcommands_=()
    _genClassifyCommands "$2"

    # Top-level completion words: one-word commands contribute each '|'-joined alias
    # separately; two-word commands contribute only their shared prefix (the subcommand
    # completes at the next word, handled by the group-prefix case below)

    local -a topWords_=()
    local command word
    for command in "${oneWordCommands_[@]}"; do
        local -a aliasWords_=()
        IFS='|' read -ra aliasWords_ <<< "${command// /}"
        for word in "${aliasWords_[@]}"; do topWords_+=("${word}"); done
    done
    topWords_+=("${sortedPrefixes_[@]}")

    local funcName="__${project}Complete"

    # Per-command completion arms, derived from the same spec tables the parser generator
    # uses. Computed once per command here (rather than re-parsed inside a shared case
    # statement) since a command's arm needs its own _parseArgumentSpec pass. Computed before
    # any output so usesProjectCompletion_ is known in time to decide whether to emit the
    # __rayvnCompletionProjects helper ahead of the main function.

    # One-word arms nest one level deeper (under a '*)' fallback case) when two-word commands
    # are also present, so their body indent differs; two-word arms are always at the same
    # depth. Both are computed once per command up front, indented for their eventual context.

    local oneWordArmIndent="            "
    (( ${#twoWordCommands_[@]} )) && oneWordArmIndent="                    "
    local twoWordArmIndent="            "

    declare -A armFor_=()
    local fnSpec handler tmpSpec argStart armIndent
    local -a argsSpec
    local usesProjectCompletion_=0
    for command in "${commands_[@]}"; do
        fnSpec="${commandSpecRef_[${command}]}"
        handler="${fnSpec%(*}"
        tmpSpec="${fnSpec#*(}"
        IFS=' ' read -ra argsSpec <<< "${tmpSpec%*)}"
        _parseArgumentSpec argsSpec

        local -a docPosNames_=()
        if [[ -n "${argsCliDocs_[${command}]+x}" ]]; then
            local mainDocBlock_ extraDocBlock_
            _genSplitDocBlock "${argsCliDocs_[${command}]}" mainDocBlock_ extraDocBlock_
            _genDocPositionalNames "${mainDocBlock_}" docPosNames_
        fi

        if [[ "${command}" == *' '* && "${command}" != *'|'* ]]; then
            argStart=3; armIndent="${twoWordArmIndent}"
        else
            argStart=2; armIndent="${oneWordArmIndent}"
        fi
        armFor_[${command}]="${ _genCompletionArm; }"
    done

    # Each project's completions/<project>.bash is sourced independently and lazily by
    # bash-completion's dynamic loader, with no guaranteed load order relative to any other
    # project's file — so this helper is embedded directly here (rather than defined once in
    # a shared file some other loader sources first) whenever any command actually needs it.

    if (( usesProjectCompletion_ )); then
        echo "# Scan PATH for rayvn project roots (dev layout: <root>/bin/, Nix layout:"
        echo "# <prefix>/bin/ with rayvn.pkg under share/) and output their project names, one per line."
        echo "__rayvnCompletionProjects() {"
        echo "    local dir pkg IFS=:"
        echo "    for dir in \$PATH; do"
        echo "        [[ -d \"\${dir}\" ]] || continue"
        echo "        for pkg in \"\${dir}/../rayvn.pkg\" \"\${dir}/../share/\"*/rayvn.pkg; do"
        echo "            [[ -f \"\${pkg}\" ]] && gawk -F\"'\" '/^projectName=/{print \$2; exit}' \"\${pkg}\" 2> /dev/null"
        echo "        done"
        echo "    done | sort -u"
        echo "}"
        echo
    fi

    echo "${funcName}() {"
    echo "    local cur prev words cword"
    echo "    if declare -F _init_completion > /dev/null 2>&1; then"
    echo "        _init_completion || return"
    echo "    else"
    echo "        cur=\"\${COMP_WORDS[COMP_CWORD]}\""
    echo "        prev=\"\${COMP_WORDS[COMP_CWORD-1]}\""
    echo "        words=(\"\${COMP_WORDS[@]}\")"
    echo "        cword=\"\${COMP_CWORD}\""
    echo "    fi"
    echo
    echo "    if (( cword == 1 )); then"
    echo "        COMPREPLY=(\$(compgen -W \"${topWords_[*]} -v --version -h --help\" -- \"\${cur}\"))"
    echo "        return"
    echo "    fi"

    if (( ${#sortedPrefixes_[@]} )); then
        echo
        echo "    case \"\${words[1]}\" in"
        local prefix
        for prefix in "${sortedPrefixes_[@]}"; do
            echo "        ${prefix})"
            echo "            if (( cword == 2 )); then"
            echo "                COMPREPLY=(\$(compgen -W \"${groupSubcommands_[${prefix}]}\" -- \"\${cur}\"))"
            echo "                return"
            echo "            fi"
            echo "            ;;"
        done
        echo "    esac"
    fi

    echo
    if (( ${#twoWordCommands_[@]} )); then
        echo "    case \"\${words[1]} \${words[2]:-}\" in"
        for command in "${twoWordCommands_[@]}"; do
            echo "        \"${command}\")"
            echo "${armFor_[${command}]}"
            echo "            ;;"
        done
        echo "        *)"
        echo "            case \"\${words[1]}\" in"
        for command in "${oneWordCommands_[@]}"; do
            echo "                ${command})"
            echo "${armFor_[${command}]}"
            echo "                    ;;"
        done
        echo "            esac"
        echo "            ;;"
        echo "    esac"
    else
        echo "    case \"\${words[1]}\" in"
        for command in "${oneWordCommands_[@]}"; do
            echo "        ${command})"
            echo "${armFor_[${command}]}"
            echo "            ;;"
        done
        echo "    esac"
    fi
    echo "}"
    echo
    echo "complete -F ${funcName} ${project}"
}

# Emit one command's completion-arm body, indented by the caller-set armIndent local. Relies
# on the spec tables left populated by the preceding _parseArgumentSpec call, plus
# docPosNames_ and argStart also set by the caller (see _genCompletionScript, which invokes
# this once per command via dynamic scoping, the same pattern used throughout this file).
_genCompletionArm() {
    local -a sortedAliases_=()
    (( ${#argsOptionNames_[@]} )) && mapfile -t sortedAliases_ <<< "${ printf '%s\n' "${!argsOptionNames_[@]}" | sort; }"

    echo "${armIndent}[[ \"\${cur}\" == -* ]] && { COMPREPLY=(\$(compgen -W \"${sortedAliases_[*]}\" -- \"\${cur}\")); return; }"

    # Option value completion, keyed on $prev, for enum/bool/file/dir typed options (not
    # variadic ones, which greedily consume until the next '-'-prefixed token)

    local canonical alias type pattern
    local -a prevLines_=()
    local -a canonicals_=()
    (( ${#argsOptionTypes_[@]} )) && mapfile -t canonicals_ <<< "${ printf '%s\n' "${!argsOptionTypes_[@]}" | sort; }"
    for canonical in "${canonicals_[@]}"; do
        [[ -n "${argsOptionVariadic_[${canonical}]+x}" ]] && continue
        type="${argsOptionTypes_[${canonical}]}"
        local values="${type%|...}"; values="${values//|/ }" # an enum's words; for suggested values, without the ...
        local -a aliasesFor_=()
        for alias in "${sortedAliases_[@]}"; do
            [[ "${argsOptionNames_[${alias}]}" == "${canonical}" ]] && aliasesFor_+=("${alias}")
        done
        pattern="${aliasesFor_[*]}"; pattern="${pattern// /|}"
        case "${type}" in
            *'|'*) prevLines_+=("${armIndent}    ${pattern}) COMPREPLY=(\$(compgen -W \"${values}\" -- \"\${cur}\")); return ;;") ;;
            bool)  prevLines_+=("${armIndent}    ${pattern}) COMPREPLY=(\$(compgen -W \"true false\" -- \"\${cur}\")); return ;;") ;;
            file)  prevLines_+=("${armIndent}    ${pattern}) COMPREPLY=(\$(compgen -f -- \"\${cur}\")); return ;;") ;;
            dir)   prevLines_+=("${armIndent}    ${pattern}) COMPREPLY=(\$(compgen -d -- \"\${cur}\")); return ;;") ;;
            exe)   prevLines_+=("${armIndent}    ${pattern}) COMPREPLY=(\$(compgen -A file -A command -- \"\${cur}\")); return ;;") ;;
        esac
    done
    if (( ${#prevLines_[@]} )); then
        echo "${armIndent}case \"\${prev}\" in"
        printf '%s\n' "${prevLines_[@]}"
        echo "${armIndent}esac"
    fi

    # Positional completion: type-specific for leading typed positions (enum/bool/file/dir),
    # else project-name completion when that position's (or the wildcard's) doc name is
    # exactly 'PROJECT' — see the doc comment above _genCompletionScript

    local i nTyped=0 hasWildcard=0
    for (( i = 0; i < ${#argsArgumentTypes_[@]}; i++ )); do
        if [[ "${argsArgumentTypes_[i]}" == '*' ]]; then hasWildcard=1; break; fi
        (( nTyped++ ))
    done

    (( nTyped > 0 || hasWildcard )) || return 0

    echo "${armIndent}local relIdx_=\$(( cword - ${argStart} ))"
    local posName
    for (( i = 0; i < nTyped; i++ )); do
        type="${argsArgumentTypes_[i]}"
        local values="${type%|...}"; values="${values//|/ }" # an enum's words; for suggested values, without the ...
        posName="${docPosNames_[i]:-}"
        case "${type}" in
            *'|'*) echo "${armIndent}(( relIdx_ == ${i} )) && { COMPREPLY=(\$(compgen -W \"${values}\" -- \"\${cur}\")); return; }" ;;
            bool)  echo "${armIndent}(( relIdx_ == ${i} )) && { COMPREPLY=(\$(compgen -W \"true false\" -- \"\${cur}\")); return; }" ;;
            file)  echo "${armIndent}(( relIdx_ == ${i} )) && { COMPREPLY=(\$(compgen -f -- \"\${cur}\")); return; }" ;;
            dir)   echo "${armIndent}(( relIdx_ == ${i} )) && { COMPREPLY=(\$(compgen -d -- \"\${cur}\")); return; }" ;;
            exe)   echo "${armIndent}(( relIdx_ == ${i} )) && { COMPREPLY=(\$(compgen -A file -A command -- \"\${cur}\")); return; }" ;;
            *)
                if [[ "${posName%...}" == 'PROJECT' ]]; then
                    echo "${armIndent}(( relIdx_ == ${i} )) && { COMPREPLY=(\$(compgen -W \"\$(__rayvnCompletionProjects)\" -- \"\${cur}\")); return; }"
                    usesProjectCompletion_=1
                fi
                ;;
        esac
    done
    if (( hasWildcard )); then
        posName="${docPosNames_[nTyped]:-}"
        if [[ "${posName%...}" == 'PROJECT' ]]; then
            echo "${armIndent}(( relIdx_ >= ${nTyped} )) && { COMPREPLY=(\$(compgen -W \"\$(__rayvnCompletionProjects)\" -- \"\${cur}\")); return; }"
            usesProjectCompletion_=1
        fi
    fi
}

# ◇ Generate a native zsh completion script (#compdef + _arguments/_describe) for a CLI spec,
#   the zsh counterpart to _generateCompletions. Reuses the same spec tables and doc-block
#   parsing as the bash generator and the usage-function generator, but — unlike bash's
#   compgen, which has no concept of a description next to a candidate — surfaces each
#   option's and positional's doc-comment description directly in the completion menu via
#   _arguments' '[description]' syntax, and each command/subcommand's first summary line via
#   _describe.
#
# · ARGS
#
#   project (string)    The project name.
#   specVar (mapRef)    The name of the CLI specification map.

_generateZshCompletions() {
    local project="$1"
    local -n commandSpecRef_="$2"
    _genZshCompletionScript "${project}" "$2"
}

_genZshCompletionScript() {
    local project="$1"
    local -n commandSpecRef_="$2"
    declare -A argsOptionNames_
    declare -A argsOptionTypes_
    declare -A argsOptionDefaults_
    declare -A argsOptionVariadic_
    declare -A argsOptionRepeatable_
    declare -a argsGroups_
    declare -a argsArgumentTypes_
    declare -i argsMinArgs_=0
    declare -A argsOptionEmptyOk_
    declare -i argsDashWords_=0
    declare -p argsCliDocs_ &> /dev/null || local -A argsCliDocs_=()

    local -a commands_=() twoWordCommands_=() oneWordCommands_=() sortedPrefixes_=()
    declare -A groupSubcommands_=()
    _genClassifyCommands "$2"

    # Top-level command candidates for _describe: one-word commands contribute each '|'-joined
    # alias as its own 'name:summary' entry; two-word command group prefixes contribute a bare
    # 'prefix:' entry (no single summary applies to a whole group of subcommands)

    local -a topCandidates_=()
    local command word summary
    for command in "${oneWordCommands_[@]}"; do
        local -a aliasWords_=()
        IFS='|' read -ra aliasWords_ <<< "${command// /}"
        summary="${ _genFirstSummaryLine "${argsCliDocs_[${command}]:-}"; }"
        for word in "${aliasWords_[@]}"; do
            topCandidates_+=("${word}:${ _escapeZshDesc "${summary}"; }")
        done
    done
    local prefix
    for prefix in "${sortedPrefixes_[@]}"; do
        topCandidates_+=("${prefix}:")
    done

    local funcName="_${project}"

    # Per-command completion arms, computed once per command up front (same reasoning as the
    # bash generator: each needs its own _parseArgumentSpec/doc-parsing pass). One-word arms
    # nest under 'args) case $words[1] in'; two-word arms nest one level deeper, under each
    # prefix's own 'subcommand -> args) case $words[1] in'.

    local oneWordArmIndent="                    "
    local twoWordArmIndent="                                    "

    declare -A armFor_=()
    local fnSpec handler tmpSpec armIndent
    local -a argsSpec
    local usesProjectCompletion_=0
    for command in "${commands_[@]}"; do
        fnSpec="${commandSpecRef_[${command}]}"
        handler="${fnSpec%(*}"
        tmpSpec="${fnSpec#*(}"
        IFS=' ' read -ra argsSpec <<< "${tmpSpec%*)}"
        _parseArgumentSpec argsSpec

        local -A optDesc_=()
        local -a posDesc_=()
        local -a docPosNames_=()
        if [[ -n "${argsCliDocs_[${command}]+x}" ]]; then
            _genDocDescriptions "${argsCliDocs_[${command}]}" optDesc_ posDesc_
            local mainDocBlock_ extraDocBlock_
            _genSplitDocBlock "${argsCliDocs_[${command}]}" mainDocBlock_ extraDocBlock_
            _genDocPositionalNames "${mainDocBlock_}" docPosNames_
        fi

        if [[ "${command}" == *' '* && "${command}" != *'|'* ]]; then
            armIndent="${twoWordArmIndent}"
        else
            armIndent="${oneWordArmIndent}"
        fi
        armFor_[${command}]="${ _genZshCompletionArm; }"
    done

    # Shared project-name completion helper (bash-compatible stdout-listing function, reused
    # verbatim from the bash generator) plus a zsh wrapper that feeds its output to _describe.
    # Only emitted if some arm actually needs it — see _genCompletionScript for why this is
    # embedded here rather than defined once in a shared file: each project's completions file
    # is sourced independently with no guaranteed load order.

    if (( usesProjectCompletion_ )); then
        echo "# Scan PATH for rayvn project roots (dev layout: <root>/bin/, Nix layout:"
        echo "# <prefix>/bin/ with rayvn.pkg under share/) and output their project names, one per line."
        echo "__rayvnCompletionProjects() {"
        echo "    local dir pkg IFS=:"
        echo "    for dir in \$PATH; do"
        echo "        [[ -d \"\${dir}\" ]] || continue"
        echo "        for pkg in \"\${dir}/../rayvn.pkg\" \"\${dir}/../share/\"*/rayvn.pkg; do"
        echo "            [[ -f \"\${pkg}\" ]] && gawk -F\"'\" '/^projectName=/{print \$2; exit}' \"\${pkg}\" 2> /dev/null"
        echo "        done"
        echo "    done | sort -u"
        echo "}"
        echo
        echo "_rayvn_projects() {"
        echo "    local -a projects; projects=(\${(f)\"\$(__rayvnCompletionProjects)\"})"
        echo "    _describe 'project' projects"
        echo "}"
        echo
    fi

    echo "${funcName}() {"
    echo "    local curcontext=\"\$curcontext\" state line"
    echo "    typeset -A opt_args"
    echo
    echo "    _arguments -C \\"
    echo "        '1: :->command' \\"
    echo "        '*::arg:->args'"
    echo
    echo "    case \$state in"
    echo "        command)"
    echo "            local -a commands=("
    local c
    for c in "${topCandidates_[@]}"; do
        echo "                '${c}'"
    done
    echo "            )"
    echo "            _describe 'command' commands"
    echo "            ;;"
    echo "        args)"
    echo "            case \$words[1] in"

    local sub
    local -a subs_
    for prefix in "${sortedPrefixes_[@]}"; do
        echo "                ${prefix})"
        echo "                    _arguments -C \\"
        echo "                        '1: :->subcommand' \\"
        echo "                        '*::arg:->args'"
        echo "                    case \$state in"
        echo "                        subcommand)"
        echo "                            local -a subcommands=("
        subs_=(); read -ra subs_ <<< "${groupSubcommands_[${prefix}]}"
        for sub in "${subs_[@]}"; do
            summary="${ _genFirstSummaryLine "${argsCliDocs_["${prefix} ${sub}"]:-}"; }"
            echo "                                '${sub}:${ _escapeZshDesc "${summary}"; }'"
        done
        echo "                            )"
        echo "                            _describe 'subcommand' subcommands"
        echo "                            ;;"
        echo "                        args)"
        echo "                            case \$words[1] in"
        for sub in "${subs_[@]}"; do
            command="${prefix} ${sub}"
            echo "                                ${sub})"
            echo "${armFor_[${command}]}"
            echo "                                    ;;"
        done
        echo "                            esac"
        echo "                            ;;"
        echo "                    esac"
        echo "                    ;;"
    done

    for command in "${oneWordCommands_[@]}"; do
        echo "                ${command})"
        echo "${armFor_[${command}]}"
        echo "                    ;;"
    done
    echo "            esac"
    echo "            ;;"
    echo "    esac"
    echo "}"
    echo
    echo "(( \$+functions[compdef] )) && compdef ${funcName} ${project}"
}

# Emit one command's zsh `_arguments` spec entries, indented by the caller-set armIndent
# local (dynamic scoping, same convention as _genCompletionArm). Relies on the spec tables
# left populated by the preceding _parseArgumentSpec call, plus optDesc_/posDesc_/docPosNames_
# also set by the caller (see _genZshCompletionScript).
_genZshCompletionArm() {
    local -a sortedAliases_=()
    (( ${#argsOptionNames_[@]} )) && mapfile -t sortedAliases_ <<< "${ printf '%s\n' "${!argsOptionNames_[@]}" | sort; }"

    local alias canonical
    declare -A aliasesOfCanonical_=()
    for alias in "${sortedAliases_[@]}"; do
        canonical="${argsOptionNames_[${alias}]}"
        aliasesOfCanonical_[${canonical}]+="${aliasesOfCanonical_[${canonical}]:+ }${alias}"
    done

    declare -A canonicalSet_=()
    for alias in "${sortedAliases_[@]}"; do canonicalSet_[${argsOptionNames_[${alias}]}]=1; done
    local -a canonicals_=()
    (( ${#canonicalSet_[@]} )) && mapfile -t canonicals_ <<< "${ printf '%s\n' "${!canonicalSet_[@]}" | sort; }"

    # Each canonical's zsh mutex word list: its own aliases, plus — if it's part of an
    # exclusion group — every other member's aliases too, so e.g. [--fix|--ask] makes -f/--fix
    # mutually exclusive with -a/--ask, not just with each other's own aliases

    declare -A mutexOf_=()
    for canonical in "${canonicals_[@]}"; do
        mutexOf_[${canonical}]="${aliasesOfCanonical_[${canonical}]}"
    done
    local group memberCanonical combined
    local -a members_
    for group in "${argsGroups_[@]}"; do
        IFS='|' read -ra members_ <<< "${group}"
        combined=''
        for memberCanonical in "${members_[@]}"; do
            combined+="${combined:+ }${aliasesOfCanonical_[${memberCanonical}]:-${memberCanonical}}"
        done
        for memberCanonical in "${members_[@]}"; do
            mutexOf_[${memberCanonical}]="${combined}"
        done
    done

    local -a specLines_=()
    local type desc mutexStr braceList a
    local -a aliasArr_
    for canonical in "${canonicals_[@]}"; do
        type="${argsOptionTypes_[${canonical}]:-}"
        local values="${type%|...}"; values="${values//|/ }" # an enum's words; for suggested values, without the ...
        desc="${optDesc_[${canonical}]:-}"
        [[ -z "${desc}" && "${canonical}" == '--help' ]] && desc="Print this help message."
        mutexStr="${mutexOf_[${canonical}]:-${aliasesOfCanonical_[${canonical}]}}"

        aliasArr_=(${aliasesOfCanonical_[${canonical}]})
        if (( ${#aliasArr_[@]} > 1 )); then
            braceList=''
            for a in "${aliasArr_[@]}"; do braceList+="${braceList:+,}${a}"; done
            braceList="{${braceList}}"
        else
            braceList="${aliasArr_[0]}"
        fi

        local action=''
        if [[ -n "${argsOptionVariadic_[${canonical}]+x}" ]]; then
            action=":${ _argsOptKey "${canonical}"; }:"
        elif [[ -n "${type}" ]]; then
            case "${type}" in
                *'|'*) action=":${ _argsOptKey "${canonical}"; }:(${values})" ;;
                bool)  action=":${ _argsOptKey "${canonical}"; }:(true false)" ;;
                file)  action=":${ _argsOptKey "${canonical}"; }:_files" ;;
                dir)   action=":${ _argsOptKey "${canonical}"; }:_files -/" ;;
                exe)   action=":${ _argsOptKey "${canonical}"; }:_command_names -e" ;;
                *)     action=":${ _argsOptKey "${canonical}"; }:" ;;
            esac
        fi

        if [[ -n "${argsOptionRepeatable_[${canonical}]+x}" ]]; then
            specLines_+=("${armIndent}'*'${braceList}'[${ _escapeZshDesc "${desc}"; }]${action}'")
        else
            specLines_+=("${armIndent}'(${mutexStr})'${braceList}'[${ _escapeZshDesc "${desc}"; }]${action}'")
        fi
    done

    # Positional args: numbered in spec order (1-based, relative to $words as re-sliced by the
    # enclosing _arguments -C '*::arg:->args'), wildcard (if present) as a trailing '*' entry

    local i nTyped=0 hasWildcard=0
    for (( i = 0; i < ${#argsArgumentTypes_[@]}; i++ )); do
        if [[ "${argsArgumentTypes_[i]}" == '*' ]]; then hasWildcard=1; break; fi
        (( nTyped++ ))
    done

    local posName
    for (( i = 0; i < nTyped; i++ )); do
        type="${argsArgumentTypes_[i]}"
        local values="${type%|...}"; values="${values//|/ }" # an enum's words; for suggested values, without the ...
        posName="${docPosNames_[i]:-arg$(( i+1 ))}"
        action=''
        case "${type}" in
            *'|'*) action="(${values})" ;;
            bool)  action="(true false)" ;;
            file)  action="_files" ;;
            dir)   action="_files -/" ;;
            exe)   action="_command_names -e" ;;
            *)
                if [[ "${posName%...}" == 'PROJECT' ]]; then
                    action="_rayvn_projects"
                    usesProjectCompletion_=1
                fi
                ;;
        esac
        specLines_+=("${armIndent}'$(( i+1 )):${posName}:${action}'")
    done

    if (( hasWildcard )); then
        posName="${docPosNames_[nTyped]:-args}"
        action=''
        if [[ "${posName%...}" == 'PROJECT' ]]; then
            action="_rayvn_projects"
            usesProjectCompletion_=1
        fi
        specLines_+=("${armIndent}'*:${posName}:${action}'")
    fi

    if (( ${#specLines_[@]} )); then
        echo "${armIndent}_arguments \\"
        local last=$(( ${#specLines_[@]} - 1 ))
        for (( i = 0; i <= last; i++ )); do
            if (( i == last )); then
                printf '%s\n' "${specLines_[i]}"
            else
                printf '%s \\\n' "${specLines_[i]}"
            fi
        done
    else
        echo "${armIndent}_message 'no arguments'"
    fi
}

# Generate a ${handler}CmdUsage() function from a doc comment block. Relies on the spec tables
# left populated by the preceding _genParseFunction call. Doc block format: summary lines,
# then indented entry lines of 'key  description' where key is an option (any alias) or, in
# positional order, a display name for each positional. All options and positionals must be
# documented; --help is documented automatically. A blank comment line ends this structured,
# validated part; anything after it is echoed verbatim, unwrapped and unvalidated (see
# _genSplitDocBlock) — free-form appendix material that isn't describing the command's
# arguments belongs there rather than in the structured part. If ${handler}CmdUsageExtra is
# defined at runtime it is called after the generated content (both may be used together).
# displayName is what's shown in the synopsis (e.g. 'docs audit' for a two-word command),
# which may differ from the camelCase handler identifier used to name the generated function;
# defaults to handler when not given.
_genUsageFunction() {
    local project="$1"
    local handler="$2"
    local docBlock="$3"
    local displayName="${4:-${handler}}"

    local mainBlock extraBlock
    _genSplitDocBlock "${docBlock}" mainBlock extraBlock

    # Parse the doc block

    local -a summary_=() entryKeys_=() entryDescs_=()
    local line
    while IFS= read -r line; do
        [[ -z "${line//[[:space:]]/}" ]] && continue
        if [[ "${line}" =~ ^[[:space:]]+([^[:space:]]+)[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]]; then
            entryKeys_+=("${BASH_REMATCH[1]}")
            entryDescs_+=("${BASH_REMATCH[2]}")
        else
            summary_+=("${line}")
        fi
    done <<< "${mainBlock%$'\n'}"

    # Group aliases by canonical, sorted for deterministic output

    # An option's short (single letter) alias, if any, is shown in place of its long name in the synopsis and
    # before it in the option list, e.g. '[-i IDENTITY]' and '-i, --identity IDENTITY'.

    declare -A aliasesOf_ shortOf_
    local alias canonical
    local -a sortedAliases_=()
    (( ${#argsOptionNames_[@]} )) && mapfile -t sortedAliases_ <<< "${ printf '%s\n' "${!argsOptionNames_[@]}" | sort; }"
    for alias in "${sortedAliases_[@]}"; do
        canonical="${argsOptionNames_[${alias}]}"
        [[ "${alias}" == "${canonical}" ]] && continue
        if [[ ${alias} =~ ^-[a-zA-Z0-9]$ && -z "${shortOf_[${canonical}]+x}" ]]; then
            shortOf_[${canonical}]="${alias}"
        else
            aliasesOf_[${canonical}]+=", ${alias}"
        fi
    done

    # An enum whose alternatives are too long to show inline uses a NAME placeholder instead, with the
    # alternatives listed in its description, so that it does not push the description column too far right.

    _isLongEnum() {
        [[ $1 == *'|'* ]] && (( ${#1} > 20 ))
    }

    # Build the option label (aliases plus value placeholder) for a canonical name

    _optionLabel() {
        local canonical_=$1
        local label_="${shortOf_[${canonical_}]:+${shortOf_[${canonical_}]}, }${canonical_}${aliasesOf_[${canonical_}]:-}"
        local type_="${argsOptionTypes_[${canonical_}]:-}"
        local shortName_; shortName_="${ _argsOptKey "${canonical_}"; }"
        if [[ -n "${argsOptionVariadic_[${canonical_}]+x}" ]]; then
            label_+=" [${shortName_^^}...]"
        elif [[ -n "${type_}" ]]; then
            case "${type_}" in
                bool)  label_+=" true|false" ;;
                *'|...') label_+=" ${shortName_^^}" ;; # suggested values, not a constraint
                *'|'*) if _isLongEnum "${type_}"; then label_+=" ${shortName_^^}"; else label_+=" ${type_}"; fi ;;
                *)     label_+=" ${shortName_^^}" ;;
            esac
        fi
        echo "${label_}"
    }

    # Appends to descRef what an enum or suggested-values type allows, when the label does not show it

    _typeValuesDesc() {
        local type_="$1"
        local -n descRef_=$2
        if [[ ${type_} == *'|...' ]]; then
            type_="${type_%|...}"
            descRef_+=" For example: ${type_//|/, }."
        elif _isLongEnum "${type_}"; then
            descRef_+=" One of: ${type_//|/, }."
        fi
    }

    # Classify doc entries: options by alias, positionals by order

    local -A documented_=()
    local -a labels_=() descs_=() posNames_=()
    local i key desc
    for (( i = 0; i < ${#entryKeys_[@]}; i++ )); do
        key="${entryKeys_[i]}"
        desc="${entryDescs_[i]}"
        [[ -z "${argsOptionNames_[${key}]+x}" && ${key} == -*'|'* ]] && key="${key%%|*}"   # allow alias-list keys, e.g. --repo|-r
        if [[ -n "${argsOptionNames_[${key}]+x}" ]]; then
            canonical="${argsOptionNames_[${key}]}"
            _typeValuesDesc "${argsOptionTypes_[${canonical}]:-}" desc
            [[ -n "${argsOptionDefaults_[${canonical}]+x}" ]] && desc+=" (default: ${argsOptionDefaults_[${canonical}]})"
            labels_+=("${ _optionLabel "${canonical}"; }")
            descs_+=("${desc}")
            documented_[${canonical}]=1
        elif [[ ${key} == -* ]]; then
            invalidArgs "${handler}: usage doc references unknown option '${key}'"
        else
            (( ${#posNames_[@]} < ${#argsArgumentTypes_[@]} )) || invalidArgs "${handler}: usage doc has more positional entries than the spec"
            posNames_+=("${key}")
            labels_+=("${key}")
            descs_+=("${desc}")
        fi
    done

    # Every option and positional must be documented; --help is auto-documented

    local -A canonicalSet_=()
    for alias in "${sortedAliases_[@]}"; do canonicalSet_[${argsOptionNames_[${alias}]}]=1; done
    for canonical in "${!canonicalSet_[@]}"; do
        [[ -n "${documented_[${canonical}]+x}" || "${canonical}" == '--help' ]] || \
            invalidArgs "${handler}: option ${canonical} is not documented in the usage doc block"
    done
    (( ${#posNames_[@]} == ${#argsArgumentTypes_[@]} )) || \
        invalidArgs "${handler}: usage doc must name all ${#argsArgumentTypes_[@]} positional argument(s)"
    if [[ -n "${argsOptionNames_['--help']+x}" && -z "${documented_['--help']+x}" ]]; then
        labels_+=("${ _optionLabel --help; }")
        descs_+=("Print this help message.")
    fi

    # Build the synopsis: command, positionals (bracketed when optional), groups, then options

    local synopsis="${project} ${displayName}"
    local posName
    for (( i = 0; i < ${#argsArgumentTypes_[@]}; i++ )); do
        posName="${posNames_[i]}"
        if [[ "${argsArgumentTypes_[i]}" == '*' ]]; then
            synopsis+=" [${posName%%.*}...]"
        elif (( i < argsMinArgs_ )); then
            synopsis+=" ${posName}"
        else
            synopsis+=" [${posName}]"
        fi
    done
    local group
    local -A grouped_=()
    for group in "${argsGroups_[@]}"; do
        local -a members_=() shown_=()
        local member_ memberCanonical_
        IFS='|' read -ra members_ <<< "${group}"
        for member_ in "${members_[@]}"; do
            memberCanonical_="${argsOptionNames_[${member_}]:-${member_}}"
            shown_+=("${shortOf_[${memberCanonical_}]:-${memberCanonical_}}") # short form, as for other options
            grouped_[${memberCanonical_}]=1
        done
        local groupText_; printf -v groupText_ '%s | ' "${shown_[@]}"
        synopsis+=" [${groupText_% | }]"
    done
    local -a sortedCanonicals_=()
    (( ${#canonicalSet_[@]} )) && mapfile -t sortedCanonicals_ <<< "${ printf '%s\n' "${!canonicalSet_[@]}" | sort; }"
    for canonical in "${sortedCanonicals_[@]}"; do
        [[ "${canonical}" == '--help' || -n "${grouped_[${canonical}]+x}" ]] && continue
        local type_="${argsOptionTypes_[${canonical}]:-}"
        local shortName; shortName="${ _argsOptKey "${canonical}"; }"
        local optionName="${shortOf_[${canonical}]:-${canonical}}"
        if [[ -n "${argsOptionVariadic_[${canonical}]+x}" ]]; then
            synopsis+=" [${optionName} [${shortName^^}...]]"
        elif [[ -n "${argsOptionRepeatable_[${canonical}]+x}" ]]; then
            synopsis+=" [${optionName} ${shortName^^}]..."
        elif [[ -n "${type_}" ]]; then
            local placeholder
            case "${type_}" in
                bool)  placeholder='true|false' ;;
                *'|...') placeholder="${shortName^^}" ;; # suggested values, not a constraint
                *'|'*) if _isLongEnum "${type_}"; then placeholder="${shortName^^}"; else placeholder="${type_}"; fi ;;
                *)     placeholder="${shortName^^}" ;;
            esac
            synopsis+=" [${optionName} ${placeholder}]"
        else
            synopsis+=" [${optionName}]"
        fi
    done

    # Compute the description column and emit

    local maxLabel=0
    for (( i = 0; i < ${#labels_[@]}; i++ )); do
        (( ${#labels_[i]} > maxLabel )) && maxLabel=${#labels_[i]}
    done
    local column=$(( maxLabel + 6 ))

    local synopsisRest="${synopsis#"${project} ${displayName}"}"
    synopsisRest="${synopsisRest# }"

    # Word-wrap text to the given width, one output line per printed line

    _wrapUsage() {
        local width=$1
        local -a words
        read -ra words <<< "$2"
        local word line=''
        for word in "${words[@]}"; do
            if [[ -z "${line}" ]]; then
                line="${word}"
            elif (( ${#line} + 1 + ${#word} <= width )); then
                line+=" ${word}"
            else
                printf '%s\n' "${line}"
                line="${word}"
            fi
        done
        [[ -n "${line}" ]] && printf '%s\n' "${line}"
        return 0
    }

    echo "${handler}CmdUsage() {"
    echo "    echo"

    # Summary: joined and re-wrapped to the standard width, with only its first sentence in bold

    if (( ${#summary_[@]} )); then
        local summaryText="${summary_[*]}"
        local -a lineWords
        local boldWords; boldWords=${ _firstSentenceWords "${summaryText}"; }
        while IFS= read -r line; do
            read -ra lineWords <<< "${line}"
            if (( boldWords >= ${#lineWords[@]} )); then
                echo "    show bold \"${ _escapeUsage "${line}"; }\""
            elif (( boldWords > 0 )); then
                echo "    show bold \"${ _escapeUsage "${lineWords[*]:0:boldWords}"; }\"" \
                     "literal \"${ _escapeUsage "${lineWords[*]:boldWords}"; }\""
            else
                echo "    echo \"${ _escapeUsage "${line}"; }\""
            fi
            (( boldWords = boldWords > ${#lineWords[@]} ? boldWords - ${#lineWords[@]} : 0 ))
        done <<< "${ _wrapUsage ${_argsUsageWidth} "${summaryText}"; }"
        echo "    echo"
    fi

    # Synopsis: wrapped with continuation lines aligned under the arguments

    local synIndent=$(( 7 + ${#project} + 1 + ${#displayName} + 1 ))
    local -a synLines=()
    if [[ -n "${synopsisRest}" ]]; then

        # Never break inside a bracketed or parenthesized group (e.g. '[-r RECIPIENT]...'): protect its spaces while wrapping

        local unbroken='' char depth=0 j
        for (( j = 0; j < ${#synopsisRest}; j++ )); do
            char="${synopsisRest:j:1}"
            case "${char}" in
                '[' | '(') (( depth++ )) ;;
                ']' | ')') (( depth > 0 )) && (( depth-- )) ;;
                ' ') (( depth > 0 )) && char=$'\x1f' ;;
            esac
            unbroken+="${char}"
        done
        mapfile -t synLines <<< "${ _wrapUsage $(( _argsUsageWidth - synIndent )) "${unbroken}"; }"
        for (( j = 0; j < ${#synLines[@]}; j++ )); do
            synLines[j]="${synLines[j]//$'\x1f'/ }"
        done
    fi
    if (( ${#synLines[@]} )); then
        echo "    show \"Usage:\" bold blue \"${project} ${displayName}\" \"${ _escapeUsage "${synLines[0]}"; }\""
        local synPad; printf -v synPad '%*s' ${synIndent} ''
        for (( i = 1; i < ${#synLines[@]}; i++ )); do
            echo "    echo \"${synPad}${ _escapeUsage "${synLines[i]}"; }\""
        done
    else
        echo "    show \"Usage:\" bold blue \"${project} ${displayName}\""
    fi
    echo "    echo"

    # Entries: descriptions wrapped to the standard width with aligned continuations

    local -a descLines=()
    local j
    for (( i = 0; i < ${#labels_[@]}; i++ )); do
        mapfile -t descLines <<< "${ _wrapUsage $(( _argsUsageWidth - column )) "${descs_[i]}"; }"
        echo "    showOption \"${ _escapeUsage "${labels_[i]}"; }\" \"${ _escapeUsage "${descLines[0]}"; }\" ${column}"
        for (( j = 1; j < ${#descLines[@]}; j++ )); do
            echo "    showOption \"\" \"${ _escapeUsage "${descLines[j]}"; }\" ${column}"
        done
    done

    # Verbatim extra content from the doc block (see _genSplitDocBlock), echoed as-is —
    # no wrapping, no validation, one line per echo, blank lines preserved

    if [[ -n "${extraBlock}" ]]; then
        echo "    echo"
        while IFS= read -r line; do
            [[ -z "${line}" ]] && echo "    echo" || echo "    echo \"${ _escapeUsage "${line}"; }\""
        done <<< "${extraBlock%$'\n'}"
    fi
    echo "    declare -F ${handler}CmdUsageExtra > /dev/null && ${handler}CmdUsageExtra"
    echo "    bye \"\$@\""
    echo "}"
}

# Extract positional display names from a doc block, in spec order, so _genParseFunction
# can name the specific missing argument(s) in its arity-check message. Requires the spec
# tables (argsOptionNames_, argsArgumentTypes_) to already be populated via _parseArgumentSpec.
# This mirrors _genUsageFunction's own entry classification but only needs the key, not the
# description; _genUsageFunction re-classifies the same doc block independently afterward and
# is the source of truth for validating the doc is complete and correct.
_genDocPositionalNames() {
    local docBlock="$1"
    local -n posNamesOutRef_="$2"
    posNamesOutRef_=()

    local -a entryKeys_=()
    local line key
    while IFS= read -r line; do
        [[ "${line}" =~ ^[[:space:]]+([^[:space:]]+) ]] && entryKeys_+=("${BASH_REMATCH[1]}")
    done <<< "${docBlock}"

    for key in "${entryKeys_[@]}"; do
        [[ -z "${argsOptionNames_[${key}]+x}" && ${key} == -*'|'* ]] && key="${key%%|*}"
        [[ -n "${argsOptionNames_[${key}]+x}" || ${key} == -* ]] || posNamesOutRef_+=("${key}")
    done
}

# Extract per-option and per-positional descriptions from a doc block's main section, for the
# zsh completion generator (which embeds raw description text in each _arguments spec entry,
# unlike _genUsageFunction which formats descriptions into a usage function body). The doc
# block is assumed already valid — validated once by _genUsageFunction when the command's usage
# function was generated — so this does no re-validation, just re-extraction. Requires the spec
# tables (argsOptionNames_) already populated via _parseArgumentSpec.
_genDocDescriptions() {
    local docBlock="$1"
    local -n optDescOutRef_="$2"   # assoc array: canonical option name -> description
    local -n posDescOutRef_="$3"   # indexed array: positional index -> description
    optDescOutRef_=()
    posDescOutRef_=()

    local mainBlock extraBlock
    _genSplitDocBlock "${docBlock}" mainBlock extraBlock

    local line key desc canonical
    local -i posIndex=0
    while IFS= read -r line; do
        [[ "${line}" =~ ^[[:space:]]+([^[:space:]]+)[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]] || continue
        key="${BASH_REMATCH[1]}"
        desc="${BASH_REMATCH[2]}"
        [[ -z "${argsOptionNames_[${key}]+x}" && ${key} == -*'|'* ]] && key="${key%%|*}"
        if [[ -n "${argsOptionNames_[${key}]+x}" ]]; then
            canonical="${argsOptionNames_[${key}]}"
            optDescOutRef_[${canonical}]="${desc}"
        elif [[ ${key} != -* ]]; then
            posDescOutRef_[posIndex]="${desc}"
            (( posIndex++ ))
        fi
    done <<< "${mainBlock%$'\n'}"
}

# Split a doc block at its first blank comment line into a "main" part (summary + entries;
# validated against the spec and reformatted, exactly as before) and an "extra" part (raw text
# after that line, echoed verbatim with no validation or wrapping). A blank comment line was
# already meaningless noise the parser dropped, so using the first one as this boundary adds
# no new syntax: it lets free-form appendix material (not describing the command's arguments,
# e.g. pages' record-markup reference) live in the same spec comment instead of a separate
# hand-written ${handler}CmdUsageExtra function, keeping a command's documentation together.
_genSplitDocBlock() {
    local docBlock="$1"
    local -n mainOutRef_="$2"
    local -n extraOutRef_="$3"
    mainOutRef_=''
    extraOutRef_=''

    # <<< always appends its own trailing newline, so a docBlock that already ends in one (as
    # every doc block does, by construction) would produce one phantom empty final read —
    # strip it first. (Same reason any later <<< over mainOutRef_/extraOutRef_ must do the same.)

    local line inExtra=0
    while IFS= read -r line; do
        if (( inExtra )); then
            extraOutRef_+="${line}"$'\n'
        elif [[ -z "${line//[[:space:]]/}" ]]; then
            inExtra=1
        else
            mainOutRef_+="${line}"$'\n'
        fi
    done <<< "${docBlock%$'\n'}"
}

# Extract the first non-indented (summary) line from a doc block, for a one-line description
# in a group overview's subcommand list. Empty if the block is empty or has no summary line.
_genFirstSummaryLine() {
    local docBlock="$1"
    local line
    while IFS= read -r line; do
        [[ -z "${line//[[:space:]]/}" ]] && continue
        [[ "${line}" =~ ^[[:space:]] ]] && continue
        printf '%s' "${line}"
        return 0
    done <<< "${docBlock}"
}

# Generate a ${prefix}CmdUsage() overview for a two-word command group prefix (e.g. 'docs'),
# listing its subcommands with the first summary line from each one's own doc block (blank if
# a subcommand has none, e.g. it's marked hand-written). The dispatcher calls this instead of
# a bare error for a bare/misspelled subcommand or -h/--help immediately after the prefix, so
# 'rayvn docs', 'rayvn docs -h' and 'rayvn docs bogus' all show something useful. Same optional
# error-message + bye "$@" convention as every other generated usage function.
_genGroupUsageFunction() {
    local project="$1"
    local prefix="$2"
    local subcommandList="$3"   # space-joined, e.g. "audit update"

    local -a subs_; read -ra subs_ <<< "${subcommandList}"
    local -a subSummaries_=()
    local sub
    for sub in "${subs_[@]}"; do
        subSummaries_+=("${ _genFirstSummaryLine "${argsCliDocs_["${prefix} ${sub}"]:-}"; }")
    done

    local maxLen=0
    for sub in "${subs_[@]}"; do (( ${#sub} > maxLen )) && maxLen=${#sub}; done
    local column=$(( maxLen + 6 ))

    local i
    echo "${prefix}CmdUsage() {"
    echo "    echo"
    echo "    show \"Usage:\" bold blue \"${project} ${prefix}\" \"SUBCOMMAND [OPTIONS]\""
    echo "    echo"
    echo "    echo \"Subcommands:\""
    echo "    echo"
    for (( i = 0; i < ${#subs_[@]}; i++ )); do
        echo "    showOption \"${ _escapeUsage "${subs_[i]}"; }\" \"${ _escapeUsage "${subSummaries_[i]}"; }\" ${column}"
    done
    echo "    echo"
    echo "    echo \"Use '${project} ${prefix} SUBCOMMAND --help' for details on a specific subcommand.\""
    echo "    bye \"\$@\""
    echo "}"
}

# Output the check that a word, e.g. '$1', is one of an enum's: a word with a '|' in it, e.g. 'a|b', never is
_genEnumCheck() {
    echo "[[ \"$2\" != *'|'* && \"|$1|\" == *\"|$2|\"* ]] || fail \"$2 must be one of: $1\""
}

_genParseFunction() {
    [[ -n $1 ]] || invalidArgs "arguments specification required"
    local specVar="$1"
    local name="${2:-}"
    local includeResets="${3:-true}"
    local -a posNames_=()
    if [[ -n "${4:-}" ]]; then
        local -n posNamesArgRef_="$4"
        posNames_=("${posNamesArgRef_[@]}")
    fi
    local -n genTypeMapRef_="${argsTypeMap}"
    _parseArgumentSpec "${specVar}"

    # Group option aliases by canonical: long opts first, then short, joined with ' | '.
    # Aliases are iterated in sorted order so generated output is deterministic.
    declare -A longOpts_  # canonical → "--long | --lng ..."
    declare -A shortOpts_ # canonical → "-a | -b ..."
    declare -A canonicalSet_
    local alias canonical
    local -a sortedAliases_=()
    (( ${#argsOptionNames_[@]} )) && mapfile -t sortedAliases_ <<< "${ printf '%s\n' "${!argsOptionNames_[@]}" | sort; }"
    for alias in "${sortedAliases_[@]}"; do
        canonical="${argsOptionNames_[${alias}]}"
        canonicalSet_[${canonical}]=1
        if [[ ${alias} == --* ]]; then
            if [[ -n "${longOpts_[${canonical}]+x}" ]]; then
                longOpts_[${canonical}]+=" | ${alias}"
            else
                longOpts_[${canonical}]="${alias}"
            fi
        elif [[ -n "${shortOpts_[${canonical}]+x}" ]]; then
            shortOpts_[${canonical}]+=" | ${alias}"
        else
            shortOpts_[${canonical}]="${alias}"
        fi
    done

    # Sort canonical names so generated output is deterministic (stable regen diffs and drift checks)

    local -a canonicals_=()
    (( ${#canonicalSet_[@]} )) && mapfile -t canonicals_ <<< "${ printf '%s\n' "${!canonicalSet_[@]}" | sort; }"

    # Build default option values; validate at generation time where safe (no filesystem or custom checks)

    local defaults_='' defVal_ defType_
    for canonical in "${canonicals_[@]}"; do
        [[ -n "${argsOptionDefaults_[${canonical}]+x}" ]] || continue
        defVal_="${argsOptionDefaults_[${canonical}]}"
        defType_="${argsOptionTypes_[${canonical}]}"
        case "${defType_}" in
            *'|...') ;; # suggested values: any value is allowed
            *'|'*) [[ "${defVal_}" != *'|'* && "|${defType_}|" == *"|${defVal_}|"* ]] || invalidArgs "${canonical} default '${defVal_}' must be one of: ${defType_}" ;;
            bool)  assertBool "${defVal_}"; booleanAsInteger "${defVal_}" defVal_ ;;
            int)   assertInt "${defVal_}" ;;
            +int)  assertPositiveInt "${defVal_}" ;;
        esac
        defaults_+="${defaults_:+ }['${ _argsOptKey "${canonical}"; }']=\"${defVal_}\""
    done

    # Build alternation of all option aliases so option values can be checked for
    # missing values (e.g. '--name --force')

    local allOptions=''
    for alias in "${!argsOptionNames_[@]}"; do allOptions+="|${alias}"; done
    allOptions="${allOptions#|}"

    local hasWildcard=0 pureWildcard=0 hasBoolPositional=0 needsValue=0 i argType
    for (( i = 0; i < ${#argsArgumentTypes_[@]}; i++ )); do
        [[ "${argsArgumentTypes_[i]}" == '*' ]] && hasWildcard=1
        [[ "${argsArgumentTypes_[i]}" == 'bool' ]] && hasBoolPositional=1
    done
    [[ ${hasWildcard} == 1 && ${#argsArgumentTypes_[@]} == 1 ]] && pureWildcard=1
    (( hasBoolPositional )) && needsValue=1
    (( ${#argsOptionTypes_[@]} > 0 )) && needsValue=1   # --opt=value arms use value_

    # Build the positional handling lines, shared by the '*' arm and the '--' end-of-options arm

    _wrapCheck() { [[ "$1" == *";"* || "$1" == *"||"* ]] && echo "{ $1; }" || echo "$1"; }
    local -a prefix_=()
    local tail=""
    local nTyped=0
    if (( ! pureWildcard && ${#argsArgumentTypes_[@]} > 0 )); then
        for (( i = 0; i < ${#argsArgumentTypes_[@]}; i++ )); do
            [[ "${argsArgumentTypes_[i]}" == '*' ]] && break
            (( nTyped++ ))
        done
        local -a checks_=()
        for (( i = 0; i < nTyped; i++ )); do
            argType="${argsArgumentTypes_[i]}"
            local argCheck=""
            if [[ ${argType} == *'|...' ]]; then
                : # suggested values: any value is allowed
            elif [[ ${argType} == *'|'* ]]; then
                argCheck="${ _genEnumCheck "${argType}" '$1'; }"
            elif [[ ${argType} == 'bool' ]]; then
                argCheck="assertBool \"\${value_}\"; booleanAsInteger \"\${value_}\" value_"
            else
                local argChecker="${genTypeMapRef_[${argType}]:-}"
                [[ -n "${argChecker}" && "${argChecker}" != '*' ]] && argCheck="${argChecker} \"\$1\""
            fi
            checks_+=("${argCheck}")
        done

        (( hasBoolPositional )) && prefix_+=("value_=\"\$1\"")
        if (( nTyped == 1 && ! hasWildcard )); then
            [[ -n "${checks_[0]}" ]] \
                && prefix_+=("(( argIndex_ == 0 )) && ${ _wrapCheck "${checks_[0]}"; } || unknownArg \"\$1\"") \
                || prefix_+=("(( argIndex_ == 0 )) || unknownArg \"\$1\"")
        else
            (( ! hasWildcard && nTyped > 0 )) && prefix_+=("(( argIndex_ < ${nTyped} )) || unknownArg \"\$1\"")
            for (( i = 0; i < nTyped; i++ )); do
                [[ -n "${checks_[i]}" ]] && prefix_+=("(( argIndex_ == ${i} )) && ${ _wrapCheck "${checks_[i]}"; }")
            done
        fi

        local appendVar="\$1"; (( hasBoolPositional )) && appendVar="\${value_}"
        tail="_args+=(\"${appendVar}\"); (( argIndex_++ )); shift"
    fi

    {
        echo "parse${name^}Args() {"
        if [[ ${includeResets} != false ]]; then
            echo "    _opts=(${defaults_})"
            echo "    _args=()"
        elif [[ -n "${defaults_}" ]]; then
            echo "    _opts+=(${defaults_})"
        fi

        # Reset variadic option value lists. These are dedicated globals (not _opts, whose
        # values are scalar) so they must be reset on every parse regardless of includeResets,
        # whether or not the option ends up being supplied

        local listVarName_
        for canonical in "${canonicals_[@]}"; do
            [[ -n "${argsOptionVariadic_[${canonical}]+x}" || -n "${argsOptionRepeatable_[${canonical}]+x}" ]] || continue
            listVarName_="${ _argsListVarName "${canonical}"; }"
            echo "    declare -g ${listVarName_}=()"
        done

        # Route any fail() during this parse (including from assert* type checkers) to the
        # command's usage function instead of a bare error. CLI subcommand parsers (name
        # known, includeResets false) always have a corresponding CmdUsage; standalone
        # argument-spec parsers fall back to the script's own usage() if one is defined,
        # per rayvn convention, else parsing behaves exactly as if no handler were set.

        echo "    local prevFailHandler_=\"\${_failHandler}\""
        if [[ ${includeResets} == false ]]; then
            echo "    declare -g _failHandler=${name}CmdUsage" # namespace-ok: generated text, not a real declaration here
        else
            echo "    declare -F usage > /dev/null && declare -g _failHandler=usage" # namespace-ok: generated text, not a real declaration here
        fi

        local locals_=''
        (( pureWildcard || ${#argsArgumentTypes_[@]} == 0 )) || locals_+=' argIndex_=0'
        (( needsValue )) && locals_+=' value_'
        (( ${#argsGroups_[@]} )) && locals_+=' mutex_'
        [[ -n "${locals_}" ]] && echo "    local${locals_}"
        echo "    while (( \$# > 0 )); do"
        echo "        case \"\$1\" in"

        # Option and flag cases
        local type shortName longs eqPattern pattern line la_
        local -a longList_
        for canonical in "${canonicals_[@]}"; do
            longs="${longOpts_[${canonical}]:-}"
            pattern="${longs}"
            if [[ -n "${shortOpts_[${canonical}]+x}" ]]; then
                [[ -n "${pattern}" ]] && pattern+=" | ${shortOpts_[${canonical}]}" || pattern="${shortOpts_[${canonical}]}"
            fi
            longList_=()
            [[ -n "${longs}" ]] && IFS='|' read -ra longList_ <<< "${longs// /}"
            eqPattern=''
            for la_ in "${longList_[@]}"; do eqPattern+="${eqPattern:+ | }${la_}=*"; done
            type="${argsOptionTypes_[${canonical}]:-}"
            shortName="${ _argsOptKey "${canonical}"; }"
            if [[ -n "${type}" ]]; then
                local check="" eqCheck="" listCheck=""
                if [[ ${type} == *'|...' ]]; then
                    : # suggested values: any value is allowed
                elif [[ ${type} == *'|'* ]]; then
                    check="${ _genEnumCheck "${type}" '$2'; }; "
                    eqCheck="${ _genEnumCheck "${type}" '${value_}'; }; "
                    listCheck="${ _genEnumCheck "${type}" '$1'; }; "
                else
                    local typeChecker="${genTypeMapRef_[${type}]:-}"
                    if [[ -n "${typeChecker}" && "${typeChecker}" != '*' ]]; then
                        check="${typeChecker} \"\$2\"; "
                        eqCheck="${typeChecker} \"\${value_}\"; "
                        listCheck="${typeChecker} \"\$1\"; "
                    fi
                fi
                local missingCheck="[[ -z \"\$2\" || ( \"\$2\" == -* && \"\$2\" =~ ^(${allOptions})\$ ) ]] && fail \"missing value for ${canonical}\""
                local eqMissing="[[ -n \"\${value_}\" ]] || fail \"missing value for ${canonical}\"; "
                local listEmpty="${eqMissing//'${value_}'/'$1'}"
                if [[ -v argsOptionEmptyOk_[${canonical}] ]]; then
                    missingCheck="${missingCheck/'-z "$2"'/'$# == 1'}"
                    eqMissing='' listEmpty=''
                fi
                if [[ -n "${argsOptionVariadic_[${canonical}]+x}" ]]; then
                    local listVar; listVar="${ _argsListVarName "${canonical}"; }"
                    echo "            ${pattern}) shift"
                    echo "                while (( \$# > 0 )) && [[ \"\$1\" != -* ]]; do"
                    echo "                    ${listEmpty}${listCheck}${listVar}+=(\"\$1\"); shift"
                    echo "                done"
                    echo "                _opts+=(['${shortName}']=\"1\") ;;"
                    [[ -n "${eqPattern}" ]] && \
                        echo "            ${eqPattern}) value_=\"\${1#*=}\"; ${eqMissing}${eqCheck}${listVar}+=(\"\${value_}\"); _opts+=(['${shortName}']=\"1\"); shift ;;"
                elif [[ -n "${argsOptionRepeatable_[${canonical}]+x}" ]]; then
                    local listVar; listVar="${ _argsListVarName "${canonical}"; }"
                    echo "            ${pattern}) ${missingCheck}; ${check}${listVar}+=(\"\$2\"); _opts+=(['${shortName}']=\"1\"); shift 2 ;;"
                    [[ -n "${eqPattern}" ]] && \
                        echo "            ${eqPattern}) value_=\"\${1#*=}\"; ${eqMissing}${eqCheck}${listVar}+=(\"\${value_}\"); _opts+=(['${shortName}']=\"1\"); shift ;;"
                elif [[ "${type}" == 'bool' ]]; then
                    echo "            ${pattern}) ${missingCheck}; ${check}value_=\"\$2\"; booleanAsInteger \"\${value_}\" value_; _opts+=(['${shortName}']=\"\${value_}\"); shift 2 ;;"
                    [[ -n "${eqPattern}" ]] && \
                        echo "            ${eqPattern}) value_=\"\${1#*=}\"; ${eqMissing}${eqCheck}booleanAsInteger \"\${value_}\" value_; _opts+=(['${shortName}']=\"\${value_}\"); shift ;;"
                else
                    echo "            ${pattern}) ${missingCheck}; ${check}_opts+=(['${shortName}']=\"\$2\"); shift 2 ;;"
                    [[ -n "${eqPattern}" ]] && \
                        echo "            ${eqPattern}) value_=\"\${1#*=}\"; ${eqMissing}${eqCheck}_opts+=(['${shortName}']=\"\${value_}\"); shift ;;"
                fi
            else
                echo "            ${pattern}) _opts+=(['${shortName}']=\"1\"); shift ;;"
                [[ -n "${eqPattern}" ]] && \
                    echo "            ${eqPattern}) fail \"${canonical} does not accept a value\" ;;"
            fi
        done

        # End-of-options separator: everything after '--' is positional
        if (( pureWildcard )); then
            echo "            --) shift; _args+=(\"\$@\"); break ;;"
        elif (( ${#argsArgumentTypes_[@]} > 0 )); then
            echo "            --) shift"
            echo "                while (( \$# > 0 )); do"
            for line in "${prefix_[@]}"; do echo "                    ${line}"; done
            echo "                    ${tail}"
            echo "                done ;;"
        else
            echo "            --) shift; (( \$# == 0 )) || unknownArg \"\$1\" ;;"
        fi

        # An unknown option: any other word that starts with '-', but for '-' alone and negative integers, or with '--' if
        # the spec lets words with a single '-' through. Not unknownArg, so as to say what it was taken for.
        local unknownPattern='-[!0-9]*'; (( argsDashWords_ )) && unknownPattern='--?*'
        echo "            ${unknownPattern}) fail \"unknown option: \$1\" ;;"

        # Positional arg case
        if (( pureWildcard )); then
            echo "            *) _args+=(\"\$1\"); shift ;;"
        elif (( ${#argsArgumentTypes_[@]} > 0 )); then
            if (( ${#prefix_[@]} == 0 )); then
                echo "            *) ${tail} ;;"
            elif (( ${#prefix_[@]} == 1 )); then
                echo "            *) ${prefix_[0]}; ${tail} ;;"
            else
                echo "            *)"
                for line in "${prefix_[@]}"; do echo "                ${line}"; done
                echo "                ${tail} ;;"
            fi
        else
            echo "            *) unknownArg \"\$1\" ;;"
        fi

        echo "        esac"
        echo "    done"
        if (( argsMinArgs_ >= 1 && ${#posNames_[@]} >= argsMinArgs_ )); then
            # Doc-derived names are known: name the specific missing argument(s) at runtime,
            # sliced by how many were actually supplied (argIndex_)
            local reqNames_='' i
            for (( i = 0; i < argsMinArgs_; i++ )); do reqNames_+="${reqNames_:+ }\"${posNames_[i]}\""; done
            echo "    (( _opts['help'] || argIndex_ >= ${argsMinArgs_} )) || { local -a missingArgs_=(${reqNames_}); missingArgs_=(\"\${missingArgs_[@]:\${argIndex_}}\"); (( \${#missingArgs_[@]} == 1 )) && fail \"missing required argument: \${missingArgs_[0]}\" || fail \"missing required arguments: \${missingArgs_[*]}\"; }"
        elif (( argsMinArgs_ == 1 )); then
            echo "    (( _opts['help'] || argIndex_ >= 1 )) || fail \"missing required argument\""
        elif (( argsMinArgs_ > 1 )); then
            echo "    (( _opts['help'] || argIndex_ >= ${argsMinArgs_} )) || fail \"missing required arguments: expected at least ${argsMinArgs_}\""
        fi

        # Exclusion group checks
        local group_ member_
        local -a groupMembers_
        for group_ in "${argsGroups_[@]}"; do
            IFS='|' read -ra groupMembers_ <<< "${group_}"
            echo "    mutex_=0"
            for member_ in "${groupMembers_[@]}"; do
                echo "    [[ -v _opts['${ _argsOptKey "${member_}"; }'] ]] && (( mutex_++ ))"
            done
            echo "    (( _opts['help'] || mutex_ <= 1 )) || fail \"at most one of ${group_//|/ | } may be specified\""
        done
        echo "    declare -g _failHandler=\"\${prevFailHandler_}\"" # namespace-ok: generated text, not a real declaration here
        echo "}"
    }
}

_parseArgumentSpec() {
    local -n typeMapRef_="${argsTypeMap}"
    local -n specRef_="$1"

    local spec_ type_ optional_ argIndex_=0 starArgIndex_=1024 lastRequiredIndex_=-1

    argsOptionNames_=()
    argsOptionTypes_=()
    argsOptionDefaults_=()
    argsOptionVariadic_=()
    argsOptionRepeatable_=()
    argsArgumentTypes_=()
    argsGroups_=()
    argsMinArgs_=0
    argsOptionEmptyOk_=()
    argsDashWords_=0
    local -a argsGroupSpecs_=()

    for spec_ in "${specRef_[@]}"; do
        if [[ ${spec_} == \[*\] ]]; then

            # mutually exclusive option group; resolved after all declarations are parsed

            argsGroupSpecs_+=("${spec_:1:${#spec_}-2}")

        elif [[ ${spec_} == '*' || ${spec_} == '-*' ]]; then

            # any more arguments: with '-*', also those that start with a single '-'

            starArgIndex_="${#argsArgumentTypes_[@]}"
            argsArgumentTypes_+=("*")
            [[ ${spec_} == '-*' ]] && argsDashWords_=1
            (( argIndex_++ ))

        elif [[ ${spec_} == -* ]]; then

            # option or flag: the first name is canonical and provides the _opts key

            local options="${spec_%%:*}"
            [[ ${options} == *=* ]] && invalidArgs "${spec_}: a default value requires a type (flags cannot have a default)"
            local -a aliases_
            IFS='|' read -ra aliases_ <<< "${options}"
            local option="${aliases_[0]}"
            local a_; for a_ in "${aliases_[@]}"; do
                argsOptionNames_+=([${a_}]="${option}")
            done
            if [[ ${spec_} == *:* ]]; then
                type_="${spec_#*:}"
                if [[ ${type_} == *=* ]]; then
                    argsOptionDefaults_+=([${option}]="${type_#*=}")
                    type_="${type_%%=*}"
                fi
                if [[ ${type_} == *'*' ]]; then
                    [[ -n "${argsOptionDefaults_[${option}]+x}" ]] && \
                        invalidArgs "${spec_}: a variadic option cannot have a default value"
                    argsOptionVariadic_+=([${option}]=1)
                    type_="${type_%\*}"
                elif [[ ${type_} == ?*'+' ]]; then
                    [[ -n "${argsOptionDefaults_[${option}]+x}" ]] && \
                        invalidArgs "${spec_}: a repeatable option cannot have a default value"
                    argsOptionRepeatable_+=([${option}]=1)
                    type_="${type_%+}"
                fi
                if [[ ${type_} == ?*'?' ]]; then
                    type_="${type_%\?}"
                    argsOptionEmptyOk_+=([${option}]=1)
                fi
                _isKnownType
                [[ -v argsOptionEmptyOk_[${option}] ]] && _isCheckedType "${type_}" && \
                    invalidArgs "${spec_}: only a type that is not checked, e.g. str, can have an empty value"
                argsOptionTypes_+=([${option}]=${type_})
            fi

        else

            # argument

            type_="${spec_}"
            if (( argIndex_ < starArgIndex_ )); then
                optional_=0
                [[ ${type_} == *'?' ]] && { optional_=1; type_="${type_%\?}"; }
                _isKnownType
                argsArgumentTypes_+=("${type_}")
                (( optional_ )) || lastRequiredIndex_=${argIndex_}
            fi
            (( argIndex_++ ))
        fi
    done
    argsMinArgs_=$(( lastRequiredIndex_ + 1 ))

    # Resolve exclusion groups: members reference declared options by any alias, or are
    # simple flag names which the group itself declares

    local group_ member_ canonical_ resolved_
    local -a members_
    for group_ in "${argsGroupSpecs_[@]}"; do
        resolved_=''
        IFS='|' read -ra members_ <<< "${group_}"
        (( ${#members_[@]} >= 2 )) || invalidArgs "[${group_}] must name at least two options"
        for member_ in "${members_[@]}"; do
            canonical_="${argsOptionNames_[${member_}]:-}"
            if [[ -z "${canonical_}" ]]; then
                [[ ${member_} =~ ^--?[a-zA-Z][a-zA-Z0-9-]*$ ]] || invalidArgs "[${group_}]: '${member_}' is not a declared option or a simple flag name"
                argsOptionNames_+=([${member_}]="${member_}")
                canonical_="${member_}"
            fi
            [[ -n "${argsOptionDefaults_[${canonical_}]+x}" ]] && invalidArgs "[${group_}]: ${canonical_} has a default value and cannot be in an exclusion group"
            resolved_+="${resolved_:+|}${canonical_}"
        done
        argsGroups_+=("${resolved_}")
    done
}

# Derive the _opts key for an option name: strip leading dashes only, so dashed
# long names remain distinct (e.g. --no-compact → 'no-compact', not 'compact')
_argsOptKey() {
    local name="${1#-}"
    printf '%s' "${name#-}"
}

# Outputs the number of words in the first sentence of text: all of them if it has only one

_firstSentenceWords() {
    local -a words
    read -ra words <<< "$1"
    local -i i
    for (( i = 0; i < ${#words[@]}; i++ )); do
        [[ ${words[i]} =~ [.?!][\)\"\']*$ && ! ${words[i]} =~ ^\(?(e\.g|i\.e|vs)\.$ ]] && { (( i++ )); break; }
    done
    echo ${i}
}

# Escape a string for safe embedding inside a generated double-quoted echo/show argument
_escapeUsage() {
    local s="$1"
    s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//\$/\\\$}"; s="${s//\`/\\\`}"
    printf '%s' "${s}"
}

# Escape a string for safe embedding inside a generated zsh _arguments spec's single-quoted
# '...[description]...' entry: backslash and ']' are escaped for zsh's own spec parser (a
# literal ']' would otherwise end the description early), and a literal single quote is
# escaped as '\'' so it doesn't end the generated script's own quoting of the whole entry.
_escapeZshDesc() {
    local s="$1"
    s="${s//\\/\\\\}"; s="${s//\]/\\]}"; s="${s//\'/\'\\\'\'}"
    printf '%s' "${s}"
}

# The generated variable name for a variadic option's collected values, e.g. --record →
# _optListRecord, --exclude-pattern → _optListExcludePattern (camelCase, per rayvn convention)
_argsListVarName() {
    local shortName; shortName="${ _argsOptKey "$1"; }"
    local -a words; IFS='-' read -ra words <<< "${shortName}"
    local name='_optList' word
    for word in "${words[@]}"; do name+="${word^}"; done
    printf '%s' "${name}"
}

# Whether values of a type are checked: not those of 'str', suggested values, or custom types mapped to '*'
_isCheckedType() {
    [[ $1 == *'|...' ]] && return 1
    [[ $1 == *'|'* || ${typeMapRef_[$1]} != '*' ]]
}

_isKnownType() {
    [[ ${type_} == *'|'* ]] && return 0    # inline enum type, e.g. audit|update
    local typeChecker="${typeMapRef_[${type_}]}"
    [[ -n ${typeChecker} ]] || invalidArgs "${spec_} has unknown type: ${type_}"
}



