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
    # Pulled automatically at startup. The first one is LibreChat's default.
    loadModels = [
      # Chat: the best quality that fits entirely in the 6 GB of VRAM
      "qwen3.5:4b-q8_0"
      # Apps such as Mindwtr: no thinking step, so it answers immediately
      "qwen3:4b-instruct-2507-q4_K_M"
    ];
    environmentVariables = {
      OLLAMA_CONTEXT_LENGTH = "8192";
      # Free the VRAM soon after the last request, for the other model and
      # for Whisper (whisper.nix)
      OLLAMA_KEEP_ALIVE = "5m";
      # Both models do not fit in VRAM together: keep one loaded at a time
      OLLAMA_MAX_LOADED_MODELS = "1";
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KV_CACHE_TYPE = "q8_0";
    };
  };
}
