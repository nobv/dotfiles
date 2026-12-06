{
  config,
  pkgs,
  lib,
  username,
  ...
}:

with lib;

let
  cfg = config.modules.terminal.tmux;
  # macOS Sequoia 以降の SSID <redacted> 問題の修正 (dracula/tmux#358)
  dracula-patched = pkgs.tmuxPlugins.dracula.overrideAttrs (old: {
    version = "unstable-2025-12-18";
    src = pkgs.fetchFromGitHub {
      owner = "dracula";
      repo = "tmux";
      rev = "f3855313678d4b5c334604223fe37e6c4a60856a";
      hash = "sha256-a+rTH9rU7Dsgh4zSlpTdqYfeVUzD48+lyTPyAYvuPNc=";
    };
    # Fix: upstream uses `sw_vers -productVersion > 25.0` via bc, but bc
    # cannot parse versions with multiple dots (e.g. "26.3.1").
    # Replace with integer comparison on the major version (>= 15 = Sequoia).
    postPatch = ''
      substituteInPlace scripts/network.sh \
        --replace-fail \
          'if (( $(echo "$(sw_vers -productVersion) > 25.0" | bc -l) )); then' \
          'if (( $(sw_vers -productVersion | cut -d. -f1) >= 15 )); then'
    '';
  });
  # Shows running / needs-input / done on the pane border and window title,
  # driven by Claude Code / Codex hooks (not packaged in nixpkgs)
  tmux-agent-indicator = pkgs.tmuxPlugins.mkTmuxPlugin {
    pluginName = "tmux-agent-indicator";
    version = "unstable-2026-07-26";
    rtpFilePath = "agent-indicator.tmux";
    src = pkgs.fetchFromGitHub {
      owner = "accessd";
      repo = "tmux-agent-indicator";
      rev = "8d2e84b0d76f0494b8851bef5057a536c0ba76c7";
      hash = "sha256-7Wm1M+yf8hIQGtPSbOyQ84b+yz5DYyGk2//0Fp6TBr8=";
    };
    # Upstream resets a pane by writing window-style "bg=default" on it, which
    # shadows the global window-style (the dim below); unset it instead.
    # It also recognises its own hooks, to drop them before registering again,
    # by its install directory — a store path that changes on every switch, so
    # a reload after one left the old hooks in place and doubled them. Match
    # on the part of the path that stays the same instead.
    postPatch = ''
      substituteInPlace scripts/agent-state.sh scripts/pane-focus-in.sh scripts/reset_all.sh \
        --replace-fail \
          'set-option -p -t "$pane_id" window-style "bg=default"' \
          'set-option -p -u -t "$pane_id" window-style'
      substituteInPlace agent-indicator.tmux \
        --replace-fail \
          'local match="''${3:-$CURRENT_DIR}"' \
          'local match="''${3:-tmux-agent-indicator/scripts/}"'
    '';
  };
  # Relaunches Claude Code / Codex in their original panes with the same
  # conversation after tmux-resurrect restores the layout (not in nixpkgs)
  tmux-assistant-resurrect = pkgs.tmuxPlugins.mkTmuxPlugin {
    pluginName = "tmux-assistant-resurrect";
    version = "unstable-2026-10-26";
    rtpFilePath = "tmux-assistant-resurrect.tmux";
    src = pkgs.fetchFromGitHub {
      owner = "timvw";
      repo = "tmux-assistant-resurrect";
      rev = "b8e73bb7ec0b606522815f36b4a020ae64e7c99d";
      hash = "sha256-KSWh7nQ9xFV60TX3ewIK+a2AzpfNqsjy58J0lq1LRxM=";
    };
  };
  # fzf popup for inserting file paths into an AI agent's pane; not
  # packaged elsewhere, so wrap it with its deps. coreutils-prefixed (not
  # coreutils) is required: --git-root uses GNU-only grealpath/--relative-to.
  tmux-file-picker = pkgs.stdenvNoCC.mkDerivation {
    pname = "tmux-file-picker";
    version = "unstable-2026-08-20";
    src = pkgs.fetchFromGitHub {
      owner = "raine";
      repo = "tmux-file-picker";
      rev = "1f48308d26815c1fb5498a640156fd2a86e09e52";
      hash = "sha256-Y9zp3p22Zlc0dBY5zx+WSRywcU/atROMXj57RzMcQVU=";
    };
    nativeBuildInputs = [ pkgs.makeWrapper ];
    dontBuild = true;
    installPhase = ''
      install -Dm755 tmux-file-picker $out/bin/tmux-file-picker
      wrapProgram $out/bin/tmux-file-picker \
        --prefix PATH : ${
          lib.makeBinPath [
            pkgs.fzf
            pkgs.fd
            pkgs.bat
            pkgs.tree
            pkgs.zoxide
            pkgs.coreutils-prefixed
          ]
        }
    '';
  };
  # Evens out a just-split pane's siblings, but only when there are 3+ of
  # them. split-window already halves the target pane, so with 2 siblings
  # there is nothing to do — and running `select-layout -E` anyway makes it
  # climb to the grandparent cell, which tmux 3.8 miscomputes when that cell
  # holds a nested split (the other panes grow until they overflow the
  # window). tmux comes from the server's PATH so the client always matches
  # the running server.
  tmux-split-even = pkgs.writeShellApplication {
    name = "tmux-split-even";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      pane="$1"
      layout="$(tmux display-message -p -t "$pane" '#{window_layout}')"
      # Children of the cell that directly holds the pane; 0 if the layout
      # is not the JSON form (then leave the split as tmux made it).
      n="$(jq -r --arg id "$pane" \
        '[.. | objects | select(.c? and any(.c[]; .I? == $id)) | .c | length] | first // 0' \
        <<<"$layout" 2>/dev/null || echo 0)"
      if [ "$n" -ge 3 ]; then
        tmux select-layout -t "$pane" -E
      fi
    '';
  };
  # A running server keeps calling into the store paths its config named
  # (plugin hooks, status scripts, key bindings, default-shell), but a switch
  # moves ~/.config/tmux/tmux.conf on and `just nix gc` then deletes the old
  # paths. Register the config the server loaded as a GC root for as long as
  # the server lives. Roots are named <server pid>-<config>, so a reload adds
  # one rather than replacing it (panes opened before the reload still carry
  # the old paths, e.g. TMUX_AGENT_INDICATOR_DIR), and roots whose server has
  # exited are dropped. Always silent and exit 0: run-shell shows any output
  # in a pane.
  tmux-pin-config = pkgs.writeShellApplication {
    name = "tmux-pin-config";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      pid="$1"
      conf="''${2/#\~/$HOME}"
      dir="''${XDG_STATE_HOME:-$HOME/.local/state}/tmux/gcroots"
      export PATH="$PATH:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin"
      {
        mkdir -p "$dir"
        for link in "$dir"/*; do
          [ -L "$link" ] || continue
          name="''${link##*/}"
          kill -0 "''${name%%-*}" 2>/dev/null || rm -f "$link"
        done
        target="$(realpath -e "$conf")"
        case "$target" in
          /nix/store/*)
            nix-store --realise "$target" --add-root "$dir/$pid-''${target##*/}"
            ;;
        esac
      } >/dev/null 2>&1 || true
    '';
  };
