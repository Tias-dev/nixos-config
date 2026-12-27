{
  config.flake.lib = {
    mkNtfyService = {
      port ? 2586,
      enableUnifiedPush ? true,
      ntfy-spec-path ? null,
    }: {
      config,
      pkgs,
      lib,
      ...
    }: {
      assertions = [
        {
          assertion = config.networking.domain != null;
          message = "config.networking.domain must be set(e.g. example.org) to use this multidomain nginx config";
        }
        {
          assertion = config.services.nginx.enable == true;
          message = "Expected nginx to be enabled but it is not";
        }
      ];
      services.ntfy-sh = {
        enable = true;
        settings = {
          base-url = "https://ntfy.${config.networking.domain}";
          listen-http = ":${toString port}";
          behind-proxy = true;
          auth-file = "/var/lib/ntfy-sh/user.db";
          auth-default-access = "deny-all";
          enable-signup = false;

          auth-access = lib.mkIf enableUnifiedPush [
            "*:up*:write-only"
          ];
        };
      };
      nginx-vhosts = ["ntfy.${config.networking.domain}"];
      services.nginx.virtualHosts = {
        "ntfy.${config.networking.domain}" = {
          forceSSL = true;
          enableACME = true;
          locations."/" = {
            proxyPass = "http://localhost:${toString port}";
            proxyWebsockets = true; # Required for ntfy streaming
          };
        };
      };

      # service to create admin, notifier and notify-forwarder users
      systemd.services.ntfy-sh = lib.mkIf (ntfy-spec-path != null) {
        serviceConfig.LoadCredential = ["spec.json:${ntfy-spec-path}"];
        path = [pkgs.jq config.services.ntfy-sh.package];
        postStart =
          /*
          bash
          */
          ''
            SPEC_FILE="$CREDENTIALS_DIRECTORY/spec.json"
            jq -c '.users.[]' "$SPEC_FILE" | while read -r user_spec; do
              username=$(echo "$user_spec" | jq -r '.username')
              password=$(echo "$user_spec" | jq -r '.password')
              role=$(echo "$user_spec" | jq -r '.role')
              NTFY_PASSWORD="$password" ntfy user add --role="$role" "$username" || {
                NTFY_PASSWORD="$password" ntfy user change-pass "$username" || true
                ntfy user change-role "$username" "$role" || true
              }
            done
            jq -c '.access.[]' "$SPEC_FILE" | while read access_spec; do
              username=$(echo "$access_spec" | jq -r '.username')
              pattern=$(echo "$access_spec" | jq -r '.pattern')
              access_type=$(echo "$access_spec" | jq -r '."access-type"')

              ntfy access "$username" "$pattern" "$access_type" || true
            done
          '';
      };
    };
  };
}
