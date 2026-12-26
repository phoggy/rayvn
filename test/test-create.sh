#!/usr/bin/env bash
# shellcheck disable=SC2155

# Tests for 'rayvn new project', 'rayvn new script', 'rayvn new library', 'rayvn new test', 'rayvn new KIND' (a kind
# of file the project or a dependency offers), and 'rayvn -v'.

main() {
    init "$@"

    testNewProject
    testNewProjectUnknownOwner
    testNewScript
    testNewLibrary
    testNewLibraryInRenamedCheckout
    testNewTest
    testNewHyphenatedNames
    testNewRefusesBadNames
    testNewTestFromReadOnlyTemplate
    testNewFromDependency
    testNewFromOwnTemplate
    testNewUnknownType
    testNewKindNamedAsRayvnType
    testNewKindFromTwoProjects
    testNewBadTemplates
    testVersion

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Create a clean work directory for this test run
    declare -grx workDir="${ tempDirPath; }/test-create"
    rm -rf "${workDir}"
    mkdir -p "${workDir}"

}

# Puts a gh on PATH that is logged in to the given account, or, with none, is not logged in.

useFakeGh() {
    local account="${1:-}" fakeBin; fakeBin="${ makeTempDir; }"
    if [[ -n ${account} ]]; then
        printf '#!/usr/bin/env bash\n[[ $1 == api ]] && echo %q\nexit 0\n' "${account}" > "${fakeBin}/gh"
    else
        printf '#!/usr/bin/env bash\nexit 1\n' > "${fakeBin}/gh"
    fi
    chmod +x "${fakeBin}/gh"
    PATH="${fakeBin}:${PATH}"
}

# The GitHub account in a new project's files is the one gh is logged in to

