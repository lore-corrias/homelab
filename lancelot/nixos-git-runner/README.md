# NixOS Forgejo Runner Container

> [!NOTE]
> You can find more specifications on [my blog](https://lorecorrias.dev)

The specifications for the NixOS LXC container running the [Forgejo actions runner](https://forgejo.org/docs/v15.0/admin/actions/).

## NixOS

The NixOS configuration defines a [Forgejo runner](https://wiki.nixos.org/wiki/Forgejo#Actions_Runner) and connects it using the (legacy) registration token, which is saved as a secret in SOPS. Since it is required, the runner also runs Docker.

The system is run as an LXC container for comfortability.
