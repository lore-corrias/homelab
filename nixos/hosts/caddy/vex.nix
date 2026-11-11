# Triage that only holds for caddy's closure; fleet-wide verdicts belong in
# ../../vex/local.openvex.json.
{
  homelab.vex.extraStatements = (builtins.fromJSON (builtins.readFile ./vex.openvex.json)).statements;
}
