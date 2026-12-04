{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    bun2nix = {
      url = "github:nix-community/bun2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, bun2nix, ... }:
    let
      systems = import ./nix/systems.nix;

      packages = nixpkgs.lib.genAttrs systems (
        system:
        let
          askl = nixpkgs.legacyPackages.${system}.callPackage ./package.nix {
            bun2nix = bun2nix.packages.${system}.default;
          };
        in
        {
          inherit askl;
          default = askl;
        }
      );
    in
    {
      inherit packages;

      checks = nixpkgs.lib.genAttrs systems (system: {
        build = packages.${system}.askl;
      });

      devShells = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          # `with pkgs;` puts the list in nixd's "package scope", which is what
          # enables bare-identifier completion and version inlay hints
          default = pkgs.mkShellNoCC {
            packages = with pkgs; [
              bun
              bun2nix.packages.${system}.default
              git
              git-wt
            ];

            shellHook = ''
              # Install when node_modules is missing or the lockfile is newer.
              if [ ! -f node_modules/.bun-install-stamp ] || [ bun.lock -nt node_modules/.bun-install-stamp ]; then
                echo "Installing dependencies..."
                bun install --frozen-lockfile && touch node_modules/.bun-install-stamp
              fi

              # Set up direnv and JS dependencies whenever `git wt` creates a new
              # worktree, so worktrees are usable without a manual step.
              git config --replace-all wt.hook "direnv allow || true; bun install --frozen-lockfile || true"

              # Move deleted worktree directories to the trash instead of `rm -rf`,
              # which is noticeably slower on large node_modules and target trees.
              # .git/config is not a GC root and the delete hook runs `nix store gc`,
              # so point the config at a GC root for trash-cli rather than its store path.
              trash_root="$(git rev-parse --path-format=absolute --git-common-dir)/git-wt-trash-cli"
              if nix-store --add-root "$trash_root" --indirect --realise ${pkgs.trash-cli} >/dev/null; then
                quoted_root=''${trash_root//\'/\'\\\'\'}
                trash="'$quoted_root/bin/trash'"
                git config --replace-all wt.remover "$trash"

                # Free the worktree's direnv/nix state before it's deleted.
                git config --replace-all wt.deletehook "direnv revoke .envrc || true; $trash .direnv || true; nix store gc || true"
              else
                echo "git-wt: could not add a GC root for trash-cli; wt.remover and wt.deletehook are unchanged" >&2
              fi
              unset trash_root quoted_root trash
            '';
          };
        }
      );
    };
}
