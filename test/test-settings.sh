#!/usr/bin/env bash

# Settings (rayvn/config: defineSetting, configValue, setConfigValue, askSetting, configCommand), kept in a config
# file under a temp HOME, set before rayvn loads so that the real config is never read or changed.

main() {
    init "$@"

    testDefaultApplies
    testSetWritesValueWithDescription
    testEnvOverrides
    testValuesAreChecked
    testListKeepsWords
    testGroupKeys
    testBareGroupKeys
    testHandEditsAreKept
    testUndescribedSettingsAreDescribed
    testEmptyMeansNone
    testUnsetRemovesValueAndDescription
    testLinkedConfigFileStaysALink
    testPathExpandsTilde
    testAskSavesAnswerOnce
    testCallersVariableNames
    testBadLinesAreReported
    testReadonlyNameIsIgnored
    testConfigCommandShowsSettings

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
    [[ ${HOME} == "${testHome}" ]] || fail "HOME must be the test's temp HOME"
    declare -gr configFile="${testHome}/.config/tproj/tproj.conf"

    defineSetting -p tproj backupDir path "Where backups are written." --default '~/backups' --env TPROJ_BACKUP_DIR
    defineSetting -p tproj retries number "How many times to try." --default 3
    defineSetting -p tproj reminders bool "Whether to remind you."
    defineSetting -p tproj sources list "The sources to back up." --default 'alpha beta'
    defineSetting -p tproj server text "The server." --ask "Which server?"
    defineSetting -p tproj 'settings.*' text "Each source's settings."
    defineSetting -p tproj 'sources.*' text "A source's setting, as SOURCE:KEY." --bare

    # askSetting's question: the answer is in 'askAnswer', and each question asked is counted
    declare -g askAnswer='' asked=0
    request() {
        local -n _requestResultRef=$2
        _requestResultRef="${askAnswer}"
        (( asked++ ))
        return 0
    }
}

# Fail unless the config file has, or lacks, the given text (not a pattern). Args: text

_assertConfigHas() {
    [[ ${ cat "${configFile}"; } == *"$1"* ]] || fail "'$1' not found in" path "${configFile}"
}

_assertConfigLacks() {
    [[ ${ cat "${configFile}"; } != *"$1"* ]] || fail "'$1' found in" path "${configFile}"
}

# A line with the name of a readonly variable of the program is ignored, and what follows is read

testReadonlyNameIsIgnored() {
    _reload new
    printf '%s\n' 'backupDir=/a' 'onMacOS=5' 'retries=7' > "${configFile}"
    local tries dir
    ( configValue -p tproj retries tries 2> /dev/null; configValue -p tproj backupDir dir; assertEqual '7 /a' "${tries} ${dir}" ) || fail
    _reload new
}

# Forgets the values loaded from the config file, as a new run would, and removes the file if 'new' is given.
# Args: [new]

_reload() {
    _configValues=()
    _configLoaded=()
    [[ ${1:-} == new ]] && rm -f "${configFile:?}"
    return 0
}

# A setting must reach the caller's variable whatever its name is, even one that the functions could well use themselves.

testCallersVariableNames() {
    local _name
    for _name in name key type value from project resultVar answer question tries words prefix keys; do
        _reload new
        _testCallersVariableName ${_name}
    done
    _reload new
}

_testCallersVariableName() {
    local _case="with a variable named $1"
    local $1=''; local -n _varRef=$1
    configValue -p tproj retries $1; assertEqual 3 "${_varRef}" "configValue ${_case}"
    askAnswer='example.com'
    askSetting -p tproj server $1; assertEqual 'example.com' "${_varRef}" "askSetting ${_case}"
    unset -n _varRef; unset $1
    local -a $1; local -n _arrayRef=$1
    configValue -p tproj sources $1; assertEqual 'alpha beta' "${_arrayRef[*]}" "configValue ${_case}, a list"
}

testDefaultApplies() {
    _reload new
    assertEqual "${HOME}/backups" "${ configValue -p tproj backupDir; }" "a path's default must apply, with ~ expanded"
    assertEqual 3 "${ configValue -p tproj retries; }" "a number's default must apply"
    assertEqual '' "${ configValue -p tproj reminders; }" "a setting without a default must have no value"
}

testSetWritesValueWithDescription() {
    _reload new
    setConfigValue -p tproj backupDir '/data/my backups'
    _assertConfigHas '# Where backups are written.'
    _assertConfigHas "backupDir='/data/my backups'"
    _reload
    assertEqual '/data/my backups' "${ configValue -p tproj backupDir; }" "the value must be read back from the file"
}

testEnvOverrides() {
    _reload new
    setConfigValue -p tproj backupDir /data
    assertEqual /env "${ TPROJ_BACKUP_DIR=/env configValue -p tproj backupDir; }" "the env var must override the file"
    assertEqual /data "${ TPROJ_BACKUP_DIR='' configValue -p tproj backupDir; }" "an empty env var must not override"
}

