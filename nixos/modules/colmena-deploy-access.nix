{
  users.users.root.openssh.authorizedKeys.keys = [
    (builtins.readFile ../keys/colmena_key.pub)
  ];
}
