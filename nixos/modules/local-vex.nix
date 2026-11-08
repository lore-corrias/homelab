{ baseline }:
{
  config,
  lib,
  ...
}:

# Extends the nixos-vex feed with the fleet's own triage: statements from
# ../vex/local.openvex.json plus any a host appends to homelab.vex.extraStatements.
# The merged document keeps upstream's metadata so provenance still points at
# the pinned nixos-vex feed; the hash of the local statements is recorded next
# to it.
let
  cfg = config.homelab.vex;
  upstream = lib.importJSON baseline;
  statements = upstream.statements ++ cfg.extraStatements;

  # nixos-vex indexes statements by @id, so a duplicate would be dropped silently.
  duplicates = lib.attrNames (
    lib.filterAttrs (_: group: builtins.length group > 1) (lib.groupBy (st: st."@id") statements)
  );
in
{
  options.homelab.vex.extraStatements = lib.mkOption {
    type = lib.types.listOf lib.types.attrs;
    default = [ ];
    description = ''
      OpenVEX statements appended to the upstream nixos-vex baseline. Their @id
      must not collide with upstream ones; nixos-vex condition markers apply.
    '';
  };

  config = {
    homelab.vex.extraStatements = (lib.importJSON ../vex/local.openvex.json).statements;

    nixosVex.feed =
      if duplicates != [ ] then
        throw "homelab.vex: duplicate statement @id: ${lib.concatStringsSep ", " duplicates}"
      else
        # builtins.toFile keeps the feed an evaluation-time file (no IFD when
        # nixos-vex reads it back with importJSON).
        builtins.toFile "nixos-vex-feed.openvex.json" (
          builtins.toJSON (
            upstream
            // {
              inherit statements;
              "homelab:local_statements_sha256" = builtins.hashString "sha256" (
                builtins.toJSON cfg.extraStatements
              );
            }
          )
        );
  };
}
