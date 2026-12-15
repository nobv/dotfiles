{
  config,
  pkgs,
  lib,
  ...
}:

with lib;

let
  cfg = config.modules.ai.grok;
in
{
  options.modules.ai.grok = {
    enable = mkEnableOption "the Grok family (Bot, Build CLI, Build app); each part can be switched off individually";

    bot.enable = mkEnableOption "Grok Bot, AI teammates that work on a cloud computer" // {
      default = true;
    };

    build.enable = mkEnableOption "Grok Build, the terminal coding agent (the `grok` command)" // {
      default = true;
    };

    # The editor formerly shipped as Cursor; Homebrew renamed the `cursor` cask to this.
    app.enable = mkEnableOption "Grok Build app, the AI code editor formerly known as Cursor" // {
      default = true;
    };
  };

  config = mkIf cfg.enable {
    homebrew = mkIf (config.modules.system.homebrew.enable or false) {
      casks =
        optional cfg.bot.enable "grok-bot"
        ++ optional cfg.build.enable "grok-build"
        ++ optional cfg.app.enable "grok-build-app";
    };
  };
}
