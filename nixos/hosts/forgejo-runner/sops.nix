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

    # forgejo-runner reads this file verbatim as the runner token (via systemd
    # LoadCredential=), so it must contain only the token. sops-nix ignores `key`
    # for dotenv files, hence YAML: `key` extracts just the value.
    secrets.forgejo-runner = {
      sopsFile = ./secrets/forgejo-runner.yaml;
      format = "yaml";
      key = "token";
      # systemd (root) reads it for LoadCredential= before starting the dynamic runner user.
      mode = "0400";

      restartUnits = [ "forgejo-runner-default.service" ];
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
