# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## This is a learning project

The user is building this homelab to learn. **Do not write or apply implementation-ready code unless the user explicitly asks for it.** Explain concepts, point to the relevant files and options, and suggest approaches so the user can make the changes themselves. Reviewing, reading and running non-destructive checks is fine.

## Architecture: one topology directory feeds everything

`homelab-topology/` is the single source of truth for non-secret facts. It holds one TOML file per top-level section: `site.toml` (`site`, `ssh`), `networks.toml` (networks/VLANs), `hosts.toml` (hosts and their interfaces), `services.toml` (`services` with subdomain, host, port and `visibility`, plus `stream_routes`), `monitoring.toml`, `proxmox.toml` (bridges), `kubernetes.toml` (VM sizing, Traefik) and `firewall.toml` (pfSense aliases, groups, rules, port forwards). `homelab-topology/README.md` documents the schema. Every consumer reads all the `*.toml` files and merges them shallowly, so a top-level section must live in exactly one file. Only the NixOS flake aborts on a duplicate section (Tofu and Ansible silently keep one), so the Nix build in CI is what catches it. A new file must be tracked by git (`git add --intent-to-add` is enough) before Nix sees it.

- **OpenTofu** (`tofu/lancelot/`): `data.tf` loads each file through the `tobotimus/toml` provider (the directory can be overridden with `var.topology_dir`), and `locals.tf` merges them into `local.topology` and exposes `local.hosts`, `local.networks` and so on to the VM and LXC resources.
- **NixOS** (`nixos/flake.nix`): the directory is a non-flake input (`path:../homelab-topology`). Each file is parsed with `builtins.fromTOML` and merged, and the result is passed to modules as `homelabTopology`, and also to each host's `default.nix` as `topology`. `nixos/topology-helpers/` is a small local flake exposing `topologyHelpers.getHostPrimaryAddress` and `getSystemdHostInterfaces` (it turns topology interfaces into `systemd.network.networks`).
- **Ansible** (`ansible/*/inventory/group_vars/all/homelab_topology.yml`): it globs the `*.toml` files, parses each with `community.general.from_toml` and `combine`s them into `homelab_topology`.

So when you add a host or service, start with the matching file in `homelab-topology/`. Consumers then pick it up automatically. Examples: the Caddy config in `nixos/hosts/caddy/caddy.nix` builds its reverse-proxy entries from `services.*`, Headscale builds DNS entries for private services, and the node-exporter ports come from `monitoring.targets.*`.

### Physical/logical hosts

