{
  pkgs-unstable,
  ...
}:
{
  # Ollama
  services.ollama = {
    enable = true;
    package = pkgs-unstable.ollama-cuda; # older nixpkgs: acceleration = "cuda"; instead
    # Only LibreChat and LiteLLM, on this host, talk to it: the API has no
    # authentication and includes model management
    host = "127.0.0.1";
    loadModels = [ "qwen3.5:4b" ]; # pulled automatically at startup
    environmentVariables = {
      OLLAMA_CONTEXT_LENGTH = "8192";
      OLLAMA_KEEP_ALIVE = "30m";
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KV_CACHE_TYPE = "q8_0";
    };
  };
}
