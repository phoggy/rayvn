{
  description = "rayvn - Libraries and tools to build, test, document and release bash 5.3+ programs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # The date of the commit being built, for --version
        commitDate = let date = self.lastModifiedDate or "19700101"; in
          "${builtins.substring 0 4 date}-${builtins.substring 4 2 date}-${builtins.substring 6 2 date}";

        # Runtime dependencies
        runtimeDeps = [
          pkgs.bash
          pkgs.gawk
          pkgs.gnused
          pkgs.gnugrep
          pkgs.gh
          pkgs.git
          pkgs.curl
          pkgs.jq
          pkgs.asciinema
          pkgs.bundler
          pkgs.jekyll
          pkgs.expect
          pkgs.bash-completion
        ];

        rayvn = pkgs.stdenv.mkDerivation {
          pname = "rayvn";
          version = "0.13.1";
          src = self;

          nativeBuildInputs = [ pkgs.makeWrapper ];

          dontBuild = true;

          installPhase = ''
            runHook preInstall

            # Install bin/
            install -Dm755 bin/rayvn "$out/bin/rayvn"
            install -Dm755 bin/rayvn.up "$out/bin/rayvn.up"
            install -Dm755 bin/rayvn-bash "$out/bin/rayvn-bash"
            ${pkgs.lib.optionalString pkgs.stdenv.isDarwin ''install -Dm755 bin/rayvn-tmp "$out/bin/rayvn-tmp"''}

            # Install lib/
            mkdir -p "$out/share/rayvn/lib"
            cp lib/*.sh "$out/share/rayvn/lib/"

            # Install etc/
            mkdir -p "$out/share/rayvn/etc"
            cp -r etc/* "$out/share/rayvn/etc/"

            # Install shell completions
            install -Dm644 completions/rayvn.bash "$out/share/bash-completion/completions/rayvn"
            install -Dm644 completions/rayvn.zsh "$out/share/zsh/site-functions/_rayvn"

            # Install rayvn.pkg, which has the version and release date (or, after a release, VERSION+ and no date),
            # adding what was built
            sed '/^projectFlake=/d; /^projectBuildRev=/d; /^projectBuildDate=/d; /^projectNixpkgsRev=/d' \
                rayvn.pkg > "$out/share/rayvn/rayvn.pkg"
            cat >> "$out/share/rayvn/rayvn.pkg" <<EOF

# What was built (added by Nix build)
projectFlake='github:phoggy/rayvn/release'
projectBuildRev='${self.shortRev or self.dirtyShortRev or ""}'
projectBuildDate='${commitDate}'
projectNixpkgsRev='${nixpkgs.shortRev}'
EOF

            # Wrap the commands with runtime dependencies on PATH.
            # Include $out/bin so that 'source rayvn.up' (PATH lookup) finds
            # rayvn.up in the same store path, and rayvn.up can resolve the
            # project root via BASH_SOURCE.
            for command in rayvn ${pkgs.lib.optionalString pkgs.stdenv.isDarwin "rayvn-tmp"}; do
              wrapProgram "$out/bin/$command" \
                --prefix PATH : "$out/bin:${pkgs.lib.makeBinPath runtimeDeps}"
            done

            # A user's own script starts with rayvn-bash, so wrap that too, or the script would have only the system's
            # tools. What rayvn needs to load (e.g. bash 5.3) goes before those; the rest goes last, so that a script, or
            # a project that wraps its own, keeps the versions of its choice.
            wrapProgram "$out/bin/rayvn-bash" \
              --prefix PATH : "$out/bin:${pkgs.lib.makeBinPath [ pkgs.bash pkgs.gawk pkgs.gnused pkgs.gnugrep ]}" \
              --suffix PATH : "${pkgs.lib.makeBinPath runtimeDeps}"

            # Wrap rayvn.up — it's sourced not executed, so we create a
            # wrapper script that sets up the environment then sources the real file.
            # However, rayvn.up uses BASH_SOURCE to resolve paths, so wrapping
            # would break it. Instead, we ensure the PATH is set by the caller
            # (the wrapped rayvn binary or the devShell). We leave rayvn.up unwrapped
            # but ensure the sibling layout (bin/ and lib/ under $out/) is preserved.

            runHook postInstall
          '';

          # patchShebangs rewrites #!/usr/bin/env bash to the non-interactive
          # bash, which lacks builtins like compgen. Restore the shebangs so
          # they resolve via PATH, where the wrapper provides bash-interactive.
          # The '#!/usr/bin/env rayvn-bash' shebangs are kept: rayvn-bash is installed
          # above and on the wrapper's PATH (also for projects that depend on rayvn).
          postFixup = ''
            for f in "$out/bin/.rayvn-wrapped" "$out/bin/rayvn.up" "$out/share/rayvn/lib/"*.sh; do
              if [ -f "$f" ]; then
                sed -i "1s|^#\\!.*/bin/bash.*|#!/usr/bin/env bash|" "$f"
              fi
            done
          '';

          meta = with pkgs.lib; {
            description = "Libraries and tools to build, test, document and release bash 5.3+ programs";
            homepage = "https://github.com/phoggy/rayvn";
            license = licenses.gpl3Only;
            platforms = platforms.unix;
          };
        };
      in
      {
        packages = {
          default = rayvn;
          rayvn = rayvn;
        };

        apps = {
          default = {
            type = "app";
            program = "${rayvn}/bin/rayvn";
          };
          rayvn = {
            type = "app";
            program = "${rayvn}/bin/rayvn";
          };
        };

        devShells.default = pkgs.mkShell {
          buildInputs = runtimeDeps ++ [
            pkgs.shellcheck
          ];
          shellHook = ''
            export PATH="${self}/bin:$PATH"
            [[ $- == *i* ]] && echo "rayvn dev shell ready"
          '';
        };
      }
    );
}
