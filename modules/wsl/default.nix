# WSL profile (winix): NixOS-WSL settings, Windows interop, remote-IDE support and
# sway running nested inside WSLg (approach from https://github.com/jordankoehn/sway-wsl2).
{ config, lib, pkgs, username, nix-index-database, ... }:
let
  winHome = "/mnt/c/Users/${username}";   # Windows profile has the same name as the Linux user
  winSys = "/mnt/c/Windows/System32";
  powershell = "${winSys}/WindowsPowerShell/v1.0/powershell.exe";

  # sway clipboard -> Windows (fed by `wl-paste --watch`)
  clipboardToWin = pkgs.writeShellScriptBin "clipboard-to-win" ''
    # skip if win-to-clipboard just put this content into wayland
    if [ -f /tmp/win-to-clipboard ]; then
      rm /tmp/win-to-clipboard
    else
      touch /tmp/clipboard-to-win
      ${winSys}/clip.exe
    fi
  '';

  # Windows clipboard -> sway
  winToClipboard = pkgs.writeShellScriptBin "win-to-clipboard" ''
    export PATH=${lib.makeBinPath [ pkgs.wl-clipboard pkgs.coreutils ]}:$PATH
    ${builtins.readFile ./win-to-clipboard.sh}
  '';

  startSway = pkgs.writeShellApplication {
    name = "start-sway";
    runtimeInputs = [ pkgs.coreutils pkgs.systemd ];
    text = ''
      export XDG_SESSION_DESKTOP=sway XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=sway
      export XDG_RUNTIME_DIR=''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
      export WAYLAND_DISPLAY=''${WAYLAND_DISPLAY:-wayland-0}

      # WSL sometimes comes up without the user's systemd/dbus (microsoft/WSL#8842)
      if [ ! -S "$XDG_RUNTIME_DIR/bus" ]; then
        /run/wrappers/bin/sudo systemctl restart "user@$(id -u)"
        until [ -S "$XDG_RUNTIME_DIR/bus" ]; do echo "waiting for user systemd..."; sleep 1; done
      fi

      # sway runs as a client of WSLg's compositor
      ln -sf /mnt/wslg/runtime-dir/wayland-0 "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
      ln -sf /mnt/wslg/runtime-dir/wayland-0.lock "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY.lock"

      # NixOS-WSL only bind-mounts X0 into /tmp/.X11-unix, so sway's own Xwayland can take X1.
      unset DISPLAY

      export DONT_PROMPT_WSL_INSTALL=1   # code opens inside WSL instead of asking to install on Windows
      exec sway
    '';
  };
in {
  imports = [
    ../sway            # same session as the laptop, minus greetd and laptop hardware
    ../apps/terminal   # kitty, wezterm, ghostty
    ./vpnkit.nix
    ./vpnkit.nix
    nix-index-database.nixosModules.nix-index
  ];

  wsl = {
    enable = true;
    defaultUser = username;
    startMenuLaunchers = true;                   # WSLg GUI apps show up in the Windows start menu
    wslConf.interop.appendWindowsPath = false;   # keep Windows PATH out (slow completion, shadowed binaries)
  };

  # IntelliJ remote-dev backend, VS Code server and devcontainer tooling download generic
  # Linux binaries that expect /lib64/ld-linux-x86-64.so.2. nix-ld provides it; these are
  # extra libs the JetBrains backend loads (on top of nix-ld's base set).
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      libx11 libxext libxrender libxtst libxi
      freetype fontconfig glib
    ];
  };

  programs.nix-index-database.comma.enable = true;   # `, <cmd>` runs anything without installing it

  my.sway = {
    loginManager.enable = false;   # started manually with `start-sway`
    hardware.enable = false;       # no touchpad/brightness/nm/bluetooth/idle-lock inside WSL
    extraConfig = ''
      ### WSL
      exec wl-paste --watch clipboard-to-win
      exec systemctl --user restart win-to-clipboard
    '';
  };

  # WSL's early login races user@<uid>.service ("Result: resources", no journal entry),
  # leaving the session without systemd --user/dbus; a later restart always works.
  systemd.services.wsl-user-session-fix = {
    description = "Restart the user manager if WSL's early login made it fail";
    after = [ "multi-user.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      unit="user@$(id -u ${username}).service"
      for _ in $(seq 10); do
        if systemctl is-failed --quiet "$unit"; then
          systemctl reset-failed "$unit"
          systemctl restart "$unit"
          exit
        fi
        systemctl is-active --quiet "$unit" && exit
        sleep 1
      done
    '';
    path = [ pkgs.coreutils config.systemd.package ];
  };

  # System-level fish (the one in modules/core/cli/fish); home-manager's fish isn't enabled.
  programs.fish = {
    shellAliases = {
      pbcopy = "${winSys}/clip.exe";
      pbpaste = "${powershell} -noprofile -command Get-Clipboard";
      explorer = "/mnt/c/Windows/explorer.exe";
    };
    shellAbbrs = {
      repos = "${winHome}/Repos";
      docs = "${winHome}/Documents";
      pics = "${winHome}/Pictures";
    };
    # win32yank: clipboard provider nvim picks up automatically
    interactiveShellInit = ''
      fish_add_path --append --path ${winHome}/AppData/Local/Microsoft/WinGet/Packages/equalsraf.win32yank_Microsoft.Winget.Source_8wekyb3d8bbwe/
    '';
  };

  environment.systemPackages = [ startSway clipboardToWin winToClipboard pkgs.wl-clipboard ];

  home-manager.users.${username} = {
    imports = [ ../apps/jetbrains ];   # Linux IntelliJ inside sway, like on the desktop

    systemd.user.services.win-to-clipboard = {
      Unit.Description = "Sync the Windows clipboard into sway";
      Service.ExecStart = "${winToClipboard}/bin/win-to-clipboard";
    };
  };
}
