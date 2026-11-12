# This file is used to setup the SOPS provider to inject
# secrets into NixOS
{ ... }:

{
  sops = {
    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      generateKey = false;
    };

    gnupg.sshKeyPaths = [ ];

    secrets.librechat = {
      sopsFile = ./secrets/librechat.env;
      format = "dotenv";
      key = "";
      mode = "0400";

      restartUnits = [ "librechat.service" ];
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
