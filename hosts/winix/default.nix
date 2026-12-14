{ hostName, nixpkgs, ... }: {
  # WSL basics, interop, sway-in-WSLg: modules/wsl. User + git identity: users/cwiegand.
  networking.hostName = hostName;
  nix.registry.nixpkgs.flake = nixpkgs;

  my.virt = {
    # system daemon + docker group: IntelliJ dev containers and its WSL docker connection
    # expect /var/run/docker.sock, which rootless docker doesn't provide
    docker = {
      enable = true;
      rootless = false;
    };
    podman.enable = true;
    kubernetes.enable = true;   # kind on the docker daemon above
  };

  my.cli.dev.enable = true;

  # Company VPN drops traffic from WSL in mirrored mode -> NAT + wsl-vpnkit (modules/wsl/vpnkit.nix)
  my.wsl.vpnkit.enable = true;

  # In-place upgrade of the original nixos-wsl install: keep the stateVersion it was created with.
  system.stateVersion = "22.05";
}
