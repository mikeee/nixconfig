final: prev:
let
  inherit (final) lib;

  # context-mode 2.x bundles everything (no npm dependencies) and uses node:sqlite, so it needs only Node >= 24.15.
  # nixpkgs still carries 1.0.143, whose layout (bun, server.bundle.mjs) 2.x no longer has.
  nodejs = final.nodejs_24;
  node = lib.getExe nodejs;
in
{
  context-mode =
    assert lib.assertMsg (lib.versionAtLeast nodejs.version "24.15.0")
      "context-mode needs Node >= 24.15.0, nodejs_24 is ${nodejs.version}";
    final.stdenvNoCC.mkDerivation (finalAttrs: {
      pname = "context-mode";
      version = "2.2.4";

      src = final.fetchurl {
        url = "https://registry.npmjs.org/context-mode/-/context-mode-${finalAttrs.version}.tgz";
        hash = "sha512-/1qxpxGH412BjqXIQAFxq6tUs7d2r6l114t88ByezIlB6GhvCncnrdCrtpXO+WSz4ZNuoySUgzZV/genvAJS9g==";
      };
      sourceRoot = "package";

      nativeBuildInputs = [
        final.jq
        final.makeWrapper
      ];
      dontConfigure = true;
      dontBuild = true;

      # Every hook and MCP command upstream ships runs a bare `node` (relative `hook.mjs` in the Copilot and VS Code
      # hook files). Pin them to this Node by store path: the path lives in the closure, so garbage collection can no
      # longer break them (1.x's installer wrote the then-current /nix/store node outside Nix's view).
      installPhase = ''
        runHook preInstall

        root=$out/lib/context-mode
        mkdir -p $root $out/share/context-mode/hooks
        cp -r . $root

        # Upgrades come from this package, not from npm self-update.
        rm -rf $root/skills/ctx-upgrade

        pin() { # <file> <jq filter>; fails if any command still runs a bare node
          jq --arg node ${node} --arg root "$root" "$2" "$1" > "$1.tmp"
          if jq -e '[.. | objects | .command? // empty | strings | select(test("^node "))] | length > 0' "$1.tmp" >/dev/null; then
            echo "context-mode: $1 still has a bare node command" >&2; exit 1
          fi
          mv "$1.tmp" "$1"
        }

        # Claude Code plugin: MCP server command, and hooks (args already use ''${CLAUDE_PLUGIN_ROOT}).
        jq -e '.mcpServers."context-mode".command == "node"' $root/.claude-plugin/plugin.json >/dev/null
        pin $root/.claude-plugin/plugin.json '.mcpServers."context-mode".command = $node'
        pin $root/hooks/claude-code.json '(.hooks[][].hooks[].command) |= sub("^node "; "\"" + $node + "\" ")'

        # Copilot CLI and VS Code read hook files from ~/.copilot/hooks, so commands need absolute paths.
        for agent in copilot-cli vscode; do
          cp $root/hooks/$agent.json $out/share/context-mode/hooks/$agent.json
          pin $out/share/context-mode/hooks/$agent.json \
            '(.hooks[][].command) |= sub("^node hook\\.mjs "; "\"" + $node + "\" \"" + $root + "/hook.mjs\" ")'
        done

        makeWrapper ${node} $out/bin/context-mode --add-flags $root/cli.mjs

        runHook postInstall
      '';

      passthru = { inherit nodejs; };

      meta = {
        description = "Context window optimization MCP server and hooks for AI coding agents";
        homepage = "https://github.com/mksglu/context-mode";
        license = lib.licenses.elastic20;
        mainProgram = "context-mode";
        platforms = lib.platforms.all;
      };
    });
}
