{ parsedTopology, lib, ... }:
{
  # Get the IPv4 address from the primary interface of an host
  getHostPrimaryAddress =
    hostName:
    let
      hostObj = parsedTopology.hosts.${hostName};
    in
    hostObj.interfaces.${hostObj.primary_interface}.address;

  # Format an host's network interfaces in a format that can be
  # provided to `systemd.network.networks`
  getSystemdHostInterfaces = lib.mapAttrs' (
    ifaceName: ifaceCfg:
    let
      netCfg = parsedTopology.networks.${ifaceCfg.network};
    in
    lib.nameValuePair "10-${ifaceName}" {
      matchConfig.Name = ifaceName;
      address = [ "${ifaceCfg.address}/${toString ifaceCfg.prefix_length}" ];
      routes = [ { Gateway = netCfg.gateway; } ];
      networkConfig = lib.optionalAttrs (netCfg ? dns_servers) {
        DNS = netCfg.dns_servers;
      };
    }
  );
}