testValuesAreChecked() {
    _reload new
    ( setConfigValue -p tproj retries many ) 2> /dev/null && fail "a number setting must refuse 'many'"
    setConfigValue -p tproj reminders yes
    assertEqual true "${ configValue -p tproj reminders; }" "yes must be saved as true"
    ( setConfigValue -p tproj noSuchSetting x ) 2> /dev/null && fail "a setting that is not defined must fail"

    # Bash arithmetic would take a number with a leading 0 as octal, or fail

    local output tries
    output="${ ( setConfigValue -p tproj retries 010 ) 2>&1; }" && fail "a number with a leading 0 must be refused"
    assertContains 'without a leading 0' "${output}"
    _reload new
    printf 'retries=010\n' > "${configFile}"
    configValue -p tproj retries tries
    assertEqual 10 "${tries}" "one in the file is read as it looks"
}

testListKeepsWords() {
    _reload new
    local -a words=()
    configValue -p tproj sources words
    assertEqual 'alpha|beta' "${ local IFS='|'; echo "${words[*]}"; }" "a list's default must be split into words"
    setConfigValue -p tproj sources 'two words' "it's" plain
    _assertConfigHas "sources=('two words' 'it'\\''s' plain)"
    _reload
    configValue -p tproj sources words
    assertEqual "two words|it's|plain" "${ local IFS='|'; echo "${words[*]}"; }" "a list's words must be kept apart"
}

testGroupKeys() {
    _reload new
    setConfigValue -p tproj 'settings.valt/bitwarden.server' 'https://vault.bitwarden.eu'
    setConfigValue -p tproj 'settings.notekeeper/notes.dir' '/x y'
    _assertConfigHas "declare -A settings=([notekeeper/notes.dir]='/x y' [valt/bitwarden.server]=https://vault.bitwarden.eu)"
    _reload
    assertEqual 'https://vault.bitwarden.eu' "${ configValue -p tproj 'settings.valt/bitwarden.server'; }"
    assertEqual '/x y' "${ configValue -p tproj 'settings.notekeeper/notes.dir'; }"
}

testBareGroupKeys() {
    _reload new
    setConfigValue -p tproj 'bitwarden:server' 'https://vault.bitwarden.eu'
    setConfigValue -p tproj 'sources.notekeeper/notes:dir' '/n'
    _assertConfigHas "declare -A sources=([bitwarden:server]=https://vault.bitwarden.eu [notekeeper/notes:dir]=/n)"
    _reload
    assertEqual 'https://vault.bitwarden.eu' "${ configValue -p tproj 'bitwarden:server'; }" "KEY alone must name it"
    assertEqual '/n' "${ configValue -p tproj 'sources.notekeeper/notes:dir'; }" "GROUP.KEY must name it too"
    local keys=(); configGroupKeys -p tproj sources keys
    assertEqual 'bitwarden:server notekeeper/notes:dir' "${keys[*]}"
    ( setConfigValue -p tproj 'sources.bitwarden.server' x ) 2> /dev/null && fail "a bare group's key must have a ':'"
    printf '%s\n' "declare -A sources=([old.key]=x [bitwarden:server]=y)" > "${configFile}"
    _reload
    local output; output="${ configCommand -p tproj 2>&1; }"
    assertContains 'bitwarden:server = y (set in tproj.conf)' "${output}"
    assertContains $'    bitwarden\n' "${output}" # its section's heading, with no --section given
    defineSetting -p tproj 'bitwarden:server' text "Which server?" --section "Bitwarden vault"
    output="${ configCommand -p tproj 2>&1; }"
    assertContains $'    Bitwarden vault (bitwarden)\n\n      Which server?\n      bitwarden:server = y' "${output}"
    assertContains 'sources.old.key = x (not a setting of tproj)' "${output}"
    unsetConfigValue -p tproj 'bitwarden:server'
    _assertConfigLacks 'bitwarden'
}

testHandEditsAreKept() {
    _reload new
    ensureDir "${configFile%/*}"
    cat > "${configFile}" << 'EOF'
# My settings, edited by hand

retries=5   # more, for the slow network
somethingElse='kept'
EOF
    setConfigValue -p tproj retries 7
    setConfigValue -p tproj reminders false
    local expected
    expected="# My settings, edited by hand

# How many times to try.
retries=7
somethingElse='kept'

# Whether to remind you.
reminders=false"
    assertEqual "${expected}" "${ cat "${configFile}"; }" "the file's other lines must be kept, and the value replaced in place, described"
}

# A setting without a description above it, e.g. written by an older version, gets one when it is set again, and every
# such setting gets one when the file is edited; a comment already above one is kept

testUndescribedSettingsAreDescribed() {
    _reload new
    mkdir -p "${configFile%/*}" || fail
    printf '%s\n' 'retries=4' '' '# mine' 'backupDir=~/b' 'declare -A settings=([a]=1)' > "${configFile}" || fail
    setConfigValue -p tproj retries 5
    assertEqual $'# How many times to try.\nretries=5' "${ head -2 "${configFile}"; }"
    printf '%s\n' 'reminders=true' >> "${configFile}" || fail
    EDITOR=true configCommand -p tproj --edit
    assertEqual $'# How many times to try.\nretries=5\n\n# mine\nbackupDir=~/b\n# Each source\'s settings.\ndeclare -A settings=([a]=1)\n# Whether to remind you.\nreminders=true' \
        "${ cat "${configFile}"; }"
    EDITOR=true configCommand -p tproj --edit
    assertEqual 1 "${ grep -c 'Whether to remind you' "${configFile}"; }" "a description must be added once"
}

