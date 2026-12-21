# This file is used to setup the SOPS provider to inject
# secrets into NixOS
{ config, lib, ... }:

let
  # Kanidm OAuth2 clients (see kanidm.nix). Their secrets live in one file, one
  # key per client, and each app has a copy of its own secret encrypted for its
  # host or cluster.
  oidcClients = [
    "headscale"
    "headplane"
    "forgejo"
    "immich"
    "librechat"
    "karakeep"
    "miniflux"
    "proxmox"
  ];
  oidcClientSecret = client: owner: restartUnit: {
    sopsFile = ./secrets/oidc_client_secrets.yaml;
    format = "yaml";
    key = client;
    inherit owner;
    group = owner;
    mode = "0400";

    restartUnits = [ restartUnit ];
  };
in
{
  sops = {
    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      generateKey = false;
    };

    gnupg.sshKeyPaths = [ ];

    secrets = {
      "headplane/serverCookieSecret" = {
        sopsFile = ./secrets/server_cookie_secret;
        format = "binary";
        key = "";
        owner = "headscale";
        group = "headscale";
        mode = "0400";

        restartUnits = [ "headplane.service" ];
      };
      "headplane/headscaleApiKey" = {
        sopsFile = ./secrets/headscale_api_key;
        format = "binary";
        key = "";
        owner = "headscale";
        group = "headscale";
        mode = "0400";

        restartUnits = [ "headplane.service" ];
      };
      "tailscale-exporter/apiKey" = {
        sopsFile = ./secrets/tailscale_exporter_api_key;
        format = "binary";
        key = "";
        owner = "tailscale-exporter";
        group = "tailscale-exporter";
        mode = "0400";

        restartUnits = [ "docker-tailscale-exporter.service" ];
      };
      "tailscale/auth_key" = {
        sopsFile = ./secrets/tailscale_auth_key;
        format = "binary";
        key = "";
        mode = "0400";

        restartUnits = [ "tailscaled.service" ];
      };
      "kanidm/tls_key" = {
        sopsFile = ./secrets/kanidm_tls_key;
        format = "binary";
        owner = "kanidm";
        group = "kanidm";
        key = "";
        mode = "0400";

        restartUnits = [ "kanidm.service" ];
      };
      "kanidm/idm_admin_password" = {
        sopsFile = ./secrets/kanidm_admin_password;
        format = "binary";
        owner = "kanidm";
        group = "kanidm";
        key = "";
        mode = "0400";

        restartUnits = [ "kanidm.service" ];
      };
      # Headscale and Headplane read the same secret as Kanidm
      "headscale/oidc_client_secret" = oidcClientSecret "headscale" "headscale" "headscale.service";
      "headplane/oidc_client_secret" = oidcClientSecret "headplane" "headscale" "headplane.service";
      # Only the address, with no trailing newline (it is inserted into a JSON string)
      "kanidm/lore_email" = {
        sopsFile = ./secrets/kanidm_lore_email;
        format = "binary";
        owner = "kanidm";
        group = "kanidm";
        key = "";
        mode = "0400";

        restartUnits = [ "kanidm.service" ];
      };
    }
    # basicSecretFile of every OAuth2 client in kanidm.nix
    // lib.listToAttrs (
      map (
        client:
        lib.nameValuePair "kanidm/${client}_client_secret" (
          oidcClientSecret client "kanidm" "kanidm.service"
        )
      ) oidcClients
    );

    # Kanidm provisioning merges this file into the state built from kanidm.nix
    # (provision.extraJsonFile), so the email stays out of the repo and the Nix store
    templates."kanidm/provision-extra.json" = {
      content = builtins.toJSON {
        persons.lore.mailAddresses = [ config.sops.placeholder."kanidm/lore_email" ];
      };
      owner = "kanidm";
      group = "kanidm";
      mode = "0400";

      restartUnits = [ "kanidm.service" ];
    };
  };
}
