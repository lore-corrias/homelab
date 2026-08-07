# This file is used to setup the SOPS provider to inject
# secrets into NixOS
{ pkgs, ... }:

{
  systemd.user.services.refresh-docker = {
    description = "Refresh rootless Docker before Komodo";

    before = [ "komodo.service" ];
    partOf = [ "komodo.service" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.systemd}/bin/systemctl --user restart docker.service";
    };
  };

  # Merge these dependencies into your existing Komodo user unit.
  systemd.user.services.komodo = {
    requires = [ "refresh-docker.service" ];
    after = [
      "docker.service"
      "refresh-docker.service"
    ];
  };

  sops = {
    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      generateKey = false;
    };

    gnupg.sshKeyPaths = [ ];

    secrets.komodo = {
      sopsFile = ./secrets/komodo.yaml;
      format = "yaml";
      key = "";
      owner = "lore";
      group = "lore";
      mode = "0400";

      restartUnits = [ ];
    };

    secrets.caddy = {
      sopsFile = ./secrets/caddy.env;
      format = "dotenv";
      key = "";
      owner = "caddy";
      group = "caddy";
      mode = "0400";

      restartUnits = [ "caddy.service" ];
    };
  };
}