testEmptyMeansNone() {
    _reload new
    setConfigValue -p tproj retries 5
    setConfigValue -p tproj retries ''
    _assertConfigLacks 'retries'
    printf '%s\n' "retries=" "sources=()" "backupDir=''" > "${configFile}"
    _reload
    assertEqual 3 "${ configValue -p tproj retries; }" "an empty value in the file must mean the default"
    assertEqual "${HOME}/backups" "${ configValue -p tproj backupDir; }" "an empty quoted value must mean the default"
    assertEqual 'alpha beta' "${ configValue -p tproj sources | tr '\n' ' ' | gsed 's/ $//'; }" "an empty list must mean the default"
}

testUnsetRemovesValueAndDescription() {
    _reload new
    setConfigValue -p tproj retries 9
    setConfigValue -p tproj reminders true
    unsetConfigValue -p tproj reminders
    _assertConfigLacks 'reminders'
    _assertConfigLacks 'Whether to remind you'
    _assertConfigHas 'retries=9'
    _reload
    assertEqual '' "${ configValue -p tproj reminders; }" "an unset setting must have no value"
}

# A config file kept elsewhere, e.g. in a dotfiles repo

testLinkedConfigFileStaysALink() {
    _reload new
    local target="${testHome}/dotfiles.conf"
    echo 'retries=4' > "${target}"
    rm -f "${configFile}"; ln -s "${target}" "${configFile}" || fail
    _reload
    setConfigValue -p tproj retries 5
    [[ -L ${configFile} ]] || fail "the link was replaced"
    assertInFile 'retries=5' "${target}"
    unsetConfigValue -p tproj retries
    [[ -L ${configFile} && ! -s ${target} ]] || fail "the link must stay, and its file be empty"
    local link
    for link in "${target}" '../../dotfiles.conf'; do # to a file that does not exist yet
        rm "${target}"; ln -sf "${link}" "${configFile}" || fail
        _reload
        setConfigValue -p tproj retries 6
        [[ -L ${configFile} ]] || fail "the link was replaced"
        assertInFile 'retries=6' "${target}"
    done
    rm "${configFile}"
}

testPathExpandsTilde() {
    _reload new
    setConfigValue -p tproj backupDir '~/elsewhere'
    _assertConfigHas "backupDir='~/elsewhere'"
    assertEqual "${HOME}/elsewhere" "${ configValue -p tproj backupDir; }" "~ must be expanded when read"
}

testAskSavesAnswerOnce() {
    _reload new
    askAnswer='https://vault.example.com' asked=0
    local value
    askSetting -p tproj server value > /dev/null
    assertEqual 'https://vault.example.com' "${value}" "the answer must be the value"
    assertEqual 1 "${asked}" "the question must be asked"
    _assertConfigHas "server=https://vault.example.com"
    _reload
    askSetting -p tproj server value > /dev/null
    assertEqual 1 "${asked}" "a saved answer must not be asked for again"
}

testBadLinesAreReported() {
    _reload new
    ensureDir "${configFile%/*}"
    printf '%s\n' 'retries=4' 'reminders= true' > "${configFile}"
    local errors; errors="${ configValue -p tproj retries 2>&1 > /dev/null; }"
    assertContains 'line 2 ignored: something other than a comment follows the value' "${errors}"
    _reload
    assertEqual 4 "${ configValue -p tproj retries 2> /dev/null; }" "the good lines must still be read"
}

testConfigCommandShowsSettings() {
    _reload new
    setConfigValue -p tproj retries 6
    setConfigValue -p tproj 'settings.valt/bitwarden.server' 'https://vault.bitwarden.eu'
    printf '%s\n' "typo='x'" >> "${configFile}"
    _reload
    local output; output="${ configCommand -p tproj 2>&1; }"
    assertContains 'retries = 6 (set in tproj.conf; default 3)' "${output}"
    assertContains 'backupDir = ~/backups (default; TPROJ_BACKUP_DIR overrides)' "${output}"
    assertContains 'server (not set)' "${output}"
    assertContains 'settings.valt/bitwarden.server = https://vault.bitwarden.eu (set in tproj.conf)' "${output}"
    assertContains 'typo = x (not a setting of tproj)' "${output}"
    assertEqual 6 "${ configCommand -p tproj retries; }" "NAME alone must output the value"
}

testHome="${ mktemp -d; }" || exit 1
export HOME="${testHome}"
rayvnTest_ModifiableFunctions=1
source rayvn.up 'rayvn/test' 'rayvn/config' 'rayvn/prompt' # prompt first, so that request's stand-in replaces it
main "$@"
