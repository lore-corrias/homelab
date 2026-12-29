# Ready-made dashboards, pinned by revision and hash
{
  lib,
  fetchurl,
  runCommand,
}:
let
  grafanaCom =
    id: revision:
    "https://grafana.com/api/dashboards/${toString id}/revisions/${toString revision}/download";
  github =
    repo: rev: path:
    "https://raw.githubusercontent.com/${repo}/${rev}/${path}";
  # Dashboards of https://monitoring.mixins.dev, already built from Jsonnet
  mixin =
    path:
    github "monitoring-mixins/website" "6b293a37da97fb814307323c4ba92da303eb9955" "assets/${path}";

  # Adapts a dashboard to the names used here. The build fails when the old text
  # is gone, so an update can't silently drop a change.
  swap = old: new: [
    "--replace-fail"
    old
    new
  ];

  folders = {
    lancelot = {
      caddy-hosts = {
        url = grafanaCom 24146 1;
        hash = "sha256-vw/O3bNKQ0tJwhsZKYvkMU6jeqkG+sfCtA7YT0vp3YY=";
      };
      headscale = {
        url = grafanaCom 24516 7;
        hash = "sha256-5/seRxEJb4DlfgPYceY1ie/Lgc454GMuQZcrwrFR8d0=";
      };
      nvidia-gpu = {
        url = grafanaCom 14574 21;
        hash = "sha256-tkb8WjvzaDGDBs/Hs8VXztciuhqutxFr4QpvLlha/+U=";
      };
      pfsense-node = {
        url = grafanaCom 16877 2;
        hash = "sha256-igGQXoJROvVGS4VLj0DGmX8BTdF32fwTELL5wp0Xaz4=";
        # Made for a job per firewall and for other network cards
        replace = [
          (swap "n6ZO0btnz" "prometheus")
          (swap "pfsense.+" "node")
          (swap "^.{3,4}" "^vtnet")
          (swap "node_uname_info,job" ''node_uname_info{host=\"router\"},job'')
          (swap ''node_uname_info{job=~\"$job\"}'' ''node_uname_info{host=\"router\",job=~\"$job\"}'')
        ];
      };
    };
    zero = {
      doco-cd = {
        url = grafanaCom 23980 1;
        hash = "sha256-l8CVqR4KOrNv8AGOoKlb1AQ+5lLoqzk9fnyCsLAa9Mg=";
      };
      zfs-overview = {
        url = grafanaCom 24987 12;
        hash = "sha256-eD1TpUS34v0KRPtjuP9cM4Bm5hDfhEiC4b78QJTQrzI=";
        # Only list the hosts with a pool, not every one with the ZFS module
        replace = [
          (swap "node_zfs_arc_size, instance" "node_zfs_zpool_state, instance")
        ];
      };
    };
    kubernetes = {
      apiserver = {
        url = grafanaCom 15761 22;
        hash = "sha256-xt1wgk9gnF4GuwgQBsZrgVLqnXG1LG1ShJsSLes+LVc=";
      };
      coredns = {
        url = grafanaCom 15762 22;
        hash = "sha256-pYYIAoDAkRlU7QOUuDSRlmQjaAV/99AQ29jM1djh0b8=";
      };
      cronjobs = {
        url = grafanaCom 25628 1;
        hash = "sha256-YBIhD4RPdcPdCRcLEaAg9PLC5zS64xOEGFodVC2p33I=";
        # Only list the namespaces that have CronJobs
        replace = [
          (swap "kube_pod_info, namespace" "kube_cronjob_info, namespace")
        ];
      };
      etcd = {
        url = grafanaCom 20330 8;
        hash = "sha256-+kzQ45dFMTFHUh2hCdPc/MLLz0JlkxxhWwpVOiMhvPY=";
        # The jobs have shorter names here
        replace = [
          (swap "controlplane-apiserver" "apiserver")
          (swap "controlplane-etcd" "etcd")
        ];
      };
      flux-cluster = {
        url =
          github "fluxcd/flux2-monitoring-example" "7ab65dc8b90f7a6751d88f18bbb4e1bee33bf334"
            "monitoring/configs/dashboards/cluster.json";
        hash = "sha256-KlLUFsp/7hZsdwNSQzLTyOWGgIwh/1Z5olnJ3XRO0wk=";
        # flux-operator exports the same data under other names
        replace = [
          (swap "customresource_kind" "kind")
          (swap "gotk_resource_info" "flux_resource_info")
          # The durations have the resource's namespace in the plain label
          (swap ''{namespace=~\"$operator_namespace\",exported_namespace=~\"$namespace\"'' ''{namespace=~\"$namespace\"'')
          (swap ''suspended=\"true\"'' ''suspended=\"True\"'')
        ];
      };
      kubernetes-global = {
        url = grafanaCom 15757 47;
        hash = "sha256-Tk+fxEt2K0C3nR7QPgiqzOFaN7X9t2CMgpB2w+VMgQA=";
      };
      kubernetes-nodes = {
        url = grafanaCom 15759 40;
        hash = "sha256-mseUOBDODFRIey6xVBOcZBPUflYDne8cMumJnzZ97vY=";
        # The kubelet's own metrics have the node in `instance`
        replace = [
          (swap "container_cpu_usage_seconds_total{node=" "container_cpu_usage_seconds_total{instance=")
          (swap "container_memory_working_set_bytes{node=" "container_memory_working_set_bytes{instance=")
          (swap "kubelet_volume_stats_capacity_bytes{node=" "kubelet_volume_stats_capacity_bytes{instance=")
          (swap "kubelet_volume_stats_inodes{node=" "kubelet_volume_stats_inodes{instance=")
          (swap "kubelet_volume_stats_inodes_used{node=" "kubelet_volume_stats_inodes_used{instance=")
          (swap "kubelet_volume_stats_used_bytes{node=" "kubelet_volume_stats_used_bytes{instance=")
          (swap "machine_cpu_cores{node=" "machine_cpu_cores{instance=")
          (swap "machine_memory_bytes{node=" "machine_memory_bytes{instance=")
        ];
      };
      longhorn = {
        url = grafanaCom 16888 14;
        hash = "sha256-UVVYsbRkGu9XyYqSfhPiXiiR3fe+uZ+hVPEFsJ+N8xQ=";
      };
      metallb = {
        url = grafanaCom 20162 6;
        hash = "sha256-+XBreCm8bkQBEEhmZcHlTUGr1ff5eii7G7LbieZgYmQ=";
      };
      traefik = {
        url = mixin "traefik/dashboards/traefikdash.json";
        hash = "sha256-acDvNUWpvOAKccZcBWaenb8UT1iqaliApyqxndGO6KU=";
      };
      tuppr = {
        url =
          github "home-operations/tuppr" "a051c1bcd84045ced7ec57e5c88d3522ea6bb034"
            "charts/tuppr/dashboards/tuppr.json";
        hash = "sha256-CQjP9JHngGfoOvOrSncRUvoK5STyIT2666gT/lQU0oM=";
      };
    };
    monitoring = {
      alertmanager = {
        url = grafanaCom 21864 5;
        hash = "sha256-0R/Z8uYk0n+fSXrS3pfAUF+iCJXAut5GmFpm6KO5RhA=";
        # Made for an Alertmanager running in a pod
        replace = [
          (swap "alertmanager_build_info,pod" "alertmanager_build_info,instance")
        ];
      };
      alloy-controller = {
        url =
          github "grafana/alloy" "v1.23.0"
            "operations/alloy-mixin/rendered/dashboards/alloy-controller.json";
        hash = "sha256-BMpNEXGrC8+MNqsWhP+aFgGDWLg6pKuL+dbbVCbPVfo=";
        # Its annotations come from Loki, which doesn't exist here
        replace = [
          (swap ''"enable": true'' ''"enable": false'')
        ];
      };
      alloy-remote-write = {
        url =
          github "grafana/alloy" "v1.23.0"
            "operations/alloy-mixin/rendered/dashboards/alloy-prometheus-remote-write.json";
        hash = "sha256-oDKZ4mQIj6e2xfVE2rg4E7JW9CUjjYGJArzdjVTVQjM=";
        # Its annotations come from Loki, which doesn't exist here
        replace = [
          (swap ''"enable": true'' ''"enable": false'')
        ];
      };
      grafana = {
        url = grafanaCom 20138 1;
        hash = "sha256-DuOBEeYvl/+qKY6bFKq7oCU8Qoi/ZZ41P7FBhF1y3Ew=";
        # Some panels name the author's own data source
        replace = [
          (swap "d7faa8b1-ef35-4bec-931c-288e9b08edb9" "prometheus")
        ];
      };
      prometheus = {
        url = mixin "prometheus/dashboards/prometheus.json";
        hash = "sha256-nNAyrQTvYCvplZ0hFlloR/i7DEyAWvA+zeEBL9dcOJw=";
        # "All" must also match a Prometheus without a cluster label
        replace = [
          (swap ''"allValue": ".+"'' ''"allValue": ".*"'')
        ];
      };
    };
  };

  install =
    name:
    {
      url,
      hash,
      replace ? [ ],
    }:
    let
      source = fetchurl {
        name = "${name}.json";
        inherit url hash;
      };
      replacements =
        # Only Grafana's import page fills this in, provisioning doesn't
        [
          "--replace-quiet"
          "\${DS_PROMETHEUS}"
          "prometheus"
        ]
        ++ lib.concatLists replace;
    in
    ''
      install -m 644 ${source} $out/${name}.json
      substituteInPlace $out/${name}.json ${lib.escapeShellArgs replacements}
    '';
in
# One directory per Grafana folder
lib.mapAttrs (
  folder: dashboards:
  runCommand "grafana-dashboards-${folder}" { } ''
    mkdir $out
    ${lib.concatStrings (lib.mapAttrsToList install dashboards)}
  ''
) folders
