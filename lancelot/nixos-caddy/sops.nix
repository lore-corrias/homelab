# This file is used to setup the SOPS provider to inject
# secrets into NixOS
{ pkgs, ... }:

{
  sops = {
    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      generateKey = false;
    };

    gnupg.sshKeyPaths = [ ];

    secrets.caddy = {
      sopsFile = ./secrets/caddy.env;
      format = "dotenv";
      key = "";
      owner = "caddy";
      group = "caddy";
      mode = "0400";

      restartUnits = [ "caddy.service" ];
    };

    secrets."tailscale/auth_key" = {
      sopsFile = ./secrets/tailscale_auth_key;
      format = "binary";
      key = "";
      mode = "0400";

      restartUnits = [ "tailscaled.service" ];
    };
  };
}
