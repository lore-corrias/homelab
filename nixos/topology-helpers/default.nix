{ parsedTopology, lib, ... }:
let
  # Get the IPv4 address from the primary interface of an host
  getHostPrimaryAddress =
    hostName:
    let
      hostObj = parsedTopology.hosts.${hostName};
    in
    hostObj.interfaces.${hostObj.primary_interface}.address;

  # Whether a service runs in the cluster and is reached through Traefik
  isKubernetesService = service: (service.caddy_target or "direct") == "kubernetes";

  # Services reachable only from the tailnet
  privateServices = builtins.filter (service: (service.visibility or "public") == "tailnet") (
    builtins.attrValues parsedTopology.services
  );

  # Fully qualified domain of a service: <subdomain>.<base_domain>
  getServiceDomain = service: "${service.subdomain}.${parsedTopology.site.base_domain}";

  # Tailnet address that serves a service: Traefik for cluster services,
  # Caddy for everything else
  getServiceVpnAddress =
    service:
    if isKubernetesService service then
      parsedTopology.kubernetes.traefik.vpn_ip
    else
      parsedTopology.hosts.caddy.vpn_ip;

  # The bind address in the format <ip>:<port> of a service listening for traffic.
  # If the service has a `vpn_ip`, that is used for the address, otherwise the host
  # primary address is selected
  getServiceListenAddress =
    service:
    let
      name = service.subdomain or "(no subdomain)";
      targetIp = if service ? vpn_ip then service.vpn_ip else getHostPrimaryAddress service.host;
    in
    if !(service ? port) || !(service ? vpn_ip || service ? host) then
      throw "getServiceListenAddress: service '${name}' needs a `port` and either a `host` or a `vpn_ip` in services.toml"
    else
      "${targetIp}:${toString service.port}";
in
{
  inherit
    getHostPrimaryAddress
    isKubernetesService
    privateServices
    getServiceDomain
    getServiceVpnAddress
    getServiceListenAddress
    ;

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
