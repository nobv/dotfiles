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

    # Out-of-store so edits apply with `rex config reload`, no rebuild needed.
    home-manager.users.${username} =
      { config, ... }:
      {
        home.file.".config/rex/init.lua".source =
          config.lib.file.mkOutOfStoreSymlink "${dotfilesPath}/modules/terminal/rex/init.lua";
      };
  };
}