- **Lancelot**: the Proxmox node. Tofu creates the pfSense router (`router`, whose VLANs, aliases, filter rules and WAN port forwards are then managed by `ansible/router/` from `firewall.toml`, the router's interfaces in `hosts.toml` and a pass rule from Caddy per proxied service; WAN/LAN, outbound NAT, packages and rule order stay manual), the NixOS VMs/LXCs (caddy, docker-vm, forgejo-runner, headscale, llm_vm), a cloud-init bastion on vlan99, and the Talos Kubernetes VMs (`talos-vms.tf`).
- **Zero**: a Raspberry Pi 5 running Raspbian, managed by `ansible/zero/` (ZFS, Sanoid, exporters, doco-cd). doco-cd deploys the Compose stacks in `docker/zero/`. Immich and Opencloud come from an OCI artifact that `docker-ci.yml` publishes. Forgejo comes from a local git source instead, Forgejo's own bare copy of this repository mounted read-only into doco-cd, so it is listed in `docker/zero/.doco-cd.zero.yml` (the poll entry's `target`; both files are found through `DEPLOY_CONFIG_BASE_DIR=docker/zero`, and the OCI artifact keeps the `docker/zero/` path) instead of `docker/zero/.doco-cd.yml`, and still redeploys when the registry is down; if Forgejo itself breaks, stop doco-cd, start the stack by hand, push the fix, then start doco-cd again. doco-cd's own stack (`docker/zero/dococd/`) comes from the same local source and updates itself (`SELF_UPDATE_ENABLED`): `setup-dococd` writes its host files under `~/doco-cd` (mounted at the same path inside the container) and only starts the container when none runs with self-updates yet. Ansible only prepares their datasets and data directories (`setup-zfs-storage`) and renders the topology values they interpolate (`setup-dococd`).
- **Gawain**: an Oracle aarch64 machine running NixOS (`nixos/hosts/gawain/`) with Prometheus, Alertmanager, Grafana and InfluxDB. A Blackbox exporter probes the services in `services.toml` over HTTPS and pings the hosts in `monitoring.ping`. Caddy proxies Grafana and Prometheus over the tailnet; Alloy in the cluster remote-writes through it, and Proxmox pushes to InfluxDB directly (the `pfsense` database is still created but empty: pfSense is scraped with the node exporter instead). Prometheus rules can't query InfluxDB, so `json-exporter.nix` turns the Proxmox data into Prometheus metrics with the JSON exporter, and the results of the Forgejo workflows too, for the README badges. In Alertmanager, critical alerts are sent at once and the rest grouped daily, a down host hides the alerts it causes (matched by the `host` label), and alerts labelled `cluster="homelab"` are muted during tuppr's window: keep that window equal in `prometheus.nix` and `kubernetes/infrastructure/tuppr/upgrades/`. The `Watchdog` alert always fires and pings healthchecks.io, which notifies when the pings stop. Rules are files in `rules/`. Our own dashboards are JSON files in `dashboards/<folder UID>/` (`dashboards/root/` for the ones without a folder, including the home page `home.json`); ready-made ones are downloaded at build time by `grafana-dashboards.nix`, pinned by revision and hash with small text replacements, and Renovate doesn't update them. Provisioned dashboards can't be saved from Grafana, so change the files instead. kromgo (`kromgo.nix`, a Podman container) serves the README badges publicly through the home Caddy: only the queries listed there are exposed. The secrets are in `secrets/monitoring.yaml`, and `influxdb-setup.service` creates the InfluxDB databases and users.
- **docker-vm**: a NixOS VM on Lancelot, offline by choice and likely to be removed in the future. Its services (Komodo, `cwa`, Shelfmark) being unreachable is expected, not a fault to fix, and Prometheus does not scrape it. Don't build anything new on it.
- **guren**: planned only (`enabled = false`).

### NixOS / Colmena

- `flake.nix` builds the hive from hosts that have `colmena_managed = true` in the topology. Each one is loaded with `import ./hosts/<topology-host-key>`. The directory name has to match the TOML key, so `llm_vm` must not be renamed to `llm-vm`.
- A host's `default.nix` returns a Colmena node: `deployment.*` plus `imports` (configuration, sops-nix, disko, `mkNodeExporter <port>`). All nodes import `modules/colmena-deploy-access.nix` (the root key from `nixos/keys/colmena_key.pub`) and `nixos-vex`.
- Never edit `nixos/*/hardware-configuration.nix`. Those files are generated by `nixos-generate-config`.
- Secrets live in each host's `secrets/` folder and are encrypted with SOPS (age). Each host has its own `.sops.yaml`.

### Kubernetes (Talos + Flux)

