{
  config,
  pkgs,
  homelabTopology,
  ...
}:

let
  primaryAddress = host: host.interfaces.${host.primary_interface}.address;
  runnerAddress = primaryAddress homelabTopology.hosts.forgejo-runner;
  atticDomain = "${homelabTopology.services.atticd.subdomain}.${homelabTopology.site.base_domain}";
in
{
  services.atticd = {
    enable = true;

    environmentFile = config.sops.secrets.atticd.path;

    settings = {
      listen = "${runnerAddress}:8080";

      jwt = { };

      # Data chunking
      #
      # Warning: If you change any of the values here, it will be
      # difficult to reuse existing chunks for newly-uploaded NARs
      # since the cutpoints will be different. As a result, the
      # deduplication ratio will suffer for a while after the change.
      chunking = {
        # The minimum NAR size to trigger chunking
        #
        # If 0, chunking is disabled entirely for newly-uploaded NARs.
        # If 1, all NARs are chunked.
        nar-size-threshold = 64 * 1024; # 64 KiB

        # The preferred minimum size of a chunk, in bytes
        min-size = 16 * 1024; # 16 KiB

        # The preferred average size of a chunk, in bytes
        avg-size = 64 * 1024; # 64 KiB

        # The preferred maximum size of a chunk, in bytes
        max-size = 256 * 1024; # 256 KiB
      };

      allowed-hosts = [ atticDomain ];
      api-endpoint = "https://${atticDomain}/";

      garbage-collection = {
        interval = "12 hours";
        default-retention-period = "30 days";
      };
    };
  };

  environment.systemPackages = [
    pkgs.attic-client
  ];
}
