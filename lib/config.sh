#!/usr/bin/env bash

# Read config files that assign static values, without running anything in them; and settings.
# Use via: require 'rayvn/config'

# ◇ Source only safe, static variable declarations from a config file or string into the current env.
#   Nothing in it is run. What extractSafeStaticVars leaves out is reported on stderr and not set, and nor is a value that
#   is not a number for a variable that is already an integer. Variables declared with declare are global.
#
# · ARGS
#
#   input (string)         Path to a config file or a raw bash string to parse.
#   prefixFilter (string)  Optional variable name prefix to restrict which vars are sourced.

sourceConfigFile() {
    local statements_
    statements_="${ _cfgSafeStatements "$1" "${2:-}" 1; }" || fail
    eval "${statements_}"
    return 0 # a value that was ignored has been reported
}

# ◇ Parse a bash config file or string, extracting only safe static variable declarations.
#   Outputs only statements that assign static values: NAME=WORD, NAME=(WORD...) or declare -FLAGS NAME[=...], whose
#   values are quoted strings that expand nothing, or plain characters that are not special to bash. Every other
#   statement (a function, a command, a value with $ or `, anything after a value but a comment, ...) is left out, and
#   reported on stderr with its line number. Comments are left out too. So are variables that can change what
#   programs do: a name with only capitals, as those of the environment have, or that starts with _, GIT_, LD_, DYLD_
#   or rayvnTest_, or ends with _ or _proxy; and, after declare, a value in parentheses that is not an array's.
#
# · ARGS
#
#   input (string)         String or file path containing bash variable declarations to parse.
#   prefixFilter (string)  Only include variables matching this prefix (optional).

extractSafeStaticVars() {
    _cfgSafeStatements "$1" "${2:-}"
}

# ◇ Declares a setting: a value a program keeps in its config file (~/.config/PROJECT/PROJECT.conf), which people
#   can change with its config command (see configCommand) or by editing the file. A setting's value is, in order:
#   its environment variable's, if one is given and is not empty; the config file's, if not empty; or its default.
#   An empty value is the same as none, so a setting whose default can be turned off needs a word for that, e.g. none.
#   Settings must never be secrets: the file is plain text.
#
# · USAGE
#
#   defineSetting [-p PROJECT] NAME TYPE DESCRIPTION [--default VALUE] [--env VAR] [--ask QUESTION] [--bare]
#                 [--section TEXT]
#
#   -p PROJECT (string)    The project whose config file holds it (default: ${currentProjectName}).
#   NAME (string)          The name: letters and digits, starting with a lowercase letter; or GROUP.KEY, for one of a
#                          group of settings kept together (KEY: letters, digits and _./@:-), or GROUP.* for any key
#                          in the group.
#   TYPE (string)          text, number (an integer), bool (true or false), path (a file or directory; a leading ~
#                          is your home directory) or list (of words).
#   DESCRIPTION (string)   What it is for: shown by the config command, and written above it in the config file.
#   --default VALUE        Its value when none is set (for a list, words separated by spaces).
#   --env VAR              An environment variable that overrides it (for a list, words separated by spaces).
#   --ask QUESTION         askSetting asks this when it has no value, and saves the answer.
#   --bare                 For GROUP.*: its settings are named by their KEY alone, which must then contain ':', e.g.
#                          bitwarden:server for sources.bitwarden:server. GROUP.KEY still names them too. A project
#                          can have one such group. The config command lists them by section, the part of KEY before
#                          the ':', e.g. bitwarden.
#   --section TEXT         For a setting of a bare group: the heading of its section in the config command's list.

defineSetting() {
    local project="${currentProjectName}"
    [[ $1 == -p ]] && { project="$2"; shift 2; }
    (( $# >= 3 )) || fail "usage: defineSetting [-p PROJECT] NAME TYPE DESCRIPTION [OPTIONS]"
    local name="$1" type="$2" description="$3"; shift 3
    _cfgFullName "${project}" name
    [[ ${name} =~ ${_cfgSettingName} ]] || fail "not a setting name: '${name}'"
    [[ " text number bool path list " == *" ${type} "* ]] || fail "setting ${name}: not a type: '${type}'"
    [[ ${description} != *$'\n'* ]] || fail "setting ${name}: the description must be one line"
    [[ ${name} == *.* && ${type} == list ]] && fail "setting ${name}: a setting in a group cannot be a list"
    local key="${project}/${name}"
    [[ -v _settingType[${key}] ]] || _settingOrder+=("${key}")
    _settingType[${key}]="${type}"
    _settingDescription[${key}]="${description}"
    unset "_settingDefault[${key}]" "_settingEnv[${key}]" "_settingAsk[${key}]"
    while (( $# )); do
        case "$1" in
            --default) _settingDefault[${key}]="$2"; shift ;;
            --env) [[ $2 =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || fail "setting ${name}: not a variable name: '$2'"
                   _settingEnv[${key}]="$2"; shift ;;
            --ask) _settingAsk[${key}]="$2"; shift ;;
            --section) [[ ${_settingBareGroup[${project}]:-} == "${name%%.*}" && ${name} == *:* ]] ||
                           fail "setting ${name}: only a setting of a bare group can name its --section"
                       local section="${name#*.}"
                       _settingSection[${project}/${section%%:*}]="$2"; shift ;;
            --bare) [[ ${name} == *.\* ]] || fail "setting ${name}: only a group (GROUP.*) can be --bare"
                    _settingBareGroup[${project}]="${name%.\*}" ;;
            *) fail "setting ${name}: unknown option: $1" ;;
        esac
        shift
    done
    if [[ -v _settingDefault[${key}] && -n ${_settingDefault[${key}]} ]]; then
        _cfgValidSettingValue "${type}" "${_settingDefault[${key}]}" || fail "setting ${name}: not a valid default"
    fi
}

# ◇ Gets a setting's value (see defineSetting): its environment variable's, its config file's or its default, or
#   nothing. A path's leading ~ is replaced by your home directory. A list's words are set as an array, or output one
#   per line.
#
# · USAGE
#
#   configValue [-p PROJECT] NAME [resultVar]
#
#   -p PROJECT (string)     The project of the setting (default: ${currentProjectName}).
#   NAME (string)           The setting's name.
#   resultVar (stringRef)   The variable to set (an array, for a list); if not given, the value is output.

