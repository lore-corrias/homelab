{
  config,
  pkgs,
  homelabTopology,
  ...
}:
let
  chat = homelabTopology.services.chat;
  url = "https://${chat.subdomain}.${homelabTopology.site.base_domain}";
  kanidmUrl = "https://${homelabTopology.services.kanidm.subdomain}.${homelabTopology.site.base_domain}";
  # The client registered in Kanidm (see nixos/hosts/headscale/kanidm.nix)
  openidClientId = "librechat";
in
{
  # LibreChat, reached through Caddy at chat.<base_domain>
  services.librechat = {
    enable = true;
    enableLocalDB = true;

    # CREDS_KEY, CREDS_IV, JWT_SECRET and JWT_REFRESH_SECRET
    credentialsFile = config.sops.secrets.librechat.path;

    credentials = {
      OPENID_CLIENT_SECRET = config.sops.secrets."librechat/openid_client_secret".path;
      OPENID_SESSION_SECRET = config.sops.secrets."librechat/openid_session_secret".path;
    };

    env = {
      HOST = "0.0.0.0";
      PORT = chat.port;
      DOMAIN_CLIENT = url;
      DOMAIN_SERVER = url;
      NO_INDEX = true;

      # Only the Ollama endpoint below
      ENDPOINTS = "custom";

      # The first account becomes admin, then registrations can be closed
      ALLOW_REGISTRATION = false;
      # Log in through Kanidm. Without social registration only existing
      # users can log in: the first login links the account with the same email.
      ALLOW_SOCIAL_LOGIN = true;
      ALLOW_SOCIAL_REGISTRATION = false;

      OPENID_ISSUER = "${kanidmUrl}/oauth2/openid/${openidClientId}";
      OPENID_CLIENT_ID = openidClientId;
      OPENID_SCOPE = "openid profile email";
      OPENID_CALLBACK_URL = "/oauth/openid/callback";
      OPENID_USE_PKCE = true;
      OPENID_USERNAME_CLAIM = "preferred_username";
      OPENID_BUTTON_LABEL = "Log in with Kanidm";
    };

    settings = {
      version = "1.3.12";
      endpoints.custom = [
        {
          name = "Ollama";
          apiKey = "ollama";
          baseURL = "http://127.0.0.1:${toString config.services.ollama.port}/v1/";
          models = {
            default = config.services.ollama.loadModels;
            fetch = true;
          };
          titleConvo = true;
          titleModel = "current_model";
          modelDisplayLabel = "Ollama";
        }
      ];
    };
  };

  services.mongodb = {
    package = pkgs.mongodb-ce;
    extraConfig = ''
      storage.wiredTiger.engineConfig.cacheSizeGB: 0.25
    '';
  };
}