testNewProject() {
    (
        local projectName="testproj"
        local projectDir="${workDir}/${projectName}"

        cd "${workDir}" || exit 1
        useFakeGh 'alex'
        rayvn new project "${projectName}" --local > /dev/null 2>&1
        local exitCode=$?
        assertEqual "${exitCode}" "0" "rayvn new project exit code"

        # Verify directory structure

        assertDirectory "${projectDir}"
        assertDirectory "${projectDir}/bin"
        assertDirectory "${projectDir}/lib"
        assertDirectory "${projectDir}/.git"

        # Verify generated files exist

        assertFileExists "${projectDir}/rayvn.pkg"
        assertFileExists "${projectDir}/bin/${projectName}"
        assertFileExists "${projectDir}/lib/example.sh"
        assertFileExists "${projectDir}/README.md"
        assertFileExists "${projectDir}/flake.nix"

        # Verify bin script is executable

        [[ -x "${projectDir}/bin/${projectName}" ]] || fail "bin/${projectName} should be executable"

        # Verify rayvn.pkg content

        assertInFile "projectName='testproj'" "${projectDir}/rayvn.pkg"
        assertInFile "projectVersion=" "${projectDir}/rayvn.pkg"
        assertInFile "docsWorktree='../testproj-pages'" "${projectDir}/rayvn.pkg"
        ! grep -q '\${' "${projectDir}/rayvn.pkg" || fail "a variable is not filled in"

        # Verify bin script content

        assertInFile "#!/usr/bin/env rayvn-bash" "${projectDir}/bin/${projectName}"
        assertInFile "source rayvn.up" "${projectDir}/bin/${projectName}"
        assertInFile "'testproj'" "${projectDir}/bin/${projectName}"
        assertInFile "myExampleLibraryFunction" "${projectDir}/bin/${projectName}"

        # Verify lib/example.sh content

        assertInFile "myExampleLibraryFunction" "${projectDir}/lib/example.sh"
        assertInFile "'testproj/example'" "${projectDir}/lib/example.sh"
        assertInFile "_init_testproj_example" "${projectDir}/lib/example.sh"

        # Verify README.md content

        assertInFile "# testproj" "${projectDir}/README.md"
        assertInFile "nix profile add github:alex/testproj" "${projectDir}/README.md"
        assertInFile "nix run github:alex/testproj" "${projectDir}/README.md"
        assertInFile "nix build" "${projectDir}/README.md"
        assertInFile "rayvn" "${projectDir}/README.md"
        assertInFile "dtr.mn/determinate-nix" "${projectDir}/README.md"
        assertInFile "install.determinate.systems/nix" "${projectDir}/README.md"
        assertInFile "nixos.org/nix/install" "${projectDir}/README.md"

        # Verify flake.nix content

        assertInFile 'description = "testproj' "${projectDir}/flake.nix"
        assertInFile 'pname = "testproj"' "${projectDir}/flake.nix"
        assertInFile 'rayvn.url = "github:phoggy/rayvn"' "${projectDir}/flake.nix"
        assertInFile 'homepage = "https://github.com/alex/testproj"' "${projectDir}/flake.nix"
        assertInFile "projectVersion=" "${projectDir}/flake.nix"
        assertInFile "projectReleaseDate=" "${projectDir}/flake.nix"
        assertInFile "projectFlake=" "${projectDir}/flake.nix"
        assertInFile "projectBuildRev=" "${projectDir}/flake.nix"
        assertInFile "projectNixpkgsRev=" "${projectDir}/flake.nix"

        # Verify formula directory and file exist

        assertDirectory "${projectDir}/formula"
        assertFileExists "${projectDir}/formula/${projectName}.rb"

        # Verify formula content

        assertInFile "class Testproj < Formula" "${projectDir}/formula/${projectName}.rb"
        assertInFile 'homepage "https://github.com/alex/testproj"' "${projectDir}/formula/${projectName}.rb"
        assertInFile '{URL}' "${projectDir}/formula/${projectName}.rb"
        assertInFile '{SHA256}' "${projectDir}/formula/${projectName}.rb"
        assertInFile '{DEPENDS_ON}' "${projectDir}/formula/${projectName}.rb"
        assertInFile 'bin.install "bin/testproj"' "${projectDir}/formula/${projectName}.rb"

        # Verify git repo has at least one commit

        local commitCount
        commitCount=${ git -C "${projectDir}" rev-list --count HEAD 2> /dev/null; }
        (( commitCount >= 1 )) || fail "project should have at least one git commit"

    ) || exit 1
}

# Without a GitHub account, a new project's files have a placeholder for it, and it says to replace it

testNewProjectUnknownOwner() {
    (
        cd "${workDir}" || exit 1
        useFakeGh
        local output; output="${ rayvn new project noowner --local 2>&1; }" || fail "rayvn new project failed: ${output}"
        assertContains 'Replace YOUR_GITHUB_USER with your GitHub account' "${ stripAnsi "${output}"; }"
        local file
        for file in README.md flake.nix formula/noowner.rb; do
            assertInFile 'YOUR_GITHUB_USER/noowner' "noowner/${file}"
        done
        assertContains 'git remote add origin https://github.com/YOUR_GITHUB_USER/noowner.git' "${output}"
    ) || fail
}

testNewScript() {
    (
        cd "${workDir}/testproj" || exit 1

        rayvn new script myscript > /dev/null 2>&1
        local exitCode=$?
        assertEqual "${exitCode}" "0" "rayvn new script exit code"

        local scriptFile="${workDir}/testproj/bin/myscript"

        # Verify script file exists and is executable

        assertFileExists "${scriptFile}"
        [[ -x "${scriptFile}" ]] || fail "bin/myscript should be executable"

        # Verify content has rayvn-bash shebang, rayvn bootstrap, and project name

        assertInFile "#!/usr/bin/env rayvn-bash" "${scriptFile}"
        assertInFile "source rayvn.up" "${scriptFile}"
        assertInFile "'testproj'" "${scriptFile}"

        # Verify git tracked

        local tracked
        tracked=${ git ls-files "bin/myscript"; }
        [[ -n "${tracked}" ]] || fail "myscript should be git tracked"

    ) || exit 1
}

