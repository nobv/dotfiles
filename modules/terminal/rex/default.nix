{
  config,
  pkgs,
  lib,
  username,
  ...
}:

with lib;

let
  cfg = config.modules.terminal.rex;
  dotfilesPath = "/Users/${username}/.dotfiles";
in
{
  options.modules.terminal.rex = {
    enable = mkEnableOption "Superlogical Rex, terminal multiplexer with persistent sessions";
  };

  config = mkIf cfg.enable {
    homebrew = mkIf (config.modules.system.homebrew.enable or false) {
      casks = [ "rex-app" ];
    };

    # The look follows modules/terminal/ghostty/config, with a smaller font.
    # Rex keeps these in its own preferences, not in init.lua, so a switch
    # writes them back over changes made in Rex's Settings.
    system.defaults.CustomUserPreferences."com.superlogical.rex" = {
      "Workspace.terminalFontName" = "UDEV Gothic 35NFLG";
      "Workspace.terminalFontPointSize" = 14.0;
      "Workspace.terminalCellHeightPercent" = 5.0;
      "Workspace.terminalAllowsLigatures" = true;
      "Workspace.terminalImproveTextContrast" = false;
    };

    # The theme in themes/ is not applied by a switch: Rex keeps its own copy
    # under a random ID. Import it once per machine, which also selects it,
    # from Settings > Theme, or with Remote Control on:
    #   rex -C <client> do client.theme.import path=<absolute path of the file>

    # Out-of-store so edits apply with `rex config reload`, no rebuild needed.
    # init.lua only loads lua/, which Rex finds beside the init.lua link, so
    # both are linked. ~/.config/rex itself stays a real directory: Rex writes
    # files of its own there (`rex terminfo setup`).
    home-manager.users.${username} =
      { config, ... }:
      {
        xdg.configFile = {
          "rex/init.lua".source =
            config.lib.file.mkOutOfStoreSymlink "${dotfilesPath}/modules/terminal/rex/init.lua";

          "rex/lua".source = config.lib.file.mkOutOfStoreSymlink "${dotfilesPath}/modules/terminal/rex/lua";
        };
      };
  };
}
