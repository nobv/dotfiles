{
  config,
  pkgs,
  lib,
  ...
}:

with lib;

let
  cfg = config.modules.terminal.rex;
in
{
  options.modules.terminal.rex = {
    enable = mkEnableOption "Superlogical Rex, terminal multiplexer with persistent sessions";
  };

  config = mkIf cfg.enable {
    homebrew = mkIf (config.modules.system.homebrew.enable or false) {
      casks = [ "rex-app" ];
    };
  };
}
