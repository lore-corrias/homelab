{
  pkgs-unstable,
  ...
}:
{
  # Ollama
  services.ollama = {
    enable = true;
    package = pkgs-unstable.ollama-cuda; # older nixpkgs: acceleration = "cuda"; instead
    host = "0.0.0.0";
    loadModels = [ "qwen3.5:4b" ]; # pulled automatically at startup
    environmentVariables = {
      OLLAMA_CONTEXT_LENGTH = "8192";
      OLLAMA_KEEP_ALIVE = "30m";
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KV_CACHE_TYPE = "q8_0";
    };
  };
}
