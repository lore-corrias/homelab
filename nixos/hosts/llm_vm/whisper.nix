{
  pkgs,
  pkgs-unstable,
  ...
}:
let
  # From pkgs-unstable, where cudaCapabilities limits the CUDA kernels to the
  # RTX 4050: not in the binary cache, so it is compiled like ollama-cuda
  whisper-cpp = pkgs-unstable.whisper-cpp.override { cudaSupport = true; };

  # Multilingual: the `.en` and distil models only transcribe English
  model = pkgs.fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin";
    hash = "sha256-OUIhcJzVrR9AxG5gMcphvOiJMebgiMGIKUxtWlX/p+I=";
  };

  # The same options for the GPU and the CPU server
  serverCmd =
    server:
    toString [
      server
      "--host 127.0.0.1"
      "--port \${PORT}"
      "--model ${model}"
      # Italian dictation: no language guessing on short clips
      "--language it"
      # LiteLLM always asks for verbose_json, whose language probabilities
      # run the encoder a second time: twice the time, for a fixed language
      "--no-language-probabilities"
      # The path OpenAI clients call
      "--inference-path /v1/audio/transcriptions"
      # Phones and browsers record m4a or webm; whisper.cpp only reads WAV.
      # The service's filesystem is read-only apart from its private /tmp.
      "--convert"
      "--tmp-dir /tmp"
    ];
in
{
  # Speech to text on the GPU: on the CPU, the encoder of large-v3-turbo takes
  # ~17 s for any note up to 30 s. llama-swap starts whisper-server when a
  # transcription arrives and stops it once idle, like Ollama with its models,
  # so it only holds VRAM while in use. Only LiteLLM, on this host, talks to it.
  services.llama-swap = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 8090;
    settings.models = {
      whisper = {
        cmd = serverCmd "${whisper-cpp}/bin/whisper-server";
        # Seconds without requests before the model is unloaded. Kept short:
        # while loaded it holds ~1 GB of VRAM, and a chat model loading in the
        # meantime would not fit entirely on the GPU
        ttl = 60;
      };

      # Fallback when the GPU has no room, e.g. while Ollama's chat model is
      # loaded: LiteLLM retries here (litellm.nix). ~17 s per note instead of
      # failing. nixpkgs' default build is CPU-only, and in the binary cache.
      whisper-cpu = {
        cmd = serverCmd "${pkgs.whisper-cpp}/bin/whisper-server --threads 4";
        ttl = 60;
      };
    };
  };

  # whisper-server runs `ffmpeg` for --convert
  systemd.services.llama-swap.path = [ pkgs.ffmpeg-headless ];
}
