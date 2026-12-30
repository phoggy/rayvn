#!/usr/bin/env bash

# Offers, once, to turn on tab completion by adding lines to the start-up files of the user's shells, which are changed
# only after they have seen the lines and said yes. Run by rayvn.up when a program is first run at a terminal, i.e. until
# there is a .completions-offered in rayvn's config directory: that has the answer, or 'none' if there was nothing to ask.
# Args: the path of rayvn.up, and the name of the program that is starting
#
# bash: ~/.bash_profile must source ~/.bashrc, since only login shells read the first and others only the second; and
#       ~/.bashrc must source bash-completion, if it is installed, which finds the completions of rayvn and others.
# zsh:  ~/.zshrc must call compinit, which most setups do already; and, if there are any completions there, have the
#       directory on fpath in which 'rayvn args' puts those of the projects on this computer. So must that of the Nix
#       profile in which the program is installed, which Nix does not do, though NixOS and nix-darwin do, in /etc.

rayvnUp="$1"
program="$2"

main() {
    # Not in the background, where asking would stop the program (a small system may have no ps to tell)

    local state; state="${ ps -o stat= -p $$ 2> /dev/null; }"
    [[ -z ${state} || ${state} == *+* ]] || return 0

    declare -g offeredFile="${_rayvnConfigDir}/.completions-offered"
    declare -ga files=() # in which to add lines
    declare -gA additions=() # file -> the lines
    local bashCompletion=''
    findBashCompletion bashCompletion
    addForBash "${bashCompletion}"
    addForZsh

    if (( ${#files[@]} )); then
        offer
    else
        echo none > "${offeredFile}"
    fi
}

offer() {
    local file line answer=1 result
    echo
    show "Tab completion for" bold literal "${program}" "and other commands needs these lines in your shell's start-up files:"
    for file in "${files[@]}"; do
        echo
        show "  In" path "${file}" glue ":"
        echo
        while IFS= read -r line; do echo "      ${line}"; done <<< "${additions[${file}]}"
    done
    echo
    echo no > "${offeredFile}" # first, so that however this ends, e.g. with ctrl-c, it is asked only once
    confirm "Add them?" yes no answer true
    result=$?

    if (( result == 0 && answer == 0 )); then
        echo yes > "${offeredFile}"
        for file in "${files[@]}"; do
            if { printf '\n%s\n' "${additions[${file}]}" >> "${file}"; } 2> /dev/null; then
                show "Added to" path "${file}"
            else
                warn "could not write" path "${file}"
            fi
        done
        show "Open a new terminal to use it."
    else
        show "Nothing was changed, and you won't be asked again, unless you delete" path "${offeredFile}" glue "."
    fi
    echo
}

# Adds lines to those for a file, unless it cannot be written, as when another tool manages it. Args: file line...

addLines() {
    local file="$1" line
    shift
    [[ -w ${file} || ( ! -e ${file} && ! -L ${file} ) ]] || return 0
    [[ -v additions[${file}] ]] || files+=("${file}")
    for line in "$@"; do additions[${file}]+="${additions[${file}]:+$'\n'}${line}"; done
}

# Args: the file of bash-completion to source, or '' if it is not installed

addForBash() {
    local bashCompletion="$1" profile="${HOME}/.bash_profile" bashrc="${HOME}/.bashrc"
    [[ -f ${profile} && -n ${bashCompletion} ]] || return 0
    grep -qE 'bash_completion' "${bashrc}" "${profile}" 2> /dev/null && return 0
    grep -qF '.bashrc' "${profile}" ||
        addLines "${profile}" '# Settings for interactive shells, e.g. tab completion (added by rayvn)' \
            '[[ -f "${HOME}/.bashrc" ]] && source "${HOME}/.bashrc"'
    addLines "${bashrc}" '# Tab completion (added by rayvn)' "[[ -r \"${bashCompletion}\" ]] && source \"${bashCompletion}\""
}

addForZsh() {
    local zshrc="${HOME}/.zshrc" completions="${XDG_DATA_HOME:-${HOME}/.local/share}/rayvn/zsh-completions"
    local fpaths=() lines=() dir
    [[ -f ${zshrc} ]] || return 0
    [[ -n ${ compgen -G "${completions}/_*"; } ]] && ! grep -qF 'rayvn/zsh-completions' "${zshrc}" &&
        fpaths+=('${XDG_DATA_HOME:-$HOME/.local/share}/rayvn/zsh-completions')
    if ! grep -qsE 'NIX_PROFILES|nix.*site-functions' "${zshrc}" /etc/zshrc /etc/zsh/zshrc; then
        for dir in ${NIX_PROFILES:-}; do
            dir+='/share/zsh/site-functions'
            [[ -e ${dir}/_${program} ]] && fpaths+=("${dir/#"${HOME}/"/'$HOME/'}")
        done
    fi
    if (( ${#fpaths[@]} )); then
        for dir in "${fpaths[@]}"; do lines+=("fpath=(\"${dir}\" \$fpath)"); done
        lines+=('autoload -Uz compinit && compinit') # again, if it is called above, since it reads fpath
    elif ! grep -qE 'compinit|oh-my-zsh|prezto|zimfw|antigen|zplug' "${zshrc}"; then
        lines+=('autoload -Uz compinit && compinit')
    fi
    (( ${#lines[@]} )) && addLines "${zshrc}" '# Tab completion (added by rayvn)' "${lines[@]}"
}

# Sets the var to the file that turns on bash-completion, if it is installed: it has no command to look for.
# Args: resultVar

findBashCompletion() {
    local -n findBashCompletionRef=$1
    local file_ dir_
    local candidates_=(
        "${HOMEBREW_PREFIX:-}/etc/profile.d/bash_completion.sh"
        '/opt/homebrew/etc/profile.d/bash_completion.sh'
        '/usr/local/etc/profile.d/bash_completion.sh'
        '/usr/share/bash-completion/bash_completion'
        '/etc/profile.d/bash_completion.sh'
        '/etc/bash_completion'
    )
    for dir_ in ${NIX_PROFILES:-}; do candidates_+=("${dir_}/share/bash-completion/bash_completion"); done
    for file_ in "${candidates_[@]}"; do
        [[ -f ${file_} ]] && { findBashCompletionRef="${file_}"; return 0; }
    done
    return 1
}

source "${rayvnUp}" 'rayvn/prompt'
main "$@"
rayvnTest_NoEchoOnExit=1 # the program goes on from here, so without the blank line added when one ends (see _onRayvnExit)
