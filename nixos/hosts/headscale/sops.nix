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
      "kanidm/headscale_client_secret" = {
        sopsFile = ./secrets/headscale_client_secret;
        format = "binary";
        owner = "kanidm";
        group = "kanidm";
        key = "";
        mode = "0400";

        restartUnits = [ "kanidm.service" ];
      };
      "headscale/oidc_client_secret" = {
        sopsFile = ./secrets/headscale_client_secret;
        format = "binary";
        owner = "headscale";
        group = "headscale";
        key = "";
        mode = "0400";

        restartUnits = [ "headscale.service" ];
      };
      "kanidm/headplane_client_secret" = {
        sopsFile = ./secrets/headplane_client_secret;
        format = "binary";
        owner = "kanidm";
        group = "kanidm";
        key = "";
        mode = "0400";

        restartUnits = [ "kanidm.service" ];
      };
      "headplane/oidc_client_secret" = {
        sopsFile = ./secrets/headplane_client_secret;
        format = "binary";
        owner = "headscale";
        group = "headscale";
        key = "";
        mode = "0400";

        restartUnits = [ "headplane.service" ];
      };
    };
  };
}
