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

    secrets.forgejo-runner = {
      sopsFile = ./secrets/forgejo-runner.env;
      format = "dotenv";
      key = "";
      # systemd reads the EnvironmentFile before starting the dynamic runner user.
      mode = "0400";

      restartUnits = [ "gitea-runner-default.service" ];
    };

    secrets."tailscale/auth_key" = {
      sopsFile = ./secrets/tailscale_auth_key;
      format = "binary";
      key = "";
      mode = "0400";

      restartUnits = [ "tailscaled.service" ];
    };

    secrets.atticd = {
      sopsFile = ./secrets/atticd.env;
      format = "dotenv";
      key = "";
      mode = "0400";

      restartUnits = [ "atticd.service" ];
    };
  };
}