testNewLibrary() {
    (
        cd "${workDir}/testproj" || exit 1

        rayvn new library mylib > /dev/null 2>&1
        local exitCode=$?
        assertEqual "${exitCode}" "0" "rayvn new library exit code"

        local libraryFile="${workDir}/testproj/lib/mylib.sh"

        # Verify library file exists

        assertFileExists "${libraryFile}"

        # Verify content has qualified name, init function, and public function

        assertInFile "testproj/mylib" "${libraryFile}"
        assertInFile "_init_testproj_mylib" "${libraryFile}"
        assertInFile "myMylibLibraryFunction" "${libraryFile}"

        # Verify git tracked

        local tracked
        tracked=${ git ls-files "lib/mylib.sh"; }
        [[ -n "${tracked}" ]] || fail "mylib.sh should be git tracked"

    ) || exit 1
}

# The project's name is that in rayvn.pkg, not the checkout's directory

testNewLibraryInRenamedCheckout() {
    (
        cd "${workDir}" || exit 1
        useFakeGh 'alex'
        rayvn new project renamed --local > /dev/null 2>&1 || fail
        mv renamed renamed-main && cd renamed-main || fail
        rayvn new library util > /dev/null 2>&1 || fail
        assertInFile '_init_renamed_util()' lib/util.sh
        assertInFile "'renamed/util'" lib/util.sh
        gsed -i 's/^projectName=.*/projectName=renamed/' rayvn.pkg || fail
        rayvn new library plain > /dev/null 2>&1 || fail "an unquoted projectName must work"
        assertInFile '_init_renamed_plain()' lib/plain.sh
    ) || fail
}

testNewTest() {
    (
        cd "${workDir}/testproj" || exit 1

        rayvn new test mytest > /dev/null 2>&1
        local exitCode=$?
        assertEqual "${exitCode}" "0" "rayvn new test exit code"

        local testFile="${workDir}/testproj/test/test-mytest.sh"

        assertFileExists "${testFile}"
        [[ -x "${testFile}" ]] || fail "test/test-mytest.sh should be executable"

        assertInFile "#!/usr/bin/env bash" "${testFile}"
        assertInFile "source rayvn.up 'rayvn/test'" "${testFile}"
        assertInFile "main" "${testFile}"

        local tracked
        tracked=${ git ls-files "test/test-mytest.sh"; }
        [[ -n "${tracked}" ]] || fail "test-mytest.sh should be git tracked"

    ) || exit 1
}

# The README's own examples: a library's functions are named in camelCase, and it loads

testNewHyphenatedNames() {
    (
        cd "${workDir}/testproj" || exit 1
        local output; output="${ rayvn new script my-script 2>&1; }" || fail "${output}"
        output="${ rayvn new test my-test 2>&1; }" || fail "${output}"
        output="${ rayvn new library my-lib 2>&1; }" || fail "${output}"
        output="${ rayvn new library my_other 2>&1; }" || fail "${output}"
        assertInFile 'myMyLibLibraryFunction()' lib/my-lib.sh
        assertInFile '_init_testproj_my-lib()' lib/my-lib.sh
        assertInFile 'myMyOtherLibraryFunction()' lib/my_other.sh
        printf '%s\n' '#!/usr/bin/env rayvn-bash' "source rayvn.up 'testproj/my-lib' 'testproj/my_other'" \
            myMyLibLibraryFunction myMyOtherLibraryFunction > bin/uses-libs
        chmod +x bin/uses-libs
        PATH="${PWD}/bin:${PATH}"
        output="${ uses-libs 2>&1; }" || fail "the libraries must load: ${output}"
        assertContains '_myMyLibPrivateFunction here!' "${output}"
        assertContains '_myMyOtherPrivateFunction here!' "${output}"
        output="${ rayvn lint testproj/my-lib testproj/my_other 2>&1; }" || fail "a new library must pass lint: ${output}"
    ) || fail
}

