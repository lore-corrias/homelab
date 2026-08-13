# Homelab Topology

`topology.toml` is the canonical, non-secret inventory shared by Lancelot,
Zero, and Guren. It describes stable facts that more than one consumer needs:
domains, networks, hosts, service endpoints, and public routes.

This directory should become its own Git repository. Each independently
deployable project must consume the same pinned revision, rather than a live
copy from another working tree or a branch that changes underneath it.

## Ownership

- Keep secrets in each consumer's SOPS files. This includes credentials,
  private keys, API tokens, and service registration tokens.
- Keep implementation details with their consumer. Disk sizing, image hashes,
  NixOS packages, Ansible role settings, and Caddy-specific route directives
  do not belong here.
- Put facts shared by two or more consumers here. For example, a host address
  is used by Tofu to provision a guest, NixOS to configure it, Ansible to
  configure firewall rules, and Caddy to select an upstream.

## Data Contract

- `networks.<name>` defines a VLAN (when applicable), CIDR, gateway, and DNS.
- `hosts.<name>` is a stable reference. Its `primary_interface` points to one
  of its named interfaces. Planned hosts can set `enabled = false` and omit
  interfaces until their network assignment is known.
- `services.<name>.host` and `stream_routes.<name>.host` must reference a host
  key. A service without `host_interface` uses the host's primary interface.
- A service with `subdomain` has a public FQDN derived from the site base
  domain. Do not store the expanded FQDN separately.
- `monitoring.targets.<name>` records a shared scrape endpoint. Consumer-
  specific scrape behavior, such as paths and query parameters, remains with
  the monitoring configuration.

## Consumer Model

- OpenTofu reads the pinned file through the TOML provider. It derives guest
  addresses, gateways, VLANs, bridges, and reverse-proxy targets from it.
- NixOS reads the same pinned TOML input natively. A host selects its own
  record for static networking and derives peer endpoints and public URLs.
- Ansible parses the same pinned file with a TOML-capable filter or lookup and
  derives inventory variables, firewall peers, and service addresses.

For local development, a sibling checkout is convenient. For each separate
repository, use a pinned Git submodule or vendored revision that places
`topology.toml` at a predictable path. Do not make OpenTofu, NixOS, or Ansible
fetch an unpinned remote branch during planning, evaluation, or execution.

## Change Rules

1. Change an address, VLAN, or domain only in `topology.toml`.
2. Update all consumer revisions to that exact topology commit.
3. Validate Tofu, NixOS, and Ansible before applying an infrastructure change.
4. Keep `enabled = false` for planned hosts until every required network fact
   is known.