configValue() {
    local project_="${currentProjectName}"
    [[ $1 == -p ]] && { project_="$2"; shift 2; }
    local name_="$1" resultVar_="${2:-}" key_ type_ value_ from_
    _cfgFullName "${project_}" name_
    _cfgSettingKey "${project_}" "${name_}" key_
    type_="${_settingType[${key_}]}"
    _cfgResolveSetting "${project_}" "${name_}" "${key_}" value_ from_
    if [[ ${type_} == list ]]; then
        local -a words_=()
        [[ -n ${value_} ]] && read -r -d '' -a words_ <<< "${value_//$'\x1f'/ }"
        if [[ ${from_} == file ]]; then # the words are kept apart, and may have spaces
            words_=()
            local IFS=$'\x1f'
            read -r -d '' -a words_ < <(printf '%s' "${value_}")
            unset IFS
        fi
        if [[ -n ${resultVar_} ]]; then
            local -n resultRef_="${resultVar_}"
            resultRef_=("${words_[@]}")
        elif (( ${#words_[@]} )); then
            printf '%s\n' "${words_[@]}"
        fi
        return 0
    fi
    [[ ${type_} == path && ( ${value_} == '~' || ${value_} == '~/'* ) ]] && value_="${HOME}${value_:1}"
    [[ ${type_} == number && ${value_} =~ ^(-?)0+([0-9]+)$ ]] && value_="${BASH_REMATCH[1]}${BASH_REMATCH[2]}" # not octal
    if [[ -n ${resultVar_} ]]; then
        local -n resultRef_="${resultVar_}"
        resultRef_="${value_}"
    else
        echo "${value_}"
    fi
}

# ◇ Outputs where a setting's value comes from (see defineSetting): env (its environment variable), file (its config
#   file), default, or none.
#
# · USAGE
#
#   configValueSource [-p PROJECT] NAME
#
#   -p PROJECT (string)  The project of the setting (default: ${currentProjectName}).
#   NAME (string)        The setting's name.

configValueSource() {
    local project="${currentProjectName}"
    [[ $1 == -p ]] && { project="$2"; shift 2; }
    local name="$1" key value from
    _cfgFullName "${project}" name
    _cfgSettingKey "${project}" "${name}" key
    _cfgResolveSetting "${project}" "${name}" "${key}" value from
    echo "${from}"
}

# ◇ Sets an array to the keys of a group of settings (see defineSetting) that have a value in the config file, sorted.
#
# · USAGE
#
#   configGroupKeys [-p PROJECT] GROUP arrayVar
#
#   -p PROJECT (string)  The project of the settings (default: ${currentProjectName}).
#   GROUP (string)       The group, e.g. sources for the settings sources.KEY.
#   arrayVar (arrayRef)  The array to set, e.g. to bitwarden.server for sources.bitwarden.server.

configGroupKeys() {
    local project_="${currentProjectName}"
    [[ $1 == -p ]] && { project_="$2"; shift 2; }
    local prefix_="${project_}/$1." key_
    local -n keysRef_=$2
    _cfgLoadConfig "${project_}"
    keysRef_=()
    for key_ in "${!_configValues[@]}"; do
        [[ ${key_} == "${prefix_}"* ]] && keysRef_+=("${key_#"${prefix_}"}")
    done
    (( ${#keysRef_[@]} )) && mapfile -t keysRef_ < <(printf '%s\n' "${keysRef_[@]}" | sort)
    return 0
}

# ◇ Saves a setting's value in its config file (see defineSetting), keeping the rest of the file, comments included,
#   as it is. Fails if the value is not of the setting's type. A setting saved for the first time has its description
#   written above it, as a comment. An empty value (or no words, for a list) removes the setting, as unsetConfigValue
#   does, so that its default applies.
#
# · USAGE
#
#   setConfigValue [-p PROJECT] NAME VALUE...
#
#   -p PROJECT (string)  The project of the setting (default: ${currentProjectName}).
#   NAME (string)        The setting's name.
#   VALUE (string)       The value: one, or any number for a list.

setConfigValue() {
    local project="${currentProjectName}"
    [[ $1 == -p ]] && { project="$2"; shift 2; }
    local name="$1" key value; shift
    _cfgFullName "${project}" name
    _cfgSettingKey "${project}" "${name}" key
    [[ -z "$*" ]] && { unsetConfigValue -p "${project}" "${name}"; return; }
    _cfgBadBareKey "${project}" "${name}" && fail "not a setting name: '${name#*.}' (the keys of ${name%%.*} have a ':')"
    local type="${_settingType[${key}]}"
    if [[ ${type} == list ]]; then
        local word
        for word in "$@"; do
            [[ ${word} != *$'\x1f'* && ${word} != *$'\n'* ]] || fail "setting ${name}: a word cannot hold a line break"
        done
        value="${ local IFS=$'\x1f'; echo "$*"; }"
    else
        (( $# == 1 )) || fail "setting ${name} takes one value"
        value="$1"
        [[ ${type} == bool ]] && _cfgBool "${value}" value
        _cfgValidSettingValue "${type}" "${value}" ||
            fail "setting ${name}: not a valid ${type}: '${value}'${ [[ ${type} == number ]] && _leadingZeroNote "${value}"; }"
    fi
    _cfgLoadConfig "${project}"
    _configValues[${project}/${name}]="${value}"
    _cfgWriteSetting "${project}" "${name}"
}

# ◇ Removes a setting's value from its config file (see defineSetting), so that its default applies.
#
# · USAGE
#
#   unsetConfigValue [-p PROJECT] NAME
#
#   -p PROJECT (string)  The project of the setting (default: ${currentProjectName}).
#   NAME (string)        The setting's name.

unsetConfigValue() {
    local project="${currentProjectName}"
    [[ $1 == -p ]] && { project="$2"; shift 2; }
    local name="$1" key
    _cfgFullName "${project}" name
    _cfgSettingKey "${project}" "${name}" key
    _cfgLoadConfig "${project}"
    [[ -v _configValues[${project}/${name}] ]] || return 0
    unset "_configValues[${project}/${name}]"
    _cfgWriteSetting "${project}" "${name}"
}

# ◇ Gets a setting's value (see configValue); if it has none, asks its question (see defineSetting --ask) and saves the
#   answer in its config file, so that it is asked only once. Fails if there is no answer, or it is cancelled.
#
# · USAGE
#
#   askSetting [-p PROJECT] NAME [resultVar]
#
#   -p PROJECT (string)     The project of the setting (default: ${currentProjectName}).
#   NAME (string)           The setting's name.
#   resultVar (stringRef)   The variable to set (an array, for a list); if not given, the value is output.

askSetting() {
    _askSetting "$@"
    configValue "$@"
}

# ◇ Adds the environment variables of a project's settings (see defineSetting --env), each with its setting's
#   description, to an array for showCommonOptions --env-vars, in the order the settings were defined.
#
# · USAGE
#
#   configEnvVars [-p PROJECT] arrayVar [NAME...]
#
#   -p PROJECT (string)   The project (default: ${currentProjectName}).
#   arrayVar (arrayRef)   An indexed array, to which each variable's name and description are appended in turn; or an
#                         associative array (name → description).
#   NAME (string)         Only these settings' variables, in this order (default: every setting's).

configEnvVars() {
    local project_="${currentProjectName}"
    [[ $1 == -p ]] && { project_="$2"; shift 2; }
    local -n varsRef_=$1
    shift
    local -a keys_=()
    local key_ description_
    if (( $# )); then
        for key_ in "$@"; do _cfgFullName "${project_}" key_; keys_+=("${project_}/${key_}"); done
    else
        keys_=("${_settingOrder[@]}")
    fi
    for key_ in "${keys_[@]}"; do
        [[ ${key_} == "${project_}/"* && -v _settingEnv[${key_}] ]] || continue
        description_="${_settingDescription[${key_}]} Overrides '${project_} config ${ _cfgShortName "${project_}" "${key_#*/}"; }'."
        if [[ ${varsRef_@a} == *A* ]]; then
            varsRef_[${_settingEnv[${key_}]}]="${description_}"
        else
            varsRef_+=("${_settingEnv[${key_}]}" "${description_}")
        fi
    done
}

# ◇ A program's config command: shows, changes or removes the values of its settings (see defineSetting).
#
# · USAGE
#
#   configCommand [-p PROJECT] [NAME [VALUE...]] [--unset NAME] [--path] [--edit]
#
#   -p PROJECT (string)  The project (default: ${currentProjectName}).
#   (none)               Show every setting: its value, and where it comes from.
#   NAME                 Output the setting's value (for a list, one word per line).
#   NAME VALUE...        Save the setting's value.
#   --unset NAME         Remove the setting's value, so that its default applies.
#   --path               Output the config file's path.
#   --edit               Open the config file in your editor (${VISUAL}, else ${EDITOR}, else vi), first adding a
#                        comment describing each setting that has none.

configCommand() {
    local project="${currentProjectName}"
    [[ $1 == -p ]] && { project="$2"; shift 2; }
    case "${1:-}" in
        '') _cfgShowSettings "${project}" ;;
        --path) _cfgConfigFile "${project}" ;;
        --edit)
            local file; file="${ _cfgConfigFile "${project}"; }"
            [[ -f ${file} ]] || { withUmask 0077 touch "${file}" || fail "could not create" path "${file}"; }
            _cfgDescribeSettings "${project}"
            ${VISUAL:-${EDITOR:-vi}} "${file}"
            ;;
        --unset)
            [[ -n ${2:-} ]] || fail "--unset needs a setting name"
            unsetConfigValue -p "${project}" "$2"
            show "Removed" bold "$2" "from" path "${ _cfgConfigFile "${project}"; }"
            ;;
        -*) fail "unknown option: $1" ;;
        *)
            if (( $# == 1 )); then
                configValue -p "${project}" "$1"
            else
                setConfigValue -p "${project}" "$@"
                local name="$1"; shift
                if [[ -n "$*" ]]; then
                    show "Set" bold "${name}" "to" bold "$*" "in" path "${ _cfgConfigFile "${project}"; }"
                else
                    show "Removed" bold "${name}" "from" path "${ _cfgConfigFile "${project}"; }"
                fi
            fi
            ;;
    esac
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/config' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_config() {

    # The pieces of a word (a value, an array element or key) that the reader accepts: quoted strings that expand
    # nothing, and plain characters that are not special to bash. A word is one or more of them, with nothing between.

    local q="'"
    declare -gr _cfgSingleQuoted="^${q}[^${q}]*${q}"
    declare -gr _cfgAnsiQuoted="^[\$]${q}([^${q}\\\\]|\\\\.)*${q}"
    declare -gr _cfgDoubleQuoted="^\"([^\"\\\\\$\`]|\\\\.)*\""
    declare -gr _cfgDoubleQuotedLoose="^\"([^\"\\\\]|\\\\.)*\"" # a complete double quoted string, safe or not
    declare -gr _cfgPlain="^([A-Za-z0-9_./:@%+,=~-]|\\\\[^[:cntrl:]])+"
    declare -gr _cfgName='^[A-Za-z_][A-Za-z0-9_]*'

    # Only what separates words for bash: [:space:] and [:blank:] have others, e.g. a carriage return, after which bash
    # does not start a comment

    declare -gr _cfgBlank=$'[ \t]' _cfgSpace=$'[ \t\n]'
    declare -gr _cfgElementEnd=$'^[ \t\n)]'
    declare -gr _cfgWordEnd=$'^[] \t\n)]'
    declare -gr _cfgEndOfLine="^${_cfgBlank}*(#[^"$'\n'"]*)?$"
    declare -gr _cfgDeclare="^${_cfgBlank}*declare(${_cfgBlank}+-[a-zA-Z]+)*${_cfgBlank}+"

    # Variables that would change how the program or the commands it runs behave: those of the environment, all of which
    # have only capitals but for a few, and rayvn's test flags, private variables and functions' locals (whose names end in _)
    declare -gr _cfgSettingName='^[a-z][a-zA-Z0-9]*(\.([A-Za-z0-9_./@:-]+|\*))?$'

    # Settings (see defineSetting), each by PROJECT/NAME, and the values loaded from config files
    declare -ga _settingOrder=()
    declare -gA _settingType=() _settingDescription=() _settingDefault=() _settingEnv=() _settingAsk=()
    declare -gA _settingBareGroup=() # PROJECT → its group whose settings are named by KEY alone (see defineSetting --bare)
    declare -gA _settingSection=()   # PROJECT/SECTION → its heading (see defineSetting --section)
    declare -gA _configValues=() _configLoaded=()

    declare -gr _cfgReservedNames='^([A-Z][A-Z0-9_]*|BASH.*|LD_.*|DYLD_.*|GIT_.*|histchars|auto_resume|[a-z]+_proxy|rayvnTest_.*|_.*|.*_)$'
}

# Outputs the statements of a config file or string that only assign static values, each as written (without a trailing
# comment), or only those of the variables whose names start with a prefix. Every other statement is left out, and
# reported on stderr with its line number (see _cfgReadStatements).
#
# If evaluate is 1, outputs them for sourceConfigFile to evaluate instead: what is declared is made global, and a value
# that is not a number is not given to a variable that is already an integer (see _cfgAssignable).
# Args: input [prefix] [evaluate]

_cfgSafeStatements() {
    local input="$1" prefix="${2:-}" evaluate="${3:-0}"
    [[ -n ${input} ]] || fail "missing required input"
    local -a texts=() names=() flags=()
    _cfgReadStatements "${input}" texts names flags
    local name text value kind guard result reason
    local -i i length
    for (( i = 0; i < ${#texts[@]}; i++ )); do
        name="${names[i]}" text="${texts[i]}"
        [[ ${name} == "${prefix}"* ]] || continue
        if (( evaluate )); then
            guard=''
            if [[ ${text} == *=* ]]; then
                value="${text#*=}" kind=text
                if [[ ${value} == '('* ]]; then
                    _cfgArray "${value}" "${flags[i]}i" length result reason
                    [[ ${result} == ok ]] && kind=number # all its elements are
                else
                    eval "value=${value}" # a word that expands nothing: this only unquotes it
                    _cfgCheckInteger i "${value}" && kind=number
                fi
                guard="_cfgAssignable ${name} ${kind} && "
            fi
            if [[ ${text} =~ ${_cfgDeclare} ]]; then
                text="declare -g${flags[i]} ${text:${#BASH_REMATCH[0]}}"
                [[ -n ${guard} && ${kind} == text ]] && guard+="declare -g +i ${name} && " # for an integer that a caller's local hides
            fi
            text="${guard}${text}"
        fi
        printf '%s\n' "${text}"
    done
}

# Succeeds if a config file's value can be given to a variable. Fails, with a message, if the variable is a reference to
# another, or if it is an integer, by an earlier statement or in the program, and the value is not a number: bash
# evaluates an integer's value as arithmetic, which can run commands. Args: name number|text

_cfgAssignable() {
    local declaration_
    declaration_="${ declare -p "$1" 2> /dev/null; }"
    if [[ ${declaration_} =~ ^declare\ -[a-zA-Z]*n ]]; then
        echo "config value of $1 ignored: it is a reference to another variable" >&2
        return 1
    elif [[ $2 == text && ${declaration_} =~ ^declare\ -[a-zA-Z]*i ]]; then
        echo "config value of $1 ignored: the value of an integer (declare -i) must be a number" >&2
        return 1
    fi
}

# Reads the statements of a config file or string, setting textsRef to those that only assign static values, each as
# written (without a trailing comment), and reporting every other one on stderr with its line number (see
# extractSafeStaticVars). Also sets, for each statement in textsRef, its variable's name in namesRef, its declare flags
# in flagsRef, and the indexes of its first and last lines in firstRef and lastRef; and linesRef to the input's lines.
# Args: input textsRef [namesRef flagsRef firstRef lastRef linesRef]

_cfgReadStatements() {
    local input="$1"
    local -a noNames_=() noFlags_=() noFirst_=() noLast_=() noLines_=() # for the refs not given
    local -n textsRef_=$2 namesRef_=${3:-noNames_} flagsRef_=${4:-noFlags_}
    local -n firstRef_=${5:-noFirst_} lastRef_=${6:-noLast_} linesRef_=${7:-noLines_}
    local label text
    if [[ -f ${input} ]]; then
        readFile "${input}" text
        label="${input}"
    else
        text="${input}"
        label='config string'
    fi
    linesRef_=()
    [[ -n ${text} ]] && mapfile -t linesRef_ <<< "${text}"
    textsRef_=() namesRef_=() flagsRef_=() firstRef_=() lastRef_=()

    local -i i=0 count=${#linesRef_[@]} firstLine
    local buffer stmtResult stmtReason stmtName stmtFlags
    local -i stmtLength
    while (( i < count )); do
        firstLine=i
        buffer="${linesRef_[i]}"
        if [[ ${buffer} =~ ^${_cfgBlank}*(#.*)?$ || ${buffer} =~ ^${_cfgBlank}*[{}]${_cfgBlank}*(#.*)?$ ]]; then
            (( i++ ))
            continue
        fi
        while true; do
            _cfgStatement "${buffer}" stmtResult stmtLength stmtReason stmtName stmtFlags
            [[ ${stmtResult} == incomplete ]] || break
            if (( i + 1 >= count || i - firstLine >= 200 )); then
                stmtResult=bad stmtReason='it is not complete'
                break
            fi
            (( i++ ))
            buffer+=$'\n'"${linesRef_[i]}"
        done
        if [[ ${stmtResult} == ok ]]; then
            textsRef_+=("${buffer:0:${stmtLength}}")
            namesRef_+=("${stmtName}")
            flagsRef_+=("${stmtFlags}")
            firstRef_+=("${firstLine}")
            lastRef_+=("${i}")
            (( i++ ))
        else
            echo "${label} line $(( firstLine + 1 )) ignored: ${stmtReason}" >&2
            _cfgSkipStatement linesRef_ ${firstLine} i
        fi
    done
}

# Parses one statement at the start of text, setting resultRef to 'ok', 'incomplete' (it continues on the next line)
# or 'bad', lengthRef to its length without a trailing comment (if ok), reasonRef to why it is bad, and nameRef and
# flagsRef to the variable's name and its declare flags (without '-'), if ok.
# Args: text resultRef lengthRef reasonRef [nameRef flagsRef]

_cfgStatement() {
    local rest="$1"
    local noName_ noFlags_ # for the refs not given
    local -n statementRef_=$2 lengthRef_=$3 statementReasonRef_=$4 nameRef_=${5:-noName_} flagsRef_=${6:-noFlags_}
    local -i used=0 declared=0 n
    local flags='' name match

    statementRef_=bad lengthRef_=0 statementReasonRef_=''

    [[ ${rest} =~ ^${_cfgBlank}* ]]; match="${BASH_REMATCH[0]}"; used+=${#match}; rest="${rest:${#match}}"
    if [[ ${rest} =~ ^declare${_cfgBlank}+ ]]; then
        declared=1
        match="${BASH_REMATCH[0]}"; used+=${#match}; rest="${rest:${#match}}"
        while [[ ${rest} =~ ^-([a-zA-Z]+)${_cfgBlank}+ ]]; do
            flags+="${BASH_REMATCH[1]}"
            match="${BASH_REMATCH[0]}"; used+=${#match}; rest="${rest:${#match}}"
        done
        [[ ${flags} =~ ^[aAgrxilu]*$ ]] || { statementReasonRef_="declare -${flags} is not allowed"; return 0; }
    fi
    if [[ ${rest} =~ ^function${_cfgBlank} || ${rest} =~ ^[A-Za-z_][A-Za-z0-9_]*${_cfgBlank}*\(\) ]]; then
        statementReasonRef_='it is a function'
        return 0
    fi
    [[ ${rest} =~ ${_cfgName} ]] || { statementReasonRef_='it is not a variable assignment'; return 0; }
    name="${BASH_REMATCH[0]}"; used+=${#name}; rest="${rest:${#name}}"
    [[ ${name} =~ ${_cfgReservedNames} ]] && { statementReasonRef_="${name} cannot be set by a config file"; return 0; }

    if [[ ${rest:0:1} == '=' ]]; then
        used+=1; rest="${rest:1}"
        if [[ ${rest:0:1} == '(' ]]; then
            _cfgArray "${rest}" "${flags}" n statementRef_ statementReasonRef_
            [[ ${statementRef_} == ok ]] || return 0
        else
            _cfgWord "${rest}" n statementRef_ statementReasonRef_
            [[ ${statementRef_} == ok ]] || return 0
            (( declared )) && _cfgInParentheses "${rest:0:${n}}" && { statementRef_=bad statementReasonRef_="a value in parentheses cannot follow 'declare', which can take it for an array's"; return 0; }
            _cfgCheckInteger "${flags}" "${rest:0:${n}}" || { statementRef_=bad statementReasonRef_="the value of an integer (declare -i) must be a number"; return 0; }
        fi
        used+=n; rest="${rest:${n}}"
    elif [[ -z ${flags} ]]; then
        statementRef_=bad statementReasonRef_='it is not a variable assignment'
        return 0
    fi

    if [[ ! ${rest} =~ ${_cfgEndOfLine} ]]; then
        statementRef_=bad statementReasonRef_='something other than a comment follows the value'
        return 0
    fi
    statementRef_=ok lengthRef_=used nameRef_="${name}" flagsRef_="${flags}"
}

# Measures the word at the start of text, which ends at a space, ')' or ']', setting lengthRef to its length, resultRef to 'ok' (an empty word is ok),
# 'incomplete' (a quoted string continues on the next line) or 'bad', and reasonRef to why it is bad.
# Args: text lengthRef resultRef reasonRef

_cfgWord() {
    local rest="$1"
    local -n lengthRef_=$2 resultRef_=$3 reasonRef_=$4
    local match
    lengthRef_=0 resultRef_=ok
    while [[ -n ${rest} ]]; do
        if [[ ${rest} =~ ${_cfgSingleQuoted} || ${rest} =~ ${_cfgAnsiQuoted} || ${rest} =~ ${_cfgDoubleQuoted} ||
              ${rest} =~ ${_cfgPlain} ]]; then
            match="${BASH_REMATCH[0]}"
            (( lengthRef_ += ${#match} ))
            rest="${rest:${#match}}"
        elif [[ ${rest:0:1} == "'" || ${rest:0:2} == "\$'" ]]; then
            resultRef_=incomplete # the string has no end yet
            return 0
        elif [[ ${rest:0:1} == '"' ]]; then
            if [[ ${rest} =~ ${_cfgDoubleQuotedLoose} ]]; then
                resultRef_=bad reasonRef_='a value cannot expand anything ($ or `)'
            else
                resultRef_=incomplete
            fi
            return 0
        else
            [[ ${rest} =~ ${_cfgWordEnd} ]] && return 0 # the word ends: the caller checks what follows
            resultRef_=bad reasonRef_="a value cannot contain '${rest:0:1}' unless it is quoted"
            return 0
        fi
    done
}

# Measures the array at the start of text, '(' to ')', setting lengthRef, resultRef and reasonRef as _cfgWord does.
# Elements are words, or [KEY]=word: any word as the key of an associative array (declare -A), else a number.
# Args: text flags lengthRef resultRef reasonRef

_cfgArray() {
    local rest="${1:1}" flags="$2"
    local -n lengthRef_=$3 arrayRef_=$4 arrayReasonRef_=$5
    local match
    local -i wordLength
    lengthRef_=1 arrayRef_=ok
    while true; do
        if [[ ${rest} =~ ^(${_cfgSpace}+|#[^$'\n']*)+ ]]; then
            match="${BASH_REMATCH[0]}"; (( lengthRef_ += ${#match} )); rest="${rest:${#match}}"
        fi
        if [[ -z ${rest} ]]; then
            arrayRef_=incomplete
            return 0
        elif [[ ${rest:0:1} == ')' ]]; then
            (( lengthRef_++ ))
            return 0
        elif [[ ${rest:0:1} == '[' ]]; then
            (( lengthRef_++ )); rest="${rest:1}"
            if [[ ${flags} == *A* ]]; then
                _cfgWord "${rest}" wordLength arrayRef_ arrayReasonRef_
                [[ ${arrayRef_} == ok ]] || return 0
                (( wordLength )) || { arrayRef_=bad arrayReasonRef_='an array key cannot be empty'; return 0; }
            elif [[ ${rest} =~ ^[0-9]+ ]]; then
                wordLength=${#BASH_REMATCH[0]}
            else
                arrayRef_=bad arrayReasonRef_='the key of an array that is not associative (declare -A) must be a number'
                return 0
            fi
            (( lengthRef_ += wordLength )); rest="${rest:${wordLength}}"
            [[ ${rest:0:2} == ']=' ]] || { arrayRef_=bad arrayReasonRef_="an array key must be followed by ']='"; return 0; }
            (( lengthRef_ += 2 )); rest="${rest:2}"
        fi
        _cfgWord "${rest}" wordLength arrayRef_ arrayReasonRef_
        [[ ${arrayRef_} == ok ]] || return 0
        if (( wordLength == 0 )) && [[ -n ${rest} && ! ${rest} =~ ${_cfgElementEnd} ]]; then
            arrayRef_=bad arrayReasonRef_="an array element cannot contain '${rest:0:1}' unless it is quoted"
            return 0
        fi
        _cfgCheckInteger "${flags}" "${rest:0:${wordLength}}" || { arrayRef_=bad arrayReasonRef_="the elements of an integer array (declare -i) must be numbers"; return 0; }
        (( lengthRef_ += wordLength )); rest="${rest:${wordLength}}"
    done
}

# Succeeds unless flags declare an integer and word is not a number (bash evaluates an integer's value as arithmetic,
# which can run commands). Args: flags word

_cfgCheckInteger() {
    [[ $1 != *i* || -z $2 ]] && return 0
    local word="$2"
    [[ ${word} == \'*\' || ${word} == \"*\" ]] && word="${word:1:-1}"
    [[ ${word} =~ ^-?[0-9]+$ ]]
}

# Succeeds if a word is '(...)' once unquoted. Given to declare or local for a variable that is an array, bash reads such a
# value again, as that of an array, and expands what is in it, however it was quoted. Args: word (that expands nothing)

_cfgInParentheses() {
    local value; eval "value=$1"
    [[ ${value} == '('*')' ]]
}

# Sets nextIndexRef to the index of the line after the statement that starts at index first, which the reader left
# out: found by following quotes, brackets and braces loosely, since it may be anything. Args: linesRef first nextIndexRef

_cfgSkipStatement() {
    local -n fileLinesRef_=$1 nextRef_=$3
    local -i lineIndex=$2 count=${#fileLinesRef_[@]} depth=0 j
    local quote='' line c
    while (( lineIndex < count )); do
        line="${fileLinesRef_[lineIndex]}"
        for (( j = 0; j < ${#line}; j++ )); do
            c="${line:j:1}"
            if [[ -n ${quote} ]]; then
                if [[ ${c} == '\' && ${quote} != "'" ]]; then
                    (( j++ ))
                elif [[ ${c} == "${quote}" ]]; then
                    quote=''
                fi
            else
                case ${c} in
                    \'|\"|\`) quote="${c}" ;;
                    \\) (( j++ )) ;;
                    '('|'{') (( depth++ )) ;;
                    ')'|'}') (( depth-- )) ;;
                    '#') { (( j == 0 )) || [[ ${line:j-1:1} == [[:blank:]] ]]; } && break ;;
                esac
            fi
        done
        (( lineIndex++ ))
        [[ -z ${quote} ]] && (( depth <= 0 )) && break
    done
    nextRef_=lineIndex
}

# The config file of a project (see defineSetting). Args: project

_cfgConfigFile() {
    configDirPath -p "$1" "$1.conf"
}

# Asks for a setting's value and saves it, if it has none. Args: as askSetting; the resultVar is ignored

_askSetting() {
    local project="${currentProjectName}"
    [[ $1 == -p ]] && { project="$2"; shift 2; }
    local name="$1" key value from
    _cfgFullName "${project}" name
    _cfgSettingKey "${project}" "${name}" key
    _cfgResolveSetting "${project}" "${name}" "${key}" value from
    [[ -z ${value} && ${from} != env ]] || return 0

    local question="${_settingAsk[${key}]:-}" type="${_settingType[${key}]}" answer tries=0
    [[ -n ${question} ]] || fail "setting ${name} has no value"
    require 'rayvn/prompt'
    while true; do
        request "${question}" answer false 300 || fail "cancelled"
        [[ -n ${answer} ]] || fail "${name}: an answer is needed"
        [[ ${type} == bool ]] && _cfgBool "${answer}" answer
        [[ ${type} == list ]] && break
        _cfgValidSettingValue "${type}" "${answer}" && break
        (( ++tries < 3 )) || fail "${name}: not a valid ${type}: '${answer}'"
        warn "Not a valid ${type}: '${answer}'"
    done
    if [[ ${type} == list ]]; then
        local -a words=()
        read -r -a words <<< "${answer}"
        setConfigValue -p "${project}" "${name}" "${words[@]}"
    else
        setConfigValue -p "${project}" "${name}" "${answer}"
    fi
    show "Saved in" path "${ _cfgConfigFile "${project}"; }" glue "; change it with" bold "${project} config ${ _cfgShortName "${project}" "${name}"; }" \
        glue ", or edit the file."
}

# Sets keyRef to the key of the definition of a setting: PROJECT/NAME, or PROJECT/GROUP.* for a key of a group
# defined that way. Fails if the setting is not defined. Args: project name keyRef

_cfgSettingKey() {
    local -n keyRef_=$3
    if [[ -v _settingType[$1/$2] ]]; then
        keyRef_="$1/$2"
    elif [[ $2 == *.* && -v _settingType[$1/${2%%.*}.*] ]]; then
        [[ ${2#*.} =~ ^[A-Za-z0-9_./@:-]+$ ]] || fail "not a setting name: '$2'"
        keyRef_="$1/${2%%.*}.*"
    else
        fail "$1 has no setting '$2'"
    fi
}

# Sets the named var, holding a setting's name, to its full name: GROUP.KEY for a KEY of the project's bare group (see
# defineSetting --bare), a name with a ':' and no GROUP. before it. Args: project nameVar

_cfgFullName() {
    local -n nameRef_=$2
    local group="${_settingBareGroup[$1]:-}"
    [[ -n ${group} && ${nameRef_} == *:* && ! ${nameRef_} =~ ^[a-z][a-zA-Z0-9]*\. ]] &&
        nameRef_="${group}.${nameRef_}"
    return 0
}

# Succeeds if a name is GROUP.KEY for the project's bare group (see defineSetting --bare) but KEY has no ':': such a
# value, e.g. from a hand edit, can be read and removed, but not saved. Args: project name

_cfgBadBareKey() {
    [[ -n ${_settingBareGroup[$1]:-} && $2 == "${_settingBareGroup[$1]}."* && ${2#*.} != *:* ]]
}

# Outputs a setting's name as it is shown: KEY alone for a setting of the project's bare group. Args: project name

_cfgShortName() {
    local group="${_settingBareGroup[$1]:-}"
    if [[ -n ${group} && $2 == "${group}."*:* ]]; then
        echo "${2#"${group}".}"
    else
        echo "$2"
    fi
}

# Sets valueRef to a setting's value, and fromRef to where it came from: env, file, default or none (an empty value).
# An empty value in the environment or the file is the same as none.
# Args: project name key valueRef fromRef

_cfgResolveSetting() {
    local -n valueRef_=$4 fromRef_=$5
    local env="${_settingEnv[$3]:-}"
    if [[ -n ${env} && -n ${!env:-} ]]; then
        valueRef_="${!env}" fromRef_=env
        return 0
    fi
    _cfgLoadConfig "$1"
    if [[ -n ${_configValues[$1/$2]:-} ]]; then
        valueRef_="${_configValues[$1/$2]}" fromRef_=file
    elif [[ -v _settingDefault[$3] ]]; then
        valueRef_="${_settingDefault[$3]}" fromRef_=default
    else
        valueRef_='' fromRef_=none
    fi
}

# Succeeds if value is valid for a setting of the given type. Args: type value

_cfgValidSettingValue() {
    case $1 in
        number) [[ $2 =~ ^-?(0|[1-9][0-9]*)$ ]] ;; # not 010, which arithmetic takes as octal
        bool) [[ $2 == true || $2 == false ]] ;;
        text | path) [[ $2 != *$'\n'* ]] ;;
        *) return 0 ;;
    esac
}

# Sets valueRef to true or false for an answer such as yes, no, on, off, 1 or 0, or leaves it as it is.
# Args: value valueRef

_cfgBool() {
    local -n valueRef_=$2
    case ${1,,} in
        true | yes | y | on | 1) valueRef_=true ;;
        false | no | n | off | 0) valueRef_=false ;;
    esac
}

# Loads a project's config file into _configValues, once: each value as PROJECT/NAME, each key of a group (an
# associative array) as PROJECT/GROUP.KEY, and each list (an array) with its words separated by $'\x1f'. Statements
# the reader leaves out are reported (see extractSafeStaticVars). Args: project

_cfgLoadConfig() {
    [[ -v _configLoaded[$1] ]] && return 0
    _configLoaded[$1]=1
    local file; file="${ _cfgConfigFile "$1"; }"
    [[ -f ${file} ]] || return 0
    local -a texts=() names=() flags=()
    _cfgReadStatements "${file}" texts names flags
    local -i i
    local text localFlags
    for (( i = 0; i < ${#texts[@]}; i++ )); do
        text="${texts[i]}"
        [[ ${text} =~ ${_cfgDeclare} || ${text} =~ ^${_cfgBlank}* ]] && text="${text:${#BASH_REMATCH[0]}}"
        [[ ${text} == *=* ]] || continue # declare -FLAGS NAME: no value
        localFlags="${flags[i]//[^aA]/}"
        # Assigned apart from local, which can take a value in parentheses for an array's (see _cfgInParentheses), and
        # not at all if it cannot be local (a readonly variable of the program)
        _cfgCaptureValue "$1" "${names[i]}" "local ${localFlags:+-${localFlags} }${names[i]} && ${text}"
    done
    return 0
}

# Evaluates a statement, which the reader passed (so it only assigns a static value), as a local variable, then saves its
# value (see _cfgLoadConfig). Each has its own call, so that what one makes of a variable cannot change what bash makes
# of a later value. Its own variables end in '_', which the reader does not allow in names, so that no statement can
# change them. Args: project name statement

_cfgCaptureValue() {
    local project_="$1" name_="$2"
    eval "$3" && _cfgSaveValue "${project_}" "${name_}"
}

# Saves the value of the local variable a statement set (see _cfgCaptureValue). Args: project name

_cfgSaveValue() {
    local declaration_; declaration_="${ declare -p "$2" 2> /dev/null; }" || return 0
    local -n valueRef_=$2
    local key_
    if [[ ${declaration_} =~ ^declare\ -[a-zA-Z]*A ]]; then
        for key_ in "${!valueRef_[@]}"; do
            _configValues[$1/$2.${key_}]="${valueRef_[${key_}]}"
        done
    elif [[ ${declaration_} =~ ^declare\ -[a-zA-Z]*a ]]; then
        _configValues[$1/$2]="${ local IFS=$'\x1f'; echo "${valueRef_[*]}"; }"
    else
        _configValues[$1/$2]="${valueRef_}"
    fi
}

# Outputs a value quoted for a config file: as it is if it has only plain characters, else in single quotes, or as
# printf %q quotes it if it has control characters. Args: value

_cfgQuote() {
    local value="$1"
    if [[ -n ${value} && ${value} =~ ^[A-Za-z0-9_./:@%+,=-]+$ && ${value} != [~=]* ]]; then
        printf '%s' "${value}"
    elif [[ ${value} == *[[:cntrl:]]* ]]; then
        printf '%q' "${value}"
    else
        printf "'%s'" "${value//\'/\'\\\'\'}"
    fi
}

# Outputs the statement that sets a variable of a project's config file to its value(s) in _configValues: a setting,
# a list, or a group's keys (as an associative array), or nothing if it has none. Args: project variable

_cfgSettingStatement() {
    local project="$1" variable="$2" key type word
    local -a parts=() keys=() words=()
    for key in "${!_configValues[@]}"; do
        [[ ${key} == "${project}/${variable}."* ]] && keys+=("${key}")
    done
    if (( ${#keys[@]} )); then
        mapfile -t keys < <(printf '%s\n' "${keys[@]}" | sort)
        for key in "${keys[@]}"; do
            parts+=("[${ _cfgQuote "${key#"${project}/${variable}."}"; }]=${ _cfgQuote "${_configValues[${key}]}"; }")
        done
        printf 'declare -A %s=(%s)' "${variable}" "${parts[*]}"
        return 0
    fi
    [[ -v _configValues[${project}/${variable}] ]] || return 0
    type="${_settingType[${project}/${variable}]:-text}"
    if [[ ${type} == list ]]; then
        local IFS=$'\x1f'
        read -r -d '' -a words < <(printf '%s' "${_configValues[${project}/${variable}]}")
        unset IFS
        for word in "${words[@]}"; do parts+=("${ _cfgQuote "${word}"; }"); done
        printf '%s=(%s)' "${variable}" "${parts[*]}"
    else
        printf '%s=%s' "${variable}" "${ _cfgQuote "${_configValues[${project}/${variable}]}"; }"
    fi
}

# Replaces a config file's lines, all at once. If it is a symlink, e.g. to a file in a dotfiles repo, the file it points
# to is replaced (or created, if it does not exist yet), and may be left empty. Args: file [line...]

_cfgWriteLines() {
    local file="$1" target="$1"
    shift
    if [[ -e ${file} && -L ${file} ]]; then
        target="${ realpath "${file}"; }" || fail "could not resolve the link" path "${file}"
    elif [[ -L ${file} ]]; then # macOS's realpath cannot resolve one to a file that does not exist
        target="${ readlink "${file}"; }" || fail "could not resolve the link" path "${file}"
        [[ ${target} == /* ]] || target="${file%/*}/${target}"
    fi
    local temp="${target}.new"
    { (( ! $# )) || printf '%s\n' "$@"; } > "${temp}" || fail "could not write" path "${temp}"
    mv "${temp}" "${target}" || fail "could not write" path "${target}"
}

# Writes a setting's value(s) to its project's config file: replacing the statement that sets its variable (for a key
# of a group, the group's), removing it if it has no value, or adding it at the end, with a comment describing it.
# Every other line stays as it is. Args: project name

_cfgWriteSetting() {
    local project="$1" name="$2" variable="${2%%.*}"
    local file; file="${ _cfgConfigFile "${project}"; }"
    local -a texts=() names=() flags=() first=() last=() lines=() out=()
    [[ -f ${file} ]] && _cfgReadStatements "${file}" texts names flags first last lines 2> /dev/null
    local statement; statement="${ _cfgSettingStatement "${project}" "${variable}"; }"
    local description; description="${ _cfgDescriptionOf "${project}" "${variable}"; }"
    [[ -z ${description} && ${name} == *.* ]] && description="${variable} settings"
    local comment="# ${description}"

    local -i i s placed=0
    local -A skip=()
    for (( s = 0; s < ${#names[@]}; s++ )); do
        [[ ${names[s]} == "${variable}" ]] || continue
        for (( i = first[s]; i <= last[s]; i++ )); do skip[${i}]=1; done
        if (( ! placed )); then
            skip[${first[s]}]=statement
            placed=1
        fi
    done
    for (( i = 0; i < ${#lines[@]}; i++ )); do
        if [[ ${skip[${i}]:-} == statement ]]; then
            if [[ -n ${statement} ]]; then
                # described if it is not already, e.g. as written by an older version
                [[ -n ${description} ]] && ! { (( ${#out[@]} )) && [[ ${out[-1]} == \#* ]]; } && out+=("${comment}")
                out+=("${statement}")
            elif (( ${#out[@]} )) && [[ ${out[-1]} == "${comment}" ]]; then
                unset 'out[-1]' # the description written with it
            fi
        elif [[ -z ${skip[${i}]:-} ]]; then
            out+=("${lines[i]}")
        fi
    done
    if (( ! placed )) && [[ -n ${statement} ]]; then
        (( ${#out[@]} )) && [[ -n ${out[-1]} ]] && out+=('')
        [[ -n ${description} ]] && out+=("${comment}")
        out+=("${statement}")
    fi

    while (( ${#out[@]} )) && [[ -z ${out[-1]//[[:space:]]/} ]]; do
        unset 'out[-1]' # blank lines left at the end, e.g. before a setting removed
    done
    if (( ! ${#out[@]} )) && [[ ! -L ${file} ]]; then
        rm -f "${file}" || fail "could not remove" path "${file}" # nothing is left in it
        return 0
    fi
    _cfgWriteLines "${file}" "${out[@]}"
}

# Outputs the description of the setting a config file variable holds: the setting of that name, or the group of
# that name (see defineSetting). Outputs nothing if it is neither. Args: project variable

_cfgDescriptionOf() {
    local project="$1" variable="$2"
    echo "${_settingDescription[${project}/${variable}]:-${_settingDescription[${project}/${variable}.*]:-}}"
}

# Adds a comment describing each setting in a project's config file that has none directly above it, e.g. one written
# by an older version, or by hand. Every other line stays as it is. Args: project

_cfgDescribeSettings() {
    local project="$1"
    local file; file="${ _cfgConfigFile "${project}"; }"
    [[ -f ${file} ]] || return 0
    local -a texts=() names=() flags=() first=() last=() lines=() out=()
    _cfgReadStatements "${file}" texts names flags first last lines 2> /dev/null
    local -A descriptionAt=()
    local -i i s added=0
    local description
    for (( s = 0; s < ${#names[@]}; s++ )); do
        description="${ _cfgDescriptionOf "${project}" "${names[s]}"; }"
        [[ -n ${description} ]] && descriptionAt[${first[s]}]="${description}"
    done
    for (( i = 0; i < ${#lines[@]}; i++ )); do
        if [[ -v descriptionAt[${i}] ]] && ! { (( ${#out[@]} )) && [[ ${out[-1]} == \#* ]]; }; then
            out+=("# ${descriptionAt[${i}]}")
            added=1
        fi
        out+=("${lines[i]}")
    done
    (( added )) || return 0
    _cfgWriteLines "${file}" "${out[@]}"
}

# Shows each setting of a project, in the order defined: its value and where it comes from, then its description;
# then any value in its config file that is not a setting. Args: project

_cfgShowSettings() {
    local project="$1" key name stored
    local file; file="${ _cfgConfigFile "${project}"; }"
    local bare="${_settingBareGroup[${project}]:-}"
    _cfgLoadConfig "${project}"
    show bold "${project} config" "(in" path "${file}" glue ")"
    local -A shown=()
    local -a names=() bareNames=()
    for key in "${_settingOrder[@]}"; do
        [[ ${key} == "${project}/"* ]] || continue
        name="${key#*/}"
        if [[ ${name} == *.\* ]]; then
            for stored in "${!_configValues[@]}"; do
                [[ ${stored} == "${project}/${name%\*}"* ]] || continue
                _cfgBadBareKey "${project}" "${stored#*/}" && continue # shown below, as not a setting
                names+=("${stored#*/}")
            done
        else
            names+=("${name}")
        fi
    done
    for name in "${names[@]}"; do
        [[ -v shown[${name}] ]] && continue
        shown[${name}]=1
        if [[ -n ${bare} && ${name} == "${bare}."* ]]; then
            bareNames+=("${name}")
        else
            echo
            _cfgShowSetting "${project}" "${name}" "   "
        fi
    done

    # The bare group's settings, under a heading for each section (the part of their KEY before the ':')

    if (( ${#bareNames[@]} )); then
        echo
        show "   " dim "${_settingDescription[${project}/${bare}.*]}"
        local section previous=''
        mapfile -t bareNames < <(printf '%s\n' "${bareNames[@]}" | sort)
        for name in "${bareNames[@]}"; do
            section="${name#"${bare}".}"
            section="${section%%:*}"
            if [[ ${section} != "${previous}" ]]; then
                echo
                if [[ -v _settingSection[${project}/${section}] ]]; then
                    show "   " bold "${_settingSection[${project}/${section}]}" dim "(${section})"
                else
                    show "   " bold "${section}"
                fi
                previous="${section}"
            fi
            echo
            _cfgShowSetting "${project}" "${name}" "     "
        done
    fi

    for key in "${!_configValues[@]}"; do
        [[ ${key} == "${project}/"* ]] || continue
        name="${key#*/}"
        [[ -v shown[${name}] ]] && continue
        [[ -v _settingType[${key}] || -v _settingType[${project}/${name%%.*}.*] ]] &&
            ! _cfgBadBareKey "${project}" "${name}" && continue
        echo
        show "   " bold "${ _cfgShortName "${project}" "${name}"; }" "= ${_configValues[${key}]//$'\x1f'/ }" warning "(not a setting of ${project})"
    done
    echo
}

# Shows one setting, for _cfgShowSettings: its description, then its value and where that comes from. Args: project
# name indent

_cfgShowSetting() {
    local project="$1" name="$2" indent="$3" key value defaultValue from env
    local file; file="${ _cfgConfigFile "${project}"; }"
    _cfgSettingKey "${project}" "${name}" key
    _cfgResolveSetting "${project}" "${name}" "${key}" value from
    value="${value//$'\x1f'/ }"
    defaultValue="${_settingDefault[${key}]:-}"
    if [[ ${_settingType[${key}]} == path ]]; then
        value="${ tildePath "${value}"; }"
        defaultValue="${ tildePath "${defaultValue}"; }"
    fi
    env="${_settingEnv[${key}]:-}"
    case ${from} in
        env) from="from ${env}" ;;
        file) from="set in ${file##*/}" ;;
        none) from='not set'; value='' ;;
    esac
    [[ ${from} != default && -v _settingDefault[${key}] ]] && from+="; default ${defaultValue}"
    [[ -n ${env} && ${from} != "from ${env}"* ]] && from+="; ${env} overrides"
    show "${indent}" dim "${_settingDescription[${key}]}"
    show "${indent}" bold "${ _cfgShortName "${project}" "${name}"; }" "${value:+= ${value}}" dim "(${from})"
}
