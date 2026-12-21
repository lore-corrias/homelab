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

    # Not under librechat/: the secret above is already the file /run/secrets/librechat.
    # Same value as the librechat key of oidc_client_secrets.yaml on the headscale host
    secrets."librechat-oidc/client_secret" = {
      sopsFile = ./secrets/openid_client_secret;
      format = "binary";
      key = "";
      mode = "0400";

      restartUnits = [ "librechat.service" ];
    };

    secrets."librechat-oidc/session_secret" = {
      sopsFile = ./secrets/openid_session_secret;
      format = "binary";
      key = "";
      mode = "0400";

      restartUnits = [ "librechat.service" ];
    };

    secrets."litellm/master_key" = {
      sopsFile = ./secrets/litellm.yaml;
      key = "master_key";
      restartUnits = [ "podman-litellm.service" ];
    };

    # LITELLM_SALT_KEY encrypts the credentials stored in the database: changing
    # it makes them unreadable
    secrets."litellm/salt_key" = {
      sopsFile = ./secrets/litellm.yaml;
      key = "salt_key";
      restartUnits = [ "podman-litellm.service" ];
    };

    secrets."litellm/db_password" = {
      sopsFile = ./secrets/litellm.yaml;
      key = "db_password";
      owner = "postgres";
      restartUnits = [
        "litellm-db-password.service"
        "podman-litellm.service"
      ];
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
