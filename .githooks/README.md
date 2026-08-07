# Repository Git Hooks

Enable the hooks once in each clone:

```sh
git config core.hooksPath .githooks
```

The pre-commit hook reads every tracked `.sops.yaml` creation rule and verifies
that each matching file contains SOPS encryption metadata. No decryption key is
required.
