# Log in to the Proxmox web UI through Kanidm (client "proxmox" in
# nixos/hosts/headscale/kanidm.nix). root@pam keeps working as a fallback.

locals {
  kanidm_url = "https://${local.topology.services.kanidm.subdomain}.${local.topology.site.base_domain}"
  # Kanidm users that get full access to Proxmox. With username_claim = "username"
  # Proxmox names them <preferred_username>@<realm>.
  proxmox_oidc_admins = ["lore"]
}

# Same value as kanidm/proxmox_client_secret on the headscale host
ephemeral "sops_file" "kanidm_oidc" {
  source_file = "secrets/kanidm-oidc.yaml"
}

resource "proxmox_realm_openid" "kanidm" {
  realm      = "kanidm"
  issuer_url = "${local.kanidm_url}/oauth2/openid/proxmox"
  client_id  = "proxmox"
  # Write-only: the secret never lands in the state. Bump the version to push a new one.
  client_key_wo         = ephemeral.sops_file.kanidm_oidc.data["proxmox_client_secret"]
  client_key_wo_version = 1

  # preferred_username, which is the short name in Kanidm. Fixed after creation.
  username_claim = "username"
  scopes         = "openid profile email"
  # Users are declared below instead, so only the listed ones can log in
  autocreate = false

  comment = "Kanidm SSO, managed by OpenTofu"
}

resource "proxmox_virtual_environment_user" "kanidm_admin" {
  for_each = toset(local.proxmox_oidc_admins)

  user_id = "${each.value}@${proxmox_realm_openid.kanidm.realm}"
  comment = "Kanidm user, managed by OpenTofu"
}

resource "proxmox_acl" "kanidm_admin" {
  for_each = proxmox_virtual_environment_user.kanidm_admin

  user_id   = each.value.user_id
  role_id   = "Administrator"
  path      = "/"
  propagate = true
}
