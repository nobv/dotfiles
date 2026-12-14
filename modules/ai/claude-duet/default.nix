{
  config,
  lib,
  ...
}:

with lib;

let
  cfg = config.modules.ai.claude-duet;
in
{
  options.modules.ai.claude-duet.enable = mkEnableOption "Claude Duet desktop app";

  config = mkIf cfg.enable {
    homebrew = mkIf (config.modules.system.homebrew.enable or false) {
      casks = [ "claude-duet" ];
    };
  };
}
