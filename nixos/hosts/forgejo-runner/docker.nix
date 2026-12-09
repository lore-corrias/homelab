{
  ...
}:

{
  virtualisation.docker = {
    # The native runner module integrates with the system Docker socket.
    enable = true;
  };

  # Prevent a container version bump from restarting running containers. Instead,
  # add a maintainance window where the runner will restart automatically, in which no
  # job is running.
  systemd.services.docker.restartIfChanged = false;
}
