#!/usr/bin/env bash

# Generate rayvn library function indexes and Jekyll docs.
# Use via: require 'rayvn/index'
#@internal

# ◇ Generate verbose and optional compact function indexes for rayvn libraries.
#
# · USAGE
#
#   runIndex [-o FILE] [-c FILE] [--no-compact] [--no-hash] [--hash-file FILE]
#
#   -o, --output FILE (string)    Verbose index output file (default: ~/.config/rayvn/rayvn-functions.md).
#   -c, --compact FILE (string)   Compact index output file (default: ~/.config/rayvn/rayvn-functions-compact.txt).
#   --no-compact                  Skip generating the compact index.
#   --no-hash                     Skip function hash tracking.
#   --hash-file FILE (string)     Hash storage file (default: ~/.config/rayvn/rayvn-function-hashes.txt).
#
# · NOTES
#
#   Hash tracking reports the public functions that changed since the last index, those without docs, and those whose
#   docs may be stale: the body changed but the docs did not. Those are reported each time until their docs change.

runIndex() {
    _initIndex "$@"

    showHeader "Generating rayvn function index"

    local libFiles=()
    _collectLibFiles libFiles

    if (( ${#libFiles[@]} == 0 )); then
        fail "No library files found"
    fi

    show success "Found ${#libFiles[@]} library files"

    # Generate verbose index
    _generateIndex "${libFiles[@]}" > "${_idxOutputFile}"
    show success "Verbose index written to" path "${_idxOutputFile}"

    # Generate compact index if enabled
    if (( _idxGenerateCompact )); then
        _generateCompactIndex "${libFiles[@]}" > "${_idxCompactFile}"
        show success "Compact index written to" path "${_idxCompactFile}"
    fi

    # Check for changed functions and update hashes
    if (( _idxDoHash )); then
        _checkAndUpdateHashes "${libFiles[@]}"
        _keepStoredHashes "${_idxStaleDocs[@]}"
        _saveHashes
    fi
}

# ◇ Generate Jekyll pages for a single project's gh-pages site.
#
# · USAGE
#
#   runPages PROJECT [--dir DIR] [--setup | --record | --publish | --view [--port PORT] [--no-open]]
#
#   PROJECT (string)       The project to generate pages for (e.g. rayvn, valt).
#   --dir DIR (string)     Output directory (default: project's configured worktree).
#   --setup                First-time setup: create gh-pages branch, worktree, and workflow.
#   --record [ID...]       Re-record asciinema casts with cmd= attributes in markdown files; optional IDs filter to specific casts.
#   --publish              Commit and push changes to gh-pages after generating.
#   --view                 Serve pages locally with Jekyll after generating (mutually exclusive with --publish).
#   --port PORT (int)      The port to serve on with --view (default: 4000). To serve several projects' sites
#                          together, see viewSites.
#   --no-open              Do not open the site in the browser with --view.
#
#   The project's terminal screenshots, if its rayvn.pkg declares any, are updated first and copied to the site's
#   assets/images (see updateProjectScreenshots in rayvn/screenshot).
#   The project's pagesHook, if its rayvn.pkg sets one, is run after the docs are generated (see _runPagesHook).
#   Libraries named in its pagesExclude array, e.g. pagesExclude=('security-kit'), are left out of its pages (see
#   _excludePagesLibraries), e.g. until they work.

runPages() {
    local projectName="$1"
    [[ -n "${projectName}" ]] || fail "project name required"
    shift

    local dir=''
    local publish=0
    local record=0
    local setup=0
    local view=0
    local port=4000
    local open=1
    local userSpecifiedDir=0
    local -a recordIds=()
    local pushed=0

    while (( $# )); do
        case $1 in
            --dir)     shift; dir="$1"; userSpecifiedDir=1 ;;
            --publish) publish=1 ;;
            --record)
                record=1
                while [[ -n "${2:-}" && "${2:-}" != --* ]]; do
                    shift; recordIds+=("$1")
                done
                ;;
            --setup)   setup=1 ;;
            --view)    view=1 ;;
            --port)    shift; port="$1" ;;
            --no-open) open=0 ;;
            *)         fail "Unknown option: $1" ;;
        esac
        shift
    done

    (( publish && view )) && fail "--publish and --view are mutually exclusive"
    (( setup && publish )) && fail "--setup and --publish are mutually exclusive"
    (( setup && view )) && fail "--setup and --view are mutually exclusive"
    (( setup && record )) && fail "--setup and --record are mutually exclusive"

    local projectRoot="${_rayvnProjects[${projectName}::project]}"
    [[ -n "${projectRoot}" ]] || fail "unknown project: ${projectName}"

    if [[ -z "${dir}" ]]; then
        dir=${ _getDocsWorktree "${projectName}" "${projectRoot}"; }
        dir=${ realpath "${dir}" 2> /dev/null || echo "${dir}"; }
    fi

    if (( setup )); then
        assertGitRepo "${projectRoot}"
        _setupPages "${projectName}" "${projectRoot}" "${dir}"
        require 'rayvn/claude'
        updateClaudeGuide # it lists each project's pages worktree
        return
    fi

    if [[ ! -d "${dir}" ]]; then
        if (( ! userSpecifiedDir )); then
            fail "Pages not set up for ${projectName}." "Run:" blue "rayvn pages ${projectName} --setup" nl \
                 "   Default worktree:" path "${dir}" "— use --dir DIR for a different location."
        else
            fail "Pages not set up for ${projectName}." "Run:" blue "rayvn pages ${projectName} --setup" nl \
                 "   Worktree location:" path "${dir}"
        fi
    fi

    if (( record )); then
        (( terminalColorBits >= 24 )) || \
            show warning "Terminal does not support 24-bit color; recorded casts may use degraded colors."
        require 'rayvn/asciinema'
        _recordCasts "${dir}" "${recordIds[@]}"
    fi

    _ensurePagesFiles "${projectName}" "${projectRoot}" "${dir}" 0 # a publish commits them with the docs, below

    require 'rayvn/screenshot'
    updateProjectScreenshots "${projectRoot}" "${dir}/assets/images"

    local libFiles=()
    _collectLibFiles libFiles
    (( ${#libFiles[@]} )) || fail "no library files found"
    _excludePagesLibraries "${projectName}" "${projectRoot}" "${dir}" libFiles

    declare -g _idxDocsDir="${dir}"
    _generateDocs --project "${projectName}" "${libFiles[@]}"
    _runPagesHook "${projectName}" "${projectRoot}" "${dir}"

    if (( publish )); then
        assertGitRepo "${dir}"
        local changedFiles; changedFiles=${ git -C "${dir}" status --porcelain; }
        if [[ -n "${changedFiles}" ]]; then
            local message; message="Update docs ${ date '+%Y-%m-%d'; }"
            # The files every site shares (from rayvn's etc/pages) or its basics, e.g. after a change to rayvn's styles
            gawk '{ print $NF }' <<< "${changedFiles}" | grep -qE '^(\.github/|_includes/|_plugins/|_sass/|Gemfile|_config\.yml)' &&
                message+=" (and shared pages files)"
            git -C "${dir}" add -A || fail "git add failed"
            git -C "${dir}" commit -m "${message}" || fail "git commit failed"
            git -C "${dir}" push || fail "git push failed"
            pushed=1
            show success "${projectName} pages published"
        elif (( ! pushed )); then
            show success "${projectName} pages unchanged, nothing to push"
        fi
        if (( pushed )); then
            local remoteUrl ghRepo
            remoteUrl=${ git -C "${dir}" remote get-url origin 2> /dev/null; }
            if [[ "${remoteUrl}" =~ github\.com[:/]([^/]+)/([^/]+) ]]; then
                ghRepo="${BASH_REMATCH[1]}/${BASH_REMATCH[2]%.git}"
                show "Watching GitHub Pages deployment..."
                local runId='' attempt=0
                while [[ -z "${runId}" ]] && (( attempt++ < 15 )); do
                    sleep 2
                    runId=${ gh run list --repo "${ghRepo}" --workflow deploy-pages.yml \
                             --limit 1 --json databaseId,status \
                             --jq '.[] | select(.status != "completed") | .databaseId' 2> /dev/null; }
                done
                if [[ -n "${runId}" ]]; then
                    gh run watch "${runId}" --repo "${ghRepo}" --exit-status || \
                        fail "GitHub Pages deployment failed"
                else
                    show warning "Could not find active deployment run — check GitHub Actions manually"
                fi
            fi
        fi

    elif (( view )); then
        show bold "Starting Jekyll server in" path "${dir}"
        cd "${dir}" || fail "could not cd to" path "${dir}"
        require 'rayvn/dependencies'
        checkGemDependencies 'rayvn'
        bundle check 2> /dev/null || bundle install || fail "bundle install failed"

        # Jekyll tells the browser to reload through a port of its own, by default 35729, for a site at 4000

        local reloadPort=$(( port + 31729 ))
        local -a reloadArgs=()
        (( reloadPort <= 65535 )) && ! _portInUse "${reloadPort}" && reloadArgs=(--livereload --livereload-port "${reloadPort}")
        bundle exec jekyll serve --port "${port}" "${reloadArgs[@]}" > >(_showJekyllOutput ${#reloadArgs[@]} ${open})
    fi
}

# ◇ Generate the pages of several projects and serve them together, as rayvn.ink serves them: each project's site at
#   /PROJECT/ on one local server, so that links between the sites work, with an index page at / linking to each. Each
#   site is rebuilt when its files change (refresh the browser to see it). Runs until interrupted (ctrl-c).
#
# · USAGE
#
#   viewSites [--port PORT] [--no-open] PROJECT...
#
#   --port PORT (int)   The port to serve on (default: 4000).
#   --no-open           Do not open the index page in the browser.
#   PROJECT (string)    The projects whose sites to serve, each set up with 'rayvn pages PROJECT --setup'.

viewSites() {
    local port=4000 open=1
    while [[ $1 == --* ]]; do
        case $1 in
            --port)    port=$2; shift ;;
            --no-open) open=0 ;;
            *)         fail "Unknown option: $1" ;;
        esac
        shift
    done
    (( $# )) || fail "project names required"
    _portInUse "${port}" && fail "Port ${port} is in use, e.g. by another 'rayvn pages --view': stop it first."
    require 'rayvn/dependencies'
    checkGemDependencies 'rayvn'

    local serveDir; serveDir=${ makeTempDir sites-XXXXXX; }
    local project dir title description
    local -a dirs=() rows=() pids=()
    for project in "$@"; do
        runPages "${project}" || fail "could not generate the pages of ${project}"
        dir=${ _getDocsWorktree "${project}" "${_rayvnProjects[${project}::project]}"; }
        ( cd "${dir}" && { bundle check > /dev/null 2>&1 || bundle install; } ) || fail "bundle install failed in" path "${dir}"
        dirs+=("${dir}")
        title=${ gawk -F': *' '$1 == "title" { print $2; exit }' "${dir}/_config.yml"; }
        description=${ gawk -F': *' '$1 == "description" { sub(/^description: */, ""); print; exit }' "${dir}/_config.yml"; }
        rows+=("<li><a href=\"/${project}/\">${title:-${project}}</a><span>${description}</span></li>")
    done
    _writeSitesIndex "${serveDir}/index.html" "${rows[@]}"

    echo
    local i
    for (( i = 0; i < $#; i++ )); do
        project=${@:i + 1:1}
        ( cd "${dirs[i]}" && exec bundle exec jekyll build --watch --baseurl "/${project}" \
              --destination "${serveDir}/${project}" ) > "${serveDir}/${project}.log" 2>&1 &
        pids+=($!)
        show "Building" bold "${project}" "(log:" path "${serveDir}/${project}.log" glue ")"
    done
    addExitHandler "kill ${pids[*]} 2> /dev/null"

    local -i waited=0
    for (( i = 0; i < $#; i++ )); do # wait for each first build
        project=${@:i + 1:1}
        until grep -q 'Auto-regeneration: enabled' "${serveDir}/${project}.log" 2> /dev/null; do
            kill -0 "${pids[i]}" 2> /dev/null || fail "the build of ${project} failed: see" path "${serveDir}/${project}.log"
            (( waited++ < 600 )) || fail "the build of ${project} took too long: see" path "${serveDir}/${project}.log"
            sleep 0.5
        done
    done

    echo
    show "Serving" bold "$*" "at" url "http://127.0.0.1:${port}/" "(ctrl-c to stop)"
    _showViewHelp 0
    _writeSitesServer "${serveDir}/serve.rb"
    cd "${dirs[0]}" || fail # for its bundle, which has webrick
    if (( open )); then
        local opener
        _startOpening opener _openSiteWhenServed "${port}"
        addExitHandler "_stopOpening ${opener}"
    fi
    bundle exec ruby "${serveDir}/serve.rb" "${serveDir}" "${port}" 2> "${serveDir}/server.log"
}

# Shows the output of 'jekyll serve', read from stdin, as it comes: with the site's address highlighted, and once it is
# ready, how to see changes, when the site is also opened in the browser. Leaves out two lines that are of no use here. One
# suggests --incremental, which saves little, and leaves the menus of other pages out of date; the other is an address that
# only the browser uses. Args: reloads (see _showViewHelp) open (1 to open it)
_showJekyllOutput() {
    trap '' INT # ctrl-c is for Jekyll, whose last output must still be shown
    local line url='' opener=''
    while IFS= read -r line || [[ -n ${line} ]]; do
        case ${line} in
            *'Incremental build: disabled'* | *'LiveReload address:'*) ;;
            *'Server address: '*) url="http${line#*http}"; show "${line%%http*}" glue bold url "${url}" ;;
            *'Server running...'*)
                echo "${line}"; echo; _showViewHelp "$1"; echo
                (( $2 )) && [[ -n ${url} ]] && _startOpening opener _openSite "${url}"
                ;;
            *) echo "${line}" ;;
        esac
    done
    _stopOpening "${opener}"
}

# Runs a command that opens a site, in the background and in a process group of its own, so that it can be stopped with
# all it runs, e.g. while macOS asks for permission: a site must not be opened once its server has ended. Args: pidVar
# command...
_startOpening() {
    local -n openerRef_=$1; shift
    set -m
    "$@" < /dev/null &> /dev/null &
    openerRef_=$!
    set +m
}

# Args: pid (from _startOpening, or empty)
_stopOpening() {
    [[ -n $1 ]] && kill -- "-$1" 2> /dev/null
    return 0
}

# Opens a site once its server is listening. Args: port
_openSiteWhenServed() {
    local i
    for (( i = 0; i < 100; i++ )); do
        _portInUse "$1" && { _openSite "http://127.0.0.1:$1/"; return; }
        sleep 0.2
    done
}

# Opens a site in the browser if there is a display, in the tab that already shows a page of it, if any, which it
# reloads. That needs a browser that AppleScript can ask, and the user's permission, which macOS asks for the first time;
# otherwise it opens a new tab, since one opened from outside the browser cannot be named, to be used again. Args: url
_openSite() {
    canOpenUrls || return 0
    (( onMacOS )) && _reuseBrowserTab "$1" || openUrl "$1"
}

# Shows and reloads the default browser's first tab whose URL starts with the one given. Returns 1 if there is none, or it
# cannot be done. Args: url
_reuseBrowserTab() {
    local browser select reload
    browser="${ _defaultBrowserId; }"
    case ${browser} in
        com.google.chrome | com.microsoft.edgemac | com.brave.browser)
            select='set active tab index of w to i'
            reload='reload t'
            ;;
        com.apple.safari)
            select='set current tab of w to t'
            reload='set URL of t to (URL of t)'
            ;;
        *) return 1 ;;
    esac

    # lint-skip-start (AppleScript)
    osascript - "$1" << EOF &> /dev/null
on run argv
    if application id "${browser}" is not running then error "not running"
    tell application id "${browser}"
        repeat with w in windows
            set i to 0
            repeat with t in tabs of w
                set i to i + 1
                if (URL of t as text) starts with (item 1 of argv) then
                    ${select}
                    ${reload}
                    set index of w to 1 -- last, as w and t are then others: they go by the windows' order
                    activate
                    return
                end if
            end repeat
        end repeat
    end tell
    error "no such tab"
end run
EOF
    # lint-skip-end
}