- `kubernetes/talos/`: run `gen-config.sh <cp-ip> <cluster-name>` to generate the machine configs (output goes to `clusterconfig/`, which is gitignored). Run `apply-config.sh [--initial] cp1=<ip> worker1=<ip> ...` to apply them. Patches in `patches/common/` are applied first and per-node patches after them. `*.sops.yaml` patches are decrypted on the fly through nested `sops exec-file` calls. Control-plane-only settings go in `patches/cp1/`: Talos rejects `kubernetesTalosAPIAccess` (tuppr's Talos API access) on workers.
- `kubernetes/clusters/homelab/` is the Flux root. It pulls in `kubernetes/infrastructure/` (metallb, coredns, longhorn) and its own `apps/`. Flux does **not** pull from git: CI pushes `./kubernetes` as an OCI artifact to the Forgejo registry and tags it `latest`, then calls the Flux webhook receiver over the tailnet. Changes therefore only reach the cluster after they merge to `main`.
- Talos and Kubernetes upgrades are run by tuppr. The controller lives in `kubernetes/infrastructure/tuppr/controller/` and the `TalosUpgrade`/`KubernetesUpgrade` resources (cluster-scoped, so no namespace) in `tuppr/upgrades/`. Two extra Flux Kustomizations in `flux-system/tuppr.yaml` apply them: `tuppr` (`wait: true`) and `tuppr-upgrades` (`dependsOn: tuppr`), so a missing CRD or an upgrade rejected by tuppr's webhook only fails `tuppr-upgrades`, not `homelab`. Changing a `version:` there upgrades the cluster in the next maintenance window (Sunday 04:00 Europe/Rome), one node at a time, gated by a Longhorn volume health check. Keep those versions equal to what the nodes run unless an upgrade is intended.
- Services that run in the cluster use `caddy_target = "kubernetes"` in the topology. Caddy forwards them to Traefik (`kubernetes.traefik.vpn_ip`).

## Commands

Use the devcontainer (`.devcontainer/`). It needs Podman, `/dev/kvm` and libvirt access, and rootless Podman users must be in the `kvm` group.

For administering the homelab, `nix develop ./nixos#admin` (defined next to the CI shell in `nixos/devshells.nix`) provides every CLI the repository uses, from the pinned stable nixpkgs. Keep talosctl, kubectl and flux within a minor of the cluster's versions (`tuppr/upgrades/`), and take them from `nixpkgs-unstable` if stable falls behind. It sets `TALOSCONFIG` to `kubernetes/talos/clusterconfig/talosconfig` when that file exists. The plain `nix develop ./nixos` stays the lean CI shell.

```sh
# OpenTofu: plan/apply are LIVE Proxmox operations
tofu -chdir=tofu/lancelot fmt -check -recursive
tofu -chdir=tofu/lancelot init
tofu -chdir=tofu/lancelot validate

# NixOS: build a single node (the CI equivalent of a "single test")
nix build ./nixos#colmenaHive.nodes.<node>.config.system.build.toplevel
nix eval --json ./nixos#colmenaHive.nodes --apply builtins.attrNames   # list managed nodes
nix run ./nixos#colmena-cli -- apply --config ./nixos/flake.nix --on <node>   # live deploy
nix develop ./nixos   # shell with colmena, sbomnix, uv and jq, as used by CI
nix develop ./nixos#admin   # admin shell: the CI shell plus tofu, sops, age, ssh-to-age, yq, ansible(-navigator/-lint),
                            # talosctl, kubectl, flux, helm, kompose, pluto, kubeconform, nixos-anywhere, attic

# CI scripts, runnable locally from the repository root
BASE_SHA=$(git rev-parse main) ci/detect-nodes.sh                              # which nodes changed
NODE_FILTER=caddy nix develop ./nixos --command ci/build-nodes.sh             # colmena build
NODES_JSON='["caddy"]' nix develop ./nixos --command ci/generate-sboms-vex.sh   # SBOM + VEX into ./sbom-out

# Refresh the Caddy plugin source hash after changing Caddy plugins
scripts/update-caddy-hash.sh

# Secrets check (also the pre-commit hook; enable it once per clone)
git config core.hooksPath .githooks
scripts/check-sops-encryption.sh
```

Ansible projects are run from inside `ansible/zero/` or `ansible/router/`, because `ansible.cfg` and the inventory paths are relative. The entry playbooks are `configure_pi.yml` (zero) and `configure_router.yml` (router; it connects over SSH through Tailscale and needs `-K` when sudo asks for a password). Collections are listed in `requirements.yml`, and SOPS-encrypted vars are loaded with the `community.sops.sops` vars plugin.

## CI (Forgejo Actions, `.forgejo/workflows/`, run on forgejo-runner)

- `nix-ci.yml` is the single NixOS workflow: one job, with `if:` conditions on the event. `ci/detect-nodes.sh` compares the nodes' derivations with the base commit (the PR base, or the previous tip of `main`; the full fleet when there is none) and outputs three lists: `deploy_filter` (system changed), `build_filter` (system changed and not `buildOnTarget`) and `sbom_nodes` (system or VEX feed changed, not `buildOnTarget`, or every such node when `ci/generate-sboms-vex.sh` or `ci/openvex_to_cyclonedx.py` changed).
  - On PRs it runs `colmena build` (`ci/build-nodes.sh`), then generates the SBOMs and uploads them as an artifact.
  - On pushes to `main` and manual runs it runs `colmena apply` over Headscale (`ci/deploy-nodes.sh`), then generates the SBOMs, uploads them and publishes them to Dependency-Track. CI never fails on vulnerabilities, on PRs or on `main`: new findings for running systems are meant to come from Dependency-Track notification rules scoped to the `running` tag (not set up yet). Publishing only fails when the upload itself fails.
- `flux-ci.yml` renders the manifests with flate and validates them with pluto and kubeconform. kubeconform checks custom resources first against JSON schemas generated from the CRDs in the render (`SCHEMA_DIR`), so they match the deployed chart versions, then falls back to the datreeio catalog. Its Kubernetes version matrix is kept equal to the `KubernetesUpgrade` by Renovate. On `main` it publishes the OCI artifact and triggers reconciliation.
- Every step after detection runs a `ci/` script inside the `nixos/devshells.nix` devshell (`nix develop ./nixos`), which provides colmena (the same package as `colmena-cli`) and the SBOM tooling (sbomnix from `nixpkgs-unstable`, uv, Python, jq). `generate-sboms-vex.sh` writes `<node>/sbom.cdx.json`, `sbom.spdx.json`, `sbom.csv` and `vex.cdx.json` to `SBOM_DIR` (default `./sbom-out`), using `openvex_to_cyclonedx.py` to turn the nixos-vex feed into CycloneDX VEX. `publish-dtrack.sh` calls `dtrack.py`, which uploads them under the `nixos-fleet` parent project (it must already exist), tags the version `running` and retires the node's other versions. Every script takes its inputs from environment variables, so it runs the same locally and in CI.
- Renovate (`renovate.json5`) opens the dependency update PRs. It runs as a CronJob in the cluster (`kubernetes/clusters/homelab/apps/automation/renovatebot/`), not as a workflow. A value Renovate cannot otherwise see is tracked by putting `# renovate: datasource=<datasource> depName=<name>` on the line directly above it, in YAML under `kubernetes/` or `.forgejo/workflows/` (add `versioning=<scheme>` if it isn't docker-style). Talos (`ghcr.io/siderolabs/talos`) and Kubernetes (`ghcr.io/siderolabs/kubelet`) use this, and `gen-config.sh`'s installer tag is matched by its own regex manager. Each gets one PR across all its pins: patches automerge, minors wait for Dependency Dashboard approval.

## Secrets and safety

- `tofu/lancelot/.env` is SOPS-encrypted. It must provide `PM_API_URL`, `PM_API_TOKEN_ID`, `PM_API_TOKEN_SECRET`, `PM_ADDRESS` and `BASTION_ROOT_PASSWORD_HASH` (use `.env.example` as a starting point). The Proxmox provider also uses the SSH agent as user `terraform`, so planning needs both the decrypted credentials and agent access.
- Never commit `.env`, `*.tfvars`, `.terraform/` or state files.
- Keep the `import` blocks in `tofu/lancelot/network.tf` and `tofu/lancelot/pfsense-vm.tf`. They adopt the existing bridges, the pfSense ISO and the pfSense VM; removing them would cause Tofu to try to create replacements.
- Any file matched by a `.sops.yaml` `creation_rules` path must stay encrypted, and the pre-commit hook and CI enforce this.
