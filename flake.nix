{
  description = "firebat's Neovim configuration";

  # ===========================================================================
  #  WHY THIS FLAKE EXISTS
  # ===========================================================================
  #  Almost everything in this config is plain Lua with no build step.  The one
  #  exception is the NEURAL BOOKMARK feature (lua/config/neural_bookmarks/,
  #  lua/config/neural_bookmarks/bookmark_suggest.py), which needs a Python that can import numpy,
  #  tokenizers and safetensors to run static (Model2Vec) embeddings on the CPU.
  #
  #  `model2vec` itself is NOT packaged in nixpkgs — but all three of its real
  #  dependencies are, and Model2Vec has no neural network at inference time
  #  (it is a token->vector lookup table averaged and L2-normalised).  So
  #  lua/config/neural_bookmarks/bookmark_suggest.py re-implements the ~20-line forward pass and we
  #  only need the three libraries.  That reimplementation was verified against
  #  the real `model2vec` package for minishlab/potion-base-8M and matches to
  #  cosine 1.000000.
  #
  #  Dev shells only — this flake builds no packages and no NixOS modules.  It
  #  is standalone and depends on nothing outside nixpkgs.
  #
  #  USAGE
  #    nix develop                     # default shell (same as .#bookmarks)
  #    nix develop .#bookmarks         # interactive shell for the ML deps
  #    nix build .#bookmarks --no-link --print-out-paths
  #                                    # the store path Neovim caches & execs
  #
  #  Neovim does NOT run `nix develop` (mkShell produces a file, not a runnable
  #  environment).  It runs the `bookmarks` shell's python directly, and caches
  #  the resulting /nix/store path in stdpath("cache")/bookmark_python.txt.
  # ===========================================================================

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f:
        nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # The Python the suggestion script needs.  Kept in one place so the dev
      # shell and the built derivation can never drift apart.
      python = pkgs: pkgs.python3.withPackages (ps: [
        ps.numpy
        ps.tokenizers
        ps.safetensors
        ps.huggingface-hub
        # Noun-phrase extraction for better bookmark-name candidates.  Optional
        # at runtime: bookmark_suggest.py falls back to clause splitting if the
        # import or the model fails, so the feature degrades rather than breaks.
        ps.spacy
        ps.spacy-models.en_core_web_sm
      ]);

      mkBookmarksShell = pkgs: pkgs.mkShell {
        name = "nvim-bookmarks";
        packages = [ (python pkgs) ];
        shellHook = ''
          echo "nvim-bookmarks: python with numpy/tokenizers/safetensors/huggingface-hub"
          echo "  test: echo '{\"line\":\"x\",\"names\":[\"a\"]}' | python3 lua/config/neural_bookmarks/bookmark_suggest.py"
        '';
      };
    in
    {
      devShells = forAllSystems (pkgs: {
        # Default == bookmarks: this flake has exactly one purpose.
        default = mkBookmarksShell pkgs;
        bookmarks = mkBookmarksShell pkgs;
      });

      # The directly-executable python env.  This is what Neovim builds and
      # caches, because `mkShell` output is a file you cannot exec.
      packages = forAllSystems (pkgs: {
        bookmarks-python = python pkgs;
        default = python pkgs;
      });
    };
}
