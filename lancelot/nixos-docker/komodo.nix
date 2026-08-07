{
  config,
  pkgs,
  homelabTopology,
  ...
}:

let
  dockerHost = homelabTopology.hosts.nixos_docker;
  dockerInterface = dockerHost.interfaces.${dockerHost.primary_interface};
  komodoService = homelabTopology.services.komodo;
  komodoDir = "/home/lore/komodo";
  komodoBackupsDir = "${komodoDir}/backups";
  komodoKeysDir = "${komodoDir}/keys";
  komodoPeripheryDir = "${komodoDir}/periphery";
  komodoSyncsDir = "${komodoDir}/syncs";
  coreComposeFile = ./composes/komodo.yaml;
in
{
  systemd.tmpfiles.rules = [
    "d ${komodoDir} 0750 lore lore -"
    "d ${komodoBackupsDir} 0750 lore lore -"
    "d ${komodoDir}/stacks 0750 lore lore -"
    "d ${komodoKeysDir} 0750 lore lore -"
    "d ${komodoSyncsDir} 0750 lore lore -"
    "d ${komodoPeripheryDir} 0750 lore lore -"
  ];

  systemd.user.services.komodo = {
    description = "Komodo Core, Periphery and MongoDB";
    wantedBy = [ "default.target" ];
    after = [
      "docker.service"
      "docker.socket"
    ];
    wants = [
      "docker.service"
      "docker.socket"
    ];
    unitConfig.RequiresMountsFor = config.sops.secrets."komodo".path;

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.docker}/bin/docker compose --project-name komodo --file ${coreComposeFile} up --detach";
      ExecStop = "${pkgs.docker}/bin/docker compose --project-name komodo --file ${coreComposeFile} down";
    };

    environment = {
      DOCKER_HOST = "unix:///run/user/%U/docker.sock";
      HOMELAB_TIME_ZONE = homelabTopology.site.time_zone;
      KOMODO_BIND_ADDRESS = dockerInterface.address;
      KOMODO_PORT = toString komodoService.port;
      KOMODO_PUBLIC_URL = "https://${komodoService.subdomain}.${homelabTopology.site.base_domain}";
    };
  };
}
