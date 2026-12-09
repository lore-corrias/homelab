# Restarts both docker and the forgejo-runner in a specific maintenance window,
# to avoid configuration drift and actions being stopped because either is restarted
# while a job is running
{
  ...
}:

{
  config = {
    systemd = {
      services.ci-maintenance = {
        description = "Restart Docker and forgejo-runner after draining jobs.";
        serviceConfig = {
          Type = "oneshot";
        };
        # Stop the runner, restart docker and then start the runner
        script = ''
          systemctl stop forgejo-runner-default.service
          systemctl restart docker
          systemctl start forgejo-runner-default.service
        '';
        # Make sure that both docker and the runner are running
        postStop = ''
          systemctl start docker
          systemctl start forgejo-runner-default.service
        '';
        # Run every day at 3:30am
        startAt = "03:30";
      };
      # Run it at the next boot if deadline is missed
      timers.ci-maintenance.timerConfig.Persistent = true;
    };
  };
}
