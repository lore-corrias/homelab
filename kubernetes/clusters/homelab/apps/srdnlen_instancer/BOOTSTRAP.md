# Cluster Bootstrap Runbook

This document records the steps that must be performed manually when creating a
new cluster. Routine application changes should be made in Git and reconciled by
Flux instead.

The repository has two target environments:

- `test`: Forgejo, Proxmox, and Talos.
- `prod`: GitHub, Hetzner Cloud, and Ubuntu with k3s.

The commands below focus on the current single-node Hetzner/k3s deployment.

## 0. Preflight repository checks

Run these checks from the repository root before installing anything:

```bash
kustomize build deployment/overlays/prod >/tmp/prod-rendered.yaml
SOPS_AGE_KEY_FILE=deployment/age.agekey \
  sops -d deployment/overlays/prod/klodd/secrets/config.yaml >/dev/null
```

Do not commit `deployment/age.agekey` or any other private key. The encrypted
Secret files may be committed.

The production Git source is public in the current configuration. If that is
still true, remove `secretRef` from the production `GitRepository`. If it is
private, keep `secretRef: github-deploy-key` and create that Secret during
bootstrap.

## 1. Create the Hetzner VM

Create an Ubuntu VM with a public IP and attach a Hetzner firewall.

Allow inbound traffic for:

```text
TCP 22   SSH
TCP 80   HTTP
TCP 443  HTTPS
TCP 1337 Only if a separate TCP entrypoint is used
```

Restrict Kubernetes API access to an administrator IP if remote `kubectl`
access is required. Do not expose port `6443` to the whole Internet.

Create DNS records pointing the environment's domains at the VM public IP:

```text
instancer.<prod-domain> -> VM_PUBLIC_IP
*.chall.<prod-domain>   -> VM_PUBLIC_IP
```

Use DNS-only records in Cloudflare when arbitrary TCP traffic must reach
Traefik directly.

## 2. Install k3s

Connect to the VM and install k3s without its bundled Traefik:

```bash
curl -sfL https://get.k3s.io | sh -s - \
  --disable=traefik
```

Check the node:

```bash
sudo k3s kubectl get nodes
```

k3s includes a lightweight `ServiceLB` implementation. This allows the
Traefik Service with `type: LoadBalancer` to use the VM's public IP without a
separate Hetzner Load Balancer. This is suitable for one node, but it is not
highly available.

## 3. Install Flux and configure Git access

Install the Flux CLI on the administration machine and check prerequisites:

```bash
flux check --pre
```

Install the Flux controllers into the new cluster:

```bash
flux install
flux check
```

The repository uses the `platform` GitRepository defined in
`deployment/cluster/prod/flux-kustomization.yaml`; it does not depend on the
default `flux-system` GitRepository created by `flux bootstrap`.

### Test Forgejo key

Generate a dedicated read-only deploy key locally:

```bash
ssh-keygen -t ed25519 \
  -f ~/.ssh/flux-forgejo \
  -C flux-test
```

Add `~/.ssh/flux-forgejo.pub` to the Forgejo repository's read-only Deploy
Keys. Create the corresponding Secret in the test cluster:

```bash
flux create secret git forgejo-deploy-key \
  --namespace=flux-system \
  --url=ssh://git@git.lorecorrias.dev:22222/lore-corrias/test-ctf.git \
  --private-key-file="$HOME/.ssh/flux-forgejo"
```

### Production GitHub key

If the production repository is public, omit `secretRef` from its
`GitRepository` and use HTTPS.

If it is private, generate a separate key:

```bash
ssh-keygen -t ed25519 \
  -f ~/.ssh/flux-github \
  -C flux-prod
```

Add the public key to the GitHub repository's read-only Deploy Keys and create
the Secret in the production cluster:

```bash
flux create secret git github-deploy-key \
  --namespace=flux-system \
  --url=ssh://git@github.com/srdnlen/srdnlenctf-2026.git \
  --private-key-file="$HOME/.ssh/flux-github"
```

Git deploy keys are installed out-of-band. Do not commit their private keys.

## 4. Configure the SOPS age key

Generate an age key locally for each cluster. Prefer separate keys for test
and production:

```bash
age-keygen -o test.agekey
age-keygen -o prod.agekey
```

Put the matching public recipient in `.sops.yaml`, encrypt the application
Secrets, and keep the private key files out of Git.

Install the private key for the cluster into Flux:

```bash
flux create secret sops-age flux-system \
  --age-key-file=prod.agekey
```

