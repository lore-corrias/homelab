{
  description = "Shared helper functions for the homelab topology";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
  };

  outputs =
    { nixpkgs, ... }:
    {
      # Import the functions
      lib =
        parsedTopology:
        import ./default.nix {
          inherit parsedTopology;
          lib = nixpkgs.lib;
        };
    };
}
