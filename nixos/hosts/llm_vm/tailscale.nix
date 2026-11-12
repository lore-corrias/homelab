{
  config,
  homelabTopology,
  ...
}:

let
  tailscaleLoginServer = "https://${homelabTopology.services.headscale.subdomain}.${homelabTopology.site.base_domain}";
in
{
  services.tailscale = {
    enable = true;
    authKeyFile = config.sops.secrets."tailscale/auth_key".path;
    extraUpFlags = [
      "--login-server=${tailscaleLoginServer}"
      "--accept-dns=true"
      "--hostname=${homelabTopology.hosts.llm_vm.hostname}"
      "--reset"
    ];
    openFirewall = true;
  };
}