in
{
  options.modules.terminal.tmux = {
    enable = mkEnableOption "Tmux terminal multiplexer with custom configuration and plugins";
  };

  config = mkIf cfg.enable {
    # tmux-snaglord: Rust binary, not in nixpkgs — Homebrew tap, like workmux.
    homebrew = mkIf (config.modules.system.homebrew.enable or false) {
      taps = [ "raine/tmux-snaglord" ];
      brews = [ "raine/tmux-snaglord/tmux-snaglord" ];
    };

    home-manager.users.${username} = {
      # Claude Code hooks (modules/ai/claude-code/settings.json) reference
      # $HOME/.tmux/plugins/tmux-agent-indicator/scripts/agent-state.sh directly,
      # so symlink it to the nix store path at a stable location
      home.file.".tmux/plugins/tmux-agent-indicator".source =
        "${tmux-agent-indicator}/share/tmux-plugins/tmux-agent-indicator";
      # Same for tmux-assistant-resurrect's SessionStart/SessionEnd hooks.
      home.file.".tmux/plugins/tmux-assistant-resurrect".source =
        "${tmux-assistant-resurrect}/share/tmux-plugins/tmux-assistant-resurrect";

      home.packages = [ tmux-file-picker ];

      # starship's prompt (modules/terminal/starship/config.nix) has no
      # matching snaglord preset. prompt_lines includes the leading blank
      # line and the aws/gcloud/kubernetes lines, which never collapse even
      # when empty.
      home.file.".config/tmux-snaglord/config.toml".text = ''
        prompt = "^│[➜✗] "
        prompt_lines = 7
        nerd_fonts = true
      '';

      programs.tmux = {
        enable = true;
        baseIndex = 1;
        clock24 = true;
        customPaneNavigationAndResize = true;
        escapeTime = 0;
        focusEvents = true;
        historyLimit = 10000;
        keyMode = "vi";
        mouse = true;
        prefix = "C-a";
        sensibleOnTop = true;
        shell = "${pkgs.zsh}/bin/zsh";
        terminal = "tmux-256color";
        extraConfig = ''
          # Reload the config file
          bind r source-file ~/.config/tmux/tmux.conf \; display "Reloaded!"

          # Keep this config's store paths alive while the server runs; see
          # tmux-pin-config
          run-shell -b "${tmux-pin-config}/bin/tmux-pin-config '#{pid}' '#{current_file}'"

          # Shorten the repeat-time window for rapid-fire binds (e.g. resize-pane)
          set -g repeat-time 300

          # Renumber windows so there are no gaps after closing one
          set -g renumber-windows on

          # When the session you're attached to is destroyed (e.g. its last
          # window closes), land on another live session instead of detaching
          # all the way out to the outer shell
          set -g detach-on-destroy off

          # | splits the current pane into columns, - into rows. tmux-split-even
          # then evens out only the new pane's siblings (the panes sharing its
          # parent cell), so nesting survives; see its definition for why it
          # does not just run `select-layout -E`. The named layouts
          # (even-horizontal / even-vertical) must not be used here: they
          # rebuild the whole window as one flat row/column, flattening every
          # nested split.
          bind | split-window -h -c "#{pane_current_path}" \; run-shell "${tmux-split-even}/bin/tmux-split-even '#{pane_id}'"
          bind - split-window -v -c "#{pane_current_path}" \; run-shell "${tmux-split-even}/bin/tmux-split-even '#{pane_id}'"

          # Re-even the remaining siblings when a pane closes (explicit
          # kill-pane or the pane's shell/process exiting on its own). `-E` is
          # required: bare `select-layout` reapplies the window's last preset
          # layout, which would flatten the nesting again.
          set-hook -g after-kill-pane "select-layout -E"
          set-hook -g pane-exited "select-layout -E"

          # Name auto-renamed windows after their directory. The stock format
          # uses #{pane_current_command}, which for agent CLIs is their version
          # string ("2.1.233"). Windows renamed by hand are unaffected — tmux
          # turns automatic-rename off per-window on a manual rename-window.
          set -g automatic-rename-format '#{?pane_in_mode,[tmux],#{b:pane_current_path}}#{?pane_dead,[dead],}'

          # Activity monitoring
          setw -g monitor-activity on

          # Thicken pane borders (makes agent-indicator's state colors easier to see)
          set -g pane-border-lines heavy

          # Keep the terminal's colours instead of tmux 3.8's builtin themes.
          set -g theme terminal

          # dim= also darkens text a program coloured itself. The active style
          # needs explicit colours: "default" falls back to window-style's.
          set -g window-style 'bg=#000000,dim=40%'
          set -g window-active-style 'fg=terminal,bg=#0a0a10'

          # The active pane's top border carries its title. It used to be a
          # filled bar, which JankyBorders made redundant — that already outlines
          # the focused window, so a solid band here was a second, louder answer
          # to the same question. Now it is a coloured line in the same purple.
          #
          # pane_title (not pane_current_command) is what agent CLIs set to the
          # current task — the command name is just their version string
          # ("2.1.233"). Truncated so a long task name cannot push the border
          # past the pane width. The zsh config (modules/terminal/zsh/.zshrc)
          # sets pane_title to the running command and clears it back to " " on
          # returning to the prompt, so agent-set titles never linger after
          # the agent exits; when pane_title is blank (idle shell) the current
          # directory is shown instead of tmux's hostname default. Blank is
          # " " rather than "" because tmux-resurrect drops an empty field
          # when it reads the tab-separated save, losing the pane's directory.
          #
          # The directory is shown a second time on inactive panes only, and
          # only alongside a non-empty title: automatic-rename already puts
          # the ACTIVE pane's directory in the window name, and panes within
          # one window often sit in different worktrees, so this is the only
          # place an inactive pane's worktree shows up while it's busy. When
          # idle, the title slot already reads as the directory, so this
          # would just duplicate it.
          #
          # Border colour means focus and nothing else, so it can never be
          # wrong: agent-indicator's border channel is off below because it
          # styles pane-active-border-style, which is window-scoped — a
          # BACKGROUND pane finishing would recolour whichever pane you are
          # sitting in. Per-pane agent state is carried in the title instead,
          # via the @pstate pane option set by the agent hooks.
          set -g pane-border-status top
          set -g pane-border-format '#{?pane_active, ,  #{?#{&&:#{pane_title},#{!=:#{pane_title}, }},#{b:pane_current_path} │ ,}}#{?#{==:#{@pstate},needs-input},#[fg=#f1fa8c#,bold]⏸ #[default],#{?#{==:#{@pstate},done},#[fg=#50fa7b#,bold]✅ #[default],}}#{?#{&&:#{pane_title},#{!=:#{pane_title}, }},#{=40:pane_title},#{b:pane_current_path}} '
          set -g pane-border-style 'fg=#44475a'
          set -g pane-active-border-style 'fg=#bd93f9,bold'

          # No -t: tmux doesn't expand #{...} in an option's target, so
          # -t "#{pane_id}" was literal and failed with "No such pane".
          # A hook already targets the triggering pane, so -p is enough.
          set-hook -g pane-focus-in 'set-option -p @pstate ""'

          # Insert workmux's per-window status into dracula's format (values
          # copied from its generated output, only the @workmux_status
          # conditional added). Must sit in the top-level extraConfig,
          # evaluated after every plugin's run-shell, to win over dracula's
          # own window-status-format.
          set -g window-status-format '#[fg=#f8f8f2]#[bg=#44475a] #I #W#{?@workmux_status, #{@workmux_status},}#{?window_flags,#[fg=#6272a4]#{window_flags},}'
          set -g window-status-current-format '#[fg=#44475a]#[bg=#6272a4]#[fg=#f8f8f2]#[bg=#6272a4] #I #W#{?@workmux_status, #{@workmux_status},}#{?window_flags,#[fg=#bd93f9]#{window_flags},} #[fg=#6272a4]#[bg=#44475a]'

          # t: pop up a scratch shell in the current pane's directory
          # (overrides the stock clock-mode bind)
          bind-key t display-popup -d "#{pane_current_path}" -w 80% -h 80% -T " scratch " -E "zsh"

          # G: pop up lazygit
          bind-key G display-popup -d "#{pane_current_path}" -w 90% -h 90% -T " lazygit " -E "lazygit"

          # workmux's recommended tmux keybindings (https://workmux.raine.dev/guide).
          # C-s overrides tmux-resurrect's manual save — continuum already
          # autosaves every minute, so only the "save now" escape hatch is lost.
          bind-key C-s display-popup -d "#{pane_current_path}" -w 90% -h 90% -T " workmux " -E "workmux dashboard"
          bind-key C-w display-popup -d "#{pane_current_path}" -w 90% -h 90% -T " workmux " -E "workmux dashboard --tab worktrees"
          bind-key C-t run-shell "workmux sidebar"
          bind-key L run-shell "workmux last-done"
          bind-key Tab run-shell "workmux last-agent"

          # C-f: fuzzy-pick a file, insert its @-prefixed path into the calling pane.
          bind-key C-f display-popup -w 80% -h 80% -T " files " -E "tmux-file-picker"

          # Same picker, scoped to Obsidian vault notes. Overrides next-window —
          # harmless, since `prefix n` does the same thing. $HOME is expanded
          # by the shell display-popup -E runs under, not hardcoded (public repo).
          bind-key C-n display-popup -w 80% -h 80% -T " notes " -E "TMUX_FILE_PICKER_FD_FLAGS='-H --type f -e md' tmux-file-picker \"$HOME/Bookshelf/notes\""

          # C-y: browse scrollback as searchable command+output blocks, paste back.
          bind-key C-y display-popup -w 60% -h 60% -T " snaglord " -E "tmux-snaglord"

          # Copy mode (vi-style)
          bind-key -T copy-mode-vi v send-keys -X begin-selection
          bind-key -T copy-mode-vi y send-keys -X copy-pipe-no-clear "pbcopy"
          unbind -T copy-mode-vi Enter
          bind-key -T copy-mode-vi Enter send-keys -X copy-pipe-no-clear "pbcopy"

          # Extended key support (e.g. Shift+Enter)
          # https://github.com/anthropics/claude-code/issues/6072#issuecomment-3864208228
          set -s extended-keys on
          set -as terminal-features 'xterm*:extkeys'
          bind-key -T root S-Enter send-keys Escape "[13;2u"
        '';
        plugins = with pkgs.tmuxPlugins; [
          {
            plugin = dracula-patched; # https://draculatheme.com/tmux
            extraConfig = ''
              # git branch/status is already shown by starship (shell), cship
              # (Claude Code), the codex statusline, or neovim's lualine, and
              # battery/cpu/ram/network/time duplicate iStat Menus (menu bar).
              # Drop both here and keep tmux focused on session/window display.
              # Must be " " not "": dracula treats "" as unset and falls back
              # to its "battery network weather" default.
              set -g @dracula-plugins " "
              set -g @dracula-show-powerline true
              set -g @dracula-show-flags true
              set -g @dracula-border-contrast true
              set -g @dracula-show-left-icon session
              set -g status-position top
            '';
          }
          {
            plugin = resurrect; # https://github.com/tmux-plugins/tmux-resurrect
            extraConfig = ''
              set -g @resurrect-capture-pane-contents 'on'
            '';
          }
          {
            plugin = tmux-assistant-resurrect; # https://github.com/timvw/tmux-assistant-resurrect
            extraConfig = ''
              # Without these it writes its hooks into ~/.claude/settings.json
              # (a symlink into this repo), ~/.cursor and ~/.config/opencode on
              # every start. The Claude hooks are declared in
              # modules/ai/claude-code/settings.json instead, written so its
              # opt-out cleanup does not recognise them as its own.
              set -g @assistant-resurrect-claude 'off'
              set -g @assistant-resurrect-cursor 'off'
              set -g @assistant-resurrect-opencode 'off'
              # Profiles (CLAUDE_CONFIG_DIR) resume against their own history.
              set -g @assistant-resurrect-capture-env 'CLAUDE_CONFIG_DIR'
            '';
          }
          {
            plugin = continuum; # https://github.com/tmux-plugins/tmux-continuum
            extraConfig = ''
              set -g @continuum-boot 'on'
              set -g @continuum-restore 'on'
              # Minutes. A restore resumes the agent sessions recorded at the
              # last save, so keep it short.
              set -g @continuum-save-interval '1'
            '';
          }
          {
            plugin = vim-tmux-navigator; # https://github.com/christoomey/vim-tmux-navigator
          }
          {
            plugin = tmux-fzf; # https://github.com/sainnhe/tmux-fzf
          }
          {
            plugin = tmux-agent-indicator; # https://github.com/accessd/tmux-agent-indicator
            extraConfig = ''
              # Leave the border alone: it colours pane-active-border-style,
              # which tmux scopes to the whole window, so a state change in a
              # BACKGROUND pane recolours the border of whatever pane is
              # focused — the colour ends up describing the wrong pane. Border
              # is focus-only (see pane-active-border-style above); per-pane
              # state rides in the border title via @pstate instead.
              set -g @agent-indicator-border-enabled 'off'

              # Extend the notification display duration (default 5000ms)
              set -g @agent-indicator-notification-duration '8000'

              # Also fire a native macOS notification alongside tmux's
              # display-message, so it's noticeable even when focus is elsewhere.
              # $AGENT_NAME makes this correct for any agent (claude, codex, ...),
              # not just Claude Code.
              set -g @agent-indicator-notification-command 'osascript -e "display notification \"$AGENT_STATE in $AGENT_SESSION:$AGENT_WINDOW\" with title \"$AGENT_NAME\" sound name \"Glass\""'
            '';
          }
          {
            plugin = tmux-thumbs; # https://github.com/fcsonline/tmux-thumbs (prefix Space shows hints)
          }
        ];
      };
    };
  };
}