Run the equivalent command with `test.agekey` in the test cluster.

Verify the Secret:

```bash
kubectl -n flux-system get secret sops-age
```

The `sops-age` Secret is also installed out-of-band because Flux needs it
before it can decrypt application files from Git.

## 5. Register the environment with Flux

Apply the environment's Flux resources once if they are not already included
by an existing Flux bootstrap Kustomization:

```bash
kubectl apply -f deployment/cluster/prod/flux-kustomization.yaml
```

Use the test file for the test cluster:

```bash
kubectl apply -f deployment/cluster/test/flux-kustomization.yaml
```

These resources create a Git source and point Flux at the matching overlay:

```text
test -> ./deployment/overlays/test
prod -> ./deployment/overlays/prod
```

Both Flux Kustomizations must include SOPS decryption:

```yaml
decryption:
  provider: sops
  secretRef:
    name: sops-age
```

## 6. Configure OCI registry access

The Flux `OCIRepository` resources use Secrets in the `flux-system` namespace.
Create them only when the corresponding artifact registry is private.

For the production GHCR artifact:

```bash
flux create secret oci ghcr-registry-credentials \
  --namespace=flux-system \
  --url=ghcr.io \
  --username="$GHCR_USERNAME" \
  --password="$GHCR_TOKEN"
```

For the test Forgejo artifact:

```bash
flux create secret oci forgejo-registry-credentials \
  --namespace=flux-system \
  --url=git.lorecorrias.dev \
  --username="$FORGEJO_USERNAME" \
  --password="$FORGEJO_PACKAGE_TOKEN"
```

The token values must be provided through the shell environment or another
secure mechanism. Do not put them in command history or Git.

These Secrets allow Flux to download the Challenge manifest artifact. If the
challenge container images are private, the Challenge Pods also need image
pull credentials. The current Compose-to-Klodd contract does not yet provide a
portable way to add `imagePullSecrets` to generated Challenge PodSpecs, so
either keep those images public or extend the converter before using private
challenge images.

## 7. Verify reconciliation

```bash
flux get sources git -A
flux get kustomizations -A
flux get helmreleases -A
kubectl get nodes
```

After Traefik is installed:

```bash
kubectl -n traefik get pods,service,pvc
kubectl -n traefik get tlsstore default
```

After Klodd is installed:

```bash
kubectl -n klodd get pods,service,ingress,secret
```

Check the Traefik Service has an external address:

```bash
kubectl -n traefik get service traefik
```

With one Ubuntu VM and k3s ServiceLB, the external address should normally be
the VM's public IP. If it remains pending, inspect the Service events:

```bash
kubectl -n traefik describe service traefik
```

Check certificate issuance and routing:

```bash
kubectl -n traefik logs deploy/traefik
curl -I https://instancer.srdnlen.it
```

The DNS records must already point to the VM public IP, and the Cloudflare
credentials must permit DNS record changes for the configured zone.

## 8. Empty-cluster prerequisites

The Traefik HelmRelease currently enables a Prometheus `ServiceMonitor`. A
new cluster does not have the Prometheus Operator CRDs by default. Before
reconciliation, either install a Prometheus Operator stack or set
`serviceMonitor.enabled` to `false` in the Traefik values.

k3s normally provides a default `local-path` StorageClass. Confirm it exists
so Traefik's ACME PVC can bind:

```bash
kubectl get storageclass
kubectl -n traefik get pvc
```

Confirm the Klodd CRD and ClusterRole are installed:

```bash
kubectl get crd challenges.klodd.tjcsec.club
kubectl get clusterrole klodd
```

## 9. Ongoing operations

Application changes are made in Git. Flux applies them automatically after the
configured interval. Manually request reconciliation when needed:

```bash
flux reconcile source git platform -n flux-system
flux reconcile kustomization platform -n flux-system --with-source
```

Useful status commands:

```bash
flux get sources git -A
flux get sources oci -A
flux get kustomizations -A
flux get helmreleases -A
kubectl get events -A --sort-by=.lastTimestamp
```

Back up the k3s server data and the SOPS age private key securely. Losing the
age private key prevents future decryption of the committed application
Secrets.

## Secrets checklist

- Never commit age private keys.
- Never commit Git deploy private keys.
- Never commit Cloudflare API keys.
- Keep test and production application Secrets in their respective overlays.
- Prefer different age recipients for test and production.
- Keep Git credentials and the `sops-age` Secret out-of-band in each cluster.
