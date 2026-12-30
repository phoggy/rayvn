<picture>
  <source media="(prefers-color-scheme: dark)" srcset="etc/rayvn-logo-dark.webp">
  <img src="etc/rayvn-logo-light.webp" alt="rayvn" width="183">
</picture>

<br><br>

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
  `rayvn/prompt` for `request`, which asks for the name if none was given. `rayvn/core`, with `show` for styled text
  output, is always loaded.
- All functions are defined before `source rayvn.up` so the file is fully parsed before `main` runs.

## Installation

rayvn can be installed with [Homebrew](https://brew.sh) or [Nix](https://nixos.org/): see
[Install with Homebrew](#install-with-homebrew) or [Install with Nix](#install-with-nix) below.

## Trying rayvn functions

The quickest way to experiment with rayvn functions is a rayvn shell: a bash shell, started from yours, with rayvn and
any libraries you name already loaded (`rayvn/core` always is):

```bash
rayvn shell rayvn/prompt
```

Call functions at its prompt to see what they do. Its prompt and the terminal's title start with `rayvn`. Functions such
as `fail` exit, so one that fails ends the rayvn shell rather than yours, and you are back in your own shell, told why;
`exit` or ctrl-d leaves it too.

To try a program as a new user would, without touching your own config, give the shell a temporary home with
`--temp-home` (`-T`): a new, empty `HOME`, with the XDG directories in it, deleted when the shell ends. Use `--keep-home`
(`-k`) instead to keep it afterwards, e.g. to look at what the program wrote; the shell says where it is.

Use `rayvn functions <library>` to list functions in a library. The unqualified name is ok here, so
`rayvn functions prompt` works.

See it in action on the [CLI page](https://rayvn.ink/rayvn/cli/#shell).

## Developing With rayvn

rayvn provides two tools for working with projects:

- **[CLI](https://rayvn.ink/rayvn/cli)** — scaffolding, testing, linting, releasing, and more.
- **[API](https://rayvn.ink/rayvn/api)** — shared libraries your scripts can `require`.

> **Note:** the `rayvn build`, `rayvn test --nix`, and `rayvn release` CLI commands require Nix. See [Installing Nix](#installing-nix).
> For now, `rayvn release` works only for rayvn's own projects: it needs a checkout of rayvn, and write access to the
> rayvn-central Homebrew tap.

### Creating a project

`cd` to the desired parent directory, then:

```bash
rayvn new project myproject          # creates the project and a GitHub repo (after prompt)
rayvn new project myproject --local  # local git repo only, no GitHub
```

From within the project, scaffold new components:

```bash
rayvn new script my-script    # adds bin/my-script
rayvn new library my-lib      # adds lib/my-lib.sh
rayvn new test my-test        # adds test/test-my-test.sh
```

A rayvn project your project depends on (in its `flake.nix` runtimeDeps) can offer other kinds of file to create:
each of its `etc/templates/KIND-template.sh` adds `rayvn new KIND NAME`, with a test from `KIND-test-template.sh`
if there is one. See [new](https://rayvn.ink/rayvn/cli/#new) for how to write one.

All generated files are automatically staged in git.

A script made with `rayvn new script` also takes the standard options for help, version and debug output. Here is
the [First Look](#first-look) script as one, in a project's `bin/greet`:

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

![The help output of greet --help: usage, options, debug options and environment variables](etc/greet-help.svg)

- `showCommonOptions` prints the standard options: version, help and debug, and the environment variables of the
  libraries loaded (here `RAYVN_PROMPT_TIMEOUT`, from `rayvn/prompt`).
- `setDebug` handles the `--debug` options, and `debug` writes only when one is given: `greet alex --debug-out` shows
  `name: 'alex'` in the terminal, and `greet alex --debug` writes it to a log, shown on exit (see
  [Debugging rayvn applications](#debugging-rayvn-applications)).
- `projectVersion greet` prints the version from the project's `rayvn.pkg`.

## Using rayvn within scripts

All rayvn scripts use `#!/usr/bin/env rayvn-bash` as their shebang. `rayvn-bash` is a POSIX sh
wrapper that locates a suitable bash 5.3+ on the system (checking common locations and `PATH`,
with caching), then re-execs the script with it. This ensures scripts always run under the correct
bash version regardless of what `/bin/bash` or the shell's `PATH` provides.

The following line in your script will activate rayvn:
```bash
source rayvn.up
```

After that line executes, your script now has a `require` function which can then be used to load any installed shared library.
The `rayvn/core` library is loaded by default. For convenience, `rayvn.up` accepts a list of library names to immediately `require`:
```bash
source rayvn.up 'rayvn/prompt'
```

`rayvn.up` automatically detects other rayvn projects via `PATH`, so:

```bash
source rayvn.up 'valt/archive'

```
works if the `valt` project is in `PATH`. If a project is not in `PATH`, it can be added explicitly:

```bash
source rayvn.up 'myproject/mylibrary' --add myproject=/path/to/project
```

The `require` function can be called lazily, e.g. within a function.

Calling `require` multiple times for the same library will only load it on the first call, subsequent calls will just count the request.

To see public functions across all rayvn libraries, or in a specific one:
```bash
rayvn functions rayvn             # all libraries in the rayvn project
rayvn functions rayvn/core        # only rayvn/core
rayvn functions rayvn/core --all  # include private functions
```

Private functions have an underscore prefix and are **always** *subject to change*.

## Namespaces

Bash has a flat namespace: all functions and global variables from loaded libraries share the same scope. Potential collisions can
be managed via a mandatory prefix (e.g. `rayvn::`), but this adds development friction and is really only warranted when
wider adoption is expected.

For now, rayvn takes a best-effort approach:

- **Naming conventions**: Public functions use descriptive, naturally-scoped names (e.g. `addSpinner`, `cursorTo`). Private functions and variables are prefixed with `_` and are always subject to change.
- **Runtime enforcement**: `rayvn.up` marks all library functions readonly after loading, so a collision causes a hard error rather than a silent clobber, naming the conflicting libraries. This catches function collisions between libraries as they are loaded, but does not cover global variables.
- **Static analysis**: `rayvn collisions` scans locally-installed project libraries for function and global variable name collisions. It only sees whatever versions happen to be installed, so it is a development-time sanity check rather than a guarantee.
- **Escape hatches**: A declaration can be annotated with `# namespace-ok` to suppress a specific collision report, or a block can be wrapped in `# namespace-skip-start` / `# namespace-skip-end`.

If wider adoption does occur, a future (breaking) release may introduce mandatory function and global variable prefixes.

## Debugging rayvn applications

All rayvn applications support debug options via the `rayvn/debug` library. Use debug functions to generate diagnostic output that can be sent to a log file or separate terminal.

### Debug Options

```
--debug                   Enable debug logging, show log on exit
--debug-new               Enable debug logging with cleared log file, show log on exit
--debug-out               Send debug output to current terminal (uses tty)
--debug-tty /dev/ttys001  Send debug output to specific terminal device
--debug-tty .             Read tty path from ~/.debug.tty file
```

### Using Debug Functions

The debug options are processed by the `setDebug` function in `rayvn/core`. You can then use e.g.:

```bash
debug "processing item ${i} of ${total}"
debugVars myVar myArray myMap
debugTraceOn # set -x directed to debug output
cmd1
cmd2
debugTraceOff # set +x
```

Debug output is only generated when debug mode is enabled via the command-line options.

### Example

Direct TTY specification:
```bash
# Terminal 1: Find your TTY
$ tty
/dev/ttys001

# Terminal 2: Run your script with debug output to Terminal 1
$ my-rayvn-app --debug-tty /dev/ttys001
```

Using .debug.tty file:
```bash
# Terminal 1: Write your tty to the file (or start a rayvn shell with: rayvn shell --tty)
$ tty > ~/.debug.tty

# Terminal 2: Run your script
$ my-rayvn-app --debug-tty .
```

## API/CLI Documentation

See [rayvn.ink](https://rayvn.ink/rayvn/)

## IDE Configuration

### IntelliJ IDEA

The [BashSupport Pro](https://plugins.jetbrains.com/plugin/13841-bashsupport-pro) plugin is strongly
recommended — it provides full bash language support including syntax highlighting, code completion,
refactoring, and ShellCheck integration. It is far superior to the built-in shell script support.

After installing BashSupport Pro, register `rayvn-bash` as a recognized hashbang:

**Settings → Editor → File Types → Shell Script → Hashbangs** → add `rayvn-bash`

Then configure shared library sources and usage using your rayvn install location:

**Settings → Languages & Frameworks → BashSupport Pro → Shell Script Libraries**

- In **Library Sources**, add the `rayvn/lib` directory.
- In **Library Usage**, add the `rayvn/bin` and `rayvn/test` directories.

Do the same for any other rayvn projects you create or install.


### VS Code

VS Code doesn't support custom hashbang registration, but you can associate extensionless files in `bin/`
directories with the Shell Script language by adding this to your `settings.json`
(**File → Preferences → Settings → Open Settings JSON**):

```json
{
    "files.associations": {
        "*/bin/*": "shellscript"
    }
}
```

For linting, install the [ShellCheck extension](https://marketplace.visualstudio.com/items?itemName=timonwong.shellcheck). It will use the `#!/usr/bin/env rayvn-bash` shebang to infer bash dialect automatically once the file is recognized as a shell script.

## Install with Homebrew

If you don't have Homebrew yet, install it first (see [Installing Homebrew](#installing-homebrew)), then:

```bash
brew tap rayvn-central/tap
brew trust --tap rayvn-central/tap
brew install rayvn
```

Homebrew installs formulae from taps other than its own only once you trust them, hence `brew trust`. Homebrew
installs rayvn's dependencies with it.

To upgrade to the latest version:

```bash
brew upgrade rayvn
```

### Installing Homebrew

**Mac and Linux:**

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

On a Mac, this also installs Apple's Command Line Tools if they are missing; or download and run the `.pkg` installer
from [Homebrew's latest release](https://github.com/Homebrew/brew/releases/latest) instead. On Linux, first install the
tools it needs, e.g. on Debian or Ubuntu: `sudo apt-get install build-essential procps curl file git`.

**Windows:** Homebrew runs in Windows' own Linux environment, WSL. In PowerShell as administrator, run `wsl --install`,
restart, open Ubuntu from the Start menu, and follow the Linux step above inside it (see
[Install WSL](https://learn.microsoft.com/windows/wsl/install)). Windows files are under `/mnt/c` there.

When it finishes, the installer shows **Next steps**: run the commands it gives to add `brew` to your PATH, then open a
new terminal before continuing.

To remove Homebrew later, see [How do I uninstall Homebrew?](https://docs.brew.sh/FAQ#how-do-i-uninstall-homebrew).

## Install with Nix

If you don't have Nix yet, install it first (see [Installing Nix](#installing-nix)), then:

```bash
nix profile add github:phoggy/rayvn/release
```

This installs the latest release: `release` is a branch that each release moves. (Without `/release`, Nix installs
whatever is on the main branch, released or not.) To install a specific version instead, remove any other first:

```bash
nix profile remove rayvn
nix profile add github:phoggy/rayvn/v0.12.0
```

To upgrade to the latest version:

```bash
nix profile upgrade rayvn
```

To run without installing:

```bash
nix run github:phoggy/rayvn/release
```

All dependencies are declared in the `flake.nix` file in the `runtimeDeps` list. New dependencies must be added there.

### Installing Nix

**Mac with Apple silicon:** Download and run the [Determinate Nix installer](https://dtr.mn/determinate-nix).

**Mac x86:**

```bash
curl -L https://nixos.org/nix/install | sh
```

**Linux:**

```bash
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
```

**Windows:** Nix runs in Windows' own Linux environment, WSL. In PowerShell as administrator, run `wsl --install`,
restart, open Ubuntu from the Start menu, and follow the Linux step above inside it (see
[Install WSL](https://learn.microsoft.com/windows/wsl/install)). Windows files are under `/mnt/c` there.

All installers create a `/nix` volume and take a few minutes to complete. Answer yes to any prompts and allow any
system dialogs that pop up. Once complete, open a new terminal before continuing.

If you used the Mac x86 installer, enable flakes:

```bash
mkdir -p ~/.config/nix
echo 'experimental-features = nix-command flakes' >> ~/.config/nix/nix.conf
```

To remove Nix later: after the Determinate installer, run `/nix/nix-installer uninstall`; after the Mac x86 one, see
[Uninstalling Nix](https://nix.dev/manual/nix/latest/installation/uninstall).

## Upgrading from 0.10

Programs written for rayvn 0.10 may need these changes to run with later versions:

- **Exit handlers run in a subshell,** so that one that fails does not stop the others. One that sets a variable for a
  later handler, closes a file descriptor or compares `BASHPID` needs `addExitHandler --main`.
- **Config files can set fewer names.** `sourceConfigFile` and `extractSafeStaticVars` skip, with a warning, a line that
  sets a name all in capitals (e.g. `BACKUP_DIR`, `DEBUG`), or one ending in `_` or `_proxy`, since those could change
  how other programs run. Use camelCase names.
- **Unknown options are refused.** A generated parser, and `parseArgsWithSpec`, no longer take a word that starts with `-`
  as a positional argument, unless it is `-` or a negative number, comes after `--`, or the spec ends in `-*`. A
  generated parser changes when you next run `rayvn args`.
- **Prompts read the terminal, never standard input,** so `echo y | program` does not answer them, and without a terminal
  they fail. In a test, replace the prompt function, or run the program in a pseudo-terminal, e.g. with `expect`.
- **`secretRetrieve` returns 1 if there is no such secret,** where it returned 0 and an empty line, so
  `value="${ secretRetrieve ...; }" || fail` now fails for a secret not stored yet.
- **Integers cannot start with a 0.** Options and arguments of type `int` refuse e.g. `030`, which bash's arithmetic would
  take as octal (24).

## Going Back or Uninstalling

To go back to an earlier version with Nix, see [Install with Nix](#install-with-nix); Homebrew has only the latest one.

To uninstall, on a Mac first run `rayvn-tmp uninstall` if you installed that, then `brew uninstall rayvn` or
`nix profile remove rayvn`. Your projects are not touched. What rayvn keeps for itself stays in `~/.config/rayvn` and
`~/.cache/rayvn`; delete those if you want nothing left, along with any lines for tab completion that you let it add to
your shell's start-up files.

## Reporting a Problem

Please open an issue at [github.com/phoggy/rayvn/issues](https://github.com/phoggy/rayvn/issues), saying:

- what `rayvn --version` shows, and whether you installed it with Homebrew or Nix;
- the system and its version, and the terminal you use;
- the command you ran, and all of its output.

**A security problem** should not be in a public issue: see [SECURITY.md](SECURITY.md) for how to report it privately.
[Reviews and known limits](https://rayvn.ink/valt/safety/reviews/) says how rayvn and valt were reviewed.

## Optional: RAM-backed Temp Storage

rayvn's secure temporary files (`makeSecureTempDir`) are kept in RAM-backed storage when possible, so that sensitive
files stay out of persistent storage entirely:

- **Linux:** `/dev/shm` is used automatically: nothing to configure, except in Docker, which gives a container only 64 MB
  of it: start the container with more, e.g. `docker run --shm-size 1g ...`.
- **macOS 10.15+:** a RAM disk is created each time one is needed, which takes about half a second. If one cannot be
  made, the disk is used. To avoid both, set up a tmpfs mount once, with `rayvn-tmp`:

```bash
rayvn-tmp status     # show current strategy and instructions
rayvn-tmp install    # install a LaunchDaemon to mount it at boot (requires sudo)
rayvn-tmp uninstall  # remove the LaunchDaemon (requires sudo)
```

Otherwise, a mode-600 temp directory on disk is used, and callers are told so, to warn or abort.

## Shell Completions

rayvn, and programs built with it that use its argument parser, such as valt, have tab completion for bash and zsh.
Homebrew installs both. With Nix, rayvn itself has only the bash one.

Your shell must have completion turned on. If a line for that is missing from your `~/.bash_profile`, `~/.bashrc` or
`~/.zshrc`, the first program built with rayvn that you run in a terminal shows you the lines and asks whether to add
them. It asks only once, and changes nothing unless you say yes. To be asked again, delete
`~/.config/rayvn/.completions-offered`. To undo it, delete the lines, which are marked "added by rayvn".

There is no offer if you have no `~/.zshrc` or `~/.bash_profile` yet. To turn completion on yourself:

- **zsh** (the default on macOS): add to `~/.zshrc`

  ```bash
  autoload -Uz compinit && compinit
  ```

  For programs installed with Nix, put this line before it:

  ```bash
  fpath=(~/.nix-profile/share/zsh/site-functions $fpath)
  ```

- **bash** 4.2 or later (macOS's own is older): set up [bash-completion](https://github.com/scop/bash-completion), as its
  instructions say. Homebrew installs it with rayvn; with Nix, install it with your package manager.

If you cloned the repo, add one of these too, after those lines:

```bash
source /path/to/rayvn/completions/rayvn.zsh     # in ~/.zshrc
source /path/to/rayvn/completions/rayvn.bash    # in ~/.bash_profile
```

Then open a new terminal.
