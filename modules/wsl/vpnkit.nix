# wsl-vpnkit: route WSL traffic through gvproxy-windows.exe, so the company VPN sees it as
# Windows-host traffic. Needed on winix because the VPN client drops packets from WSL in
# mirrored mode (Windows reaches the intranet, WSL times out on the same route).
# Requires NAT networking in .wslconfig: no networkingMode=mirrored, dnsTunneling=false
# (the script reads the WSL gateway from resolv.conf's nameserver).
{ config, lib, pkgs, ... }:
let cfg = config.my.wsl.vpnkit; in {
  options.my.wsl.vpnkit.enable = lib.mkEnableOption "wsl-vpnkit (VPN/intranet access from WSL via the Windows network stack)";

  config = lib.mkIf cfg.enable {
    systemd.services.wsl-vpnkit = {
      description = "wsl-vpnkit";
      after = [ "network.target" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = lib.getExe pkgs.wsl-vpnkit;
        Restart = "always";
        KillMode = "mixed";   # let the script's trap restore the default route on stop
      };
    };
  };
}