testNewRefusesBadNames() {
    (
        cd "${workDir}/testproj" || exit 1
        local kind name output before
        before="${ find "${workDir}" -not -path '*/.git/*' | sort; }"
        for kind in script library test; do
            for name in 'two words' sub/dir ../../escape .hidden 'x;y'; do
                output="${ rayvn new "${kind}" "${name}" 2>&1; }" && fail "rayvn new ${kind} '${name}' must fail"
                assertContains 'NAME must be letters, digits' "${ stripAnsi "${output}"; }"
            done
        done
        cd "${workDir}" || exit 1
        output="${ rayvn new project rayvn --local 2>&1; }" && fail "a project cannot have the name of another"
        assertContains 'there is a rayvn project named rayvn already' "${ stripAnsi "${output}"; }"
        mkdir -p "${workDir}/named/bin" && printf "projectName='noexec'\n" > "${workDir}/named/rayvn.pkg" || fail
        output="${ PATH="${workDir}/named/bin:${PATH}" rayvn new project noexec --local 2>&1; }" &&
            fail "nor of one without an executable of its name"
        rm -r "${workDir}/named" || fail
        output="${ rayvn new project my-name --local 2>&1; }" && fail "a project's name cannot have a hyphen"
        assertContains "must be letters, digits and '_'" "${ stripAnsi "${output}"; }"
        assertEqual "${before}" "${ find "${workDir}" -not -path '*/.git/*' | sort; }" "nothing must be made"
    ) || fail
}

# As in the Nix store: the new test must be writable

testNewTestFromReadOnlyTemplate() {
    (
        local copy="${workDir}/installed"
        mkdir "${copy}" && cp -R "${rayvnHome}/bin" "${rayvnHome}/lib" "${rayvnHome}/etc" "${rayvnHome}/rayvn.pkg" "${copy}" || fail
        chmod 444 "${copy}/etc/templates/"* || fail
        cd "${workDir}/testproj" || exit 1
        local output; output="${ PATH="${copy}/bin:${PATH}" rayvn new test editable 2>&1; }" || fail "${output}"
        [[ -w test/test-editable.sh && -x test/test-editable.sh ]] || fail "the new test must be writable and executable"
    ) || fail
}

# Makes a rayvn project NAME in workDir that offers the kind widget, puts its bin on PATH, and adds it to testproj's
# flake.nix runtimeDeps, with notaprojectPkg, a local package on PATH that is not a rayvn project, and missingprojPkg,
# which is not on PATH. Call in a subshell.

useDependency() {
    local name="$1" kind="${2:-widget}"
    local root="${workDir}/${name}"
    mkdir -p "${root}/bin" "${root}/etc/templates" || fail
    printf '#!/usr/bin/env bash\n' > "${root}/bin/${name}" && chmod +x "${root}/bin/${name}" || fail
    printf "projectName='%s'\nprojectVersion='0.1.0'\n" "${name}" > "${root}/rayvn.pkg" || fail
    cat > "${root}/etc/templates/${kind}-template.sh" <<'EOF' || fail
#!/usr/bin/env bash
# rayvn:new lib/widget-${newName}.sh

# A widget. Use via: require ${qualifiedName}

widget${newNameInitialCap}Open() {
    local name="$1" # a variable of the same name as NAME's is left alone
    echo "${name}"
}

_init_${projectName}_${libraryName}() { :; }
EOF
    cat > "${root}/etc/templates/${kind}-test-template.sh" <<'EOF' || fail
#!/usr/bin/env bash
# rayvn:new test/test-widget-${newName}.sh
source rayvn.up 'rayvn/test' ${qualifiedName}
EOF
    local notProjectBin="${workDir}/notaproject/bin"
    mkdir -p "${notProjectBin}" || fail
    printf '#!/usr/bin/env bash\n' > "${notProjectBin}/notaproject" && chmod +x "${notProjectBin}/notaproject" || fail
    PATH="${root}/bin:${notProjectBin}:${PATH}"
    local flake="${workDir}/testproj/flake.nix"
    grep -q "^          ${name}Pkg$" "${flake}" ||
        gsed -i "s/^          rayvnPkg\$/          rayvnPkg\n          ${name}Pkg\n          notaprojectPkg\n          missingprojPkg/" \
            "${flake}" || fail
    grep -q "^          ${name}Pkg$" "${flake}" || fail "could not add ${name}Pkg to ${flake}"
}

