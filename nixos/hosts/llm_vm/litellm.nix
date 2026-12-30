{
  config,
  pkgs,
  homelabTopology,
  ...
}:
let
  llm = homelabTopology.services.llm;
  ollama = "http://127.0.0.1:${toString config.services.ollama.port}";
  postgres = config.services.postgresql;

  # Every model Ollama loads, under its own name
  configFile = (pkgs.formats.yaml { }).generate "litellm.yaml" {
    model_list =
      map (model: {
        model_name = model;
        litellm_params = {
          model = "ollama_chat/${model}";
          api_base = ollama;
        };
      }) config.services.ollama.loadModels
      # Speech to text, served by whisper-server through llama-swap
      # (whisper.nix): on the GPU, and on the CPU as a fallback
      ++ map (name: {
        model_name = name;
        litellm_params = {
          # Forwarded as the model name llama-swap starts the server under
          model = "openai/${name}";
          api_base = "http://127.0.0.1:${toString config.services.llama-swap.port}/v1";
          # Not checked, but the OpenAI client needs one
          api_key = "none";
        };
        model_info.mode = "audio_transcription";
      }) (builtins.attrNames config.services.llama-swap.settings.models);
    # The GPU server fails while Ollama's chat model fills the VRAM
    router_settings.fallbacks = [ { whisper = [ "whisper-cpu" ]; } ];
    litellm_settings.drop_params = true;
    general_settings = {
      # No admin UI login with the master key: needs a database admin user
      # with a password first. The master key keeps working for the API.
      disable_env_credential_login = true;
      # Only admins can sign in to the UI
      ui_access_mode = "admin_only";
    };
  };
in
{
  # LiteLLM, reached through Caddy at llm.<base_domain>: an OpenAI-compatible
  # gateway in front of Ollama, with per-app virtual keys stored in PostgreSQL.
  # The nixpkgs package cannot use a database (NixOS/nixpkgs#432925), so this
  # runs the official image, which ships the generated Prisma client.
  virtualisation.oci-containers = {
    backend = "podman";

    containers.litellm = {
      image = "ghcr.io/berriai/litellm:v1.108.36-lts@sha256:d99a87ebbfc0499cd8b19dadb06a2d98b3489eb107953a953e71035f7a14fc73";
      pull = "missing";
      cmd = [
        "--config"
        "/app/config.yaml"
        "--host"
        "0.0.0.0"
        "--port"
        (toString llm.port)
      ];
      # LITELLM_MASTER_KEY, LITELLM_SALT_KEY and DATABASE_URL
      environmentFiles = [ config.sops.templates."litellm.env".path ];
      volumes = [ "${configFile}:/app/config.yaml:ro" ];
      # Reaches Ollama and PostgreSQL on localhost
      extraOptions = [ "--network=host" ];
    };
  };

  services.postgresql = {
    enable = true;
    ensureDatabases = [ "litellm" ];
    ensureUsers = [
      {
        name = "litellm";
        ensureDBOwnership = true;
      }
    ];
  };

  # The container logs in over localhost, where PostgreSQL asks for a password
  systemd.services.litellm-db-password = {
    description = "Set the password of LiteLLM's PostgreSQL role";
    after = [ "postgresql-setup.service" ];
    requires = [ "postgresql-setup.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "postgres";
    };
    # printf is a shell builtin: the password never shows up in a command line
    script = ''
      printf "ALTER ROLE litellm WITH PASSWORD '%s';\n" \
        "$(cat ${config.sops.secrets."litellm/db_password".path})" |
        ${postgres.package}/bin/psql -v ON_ERROR_STOP=1 -d postgres
    '';
  };

  systemd.services.podman-litellm = {
    after = [ "litellm-db-password.service" ];
    requires = [ "litellm-db-password.service" ];
  };

  sops.templates."litellm.env".content = ''
    LITELLM_MASTER_KEY=${config.sops.placeholder."litellm/master_key"}
    LITELLM_SALT_KEY=${config.sops.placeholder."litellm/salt_key"}
    DATABASE_URL=postgresql://litellm:${
      config.sops.placeholder."litellm/db_password"
    }@127.0.0.1:${toString postgres.settings.port}/litellm
  '';
}