# Outputs the bundle id of the default browser on macOS, in lowercase. It is Safari until another is chosen.
_defaultBrowserId() {
    local id handlers="${HOME}/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"
    id="${ plutil -convert json -o - "${handlers}" 2> /dev/null |
        jq -r '[.LSHandlers[]? | select(.LSHandlerURLScheme == "http") | .LSHandlerRoleAll // empty][0] // empty' 2> /dev/null; }"
    echo "${id:-com.apple.safari}" | tr '[:upper:]' '[:lower:]'
}

# Says what to do to see a change while a site is served. Args: reloads (not 0 if the browser reloads by itself)
_showViewHelp() {
    local seen="Then reload the page in your browser, after a second or two."
    (( $1 )) && seen="Your browser reloads by itself after a second or two."
    show bold "To see your changes"
    show "  Pages and other files of the site: save them." "${seen}"
    show "  Doc comments, command help, shared styles, or" bold "_config.yml" glue ":" "stop this with ctrl-c, then run it again."
}

# Succeeds if something is listening on the local port. Args: port
_portInUse() {
    ( exec 3<> "/dev/tcp/127.0.0.1/$1" ) 2> /dev/null
}

# Writes the web server for viewSites, in Ruby with WEBrick: it serves the files of a directory, as GitHub Pages does
# a site's, including PATH.html for a PATH that does not exist (Jekyll's pages are linked without .html). Args: file
_writeSitesServer() {
    # lint-skip-start (a Ruby script)
    cat > "$1" << 'RUBY'
require "webrick"
root, port = ARGV[0], Integer(ARGV[1])

class SiteHandler < WEBrick::HTTPServlet::FileHandler
  def do_GET(req, res)
    path = File.join(@root, req.path_info)
    if !File.exist?(path) && File.file?("#{path}.html")
      req.instance_variable_set(:@path_info, "#{req.path_info}.html")
    end
    super
  end
end

server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: port, AccessLog: [],
                                 Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN))
server.mount("/", SiteHandler, root)
trap("INT") { server.shutdown }
trap("TERM") { server.shutdown }
server.start
RUBY
    # lint-skip-end
}

