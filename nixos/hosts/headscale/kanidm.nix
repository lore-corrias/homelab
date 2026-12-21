# This file contains the configuration for the Kanidm service,
# used for SSO throughout the lab
{
  config,
  pkgs,
  homelabTopology,
  topologyHelpers,
  ...
}:

let
  kanidmService = homelabTopology.services.kanidm;
  kanidmDomain = "${kanidmService.subdomain}.${homelabTopology.site.base_domain}";
  kanidmUrl = "https://${topologyHelpers.getServiceListenAddress kanidmService}";
  # Headscale owns its OIDC client name and public URL (see headscale.nix)
  headscaleSettings = config.services.headscale.settings;
in
{
  services.kanidm = {
    package = pkgs.kanidmWithSecretProvisioning_1_12;

    # Server configuration
    server = {
      enable = true;
      settings = {
        origin = "https://${kanidmDomain}";
        domain = kanidmDomain;
        bindaddress = topologyHelpers.getServiceListenAddress kanidmService;
        # Trust the client address that Caddy puts in X-Forwarded-For, so logs and
        # rate limiting see the real client instead of the reverse proxy
        http_client_address_info."x-forward-for" = [ (topologyHelpers.getHostPrimaryAddress "caddy") ];
        # Configure backups to run every day at 22:00 and save them under the dir
        online_backup = {
          versions = 7;
          path = "/var/lib/kanidm/backups/";
          schedule = "00 22 * * *";
          compression = "gzip";
        };
        tls_chain = ../../pki/kanidm/kanidm-chain.pem;
        tls_key = config.sops.secrets."kanidm/tls_key".path;
      };
    };

    # Client configuration
    client = {
      enable = true;
      settings.uri = kanidmUrl;
    };

    # Provisioning
    provision = {
      enable = true;
      # Connect directly instead of going through Caddy; the certificate is
      # verified against our CA in the system trust store
      instanceUrl = kanidmUrl;
      # The SOPS secret containing the admin password
      idmAdminPasswordFile = config.sops.secrets."kanidm/idm_admin_password".path;

      # Groups per SSO provider
      groups.headscale_users = { };

      # All persons that can login to Kanidm
      persons."lore" = {
        displayName = "lore";
        mailAddresses = [ ];
        groups = [
          "headscale_users"
        ];
      };

      # OAuth2 providers
      systems.oauth2 = {
        # Headscale SSO
        ${headscaleSettings.oidc.client_id} = {
          displayName = "Headscale";
          originUrl = "${headscaleSettings.server_url}/oidc/callback";
          originLanding = headscaleSettings.server_url;
          basicSecretFile = config.sops.secrets."kanidm/headscale_client_secret".path;
          preferShortUsername = true;
          scopeMaps.headscale_users = [
            "openid"
            "profile"
            "email"
          ];
        };
      };
    };
  };

  security.pki.certificateFiles = [
    ../../pki/kanidm/kanidm-ca.pem
  ];
}
