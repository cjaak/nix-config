# CLI only: this loads on every host, including headless ones.
# Terminal emulators live in modules/apps/terminal. The nerd font stays here so WSLg apps on winix get it too.
{ pkgs, ... }: {
  imports = [
    ./dev.nix
    ./fish
    ./fonts
  ];

  # ~/.local/bin on PATH for every shell (fish included): curl|sh installers, pipx, uv tools
  environment.localBinInPath = true;

  environment.systemPackages = with pkgs; [
    btop
    gh
    mods
    nitch
    ripgrep
    unzip
    zoxide
    zip
    gcc
    python3
    python3Packages.pip
    ffmpeg
    cron
    file
    wget
    openssl
    nodejs
  ];

  home-manager.sharedModules = [
    (import ./starship)
    (import ./tmux)
    (import ./nvim)
    (import ./yazi)
  ];
}
