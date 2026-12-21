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
  # Headscale and Headplane own their OIDC client names and public URLs (see headscale.nix)
  headscaleSettings = config.services.headscale.settings;
  headplaneSettings = config.services.headplane.settings;
  # Public URL of a service in the topology
  serviceUrl =
    name: "https://${homelabTopology.services.${name}.subdomain}.${homelabTopology.site.base_domain}";
  forgejoUrl = serviceUrl "forgejo";
  immichUrl = serviceUrl "immich";
  librechatUrl = serviceUrl "chat";
  karakeepUrl = serviceUrl "karakeep";
  minifluxUrl = serviceUrl "rss";
  proxmoxUrl = serviceUrl "proxmox";
  dependencyTrackUrl = serviceUrl "deptracker";
  # Claims every app below needs to find or create its user
  userScopes = [
    "openid"
    "profile"
    "email"
  ];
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
      # Private values (like email addresses) merged in at runtime (see sops.nix)
      extraJsonFile = config.sops.templates."kanidm/provision-extra.json".path;

      # Groups per SSO provider
      groups = {
        headscale_users = { };
        headplane_users = { };
        forgejo_users = { };
        immich_users = { };
        librechat_users = { };
        karakeep_users = { };
        miniflux_users = { };
        proxmox_users = { };
        dependencytrack_users = { };
      };

      # All persons that can login to Kanidm
      persons."lore" = {
        displayName = "lore";
        # The address comes from the kanidm/lore_email secret (see extraJsonFile)
        mailAddresses = [ ];
        groups = [
          "headscale_users"
          "headplane_users"
          "forgejo_users"
          "immich_users"
          "librechat_users"
          "karakeep_users"
          "miniflux_users"
          "proxmox_users"
          "dependencytrack_users"
        ];
      };

      # OAuth2 providers
      systems.oauth2 = {
        # Headscale SSO, used when a node logs in
        ${headscaleSettings.oidc.client_id} = {
          displayName = "Headscale";
          originUrl = "${headscaleSettings.server_url}/oidc/callback";
          originLanding = headscaleSettings.server_url;
          basicSecretFile = config.sops.secrets."kanidm/headscale_client_secret".path;
          # Official logo from the Headscale repository (docs/assets/logo/headscale3-dots.svg)
          imageFile = ./logos/headscale.svg;
          preferShortUsername = true;
          scopeMaps.headscale_users = [
            "openid"
            "profile"
            "email"
          ];
        };

        # Headplane SSO, used to log in to the web UI
        ${headplaneSettings.oidc.client_id} = {
          displayName = "Headplane";
          originUrl = "${headplaneSettings.server.base_url}/admin/oidc/callback";
          originLanding = "${headplaneSettings.server.base_url}/admin";
          basicSecretFile = config.sops.secrets."kanidm/headplane_client_secret".path;
          # Official logo from the Headplane repository (docs/public/logo.svg)
          imageFile = ./logos/headplane.svg;
          preferShortUsername = true;
          scopeMaps.headplane_users = [
            "openid"
            "profile"
            "email"
          ];
        };

        # Forgejo (docker/zero/forgejo)
        forgejo = {
          displayName = "Forgejo";
          originUrl = "${forgejoUrl}/user/oauth2/kanidm/callback";
          originLanding = forgejoUrl;
          # Official logo from the Forgejo repository (assets/logo.svg)
          imageFile = ./logos/forgejo.svg;
          basicSecretFile = config.sops.secrets."kanidm/forgejo_client_secret".path;
          preferShortUsername = true;
          # Forgejo's OAuth2 sources don't send a PKCE challenge (same as Gitea,
          # see the Kanidm book's Gitea example)
          allowInsecureClientDisablePkce = true;
          scopeMaps.forgejo_users = userScopes;
        };

        # Immich (docker/zero/immich), configured in its admin settings
        immich = {
          displayName = "Immich";
          originUrl = [
            "${immichUrl}/auth/login"
            "${immichUrl}/user-settings"
            # The mobile app's redirect, used through Immich's "Mobile Redirect URI Override"
            "${immichUrl}/api/oauth/mobile-redirect"
          ];
          originLanding = immichUrl;
          # Official logo from the Immich repository (design/immich-logo.svg)
          imageFile = ./logos/immich.svg;
          basicSecretFile = config.sops.secrets."kanidm/immich_client_secret".path;
          preferShortUsername = true;
          scopeMaps.immich_users = userScopes;
        };

        # LibreChat (nixos/hosts/llm_vm/librechat.nix)
        librechat = {
          displayName = "LibreChat";
          originUrl = "${librechatUrl}/oauth/openid/callback";
          originLanding = librechatUrl;
          # Official logo from the LibreChat repository (client/public/assets/logo.svg)
          imageFile = ./logos/librechat.svg;
          basicSecretFile = config.sops.secrets."kanidm/librechat_client_secret".path;
          preferShortUsername = true;
          # Its OpenID client expects RS256-signed ID tokens, Kanidm signs with ES256 by default
          enableLegacyCrypto = true;
          scopeMaps.librechat_users = userScopes;
        };

        # Karakeep (kubernetes/clusters/homelab/apps/notes/karakeep)
        karakeep = {
          displayName = "Karakeep";
          originUrl = "${karakeepUrl}/api/auth/callback/custom";
          originLanding = karakeepUrl;
          # Official logo from the Karakeep repository (apps/landing/public/icons/logo-icon.svg)
          imageFile = ./logos/karakeep.svg;
          basicSecretFile = config.sops.secrets."kanidm/karakeep_client_secret".path;
          preferShortUsername = true;
          # NextAuth's OpenID client expects RS256-signed ID tokens
          enableLegacyCrypto = true;
          scopeMaps.karakeep_users = userScopes;
        };

        # Miniflux (kubernetes/clusters/homelab/apps/notes/miniflux)
        miniflux = {
          displayName = "Miniflux";
          originUrl = "${minifluxUrl}/oauth2/oidc/callback";
          originLanding = minifluxUrl;
          # Official logo from the Miniflux repository (internal/ui/static/bin/icon.svg)
          imageFile = ./logos/miniflux.svg;
          basicSecretFile = config.sops.secrets."kanidm/miniflux_client_secret".path;
          preferShortUsername = true;
          scopeMaps.miniflux_users = userScopes;
        };

        # Proxmox VE (tofu/lancelot/proxmox-oidc.tf). Proxmox redirects back to
        # the page's origin, without a path.
        proxmox = {
          displayName = "Proxmox VE";
          originUrl = [
            proxmoxUrl
            "${proxmoxUrl}/"
          ];
          originLanding = proxmoxUrl;
          # Official logo from the pve-manager repository (www/images/logo-128.png)
          imageFile = ./logos/proxmox.png;
          basicSecretFile = config.sops.secrets."kanidm/proxmox_client_secret".path;
          preferShortUsername = true;
          # Proxmox's OpenID realms only accept RS256 ID tokens, and older
          # releases don't send a PKCE challenge
          enableLegacyCrypto = true;
          allowInsecureClientDisablePkce = true;
          scopeMaps.proxmox_users = userScopes;
        };

        # Dependency-Track (kubernetes/clusters/homelab/apps/automation/dependency-tracker).
        # The frontend runs the login in the browser, so it is a public client
        # (PKCE, no secret). The API server only validates the ID token.
        dependencytrack = {
          displayName = "Dependency-Track";
          public = true;
          originUrl = [
            dependencyTrackUrl
            "${dependencyTrackUrl}/"
            "${dependencyTrackUrl}/static/oidc-callback.html"
          ];
          originLanding = dependencyTrackUrl;
          # Official logo from the Dependency-Track branding repository (dt-logo-symbol.svg)
          imageFile = ./logos/dependencytrack.svg;
          preferShortUsername = true;
          # The API server's token validation expects RS256
          enableLegacyCrypto = true;
          # groups_name puts the plain group names in the groups claim, used for team sync
          scopeMaps.dependencytrack_users = userScopes ++ [ "groups_name" ];
        };
      };
    };
  };

  security.pki.certificateFiles = [
    ../../pki/kanidm/kanidm-ca.pem
  ];
}
