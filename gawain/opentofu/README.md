# Gawain Grafana Configuration

This OpenTofu root manages Grafana API objects on Gawain: the Prometheus data
source, dashboard folders, and dashboards. Ansible retains ownership of Docker,
the Grafana/Prometheus/Tailscale containers, Grafana server settings, and
Prometheus configuration.

## Authentication

The Grafana provider derives its URL from the pinned shared topology and reads
its service-account token from `GRAFANA_AUTH`. Create an Admin service account
and token once in Grafana, then keep the token in an encrypted, Gawain-specific
SOPS secret at `../ansible/secrets/secrets.yaml` as
`grafana.service_account_token`. Do not pass the token as an OpenTofu variable
or place it in a provider block: those paths can persist it in state.

Set it only for the command that runs OpenTofu:

```shell
export GRAFANA_AUTH="$(sops --decrypt ../ansible/secrets/secrets.yaml | yq -r '.grafana.service_account_token')"
```

The service account needs access to Grafana's HTTP API and the OpenTofu runner
must be connected to the tailnet. The provider URL is
`https://grafana.lorecorrias.dev`, as derived from the shared topology.

## Migrating Existing Objects

The current Grafana datasource and dashboards were created through file
provisioning. Run this sequence exactly once to transfer ownership without
changing their UIDs:

1. Back up Grafana's persistent volume.
2. Run `ansible-navigator run migrate_grafana_provisioning.yml --ee false`
   from `gawain/ansible`. This makes the Prometheus datasource writable and
   detaches both dashboards without deleting them.
3. Run `ansible-navigator run setup_oracle.yml --ee false --tags stack` from
   `gawain/ansible`. This removes the obsolete file-provisioning mounts.
4. Export `GRAFANA_AUTH`, then run `tofu init`, `tofu plan`, and `tofu apply`.
   The import blocks adopt the Prometheus datasource, the existing pfSense
   folder, and both dashboards. The apply creates the Proxmox folder and moves
   the Proxmox dashboard into it.
5. Run `tofu plan` again. It must be empty before treating the migration as
   complete.

The pfsense and Proxmox dashboard UIDs are preserved. Do not remove the import
blocks: after import they are no-ops and protect a new state from attempting to
recreate the existing Grafana objects. The existing pfSense folder is discovered
by title to retain its Grafana-generated UID.

## Checks

```shell
tofu fmt -check -recursive
tofu init
tofu validate
```
