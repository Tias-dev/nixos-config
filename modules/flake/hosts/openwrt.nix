{
  inputs,
  config,
  lib,
  ...
}: let
  inherit (config.flake) hosts;

  openwrtHosts = lib.filterAttrs (_: host: host.openwrt != null) hosts;

  imagePkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;

  buildHost = name: host: let
    evaluated = lib.evalModules {
      specialArgs = {
        inherit name;
        pkgs = imagePkgs;
      };
      modules = [
        (import ../../../lib/openwrt/options.nix {inherit lib;})
        (import ../../../lib/openwrt/modules)
        host.config.openwrt
        {
          hostname = lib.mkDefault host.hostname;
        }
      ];
    };
  in
    import ../../../lib/openwrt/build.nix {
      inherit lib;
      pkgs = imagePkgs;
      imagebuilder = inputs.openwrt-imagebuilder;
      inherit host;
      config = evaluated.config;
    };

  builds = lib.mapAttrs buildHost openwrtHosts;

  deployScript = name: host: build: let
    deploy = host.openwrt.deploy;
    defaultTarget =
      if deploy != null
      then deploy.targetHost
      else "";
    user =
      if deploy != null
      then deploy.sshUser
      else "root";
    port =
      if deploy != null
      then deploy.sshPort
      else 22;
  in
    imagePkgs.writeShellApplication {
      name = "openwrt-deploy-${name}";
      runtimeInputs = with imagePkgs; [
        openssh
        gnutar
        gzip
        coreutils
        findutils
      ];
      text = ''
        set -euo pipefail

        target=""
        mode="push"
        for arg in "$@"; do
          case "$arg" in
            -h | --help)
              echo "usage: $0 [router-address] [--image]"
              echo "  push  (default): copy the image file tree to a running nix-openwrt router"
              echo "  --image         : sysupgrade the router with the built firmware image"
              exit 0
              ;;
            --image) mode="image" ;;
            -*)
              echo "unknown option: $arg" >&2
              exit 2
              ;;
            *)
              if [ -n "$target" ]; then
                echo "unexpected argument: $arg" >&2
                exit 2
              fi
              target="$arg"
              ;;
          esac
        done
        target="''${target:-${defaultTarget}}"

        if [ -z "$target" ]; then
          echo "usage: $0 [router-address] [--image]" >&2
          echo "  push  (default): copy the image file tree to a running nix-openwrt router" >&2
          echo "  --image         : sysupgrade the router with the built firmware image" >&2
          exit 2
        fi

        ssh_opts=(-o StrictHostKeyChecking=accept-new -p ${toString port})
        scp_opts=(-O -o StrictHostKeyChecking=accept-new -P ${toString port})
        remote="${user}@$target"

        case "$mode" in
          push)
            tar -C ${build.imageFiles} -czf - . \
              | ssh "''${ssh_opts[@]}" "$remote" \
                  'tar -xzf - -C / && /etc/uci-defaults/99-nix-openwrt && uci commit && /etc/init.d/firewall reload && reboot'
            ;;
          image)
            image="$(find ${build.image} -maxdepth 1 -type f -name '*sysupgrade*' | head -n1)"
            if [ -z "$image" ]; then
              echo "no sysupgrade image found in ${build.image}" >&2
              exit 2
            fi
            scp "''${scp_opts[@]}" "$image" "$remote:/tmp/"
            ssh "''${ssh_opts[@]}" "$remote" "sysupgrade -n /tmp/$image"
            ;;
          *)
            echo "unknown mode: $mode" >&2
            exit 2
            ;;
        esac
      '';
    };
in {
  flake.openwrt = {
    images = lib.mapAttrs (_: build: build.image) builds;
    imageFiles = lib.mapAttrs (_: build: build.imageFiles) builds;
    configurations = builds;
  };

  perSystem = {system, ...}: {
    packages =
      lib.optionalAttrs (system == "x86_64-linux")
      (lib.mapAttrs' (name: build: lib.nameValuePair "${name}-openwrt-image" build.image) builds);

    apps =
      lib.optionalAttrs (system == "x86_64-linux")
      (lib.mapAttrs' (name: build:
        lib.nameValuePair "openwrt-deploy-${name}" {
          type = "app";
          program = deployScript name openwrtHosts.${name} build;
        })
      builds);
  };
}