# A kind of file a dependency offers is created from its template, with a test from its test template

testNewFromDependency() {
    (
        cd "${workDir}/testproj" || exit 1
        useDependency depproj

        local output; output="${ rayvn new widget foo 2>&1; }" || fail "rayvn new widget failed: ${output}"
        output="${ stripAnsi "${output}"; }"
        assertContains "Created lib/widget-foo.sh" "${output}"
        assertContains "Created test/test-widget-foo.sh" "${output}"

        local libraryFile="lib/widget-foo.sh" testFile="test/test-widget-foo.sh"
        assertFileExists "${libraryFile}"
        assertInFile "require 'testproj/widget-foo'" "${libraryFile}"
        assertInFile "widgetFooOpen()" "${libraryFile}"
        assertInFile '    echo "${name}"' "${libraryFile}"
        assertInFile "_init_testproj_widget-foo()" "${libraryFile}"
        assertNotInFile "rayvn:new" "${libraryFile}"
        [[ -x ${libraryFile} ]] && fail "${libraryFile} should not be executable"

        assertFileExists "${testFile}"
        [[ -x ${testFile} ]] || fail "${testFile} should be executable"
        assertInFile "source rayvn.up 'rayvn/test' 'testproj/widget-foo'" "${testFile}"
        assertNotInFile "rayvn:new" "${testFile}"

        [[ -n ${ git ls-files "${libraryFile}"; } ]] || fail "${libraryFile} should be git tracked"
        [[ -n ${ git ls-files "${testFile}"; } ]] || fail "${testFile} should be git tracked"

        local before; before="${ cksum < "${libraryFile}"; }"
        output="${ rayvn new widget foo 2>&1; }" && fail "rayvn new widget should fail when the file exists"
        assertContains "already exists" "${ stripAnsi "${output}"; }"
        assertEqual "${before}" "${ cksum < "${libraryFile}"; }" "an existing file is left alone"

        # If its test exists, nothing is made

        touch "test/test-widget-baz.sh" || fail
        output="${ rayvn new widget baz 2>&1; }" && fail "rayvn new widget should fail when its test exists"
        assertFileDoesNotExist "lib/widget-baz.sh"
        return 0
    ) || exit 1
}

# A kind of file the project offers itself, in its own etc/templates, is created from its template too

testNewFromOwnTemplate() {
    (
        cd "${workDir}/testproj" || exit 1
        mkdir -p etc/templates || fail
        printf '#!/usr/bin/env bash\n# rayvn:new lib/gizmo-${newName}.sh\n_init_${projectName}_${libraryName}() { :; }\n' \
            > etc/templates/gizmo-template.sh || fail
        local output; output="${ rayvn new gizmo foo 2>&1; }"
        rm -r etc/templates || fail # so that the other tests do not see the kind
        assertContains "Created lib/gizmo-foo.sh" "${ stripAnsi "${output}"; }"
        assertInFile "_init_testproj_gizmo-foo()" "lib/gizmo-foo.sh"
        return 0
    ) || exit 1
}

# An unknown TYPE fails, listing the kinds there are

