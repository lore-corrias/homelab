# Public badges with a few numbers from Prometheus, reached through the home Caddy.
# Only the queries below can be read, never Prometheus itself. Anyone can see the
# results, also as JSON with the labels of the query: keep host names, addresses and
# exact versions out of both.
{
  config,
  pkgs,
  homelabTopology,
  ...
}:
let
  service = homelabTopology.services.kromgo;

  # A tool's version as major.minor, read from a label of one of its metrics,
  # which can also be a whole image reference (name:version@digest). The
  # query itself drops the rest, because the JSON output includes the labels. While
  # an upgrade is running, the version most instances have wins.
  versionBadge =
    {
      id,
      title,
      icon,
      color,
      metric,
      label,
    }:
    {
      inherit id title icon;
      labelColor = color;
      query = ''topk(1, count by (v) (label_replace(${metric}, "v", "$2", "${label}", "([^@]*:)?v?([0-9]+[.][0-9]+).*")))'';
      valueExpr = ''labels[?"v"].orValue("unknown")'';
      colorExpr = ''"grey"'';
    };

  # The result of a Forgejo workflow's last run on main (see json-exporter.nix).
  # Forgejo has its own badges, but only the tailnet reaches them.
  workflowBadge =
    {
      id,
      title,
      workflow,
    }:
    {
      inherit id title;
      # Drops the host label, which the JSON output would show
      query = ''max by (status) (forgejo_workflow_last_run{workflow="${workflow}"})'';
      valueExpr = ''labels[?"status"].orValue("unknown")'';
      colorExpr = ''labels[?"status"].orValue("") == "success" ? "green" : "red"'';
    };

  configFile = (pkgs.formats.yaml { }).generate "kromgo.yaml" {
    # The home page would list every badge
    gallery.enabled = false;

    # `valueExpr` and `colorExpr` are CEL: numbers need a decimal point
    badges = [
      {
        id = "nodes";
        title = "Kubernetes nodes";
        query = "count(kube_node_info)";
        colorExpr = ''"blue"'';
      }
      {
        id = "pods";
        title = "Running pods";
        query = ''sum(kube_pod_status_phase{phase="Running"})'';
        colorExpr = ''"blue"'';
      }
      {
        id = "uptime";
        title = "Service uptime (7d)";
        # Counts every check equally: averaging per service would let the first
        # failed checks of a new one pull the total down
        query = ''100 * sum(sum_over_time(probe_success{job="blackbox-http"}[7d])) / sum(count_over_time(probe_success{job="blackbox-http"}[7d]))'';
        valueExpr = ''humanizeFloat(math.round(result * 10.0) / 10.0) + "%"'';
        colorExpr = ''colorScale(result, [95.0, 99.0], ["red", "orange", "green"])'';
      }
      {
        id = "alerts";
        title = "Firing alerts";
        # Watchdog always fires. Without alerts, count() returns nothing instead of 0
        query = ''count(ALERTS{alertstate="firing",alertname!="Watchdog"}) or vector(0)'';
        colorExpr = ''colorScale(result, [1.0, 5.0], ["green", "orange", "red"])'';
      }
    ]
    ++ map workflowBadge [
      {
        id = "ci-nixos";
        title = "NixOS fleet";
        workflow = "nix-ci";
      }
      {
        id = "ci-flux";
        title = "Flux manifests";
        workflow = "flux-ci";
      }
      {
        id = "ci-docker";
        title = "Docker stacks";
        workflow = "docker-ci";
      }
    ]
    # The tools in the README that report their version to Prometheus
    ++ map versionBadge [
      {
        id = "nixos";
        title = "NixOS";
        icon = "si:nixos";
        color = "#5277C3";
        metric = ''node_os_info{id="nixos"}'';
        label = "version_id";
      }
      {
        id = "talos";
        title = "Talos";
        icon = "si:talos";
        color = "#FF7300";
        metric = ''node_os_info{id="talos"}'';
        label = "version_id";
      }
      {
        id = "kubernetes";
        title = "Kubernetes";
        icon = "si:kubernetes";
        color = "#326CE5";
        metric = ''kubernetes_build_info{job="apiserver"}'';
        label = "git_version";
      }
      {
        id = "flux";
        title = "Flux";
        icon = "si:flux";
        color = "#5468FF";
        metric = "flux_instance_info";
        label = "revision";
      }
      {
        id = "doco-cd";
        title = "doco-cd";
        icon = "si:docker";
        color = "#2496ED";
        metric = "doco_cd_info";
        label = "version";
      }
      {
        # From the pods of its last jobs, which the CronJob keeps
        id = "renovate";
        title = "Renovate";
        icon = "si:renovate";
        color = "#308BE3";
        metric = ''kube_pod_container_info{container="renovate-bot"}'';
        label = "image_spec";
      }
    ];
  };
in
{
  virtualisation.oci-containers = {
    backend = "podman";

    containers.kromgo = {
      image = "ghcr.io/home-operations/kromgo:0.16.4@sha256:f55f7b5590a394e3ea47f5debf8c75e01898c3f915331aa28568b6fd8d426310";
      pull = "missing";
      environment = {
        KROMGO_PROMETHEUS_URL = "http://127.0.0.1:${toString config.services.prometheus.port}";
        KROMGO_SERVER_PORT = toString service.port;
        KROMGO_METRICS_ENABLED = "false";
      };
      volumes = [ "${configFile}:/config/config.yaml:ro" ];
      extraOptions = [
        # Reaches Prometheus on localhost. The firewall only opens the port on the tailnet
        "--network=host"
        "--read-only"
        "--cap-drop=all"
      ];
    };
  };
}
