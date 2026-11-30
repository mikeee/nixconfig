# context-mode (https://github.com/mksglu/context-mode) for Claude Code, GitHub Copilot CLI and VS Code Copilot Chat,
# installed from the Nix store (overlays/context-mode.nix) instead of each agent's own plugin installer.
#
# Upstream's `context-mode setup` writes the same files by hand; this declares them:
#   Claude Code   personal plugin ~/.claude/skills/context-mode (plugin manifest, hooks, MCP server, skills)
#   Copilot CLI   ~/.copilot/mcp-config.json + hook file ~/.copilot/hooks/context-mode.json
#   VS Code       user mcp.json + hook file ~/.copilot/hooks/context-mode-vscode.json (VS Code reads ~/.copilot/hooks)
# Only new files are generated: the agents' own mutable settings (~/.claude/settings.json, ~/.copilot/settings.json,
# config.json) are left alone. Data stays in ~/.context-mode.
{ lib, pkgs, ... }:
let
  cm = pkgs.context-mode;
  root = "${cm}/lib/context-mode";
  node = "${cm.nodejs}/bin/node";
  server = agent: {
    command = node;
    args = [ "${root}/server.mjs" "--agent" agent ];
  };
in
{
  environment.systemPackages = [ cm ]; # the context-mode CLI: doctor, stats

  home-manager.users.mike = {
    # The binaries stay in environment.systemPackages (devtools.nix); package = null only manages config.
    programs.claude-code = {
      enable = true;
      package = null;
      # The name must stay "context-mode": its hook matchers expect mcp__plugin_context-mode_context-mode__*.
      plugins.context-mode = root;
    };

    programs.github-copilot-cli = {
      enable = true;
      package = null;
      mcpServers.context-mode = server "copilot-cli" // {
        type = "local";
        tools = [ "*" ];
      };
      skills = "${root}/skills";
    };

    programs.vscode.profiles.default = {
      userMcp.servers.context-mode = server "vscode" // { type = "stdio"; };
      userSettings."chat.useHooks" = true;
    };

    home.file = {
      ".copilot/hooks/context-mode.json".source = "${cm}/share/context-mode/hooks/copilot-cli.json";
      ".copilot/hooks/context-mode-vscode.json".source = "${cm}/share/context-mode/hooks/vscode.json";
    }
    # VS Code's skills: upstream links them into ~/.agents/skills (Copilot CLI owns ~/.copilot/skills). One link per
    # skill, so the rest of ~/.agents/skills stays as other tools manage it.
    // lib.genAttrs' [ "ctx-doctor" "ctx-stats" ] (
      name: lib.nameValuePair ".agents/skills/${name}" { source = "${root}/skills/${name}"; }
    );
  };
}
