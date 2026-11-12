{
  config,
  pkgs,
  homelabTopology,
  ...
}:
let
  chat = homelabTopology.services.chat;
  url = "https://${chat.subdomain}.${homelabTopology.site.base_domain}";
in
{
  # LibreChat, reached through Caddy at chat.<base_domain>
  services.librechat = {
    enable = true;
    enableLocalDB = true;

    # CREDS_KEY, CREDS_IV, JWT_SECRET and JWT_REFRESH_SECRET
    credentialsFile = config.sops.secrets.librechat.path;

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
      ALLOW_SOCIAL_LOGIN = false;
      ALLOW_SOCIAL_REGISTRATION = false;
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
