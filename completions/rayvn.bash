#!/usr/bin/env bash

# Generated bash completion for the rayvn CLI — DO NOT EDIT.
# Regenerate via 'rayvn args bin/rayvn'.

# Scan PATH for rayvn project roots (dev layout: <root>/bin/, Nix layout:
# <prefix>/bin/ with rayvn.pkg under share/) and output their project names, one per line.
__rayvnCompletionProjects() {
    local dir pkg IFS=:
    for dir in $PATH; do
        [[ -d "${dir}" ]] || continue
        for pkg in "${dir}/../rayvn.pkg" "${dir}/../share/"*/rayvn.pkg; do
            [[ -f "${pkg}" ]] && gawk -F"'" '/^projectName=/{print $2; exit}' "${pkg}" 2> /dev/null
        done
    done | sort -u
}

__rayvnComplete() {
    local cur prev words cword
    if declare -F _init_completion > /dev/null 2>&1; then
        _init_completion || return
    else
        cur="${COMP_WORDS[COMP_CWORD]}"
        prev="${COMP_WORDS[COMP_CWORD-1]}"
        words=("${COMP_WORDS[@]}")
        cword="${COMP_CWORD}"
    fi

    if (( cword == 1 )); then
        COMPREPLY=($(compgen -W "args build collisions config deps dependencies functions index libraries lint new create pages projects register release screenshots shell test theme docs -v --version -h --help" -- "${cur}"))
        return
    fi

    case "${words[1]}" in
        docs)
            if (( cword == 2 )); then
                COMPREPLY=($(compgen -W "audit update" -- "${cur}"))
                return
            fi
            ;;
    esac

    case "${words[1]} ${words[2]:-}" in
        "docs audit")
            [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help --release -h" -- "${cur}")); return; }
            local relIdx_=$(( cword - 3 ))
            (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
            ;;
        "docs update")
            [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--delay --dry-run --help --missing-only --regen --since --stale-only --yes -h -y" -- "${cur}")); return; }
            local relIdx_=$(( cword - 3 ))
            (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
            ;;
        *)
            case "${words[1]}" in
                args)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--check --help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -A file -A command -- "${cur}")); return; }
                    ;;
                build)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                collisions)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                config)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--edit --help --path --unset -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    ;;
                deps | dependencies)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--fix --help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                functions)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--all --help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    ;;
                index)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--claude --compact --hash-file --help --no-compact --no-hash --output -c -h -o" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                libraries)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                lint)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--ask --fix --help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                new | create)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help --local -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -W "project script library test" -- "${cur}")); return; }
                    ;;
                pages)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--dir --help --no-open --port --publish --record --setup --view -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                projects)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                register)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    ;;
                release)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help --notes --yes -h -n -y" -- "${cur}")); return; }
                    case "${prev}" in
                        --notes|-n) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    ;;
                screenshots)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                shell)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help --keep-home --temp-home --tty -h -k -t -T" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    ;;
                test)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--all --help --nix --timeout -h -t" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    ;;
                theme)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help --show -h" -- "${cur}")); return; }
                    ;;
            esac
            ;;
    esac
}

complete -F __rayvnComplete rayvn
