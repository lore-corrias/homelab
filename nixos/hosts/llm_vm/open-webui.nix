{
  config,
  homelabTopology,
  ...
}:
let
  chat = homelabTopology.services.chat;
in
{
  services.open-webui = {
    enable = true;
    host = "0.0.0.0";
    port = chat.port;
    environment = {
      ANONYMIZED_TELEMETRY = "False";
      DO_NOT_TRACK = "True";
      SCARF_NO_ANALYTICS = "True";

      # Ollama runs on the same VM
      OLLAMA_BASE_URL = "http://127.0.0.1:${toString config.services.ollama.port}";
      ENABLE_OPENAI_API = "False";
      WEBUI_URL = "https://${chat.subdomain}.${homelabTopology.site.base_domain}";

      # Once the admin exists, signing up can be closed entirely
      DEFAULT_USER_ROLE = "pending";
      # ENABLE_SIGNUP = "False";
    };
  };
}
