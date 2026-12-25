{
  config,
  pkgs,
  ...
}:

# Receives the metrics pushed by Proxmox and pfSense.
let
  port = 8086;

  secretPath = name: config.sops.secrets."influxdb/${name}".path;

  # InfluxDB has no declarative databases or users, so create them on boot.
  # Every statement can be run again; passwords follow the secrets.
  setup = pkgs.writeShellApplication {
    name = "influxdb-setup";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      url=http://127.0.0.1:${toString port}/query
      admin_password=$(< ${secretPath "admin_password"})

      # Escape a value for a quoted InfluxQL string or identifier
      escape() {
        local value=''${1//\\/\\\\}
        value=''${value//\'/\\\'}
        printf '%s' "''${value//\"/\\\"}"
      }

      # Statements and passwords go through pipes, never the command line.
      # Extra curl config lines (the credentials) are read from stdin of -K.
      send() {
        printf '%s' "$2" |
          curl --silent --show-error --config <(printf '%s' "$1") --data-urlencode q@- "$url"
      }

      admin_auth="user = \"admin:$(escape "$admin_password")\""

      # Run a statement as admin, failing on an HTTP or InfluxQL error
      query() {
        local response
        response=$(send "$admin_auth" "$1")
        if ! jq --exit-status '.error == null and all(.results[]; .error == null)' <<<"$response" >/dev/null; then
          printf 'InfluxDB: %s\n' "$response" >&2
          return 1
        fi
      }

      # Without any user, the only statement accepted is creating the first admin.
      # Once it exists this is rejected, which is fine: the next query checks it.
      send "" "CREATE USER \"admin\" WITH PASSWORD '$(escape "$admin_password")' WITH ALL PRIVILEGES" >/dev/null
      query "SHOW DATABASES"

      # setup_database <database> <user> <password>
      setup_database() {
        local database user password
        database=$(escape "$1")
        user=$(escape "$2")
        password=$(escape "$3")

        query "CREATE DATABASE \"$database\""
        # Fails if the user exists with another password, fixed by SET PASSWORD
        query "CREATE USER \"$user\" WITH PASSWORD '$password'" 2>/dev/null || true
        query "SET PASSWORD FOR \"$user\" = '$password'"
        query "GRANT ALL ON \"$database\" TO \"$user\""
      }

      setup_database pfsense \
        "$(< ${secretPath "telegraf_username"})" "$(< ${secretPath "telegraf_password"})"
      setup_database proxmox \
        "$(< ${secretPath "proxmox_username"})" "$(< ${secretPath "proxmox_password"})"
    '';
  };
in
{
  services.influxdb = {
    enable = true;

    settings = {
      reporting-disabled = true;

      http = {
        auth-enabled = true;
        # Pushed to over the tailnet; the firewall only opens tailscale0
        bind-address = ":${toString port}";
      };
    };
  };

  systemd.services.influxdb-setup = {
    description = "Create the InfluxDB databases and users";
    wantedBy = [ "multi-user.target" ];
    requires = [ "influxdb.service" ];
    after = [ "influxdb.service" ];
    # Run again when the secrets change
    restartTriggers = [ config.sops.secrets."influxdb/admin_password".sopsFile ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${setup}/bin/influxdb-setup";
    };
  };

  # The `influx` shell, for looking at the data
  environment.systemPackages = [ config.services.influxdb.package ];
}