testNewUnknownType() {
    (
        cd "${workDir}/testproj" || exit 1
        useDependency depproj
        local output; output="${ rayvn new gadget foo 2>&1; }" && fail "rayvn new gadget should fail"
        output="${ stripAnsi "${output}"; }"
        assertContains "unknown TYPE 'gadget'" "${output}"
        assertContains "widget (from depproj)" "${output}"
        assertContains "not found on PATH, so not looked in: missingproj)" "${output}"
        [[ ${output} != *notaproject* ]] || fail "notaproject is on PATH, so should not be listed as not found: ${output}"
        assertFileDoesNotExist "lib/gadget-foo.sh"

        # Outside a project, it says what TYPE can be, not that the directory is not a project

        cd "${workDir}" || exit 1
        output="${ rayvn new projetc foo 2>&1; }" && fail "rayvn new projetc should fail"
        assertContains "unknown TYPE 'projetc': it must be project, script, library or test" "${ stripAnsi "${output}"; }"
    ) || exit 1
}

# Templates that say nothing or the wrong thing about where to create the file fail, as does a NAME that is not
# a name, and nothing is created

testNewBadTemplates() {
    (
        cd "${workDir}/testproj" || exit 1
        useDependency depproj
        local templates="${workDir}/depproj/etc/templates"
        printf '#!/usr/bin/env bash\n' > "${templates}/nodirective-template.sh" || fail
        printf '# rayvn:new ../escape-${newName}.sh\n' > "${templates}/escape-template.sh" || fail
        printf '# rayvn:new lib/${projectName}-${newName}.sh\n' > "${templates}/othervar-template.sh" || fail

        local output
        output="${ rayvn new nodirective x 2>&1; }" && fail "a template with no rayvn:new line should fail"
        assertContains "no '# rayvn:new PATH' line" "${ stripAnsi "${output}"; }"
        output="${ rayvn new escape x 2>&1; }" && fail "a template path out of the project should fail"
        assertContains "must be within the project" "${ stripAnsi "${output}"; }"
        assertFileDoesNotExist "${workDir}/escape-x.sh"
        output="${ rayvn new othervar x 2>&1; }" && fail "a template path with another variable should fail"
        assertContains "can only use \${newName}" "${ stripAnsi "${output}"; }"
        output="${ rayvn new widget 'a b' 2>&1; }" && fail "an invalid NAME should fail"
        assertContains "NAME must be letters, digits" "${ stripAnsi "${output}"; }"
        assertFileDoesNotExist "lib/widget-a b.sh"

        assertFileDoesNotExist 'lib/${projectName}-x.sh'
        assertFileDoesNotExist "lib/testproj-x.sh"
        rm "${templates}/nodirective-template.sh" "${templates}/escape-template.sh" "${templates}/othervar-template.sh" ||
            fail
    ) || exit 1
}

# A kind with the name of one of rayvn's own types fails

testNewKindNamedAsRayvnType() {
    (
        cd "${workDir}/testproj" || exit 1
        useDependency depproj
        cp "${workDir}/depproj/etc/templates/widget-template.sh" "${workDir}/depproj/etc/templates/library-template.sh" ||
            fail
        local output; output="${ rayvn new widget bar 2>&1; }"
        local exitCode=$?
        rm "${workDir}/depproj/etc/templates/library-template.sh" || fail
        (( exitCode )) || fail "rayvn new should fail when a dependency offers the kind library"
        assertContains "depproj offers a kind with the name of one of rayvn's own: library" "${ stripAnsi "${output}"; }"
        assertFileDoesNotExist "lib/widget-bar.sh"
    ) || exit 1
}

# A kind that two dependencies offer fails

testNewKindFromTwoProjects() {
    (
        cd "${workDir}/testproj" || exit 1
        useDependency depproj
        useDependency otherproj
        local output; output="${ rayvn new widget bar 2>&1; }" && fail "rayvn new should fail for a kind two offer"
        assertContains "two projects offer the kind 'widget'" "${ stripAnsi "${output}"; }"
        assertFileDoesNotExist "lib/widget-bar.sh"
    ) || exit 1
}

testVersion() {
    local output
    output=${ rayvn -v; }
    [[ -n "${output}" ]] || fail "rayvn -v should print a version string"
    [[ "${output}" =~ [0-9]+\.[0-9]+ ]] || fail "version output should contain a version number, got: ${output}"
}

source rayvn.up 'rayvn/test'
main "$@"
