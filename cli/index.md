---
layout: default
title: CLI Reference
nav_order: 2
---

# rayvn CLI

rayvn is the command-line tool for managing shared libraries and projects. It handles project scaffolding, testing, documentation, publishing, and more.

## Commands

| |                                                             |
|---|-------------------------------------------------------------|
| [**new**](#new) | Create a project, script, library, or test from a template. |
| [**projects**](#projects) | List rayvn projects.                                        |
| [**libraries**](#libraries) | List available libraries.                                   |
| [**functions**](#functions) | List public functions.                                      |
| [**test**](#test) | Run tests.                                                  |
| [**theme**](#theme) | Select a color theme.                                       |
| [**config**](#config) | Show or change rayvn's settings. |
| [**lint**](#lint) | Scan source files for requirement violations.               |
| [**collisions**](#collisions) | Check for namespace collisions.                             |
| [**dependencies**](#dependencies) | Verify external command dependencies are declared.          |
| [**index**](#index) | Generate function indexes for AI agent use.                 |
| [**docs**](#docs) | Audit or update function documentation.                     |
| [**pages**](#pages) | Generate, preview, and publish the GitHub Pages site.       |
| [**build**](#build) | Run nix build.                                              |
| [**release**](#release) | Create a versioned GitHub release.                          |
| [**register**](#register) | Stake a claim on a project name.                            |
| [**shell**](#shell) | Start a shell with rayvn and any specified libraries loaded. |
| [**args**](#args) | Regenerate the argument parser in a script from its spec. |
| [**screenshots**](#screenshots) | Update a project's terminal screenshots (SVG images of commands' output). |
{: .list-table}

## Usage

```
Create and manage rayvn projects, shared libraries, scripts and tests.

Usage: rayvn COMMAND [PROJECT] [PROJECT...] <options>

Commands

    new TYPE NAME    Create a project, library, script or test, or a file a dependency offers.
    projects         List rayvn projects.
    libraries        List libraries.
    functions        List functions.
    test             Run tests.
    shell            Start a shell with rayvn and any specified libraries loaded.
    theme            Select theme.
    config           Show or change rayvn's settings.
    args             Regenerate the argument parser in a script from its spec.
    lint             Scan source files for requirement violations.
    collisions       Check for namespace collisions within and across projects.
    dependencies     Scan source files and ensure dependency tracking is up to date.
    index            Generate function indexes for AI agent use.
    docs audit       Audit function documentation.
    docs update      Update function documentation.
    pages            Generate and preview project gh-pages site.
    screenshots      Update a project's terminal screenshots (SVG images of commands' output).
    build            Run nix build.
    release          Create a new release.
    register         Stake a claim on a project name, if available.

Use COMMAND --help for additional details. PROJECT defaults to the current directory's project
if within one, otherwise to the defaultProject setting (default: rayvn; see rayvn config). Set it
to none to require an explicit project name. Most commands accept multiple project names.

Options

    -v               Print the version.
    --version        Print the version and release date.
    -h, --help       Print this help message.

Debug Options

    --debug          Enable debug, write output to log file and show on exit.
    --debug-new      Enable debug, clear log file, write output to log file and show on exit.
    --debug-out      Enable debug, write output to the current terminal.
    --debug-tty TTY  Enable debug, write output to the specified TTY (e.g., /dev/ttys001).
    --debug-tty .    Enable debug, write output to the TTY path read from the '~/.debug.tty' file.

Environment Variables

    RAYVN_DEFAULT_PROJECT  The project a command uses outside a project directory when none is
                           named; none to require one. Overrides 'rayvn config defaultProject'.
    RAYVN_PROMPT_TIMEOUT   Seconds a prompt waits for a key press before it gives up. Overrides
                           'rayvn config promptTimeout'.
```

## Shell Completions

Bash completions for all commands, subcommands, flags, and project names are included.
Homebrew and Nix installs activate them automatically once
[bash-completion](https://github.com/scop/bash-completion) is configured in your shell.
If you cloned the repo, add to `~/.bash_profile`:

```bash
source /path/to/rayvn/completions/rayvn.bash
```

Project names are discovered dynamically by scanning `PATH` for `rayvn.pkg` files, so any
rayvn project in your `PATH` is completed automatically. The `functions` command also
completes `project/library` pairs on `/`.

## Command Reference

Most commands take project names, and default to the project of the current directory. The recordings below were made
in rayvn's directory, so they name no project.

### new

Create a new project, script, library, or test file from a template, or another kind of file that the current
project, or a project it depends on, offers.

```
rayvn new project|script|library|test|KIND NAME [--local]
```

`project`
: Creates a full project directory with `bin/`, `lib/`, `test/`, a `rayvn.pkg`, `flake.nix`,
  README, and Homebrew formula. Asks if you want to create a GitHub repo and clones it if so.

`script`
: Adds a new executable to the current project's `bin/` directory, pre-populated from the script template.

`library`
: Adds a new `.sh` file to the current project's `lib/` directory, pre-populated from the library template.

`test`
: Adds a new test file to the current project's `test/` directory, pre-populated from the test template.

`KIND`
: Adds a kind of file that the current project offers itself, or that a rayvn project in its `flake.nix`
  runtimeDeps offers, from its `etc/templates/KIND-template.sh`, with a test from its `KIND-test-template.sh` if it
  has one. A project can so use its own kinds, e.g. `rayvn new backup-source NAME` in valt. A kind with the name of
  one of rayvn's own, or that two of those projects offer, fails; an unknown TYPE lists the kinds there are.

`--local`
: Skip GitHub repo creation; initialize a local git repo only.

All generated files are automatically staged in git.

#### Offering a kind of file

A project offers a kind by adding a template to its `etc/templates/`. Its Homebrew formula and Nix flake must
install `etc/` too, as valt's do; those made by `rayvn new project` install only `bin/`, `lib/` and `rayvn.pkg`, so
add it to them. The template says where to create the file, relative to the project root, in a `# rayvn:new PATH`
line, which is left out of the file; PATH can use `${newName}`, and no other variable. In the rest of the template,
these are replaced:

| Variable | Is |
|---|---|
| `${newName}`, `${newNameInitialCap}` | NAME, e.g. `foo` and `Foo` |
| `${projectName}`, `${quotedName}` | the project the file is created in, e.g. `myproj` and `'myproj'` |
| `${libraryName}`, `${libraryNameInitialCap}` | the file's name without its extension, e.g. `widget-foo` |
| `${qualifiedName}` | e.g. `'myproj/widget-foo'`, for `require` |

In a test template, the library variables are those of the file it tests. For example, `widget-template.sh`:

```bash
#!/usr/bin/env bash
# rayvn:new lib/widget-${newName}.sh

# A widget. Use via: require ${qualifiedName}

widget${newNameInitialCap}Open() { ...; }
```

A file created in `bin/` or `test/` is made executable.

<!-- record id="new"
     prompt="[rayvn]$ "
     pre="rm -rf /tmp/foo 2> /dev/null"
     cmd="cd /tmp" 
     cmd="rayvn new project foo"
     cmd="eza --tree foo" 
     cmd="cd foo"
     cmd="rayvn new library bar" 
     cmd="rayvn new test bar" 
     cmd="eza --tree" 
     post="rm -rf /tmp/foo" 
-->
{% include asciinema.html id="new" src="/assets/casts/new.cast" autoplay=false %} <!-- scrollable="500px" -->

### projects

```
List the rayvn projects found from the PATH, with their versions and roots. They may be checked out
or installed.

Usage: rayvn projects [PROJECT...]

    PROJECT...  Project names (default: all of them).
    -h, --help  Print this help message.
```

### libraries

List the available libraries for one or more projects.

```
rayvn libraries [PROJECT] [PROJECT...]
```

Prints each library in `project/library` format, grouped by project. Useful for quickly seeing
what's available to `source rayvn.up` or `require`.

<!-- record id="libraries" pre="cd ~/dev/rayvn" cmd="rayvn libraries" -->
{% include asciinema.html id="libraries" src="/assets/casts/libraries.cast" autoplay=false %}


### functions

List the public functions defined in each library of one or more projects.

```
rayvn functions [PROJECT/LIBRARY | PROJECT... [LIBRARY]] [--all]
```

By default shows only public functions (those not prefixed with `_`). Pass `--all` to also show
private `_functions`. Specify a qualified library name (e.g. `rayvn/core`) to list functions for
a single library. For full documentation including signatures and descriptions, see the
[API Reference]({{ site.baseurl }}/api) or use `rayvn index` to generate machine-readable indexes.

<!-- record id="functions" pre="cd ~/dev/rayvn" cmd="rayvn functions prompt terminal" -->
{% include asciinema.html id="functions" src="/assets/casts/functions.cast" autoplay=false %}

### test

Run tests for one or more projects. Test files live in each project's `test/` directory and are
discovered automatically.

```
rayvn test [PROJECT...] [TEST-NAME...] [-TEST-NAME...] [--nix | --all] [--timeout MINUTES]
```

Without arguments, tests the current directory's project (or rayvn itself if not in a project).
Pass one or more TEST-NAME values to run only matching test files, or put a `-` before one to exclude those that match. Use `--nix` to run tests inside
a nix develop shell. Use `--all` to run tests locally and then again inside nix. A test file that runs longer than `--timeout` minutes (default: 25) is stopped, and fails as timed out.

Tests run in parallel:

<!-- record id="test" pre="cd ~/dev/rayvn" cmd="rayvn test" -->
{% include asciinema.html id="test" src="/assets/casts/test.cast" autoplay=false %}

When using `--nix` or `--all` the nix tests are blocked until the build completes:

<!-- record id="test-all" pre="cd ~/dev/rayvn" cmd="rayvn test --all" -->
{% include asciinema.html id="test-all" src="/assets/casts/test-all.cast" autoplay=false %}


### theme

Interactive prompt to choose between available themes. Use `--show` to see the current theme.

```
rayvn theme [--show]
```

**note**: *colors in the asciinema cast below render differently here than in a terminal.*

<!-- record id="theme" pre="cd ~/dev/rayvn" cmd="rayvn theme" -->
{% include asciinema.html id="theme" src="/assets/casts/theme.cast" autoplay=false %}


### config

```
Show rayvn's settings, kept in ~/.config/rayvn/rayvn.conf, or change one. An environment variable
named for a setting overrides it.

Usage: rayvn config [ARGS...] [--edit] [--path] [--unset]

    ARGS...     A setting's NAME, to output its value, or NAME VALUE... to save it (several, for a
                list). Put '--' first if a VALUE starts with '-'.
    --unset     Remove the value of the setting NAME, so that its default applies.
    --path      Output the config file's path.
    --edit      Open the config file in your editor ($VISUAL, else $EDITOR, else vi), adding a
                comment describing each setting that has none.
    -h, --help  Print this help message.
```

### lint

Scan project source files for violations of rayvn's bash requirements.

```
rayvn lint [PROJECT...] [--fix] [--ask]
```

`--fix`
: Auto-fix all violations that can be corrected automatically.

`--ask`
: Interactively prompt whether to fix each file with violations.

To lint only some files of a project, name them as `PROJECT/NAME`, or `NAME` alone in the current directory's
project, where NAME is a library (`rayvn/core`), else a script in `bin` (`wardn/wardn`), else a test
(`rayvn/test-lint`).

The old `$( cmd )` and backtick command substitutions are fixed only when that is safe: `${ cmd; }` runs the command
in the current shell rather than a subshell, so one that changes the shell's state (e.g. `cd`, `exit`, an assignment)
is left for you to change by hand. The `${ cmd; }` syntax is significantly more efficient.

<!-- record id="lint" pre="cd ~/dev/rayvn" cmd="rayvn lint" -->
{% include asciinema.html id="lint" src="/assets/casts/lint.cast" autoplay=false %}


### collisions

Check for namespace collisions within and across projects.

```
rayvn collisions [PROJECT...]
```

<!-- record id="collisions" pre="cd ~/dev/rayvn" cmd="rayvn collisions" -->
{% include asciinema.html id="collisions" src="/assets/casts/collisions.cast" autoplay=false %}

### dependencies

Scan source files for external command dependencies and verify they are declared in `flake.nix` runtimeDeps.

```
rayvn dependencies [--fix] [PROJECT...]
```

rayvn finds commands used in `bin/` and `lib/` files, confirms each is an actual external binary
(not a shell function), maps it to a Nix package name via `rayvn.pkg`, and verifies all are
declared in `flake.nix` runtimeDeps. Run this after adding new external tool usage to keep the Nix
build reproducible. Also updates npm dependencies if the project uses Node.

`--fix`
: Add missing dependencies to `flake.nix`, and replace `awk` with `gawk` and `sed` with `gsed` in source files for
  portability.

<!-- record id="dependencies" pre="cd ~/dev/rayvn" cmd="rayvn dependencies" -->
{% include asciinema.html id="dependencies" src="/assets/casts/dependencies.cast" autoplay=false %}

### index

Generate verbose and compact function indexes used by AI agents (e.g. Claude Code).

```
rayvn index [PROJECT...] [--claude] [-o FILE] [-c FILE] [--no-compact] [--no-hash] [--hash-file FILE]
```

Produces two outputs:

**verbose index** (`~/.config/rayvn/rayvn-functions.md`)
: full documentation for every public function across all detected rayvn projects, including
  signatures, descriptions, and argument docs.

**compact index** (`~/.config/rayvn/rayvn-functions-compact.txt`)
: one-liner per function, used as quick-reference context in AI sessions.

Run after adding or modifying library functions to keep the indexes current. The `--no-hash` flag
skips change tracking; `--hash-file` overrides the default hash storage path. With `--claude`, it only
updates the rayvn guide for Claude Code (`~/.config/rayvn/claude-rayvn.md`), which is fast.

<!-- record id="index" pre="cd ~/dev/rayvn" cmd="rayvn index" -->
{% include asciinema.html id="index" src="/assets/casts/index.cast" autoplay=false %}

### docs

Audit or update function documentation comments using the Claude API.

```
rayvn docs audit | update [PROJECT...] [OPTIONS]
```

Each PROJECT may also name a single library, as `PROJECT/LIBRARY` (e.g. `rayvn/core`), or as `LIBRARY` alone
in the current directory's project.

**`audit`** reports missing/stale doc comments:

```
rayvn docs audit [PROJECT...] [--release]
```

`--release`
: exit 1 if any public functions are missing doc comments. Suitable for use in CI.

<!-- record id="docs-audit" pre="cd ~/dev/rayvn" cmd="rayvn docs audit" -->
{% include asciinema.html id="docs-audit" src="/assets/casts/docs-audit.cast" autoplay=false %}


**`update`** generates or fixes doc comments via the Claude API:

```
rayvn docs update [PROJECT...] [--dry-run] [--regen] [--missing-only|--stale-only]
                  [--since DUR] [--delay N]
```

`--dry-run`
: print proposed docs without writing any changes.

`--regen`
: regenerate docs for all public functions, not just missing/stale.

`--missing-only`
: only process functions missing a doc comment.

`--stale-only`
: only process functions with potentially stale docs.

`--since DURATION`
: skip functions updated within this duration (e.g. `30m`, `2h`, `1d`).

`--delay SECS`
: seconds to sleep between API calls to avoid rate limits (default: 5).


### pages

Generate, preview, and publish the project's GitHub Pages documentation site. Like this one.

```
rayvn pages [PROJECT...] [--dir DIR] [--setup | --record [ID...] | --publish | --view [--port PORT]]
```

PROJECT defaults to the current directory's project. Only one may be specified, except with `--view`.

`--setup`
: first-time setup: create `gh-pages` branch, worktree, and workflow. After setup, enable
  GitHub Pages in the repo settings (Source: GitHub Actions).

`--record [ID...]`
: re-record asciinema casts. Optionally filter by cast ID(s).

`--publish`
: generate pages, then commit and push to `gh-pages`. The GitHub Actions workflow deploys
  automatically on push.

`--view`
: generate pages, then serve locally with Jekyll at `http://localhost:4000` for live preview
  before publishing. With several projects, e.g. `rayvn pages rayvn valt wardn --view`, their sites are served
  together, as rayvn.ink serves them: each at `/PROJECT/` on one server, so that links between them work, with a page
  at `/` linking to each. Each site is rebuilt when its files change; refresh the browser to see the changes.

`--port PORT`
: the port to serve on with `--view` (default: 4000).

`--dir DIR`
: output directory (default: project's configured worktree).

*(no flag)*
: generate pages in the worktree without committing or serving.

Record markup — a `<!-- record -->` comment paired with an include tag in any pages markdown file:

{% raw %}
```
<!-- record id="NAME" cmd="COMMAND" [cmd="COMMAND" ...] [pre="CMD"] [post="CMD"] [prompt="PS1"]
             [env="NAME=VALUE" ...] [type="TEXT" ...] [keys="KEYS"] -->
{% include asciinema.html id="NAME" src="..." %}
```
{% endraw %}

`cmd=` is repeatable; commands are recorded sequentially. `pre=`/`post=` run before/after
recording but are not captured. `prompt=` sets the shell prompt (PS1) shown during recording.
`env=` sets an environment variable for the recorded commands only, e.g. `HOME=/tmp/demo` to record with a demo home
directory, and is repeatable.

To record an interactive command, give it a single `cmd=`. Each `type=` is a line typed into it, a character at a
time, once its output pauses (e.g. at a shell's prompt), followed by enter; the last line should end it (e.g. `exit`).
A `type=` made only of keys in braces, e.g. `{right} {enter}`, presses them instead, e.g. to
answer a prompt along the way. `keys=` instead presses keys in it, e.g. to answer a prompt: `up`, `down`, `left`, `right`, `enter` or `esc`, space
separated. Attribute values cannot contain double quotes: use single quotes inside them.

<!-- record id="pages" pre="cd ~/dev/rayvn" cmd="rayvn pages" -->
{% include asciinema.html id="pages" src="/assets/casts/pages.cast" autoplay=false %}


### build

Run nix build for one or more projects.

```
rayvn build [PROJECT...]
```

Each project must have a `flake.nix`. Failure here typically means a missing dependency in
`flake.nix` — run `rayvn dependencies --fix` to sync them.

<!-- record id="build" pre="cd ~/dev/rayvn" cmd="rayvn build" -->
{% include asciinema.html id="build" src="/assets/casts/build.cast" autoplay=false %}

### release

Create a versioned GitHub release for the current directory's project, from its default branch.

```
rayvn release VERSION [--notes FILE] [--yes]
```

VERSION is e.g. `1.2.3`, or `2.0.0-rc.1` for a pre-release, which is not published to Homebrew. It must be greater than
the current version. If a release of it was interrupted, running it again continues it.

Each release but a pre-release also moves the repo's `release` branch, creating it the first time, so that
`nix profile add github:OWNER/PROJECT/release` installs the latest release.

> For now, this works only for rayvn's own projects: it needs a checkout of rayvn, and write access to the rayvn-central
> Homebrew tap.

The GitHub repository is derived from the git `origin` remote, and confirmed before releasing. Requires `gh` (GitHub
CLI) to be authenticated. If git has a signing key (`user.signingKey`), the release's tag is signed.

`--notes`, `-n`
: a file with the release's notes, as Markdown (default: a line saying only that it has improvements and fixes).

`--yes`
: answer yes to the questions (release, push), e.g. to run without a terminal. An existing GitHub release of the version
  from another commit is then not deleted, but stops the release.

### register

Stake a claim on a project name on rayvn central.

```
rayvn register NAME
```

Must be run from the root of the project's git repo, whose `origin` must be on GitHub. NAME must match `projectName` in
`rayvn.pkg`, whose `projectDescription` must be filled in. This opens a public issue with both and the repo's URL.

### args

```
Regenerate the parser block in SCRIPT from its spec. With --check, report whether the committed
block is stale, without modifying the file.

Usage: rayvn args SCRIPT [--check]

    SCRIPT      Path to the script to update, or a bare executable name (e.g. 'rayvn'); must contain
                a rayvn:args or rayvn:cli annotation.
    --check     Report drift without updating the file.
    -h, --help  Print this help message.

Annotation formats:

    # rayvn:args specVar [funcName]   → parse${funcName^}Args()
    # rayvn:cli  specVar              → parseCommand() + per-command parsers

The spec variable must be defined at global scope (not inside a function).
```

### screenshots

```
Update the terminal screenshots a project declares in its rayvn.pkg. They are SVG images of
commands' output, with the colors and styles a terminal shows, e.g. for a README (see Declaring
screenshots in rayvn/screenshot). Each is written only if it changed. 'rayvn pages' updates them
too, and copies them to the site's assets/images.

Usage: rayvn screenshots [PROJECT...]

    PROJECT...  Project names (default: current project).
    -h, --help  Print this help message.
```

### shell

```
Start a bash shell with rayvn loaded, and any libraries named. It is a child of your shell, so that
a fail (or exit) returns you to yours, saying why. In it, ctrl-c cancels the command line, and the
prompt starts with rayvn. (If you instead source rayvn.up into your own shell, ctrl-c still just
cancels the command line, but a fail exits it.)

Usage: rayvn shell [LIBRARY...] [-k] [-T] [-t]

    LIBRARY...       Libraries to load, as PROJECT/LIBRARY (e.g. valt/keys); rayvn/core is always
                     loaded.
    -t, --tty        Make this terminal the debug terminal: write its tty to ~/.debug.tty, so that
                     the debug output of a script run with '--debug-tty .' appears here.
    -T, --temp-home  Use a new, empty home directory (HOME and the XDG directories), e.g. to try a
                     program as a new user would, without touching your own config. Your ~/.bashrc
                     still runs first, with your own home, and your rayvn theme is copied. It is
                     deleted when the shell ends.
    -k, --keep-home  Use a temporary home as --temp-home does, but keep it when the shell ends, and
                     say where it is.
    -h, --help       Print this help message.
```

With `--tty`, the rayvn shell is also where debug output goes. It writes its terminal's tty to `~/.debug.tty`, and a
script run in another terminal with `--debug-tty .` sends its [debug output](https://github.com/phoggy/rayvn#debugging-rayvn-applications)
there. You can then try the script's functions in the same terminal where you read its debug output:

```bash
# Terminal 1: a rayvn shell, which also shows debug output
rayvn shell --tty valt/keys

# Terminal 2: run the script, sending its debug output to terminal 1
valt --debug-tty . ...
```

<!-- record id="shell"
     prompt="~$ "
     env="HOME=/tmp/rayvn-demo"
     pre="rm -rf /tmp/rayvn-demo; mkdir -p /tmp/rayvn-demo/.config/rayvn && cp ~/.config/rayvn/current.theme /tmp/rayvn-demo/.config/rayvn && printf 'PS1=\x27\\W\\$ \x27\n' > /tmp/rayvn-demo/.bashrc && cd /tmp/rayvn-demo"
     post="rm -rf /tmp/rayvn-demo"
     cmd="rayvn shell"
     type="show 'Saved' bold 'report.txt' 'to' path ${HOME}/Documents"
     type="rayvn functions prompt"
     type="require 'rayvn/prompt'"
     type="confirm 'Keep report?' yes no answer"
     type="{right} {enter}"
     type="(( answer )) && show 'Deleted' bold 'report.txt'"
     type="fail 'Something went wrong'"
-->
{% include asciinema.html id="shell" src="/assets/casts/shell.cast" autoplay=false %}
