#!/usr/bin/env bash

# Test harness.
# Use via: require 'rayvn/test-harness'
#@internal

# ◇ Execute tests for one or more rayvn projects, running test files in parallel.
#
# · ARGS
#
#   projectsRef (arrayRef)   Project names to test.
#   matchArgsRef (arrayRef)  Test name include patterns; prefix with '-' to exclude.
#   nix (bool)               Run tests inside nix develop (default: 0).
#   all (bool)               Run tests locally and then again inside nix (default: 0).
#   timeout (int)            Minutes a test file may run before it is stopped and fails, as timed out (default: 25).

executeTests() {
    local -n projectsRef_=$1
    local -n matchArgsRef_=$2
    _testProjects=("${projectsRef_[@]}")
    _testMatchArgs=("${matchArgsRef_[@]}")
    _testNix=${3:-0}
    _testAll=${4:-0}
    declare -g _testTimeoutMinutes=${5:-25}
    _maxProjectNameLength="${ maxArrayElementLength _testProjects; }"
    _executeTests
}

# ◇ Build the Nix flake for one or more rayvn projects, skipping any without a flake.nix.
#
# · ARGS
#
#   projectsRef (arrayRef)  Project names to build.

executeNixBuild() {
    local -n projectsRef_=$1
    _testProjects=("${projectsRef_[@]}")
    _maxProjectNameLength="${ maxArrayElementLength _testProjects; }"
    command -v nix > /dev/null 2>&1 || fail "'rayvn build' requires Nix. See https://github.com/phoggy/rayvn#installing-nix"
    require 'rayvn/spinner' 'rayvn/prompt'
    _taskTypes=() _taskNames=() _taskFiles=() _taskFileNames=()
    _taskLogFileNames=() _taskProjects=() _taskBlocker=()
    _taskSkip=() _taskSkipMsgs=() _taskMissingTool=() _taskMissingToolDesc=() _taskPids=()
    local -A buildTaskIdx_=()
    _collectBuildTasks buildTaskIdx_
    _computeResultColumn
    local taskCount_=${#_taskTypes[@]}
    (( taskCount_ == 0 )) && return 0
    _runAllTasksParallel
    _promptFailedLogs "${taskCount_}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/test-harness' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_test-harness() {
    require 'rayvn/terminal'


    # Results of a test that are not exit statuses, so above any of those, and the status a test exits with to say that it
    # skipped itself (see _writeTestResult)

    declare -gri _testTimedOut=1000
    declare -gri _testSkippedItself=1001
    declare -gri _testSkipStatus=77
    declare -g _testWasStopped=0 # see _withTestTimeLimit
    declare -g _testPadding
    declare -g _maxProjectNameLength
    declare -g _testDisplayEndRow
    declare -g _testResultColumn
    declare -g _testLogDir
    declare -g _testResultDir
    declare -g _testSlotsFd=
    declare -g _testNoMatchMsg=''
    declare -ga _testProjects=()
    declare -ga _testMatchArgs=()
    declare -g _testNix=0
    declare -g _testAll=0
    declare -ga _taskTypes=()
    declare -ga _taskNames=()
    declare -ga _taskFiles=()
    declare -ga _taskFileNames=()
    declare -ga _taskLogFileNames=()
    declare -ga _taskProjects=()
    declare -ga _taskBlocker=()
    declare -ga _taskSkip=()
    declare -ga _taskSkipMsgs=()
    declare -ga _taskMissingTool=()
    declare -ga _taskMissingToolDesc=()
    declare -ga _taskPids=()
    _testLogDir="${ configDirPath tests; }" || fail
    _testResultDir="${ tempDirPath test-results; }"
    ensureDir "${_testLogDir}" || fail
    ensureDir "${_testResultDir}" || fail
}

_executeTests() {
    rayvnTest_TraceFail=1
    require 'rayvn/spinner' 'rayvn/prompt'

    # Clear task state and directories

    _taskTypes=() _taskNames=() _taskFiles=() _taskFileNames=()
    _taskLogFileNames=() _taskProjects=() _taskBlocker=()
    _taskSkip=() _taskSkipMsgs=() _taskMissingTool=() _taskMissingToolDesc=() _taskPids=()
    rm "${_testLogDir:?}"/* 2> /dev/null
    rm "${_testResultDir:?}"/* 2> /dev/null

    # Build no-match message for filter display

    _testNoMatchMsg=''
    local matchArg
    for matchArg in "${_testMatchArgs[@]}"; do
        (( ${#_testNoMatchMsg} > 0 )) && _testNoMatchMsg+=' or '
        _testNoMatchMsg+="'${matchArg}'"
    done

    # Collect tasks based on mode

    local -A buildTaskIdx=()

    if (( _testNix )); then
        command -v nix > /dev/null 2>&1 || fail "nix is not installed, so no test was run"
        _collectBuildTasks buildTaskIdx
        (( ${#_taskTypes[@]} )) || fail "No flake.nix in ${_testProjects[*]}, so no test was run"
        _collectNixTasks buildTaskIdx
    elif (( _testAll )); then
        if [[ -z ${IN_NIX_SHELL} ]]; then
            _collectLocalTasks
            if command -v nix > /dev/null 2>&1; then
                _collectBuildTasks buildTaskIdx
                _collectNixTasks buildTaskIdx
            else
                show muted "nix is not installed — skipping nix tasks"
            fi
        else
            _collectLocalTasks
        fi
    else
        _collectLocalTasks
    fi

    _assertNamesMatchTests

    _computeResultColumn
    local taskCount=${#_taskTypes[@]}
    (( taskCount == 0 )) && return 0

    _runAllTasksParallel
    _promptFailedLogs "${taskCount}" || return 1
    _promptMissingTools "${taskCount}"
    return 0
}

# Fails if a name to include matches no test, e.g. a mistyped one, since a run of no tests would seem to pass

_assertNamesMatchTests() {
    local arg name
    for arg in "${_testMatchArgs[@]}"; do
        [[ ${arg} == -* ]] && continue
        for name in "${_taskNames[@]}"; do
            [[ -n ${name} && ${name} =~ ${arg} ]] && continue 2
        done
        fail "No project, or test in ${_testProjects[*]}, matches" bold literal "${arg}"
    done
}

_collectLocalTasks() {
    local project projectRoot
    for project in "${_testProjects[@]}"; do
        projectRoot="${_rayvnProjects[${project}::project]}"
        if [[ -z ${projectRoot} ]]; then
            show warning "unknown project:" bold literal "${project}"
        elif [[ ! -d "${projectRoot}/test" ]]; then
            _taskTypes+=('local')
            _taskNames+=('')
            _taskFiles+=('')
            _taskFileNames+=('')
            _taskLogFileNames+=('')
            _taskProjects+=("${project}")
            _taskBlocker+=(-1)
            _taskSkip+=(2)
            _taskSkipMsgs+=('no tests')
            _taskMissingTool+=('')
            _taskMissingToolDesc+=('')
        else
            _collectProjectTestTasks "${project}" "${projectRoot}" 'local' -1
        fi
    done
}

_collectBuildTasks() {
    local -n buildTaskIdxRef_="$1"
    local project projectRoot
    for project in "${_testProjects[@]}"; do
        projectRoot="${_rayvnProjects[${project}::project]}"
        if [[ -f "${projectRoot}/flake.nix" ]]; then
            buildTaskIdxRef_["${project}"]=${#_taskTypes[@]}
            _taskTypes+=('build')
            _taskNames+=('')
            _taskFiles+=('')
            _taskFileNames+=('')
            _taskLogFileNames+=("${project}-nix-build.log")
            _taskProjects+=("${project}")
            _taskBlocker+=(-1)
            _taskSkip+=(0)
            _taskSkipMsgs+=('')
            _taskMissingTool+=('')
            _taskMissingToolDesc+=('')
        fi
    done
}

_collectNixTasks() {
    local -n nixBuildTaskIdxRef_="$1"
    local project projectRoot buildIdx
    for project in "${_testProjects[@]}"; do
        projectRoot="${_rayvnProjects[${project}::project]}"
        [[ -z ${projectRoot} ]] && continue
        [[ -f "${projectRoot}/flake.nix" ]] || continue
        [[ -d "${projectRoot}/test" ]] || continue
        buildIdx=-1
        [[ -v nixBuildTaskIdxRef_["${project}"] ]] && buildIdx="${nixBuildTaskIdxRef_["${project}"]}"
        _collectProjectTestTasks "${project}" "${projectRoot}" 'nix' "${buildIdx}"
    done
}

_collectProjectTestTasks() {
    local project="$1"
    local projectRoot="$2"
    local taskType="$3"
    local blocker="$4"
    local testDir="${projectRoot}/test"

    # Parse include/exclude patterns from CLI args
    local includePatterns=() cliExcludePatterns=() arg
    for arg in "${_testMatchArgs[@]}"; do
        if [[ "${arg}" == -* ]]; then
            cliExcludePatterns+=("${arg#-}")
        else
            includePatterns+=("${arg}")
        fi
    done

    # Load persistent exclude patterns from test.excludes, but not for a release, which must not pass untested
    local filterFile="${HOME}/.config/${project}/test.excludes"
    local fileExcludePatterns=()
    if [[ -f "${filterFile}" ]] && (( ! rayvnTest_Release )); then
        local filterLine
        while IFS= read -r filterLine; do
            [[ -z "${filterLine}" || "${filterLine}" == '#'* ]] && continue
            fileExcludePatterns+=("${filterLine#-}")
        done < "${filterFile}"
    fi

    local file fileName testName skip skipMsg missingTool missingToolDesc pattern
    local files=("${testDir}"/test-*.sh)

    for file in "${files[@]}"; do
        fileName="${ basename ${file}; }"
        testName="${fileName#test-}"
        testName="${testName%.sh}"

        local logPrefix="${project}-${testName}"
        [[ ${taskType} == 'nix' ]] && logPrefix+="-nix"

        skip=0
        skipMsg=''
        missingTool=''
        missingToolDesc=''

        # Include filter: if patterns exist, test must match at least one
        if (( ${#includePatterns[@]} )); then
            skip=1
            for pattern in "${includePatterns[@]}"; do
                if [[ "${testName}" =~ ${pattern} ]]; then
                    skip=0; break
                fi
            done
            (( skip )) && skipMsg="skipped, does not match ${_testNoMatchMsg}"
        fi

        # CLI exclude filter: always takes precedence
        if (( ! skip )); then
            for pattern in "${cliExcludePatterns[@]}"; do
                if [[ "${testName}" =~ ${pattern} ]]; then
                    skip=1
                    skipMsg="skipped, does not match ${_testNoMatchMsg}"
                    break
                fi
            done
        fi

        # File exclude filter: takes precedence over include, but shown differently
        if (( ! skip )); then
            for pattern in "${fileExcludePatterns[@]}"; do
                if [[ "${testName}" =~ ${pattern} ]]; then
                    skip=1
                    skipMsg="skipped, filtered by ${ tildePath "${filterFile}"; }"
                    break
                fi
            done
        fi

        if (( ! skip )); then
            if [[ ${taskType} == 'local' ]] && (( inContainer )) && [[ ${file} == *linux*.sh ]]; then
                skip=1
                skipMsg="skipped, linux test in linux container"
            elif [[ ${taskType} == 'local' ]]; then
                # Check for # REQUIRES: <tool> [description] in test file
                _findTestRequires "${file}" missingTool missingToolDesc
                # A release runs it anyway (rayvnTest_Release), so that it fails rather than passing by being skipped
                if [[ -n "${missingTool}" ]] && ! command -v "${missingTool}" > /dev/null 2>&1 && (( ! rayvnTest_Release )); then
                    skip=1
                    skipMsg="skipped, ${missingTool} not installed"
                else
                    missingTool=''
                    missingToolDesc=''
                fi
            fi
        fi

        _taskTypes+=("${taskType}")
        _taskNames+=("${testName}")
        _taskFiles+=("${file}")
        _taskFileNames+=("${fileName}")
        _taskLogFileNames+=("${logPrefix}.log")
        _taskProjects+=("${project}")
        _taskBlocker+=("${blocker}")
        _taskSkip+=("${skip}")
        _taskSkipMsgs+=("${skipMsg}")
        _taskMissingTool+=("${missingTool}")
        _taskMissingToolDesc+=("${missingToolDesc}")
    done
}

# Scan a test file for a '# REQUIRES: <tool> [description]' declaration.
# Sets the tool name and optional description via namerefs. Returns 0 if found.
_findTestRequires() {
    local file="$1"
    local -n toolRef_="$2"
    local -n descRef_="$3"
    local line
    local lineCount=0
    while IFS= read -r line; do
        (( lineCount += 1 ))
        (( lineCount > 30 )) && break
        if [[ "${line}" =~ ^#[[:space:]]*REQUIRES:[[:space:]]*([^[:space:]]+)[[:space:]]*(.*)?$ ]]; then
            toolRef_="${BASH_REMATCH[1]}"
            descRef_="${BASH_REMATCH[2]}"
            return 0
        fi
    done < "${file}"
    toolRef_=''
    descRef_=''
    return 1
}

_computeResultColumn() {
    local i nameLen maxTestNameLen=0 hasBuild=0 hasLocalTest=0 hasNixTest=0
    for (( i=0; i < ${#_taskTypes[@]}; i++ )); do
        (( _taskSkip[i] == 2 )) && continue
        case "${_taskTypes[${i}]}" in
            build) hasBuild=1 ;;
            local) hasLocalTest=1 ;;
            nix)   hasNixTest=1 ;;
        esac
        if [[ -n ${_taskNames[${i}]} ]]; then
            nameLen=${#_taskNames[${i}]}
            (( nameLen > maxTestNameLen )) && maxTestNameLen=${nameLen}
        fi
    done

    # Minimum column width needed so each type fits with at least 1 space of padding:
    # build: "maxLen nix build" → project padded to maxLen, needs maxProjectNameLen + 11 min
    # local: "project test testName" → needs maxProjectNameLen + testNameLen + 6 min
    # nix:   "project test testName nix" → needs maxProjectNameLen + testNameLen + 10 min

    local colNeed=11
    (( hasLocalTest && (maxTestNameLen + 7) > colNeed )) && colNeed=$(( maxTestNameLen + 7 ))
    (( hasNixTest && (maxTestNameLen + 11) > colNeed )) && colNeed=$(( maxTestNameLen + 11 ))
    _testResultColumn=$(( _maxProjectNameLength + colNeed ))
}

_runAllTasksParallel() {
    local taskCount=${#_taskTypes[@]}
    local i j lineNumber=0

    addExitHandler --main _cancelAllTasks # compares BASHPID
    declare -g _testManagerPid=${BASHPID}
    _openTestSlots

    if (( ! isInteractive )); then

        # Non-interactive: start unblocked tasks, poll for completion, start newly-unblocked

        local -A startedTasks=() completedTasks=()
        local pendingCount=0 result

        for (( i=0; i < taskCount; i++ )); do
            (( _taskSkip[i] )) && continue
            (( _taskBlocker[i] != -1 )) && continue
            _startTask ${i}
            startedTasks[${i}]=1
            (( pendingCount += 1 ))
        done

        while (( pendingCount > 0 )); do
            for i in "${!startedTasks[@]}"; do
                [[ -v completedTasks[${i}] ]] && continue
                if _readTaskResult ${i} result; then
                    completedTasks[${i}]=1
                    (( pendingCount-- ))
                    for (( j=0; j < taskCount; j++ )); do
                        (( _taskSkip[j] )) && continue
                        [[ -v startedTasks[${j}] ]] && continue
                        (( _taskBlocker[j] == i )) || continue
                        if [[ ${_taskTypes[${i}]} == 'build' ]] && (( result != 0 )); then
                            _writeResult 1 "${_testResultDir}/result-${j}.txt"
                            completedTasks[${j}]=1
                        else
                            _startTask ${j}
                            startedTasks[${j}]=1
                            (( pendingCount += 1 ))
                        fi
                    done
                fi
            done
            (( pendingCount > 0 )) && sleep 0.25
        done

        _displayAllTasks _displayTaskResult
        return
    fi

    # Interactive: move cursor to line 1 if asciinema is recording

    (( ${ASCIINEMA_REC:-0} )) && { printf '\033[H'; echo; }

    # Print all task lines, compute rows, start unblocked tasks with spinners

    local -A taskLineOffsets=() taskSpinnerIds=() taskSpinnerRows=()
    local -A startedTasks=() completedTasks=()
    local pendingCount=0

    echo
    _displayAllTasks _displayPendingTask
    local totalLines=${lineNumber}

    local endRow endCol
    cursorPosition endRow endCol
    _testDisplayEndRow=${endRow}

    for i in "${!taskLineOffsets[@]}"; do
        taskSpinnerRows[${i}]=$(( endRow - totalLines + taskLineOffsets[${i}] ))
    done

    local result spinnerId
    for (( i=0; i < taskCount; i++ )); do
        (( _taskSkip[i] )) && continue
        (( _taskBlocker[i] != -1 )) && continue
        _startTask ${i}
        startedTasks[${i}]=1
        (( pendingCount += 1 ))
        local spinnerColor='' spinnerType='star'
        if [[ ${_taskTypes[${i}]} == 'build' ]]; then
            spinnerColor='primary'
            spinnerType='circle'
        fi
        addSpinner spinnerId ${spinnerType} "${taskSpinnerRows[${i}]}" "$(( _testResultColumn + 2 ))" ${spinnerColor}
        taskSpinnerIds[${i}]="${spinnerId}"
    done

    local -A taskBlockedSpinnerIds=()
    for (( i=0; i < taskCount; i++ )); do
        (( _taskSkip[i] )) && continue
        (( _taskBlocker[i] == -1 )) && continue
        addSpinner spinnerId circle "${taskSpinnerRows[${i}]}" "$(( _testResultColumn + 2 ))" muted
        taskBlockedSpinnerIds[${i}]="${spinnerId}"
    done

    while (( pendingCount > 0 )); do
        for i in "${!startedTasks[@]}"; do
            [[ -v completedTasks[${i}] ]] && continue
            if _readTaskResult ${i} result; then
                spinnerId="${taskSpinnerIds[${i}]}"
                if (( result == 0 )); then
                    removeSpinner spinnerId "${successCheckMark}" false 0
                elif (( result == _testSkippedItself )); then
                    removeSpinner spinnerId "${ show warning '⨯'; }" false 0
                else
                    removeSpinner spinnerId "${errorCrossMark}" false 0
                fi
                completedTasks[${i}]=1
                (( pendingCount-- ))

                for (( j=0; j < taskCount; j++ )); do
                    (( _taskSkip[j] )) && continue
                    [[ -v startedTasks[${j}] ]] && continue
                    (( _taskBlocker[j] == i )) || continue
                    if [[ -v taskBlockedSpinnerIds[${j}] ]]; then
                        local blockedId="${taskBlockedSpinnerIds[${j}]}"
                        removeSpinner blockedId '' false 0
                        unset "taskBlockedSpinnerIds[${j}]"
                    fi
                    if [[ ${_taskTypes[${i}]} == 'build' ]] && (( result != 0 )); then
                        _writeResult 1 "${_testResultDir}/result-${j}.txt"
                        completedTasks[${j}]=1
                        addSpinner spinnerId star "${taskSpinnerRows[${j}]}" "$(( _testResultColumn + 2 ))"
                        removeSpinner spinnerId "${errorCrossMark}" false 0
                    else
                        _startTask ${j}
                        startedTasks[${j}]=1
                        (( pendingCount += 1 ))
                        local spinnerColor='' spinnerType='star'
                        if [[ ${_taskTypes[${j}]} == 'build' ]]; then
                            spinnerColor='primary'
                            spinnerType='circle'
                        fi
                        addSpinner spinnerId ${spinnerType} "${taskSpinnerRows[${j}]}" "$(( _testResultColumn + 2 ))" ${spinnerColor}
                        taskSpinnerIds[${j}]="${spinnerId}"
                    fi
                done
            fi
        done
        (( pendingCount > 0 )) && sleep 0.25
    done

    cursorTo "${endRow}" 1
    _testDisplayEndRow=

    for (( i=0; i < taskCount; i++ )); do # the lines above have no room to say why
        _readTaskResult ${i} result && (( result == _testSkippedItself )) || continue
        show nl bold literal "${_taskProjects[${i}]}" "test" primary literal "${_taskNames[${i}]}" dim "${ _testSkipReason ${i}; }"
    done
}

_startTask() {
    local i="$1"
    case "${_taskTypes[${i}]}" in
        local) _startLocalTask ${i} ;;
        build) _startBuildTask ${i} ;;
        nix)   _startNixTask ${i} ;;
    esac
}

_startLocalTask() {
    local i="$1"
    local testFile="${_taskFiles[${i}]}"
    local testName="${_taskNames[${i}]}"
    local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
    local resultFile="${_testResultDir}/result-${i}.txt"

    if [[ -x "${testFile}" ]]; then
        local exports=()
        _testHomeEnv exports
        if [[ ${testName} == "rayvn-up" ]]; then
            local testFunctionNames; testFunctionNames=${ grep -E '^\s*[a-zA-Z_][a-zA-Z0-9_]*\s*\(\)' "${testFile}" | \
              gawk '{gsub(/\(\)/, "", $1); printf "%s ", $1}'; }
            exports+=(rayvnInstallHome="${rayvnHome}")
            exports+=(rayvnInstallBinary="${rayvnHome}/bin/rayvn")
            exports+=(testFunctionNames="${testFunctionNames%" "}")
            exports+=(rayvnTest_NoEchoOnExit=1)
        fi
        (
            _spinnerCloseInheritedFds
            _withTestSlot _withTestTimeLimit _executeTestFile "${testFile}" "${exports[@]}" &> "${logFile}"
            _writeTestResult $? "${resultFile}" "${logFile}"
        ) &
        _taskPids+=($!)
    else
        echo "🔺 Not run: ${testFile} is not executable (chmod +x)." > "${logFile}"
        _writeResult 1 "${resultFile}"
    fi
}

_promptFailedLogs() {
    local taskCount="$1"
    local failedLogNames=() result i
    for (( i=0; i < taskCount; i++ )); do
        [[ -z ${_taskLogFileNames[${i}]} ]] && continue
        if _readTaskResult "${i}" result && (( result != 0 && result != _testSkippedItself )); then
            failedLogNames+=("${_taskLogFileNames[${i}]}")
        fi
    done
    local failedCount=${#failedLogNames[@]}

    if (( failedCount )); then
        if (( isInteractive && ! inContainer )); then
            local choiceIndex logFile
            echo
            for (( i=0; i < failedCount; i++ )); do
                confirm "View ${failedLogNames[${i}]}?" yes no choiceIndex || bye
                if (( choiceIndex == 0 )); then
                    logFile="${_testLogDir}/${failedLogNames[${i}]}"
                    echo
                    cat "${logFile}"
                    echo
                fi
            done
        fi
        return 1
    fi
}

_promptMissingTools() {
    local taskCount="$1"
    (( isInteractive && ! inContainer )) || return 0
    local i
    for (( i=0; i < taskCount; i++ )); do
        [[ -z "${_taskMissingTool[${i}]}" ]] && continue
        local tool="${_taskMissingTool[${i}]}"
        local desc="${_taskMissingToolDesc[${i}]}"
        local testName="${_taskNames[${i}]}"
        local project="${_taskProjects[${i}]}"
        local filterFile="${HOME}/.config/${project}/test.excludes"
        echo
        show warning "The '${testName}' test requires ${tool}, which is not installed."
        [[ -n "${desc}" ]] && show nl "${desc}"
        local choiceIndex
        confirm "Always skip this test?" yes no choiceIndex || return 0
        if (( choiceIndex == 0 )); then
            mkdir -p "${HOME}/.config/${project}"
            echo "${testName}" >> "${filterFile}"
            show success "Added '${testName}' to" path "${filterFile}"
            show nl "To re-enable, remove that line from" path "${filterFile}"
        fi
    done
}

_startBuildTask() {
    local i="$1"
    local project="${_taskProjects[${i}]}"
    local projectRoot="${_rayvnProjects[${project}::project]}"
    local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
    local resultFile="${_testResultDir}/result-${i}.txt"
    git -C "${projectRoot}" add -u
    (
        _spinnerCloseInheritedFds
        nix build --no-warn-dirty --no-link "${projectRoot}" &> "${logFile}"
        _writeResult $? "${resultFile}"
    ) &
    _taskPids+=($!)
}

_startNixTask() {
    local i="$1"
    local testFile="${_taskFiles[${i}]}"
    local testName="${_taskNames[${i}]}"
    local project="${_taskProjects[${i}]}"
    local projectRoot="${_rayvnProjects[${project}::project]}"
    local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
    local resultFile="${_testResultDir}/result-${i}.txt"

    if [[ -x "${testFile}" ]]; then
        local nixTestFile="${testFile}"
        if [[ ${testName} == "rayvn-up" ]]; then

            # The rayvn-up test requires rayvnInstallHome, rayvnInstallBinary, and
            # testFunctionNames to be set. In a nix shell, rayvn is installed in the
            # nix store, so rayvnInstallHome must be determined at runtime inside the shell.
            # Create a wrapper script that does this, then exec the actual test file.

            local testFunctionNames
            testFunctionNames=${ grep -E '^\s*[a-zA-Z_][a-zA-Z0-9_]*\s*\(\)' "${testFile}" | \
              gawk '{gsub(/\(\)/, "", $1); printf "%s ", $1}'; }
            testFunctionNames="${testFunctionNames%" "}"
            nixTestFile=${ makeTempFile; }
            {
                printf '#!/usr/bin/env bash\n'
                printf '_rayvnUp=${ command -v rayvn.up; }\n'
                printf '_rayvnBinDir=${ dirname "${_rayvnUp}"; }\n'
                printf 'rayvnInstallHome=${ dirname "${_rayvnBinDir}"; }\n'
                printf 'export rayvnInstallHome\n'
                printf 'export rayvnInstallBinary="${rayvnInstallHome}/bin/rayvn"\n'
                printf "export testFunctionNames='%s'\n" "${testFunctionNames}"
                printf 'export rayvnTest_NoEchoOnExit=1\n'
                printf 'exec "%s" --noprofile --norc "%s"\n' "${BASH}" "${testFile}"
            } > "${nixTestFile}"
            chmod +x "${nixTestFile}"
        fi
        # nix itself keeps the real HOME (for its caches); only the test gets a temp one

        local homeEnv=()
        _testHomeEnv homeEnv
        (
            _spinnerCloseInheritedFds
            _withTestSlot _withTestTimeLimit executeClean rayvnTest_NonInteractive=1 rayvnTest_SkipStatus=${_testSkipStatus} \
                nix develop --no-warn-dirty "${projectRoot}" \
                --command env "${homeEnv[@]}" "${BASH}" --noprofile --norc "${nixTestFile}" "${debugArgs[@]}" \
                &> "${logFile}"
            _writeTestResult $? "${resultFile}" "${logFile}"
        ) &
        _taskPids+=($!)
    else
        echo "🔺 Not run: ${testFile} is not executable (chmod +x)." > "${logFile}"
        _writeResult 1 "${resultFile}"
    fi
}

_cancelAllTasks() {
    (( BASHPID == _testManagerPid )) || return 0
    _endProcessTrees 15 "${_taskPids[@]}"
    wait "${_taskPids[@]}" 2> /dev/null
    _taskPids=()
    _shutdownSpinnerServer
    [[ -n ${_testDisplayEndRow} ]] && cursorTo "${_testDisplayEndRow}" 1
    printf '\n' >&${ttyFd}
    cursorShow
}

# Writes the result of a test: its exit status, or _testTimedOut, or _testSkippedItself if it exited with the status in
# rayvnTest_SkipStatus and said why on a line that starts with "Skipping: ". Args: status resultFile logFile

_writeTestResult() {
    local result=$1
    if (( _testWasStopped )); then
        result=${_testTimedOut}
    elif (( result == _testSkipStatus )) && grep -q '^Skipping: ' "$3"; then
        result=${_testSkippedItself}
    fi
    _writeResult ${result} "$2"
}

# Writes a result file in one step, so that it is never read while still empty. Args: result resultFile

_writeResult() {
    echo "$1" > "$2.new" && mv "$2.new" "$2"
}

_readTaskResult() {
    local idx="$1"
    local -n resultRef_="$2"
    local resultFile="${_testResultDir}/result-${idx}.txt"
    if [[ -f "${resultFile}" ]]; then
        read -r resultRef_ < "${resultFile}"
        return 0
    fi
    return 1
}

_displayAllTasks() {
    local callback="$1" i prevType=''
    for (( i=0; i < ${#_taskTypes[@]}; i++ )); do
        local currentType="${_taskTypes[${i}]}"
        if [[ -n ${prevType} && ${currentType} != "${prevType}" ]]; then
            echo
            (( lineNumber += 1 )) 2> /dev/null || true
        fi
        prevType="${currentType}"
        if (( _taskSkip[i] == 2 )); then
            _displayNoTestsTask ${i}
        elif (( _taskSkip[i] )); then
            _displaySkippedTask ${i}
        else
            "${callback}" ${i}
        fi
        (( lineNumber += 1 )) 2> /dev/null || true
    done
}

_displayPendingTask() {
    local i="$1"
    local taskType="${_taskTypes[${i}]}"
    local taskName="${_taskNames[${i}]}"
    local project="${_taskProjects[${i}]}"
    taskLineOffsets[${i}]=${lineNumber}
    case ${taskType} in
        local)
            _setPadding _testResultColumn $(( -${#taskName} - 4 ))
            local testLogFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
            local displayLogFile; displayLogFile=${ tildePath "${testLogFile}"; }
            show bold literal "${project}" "test" primary literal "${taskName}" "${_testPadding}" dim "log at ${displayLogFile}"
            ;;
        nix)
            _setPadding _testResultColumn $(( -${#taskName} - 8 ))
            local testLogFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
            local displayLogFile; displayLogFile=${ tildePath "${testLogFile}"; }
            show bold literal "${project}" "test" primary literal "${taskName}" muted "nix" "${_testPadding}" dim "log at ${displayLogFile}"
            ;;
        build)
            local projectPad rightPad
            (( ${#project} < _maxProjectNameLength )) && printf -v projectPad '%*s' $(( _maxProjectNameLength - ${#project} )) '' || projectPad=''
            local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
            local displayLogFile; displayLogFile=${ tildePath "${logFile}"; }
            local rightCount=$(( _testResultColumn - _maxProjectNameLength - 10 ))
            (( rightCount > 0 )) && printf -v rightPad '\e[0m%*s' "${rightCount}" '' || rightPad=$'\e[0m'
            show bold literal "${project}" "${projectPad}nix" "build" "${rightPad}" dim " log at ${displayLogFile}"
            ;;
    esac
}

_displayTaskResult() {
    local i="$1"
    local taskType="${_taskTypes[${i}]}"
    local taskName="${_taskNames[${i}]}"
    local project="${_taskProjects[${i}]}"
    local result mark
    _readTaskResult ${i} result || result=1
    if (( result == _testSkippedItself )); then
        _displaySkippedTask ${i} "${ _testSkipReason ${i}; }"
        return
    fi
    (( result == 0 )) && mark="${successCheckMark}" || mark="${errorCrossMark}"
    case ${taskType} in
        local)
            _setPadding _testResultColumn $(( -${#taskName} - 4 ))
            local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
            local displayLogFile; displayLogFile=${ tildePath "${logFile}"; }
            if (( result == 0 )); then
                show bold literal "${project}" "test" primary literal "${taskName}" "${_testPadding}" " ${mark}" dim "log at ${displayLogFile}"
            elif (( result == _testTimedOut )); then
                show bold literal "${project}" "test" primary literal "${taskName}" "${_testPadding}" " ${mark}" \
                     error "timed out" "log at ${displayLogFile}"
            else
                show bold literal "${project}" "test" primary literal "${taskName}" "${_testPadding}" " ${mark}" "log at ${displayLogFile}"
            fi
            ;;
        nix)
            _setPadding _testResultColumn $(( -${#taskName} - 8 ))
            local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
            local displayLogFile; displayLogFile=${ tildePath "${logFile}"; }
            if (( result == 0 )); then
                show bold literal "${project}" "test" primary literal "${taskName}" muted "nix" "${_testPadding}" " ${mark}" dim "log at ${displayLogFile}"
            elif (( result == _testTimedOut )); then
                show bold literal "${project}" "test" primary literal "${taskName}" muted "nix" "${_testPadding}" " ${mark}" \
                     error "timed out" "log at ${displayLogFile}"
            else
                show bold literal "${project}" "test" primary literal "${taskName}" muted "nix" "${_testPadding}" " ${mark}" "log at ${displayLogFile}"
            fi
            ;;
        build)
            local projectPad rightPad
            (( ${#project} < _maxProjectNameLength )) && printf -v projectPad '%*s' $(( _maxProjectNameLength - ${#project} )) '' || projectPad=''
            local logFile="${_testLogDir}/${_taskLogFileNames[${i}]}"
            local displayLogFile; displayLogFile=${ tildePath "${logFile}"; }
            local rightCount=$(( _testResultColumn - _maxProjectNameLength - 10 ))
            (( rightCount > 0 )) && printf -v rightPad '\e[0m%*s' "${rightCount}" '' || rightPad=$'\e[0m'
            if (( result == 0 )); then
                show bold literal "${project}" "${projectPad}nix" "build" "${rightPad}" " ${mark}" dim "log at ${displayLogFile}"
            else
                show bold literal "${project}" "${projectPad}nix" "build" "${rightPad}" " ${mark}" "log at ${displayLogFile}"
            fi
            ;;
    esac
}

_displaySkippedTask() {
    local i="$1"
    local taskType="${_taskTypes[${i}]}"
    local taskName="${_taskNames[${i}]}"
    local project="${_taskProjects[${i}]}"
    local message="${2:-${_taskSkipMsgs[${i}]}}"
    case ${taskType} in
        local)
            _setPadding _testResultColumn $(( -${#taskName} - 6 ))
            show bold literal "${project}" "test" primary literal "${taskName}" "${_testPadding}" dim warning '⨯' dim "${message}"
            ;;
        nix)
            _setPadding _testResultColumn $(( -${#taskName} - 10 ))
            show bold literal "${project}" "test" primary literal "${taskName}" muted "nix" "${_testPadding}" dim warning '⨯' dim "${message}"
            ;;
    esac
}

# Prints why a test skipped itself. Args: taskIndex

_testSkipReason() {
    local reason; reason="${ grep -m 1 '^Skipping: ' "${_testLogDir}/${_taskLogFileNames[$1]}"; }"
    echo "skipped, ${reason#Skipping: }"
}

_displayNoTestsTask() {
    local i="$1"
    local project="${_taskProjects[${i}]}"
    _setPadding _testResultColumn 0
    show bold "${project}" "${_testPadding}" secondary '⨯' dim "no tests"
}

_setPadding() {
    local -n columnRef="$1"
    local adjust="${2:-0}"
    local count=$(( ${columnRef} - ${#project} + ${adjust} - 1 ))
    (( count >= 0 )) && printf -v _testPadding '\e[0m%*s' "${count}" '' || _testPadding=$'\e[0m'
}

# Limits how many tests run at once to the number of processors: with all of them at once, a small machine was so busy
# that what normally takes a moment (e.g. making a RAM disk) ran into its time limit. The slots are bytes in a pipe, which
# a test takes one of and puts back, so that those waiting use no processor time.

_openTestSlots() {
    local pipe; pipe="${ makeTempDir; }/slots" || fail
    mkfifo "${pipe}" || fail "could not create" path "${pipe}"
    exec {_testSlotsFd}<> "${pipe}" || fail "could not open" path "${pipe}"
    printf "%*s" "${ _testSlotCount; }" '' >&${_testSlotsFd}
}

_testSlotCount() {
    local count; count="${ getconf _NPROCESSORS_ONLN 2> /dev/null; }"
    [[ ${count} =~ ^[1-9][0-9]*$ ]] || count=4
    echo "${count}"
}

# Runs a test's command once there is a slot for it, returning its status. Args: command [arg...]

_withTestSlot() {
    local slot status=0
    TMOUT='' IFS= read -r -n 1 -u ${_testSlotsFd} slot || # an exported TMOUT would limit the wait
        { echo "🔺 Not run: could not wait for a slot."; return 1; }
    "$@" || status=$?
    printf ' ' >&${_testSlotsFd}
    return ${status}
}

# Runs a test's command, stopping it, with every process it started, if it runs longer than _testTimeoutMinutes, so
# that a test that hangs (e.g. waiting on a prompt no one sees) fails by name rather than holding up the whole run until
# something else (e.g. a CI step's own time limit) stops it with no word of which test it was. Says so on stdout (the
# test's log), sets _testWasStopped and returns 1 when it stops one; otherwise returns the command's status.
# Args: command [arg...]
_withTestTimeLimit() {
    local deadline=$(( EPOCHSECONDS + _testTimeoutMinutes * 60 )) pid status=0
    "$@" &
    pid=$!
    while kill -0 "${pid}" 2> /dev/null; do
        if (( EPOCHSECONDS >= deadline )); then
            _endProcessTrees 2 "${pid}"
            wait "${pid}" 2> /dev/null
            echo
            echo "🔺 Timed out after ${ plural ${_testTimeoutMinutes} minute; }, so it was stopped (see rayvn test --timeout)."
            _testWasStopped=1
            return 1
        fi
        sleep 1
    done
    wait "${pid}" || status=$?
    return ${status}
}

# Asks child processes of this shell, and all of their descendants, to end, and kills those that have not within a number
# of seconds. They are listed again while waiting, since e.g. a test that ignores the signal may start more. Ids that are
# not (or no longer) those of our children are ignored: another program may have one by now. Args: seconds pid...

_endProcessTrees() {
    local deadline=$(( EPOCHSECONDS + $1 )) pid parent=${BASHPID}
    local -a running=()
    local -A asked=()
    _processTrees running "${parent}" "${@:2}"
    while (( ${#running[@]} )); do
        if (( EPOCHSECONDS > deadline )); then
            kill -KILL "${running[@]}" 2> /dev/null
            return 0
        fi
        for pid in "${running[@]}"; do
            [[ -v asked[${pid}] ]] || kill -TERM "${pid}" 2> /dev/null
            asked[${pid}]=1
        done
        sleep 0.2
        _processTrees running '' "${running[@]}"
    done
}

# Sets the named array to the ids of the given processes that are running, if their parent is the given one (or whatever
# it is, if ''), and of all of their descendants, other than those that have ended but were not waited for (zombies, which
# stay in a container whose first process does not wait for them). Without ps, only to those given that are running.
# Args: treeRef parent pid...

_processTrees() {
    local -n treeRef_=$1
    local pid
    mapfile -t treeRef_ < <(ps -A -o pid=,ppid=,stat= 2> /dev/null | gawk -v parent="$2" -v pids="${*:3}" '
        $3 ~ /^Z/ { next }
        { parentOf[$1] = $2; children[$2] = children[$2] " " $1 }
        END {
            count = split(pids, pending, " ")
            for (i = 1; i <= count; i++) {
                if (NR && (!(pending[i] in parentOf) || (parent != "" && parentOf[pending[i]] != parent))) continue
                queue[++last] = pending[i]
                seen[pending[i]] = 1
            }
            for (i = 1; i <= last; i++) {
                print queue[i]
                count = split(children[queue[i]], pending, " ")
                for (j = 1; j <= count; j++) if (!seen[pending[j]]++) queue[++last] = pending[j]
            }
        }')
    for pid in "${!treeRef_[@]}"; do
        kill -0 "${treeRef_[${pid}]}" 2> /dev/null || unset "treeRef_[${pid}]"
    done
    treeRef_=("${treeRef_[@]}")
}

# Adds to the named array the env assignments that give a test its own temp HOME, with the XDG base directories in it, so
# that no test can read or change the real user's files, e.g. a project's config. The real HOME is passed as
# rayvnTest_RealHome, for a test that must find something there (e.g. a tool's login). The temp HOME has a rayvn theme,
# the user's if any (a display preference, so that tests show the same colors as before), else the default (as chosen
# for a 24-bit color terminal, since without color support no theme is chosen), so that no
# rayvn script in a test chooses one and says so, which would change its output (e.g. on a CI runner). Git commits by
# tests get a made-up identity, since git cannot always guess one (e.g. on Linux) without the user's config. Keys that
# tests protect with a passphrase through age's batchpass plugin (as valt does) use a low scrypt work factor: at age's
# default each unlock takes about a third of a second, which made tests that unlock keys hundreds of times too slow.
_testHomeEnv() {
    local -n envRef_=$1
    local home; home=${ makeTempDir test-home-XXXXXX; } || fail
    local themeFile="${_rayvnConfigDir}/current.theme" # as _init_theme names it (which runs only once colors are used)
    ensureDir "${home}/.config/rayvn"
    if [[ -f ${themeFile} ]]; then
        cp "${themeFile}" "${home}/.config/rayvn/" || fail
    else
        HOME="${home}" rayvnTest_NonInteractive=1 rayvnTest_Force24BitColor=1 "${BASH}" --noprofile --norc \
            -c "source rayvn.up 'rayvn/core' && show 'theme'" &> /dev/null
        [[ -f ${home}/.config/rayvn/current.theme ]] || fail "could not set the default theme for tests"
    fi
    envRef_+=(HOME="${home}" rayvnTest_RealHome="${HOME}"
                 XDG_CONFIG_HOME="${home}/.config" XDG_DATA_HOME="${home}/.local/share"
                 XDG_STATE_HOME="${home}/.local/state" XDG_CACHE_HOME="${home}/.cache"
                 GIT_AUTHOR_NAME='rayvn test' GIT_AUTHOR_EMAIL='test@example.com'
                 GIT_COMMITTER_NAME='rayvn test' GIT_COMMITTER_EMAIL='test@example.com'
                 AGE_PASSPHRASE_WORK_FACTOR=10)
}

_executeTestFile() {
    local testFile="$1"
    shift
    executeClean rayvnTest_NonInteractive=1 rayvnTest_SkipStatus=${_testSkipStatus} "$@" "${BASH}" --noprofile --norc "${testFile}" "${debugArgs[@]}"
    testResult=$?
    return ${testResult}
}
