# Klodd Token Auth Deployment

This directory deploys the compatibility adapter used by Klodd's existing
rCTF authentication flow.

## Configure

1. Set `hostname` in `kustomization.yaml` to the adapter's public hostname.
2. Copy `secret.sops.example.yaml` to `secret.sops.yaml`.
3. Replace the callback URL, HMAC key, team ID, and token HMAC values.
4. Encrypt the copied file with SOPS and add it to `resources` in
   `kustomization.yaml`.
5. Update the `image` in `deployment.yaml` to the published image digest.
6. Update Klodd's encrypted `rctfUrl` to `https://<adapter-hostname>`.

The team token itself is never stored in Kubernetes or Git. Generate and
distribute it separately, retaining only its HMAC in `secret.sops.yaml`.

The workflow publishes to `git.lorecorrias.dev/lore-corrias/klodd-token-auth`.
Keep that package public, or add an image pull Secret to the deployment before
reconciling it.

The adapter validates only the exact URL in `allowed_callback_url`; it must
match Klodd's public `/auth` URL exactly.
