#compdef rayvn

# Generated zsh completion for the rayvn CLI — DO NOT EDIT.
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

_rayvn_projects() {
    local -a projects; projects=(${(f)"$(__rayvnCompletionProjects)"})
    _describe 'project' projects
}

_rayvn() {
    local curcontext="$curcontext" state line
    typeset -A opt_args

    _arguments -C \
        '1: :->command' \
        '*::arg:->args'

    case $state in
        command)
            local -a commands=(
                'args:Regenerate the parser block in SCRIPT from its spec, or with --check report'
                'build:Run nix build for one or more projects.'
                'collisions:Check for function and global variable name collisions across project libraries.'
                'config:Show rayvn'\''s settings, kept in ~/.config/rayvn/rayvn.conf, or change one. An environment variable named for a'
                'deps:Scan source files for external command dependencies and verify they are declared in flake.nix runtimeDeps. Reports'
                'dependencies:Scan source files for external command dependencies and verify they are declared in flake.nix runtimeDeps. Reports'
                'functions:List public functions for project libraries.'
                'index:Generate verbose and compact function indexes used by AI agents (e.g. Claude Code), and the rayvn guide for Claude Code.'
                'libraries:List all libraries for one or more projects.'
                'lint:Scan project source files for violations of rayvn'\''s bash requirements.'
                'new:Create a new project, library, script or test, or a kind of file the project or one it depends on offers, from a template.'
                'create:Create a new project, library, script or test, or a kind of file the project or one it depends on offers, from a template.'
                'pages:Generate and preview the project'\''s gh-pages site.'
                'projects:List the rayvn projects found from the PATH, checked out or installed, with their versions and roots.'
                'register:Stake a claim on a project name on rayvn central.'
                'release:Create a versioned GitHub release for the current directory'\''s project, from its default branch. The GitHub'
                'screenshots:Update the terminal screenshots a project declares in its rayvn.pkg: SVG images of commands'\'' output, with the'
                'shell:Start a bash shell with rayvn loaded, and any libraries named: a child of your shell, so that a fail (or exit)'
                'test:Run tests for one or more projects.'
                'theme:Interactively select a color theme for rayvn output or show the current theme.'
                'docs:'
            )
            _describe 'command' commands
            ;;
        args)
            case $words[1] in
                docs)
                    _arguments -C \
                        '1: :->subcommand' \
                        '*::arg:->args'
                    case $state in
                        subcommand)
                            local -a subcommands=(
                                'audit:Report missing/stale ◇ doc comments.'
                                'update:Generate or fix ◇ doc comments via Claude API.'
                            )
                            _describe 'subcommand' subcommands
                            ;;
                        args)
                            case $words[1] in
                                audit)
                                    _arguments \
                                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                                    '(--release)'--release'[Exit 1 if any public functions are missing ◇ doc comments.]' \
                                    '*:PROJECT...:_rayvn_projects'
                                    ;;
                                update)
                                    _arguments \
                                    '(--delay)'--delay'[Seconds to sleep between API calls to avoid rate limits.]:delay:' \
                                    '(--dry-run)'--dry-run'[Print each proposed change as a diff, without writing any changes.]' \
                                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                                    '(--missing-only)'--missing-only'[Only process functions missing a ◇ doc comment.]' \
                                    '(--regen)'--regen'[Regenerate docs for all public functions, not just missing/stale.]' \
                                    '(--since)'--since'[Skip functions updated within this duration (e.g. '\''30m'\'', '\''2h'\'', '\''1d'\'').]:since:' \
                                    '(--stale-only)'--stale-only'[Only process functions with potentially stale docs.]' \
                                    '(--yes -y)'{--yes,-y}'[Apply changes without asking. Otherwise, at a terminal, each change is shown as a diff to apply, skip or edit; without one, changes are applied, except those flagged as likely to have lost information.]' \
                                    '*:PROJECT...:_rayvn_projects'
                                    ;;
                            esac
                            ;;
                    esac
                    ;;
                args)
                    _arguments \
                    '(--check)'--check'[Report drift without updating the file.]' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '1:SCRIPT:_command_names -e'
                    ;;
                build)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                collisions)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                config)
                    _arguments \
                    '(--edit)'--edit'[Open the config file in your editor ($VISUAL, else $EDITOR, else vi), adding a comment describing each setting that has none.]' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--path)'--path'[Output the config file'\''s path.]' \
                    '(--unset)'--unset'[Remove the value of the setting NAME, so that its default applies.]' \
                    '*:ARGS...:'
                    ;;
                deps | dependencies)
                    _arguments \
                    '(--fix)'--fix'[Add missing dependencies to flake.nix, replace '\''awk'\'' with '\''gawk'\'' and '\''sed'\'' with '\''gsed'\'' in source files for portability, and apply project plugin fixes (e.g. valt'\''s node/package.json).]' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                functions)
                    _arguments \
                    '(--all)'--all'[Also list private (_-prefixed) functions.]' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:ARGS...:'
                    ;;
                index)
                    _arguments \
                    '(--claude)'--claude'[Only update the rayvn guide for Claude Code (~/.config/rayvn/claude-rayvn.md), which is fast. Run it after adding a project to PATH or upgrading rayvn.]' \
                    '(--compact -c)'{--compact,-c}'[Compact index output file (default: ~/.config/rayvn/rayvn-functions-compact.txt).]:compact:' \
                    '(--hash-file)'--hash-file'[Function hash file (default: ~/.config/rayvn/rayvn-function-hashes.txt).]:hash-file:' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--no-compact)'--no-compact'[Skip generating the compact index.]' \
                    '(--no-hash)'--no-hash'[Skip function hash tracking.]' \
                    '(--output -o)'{--output,-o}'[Verbose index output file (default: ~/.config/rayvn/rayvn-functions.md).]:output:' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                libraries)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                lint)
                    _arguments \
                    '(--fix --ask)'--ask'[Interactively prompt whether to fix each file with violations.]' \
                    '(--fix --ask)'--fix'[Auto-fix all violations that can be corrected automatically.]' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                new | create)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--local)'--local'[Skip GitHub repo creation; initialize a local git repo only.]' \
                    '1:TYPE:(project script library test)' \
                    '2:NAME:'
                    ;;
                pages)
                    _arguments \
                    '(--dir)'--dir'[Output directory (default: project'\''s configured worktree).]:dir:' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--no-open)'--no-open'[Do not open the site in your browser with --view.]' \
                    '(--port)'--port'[The port to serve on with --view (default: 4000).]:port:' \
                    '(--setup --record --publish --view)'--publish'[Generate pages, then commit and push to gh-pages.]' \
                    '(--setup --record --publish --view)'--record'[Re-record asciinema casts; optionally filter by cast ID(s), all if omitted.]:record:' \
                    '(--setup --record --publish --view)'--setup'[First-time setup: create gh-pages branch, worktree, and workflow.]' \
                    '(--setup --record --publish --view)'--view'[Generate pages, then serve them locally with Jekyll, showing changes to the site'\''s files as you save them.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                projects)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                register)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '1:NAME:'
                    ;;
                release)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--notes -n)'{--notes,-n}'[A file with the release'\''s notes, as Markdown (default: a line saying only that it has improvements and fixes).]:notes:_files' \
                    '(--yes -y)'{--yes,-y}'[Answer yes to the questions (release, push), e.g. to run without a terminal. An existing GitHub release of the version from another commit is then not deleted, but stops the release.]' \
                    '1:VERSION:'
                    ;;
                screenshots)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '*:PROJECT...:_rayvn_projects'
                    ;;
                shell)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--keep-home -k)'{--keep-home,-k}'[Use a temporary home as --temp-home does, but keep it when the shell ends, and say where it is.]' \
                    '(--temp-home -T)'{--temp-home,-T}'[Use a new, empty home directory (HOME and the XDG directories), e.g. to try a program as a new user would, without touching your own config. Your ~/.bashrc still runs first, with your own home, and your rayvn theme is copied. It is deleted when the shell ends.]' \
                    '(--tty -t)'{--tty,-t}'[Make this terminal the debug terminal: write its tty to ~/.debug.tty, so that the debug output of a script run with '\''--debug-tty .'\'' appears here.]' \
                    '*:LIBRARY...:'
                    ;;
                test)
                    _arguments \
                    '(--all)'--all'[Run tests locally and then again inside nix.]' \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--nix)'--nix'[Run tests inside a nix develop shell.]' \
                    '(--timeout -t)'{--timeout,-t}'[Minutes each test file may run before it is stopped and fails as timed out, e.g. if it waits on a prompt.]:timeout:' \
                    '*:ARGS...:'
                    ;;
                theme)
                    _arguments \
                    '(--help -h)'{--help,-h}'[Print this help message.]' \
                    '(--show)'--show'[Show current theme.]'
                    ;;
            esac
            ;;
    esac
}

(( $+functions[compdef] )) && compdef _rayvn rayvn
