{
  configurations-lib,
  inputs,
  ...
}: {
  config = configurations-lib.personalNixosModule {
    hostname = "laptop-tias";
    module = {
      pkgs,
      ...
    }: {
      # TODO: move webdav mount to distinct module
      sops.secrets.webdav-auth-creds = {
        sopsFile = ../../../secrets/webdav/connection-creds;
        key = "data";
        mode = "0600";
        path = "/etc/davfs2/secrets";
      };

      environment.systemPackages = with pkgs; [
        cifs-utils
        davfs2
      ];
      systemd.mounts = [
        {
          description = "Webdav mount";
          after = ["network-online.target"];
          wants = ["network-online.target"];
          what = "https://raspberry-pin.tail5dba31.ts.net/dav/spaces/12cd6d07-d0c7-47f6-a022-24d1b8e1482a$$0991d091-dbb1-425f-83e2-24f303649867/Tias";
          where = "/mnt/webdav";
          options = "x-systemd.automount,uid=1000,gid=100";
          type = "davfs";
        }
      ];
      systemd.automounts = [
        {
          description = "Webdav automount";
          where = "/mnt/webdav";
          wantedBy = ["multi-user.target"];
          automountConfig = {
            TimeoutIdleSec = "2m";
          };
        }
      ];

      services.davfs2 = {
        enable = true;
        settings = {
          globalSection = {
            ask_auth = 0;
            use_locks = false;
          };
        };
      };
    };
  };
}