# Writes the index page for viewSites: a list of the sites, one item per row given. Args: file row...
_writeSitesIndex() {
    local file=$1
    shift
    {
        # lint-skip-start (an HTML page)
        cat << 'HTML'
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>rayvn sites</title>
<style>
  :root { --bg: #ffffff; --fg: #1f2328; --dim: #59636e; --link: #0969da; --line: #d1d9e0; }
  @media (prefers-color-scheme: dark) {
    :root { --bg: #0d1117; --fg: #e6edf3; --dim: #9198a1; --link: #4493f8; --line: #3d444d; }
  }
  body { margin: 0; background: var(--bg); color: var(--fg);
         font: 16px/1.5 -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }
  main { max-width: 640px; margin: 48px auto; padding: 0 16px; }
  h1 { font-size: 1.5em; margin: 0 0 4px; }
  p { color: var(--dim); margin: 0 0 24px; }
  ul { list-style: none; padding: 0; margin: 0; }
  li { padding: 14px 0; border-top: 1px solid var(--line); }
  a { color: var(--link); font-weight: 600; font-size: 1.1em; text-decoration: none; }
  a:hover { text-decoration: underline; }
  span { display: block; color: var(--dim); }
</style>
</head>
<body>
<main>
<h1>rayvn sites</h1>
<p>Local previews, served as rayvn.ink serves them.</p>
<ul>
HTML
        # lint-skip-end
        printf '%s\n' "$@"
        printf '%s\n' '</ul>' '</main>' '</body>' '</html>'
    } > "${file}"
}

# {% include asciinema.html id="new-project" src="/assets/casts/new-project.cast" \
#    pre="cd /tmp" cmd="rayvn new project foo && eza --tree foo" post="rm -rf foo"
#    autoplay=false %}
_recordCasts() {
    local pagesDir="$1"
    shift
    local -a filterIds=("$@")
    local castFile cmd id pre post prompt keys src line

    local found=0 castsFd
    while IFS= read -r -u "${castsFd}" line; do
        id=${ printf '%s' "${line}" | gawk 'match($0, /id="([^"]+)"/, a) { print a[1] }'; }
        src=${ printf '%s' "${line}" | gawk 'match($0, /src="([^"]+)"/, a) { print a[1] }'; }
        [[ -n "${id}" && -n "${src}" ]] || continue
        local -a cmds=()
        while IFS= read -r c; do
            cmds+=("${c}")
        done < <(printf '%s' "${line}" | gawk '{
            s = $0
            while (match(s, /cmd="([^"]+)"/, a) > 0) { print a[1]; s = substr(s, RSTART + RLENGTH) }
        }')
        (( ${#cmds[@]} )) || continue
        (( ${#filterIds[@]} )) && ! memberOf "${id}" filterIds && continue
        local -a typed=() envs=()
        while IFS= read -r c; do
            typed+=("${c}")
        done < <(printf '%s' "${line}" | gawk '{
            s = $0
            while (match(s, /type="([^"]+)"/, a) > 0) { print a[1]; s = substr(s, RSTART + RLENGTH) }
        }')
        while IFS= read -r c; do
            envs+=("${c}")
        done < <(printf '%s' "${line}" | gawk '{
            s = $0
            while (match(s, /env="([^"]+)"/, a) > 0) { print a[1]; s = substr(s, RSTART + RLENGTH) }
        }')
        pre=${ printf '%s' "${line}" | gawk 'match($0, /pre="([^"]+)"/, a) { print a[1] }'; }
        post=${ printf '%s' "${line}" | gawk 'match($0, /post="([^"]+)"/, a) { print a[1] }'; }
        prompt=${ printf '%s' "${line}" | gawk 'match($0, /prompt="([^"]+)"/, a) { print a[1] }'; }
        keys=${ printf '%s' "${line}" | gawk 'match($0, /keys="([^"]+)"/, a) { print a[1] }'; }
        (( found++ ))

        # Resolve web-root-relative src to absolute path within pagesDir
        castFile="${pagesDir}/${src#/}"
        ensureDir "${castFile%/*}"

        clear
        local c
        [[ -n "${pre}" ]] && show "Pre-run" bold literal "${pre}"
        for c in "${cmds[@]}"; do show "Recording" bold literal "${c}"; done
        for c in "${envs[@]}"; do show "With" bold literal "${c}"; done
        for c in "${typed[@]}"; do show "Typing" bold literal "${c}"; done
        show "→" path "${castFile}"
        [[ -n "${post}" ]] && show "Post-run" bold literal "${post}"
        echo
        local -a recordArgs=()
        for c in "${cmds[@]}"; do recordArgs+=(--cmd "${c}"); done
        for c in "${typed[@]}"; do recordArgs+=(--type "${c}"); done
        for c in "${envs[@]}"; do recordArgs+=(--env "${c}"); done
        [[ -n "${pre}" ]]    && recordArgs+=(--pre    "${pre}")
        [[ -n "${post}" ]]   && recordArgs+=(--post   "${post}")
        [[ -n "${prompt}" ]] && recordArgs+=(--prompt "${prompt}")
        [[ -n "${keys}" ]]   && recordArgs+=(--keys   "${keys}")
        asciinemaRecord "${castFile}" "${recordArgs[@]}" || fail "recording failed: ${cmds[*]}"
        echo
        asciinemaMarkup "${castFile}"
    done {castsFd}< <(
        while IFS= read -r -d '' mdFile; do
            gawk '
                /^[[:space:]]*```/ { in_code = !in_code; next }
                in_code { next }
                /<!--[[:space:]]*record/ {
                    buf = $0
                    while (buf !~ /-->/ && (getline line) > 0) { buf = buf " " line }
                    if (buf !~ /cmd=/ || match(buf, /id="([^"]+)"/, a) == 0) next
                    src = ""
                    while ((getline line) > 0) {
                        if (match(line, /\{%[[:space:]]*include[[:space:]]+asciinema\.html.*src="([^"]+)"/, b) > 0) {
                            src = b[1]; break
                        }
                        if (line ~ /<!--[[:space:]]*record/) break
                    }
                    if (src != "") print buf " src=\"" src "\""
                }
            ' "${mdFile}"
        done < <(find "${pagesDir}" -name '*.md' -print0)
    )

    if (( ! found )); then
        if (( ${#filterIds[@]} )); then
            show muted "No record comments matching" bold "${filterIds[*]}" muted "found in" path "${pagesDir}"
        else
            show muted "No <!-- record --> comments with cmd= found in" path "${pagesDir}"
        fi
    fi
}

_setupPages() {
    local projectName="$1"
    local projectRoot="$2"
    local worktreePath="$3"

    showHeader "Setting up ${projectName} pages"

    _ensurePagesWorktree "${projectName}" "${projectRoot}" "${worktreePath}"
    _ensurePagesFiles "${projectName}" "${projectRoot}" "${worktreePath}" 1
    _showPagesSetupInstructions "${projectName}" "${projectRoot}"
}

_ensurePagesWorktree() {
    local projectName="$1"
    local projectRoot="$2"
    local worktreePath="$3"

    if [[ -d "${worktreePath}" ]]; then
        show success "Worktree already exists:" path "${worktreePath}"
        return 0
    fi

    show "Creating gh-pages worktree at" path "${worktreePath}" glue "..."

    local hasRemoteBranch; hasRemoteBranch=${ git -C "${projectRoot}" ls-remote --heads origin gh-pages; }
    if [[ -z "${hasRemoteBranch}" ]]; then
        show "Creating orphan gh-pages branch..."
        git -C "${projectRoot}" worktree add --orphan -b gh-pages "${worktreePath}" || fail "could not create gh-pages worktree"
        git -C "${worktreePath}" commit --allow-empty -m "Initialize gh-pages" || fail "initial commit failed"
        git -C "${worktreePath}" push -u origin gh-pages || fail "could not push gh-pages branch"
    else
        git -C "${projectRoot}" worktree add "${worktreePath}" gh-pages || fail "could not create worktree"
    fi

    show success "Worktree created:" path "${worktreePath}"
}

# Creates a site's basic files if missing (Gemfile, _config.yml, index.md) and copies in the files every site shares,
# from rayvn's etc/pages. With commit 1 (for --setup), commits and pushes any change; a publish commits them with the
# docs instead. Args: projectName projectRoot worktreePath [commit]
_ensurePagesFiles() {
    local projectName="$1"
    local projectRoot="$2"
    local worktreePath="$3"
    local commit=${4:-0}

    local remoteUrl; remoteUrl=${ git -C "${projectRoot}" remote get-url origin 2> /dev/null; }
    local githubUser; githubUser=${ echo "${remoteUrl}" | gsed -E 's|.*github\.com[:/]([^/]+)/.*|\1|'; }

    local gemfile="${worktreePath}/Gemfile"
    if [[ ! -f "${gemfile}" ]]; then
        printf 'source "https://rubygems.org"\ngem "jekyll", "~> 4.3"\ngem "just-the-docs"\n' > "${gemfile}"
        show "Created Gemfile"
    fi

    local config="${worktreePath}/_config.yml"
    if [[ ! -f "${config}" ]]; then
        printf 'title: %s\ndescription:\ntheme: just-the-docs\ncolor_scheme: dark\nurl: https://%s.github.io\nbaseurl: /%s\n\nsass:\n  quiet_deps: true\n  silence_deprecations: [import]\n' \
            "${projectName}" "${githubUser}" "${projectName}" > "${config}"
        show "Created _config.yml"
        show warning "  Update 'url' in ${config} if you use a custom domain"
    fi

    local indexFile="${worktreePath}/index.md"
    if [[ ! -f "${indexFile}" ]]; then
        printf -- '---\nlayout: home\ntitle: Home\nnav_order: 1\n---\n\n# %s\n\n<!-- Add project description here -->\n' "${projectName}" > "${indexFile}"
        show "Created index.md (placeholder — update with project description)"
    fi

    _syncSharedPagesFiles "${worktreePath}"

    if (( commit )); then
        local changedFiles; changedFiles=${ git -C "${worktreePath}" status --porcelain; }
        if [[ -n "${changedFiles}" ]]; then
            git -C "${worktreePath}" add -A || fail "git add failed"
            git -C "${worktreePath}" commit -m "Initialize pages scaffolding" || fail "commit failed"
            git -C "${worktreePath}" push || fail "git push failed"
            pushed=1
            show success "Pages scaffolding committed and pushed"
        fi
    fi
}

# Copy the site files shared by all rayvn project sites (styles, includes, plugins and the GitHub Pages deployment
# workflow, in etc/pages) into a pages worktree, replacing any copy that differs. The workflow must be in the gh-pages
# branch itself, since a push to gh-pages only runs the workflows in that branch. The copies are committed with each
# site, since each is built separately.

_syncSharedPagesFiles() {
    local worktreePath="$1"
    local sharedDir="${rayvnHome}/etc/pages"
    local sourceFile relPath targetFile
    while IFS= read -r sourceFile; do
        relPath="${sourceFile#"${sharedDir}"/}"
        targetFile="${worktreePath}/${relPath}"
        cmp -s "${sourceFile}" "${targetFile}" && continue
        local action='Updated'; [[ -f "${targetFile}" ]] || action='Created'
        ensureDir "${ dirname "${targetFile}"; }"

        # Write the contents rather than copy the file, so that a copy from a read-only source (e.g. the Nix store)
        # is writable; removing it first replaces any read-only copy an earlier version made

        rm -f "${targetFile}"
        cat "${sourceFile}" > "${targetFile}" || fail "could not write" path "${targetFile}"
        show "${action} ${relPath}"
    done < <(find "${sharedDir}" -type f | sort)
}


_showPagesSetupInstructions() {
    local projectName="$1"
    local projectRoot="$2"
    local remoteUrl; remoteUrl=${ git -C "${projectRoot}" remote get-url origin 2> /dev/null; }
    local repoUrl="${remoteUrl%.git}"

    echo
    show bold "One manual step required in GitHub:"
    echo
    show "  1. Go to:" url "${repoUrl}/settings/pages"
    show "  2. Under" bold "Source" "select" bold "GitHub Actions"
    echo
    show "Then run:" bold "rayvn pages ${projectName} --publish"
    echo
}

# ◇ Scan a project's source files for external command dependencies and check that they are declared in flake.nix.
#   Confirms external binaries via command -v and maps them to nix package names via nixBinaryMap in rayvn.pkg (commands
#   from packages such as coreutils map to that package). Reports missing entries and portability issues, and runs
#   project deps plugins (plugins/*-plugin.sh). Without a flake.nix, only the declarations check is skipped. Files are
#   only changed in fix mode. Returns non-zero if any problem is left unfixed.
#
#   Commands in rayvn.pkg's optionalCommands array, e.g. optionalCommands=(bw), need not be in flake.nix: those that only
#   part of the project uses, and that it asks for when they are missing (see requireCommand).
#
# · ARGS
#
#   projectName (string)  Name of the rayvn project to scan (e.g. 'valt', 'rayvn').
#   fixMode (string)      Optional. Pass 'fix' to add missing entries to flake.nix, replace awk→gawk and sed→gsed in
#                         source, and let plugins apply their fixes.

findDependencies() {
    local projectName="$1"
    local fixMode="${2:-}"
    [[ -n ${projectName} ]] || fail "projectName required"
    require 'rayvn/dependencies'

    local projectRoot="${_rayvnProjects[${projectName}::project]}"
    [[ -n ${projectRoot} ]] || fail "unknown project: ${projectName}"

    showHeader "Finding dependencies for ${projectName}"
    local -i problems=0

    # Collect all source files from bin/, lib/, and plugins/
    local -a sourceFiles=()
    local f
    for f in "${projectRoot}/bin"/* "${projectRoot}/lib"/*.sh "${projectRoot}/plugins"/*.sh; do
        [[ -f "${f}" ]] && sourceFiles+=("${f}")
    done
    (( ${#sourceFiles[@]} )) || fail "no source files found in" path "${projectRoot}"
    show "Scanning ${#sourceFiles[@]} source files"

    # Extract candidate command words from source files (with file:line context)
    # Occurrences stored as "absFile:lineNum" for both display (stripped to rel) and fixing
    local -a candidates=() awkOccurrences=() sedOccurrences=()
    local -A seenWords=()
    local word file lineNum
    while IFS=$'\t' read -r word file lineNum; do
        [[ -n ${word} ]] || continue
        case "${word}" in
            awk) awkOccurrences+=("${file}:${lineNum}") ;;
            sed) sedOccurrences+=("${file}:${lineNum}") ;;
            *)
                [[ -n ${seenWords[${word}]+defined} ]] && continue
                seenWords[${word}]=1
                candidates+=("${word}") ;;
        esac
    done < <( _findDepsExtractCommands "${sourceFiles[@]}" )
    show "Found ${#candidates[@]} candidate tokens"

    # Load known rayvn and project-defined function names
    local -A knownFunctions=()
    _findDepsLoadFunctions "${projectRoot}" knownFunctions

    # Filter to likely-external commands
    local -a externalCmds=()
    for word in "${candidates[@]}"; do
        _findDepsIsExternal "${word}" knownFunctions "${projectName}" && externalCmds+=("${word}")
    done

    # Confirm each is an actual external binary (not a shell function or alias)
    local -a confirmedBins=()
    local cmdPath
    for word in "${externalCmds[@]}"; do
        cmdPath=${ command -v "${word}" 2> /dev/null; }
        # Only accept absolute paths — shell functions/aliases don't return a path
        [[ "${cmdPath}" == /* ]] && confirmedBins+=("${word}")
    done
    show nl primary "Confirmed ${#confirmedBins[@]} external binaries:"
    echo
    showList "${confirmedBins[@]}"
    echo

    local flakeFile="${projectRoot}/flake.nix"
    if [[ ! -f "${flakeFile}" ]]; then
        show nl warning "No flake.nix found; skipping auto-update"
        echo
    else
        # Load nixBinaryMap from rayvn.pkg (maps nixPkgName → binary name).
        # sourceConfigFile uses declare -g, so unset the local first to avoid shadowing.
        local pkgFile="${projectRoot}/rayvn.pkg"
        unset nixBinaryMap optionalCommands
        [[ -f "${pkgFile}" ]] && sourceConfigFile "${pkgFile}"

        # Leave out the commands that rayvn.pkg says are optional
        if (( ${#optionalCommands[@]} )); then
            local -a requiredBins=() optionalBins=()
            for word in "${confirmedBins[@]}"; do
                if memberOf "${word}" optionalCommands; then
                    optionalBins+=("${word}")
                else
                    requiredBins+=("${word}")
                fi
            done
            confirmedBins=("${requiredBins[@]}")
            (( ${#optionalBins[@]} )) && show "Optional, so not needed in flake.nix:" primary "${optionalBins[*]}"
        fi

        # Build reverse map: binary name → nix package name (default: the package that provides it, e.g. coreutils, else the
        # same name)
        local -A binToNixPkg=()
        local binN nixKey nixN
        for binN in "${confirmedBins[@]}"; do
            nixN=''
            for nixKey in "${!nixBinaryMap[@]}"; do
                if [[ "${nixBinaryMap[${nixKey}]}" == "${binN}" ]]; then
                    nixN="${nixKey}"
                    break
                fi
            done
            [[ -z ${nixN} ]] && nixN="${_idxCommandPackages[${binN}]:-}"
            binToNixPkg["${binN}"]="${nixN:-${binN}}"
        done

        # Collect existing nix package names from flake.nix
        local -A existingPkgs=()
        local type name
        while IFS=: read -r type name; do
            case "${type}" in
                pkg)   existingPkgs["${name}"]=1 ;;
                local) existingPkgs["${name%Pkg}"]=1 ;;
            esac
        done < <( _extractFlakeDeps "${projectRoot}" )

        # Find deps missing from flake.nix, each with the commands that need it
        local -a missingPkgs=()
        local -A missingFor=()
        for binN in "${confirmedBins[@]}"; do
            nixN="${binToNixPkg[${binN}]}"
            [[ -n ${existingPkgs[${nixN}]+defined} ]] && continue
            [[ -n ${missingFor[${nixN}]+defined} ]] || missingPkgs+=("${nixN}")
            missingFor["${nixN}"]+="${missingFor[${nixN}]:+, }${binN}"
        done

        if (( ${#missingPkgs[@]} == 0 )); then
            show nl primary "All dependencies already present in flake.nix"
            echo
        elif [[ ${fixMode} == fix ]]; then
            for nixN in "${missingPkgs[@]}"; do
                _findDepsAddToFlake "${flakeFile}" "${nixN}" || fail "failed to add pkgs.${nixN} to flake.nix"
                show success "Added pkgs.${nixN} to flake.nix (for ${missingFor[${nixN}]})"
            done
            show nl "Run 'nix build' to verify, then commit the changes"
            echo
        else
            show error "Missing from flake.nix runtimeDeps:"
            echo
            local -a missingList=()
            for nixN in "${missingPkgs[@]}"; do missingList+=("pkgs.${nixN} (for ${missingFor[${nixN}]})"); done
            showList "${missingList[@]}"
            show nl "Add them with" primary "rayvn deps --fix ${projectName}" glue ", or in rayvn.pkg, map a command with nixBinaryMap or list it in optionalCommands."
            echo
            (( problems++ ))
        fi
    fi

    # Portability check
    showHeader "Checking portability"

    # Filter out case-alternative labels (e.g. awk|sed) return 1;;) — the | split in the
    # gawk extractor produces bare 'awk' or 'sed' tokens from such lines; skip them here.
    local -a filtered=()
    local loc file fileLine
    for loc in "${awkOccurrences[@]}"; do
        file="${loc%:*}"; fileLine="${loc##*:}"
        [[ "${ gsed -n "${fileLine}p" "${file}"; }" =~ ^[[:space:]]*[A-Za-z_*?][A-Za-z0-9_.*?|]*\) ]] || filtered+=("${loc}")
    done
    awkOccurrences=("${filtered[@]}")
    filtered=()
    for loc in "${sedOccurrences[@]}"; do
        file="${loc%:*}"; fileLine="${loc##*:}"
        [[ "${ gsed -n "${fileLine}p" "${file}"; }" =~ ^[[:space:]]*[A-Za-z_*?][A-Za-z0-9_.*?|]*\) ]] || filtered+=("${loc}")
    done
    sedOccurrences=("${filtered[@]}")

    # Emit portability errors (or fix) for awk/sed occurrences
    local loc relLoc absFile
    local -i portabilityErrors=0
    if (( ${#awkOccurrences[@]} )); then
        if [[ ${fixMode} == fix ]]; then
            show primary "Fixing 'awk' → 'gawk' in ${projectName} source"
            echo
            local -a awkFixed=()
            for loc in "${awkOccurrences[@]}"; do
                absFile="${loc%:*}"; lineNum="${loc##*:}"
                gsed -i -E "${lineNum}s/\\bawk\\b/gawk/g" "${absFile}"
                awkFixed+=("fixed: ${absFile#${projectRoot}/}:${lineNum}")
            done
            showList "${awkFixed[@]}"
            echo
        else
            show error "'awk' found in ${projectName} source — use 'gawk' for portability (macOS ships BSD awk)"
            echo
            local -a awkRel=()
            for loc in "${awkOccurrences[@]}"; do awkRel+=("${loc#${projectRoot}/}"); done
            showList "${awkRel[@]}"
            echo
            (( portabilityErrors += 1 ))
        fi
    fi
    if (( ${#sedOccurrences[@]} )); then
        if [[ ${fixMode} == fix ]]; then
            show primary "Fixing 'sed' → 'gsed' in ${projectName} source"
            echo
            local -a sedFixed=()
            for loc in "${sedOccurrences[@]}"; do
                absFile="${loc%:*}"; lineNum="${loc##*:}"
                gsed -i -E "${lineNum}s/\\bsed\\b/gsed/g" "${absFile}"
                sedFixed+=("fixed: ${absFile#${projectRoot}/}:${lineNum}")
            done
            showList "${sedFixed[@]}"
            echo
        else
            show error "'sed' found in ${projectName} source — use 'gsed' for portability (macOS ships BSD sed, which lacks \\x escapes and requires -i.bak)"
            echo
            local -a sedRel=()
            for loc in "${sedOccurrences[@]}"; do sedRel+=("${loc#${projectRoot}/}"); done
            showList "${sedRel[@]}"
            echo
            (( portabilityErrors += 1 ))
        fi
    fi
    if (( portabilityErrors )); then
        show "Run " glue primary "rayvn deps --fix ${projectName}" glue " to auto-correct."
    else
        show success "No portability issues found"
        echo
    fi

    # Run project-specific deps plugins (plugins/*-plugin.sh each implementing findProjectDeps, which must only change
    # files in fix mode, and return non-zero if it finds a problem it did not fix)
    local pluginFile
    for pluginFile in "${projectRoot}/plugins/"*-plugin.sh; do
        [[ -f "${pluginFile}" ]] || continue
        source "${pluginFile}"
        findProjectDeps "${projectName}" "${projectRoot}" "${fixMode}" "${flakeFile}" || (( problems++ ))
        unset -f findProjectDeps
    done

    (( problems || portabilityErrors )) && return 1
    return 0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'rayvn/index' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_rayvn_index() {
    require 'rayvn/config'

    # The types allowed in doc comments, as in 'name (type)  Description'. See etc/function-doc-spec.md.

    declare -gr _idxDocTypes='string int bool stringRef intRef arrayRef mapRef fnRef exe file dir'

    # The command used to hash function bodies and docs for change tracking. sha256sum (coreutils) starts much faster
    # than shasum (a Perl script), and both print the same digest.

    if command -v sha256sum > /dev/null; then
        declare -gra _idxHashCommand=(sha256sum)
    else
        declare -gra _idxHashCommand=(shasum -a 256)
    fi

    # Commands that come from a package with another name, which 'rayvn deps' maps to that package rather than to one
    # named after the command (a project's rayvn.pkg nixBinaryMap takes precedence)

    declare -gA _idxCommandPackages=()
    local package command
    local -A packageCommands=(
        [coreutils]='arch b2sum base32 base64 basename basenc cat chcon chgrp chmod chown chroot cksum comm cp csplit cut
            date dd df dir dircolors dirname du echo env expand expr factor false fmt fold groups head hostid id install
            join kill link ln logname ls md5sum mkdir mkfifo mknod mktemp mv nice nl nohup nproc numfmt od paste pathchk
            pinky pr printenv printf ptx pwd readlink realpath rm rmdir runcon seq sha1sum sha224sum sha256sum sha384sum
            sha512sum shred shuf sleep sort split stat stdbuf stty sum sync tac tail tee test timeout touch tr true
            truncate tsort tty uname unexpand uniq unlink users vdir wc who whoami yes'
        [diffutils]='cmp diff diff3 sdiff'
        [findutils]='find locate updatedb xargs'
    )
    for package in "${!packageCommands[@]}"; do
        for command in ${packageCommands[${package}]}; do
            _idxCommandPackages[${command}]="${package}"
        done
    done
    readonly _idxCommandPackages
}

# Succeeds if type is a doc comment type: one of _idxDocTypes, or an enum of quoted values, e.g. 'account'|'file'.

_isDocType() {
    [[ " ${_idxDocTypes} " == *" $1 "* || $1 =~ ^\'[^\']+\'(\|\'[^\']+\')+$ ]]
}

# Prints FILE:LINE:PROBLEM for each doc comment entry that breaks the spec: an entry (in ARGS, USAGE and RETURNS
# sections) whose type is not a doc type, an option entry written in brackets (e.g. '[--indent N]'), or a USAGE
# signature that uses an option's long form when it has a short one (e.g. '--armor' rather than '-a').

_findInvalidDocEntries() {
    local file kind location value
    for file in "$@"; do
        while IFS=$'\t' read -r kind location value; do
            case ${kind} in
                type) _isDocType "${value}" || echo "${file}:${location}:unknown type (${value})" ;;
                option) echo "${file}:${location}:bracketed option (${value})" ;;
                longForm) echo "${file}:${location}:long option form in signature (${value})" ;;
            esac
        done < <(gawk '
            # Report USAGE signature lines that use the long form of an option documented as "-x, --long".
            function checkSignatures(    i, long) {
                for (long in shortOf) {
                    for (i = 1; i <= signatureCount; i++) {
                        if (signatures[i] ~ ("(^|[^a-zA-Z0-9-])" long "([^a-zA-Z0-9-]|$)")) {
                            print "longForm\t" signatureLines[i] "\t" long ", use " shortOf[long]
                        }
                    }
                }
                delete shortOf; delete signatures; delete signatureLines
                signatureCount = 0; inSignature = 0
            }
            /^# · / {
                if (section == "USAGE") checkSignatures()
                section = $3; inSignature = (section == "USAGE"); signatureCount = 0; next
            }
            /^[^#]/ || /^$/ {
                if (section == "USAGE") checkSignatures()
                section = ""
            }
            section == "USAGE" && inSignature {
                if ($0 ~ /^#[[:space:]]*$/) { if (signatureCount) inSignature = 0; next }
                signatures[++signatureCount] = $0; signatureLines[signatureCount] = FNR; next
            }
            section == "USAGE" && match($0, /^#   (-[a-zA-Z]), (--[a-zA-Z][a-zA-Z0-9-]*)/, m) {
                shortOf[m[2]] = m[1]
            }
            section == "ARGS" || section == "USAGE" || section == "RETURNS" {
                if (match($0, /^#   [^ ].*[^ ] \(([^)]+)\)  /, m)) print "type\t" FNR "\t" m[1]
                if (match($0, /^#   (\[-[^]]*\])/, m)) print "option\t" FNR "\t" m[1]
            }
            END { if (section == "USAGE") checkSignatures() }' "${file}")
    done
}

_initIndex() {
    local configDir; configDir=${ configDirPath; }
    declare -g _idxOutputFile="${configDir}/rayvn-functions.md"
    declare -g _idxCompactFile="${configDir}/rayvn-functions-compact.txt"
    declare -g _idxHashFile="${configDir}/rayvn-function-hashes.txt"
    declare -gi _idxGenerateCompact=1
    declare -gi _idxDoHash=1

    while (( $# )); do
        case $1 in
            -o|--output)    shift; _idxOutputFile="$1" ;;
            -c|--compact)   shift; _idxCompactFile="$1" ;;
            --no-compact)   _idxGenerateCompact=0 ;;
            --no-hash)      _idxDoHash=0 ;;
            --hash-file)    shift; _idxHashFile="$1" ;;
            *)              error "Unknown option: $1" ;;
        esac
        shift
    done
}

# Collect all library files from registered projects into a nameref array.
# Args: libFilesRef
#
#   libFilesRef - nameref to an array that will receive the discovered library file paths
_collectLibFiles() {
    local -n libFilesRef_="$1"
    local project projectRoot libraryRoot file

    for project in "${!_rayvnProjects[@]}"; do
        [[ "${project}" == *"::project" ]] || continue
        project="${project%::project}"
        projectRoot="${_rayvnProjects[${project}::project]}"
        libraryRoot="${_rayvnProjects[${project}::library]}"
        [[ -n "${libraryRoot}" ]] || continue

        show "Scanning" path "${libraryRoot}"
        for file in "${libraryRoot}"/*.sh; do
            [[ -e "${file}" ]] || continue
            libFilesRef_+=("${file}")
        done
    done
}

# Removes the project's libraries named in its rayvn.pkg pagesExclude array from the named array of library files, and
# their API pages from the pages dir if earlier runs made them, so that they are left out of the project's pages.
# Args: projectName projectRoot pagesDir libFilesRef
_excludePagesLibraries() {
    local projectName="$1" projectRoot="$2" pagesDir="$3"
    local -n filesRef_=$4
    local pkgFile="${projectRoot}/rayvn.pkg"
    [[ -f ${pkgFile} ]] || return 0
    local -a excluded=()
    mapfile -t excluded < <( ( unset pagesExclude; sourceConfigFile "${pkgFile}"; printf '%s\n' "${pagesExclude[@]}" ) )
    local library file name page
    local -a kept=()
    for file in "${filesRef_[@]}"; do
        _libFileNames "${file}" name library
        if [[ ${name} == "${projectName}" ]] && memberOf "${library}" excluded; then
            page="${pagesDir}/api/${projectName}-${library}.md"
            if [[ -f ${page} ]]; then
                rm -f "${page}" || fail "could not remove ${page}"
                show "Removed" path "${page}" glue ", since ${projectName}/${library} is in pagesExclude"
            fi
            continue
        fi
        kept+=("${file}")
    done
    filesRef_=("${kept[@]}")
}

# Runs the project's pagesHook, if its rayvn.pkg sets one: an executable, relative to the project root, that generates
# pages of the project's own. It is run from the project root, with the pages dir as its argument.
# Args: projectName projectRoot pagesDir
_runPagesHook() {
    local projectName="$1" projectRoot="$2" pagesDir="$3"
    local pkgFile="${projectRoot}/rayvn.pkg"
    [[ -f ${pkgFile} ]] || return 0
    local hook; hook=${ ( unset pagesHook; sourceConfigFile "${pkgFile}"; echo "${pagesHook}" ); }
    [[ -n ${hook} ]] || return 0
    [[ ${hook} == /* ]] || hook="${projectRoot}/${hook}"
    [[ -x ${hook} ]] || fail "the pagesHook in" path "${pkgFile}" error "is not an executable:" path "${hook}"
    show "Running" bold "${projectName}" "pages hook" path "${hook}"
    ( cd "${projectRoot}" && "${hook}" "${pagesDir}" ) || fail "the ${projectName} pages hook failed"
}

# Get the docs worktree path for a project by reading docsWorktree from its rayvn.pkg.
# Falls back to ../projectName-pages relative to the project root.
# Args: projectName projectRoot
_getDocsWorktree() {
    local projectName="$1"
    local projectRoot="$2"
    local pkgFile="${projectRoot}/rayvn.pkg"
    local worktree=''

    if [[ -f "${pkgFile}" ]]; then
        worktree=${ ( unset docsWorktree; sourceConfigFile "${pkgFile}"; echo "${docsWorktree}" ); }
    fi

    if [[ -z "${worktree}" ]]; then
        worktree="${projectRoot}/../${projectName}-pages"
    elif [[ "${worktree}" != /* ]]; then
        # Resolve relative paths relative to project root
        worktree="${projectRoot}/${worktree}"
    fi

    echo "${worktree}"
}

# Generate markdown index from library files
# Sets the named vars to a library file's project and library names, e.g. /path/valt/lib/keys.sh → valt, keys.

_libFileNames() {
    local libFile="$1"
    local -n projectRef_=$2
    local -n libraryRef_=$3
    local projectDir="${libFile%/*/*}"
    projectRef_="${projectDir##*/}"
    libraryRef_="${libFile##*/}"
    libraryRef_="${libraryRef_%.sh}"
}

_generateIndex() {
    local libFiles=("$@")

    echo "# Rayvn Library Function Index"
    echo ""
    echo "Generated: ${ date; }"
    echo ""
    echo "This index contains all public functions from rayvn and related projects."
    echo ""

    local libFile projectName libraryName
    for libFile in "${libFiles[@]}"; do
        _libFileNames "${libFile}" projectName libraryName

        echo "## ${projectName}/${libraryName}"
        echo ""
        local audience; audience=${ _libraryAudienceNote "${libFile}" "${projectName}"; }
        [[ -n ${audience} ]] && printf '%s\n\n' "${audience}"
        _extractFunctions "${libFile}" "${projectName}" "${libraryName}"
        echo ""
    done
}

# Generate compact index from library files
_generateCompactIndex() {
    local libFiles=("$@")

    echo "# Rayvn Library Function Index (Compact)"
    echo "# Generated: ${ date; }"
    echo "# Format: functionName - library - brief description"
    echo "#"

    local libFile projectName libraryName
    for libFile in "${libFiles[@]}"; do
        _libFileNames "${libFile}" projectName libraryName
        _extractFunctionsCompact "${libFile}" "${projectName}" "${libraryName}"
    done
}

# Extract functions from a single library file in verbose markdown format
_extractFunctions() {
    local libFile="$1"
    local projectName="$2"
    local libraryName="$3"

    local functionDoc=''
    local prevFunctionName='' prevFunctionDoc=''
    local pendingSection=''
    local inPreamble=1  # 1 until first # ◇ line or function is seen

    while IFS= read -r line; do
        if [[ "${line}" =~ ^([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{ ]]; then
            local newFunctionName="${BASH_REMATCH[1]}"
            if [[ "${newFunctionName}" =~ ^_ ]]; then
                functionDoc=''
                continue
            fi
            # Skip single-line stub functions (no-op body per spec)
            _isOneLineStub "${line}" && { functionDoc=''; continue; }
            inPreamble=0
            if [[ -n "${prevFunctionName}" ]]; then
                _outputFunction "${prevFunctionName}" "${prevFunctionDoc}" "${projectName}" "${libraryName}"
            fi
            if [[ -n "${pendingSection}" ]]; then
                local -a sectionWords; read -ra sectionWords <<< "${pendingSection,,}"
                local sectionTitle='' sectionWord
                for sectionWord in "${sectionWords[@]}"; do
                    sectionTitle+="${sectionTitle:+ }${sectionWord^}"
                done
                printf '## %s\n\n' "${sectionTitle}"
                pendingSection=''
            fi
            prevFunctionName="${newFunctionName}"
            prevFunctionDoc="${functionDoc}"
            functionDoc=''
        elif [[ "${line}" =~ ^#[[:space:]]?(.*)$ ]]; then
            local comment="${BASH_REMATCH[1]}"
            [[ "${comment}" =~ ^shellcheck ]] && continue
            [[ "${comment}" == '◇'* ]] && inPreamble=0
            if [[ -z "${functionDoc}" ]]; then
                functionDoc="${comment}"
            else
                functionDoc="${functionDoc}"$'\n'"${comment}"
            fi
        elif [[ "${line}" =~ ^[[:space:]]*$ ]]; then
            # Reset any content that hasn't started a real doc (◇) yet — handles both
            # preamble blank lines and section-separator comments between functions.
            if [[ "${functionDoc}" != *'◇'* ]]; then
                # Extract ALL-CAPS section name from separator block if present
                local sepLine
                while IFS= read -r sepLine; do
                    if [[ "${sepLine}" =~ ^[A-Z][A-Z\&\ ]+$ ]]; then
                        pendingSection="${sepLine}"
                        break
                    fi
                done <<< "${functionDoc}"
                functionDoc=''
            fi
        elif [[ ! "${line}" =~ ^# ]]; then
            if [[ -z "${prevFunctionName}" ]]; then
                functionDoc=''
            fi
        fi
    done < "${libFile}"

    if [[ -n "${prevFunctionName}" ]]; then
        _outputFunction "${prevFunctionName}" "${prevFunctionDoc}" "${projectName}" "${libraryName}"
    fi
}

# Returns 0 if a line is a whole function that does nothing, e.g. name() { :; }. Args: line

_isOneLineStub() {
    [[ $1 =~ \}[[:space:]]*$ ]] || return 1
    local body="${1#*\{}"
    body="${body%\}*}"
    [[ ${body//[[:space:]]/} =~ ^(:;?|return[[:digit:]]*;?)?$ ]]
}

# Extract functions in compact format (one line per function)
_extractFunctionsCompact() {
    local libFile="$1"
    local projectName="$2"
    local libraryName="$3"
    local qualifiedName="${projectName}/${libraryName}"
    _libraryHeaderHas "${libFile}" internal && qualifiedName+=' (internal)'

    local functionDoc=''
    local prevFunctionName='' prevFunctionDoc=''

    while IFS= read -r line; do
        if [[ "${line}" =~ ^([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{ ]]; then
            local newFunctionName="${BASH_REMATCH[1]}"
            if [[ "${newFunctionName}" =~ ^_ ]]; then
                functionDoc=''
                continue
            fi
            _isOneLineStub "${line}" && { functionDoc=''; continue; }
            if [[ -n "${prevFunctionName}" ]]; then
                local briefDesc; briefDesc=${ _extractMeaningfulDescription "${prevFunctionDoc}" "${prevFunctionName}"; }
                echo "${prevFunctionName} - ${qualifiedName} - ${briefDesc}"
            fi
            prevFunctionName="${newFunctionName}"
            prevFunctionDoc="${functionDoc}"
            functionDoc=''
        elif [[ "${line}" =~ ^#[[:space:]](.*)$ ]]; then
            local comment="${BASH_REMATCH[1]}"
            if [[ -z "${functionDoc}" ]]; then
                functionDoc="${comment}"
            else
                functionDoc="${functionDoc}"$'\n'"${comment}"
            fi
        elif [[ "${line}" =~ ^[[:space:]]*$ ]]; then
            [[ "${functionDoc}" == '◇ '* || "${functionDoc}" == *$'\n◇ '* ]] ||
                functionDoc='' # e.g. the library's header, not a function's doc
        elif [[ ! "${line}" =~ ^# ]]; then
            if [[ -z "${prevFunctionName}" ]]; then
                functionDoc=''
            fi
        fi
    done < "${libFile}"

    if [[ -n "${prevFunctionName}" ]]; then
        local briefDesc; briefDesc=${ _extractMeaningfulDescription "${prevFunctionDoc}" "${prevFunctionName}"; }
        echo "${prevFunctionName} - ${qualifiedName} - ${briefDesc}"
    fi
}

# Output a single function entry in verbose markdown format
_outputFunction() {
    local name="$1"
    local doc="$2"
    local project="$3"
    local library="$4"

    echo "### ${name}()"
    echo ""
    if [[ -n "${doc}" ]]; then
        local formattedDoc; formattedDoc=${ _renderDocMarkdown "${doc}"; }
        echo "${formattedDoc}"
        echo ""
    fi
}

# Render a raw function doc string (from source comment lines) as formatted markdown.
# Removes ◇ prefix, formats · SECTION headers and their content.
_renderDocMarkdown() {
    local doc="$1"
    local -a output=()
    local currentSection=''
    local -a sectionLines=()
    local line

    while IFS= read -r line; do
        if [[ "${line}" == '◇ '* ]]; then
            output+=("${ _wrapCodeInBackticks "${line#◇ }"; }")
        elif [[ "${line}" =~ ^'· '(.+)$ ]]; then
            local newSection="${BASH_REMATCH[1]}"
            if [[ -n "${currentSection}" ]]; then
                _flushDocSection "${currentSection}" sectionLines output
            fi
            currentSection="${newSection}"
            sectionLines=()
        elif [[ -n "${currentSection}" ]]; then
            sectionLines+=("${line}")
        else
            output+=("${ _wrapCodeInBackticks "${line#  }"; }")
        fi
    done <<< "${doc}"

    if [[ -n "${currentSection}" ]]; then
        _flushDocSection "${currentSection}" sectionLines output
    fi

    local i
    for i in "${!output[@]}"; do
        if (( i == 0 )); then
            printf '%s' "${output[${i}]}"
        else
            printf '\n%s' "${output[${i}]}"
        fi
    done
}

# Append a two column markdown table of names and descriptions, parsed from doc lines of the form 'NAME [(type)]  DESC'
# or, for options, '-o, --output PATH  DESC' (the name ends at the first run of two or more spaces). Lines that start
# with whitespace continue the previous description. Lines naming signatureName are other forms of the call signature,
# rendered as code.
# Args: linesRef outputRef signatureName
_appendDocTableRows() {
    local -n rowLinesRef_="$1"
    local -n tableRef_="$2"
    local signatureName="$3"
    local parenTypePattern='^([^(]*)\(([^)]+)\)[[:space:]]+(.*)'
    local optionPattern='^(-[^ ]*( [^ ]+)*)[[:space:]]{2,}(.*)$'
    local optionTypePattern='^(.+)[[:space:]]+\(([^)]+)\)$'
    local -a names=() descs=() isCode=()
    local l argName rest metavar typeWord remaining last i

    for l in "${rowLinesRef_[@]}"; do
        l="${l#  }"
        [[ -z "${l// }" ]] && continue
        if [[ "${l}" == [[:space:]]* ]]; then
            (( ${#descs[@]} )) || continue
            last=$(( ${#descs[@]} - 1 ))
            descs[last]+=" ${l#"${l%%[![:space:]]*}"}"
            continue
        fi
        if [[ "${l}" =~ ${optionPattern} ]]; then
            local optionName="${BASH_REMATCH[1]}"
            descs+=("${BASH_REMATCH[3]}"); isCode+=(0)
            if [[ "${optionName}" =~ ${optionTypePattern} ]] && _isDocType "${BASH_REMATCH[2]}"; then
                typeWord="${BASH_REMATCH[2]}"
                names+=("\`${BASH_REMATCH[1]}\` *(${typeWord//|/\\|})*")
            else
                names+=("\`${optionName}\`")
            fi
            continue
        fi
        IFS=' ' read -r argName rest <<< "${l}"
        metavar=''
        if [[ "${rest}" =~ ${parenTypePattern} ]]; then
            metavar="${BASH_REMATCH[1]% }"
            typeWord="${BASH_REMATCH[2]}"
            remaining="${BASH_REMATCH[3]}"
        else
            IFS=' ' read -r typeWord remaining <<< "${rest}"
        fi
        if [[ -n "${remaining}" ]] && _isDocType "${typeWord}"; then
            names+=("\`${argName}${metavar:+ ${metavar}}\` *(${typeWord//|/\\|})*"); descs+=("${remaining}"); isCode+=(0)
        elif [[ -n "${signatureName}" && "${argName}" == "${signatureName}" ]]; then
            names+=("\`${argName}\`"); descs+=("${rest# }"); isCode+=(1)  # another form of the call signature
        else
            names+=("\`${argName}\`"); descs+=("${rest# }"); isCode+=(0)
        fi
    done

    tableRef_+=('| | |' '|---|---|')
    for (( i = 0; i < ${#names[@]}; i++ )); do
        if (( isCode[i] )); then
            tableRef_+=("| ${names[i]} | \`${descs[i]}\` |")
        else
            tableRef_+=("| ${names[i]} | ${ _tableCellText "${descs[i]}"; } |")
        fi
    done
}

# Flush a collected doc section into the output array with proper markdown formatting.
# Args: section sectionLinesRef outputRef

_flushDocSection() {
    local section="$1"
    local -n linesRef_="$2"
    local -n outRef_="$3"
    local sectionTitle="${section,,}"

    outRef_+=("" "*${sectionTitle}*" "")

    case "${section}" in
        USAGE)
            # First non-blank line is the call signature; remaining non-blank lines are options/params
            local signature='' l
            local -a optionLines=()
            for l in "${linesRef_[@]}"; do
                l="${l#  }"
                [[ -z "${l}" ]] && continue
                if [[ -z "${signature}" ]]; then
                    signature="${l}"
                else
                    optionLines+=("${l}")
                fi
            done
            [[ -n "${signature}" ]] && outRef_+=("\`${signature}\`" '{: .usage-signature}' "")
            _appendDocTableRows optionLines outRef_ "${signature%% *}"
            outRef_+=('{: .usage-table}')
            ;;
        EXAMPLE)
            outRef_+=('```bash')
            local l hasContent=0
            local -a pendingBlanks=()
            for l in "${linesRef_[@]}"; do
                l="${l#  }"
                if [[ -z "${l}" ]]; then
                    (( hasContent )) && pendingBlanks+=("")
                else
                    if (( ${#pendingBlanks[@]} )); then
                        outRef_+=("${pendingBlanks[@]}")
                        pendingBlanks=()
                    fi
                    hasContent=1
                    outRef_+=("${l}")
                fi
            done
            outRef_+=('```')
            ;;
        NOTES)
            local l
            for l in "${linesRef_[@]}"; do
                outRef_+=("${l#  }")
            done
            ;;
        ARGS|RETURNS|"ENV VARS"*)
            _appendDocTableRows linesRef_ outRef_ ''
            outRef_+=('{: .args-table}')
            ;;
        *)
            local l
            for l in "${linesRef_[@]}"; do
                [[ -z "${l}" ]] && continue
                outRef_+=("${ _wrapCodeInBackticks "${l#  }"; }")
            done
            ;;
    esac
}

# Extract a meaningful one-line description from a function's doc comment
_extractMeaningfulDescription() {
    local doc="$1"
    local functionName="$2"
    local briefDesc=''

    if [[ -n "${doc}" ]]; then
        while IFS= read -r line; do
            line="${line#"${line%%[![:space:]]*}"}" # strip leading whitespace
            line="${line#'◇ '}"
            [[ -z "${line}" ]] && continue
            [[ "${line}" =~ ^shellcheck ]] && continue
            [[ "${line}" =~ ^(Library|Intended for use|IMPORTANT) ]] && continue
            [[ "${line}" =~ ^${functionName} ]] && continue
            briefDesc="${line}"
            break
        done <<< "${doc}"
    fi

    if [[ -z "${briefDesc}" ]]; then
        briefDesc=${ _generateDescriptionFromName "${functionName}"; }
    fi

    if (( ${#briefDesc} > 80 )); then
        briefDesc="${briefDesc:0:77}..."
    fi

    echo "${briefDesc}"
}

# Generate a generic description from a function name using common naming patterns
_generateDescriptionFromName() {
    local name="$1"
    if [[ "${name}" =~ ^assert ]]; then echo "assertion/validation function"
    elif [[ "${name}" =~ ^ensure ]]; then echo "ensure/create resource if needed"
    elif [[ "${name}" =~ ^get ]]; then echo "retrieve/fetch data or resource"
    elif [[ "${name}" =~ ^set ]]; then echo "set/configure value or state"
    elif [[ "${name}" =~ ^make ]]; then echo "create/build resource"
    elif [[ "${name}" =~ ^is ]]; then echo "boolean check/test"
    elif [[ "${name}" =~ ^has ]]; then echo "check for presence/existence"
    elif [[ "${name}" =~ ^find ]]; then echo "search/locate resource"
    elif [[ "${name}" =~ ^show ]]; then echo "display/output information"
    elif [[ "${name}" =~ ^start|^stop|^restart ]]; then echo "control/manage process or service"
    elif [[ "${name}" =~ ^read|^write ]]; then echo "I/O operation"
    elif [[ "${name}" =~ ^request ]]; then echo "prompt user for input"
    elif [[ "${name}" =~ ^choose|^select ]]; then echo "interactive selection"
    elif [[ "${name}" =~ ^confirm ]]; then echo "request user confirmation"
    else echo "utility function"
    fi
}

# Format text for a markdown table cell: option names (e.g. --armor, -o) become code, so that markdown does not turn
# '--' into a dash, and any '|' left outside code is escaped so that it does not end the cell.
_tableCellText() {
    local text="$1" out='' part boundary i

    # Split on backticks: the even parts (0, 2, ...) are outside code spans

    local -a parts=()
    while [[ ${text} == *'`'* ]]; do
        parts+=("${text%%\`*}")
        text="${text#*\`}"
    done
    parts+=("${text}")

    for (( i = 0; i < ${#parts[@]}; i++ )); do
        part="${parts[${i}]}"
        if (( i % 2 == 0 )); then
            boundary='`'
            (( i == 0 )) && boundary=' '
            _wrapOptionNames part "${boundary}"
            part="${part//|/\\|}"
        fi
        (( i > 0 )) && out+='`'
        out+="${part}"
    done
    printf '%s\n' "${out}"
}

# Wraps each option name in the named var's text in backticks, when it starts a word: when the character before it, or
# the given boundary character for one at the start, is whitespace, '(' or '['. Avoids a process per table cell.

_wrapOptionNames() {
    local -n textRef_=$1
    local boundary="$2"
    local rest="${textRef_}" result='' match before
    local optionPattern='--?[a-zA-Z][a-zA-Z0-9-]*' boundaryPattern='^[[:space:](\[]$'
    while [[ ${rest} =~ ${optionPattern} ]]; do
        match="${BASH_REMATCH[0]}"
        before="${rest%%"${match}"*}"
        [[ -n ${before} ]] && boundary="${before: -1}"
        if [[ ${boundary} =~ ${boundaryPattern} ]]; then
            result+="${before}\`${match}\`"
        else
            result+="${before}${match}"
        fi
        boundary="${match: -1}"
        rest="${rest#*"${match}"}"
    done
    textRef_="${result}${rest}"
}

# Wrap bash code patterns in backticks to avoid markdown rendering issues
_wrapCodeInBackticks() {
    local text="$1"
    if [[ "${text}" =~ \$\{|\$\(|[a-zA-Z_][a-zA-Z0-9_]*\(\)|[a-zA-Z_][a-zA-Z0-9_]*= ]]; then
        _wrapMatchesInBackticks text '\$\{[^}]+\}'
        _wrapMatchesInBackticks text '\$\([^)]+\)'
        _wrapMatchesInBackticks text '[a-zA-Z_][a-zA-Z0-9_]*\(\)'
    fi
    echo "${text}"
}

# Wraps each match of an extended regex in the named var's text in backticks, as gsed -E 's/(REGEX)/`\1`/g' does, but
# without starting a process. The first occurrence of the matched text is where the leftmost match starts.

_wrapMatchesInBackticks() {
    local -n textRef_=$1
    local regex="$2"
    local rest="${textRef_}" result='' match
    while [[ ${rest} =~ ${regex} ]]; do
        match="${BASH_REMATCH[0]}"
        result+="${rest%%"${match}"*}\`${match}\`"
        rest="${rest#*"${match}"}"
    done
    textRef_="${result}${rest}"
}

# Parse library descriptions, ordering, and categories from the home page's library table.
# Recognizes ### headings as category names and table rows of the form: | [project/library](url) | description |
# Populates _idxHomePageDescriptions (key → description), _idxHomePageOrder (key → position),
# _idxHomePageCategories (key → category name), and _idxHomeCategoryList (ordered unique category names).
_loadHomePageDescriptions() {
    declare -gA _idxHomePageDescriptions=()
    declare -gA _idxHomePageOrder=()
    declare -gA _idxHomePageCategories=()
    declare -ga _idxHomeCategoryList=()
    declare -gA _idxHomeCategoryIntros=()
    local indexFile="${_idxDocsDir}/index.md"
    [[ -f "${indexFile}" ]] || return 0

    local line libKey description orderIdx=1 currentCategory='' inIntro=0
    local tableRowPattern='^\|[[:space:]]*\[([^/]+)/([^]]+)\]\([^)]*\)[[:space:]]*\|[[:space:]]*([^|]+)[[:space:]]*\|' # lint-ok
    while IFS= read -r line; do
        if [[ "${line}" =~ ^###[[:space:]]+(.+)$ ]]; then
            currentCategory="${BASH_REMATCH[1]}"
            local alreadyListed=0
            local cat
            for cat in "${_idxHomeCategoryList[@]}"; do
                [[ "${cat}" == "${currentCategory}" ]] && alreadyListed=1 && break
            done
            (( alreadyListed )) || _idxHomeCategoryList+=("${currentCategory}")
            inIntro=1
        elif (( inIntro )) && [[ -n ${line} && ${line} != '|'* && ${line} != '#'* ]]; then
            # a paragraph between the category heading and its table: the category's introduction
            _idxHomeCategoryIntros["${currentCategory}"]+="${_idxHomeCategoryIntros[${currentCategory}]:+ }${line}"
        else
            [[ ${line} == '|'* || ${line} == '#'* ]] && inIntro=0
            if [[ "${line}" =~ ${tableRowPattern} ]]; then
                libKey="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"
                description="${BASH_REMATCH[3]}"
                description=${ trim "${description}"; }
                [[ -n "${description}" ]] && _idxHomePageDescriptions["${libKey}"]="${description}"
                _idxHomePageOrder["${libKey}"]="${orderIdx}"
                [[ -n "${currentCategory}" ]] && _idxHomePageCategories["${libKey}"]="${currentCategory}"
                (( orderIdx++ ))
            fi
        fi
    done < "${indexFile}"
}

# Update the library table in index.md, appending rows for any libraries not yet listed.
# New rows use the first line of the preamble description from the source file as a placeholder.
_updateHomePageLibraryTable() {
    local filterProject="$1"
    shift
    local libFiles=("$@")

    local indexFile="${_idxDocsDir}/index.md"
    [[ -f "${indexFile}" ]] || return 0

    # Collect libs not yet in the table
    local -a newRows=()
    local libFile projectName libraryName libDescription
    for libFile in "${libFiles[@]}"; do
        _libFileNames "${libFile}" projectName libraryName
        [[ -n "${filterProject}" && "${projectName}" != "${filterProject}" ]] && continue
        if [[ -z "${_idxHomePageDescriptions[${projectName}/${libraryName}]:-}" ]]; then
            libDescription=${ _extractLibraryDescription "${libFile}"; }
            libDescription="${libDescription//$'\n'/ }" # one table row
            [[ -z "${libDescription}" ]] && libDescription="TODO: add description"
            newRows+=("| [${projectName}/${libraryName}](/${projectName}/api/${projectName}-${libraryName}) | ${libDescription} |")
        fi
    done

    (( ${#newRows[@]} == 0 )) && return 0

    # Find the last table row in the ## Libraries section
    local -a fileLines=()
    local line inLibTable=0 lastTableLine=-1 idx=0
    while IFS= read -r line; do
        fileLines+=("${line}")
        if [[ "${line}" == '## Libraries' ]]; then
            inLibTable=1
        elif (( inLibTable )) && [[ "${line}" =~ ^##[[:space:]] ]]; then
            inLibTable=0
        fi
        (( inLibTable )) && [[ "${line}" =~ ^\| ]] && lastTableLine=${idx}
        (( idx += 1 ))
    done < "${indexFile}"

    if (( lastTableLine < 0 )); then
        warn "No library table found in" path "${indexFile}" glue warning "; skipping table update"
        return 0
    fi

    # Rebuild file with new rows inserted after the last table row
    local tmpFile="${indexFile}.tmp"
    {
        for (( idx=0; idx <= lastTableLine; idx++ )); do
            printf '%s\n' "${fileLines[${idx}]}"
        done
        for line in "${newRows[@]}"; do
            printf '%s\n' "${line}"
        done
        for (( idx=lastTableLine+1; idx < ${#fileLines[@]}; idx++ )); do
            printf '%s\n' "${fileLines[${idx}]}"
        done
    } > "${tmpFile}"
    mv "${tmpFile}" "${indexFile}"

    local count=${#newRows[@]}
    show "Added ${count} new librar${ (( count == 1 )) && echo y || echo ies; } to index.md"
}

# Update the library table in api/index.md to match the ordering and contents of the home page table.
# If categories are defined, groups output under ### headings matching the home page.
# Libraries not in the home page order are appended at the end.
_updateApiIndexTable() {
    local filterProject="$1"
    shift
    local libFiles=("$@")
    local apiIndexFile="${_idxDocsDir}/api/index.md"
    [[ -f "${apiIndexFile}" ]] || return 0

    # Collect entries with their home page order; build key → file map for description fallback
    local -a entries=()
    local -A keyToFile=()
    local libFile projectName libraryName key order
    for libFile in "${libFiles[@]}"; do
        _libFileNames "${libFile}" projectName libraryName
        [[ -n "${filterProject}" && "${projectName}" != "${filterProject}" ]] && continue
        key="${projectName}/${libraryName}"
        order="${_idxHomePageOrder[${key}]:-9999}"
        entries+=("${order}:${key}")
        keyToFile["${key}"]="${libFile}"
    done

    # Sort by order
    local -a sortedKeys=()
    while IFS= read -r entry; do
        sortedKeys+=("${entry#*:}")
    done < <(printf '%s\n' "${entries[@]}" | sort -t: -k1 -n)

    # Preserve header lines (everything before first table row or ### heading), replace the rest
    local -a headerLines=()
    local line
    while IFS= read -r line; do
        [[ "${line}" =~ ^### || "${line}" =~ ^\| ]] && break
        headerLines+=("${line}")
    done < "${apiIndexFile}"

    # Strip trailing blank lines from header
    while (( ${#headerLines[@]} > 0 )) && [[ -z "${headerLines[-1]}" ]]; do
        unset 'headerLines[-1]'
    done

    local tmpFile="${apiIndexFile}.tmp"
    {
        for line in "${headerLines[@]}"; do printf '%s\n' "${line}"; done

        if (( ${#_idxHomeCategoryList[@]} > 0 )); then
            # Grouped output: one ### section per category, then uncategorized
            local -A emittedKeys=()
            local cat
            for cat in "${_idxHomeCategoryList[@]}"; do
                local -a catKeys=()
                for key in "${sortedKeys[@]}"; do
                    [[ "${_idxHomePageCategories[${key}]:-}" == "${cat}" ]] && catKeys+=("${key}")
                done
                (( ${#catKeys[@]} == 0 )) && continue
                printf '\n### %s\n\n' "${cat}"
                [[ -n ${_idxHomeCategoryIntros[${cat}]:-} ]] && printf '%s\n\n' "${_idxHomeCategoryIntros[${cat}]}"
                printf '| Library | Description |\n'
                printf '|---|---|\n'
                for key in "${catKeys[@]}"; do
                    local proj="${key%%/*}"
                    local lib="${key#*/}"
                    local desc="${_idxHomePageDescriptions[${key}]:-}"
                    [[ -z "${desc}" ]] && desc=${ _extractLibraryDescription "${keyToFile[${key}]}"; }; desc="${desc//$'\n'/ }"
                    [[ -z "${desc}" ]] && desc="TODO: add description"
                    printf '| [%s](/%s/api/%s-%s) | %s |\n' "${key}" "${proj}" "${proj}" "${lib}" "${desc}"
                    emittedKeys["${key}"]=1
                done
            done
            # Append uncategorized libraries (order 9999 fallback)
            local -a uncatKeys=()
            for key in "${sortedKeys[@]}"; do
                [[ -z "${emittedKeys[${key}]:-}" ]] && uncatKeys+=("${key}")
            done
            if (( ${#uncatKeys[@]} > 0 )); then
                printf '\n'
                printf '| Library | Description |\n'
                printf '|---|---|\n'
                for key in "${uncatKeys[@]}"; do
                    local proj="${key%%/*}"
                    local lib="${key#*/}"
                    local desc="${_idxHomePageDescriptions[${key}]:-}"
                    [[ -z "${desc}" ]] && desc=${ _extractLibraryDescription "${keyToFile[${key}]}"; }; desc="${desc//$'\n'/ }"
                    [[ -z "${desc}" ]] && desc="TODO: add description"
                    printf '| [%s](/%s/api/%s-%s) | %s |\n' "${key}" "${proj}" "${proj}" "${lib}" "${desc}"
                done
            fi
        else
            # Flat output
            printf '\n'
            printf '| Library | Description |\n'
            printf '|---|---|\n'
            for key in "${sortedKeys[@]}"; do
                local proj="${key%%/*}"
                local lib="${key#*/}"
                local desc="${_idxHomePageDescriptions[${key}]:-}"
                [[ -z "${desc}" ]] && desc=${ _extractLibraryDescription "${keyToFile[${key}]}"; }; desc="${desc//$'\n'/ }"
                [[ -z "${desc}" ]] && desc="TODO: add description"
                printf '| [%s](/%s/api/%s-%s) | %s |\n' "${key}" "${proj}" "${proj}" "${lib}" "${desc}"
            done
        fi
    } > "${tmpFile}"
    mv "${tmpFile}" "${apiIndexFile}"
}

# Generate Jekyll documentation pages for library files.
# Args: [--project NAME] libFiles...
#
#   --project NAME - only generate pages for libraries belonging to this project
_generateDocs() {
    local filterProject=''
    if [[ "$1" == '--project' ]]; then
        filterProject="$2"
        shift 2
    fi
    local libFiles=("$@")

    mkdir -p "${_idxDocsDir}/api" "${_idxDocsDir}/cli"
    _loadHomePageDescriptions
    _updateHomePageLibraryTable "${filterProject}" "${libFiles[@]}"
    _updateApiIndexTable "${filterProject}" "${libFiles[@]}"
    _generateCategoryPages

    local libFile projectName libraryName navOrder
    for libFile in "${libFiles[@]}"; do
        _libFileNames "${libFile}" projectName libraryName
        if [[ -z "${filterProject}" || "${projectName}" == "${filterProject}" ]]; then
            navOrder="${_idxHomePageOrder[${projectName}/${libraryName}]:-999}"
            _generateLibraryPage "${libFile}" "${projectName}" "${libraryName}" "${navOrder}"
        fi
    done

    if [[ -z "${filterProject}" || "${filterProject}" == 'rayvn' ]]; then
        _generateCliPage
    elif [[ -f "${_idxDocsDir}/cli/index.md" ]]; then
        _refreshProjectCliPage "${filterProject}" "${_idxDocsDir}/cli/index.md"
    fi

    show success "Docs written to" path "${_idxDocsDir}"
}

# Refreshes the help on another project's CLI page (cli/index.md, written by hand) from its current --help output,
# leaving the rest of the page as it is: the code block under '## Usage' gets 'PROJECT --help', and the one under each
# '### PROJECT COMMAND' heading (e.g. '### valt archive create') gets that command's --help. If the project's binary
# declares a cliSpec (see rayvn/args), commands not on the page yet are added under '## Other Commands' (before
# '## Recovery'), to be moved to where they belong, and commands on the page it no longer has are reported.
# Args: project pageFile
_refreshProjectCliPage() {
    local project="$1" pageFile="$2"
    local binary="${_rayvnProjects[${project}::project]:-}/bin/${project}"
    [[ -x "${binary}" ]] || { warn "No ${project} binary at" path "${binary}" glue warning "; the CLI page was not refreshed"; return 0; }
    local -a lines=() refreshed=()
    mapfile -t lines < "${pageFile}"
    _addMissingCliCommands "${project}" "${binary}" lines

    local line command='' skipping=0
    for line in "${lines[@]}"; do
        if (( skipping )); then
            [[ ${line} == '```' ]] && { refreshed+=("${line}"); skipping=0; }
            continue
        fi
        refreshed+=("${line}")
        if [[ ${line} == '## Usage' ]]; then
            command="${project}"
        elif [[ ${line} =~ ^'### '("${project}"( [a-z-]+)+)$ ]]; then
            command="${BASH_REMATCH[1]}"
        elif [[ ${line} == '```' && -n ${command} ]]; then
            refreshed+=("${ _cliCommandHelp "${binary}" "${command}"; }")
            command=''
            skipping=1
        elif [[ ${line} == '#'* ]]; then
            command='' # another heading before a code block: nothing to refresh
        fi
    done
    printf '%s\n' "${refreshed[@]}" > "${pageFile}" || fail "could not write" path "${pageFile}"
    show "Refreshed the help on" path "${pageFile}"
    _addCliTableRows "${pageFile}" "${binary}" "${project}"
}

# Adds a section, with an empty code block for _refreshProjectCliPage to fill, for each command in the binary's cliSpec
# that has no '### PROJECT COMMAND' heading in the named array of page lines, under '## Other Commands' (added before
# '## Recovery', or at the end, if not there yet). Warns about headings for commands the binary no longer has. Does
# nothing if the binary has no cliSpec.
# Args: project binary pageLinesRef
_addMissingCliCommands() {
    local project="$1" binary="$2"
    local -n linesRef_=$3
    local -a commands=() missing=()
    # lint-skip-start (gawk program)
    mapfile -t commands < <(gawk '/^declare -gA cliSpec=\(/ { on = 1; next } on && /^\)/ { exit }
                                   on && match($0, /^    \[.([a-z][a-z -]*).\]=/, m) { print m[1] }' "${binary}")
    # lint-skip-end
    (( ${#commands[@]} )) || return 0

    local -A documented=()
    local line command
    for line in "${linesRef_[@]}"; do
        [[ ${line} =~ ^'### '"${project}"' '([a-z][a-z -]*)$ ]] && documented["${BASH_REMATCH[1]}"]=1
    done
    for command in "${commands[@]}"; do
        [[ -v documented["${command}"] ]] || missing+=("${command}")
        unset 'documented[${command}]'
    done
    for command in "${!documented[@]}"; do
        warn "The CLI page documents" bold "${project} ${command}" glue ", which ${project} no longer has; remove it by hand."
    done
    (( ${#missing[@]} )) || return 0

    # Insert at the end of '## Other Commands', or add that section before '## Recovery' (or at the end)

    local -i i at=${#linesRef_[@]} other=-1
    for (( i = 0; i < ${#linesRef_[@]}; i++ )); do
        [[ ${linesRef_[i]} == '## Other Commands' ]] && other=i
    done
    for (( i = other + 1; i < ${#linesRef_[@]}; i++ )); do
        if (( other >= 0 )); then
            [[ ${linesRef_[i]} == '## '* ]] && { at=i; break; }
        else
            [[ ${linesRef_[i]} == '## Recovery' ]] && { at=i; break; }
        fi
    done
    local -a added=()
    (( other >= 0 )) || added+=('## Other Commands' '')
    for command in "${missing[@]}"; do
        added+=("### ${project} ${command}" '' '```' '```' '')
        show "Added" bold "${project} ${command}" "to the CLI page, under Other Commands: move it to where it belongs."
    done
    linesRef_=("${linesRef_[@]:0:${at}}" "${added[@]}" "${linesRef_[@]:${at}}")
}

# Outputs the --help of a command line, e.g. 'valt archive create', run with the given binary, as plain text, with the
# home directory shown as ~ and no blank lines at the start or end. It runs with a temporary home directory and the
# user name 'alex', so that defaults shown from this computer's settings (e.g. the default key) are generic examples,
# not this user's.
# Args: binary commandLine
_cliCommandHelp() {
    local binary="$1"
    local -a words; read -r -a words <<< "$2"
    local home; home=${ makeTempDir; } || fail
    local help; help="${ HOME="${home}" USER=alex "${binary}" "${words[@]:1}" --help 2>&1 < /dev/null; }"
    rm -rf "${home}"
    help="${ stripAnsi "${help}"; }"
    help="${help//${home}/\~}"
    help="${help//${HOME}/\~}"
    while [[ ${help} == $'\n'* ]]; do help="${help#$'\n'}"; done
    while [[ ${help} == *$'\n' ]]; do help="${help%$'\n'}"; done
    printf '%s' "${help}"
}

# Generate nav category pages (e.g. api/scripting.md) for each category in _idxHomeCategoryList.
# Each page has parent: API Reference and has_children: true, making it a collapsible nav group.
_generateCategoryPages() {
    local category slug outFile catOrder=1
    local -A current=()
    for category in "${_idxHomeCategoryList[@]}"; do
        slug="${category,,}"
        slug="${slug// /-}"
        outFile="${_idxDocsDir}/api/${slug}.md"
        current["${outFile}"]=1
        {
            printf '%s\n' '---'
            printf 'layout: default\n'
            printf 'title: "%s"\n' "${category}"
            printf 'parent: API Reference\n'
            printf 'nav_order: %d\n' "${catOrder}"
            printf 'has_children: true\n'
            printf '%s\n' '---'
            [[ -n ${_idxHomeCategoryIntros[${category}]:-} ]] &&
                printf '\n# %s\n\n%s\n' "${category}" "${_idxHomeCategoryIntros[${category}]}"
        } > "${outFile}"
        (( catOrder++ ))
    done
    for outFile in "${_idxDocsDir}"/api/*.md; do # a category page for a category no longer on the home page
        [[ -v current[${outFile}] ]] && continue
        grep -qx 'has_children: true' "${outFile}" && grep -qx 'parent: API Reference' "${outFile}" || continue
        rm -f "${outFile}" && show "Removed" path "${outFile}" "(no longer a category)"
    done
    return 0
}

# Generate a single per-library Jekyll documentation page
_generateLibraryPage() {
    local libFile="$1"
    local projectName="$2"
    local libraryName="$3"
    local navOrder="$4"
    local outFile="${_idxDocsDir}/api/${projectName}-${libraryName}.md"

    local libDescription notesBlock homePageDesc
    homePageDesc="${_idxHomePageDescriptions[${projectName}/${libraryName}]:-}"
    if [[ -n "${homePageDesc}" ]]; then
        libDescription="${homePageDesc}"
    else
        libDescription=${ _extractLibraryDescription "${libFile}"; }
    fi
    notesBlock=${ _extractDocBlock "${libFile}" "notes"; }

    # If the notes block opens with a markdown heading, link to it as its own short paragraph
    # right after the description, rather than folding a parenthetical reference into the
    # description itself (which also doubles as the home-page table cell text, where a "below"
    # reference wouldn't make sense anyway). The anchor is derived the same way kramdown/GFM
    # auto-generate heading ids: lowercase, spaces to hyphens, strip anything else.
    local notesHeading="" notesAnchor=""
    if [[ "${notesBlock}" == '## '* ]]; then
        notesHeading="${notesBlock%%$'\n'*}"
        notesHeading="${notesHeading#'## '}"
        notesAnchor="${notesHeading,,}"
        notesAnchor="${notesAnchor// /-}"
        notesAnchor="${notesAnchor//[^a-z0-9-]/}"
    fi

    local category="${_idxHomePageCategories[${projectName}/${libraryName}]:-}"

    {
        printf '%s\n' '---'
        printf 'layout: default\n'
        printf 'title: "%s/%s"\n' "${projectName}" "${libraryName}"
        if [[ -n "${category}" ]]; then
            printf 'parent: "%s"\n' "${category}"
            printf 'grand_parent: API Reference\n'
        else
            printf 'parent: API Reference\n'
        fi
        printf 'nav_order: %d\n' "${navOrder}"
        printf '%s\n\n' '---'

        printf '# %s/%s\n\n' "${projectName}" "${libraryName}"

        if [[ -n "${libDescription}" ]]; then
            printf '%s\n\n' "${libDescription}"
        fi

        if [[ -n "${notesHeading}" ]]; then
            printf 'See [%s](#%s) below for details.\n\n' "${notesHeading}" "${notesAnchor}"
        fi

        local audience; audience=${ _libraryAudienceNote "${libFile}" "${projectName}"; }
        [[ -n ${audience} ]] && printf '> %s\n\n' "${audience}"

        local hasCategories=0 scanLine
        while IFS= read -r scanLine; do
            [[ "${scanLine}" == '# ◇'* ]] && break
            [[ "${scanLine}" =~ ^#[[:space:]]([A-Z][A-Z\&\ ]+)$ ]] && { hasCategories=1; break; }
        done < "${libFile}"
        local functions; functions=${ _extractFunctions "${libFile}" "${projectName}" "${libraryName}"; }
        (( hasCategories )) || functions=$'## Functions\n\n'"${functions}"
        local -a tableArgs=()
        _libraryHeaderHas "${libFile}" sort && tableArgs+=(--sort)
        _addFunctionTables "${tableArgs[@]}" "${functions}"

        if [[ -n "${notesBlock}" ]]; then
            printf '\n%s\n' "${notesBlock}"
        fi
    } > "${outFile}"

    show "Generated" path "${outFile}"
}

# Succeeds if a library's header, before its first function, has the directive line '#@NAME', e.g. #@sort.
# Args: libFile name
_libraryHeaderHas() {
    local line
    while IFS= read -r line; do
        [[ ${line} == "#@$2" ]] && return 0
        [[ ${line} =~ ^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\) || ${line} == '# ◇'* ]] && return 1
    done < "$1"
    return 1
}

# Outputs the text of a header directive line '#@NAME TEXT' in a library's header (before its first function), e.g. the
# TEXT of '#@audience TEXT'. Returns 1 if there is none. Args: libFile name
_libraryHeaderValue() {
    local line
    while IFS= read -r line; do
        [[ ${line} == "#@$2 "* ]] && { echo "${line#"#@$2 "}"; return 0; }
        [[ ${line} =~ ^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\) || ${line} == '# ◇'* ]] && return 1
    done < "$1"
    return 1
}

# Outputs who a library is for, as a markdown line, if its header says: for #@internal, that it is part of the project's
# implementation and not for scripts; for '#@audience TEXT', the TEXT. Outputs nothing otherwise.
# Args: libFile projectName
_libraryAudienceNote() {
    local text
    if _libraryHeaderHas "$1" internal; then
        echo "**Internal:** this library is part of $2's own implementation. Its functions are not meant to be called" \
             "from your scripts, and may change in any release."
    elif text=${ _libraryHeaderValue "$1" audience; }; then
        echo "**${text%%:*}:**${text#*:}"
    fi
    return 0
}

# Prints a library page's function docs with tables added: under each '## ' section heading, a table of the section's
# functions ('### name()'), each linking to its doc, with the first sentence of the doc; and, if there is more than one
# section, a table of the sections before the first, each linking to its heading. The functions are in source order,
# or with --sort (for a library whose header has #@sort), sorted by name, in both the tables and the docs. Anchors are
# made as kramdown makes heading ids: lowercased, with spaces as hyphens and other characters that are not letters,
# digits or hyphens removed.
# Args: [--sort] functionsMarkdown
_addFunctionTables() {
    local sorted=0
    [[ $1 == --sort ]] && { sorted=1; shift; }
    local -a lines=() titles=() rows=()
    mapfile -t lines <<< "$1"
    local -i i j n=-1 count=${#lines[@]}
    local line name description anchor tail
    for (( i = 0; i < count; i++ )); do
        line="${lines[i]}"
        if [[ ${line} == '## '* ]]; then
            titles+=("${line#'## '}")
            rows+=('')
            (( n++ ))
        elif (( n >= 0 )) && [[ ${line} =~ ^'### '([a-zA-Z_][a-zA-Z0-9_]*)'()'$ ]]; then
            name="${BASH_REMATCH[1]}" description=''
            for (( j = i + 1; j < count; j++ )); do # the doc's first paragraph
                [[ -z ${lines[j]} ]] && { [[ -n ${description} ]] && break; continue; }
                [[ ${lines[j]} == '*'* || ${lines[j]} == '|'* || ${lines[j]} == '#'* || ${lines[j]} == '`'* ]] && break
                description+="${description:+ }${lines[j]}"
            done
            if [[ ${description} =~ [.!?]\ +[A-Z] ]]; then # keep the first sentence: up to the first such break
                description="${description%%"${BASH_REMATCH[0]}"*}${BASH_REMATCH[0]:0:1}"
            fi
            if (( ${#description} > 120 )) && [[ ${description:20} =~ (:|\ —|;)\  ]]; then # a long one: its first clause
                tail="${description:20}"
                description="${description:0:20}${tail%%"${BASH_REMATCH[0]}"*}."
            fi
            description="${description//|/\\|}"
            rows[n]+="${name}"$'\t'"| [**${name}**](#${name,,}) | ${description} |"$'\n'
        fi
    done

    if (( ${#titles[@]} > 1 )); then
        printf '| | |\n|---|---|\n'
        for (( n = 0; n < ${#titles[@]}; n++ )); do
            anchor="${titles[n],,}"
            anchor="${anchor//[^a-z0-9 -]/}"
            anchor="${anchor// /-}"
            j=${ printf '%s' "${rows[n]}" | grep -c $'\t'; }
            printf '| [**%s**](#%s) | %s |\n' "${titles[n]}" "${anchor}" "${ plural ${j} function; }"
        done
        printf '{: .list-table}\n\n'
    fi

    n=-1
    for (( i = 0; i < count; i++ )); do
        printf '%s\n' "${lines[i]}"
        [[ ${lines[i]} == '## '* ]] || continue
        (( n++ ))
        [[ -n ${rows[n]} ]] || continue
        printf '\n| | |\n|---|---|\n'
        if (( sorted )); then
            printf '%s' "${rows[n]}" | sort -f -t $'\t' -k1,1 | cut -f2-
        else
            printf '%s' "${rows[n]}" | cut -f2-
        fi
        printf '{: .list-table}\n'
        (( sorted )) || continue

        # The section's docs, sorted by function name: each from its '### name()' line to the next, or the section's end
        local -a blocks=() names=()
        local -i b=-1
        for (( i++; i < count; i++ )); do
            [[ ${lines[i]} == '## '* ]] && break
            if [[ ${lines[i]} =~ ^'### '([a-zA-Z_][a-zA-Z0-9_]*)'()'$ ]]; then
                (( b++ ))
                names[b]="${BASH_REMATCH[1]}"
                blocks[b]=''
            fi
            (( b >= 0 )) && blocks[b]+="${lines[i]}"$'\n'
            (( b >= 0 )) || printf '%s\n' "${lines[i]}" # e.g. the blank line after the table
        done
        (( i-- ))
        local order
        while IFS=$'\t' read -r _ order; do
            printf '%s' "${blocks[order]}"
        done < <(for (( b = 0; b < ${#names[@]}; b++ )); do printf '%s\t%d\n' "${names[b]}" ${b}; done | sort -f -t $'\t' -k1,1)
    done
}

# Extract the library description from the file preamble (before the first # ◇ or function).
# Filters out shellcheck directives and "Use via: require ..." lines. Returns the last contiguous comment block before the first
# function doc marker or declaration.
_extractLibraryDescription() {
    local libFile="$1"
    local description='' currentBlock='' line

    while IFS= read -r line; do
        [[ "${line}" =~ ^#! ]] && continue
        [[ "${line}" =~ ^#[[:space:]]*shellcheck ]] && continue
        [[ "${line}" =~ ^#[[:space:]]Use\ via: ]] && continue # how to load it, not what it is
        [[ "${line}" =~ ^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\)[[:space:]]*\{ ]] && break
        [[ "${line}" =~ ^#[[:space:]]◇ ]] && break
        [[ "${line}" =~ ^#@ ]] && break # a doc block, e.g. #@notes, follows the description
        if [[ "${line}" =~ ^[[:space:]]*$ ]] || [[ "${line}" == '#' ]]; then
            [[ -n "${currentBlock}" ]] && description="${currentBlock}"
            currentBlock=''
            continue
        fi
        if [[ "${line}" =~ ^#[[:space:]](.*)$ ]]; then
            [[ -n "${currentBlock}" ]] && currentBlock+=$'\n'
            currentBlock+="${BASH_REMATCH[1]}"
        fi
    done < "${libFile}"

    [[ -z "${description}" ]] && [[ -n "${currentBlock}" ]] && description="${currentBlock}"
    printf '%s' "${description}"
}

# Extract a #@doc or #@notes block from a source file
_extractDocBlock() {
    local libFile="$1"
    local marker="$2"
    local inBlock=false
    local content=''

    while IFS= read -r line; do
        if [[ "${line}" == "#@${marker}" ]]; then
            inBlock=true
            continue
        fi
        if [[ "${inBlock}" == true ]]; then
            if [[ "${line}" == '#@end' ]]; then
                break
            fi
            local stripped
            if [[ "${line}" =~ ^#[[:space:]](.*)$ ]]; then
                stripped="${BASH_REMATCH[1]}"
            elif [[ "${line}" == '#' ]]; then
                stripped=''
            else
                break
            fi
            if [[ -z "${content}" ]]; then
                content="${stripped}"
            else
                content+=$'\n'"${stripped}"
            fi
        fi
    done < "${libFile}"

    printf '%s' "${content}"
}

# Generate CLI reference page from rayvn --help output.
# If the file already exists, only adds sections for commands not yet documented.
_generateCliPage() {
    local outFile="${_idxDocsDir}/cli/index.md"
    local rayvnBin; rayvnBin=${ command -v rayvn 2> /dev/null; }

    if [[ -z "${rayvnBin}" ]]; then
        warn "rayvn not found in PATH, skipping CLI page"
        return 0
    fi

    if [[ ! -f "${outFile}" ]]; then
        _initCliPage "${outFile}"
        show "Generated" path "${outFile}"
        return 0
    fi

    _updateCliPageCommands "${outFile}"
    show "Generated" path "${outFile}"
}

# Write the initial CLI page with frontmatter, overview, and a section per command.
_initCliPage() {
    local outFile="$1"
    local helpText; helpText=${ rayvn --help 2>&1; }
    helpText=${ stripAnsi "${helpText}"; }
    {
        printf '%s\n' '---'
        printf 'layout: default\n'
        printf 'title: CLI Reference\n'
        printf 'nav_order: 2\n'
        printf '%s\n\n' '---'

        printf '# rayvn CLI\n\n'
        printf 'rayvn is the command-line tool for managing shared bash libraries and projects. It handles project scaffolding, testing, documentation, publishing, and more.\n\n'

        printf '## Usage\n\n'
        printf '```\n%s\n```\n\n' "${helpText}"
        printf 'PROJECT defaults to the current directory'\''s project when run from within a rayvn project. Most commands accept multiple project names to operate on several at once.\n\n'

        printf '## Commands\n\n'

        local -a cmds=()
        _parseCliCommands cmds
        local cmd
        for cmd in "${cmds[@]}"; do
            _writeCliCommandSection "${cmd}"
        done
    } > "${outFile}"
}

# Write a documentation section for a single CLI command to stdout.
_writeCliCommandSection() {
    local cmd="$1"

    printf '### %s\n\n' "${cmd}"
    if [[ "${cmd}" == 'theme' ]]; then
        printf 'Interactive theme selector. Launches an arrow-key navigation prompt to choose between available themes.\n\n'
        printf '![Theme selector]({{ site.baseurl }}/assets/images/theme-selector.png)\n\n'
        return
    fi

    printf '```\n%s\n```\n\n' "${ _cliCommandHelp rayvn "rayvn ${cmd}"; }"
}

# Replaces each generated help block in cli/index.md with the command's current help, so that the page keeps up with
# changes to the command's spec docs. A generated block is a ``` block straight after a '### CMD' heading (blank lines
# aside) that contains 'Usage: rayvn CMD', or after '## Usage', for 'rayvn --help'; hand-written sections are left
# alone. The file is written only if a block
# changed. Args: outFile
_refreshCliHelpBlocks() {
    local outFile="$1"
    local -a lines=() out=() helpLines=()
    mapfile -t lines < "${outFile}"
    local -i i=0 j n=${#lines[@]} first count refreshed=0
    local cmd block help
    while (( i < n )); do
        out+=("${lines[i]}")
        (( i++ ))
        if [[ ${lines[i - 1]} == '## Usage' ]]; then
            cmd=''
        elif [[ ${lines[i - 1]} =~ ^###[[:space:]]+([a-z][a-z-]*)[[:space:]]*$ ]]; then
            cmd=${BASH_REMATCH[1]}
        else
            continue
        fi
        while (( i < n )) && [[ -z ${lines[i]} ]]; do out+=(''); (( i++ )); done
        (( i < n )) && [[ ${lines[i]} == '```' ]] || continue
        for (( j = i + 1; j < n; j++ )); do [[ ${lines[j]} == '```' ]] && break; done
        (( j < n )) || continue
        first=$(( i + 1 )); count=$(( j - i - 1 ))
        block=${ printf '%s\n' "${lines[@]:${first}:${count}}"; }
        [[ ${block} =~ Usage:\ rayvn${cmd:+ ${cmd}}([[:space:]]|$) ]] || continue
        help=${ _cliCommandHelp rayvn "rayvn${cmd:+ ${cmd}}"; }
        [[ ${help} == "${block}" ]] && continue
        mapfile -t helpLines <<< "${help}"
        out+=('```' "${helpLines[@]}" '```')
        (( refreshed++ ))
        i=$(( j + 1 ))
    done
    (( refreshed )) || return 0
    printf '%s\n' "${out[@]}" > "${outFile}"
    show "Refreshed the help of ${refreshed} command${ (( refreshed == 1 )) && echo '' || echo s; } in cli/index.md"
}

# Parse command names from rayvn --help into the named array.
_parseCliCommands() {
    local -n resultRef_=$1
    local helpText; helpText=${ rayvn --help 2>&1; }
    helpText=${ stripAnsi "${helpText}"; }

    local line inCommands=0
    while IFS= read -r line; do
        [[ "${line}" =~ ^Commands ]] && { inCommands=1; continue; }
        [[ "${line}" =~ ^Options ]] && inCommands=0
        if (( inCommands )) && [[ "${line}" =~ ^[[:space:]]+([a-z][a-z-]*) ]]; then
            resultRef_+=("${BASH_REMATCH[1]}")
        fi
    done <<< "${helpText}"
}

# Add sections to cli/index.md for any commands not yet documented there.
_updateCliPageCommands() {
    local outFile="$1"

    # Find commands already documented
    local -A existingCmds=()
    local line
    while IFS= read -r line; do
        [[ "${line}" =~ ^###[[:space:]]+([a-z][a-z-]*) ]] && existingCmds["${BASH_REMATCH[1]}"]=1
    done < "${outFile}"

    # Find commands now in rayvn --help that are missing from the file
    local -a allCmds=()
    _parseCliCommands allCmds

    local -a newCmds=()
    local cmd
    for cmd in "${allCmds[@]}"; do
        [[ -z "${existingCmds[${cmd}]:-}" ]] && newCmds+=("${cmd}")
    done

    _addCliTableRows "${outFile}"
    _refreshCliHelpBlocks "${outFile}"
    (( ${#newCmds[@]} == 0 )) && return 0

    local last; last=${ tail -n 1 "${outFile}"; }
    [[ -z ${last} ]] || echo >> "${outFile}" # a blank line before the first new heading
    for cmd in "${newCmds[@]}"; do
        _writeCliCommandSection "${cmd}" >> "${outFile}"
    done

    local count=${#newCmds[@]}
    show "Added ${count} new command section${ (( count == 1 )) && echo '' || echo s; } to cli/index.md"
}

# Adds a row to the table under '## Commands' in a CLI page, before its '{: .list-table}' line, for each command in the
# binary's --help that has none, with the description from --help. A row links to the command's section: '#CMD' on
# rayvn's page; on another project's, the first heading for the command, e.g. '### valt archive create' for archive.
# Does nothing if the page has no such table.
# Args: outFile [binary projectName]
_addCliTableRows() {
    local outFile="$1" binary="${2:-rayvn}" projectName="${3:-}"
    local -a lines=()
    mapfile -t lines < "${outFile}"

    local -i i end=-1 inCommands=0
    local -A rows=()
    for (( i = 0; i < ${#lines[@]}; i++ )); do
        if [[ ${lines[i]} == '## Commands' ]]; then
            inCommands=1
        elif (( inCommands )); then
            [[ ${lines[i]} =~ ^'| [**'([a-z][a-z-]*)'**]' ]] && rows["${BASH_REMATCH[1]}"]=1
            [[ ${lines[i]} == '{: .list-table}' ]] && { end=i; break; }
            [[ ${lines[i]} == '#'* ]] && break
        fi
    done
    (( end >= 0 )) || return 0

    local helpText; helpText=${ _cliCommandHelp "${binary}" "${projectName:-rayvn}"; }
    local line cmd description anchor heading inHelpCommands=0
    local -a added=()
    while IFS= read -r line; do
        [[ ${line} =~ ^Commands ]] && { inHelpCommands=1; continue; }
        [[ ${line} =~ ^Options ]] && inHelpCommands=0
        if (( inHelpCommands )) && [[ ${line} =~ ^[[:space:]]+([a-z][a-z-]*)[[:space:]]+(.+)$ ]]; then
            cmd="${BASH_REMATCH[1]}" description="${BASH_REMATCH[2]}"
            [[ -v rows["${cmd}"] ]] && continue
            anchor="${cmd}"
            if [[ -n ${projectName} ]]; then
                anchor="${projectName}-${cmd}"
                for heading in "${lines[@]}"; do
                    if [[ ${heading} == "### ${projectName} ${cmd}" || ${heading} == "### ${projectName} ${cmd} "* ]]; then
                        anchor="${heading#'### '}"; anchor="${anchor// /-}"
                        break
                    fi
                done
            fi
            added+=("| [**${cmd}**](#${anchor}) | ${description} |")
            show "Added" bold "${cmd}" "to the Commands table in" path "${outFile}"
        fi
    done <<< "${helpText}"
    (( ${#added[@]} )) || return 0

    lines=("${lines[@]:0:${end}}" "${added[@]}" "${lines[@]:${end}}")
    printf '%s\n' "${lines[@]}" > "${outFile}" || fail "could not write" path "${outFile}"
}

# Compute a short hash of a string using shasum
# Hashes the named array's strings, setting the second named array to their hashes (the first 16 hex digits of each
# SHA-256 digest), in order. The strings are written to temp files and hashed by a single command, since starting a
# process per string is slow.

_hashStrings() {
    local -n stringsRef_=$1
    local -n hashesRef_=$2
    hashesRef_=()
    (( ${#stringsRef_[@]} )) || return 0
    local dir; dir="${ makeTempDir; }"
    local -a files=()
    local i
    for (( i = 0; i < ${#stringsRef_[@]}; i++ )); do
        printf '%s' "${stringsRef_[${i}]}" > "${dir}/${i}" || fail
        files+=("${dir}/${i}")
    done
    local hash file
    while read -r hash file; do
        hashesRef_+=("${hash:0:16}")
    done < <( "${_idxHashCommand[@]}" "${files[@]}" ) || fail
    (( ${#hashesRef_[@]} == ${#stringsRef_[@]} )) || fail "hashing failed"
    rm -rf "${dir}"
}

# Load stored function hashes from the hash file into _idxStoredHashes.
# Only loads new-format keys (ending in :body or :doc); old-format keys are ignored.
_loadHashes() {
    declare -gA _idxStoredHashes=()
    if [[ -f "${_idxHashFile}" ]]; then
        local line key hash
        while IFS= read -r line; do
            key="${line%:*}"   # everything before the last colon
            hash="${line##*:}" # everything after the last colon
            # Only load new-format keys (ending in :body or :doc)
            [[ "${key}" == *:body || "${key}" == *:doc ]] || continue
            [[ -n "${key}" ]] && _idxStoredHashes["${key}"]="${hash}"
        done < "${_idxHashFile}"
    fi
}

# Save _idxCurrentHashes to the hash file (sorted for stable diffs), keeping the stored hashes of libraries that were
# not scanned this time, so that checking some projects or libraries does not forget the others
_saveHashes() {
    local -A scanned=()
    local key
    for key in "${!_idxCurrentHashes[@]}"; do
        scanned["${key%%:*}"]=1 # project/library
    done
    {
        for key in "${!_idxCurrentHashes[@]}"; do
            echo "${key}:${_idxCurrentHashes[${key}]}"
        done
        for key in "${!_idxStoredHashes[@]}"; do
            [[ -v scanned["${key%%:*}"] ]] || echo "${key}:${_idxStoredHashes[${key}]}"
        done
    } | sort > "${_idxHashFile}"
}

# Keeps the stored hashes of functions, so that they are still reported, e.g. as having stale docs, until their docs are
# changed or updated. Args: key...

_keepStoredHashes() {
    local key
    for key in "$@"; do
        if [[ -v _idxStoredHashes["${key}:body"] ]]; then
            _idxCurrentHashes["${key}:body"]="${_idxStoredHashes[${key}:body]}"
            _idxCurrentHashes["${key}:doc"]="${_idxStoredHashes[${key}:doc]}"
        fi
    done
}

# Sets an array to the indexes of the lines of a file, as mapfile reads it, that can end a function: those that are only
# a }, but not in a heredoc or a string. Args: file resultRef

_findFunctionEnds() {
    local -n functionEndsRef_=$2
    require 'rayvn/lint'
    mapfile -t functionEndsRef_ < <(gawk "${_lintScanner}${_lintFunctionEndsScript}" "$1")
    functionEndsRef_=("${functionEndsRef_[@]/%/-1}") # line numbers start at 1
}

# Extract public function bodies and doc blocks from a library file. Populates
# _idxCurrentHashes with :body and :doc hashes, and appends to _idxChangedFunctions,
# _idxMissingDocs, and _idxStaleDocs as appropriate.
_hashLibFile() {
    local libFile="$1"
    local projectName="$2"
    local libraryName="$3"

    local -a fileLines=()
    while IFS= read -r line; do
        fileLines+=("${line}")
    done < "${libFile}"

    # Collect each public function's key, body, doc and whether it is documented, then hash them all at once

    local -a keys=() hasDocs=() strings=() hashes=()
    local -a functionEnds=()
    _findFunctionEnds "${libFile}" functionEnds
    local i j k m end functionName body doc key bodyHash docHash hasDoc
    for (( i=0; i < ${#fileLines[@]}; i++ )); do
        local line="${fileLines[${i}]}"
        if [[ "${line}" =~ ^([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{ ]]; then
            functionName="${BASH_REMATCH[1]}"
            [[ "${functionName}" =~ ^_ ]] && continue

            # Extract function body
            body="${line}"$'\n'
            if [[ "${line}" =~ \}[[:space:]]*$ ]]; then
                : # single-line function — body is just the declaration line
            else
                for end in "${functionEnds[@]}" ${#fileLines[@]}-1; do
                    (( end > i )) && break
                done
                for (( j=i+1; j <= end; j++ )); do
                    body+="${fileLines[${j}]}"$'\n'
                done
            fi

            # Skip stub functions (no-op body; per spec, stubs must not be documented)
            local part isStub=1
            while IFS= read -r part; do
                local trimmed="${part//[[:space:]]/}"
                [[ "${part}" == "${line}" || -z "${trimmed}" || "${trimmed}" == "}" ]] && continue
                [[ "${trimmed}" =~ ^(:;?|return[0-9]*;?)$ ]] || { isStub=0; break; }
            done <<< "${body}"
            (( isStub )) && continue

            # Extract doc comment block (scan backwards from function declaration)
            doc=''
            hasDoc=0
            k=$(( i - 1 ))
            # Skip blank lines immediately before function
            while (( k >= 0 )) && [[ -z "${fileLines[${k}]}" ]]; do
                (( k -= 1 ))
            done
            # Collect contiguous # lines going backwards
            local -a reversedDocLines=()
            while (( k >= 0 )) && [[ "${fileLines[${k}]}" =~ ^# ]]; do
                reversedDocLines+=("${fileLines[${k}]}")
                (( k -= 1 ))
            done
            # Build doc in forward order and check for ◇
            for (( m=${#reversedDocLines[@]}-1; m >= 0; m-- )); do
                local docLine="${reversedDocLines[${m}]}"
                doc+="${docLine}"$'\n'
                [[ "${docLine}" =~ ^#[[:space:]]◇ ]] && hasDoc=1
            done

            keys+=("${projectName}/${libraryName}:${functionName}")
            hasDocs+=(${hasDoc})
            strings+=("${body}" "${doc}")
        fi
    done

    _hashStrings strings hashes
    for (( i = 0; i < ${#keys[@]}; i++ )); do
        key="${keys[${i}]}"
        hasDoc=${hasDocs[${i}]}
        bodyHash="${hashes[$(( i * 2 ))]}"
        docHash="${hashes[$(( i * 2 + 1 ))]}"
        _idxCurrentHashes["${key}:body"]="${bodyHash}"
        _idxCurrentHashes["${key}:doc"]="${docHash}"

        # Detect missing docs (no # ◇ line)
        if (( ! hasDoc )); then
            _idxMissingDocs+=("${key}")
        else
            # Detect stale: body hash changed but doc hash unchanged
            local storedBody="${_idxStoredHashes[${key}:body]:-}"
            local storedDoc="${_idxStoredHashes[${key}:doc]:-}"
            if [[ -n "${storedBody}" && "${storedBody}" != "${bodyHash}" && "${storedDoc}" == "${docHash}" ]]; then
                _idxStaleDocs+=("${key}")
            fi
        fi

        # Track changed functions (body hash changed vs stored)
        if [[ -v "_idxStoredHashes[${key}:body]" ]] && [[ "${_idxStoredHashes[${key}:body]}" != "${bodyHash}" ]]; then
            _idxChangedFunctions+=("${key}")
        fi
    done
}

# Check all library files for changed functions, report results, and update stored hashes.
# Populates globals: _idxChangedFunctions, _idxMissingDocs, _idxStaleDocs.
# Pass --progress as the first argument to show per-library pass/fail lines.
_checkAndUpdateHashes() {
    local showProgress=0
    [[ $1 == --progress ]] && { showProgress=1; shift; }
    local libFiles=("$@")

    declare -gA _idxCurrentHashes=()
    declare -ga _idxChangedFunctions=()
    declare -ga _idxMissingDocs=()
    declare -ga _idxStaleDocs=()

    _loadHashes

    local libFile projectName libraryName
    for libFile in "${libFiles[@]}"; do
        _libFileNames "${libFile}" projectName libraryName
        local prevMissing=${#_idxMissingDocs[@]} prevStale=${#_idxStaleDocs[@]}
        _hashLibFile "${libFile}" "${projectName}" "${libraryName}"
        if (( showProgress )); then
            local newIssues=$(( (${#_idxMissingDocs[@]} - prevMissing) + (${#_idxStaleDocs[@]} - prevStale) ))
            if (( newIssues > 0 )); then
                show bold "  ${projectName}/${libraryName}" "${errorCrossMark}" error "${ plural "${newIssues}" issue; }"
            else
                show bold "  ${projectName}/${libraryName}" "${successCheckMark}"
            fi
        fi
    done

    local isFirstRun=false
    (( ${#_idxStoredHashes[@]} == 0 )) && isFirstRun=true

    if (( ${#_idxChangedFunctions[@]} > 0 )); then
        echo
        show warning "${ plural ${#_idxChangedFunctions[@]} function; } changed since last index:"
        local key
        for key in "${_idxChangedFunctions[@]}"; do
            show "  " bold "${key}"
        done
    elif [[ "${isFirstRun}" == false ]]; then
        echo
        show success "No function body changes detected"
    fi

    if (( ${#_idxMissingDocs[@]} > 0 )); then
        echo
        show warning "${ plural ${#_idxMissingDocs[@]} 'public function'; } missing ◇ doc comment:"
        local key
        for key in "${_idxMissingDocs[@]}"; do
            show "  " bold "${key}"
        done
    fi

    if (( ${#_idxStaleDocs[@]} > 0 )); then
        echo
        show warning "${ plural ${#_idxStaleDocs[@]} 'public function'; } may have stale docs (body changed, doc unchanged):"
        local key
        for key in "${_idxStaleDocs[@]}"; do
            show "  " bold "${key}"
        done
    fi
}

# Extract candidate command words from bash source files.
# Splits lines on command boundaries (|, ||, &&, ;), strips variable assignments,
# and prints the first word of each segment (skipping bash keywords/builtins).
# Output may contain duplicates; pipe through sort -u.
# Args: sourceFiles...
_findDepsExtractCommands() {
    gawk '
        BEGIN {
            inSingleQuote = 0
            n = split("if then else elif fi for while until do done case esac in select function return exit break continue declare local typeset readonly export unset eval exec source read readarray mapfile test bg fg jobs wait trap kill disown cd pwd pushd popd alias unalias type command which builtin true false shift set shopt time coproc getopts hash umask ulimit enable help history printf echo", arr, " ")
            for (i=1; i<=n; i++) skip[arr[i]] = 1 # lint-ok
        }
        BEGINFILE { inSingleQuote = 0; heredocEnd = "" }
        # Skip the body of a heredoc (e.g. a script or page written to a file), up to its terminator line
        heredocEnd != "" {
            t = $0
            if (heredocDash) sub(/^\t+/, "", t)
            if (t == heredocEnd) heredocEnd = ""
            next
        }
        !/^[[:space:]]*#/ && !/<<</ && match($0, /<<(-?)[[:space:]]*["\x27]?([A-Za-z_][A-Za-z0-9_]*)["\x27]?/, hd) {
            heredocEnd = hd[2]; heredocDash = (hd[1] == "-") # the rest of this line is scanned below
        }
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*$/ { next }
        {
            line = $0
            gsub(/^[[:space:]]+/, "", line)
            if (line ~ /^#!/) next
            # Skip content inside multi-line single-quoted strings (e.g. embedded awk/sed scripts)
            if (inSingleQuote) {
                if (index(line, "\x27") > 0) {
                    sub(/^[^\x27]*\x27/, "", line)
                    inSingleQuote = 0
                    if (line == "" || line ~ /^[[:space:]]*$/) next
                } else {
                    next
                }
            }
            # Drop escaped quotes (e.g. in a regex), which neither open nor close a string
            gsub(/\\["\x27]/, "", line)
            # Strip complete double-quoted strings first so apostrophes inside them
            # (e.g. "it'"'"'s", "directory'"'"'s") don'"'"'t trigger false single-quote tracking
            dq = "\x22"
            dqPat = dq "[^" dq "]*" dq
            while (match(line, dqPat)) { # lint-ok
                line = substr(line, 1, RSTART - 1) " " substr(line, RSTART + RLENGTH)
            }
            # Strip a trailing comment (a # after whitespace, outside single quotes), so that an apostrophe in it (e.g.
            # "project'"'"'s") does not open a single quote
            if (match(line, /[[:space:]]#/)) {
                prefix = substr(line, 1, RSTART - 1)
                if (gsub(/\x27/, "&", prefix) % 2 == 0) line = prefix
            }
            # Strip complete inline single-quoted strings (e.g. '"'"'pattern'"'"', '"'"'literal'"'"')
            while (match(line, /\x27[^\x27]*\x27/)) { # lint-ok
                line = substr(line, 1, RSTART - 1) " " substr(line, RSTART + RLENGTH)
            }
            # If an unclosed single quote remains, it opens a multi-line embedded script
            if (index(line, "\x27") > 0) {
                sub(/\x27.*$/, "", line)
                inSingleQuote = 1
            }
            # Strip a case pattern with several labels (e.g. "idea | code) wait=1"), before splitting on | makes all but
            # the last label look like commands
            sub(/^[A-Za-z0-9_.*-]+([[:space:]]*\|[[:space:]]*[A-Za-z0-9_.*-]+)+[[:space:]]*\)/, "", line)
            gsub(/\|\|?|&&|;/, "\n", line)
            n = split(line, segs, "\n")
            for (i=1; i<=n; i++) {
                seg = segs[i]
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", seg)
                if (seg == "") continue
                if (seg ~ /^#/) continue
                if (seg ~ /^[0-9]*[<>]/) continue
                # Skip arithmetic compound commands and their fragments split on && inside (( ))
                if (seg ~ /^\(\(/ || seg ~ /\)\)[[:space:]]*$/) continue
                # Skip case statement pattern labels: word) or word|word)
                if (seg ~ /^[A-Za-z][A-Za-z0-9_.-]*\)/) continue
                while (seg ~ /^[A-Za-z_][A-Za-z0-9_]*[+]?=/) {
                    if (seg ~ /^[A-Za-z_][A-Za-z0-9_]*[+]?="/) {
                        # Double-quoted value: strip complete pair or entire remainder
                        if (seg ~ /^[A-Za-z_][A-Za-z0-9_]*[+]?="[^"]*"/) {
                            sub(/^[A-Za-z_][A-Za-z0-9_]*[+]?="[^"]*"[ \t]*/, "", seg)
                        } else {
                            seg = ""; break
                        }
                    } else {
                        sub(/^[A-Za-z_][A-Za-z0-9_]*[+]?=[^ \t]*[ \t]*/, "", seg)
                    }
                }
                if (match(seg, /^([A-Za-z][A-Za-z0-9_.-]*)/, m)) { # lint-ok
                    word = m[1]
                    if (!(word in skip)) print word "\t" FILENAME "\t" FNR # lint-ok
                }
            }
        }
    ' "$@"
}

# Load known function names from the rayvn compact index and project source files
# into a nameref associative array.
# Args: projectRoot knownFunctionsRef
_findDepsLoadFunctions() {
    local projectRoot="$1"
    local -n functionsRef_="$2"

    # From rayvn compact function index
    local compactFile="${HOME}/.config/rayvn/rayvn-functions-compact.txt"
    if [[ -f "${compactFile}" ]]; then
        local line fnName
        while IFS= read -r line; do
            [[ "${line}" =~ ^# ]] && continue
            fnName="${line%% *}"
            [[ -n ${fnName} ]] && functionsRef_["${fnName}"]=1
        done < "${compactFile}"
    fi

    # From rayvn.up (defines bootstrap functions like require, fail, configure)
    local rayvnUp; rayvnUp=${ command -v rayvn.up 2> /dev/null; }
    if [[ -n "${rayvnUp}" && -f "${rayvnUp}" ]]; then
        local line
        while IFS= read -r line; do
            if [[ "${line}" =~ ^([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{ ]]; then
                functionsRef_["${BASH_REMATCH[1]}"]=1
            fi
        done < "${rayvnUp}"
    fi

    # From project source files
    local f line
    for f in "${projectRoot}/bin"/* "${projectRoot}/lib"/*.sh; do
        [[ -f "${f}" ]] || continue
        while IFS= read -r line; do
            if [[ "${line}" =~ ^([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{ ]]; then
                functionsRef_["${BASH_REMATCH[1]}"]=1
            fi
        done < "${f}"
    done
}

# Return 0 if a word is a likely external command (not a builtin, system tool, or known function).
# Args: word knownFunctionsRef projectName
_findDepsIsExternal() {
    local word="$1"
    local -n functionsRef_="$2"
    local projectName="$3"

    # Skip non-command patterns (paths, flags, numbers, brackets, uppercase-initial tokens)
    [[ "${word}" =~ [/] ]] && return 1
    [[ "${word}" =~ ^[-0-9\[\{\(] ]] && return 1
    [[ "${word}" =~ ^[A-Z] ]] && return 1  # shell commands don't start with uppercase (filters Ruby class refs etc.)

    # Skip known rayvn/project functions
    [[ -n ${functionsRef_["${word}"]+defined} ]] && return 1

    # Skip the project binary itself (self-reference)
    [[ "${word}" == "${projectName}" ]] && return 1

    # Skip standard POSIX/system tools universally available on macOS and Linux
    case "${word}" in
        awk|sed)                                               return 1 ;; # warned earlier with file:line context
        nix|git|grep|egrep|fgrep|find|xargs)                  return 1 ;;
        cat|head|tail|sort|uniq|wc|tr|cut|paste|tee)         return 1 ;;
        date|mkdir|rmdir|rm|mv|cp|ln|chmod|chown|touch)      return 1 ;;
        diff|cmp|patch|stat|file|ls|df|du|mount|umount|ps|lsof|install) return 1 ;;
        openssl|base64|shasum|md5sum|sha256sum|sha512sum)     return 1 ;;
        env|uname|hostname|id|whoami|su|sudo)                 return 1 ;;
        tar|gzip|gunzip|bzip2|xz|zip|unzip)                  return 1 ;;
        pgrep|pkill|ssh|scp|sftp|rsync|make|cmake)           return 1 ;;
        python|python3|ruby|perl|java|ldd|strace)            return 1 ;;
        # Bundled tools (provided by their parent package, not standalone Nix deps)
        npm|npx|pip|pip3|gem|cargo|mvn|gradle|node)         return 1 ;;
        # macOS brew aliases for GNU tools — Linux equivalents are the same binary name
        gsed|gawk|gfind|gxargs|gstat|greadlink)              return 1 ;;
        # coreutils/terminal utilities always available
        basename|dirname|realpath|readlink|mktemp|mkfifo)    return 1 ;;
        sleep|usleep|true|false|yes|echo|printf|nl|split)    return 1 ;;
        tty|stty|clear|reset|tput|script|cols|rows)          return 1 ;;
        expr|seq|od|xxd|strings|nm|strip)                    return 1 ;;
        # macOS-specific system tools
        open|security|osascript|launchctl|defaults|plutil)   return 1 ;;
        brew)                                                return 1 ;; # the package manager, used to install deps
        sw_vers|system_profiler|diskutil|hdiutil|ditto)      return 1 ;;
        # Network utilities treated as system tools
        nc|netcat|ncat|curl_cmd)                             return 1 ;;
    esac

    return 0
}

# Add a new pkgs.NAME entry to the runtimeDeps block in a flake.nix file.
# Inserts before the first closing ] of the runtimeDeps array.
# Args: flakeFile pkgName
_findDepsAddToFlake() {
    local flakeFile="$1"
    local pkgName="$2"
    local tmpFile="${flakeFile}.fdtmp"

    gawk -v pkg="${pkgName}" '
        BEGIN { inDeps=0; depth=0; inserted=0 }
        {
            if (!inserted && /runtimeDeps[[:space:]]*=/) inDeps=1
            if (inDeps && !inserted) {
                n = split($0, chars, "")
                for (i=1; i<=n; i++) {
                    if (chars[i] == "[") depth++
                    else if (chars[i] == "]") {
                        depth--
                        if (depth == 0) {
                            print "          pkgs." pkg
                            inserted=1
                            inDeps=0
                            break
                        }
                    }
                }
            }
            print
        }
    ' "${flakeFile}" > "${tmpFile}" && mv "${tmpFile}" "${flakeFile}"
}
