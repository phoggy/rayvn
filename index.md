---
layout: home
title: Home
nav_order: 1
---

<img class="only-light" src="{{ '/assets/images/rayvn-logo.webp' | relative_url }}" alt="rayvn" width="183">
<img class="only-dark" src="{{ '/assets/images/rayvn-logo-dark.webp' | relative_url }}" alt="rayvn" width="183">
{: .page-logo}

rayvn is an SDK for bash 5.3+, enabling you to create and maintain bash programs the way you would in other
languages:

- use shared libraries, loaded with one line: built-in, your own or from other projects
- create projects, scripts, libraries and tests from templates
- run tests and lint
- try functions interactively in a [rayvn shell](#trying-rayvn-functions)
- generate and update function doc comments with Claude, and audit them for missing or stale ones
- generate documentation sites for GitHub Pages from doc comments, like those for [rayvn](https://rayvn.ink/rayvn/)
  and [valt](https://rayvn.ink/valt/)
- release to GitHub, Homebrew and Nix

rayvn also adds what larger programs need, and makes it easy to write polished, high-quality ones, with built-in
libraries for:

- styled output with color themes
- interactive prompts and spinners
- configuration files
- keychain secrets and OAuth
- secure (RAM-backed) temporary files
- error handling and debug tracing
- argument parsing for larger CLI programs (subcommands and many options), generated from a spec, with usage and
  shell completions

**Why bash?** It is used everywhere, is stable and small, and has been maintained and improved for decades. Programming
languages come and go, but bash is reliably available: programs written in it can be counted on to work far into the
future (an important design goal for secure archives and backups created by [valt](https://rayvn.ink/valt/)).

**Why bash 5.3?** This release added some important performance improvements, most notably the new command substitution
syntax `${ cmd; }`. The old syntax `$( cmd )` *always* creates a pipe and forks a subshell (the really expensive step)
while the new syntax does not: it runs builtins and functions in the current shell (so, unlike `$( )`, they can change
its state), only forking for external commands and pipelines. rayvn's `lint` command flags any uses of the old syntax,
and with `--fix` converts those where that is safe.

## First Look

A simple rayvn script:

```bash
#!/usr/bin/env rayvn-bash

usage() {
    show "Usage:" bold blue "${scriptName}" italic "[NAME]"
    bye "$@"
}

main() {
    init "$@"
    show primary "Hey ${name^}!"
}

init() {
    declare -g name
    while (( $# )); do
        case "$1" in
            -h | --help) usage ;;
            -* | --*) usage "unknown option: $1" ;;
            *) name="$1" ;;
        esac
        shift
    done
    [[ -n ${name} ]] || request "What's your name?" name || bye
}

source rayvn.up 'rayvn/prompt'
main "$@"
```

- `#!/usr/bin/env rayvn-bash` ensures bash 5.3+ if available, regardless of system defaults.
- `source rayvn.up 'rayvn/prompt'` bootstraps rayvn, sets `scriptName` and loads the libraries it names: here
  [rayvn/prompt](/rayvn/api/rayvn-prompt), for `request`, which asks for the name if none was given.
  [rayvn/core](/rayvn/api/rayvn-core), with `show` for styled text output, is always loaded.
- All functions are defined before `source rayvn.up` so the file is fully parsed before `main` runs.

## Tab Completion

The first program built with rayvn that you run in a terminal may offer to add a line or two to your shell's start-up files,
to turn on tab completion. It shows you the exact lines, changes nothing unless you say yes, and asks only once. See the
[README](https://github.com/phoggy/rayvn#shell-completions) for adding them yourself.

## Trying rayvn functions

The quickest way to experiment with rayvn functions is a rayvn shell: a bash shell, started from yours, with rayvn
and any libraries you name already loaded (`rayvn/core` always is):

```bash
rayvn shell rayvn/prompt
```

Call functions at its prompt to see what they do. Its prompt and the terminal's title start with `rayvn`. Functions such as `fail`
exit, so one that fails ends the rayvn shell rather than yours, and you are back in your own shell, told why; `exit` or ctrl-d
leaves it too.

Use `rayvn functions <library>` to list functions in a library. The unqualified name is ok here, so `rayvn functions prompt` works.

{% include asciinema.html id="shell" src="/assets/casts/shell.cast" autoplay=false %}

## A Project Script

A script made with `rayvn new script`, in a project (see
[Creating a project](https://github.com/phoggy/rayvn#creating-a-project)), also takes the standard options for
help, version and debug output. Here is the [First Look](#first-look) script as one, in a project's `bin/greet`:

```bash
#!/usr/bin/env rayvn-bash

usage() {
    show "Usage:" bold blue "${scriptName}" italic "[NAME]" "[OPTIONS]"
    showCommonOptions --header
    bye "$@"
}

main() {
    init "$@"
    show primary "Hey ${name^}!"
}

init() {
    declare -g name
    while (( $# )); do
        case "$1" in
            -h | --help) usage ;;
            -v) projectVersion greet; exit 0 ;;
            --version) projectVersion greet true; exit 0 ;;
            --debug*) setDebug "$@"; shift $? ;;
            -*) usage "unknown option: $1" ;;
            *) name="$1" ;;
        esac
        shift
    done
    [[ -n ${name} ]] || request "What's your name?" name || bye
    debug "name: '${name}'"
}

source rayvn.up 'rayvn/prompt'
main "$@"
```

`greet --help` shows:

![The help output of greet --help: usage, options, debug options and environment variables](/rayvn/assets/images/greet-help.svg)

- `showCommonOptions` prints the standard options: version, help and debug, and the environment variables of the
  libraries loaded (here `RAYVN_PROMPT_TIMEOUT`, from `rayvn/prompt`).
- `setDebug` handles the `--debug` options, and `debug` writes only when one is given: `greet alex --debug-out` shows
  `name: 'alex'` in the terminal, and `greet alex --debug` writes it to a log, shown on exit (see
  [Debugging rayvn applications](https://github.com/phoggy/rayvn#debugging-rayvn-applications)).
- `projectVersion greet` prints the version from the project's `rayvn.pkg`.

For installation, IDE setup, and development guidance, see the [README](https://github.com/phoggy/rayvn#readme).

## Libraries

### Scripting

| Library | Description |
|---|---|
| [rayvn/core](/rayvn/api/rayvn-core) | Core utilities, assertions and error handling. |
| [rayvn/debug](/rayvn/api/rayvn-debug) | Debug logging and tracing. |
| [rayvn/prompt](/rayvn/api/rayvn-prompt) | Interactive user prompts. |
| [rayvn/terminal](/rayvn/api/rayvn-terminal) | Cursor control and terminal output. |
| [rayvn/spinner](/rayvn/api/rayvn-spinner) | Terminal spinners. |
| [rayvn/secrets](/rayvn/api/rayvn-secrets) | System keychain credential storage. |
| [rayvn/oauth](/rayvn/api/rayvn-oauth) | OAuth authorization code flow. |
| [rayvn/theme](/rayvn/api/rayvn-theme) | Color themes. |
| [rayvn/config](/rayvn/api/rayvn-config) | Configuration file support. |
| [rayvn/process](/rayvn/api/rayvn-process) | Process management. |
| [rayvn/args](/rayvn/api/rayvn-args) | Spec-driven argument parsing, usage, and shell completion generation, for CLI programs with subcommands or many options. |

### Testing

| Library | Description |
|---|---|
| [rayvn/test](/rayvn/api/rayvn-test) | Test assertions. |

### Internals

These libraries implement rayvn's own commands, such as `rayvn lint` and `rayvn release`. They are documented for
working on rayvn itself: their functions are not meant to be called from your scripts, and may change in any release.

| Library | Description |
|---|---|
| [rayvn/test-harness](/rayvn/api/rayvn-test-harness) | Test runner. |
| [rayvn/release](/rayvn/api/rayvn-release) | GitHub release workflow. |
| [rayvn/central](/rayvn/api/rayvn-central) | Project registry. |
| [rayvn/dependencies](/rayvn/api/rayvn-dependencies) | Dependency checking and Homebrew formula generation. |
| [rayvn/function-docs](/rayvn/api/rayvn-function-docs) | Audit and update function doc comments. |
| [rayvn/index](/rayvn/api/rayvn-index) | Generate function indexes for AI agent use. |
| [rayvn/lint](/rayvn/api/rayvn-lint) | Bash requirement linting. |
| [rayvn/asciinema](/rayvn/api/rayvn-asciinema) | Asciinema cast recording and post-processing. |
| [rayvn/screenshot](/rayvn/api/rayvn-screenshot) | Terminal screenshots: command output, with its colors and styles, as SVG images. |
| [rayvn/typist](/rayvn/api/rayvn-typist) | Typing jitter model (log-normal distribution approximation). |
| [rayvn/namespace](/rayvn/api/rayvn-namespace) | Detect namespace collisions across registered rayvn project libraries. |
| [rayvn/claude](/rayvn/api/rayvn-claude) | The guide for Claude Code on working with rayvn projects. |

## Namespaces

Bash has no namespaces: the functions and global variables of every library you load share one scope. So public functions have
descriptive names, and private ones start with `_` and can change at any time. `rayvn.up` makes each library's functions
readonly once loaded, so if two libraries define the same one, loading stops with an error that names both. That doesn't cover
global variables, so when you write a library, run [`rayvn collisions`](/rayvn/cli/#collisions) to check for both kinds across
the projects you have installed. If rayvn becomes widely used, a future (breaking) release may require a prefix on all of these
names.

[More in the README](https://github.com/phoggy/rayvn#namespaces)

## Checking a Release

The tag of every release after 0.12.0 is signed. The fingerprint of the key is:

```
SHA256:ErAkumj15oZ7Fca6uchd7OIM7HN1SWI7o+wO7eCyxQA
```

See [SECURITY.md](https://github.com/phoggy/rayvn/blob/main/SECURITY.md#checking-who-made-a-release) for how to check a
release with it.

[Reviews and known limits](/valt/safety/reviews/) says how rayvn and valt were reviewed.

## Related Projects

- [valt](/valt) — public key encryption for files, archives and backups, e.g. of a Bitwarden vault, using age and
  minisign, with a printable paper key for recovery
