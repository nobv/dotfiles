{
  config,
  pkgs,
  lib,
  ...
}:

{
  imports = [
    ../darwin.nix # Common Darwin configuration
    ../home.nix # Common Home Manager configuration
    ./overrides.nix # MacBook-specific overrides
  ];

  # Enable modules using actual directory structure paths
  modules = {
    ai = {
      antigravity-cli.enable = true;
      apm.enable = true;
      chatgpt.enable = true;
      claude.enable = true;
      claude-code.enable = true;
      claude-duet.enable = true;
      codex.enable = true;
      orca.enable = false;
      perplexity.enable = true;
      poe.enable = false;
    };

    browsers = {
      arc.enable = false;
      chrome.enable = true;
      firefox.enable = true;
      microsoft-edge.enable = false;
    };

    checkers.enable = true;

    communication = {
      beeper.enable = false;
      deepl.enable = false;
      discord.enable = false;
      line.enable = true;
      messenger.enable = true;
      readdle-spark.enable = false;
      slack.enable = true;
      telegram.enable = false;
      zoom.enable = false;
    };

    design = {
      blender.enable = false;
      figma.enable = false;
    };

    # Development tools
    development = {
      build = {
        aqua.enable = true;
        direnv.enable = true;
        go-task.enable = true;
        just.enable = true;
        make.enable = false;
      };
      cli-tools = {
        bat.enable = true;
        eza.enable = true;
        fd.enable = true;
        fzf.enable = true;
        gnused.enable = true;
        herdr = {
          enable = false;
          service.enable = true;
        };
        jq.enable = true;
        mo.enable = true;
        navi.enable = false;
        openspec.enable = true;
        parallel.enable = false;
        peco.enable = true;
        procs.enable = true;
        ripgrep.enable = true;
        tree.enable = true;
        zoxide.enable = true;
      };
      data-and-protocol = {
        dbeaver-community.enable = false;
        httpie.enable = false;
        k6.enable = false;
        mkcert.enable = false;
        pgformatter.enable = false;
        postman.enable = false;
      };

      infrastructure = {
        aws.enable = true;
        docker.enable = true;
        firebase-cli.enable = true;
        gcp.enable = true;
        google-workspace-cli.enable = true;
        kubernetes.enable = true;
        oci.enable = true;
        sbx.enable = true;
        sops.enable = true;
        terraform.enable = true;
      };

      vcs = {
        fork.enable = false;
        git.enable = true;
        github.enable = true;
        gh-dash.enable = true;
        pre-commit.enable = true;
        crit.enable = true;
        git-surgeon.enable = true;
        workmux = {
          enable = true;
          sandbox = {
            enable = false;
            cpus = 2;
            memory = "4GiB";
          };
        };
        worktrunk.enable = true;
      };
    };

    editors = {
      cursor.enable = false;
      emacs.enable = false;
      jetbrains.enable = false;
      neovim = {
        enable = true;
        lazyvim.enable = true;
      };
      typora.enable = true;
      vim.enable = false;
      vscode.enable = false;
      xcode.enable = true;
      zed.enable = false;
    };

    # Programming languages
    languages = {
      bun.enable = true;
      c.enable = false;
      deno.enable = true;
      dhall.enable = false;
      go.enable = true;
      haskell.enable = false;
      lua.enable = true;
      nodejs.enable = true;
      nix.enable = true;
      protobuf.enable = true;
      purescript.enable = false;
      python.enable = true;
      rust.enable = true;
      shellscript.enable = true;
    };

    media = {
      ffmpeg.enable = true;
      finetune.enable = true;
      graphviz.enable = false;
      imagemagic.enable = false;
      yt-dlp.enable = true;
    };

    productivity = {
      #      amphetamine.enable = false;
      affine.enable = false;
      alfred.enable = true;
      anki.enable = true;
      antinote.enable = true;
      capacities.enable = false;
      clickup.enable = false;
      d2.enable = true;
      daisydisk.enable = true;
      day-one.enable = false;
      drafts.enable = true;
      fantastical.enable = false;
      heptabase.enable = true;
      japanese-dictionary.enable = false;
      kindle.enable = true;
      linear-linear.enable = false;
      logseq.enable = true;
      mdbook.enable = false;
      miro.enable = false;
      notion.enable = false;
      obsidian.enable = false;
      post-it.enable = false;
      raycast.enable = true;
      streaks.enable = false;
      things3.enable = true;
      todoist.enable = true;
      zotero.enable = true;
    };

    security = {
      "1password".enable = true;
      "1password-cli" = {
        enable = true;
        shellPlugins.enable = true;
      };
      trivy.enable = false;
      wireguard.enable = true;
      wireshark.enable = false;
      tailscale-app.enable = true;
    };

    # System tools
    system = {
      aerospace.enable = true;
      blueutil.enable = true;
      borders.enable = true;
      den.enable = true;
      flashspace.enable = false;
      fonts.enable = true;
      homebrew.enable = true;
      lima.enable = true;
      multipass.enable = false;
      sketchybar = {
        enable = true;
        toggle.enable = true;
      };
      utm.enable = false;
    };

    # Terminal configuration
    terminal = {
      cmux.enable = false;
      ghostty.enable = true;
      iTerm2.enable = false;
      lf.enable = true;
      rex.enable = true;
      starship.enable = true;
      tmux.enable = true;
      wezterm.enable = false;
      zellij.enable = false;
      zsh.enable = true;
    };

    # Utilities
    utilities = {
      alt-tab.enable = true;
      appcleaner.enable = true;
      aqua-voice.enable = true;
      bartender.enable = false;
      cleanshot.enable = true;
      deskpad.enable = false;
      flux.enable = true;
      google-drive.enable = true;
      google-japanese-ime.enable = true;
      insta360-link-controller.enable = true;
      istat-menus.enable = false;
      karabiner-elements.enable = true;
      kensingtonworks.enable = true;
      leader-key.enable = false;
      logi-options-plus.enable = true;
      meetingbar.enable = true;
      mos.enable = true;
      sanebar.enable = false;
      spotify.enable = false;
      textsniper.enable = false;
      thaw.enable = false;
      the-unarchiver.enable = true;
      typeless.enable = false;
      yoink.enable = true;
      zappy.enable = false;
    };
  };
}
