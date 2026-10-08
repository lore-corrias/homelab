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
      # Don't accept DNS entries, otherwise during Headscale restarts the Headscale
      # DNS server is queried. This makes all DNS resolutions drop
      "--accept-dns=false"
      "--hostname=headscale"
      "--reset"
    ];
    openFirewall = true;
  };
}
