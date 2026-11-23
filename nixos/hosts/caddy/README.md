# NixOS Caddy VM

> [!NOTE]
> You can find more specifications on [my blog](https://lorecorrias.dev)

The specifications for the NixOS virtual machine running the Caddy reverse proxy used for all of my homelab's services.

## NixOS

The shared `homelab-topology/*.toml` inventory supplies Caddy's domains,
backend addresses, and service ports. `caddy.nix` exposes those values as
`TOPOLOGY_*` environment variables for the Caddyfile. SOPS contains only the
Cloudflare token and other credentials.

The TLS certificates are managed using Cloudflare. Caddy manages traffic on port 80/443, but it also handles ingress SSH communications on `22222`, redirecting them to the Forgejo VM, so that git operations can run using SSH.

## Dependency Updates

Dependency updates are managed centrally by the repository-root
`renovate.json5`, run by the Renovate CronJob in `kubernetes/clusters/homelab/apps/automation/renovatebot/`. Updates for this flake
remain isolated in their own pull request.
