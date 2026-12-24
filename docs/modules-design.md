# Module import & configuration — target design

Status: **design proposal.** Nothing in this document is implemented yet except the
(still incomplete) strict-name check in `lib/configurations.nix`.
Written against the working tree of 2026-12-25.

Related documents: `README.md` (host layout, non-NixOS desktop notes).

---

## 1. Problem

Modules currently reach a configuration in four different ways:

| # | Mechanism | Implemented by | Example |
|---|---|---|---|
| A | name resolved from a registry | `lib/configurations.nix:collectTypedModules` + `modules = [...]` | `modules = [ "desktop" "niri" "zsh" ]` |
| B | factory function from `flake.lib` | `modules/services/*.nix`, `modules/programs/sendmail.nix` | `(mkForgejoModule { domain = "..."; })` |
| C | inline module value in the host file | `modules/remote-servers/*/default.nix` | `imports = [ (mkTailscaleService {}) {...} ]` |
| D | "personal module" registry | `personalNixosModule`, `personalHomeManagerModule`, … | `personalRemoteNixosModule { hostname; module = {...}; }` |

plus the implicit "self module" convention (`addSelfModule` → `flake.modules.<class>.<class>`).

Consequences:

* one name is looked up in **every** class; a home-manager-only module is silently `{}` in NixOS
  (and with strict lookup it becomes an error);
* unknown names are silent no-ops (`... or {}`), so renamed/removed modules leave dead entries;
* parameterisation has three different shapes (options, factory args, plain attrs);
* host files are imperative (`config = lib.mkMerge [ (mkSystems config).linux {...} ... ]`),
  repeat `hostname`/`username`, and spread host config over `default.nix` + several
  auto-imported fragment files;
* implicit behaviour lives in the library (`defaultAdminTools` injects
  `"homeManager" "neovim" "zsh" "tmux"`; `addSelfModule`; `personaModuleName "rpi5" "sops"`).

## 2. Goals

1. **One inclusion mechanism:** every module is included by name from a registry;
   configuration is passed only through module options.
2. **One host declaration:** a host is a single declarative manifest; the host file
   contains data, not code that calls constructors.
3. **Explicit classes:** `nixos`, `homeManager`, `systemManager` are distinct everywhere.
   Cross-class groups are declared once as bundles.
4. **Strict:** unknown module names, missing required options, ambiguous home-manager
   configurations and misconfigured hosts fail evaluation with a useful message.
5. **Preserve** `import-tree` auto-discovery, all current system constructors, extra flake
   outputs (`images`, `deploy`, `ssh-keys`, `homeConfigurations`, `systemConfigs`) and the
   per-class baseline modules.

Non-goals: switching to dendritic/aspect-oriented layout, changing `import-tree`,
restructuring `desktop`/`stylix`/`niri` internals, changing secrets handling.

## 3. Vocabulary

| Term | Meaning |
|---|---|
| **leaf module** | a module in `flake.modules.<class>.<name>`; one file may register several |
| **bundle** | a named, explicit group of leaf names per class (`flake.bundles.<name>`) |
| **host manifest** | one entry of `flake.hosts.<name>` |
| **target** | one generated flake output for a host: `nixos`, `homeManager`, `systemManager` |
| **constructor** | the function that builds a target (`nixosSystem`, `homeManagerConfiguration`, …) |

## 4. Target data model

### 4.1 Leaf modules

Location and registration stay as today:

```nix
# modules/services/forgejo.nix
{ config, lib, ... }: {
  config.flake.modules.nixos.forgejo = { config, lib, ... }: {
    options.my.forgejo = { ... };
    config = lib.mkIf config.my.forgejo.enable { ... };
  };
}
```

Contract:

* a leaf is a NixOS / home-manager / system-manager module (function or attrset) and
  **nothing else** — no derivations in `flake.modules`;
* a leaf **must not** pull another registry entry by value
  (`inherit (config.flake.modules.nixos) xray-update-blocklists` is forbidden);
  dependencies are declared in bundles or imported as real module files;
* a leaf that needs parameters exposes them as options; required options have no default;
* third-party modules (`inputs.disko.nixosModules.disko`, …) stay in the leaf's `imports`.

### 4.2 Bundles

Bundles make the currently implicit cross-class groups explicit and inspectable.

```nix
# modules/bundles/desktop.nix
{
  flake.bundles.desktop = {
    nixos = [ "desktop" ];
    homeManager = [ "desktop" ];
    systemManager = [ "desktop" ];
  };
  flake.bundles.base = {
    nixos = [ "nixos" ];                 # modules/hosts/default/nixos.nix
    homeManager = [ "homeManager" ];     # modules/hosts/default/home-manager.nix
    systemManager = [ "systemManager" ]; # modules/hosts/default/system-manager.nix
  };
  flake.bundles.remote-server = {
    nixos = [ "remote-servers" ];        # modules/remote-servers/common-settings.nix
  };
  flake.bundles.admin-tools = {
    nixos = [ "homeManager" "zsh" ];     # nixos-side HM wiring + shell
    homeManager = [ "homeManager" "neovim" "zsh" "tmux" ];
  };
}
```

Rules:

* bundles contain **leaf names only**; nesting is not allowed;
* a bundle must declare at least one class;
* a bundle name must not collide with a leaf name in any class (checked);
* `base` is conventional, not magic: every host that wants the per-class baseline
  lists it explicitly (the old `addSelfModule` / `addSelfHomeManagerModule` flags disappear).

### 4.3 Host manifest (`flake.hosts.<name>`)

`null` means "this target is not produced". Presence is the switch; there is no separate
`enable = true` next to the target.

```nix
# modules/flake/hosts/options.nix  (sketch)
{ lib, ... }:
let
  inherit (lib) types mkOption mkEnableOption;

  moduleRef = types.either types.str types.deferredModule;
  moduleList = types.listOf moduleRef;

  # monitor type extracted from modules/desktop/monitors.nix into lib/monitor-type.nix
  monitorType = import ../../../lib/monitor-type.nix { inherit lib; };

  targets = {
    nixos = mkOption {
      type = types.nullOr (types.submodule {
        options = {
          constructor = mkOption {
            type = types.enum [ "nixpkgs" "raspberry-pi-5" ];
            default = "nixpkgs";
          };
          homeManager = mkOption {
            type = types.submodule {
              options.enable = mkEnableOption "home-manager embedded into this NixOS configuration";
            };
            default = {};
          };
        };
      });
      default = null;
    };
    homeManager = mkOption {
      type = types.nullOr (types.submodule { options = {}; });
      default = null;
    };
    systemManager = mkOption {
      type = types.nullOr (types.submodule { options = {}; });
      default = null;
    };
  };
in {
  options.flake.bundles = mkOption {
    type = types.attrsOf (types.submodule {
      options = {
        nixos = mkOption { type = types.listOf types.str; default = []; };
        homeManager = mkOption { type = types.listOf types.str; default = []; };
        systemManager = mkOption { type = types.listOf types.str; default = []; };
      };
    });
    default = {};
  };

  options.flake.hosts = mkOption {
    type = types.attrsOf (types.submodule ({ name, ... }: {
      options = {
        hostname = mkOption {
          type = types.str;
          default = name;                       # flake output key by default
          description = "OS hostname (networking.hostName).";
        };
        username = mkOption { type = types.str; };
        system = mkOption {
          type = types.str;
          default = "x86_64-linux";
        };

        modules = mkOption {
          type = types.submodule {
            options = {
              bundles = mkOption { type = types.listOf types.str; default = []; };
              nixos = mkOption { type = moduleList; default = []; };
              homeManager = mkOption { type = moduleList; default = []; };
              systemManager = mkOption { type = moduleList; default = []; };
            };
          };
          default = {};
        };

        config = mkOption {
          type = types.submodule {
            options = {
              nixos = mkOption { type = types.deferredModule; default = {}; };
              homeManager = mkOption { type = types.deferredModule; default = {}; };
              systemManager = mkOption { type = types.deferredModule; default = {}; };
            };
          };
          default = {};
        };

        sshKeys = mkOption { type = types.listOf types.str; default = []; };
        desktop.secondaryMonitors = mkOption {
          type = types.listOf monitorType;
          default = [];
        };

        nixos = targets.nixos;
        homeManager = targets.homeManager;
        systemManager = targets.systemManager;

        deploy = mkOption {
          type = types.nullOr (types.submodule {
            options = {
              targetHost = mkOption { type = types.str; };
              sshUser = mkOption { type = types.str; };
              sshPort = mkOption { type = types.port; default = 22; };
              system = mkOption { type = types.nullOr types.str; default = null; };
              confirmTimeout = mkOption { type = types.nullOr types.int; default = null; };
            };
          });
          default = null;
        };
      };
    }));
    default = {};
  };
}
```

`moduleRef` allows a raw module value as an escape hatch for third-party modules.
Strings are resolved through the registry and fail loudly.

#### Example: NixOS + embedded home-manager (current `homeLaptop`)

```nix
# modules/hosts/laptop-tias.nix
{
  flake.hosts.laptop-tias = {
    username = "tias";

    modules = {
      bundles = [ "base" "desktop" "umbriel" ];
      nixos = [
        "efiBoot" "sops" "xray-client" "vial" "docker" "rutranslit"
      ];
      homeManager = [
        "develop" "neovim" "zsh" "kitty" "alacritty" "tmux"
        "browser" "recording" "torrent" "documents" "matrix-client"
        "opencloud-client" "rutranslit" "deploy" "config-merge"
      ];
    };

    nixos = {
      constructor = "nixpkgs";
      homeManager.enable = true;
    };

    config = {
      nixos = { username, ... }: {
        users.users.${username}.extraGroups = [ "dialout" ];
      };
      homeManager = {
        desktop = {
          primary-monitor = { name = "AU Optronics 0xE0B2 Unknown"; mode = { width = 1920; height = 1080; refresh = 165.0; }; extraNiriSettings.scale = 1; };
          secondary-monitor-name = "HDMI-A-2";
        };
      };
    };

    sshKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICx5NtGFqXj14jHKzORv2h7ugdDocSwOc7QaznKSDnn9 tias@laptop-tias"
    ];
  };
}
```

Disk layout, nvidia, wifi, arduino, sendmail, per-host neovim options move into
`config.nixos` / `config.homeManager` of the same manifest
(the existing fragment files are dissolved).

#### Example: remote server (current `tias-dev.tech`)

```nix
flake.hosts."tias-dev.tech" = {
  hostname = "tias-dev-tech";
  username = "tias-dev";

  modules = {
    bundles = [ "base" "remote-server" "admin-tools" ];
    nixos = [ "sops" "docker" "nginx" "postgresql" ];
  };

  nixos = {
    constructor = "nixpkgs";
    homeManager.enable = true;   # admin-tools needs HM
  };

  config.nixos = { config, ... }: {
    networking.domain = "tias-dev.tech";
    disko.devices.disk.disk1.device = "/dev/sda";
    imports = [ /* static-network, forgejo, matrix, monitoring, ntfy, postgrest, radicale, webdav, tailscale */ ];
    security.acme.acceptTerms = true;
    security.acme.defaults.email = "www.tias.dev@gmail.com";
    networking.firewall.allowedTCPPorts = [ 80 443 ];
  };

  deploy = {
    targetHost = "tias-dev.tech";
    sshUser = "tias-dev";
    sshPort = 10100;
  };
};
```

The parameters of the service modules become ordinary options set in `config.nixos`
(see §6), so the list of `imports` shrinks to named modules.

#### Example: Raspberry Pi (current `raspberry-pin`)

```nix
flake.hosts.raspberry-pin = {
  username = "raspberrian";

  modules = {
    # no "base": the rpi5 constructor supplies its own baseline (old addSelfModule = false)
    bundles = [ "remote-server" ];
    nixos = [ "rpi5" "sops" ];
  };

  nixos = { constructor = "raspberry-pi-5"; };  # images.<name> generated automatically

  config.nixos = { config, ... }: {
    networking.domain = null;
    imports = [ /* wifi profiles, dnsmasq, opencloud, transmission, tailscale */ ];
  };

  deploy = {
    targetHost = "raspberry-pin";
    sshUser = "raspberrian";
    system = "aarch64-linux";
  };
};
```

#### Example: minimal remote host (current `generic`)

```nix
flake.hosts.generic = {
  username = "default";
  modules.bundles = [ "base" "remote-server" ];
  nixos.constructor = "nixpkgs";
};
```

### 4.4 Global feed options

Two options are global lists that hosts currently append to from flake-level code:

| option | current source | target source |
|---|---|---|
| `flake.ssh-keys` | `flake.ssh-keys = [...]` inside host `config` | `host.sshKeys`, concatenated by the generator |
| `flake.desktop.secondary-monitors` | `flake.desktop.secondary-monitors = [...]` inside host `config` | `host.desktop.secondaryMonitors`, concatenated by the generator |

The option declarations in `modules/network/ssh.nix` and `modules/desktop/monitors.nix`
stay; the per-host flake-level writes disappear.

## 5. Resolution and generation

### 5.1 Name resolution (strict)

```nix
# lib/hosts/resolve.nix  (sketch)
resolve = { name, class, bundles, modules }:
  if bundles ? ${name} then
    bundles.${name}.${class} or []          # bundle does not cover this class -> empty
  else if modules ? ${class} && modules.${class} ? ${name} then
    [ modules.${class}.${name} ]
  else
    throw "host '${name}': unknown ${class} module/bundle";
```

* string entries are deduplicated with `lib.lists.uniqueStrings` **before** resolution
  (`lib.unique` cannot be used: module values are functions, `==` on functions fails);
* module values in a class list are passed through unmodified;
* no silent fallback: a name must exist either as a bundle or as a leaf in the class;
* a name that is both a bundle and a leaf is an evaluation error (checked once, globally);
* class lists may reference bundles; a bundle in `modules.bundles` expands into every class
  it declares.

### 5.2 Output generation

`modules/flake/hosts/generate.nix` consumes `flake.hosts` and produces:

| manifest field | flake output |
|---|---|
| `nixos != null` | `nixosConfigurations.<key>` |
| `nixos.constructor == "raspberry-pi-5"` | `images.<key>` (from `config.system.build.sdImage`) |
| `nixos.homeManager.enable` | embedded HM: `home-manager.nixosModules.home-manager` + `home-manager.users.<username>.imports` |
| `homeManager != null` | `homeConfigurations.<key>` |
| `systemManager != null` | `systemConfigs.<key>` |
| `deploy != null` | `deploy.nodes.<key>` |
| `host.sshKeys` | `flake.ssh-keys` |
| `host.desktop.secondaryMonitors` | `flake.desktop.secondary-monitors` |

Module list for a target = `resolve(host.modules.bundles)` for that class
+ `resolve(host.modules.<class>)` + `host.config.<class>` (a deferred module).
For an embedded home-manager, the same home-manager list is injected into
`home-manager.users.<username>.imports`.

Special args passed by the generator (the only ones modules may rely on):

```
hostname, username, system, domain?, home-manager-enabled, home-manager-standalone
```

`domain` is transitional: once `remote-servers/common-settings.nix` and friends read
`config.networking.domain`, the argument and manifest-independent `domain` disappear and
`config.nixos.networking.domain` becomes the single source of truth.

`deploy` node shape:

```nix
deploy.nodes.<key> = {
  hostname = host.deploy.targetHost;
  confirmTimeout = host.deploy.confirmTimeout;
  profiles.system = {
    user = "root";
    sshUser = host.deploy.sshUser;
    sshOpts = lib.optional (host.deploy.sshPort != 22) "-p ${toString host.deploy.sshPort}";
    path = deployPkgs.${host.deploy.system or host.system}.deploy-rs.lib.activate.nixos
      self.nixosConfigurations.${key};
  };
};
```

This removes the duplicated hostname/ssh-port data currently kept in
`modules/remote-servers/deploy.nix`.

### 5.3 Validation (assertions in the generator)

* at least one of `nixos` / `homeManager` / `systemManager` is non-null;
* `username` is non-empty; `hostname` is non-empty;
* `deploy != null` requires `nixos != null`;
* `nixos.homeManager.enable` requires the `homeManager` module list to be resolvable;
* a host may not have both embedded HM and standalone `homeManager` (error by default);
* every bundle referenced by a host expands to at least one module in at least one enabled class;
* `systemManager` hosts get no HM modules (the resolver only sees `modules.systemManager`
  and the `systemManager` part of bundles);
* for every host, `nix eval .#nixosConfigurations.<key>.config.system.build.toplevel.drvPath`
  (and the HM/SM analogues) is part of the CI check.

## 6. Module authoring: options instead of factories

Every `flake.lib.mk*Module|Service|Program` becomes a named module with an option submodule.

Before (`modules/services/forgejo.nix`):

```nix
config.flake.lib.mkForgejoModule = { domain, disableRegistration ? true, ... }: { lib, ... }: { ... };
# host: imports = [ (mkForgejoModule { domain = "git..."; }) ];
```

After:

```nix
config.flake.modules.nixos.forgejo = { config, lib, ... }: {
  options.my.forgejo = {
    enable = lib.mkEnableOption "forgejo";
    domain = lib.mkOption { type = lib.types.str; };
    disableRegistration = lib.mkOption { type = lib.types.bool; default = true; };
    addDefaultRunner = lib.mkOption { type = lib.types.bool; default = true; };
    email = lib.mkOption { type = lib.types.str; default = "root@localhost"; };
    extraRunnerHostPackages = lib.mkOption { type = lib.types.listOf lib.types.package; default = []; };
    opensshPort = lib.mkOption { type = lib.types.port; default = 22; };
  };
  config = lib.mkIf config.my.forgejo.enable { /* body, using config.my.forgejo.* */ };
};
# host: modules.nixos = [ "forgejo" ]; config.nixos.my.forgejo = { enable = true; domain = "git..."; };
```

Mapping of the existing factories:

| factory | target |
|---|---|
| `mkTailscaleService` | `nixos.tailscale` + `options.my.tailscale.{port,allowNginxUseCerts}` |
| `mkWebDavService` | `nixos.webdav` + options |
| `mkRadicaleService` | `nixos.radicale` + options |
| `mkJellyfinService` | `nixos.jellyfin` + options |
| `mkSambaService` | `nixos.samba` + options |
| `mkNtfyService` | `nixos.ntfy` + options |
| `mkPostgRESTModule` | `nixos.postgrest` + options (`extraSqlInitScriptPath` included) |
| `mkMonitoringModule` | `nixos.monitoring` + options |
| `mkGrafanaNtfyForwarder` | `nixos.grafana-ntfy-forwarder` + options |
| `mkForgejoModule` | `nixos.forgejo` + options |
| `mkMatrixServer` | `nixos.matrix-server` + options |
| `mkXrayService` | `nixos.xray-server` + options; `mode` selects peer/endpoint behaviour via `mkIf` |
| `mkStaticNetworkAddressModule` | `nixos.static-network` + options |
| `mkSendMailProgram` | `homeManager.sendmail` + options |
| `mkXrayConfigGenerator`, `mkConfigMergeScript` | **not modules**: move to `flake.lib.builders` (or `lib/builders.nix`) |

The `xray-server` module is the hard case: it overrides
`services.nginx.virtualHosts` via `options` and `lib.mkForce`. That logic stays, but `mode`,
`domain`, `baseConfig`, `clientsConfig`, `nextPeerConfig`, `fallbackNginxPort`,
`socks5LocalPort` become options of `my.xray-server`; the generated vhosts are computed
from those options inside `config` with `lib.mkIf`, not from factory arguments.

`flake.lib` keeps only builders. If a value is not a module and not a derivation
(e.g. `mkXrayConfigGenerator`), it goes under `flake.lib.builders.<name>` and is documented
as a builder, not a module.

## 7. File layout

```
lib/
  configurations.nix          # constructors only: mkNixos, mkHomeManager, mkSystemManager, mkRpi5
  builders.nix                # mkXrayConfigGenerator, mkConfigMergeScript
  monitor-type.nix            # shared monitor option type (extracted from desktop/monitors.nix)
  hosts/resolve.nix           # strict name -> module resolution

modules/
  bundles/*.nix               # flake.bundles declarations (base, desktop, niri, admin-tools, ...)
  flake/hosts/options.nix     # flake.bundles + flake.hosts option declarations
  flake/hosts/generate.nix    # flake.hosts -> flake outputs
  hosts/<name>.nix            # one manifest per host (data only), including config
  remote-servers/<name>.nix   # same for servers; service modules stay under services/
  services/*.nix              # named modules with options
  desktop/**, dev/**, ...     # unchanged leaf modules
```

`hosts/default/*.nix` stay and are referenced from the `base` bundle.

`configurations-lib` is removed from `mkFlake.specialArgs`; host files no longer need it.

## 8. Migration plan

### Phase 0 — harness (before any behaviour change)

Snapshot every evaluated configuration as JSON and keep it out of the repo:

```
nix eval .#nixosConfigurations.<h>.config        --json > /tmp/base/<h>.nixos.json
nix eval .#homeConfigurations.<h>.config         --json > /tmp/base/<h>.hm.json
nix eval .#systemConfigs.<h>.config              --json > /tmp/base/<h>.sm.json
```

Diff after each phase. Also add a check that every string in every module list resolves.

### Phase 1 — strict registry, no restructure (partially started)

* Fix the strict lookup: `... or throw "..."` is parsed as `(... or throw) "..."`.
  It must be `... or (throw "...")`. Evidence:

  ```
  nix eval --expr '({a = x: x;}).a or throw "boom"'   # => "boom"
  nix eval --expr '({}).a or throw "boom"'            # => error: boom
  ```

  As written, existing modules are applied to the error string and produce
  `expected a set but found a string: "No such nixos.<name> module!"`.
* Replace the self-module shortcut with an explicit `base` bundle.
* Declare `flake.bundles` and `flake.hosts` options (§4) without wiring the generator yet.
* Fix the broken `mkSystems` lines:
  `personaModuleName "rpi5" "sops"` and `personaModuleName "remote-servers"`
  call a string; and `remoteLinux` appends `hosts/<name>` even when no personal module was
  registered (e.g. `generic`).
* Acceptance: `nix flake check`, plus the Phase 0 snapshot unchanged where the
  configuration is valid.

### Phase 2 — generator + host manifests (current hosts first)

Port in this order (smallest/simplest first):

1. `generic` — proves the minimal remote manifest.
2. `laptop-tias` — proves NixOS + embedded HM + config blocks (replaces
   `modules/hosts/homeLaptop/*`).
3. `repo.tias-dev.tech` — proves remote + disko + static network + services.
4. `tias-dev.tech` — proves `admin-tools` + embedded HM + many services + deploy.
5. `raspberry-pin` — proves `raspberry-pi-5` constructor, `images`, aarch64 deploy.

For each host: add the manifest, delete the old `default.nix`/fragment files, and compare
the Phase 0 JSON (expected diffs: none in NixOS config; HM config unchanged; new
`hostname` value only if it was previously implicit).

### Phase 3 — factories to options

Convert in this order (leaf services first, complex ones last):

`tailscale`, `jellyfin`, `webdav`, `radicale`, `ntfy`, `samba`, `postgrest`, `monitoring`,
`grafana-ntfy-forwarder`, `forgejo`, `matrix-server`, `xray-server`.

Keep the old `mk*` names as thin shims while hosts are being migrated:

```nix
config.flake.lib.mkForgejoModule = args: { imports = [ config.flake.modules.nixos.forgejo ]; config.my.forgejo = args; };
```

Remove a shim when the last host uses the named module.

### Phase 4 — cleanup

* delete `mkSystems`, `personal*Module`, `collectTypedModules`;
* delete `deploy.nodes` from `modules/remote-servers/deploy.nix` (keep the `deploy-rs`
  package module and `deployChecks`);
* drop `configurations-lib` from `specialArgs`;
* stop leaking constructor args into `config._module.args`;
* move builders to `flake.lib.builders`;
* rename `modules/hosts/default` → `modules/baseline` (optional).

### Phase 5 — re-add hosts and lock the model

Hosts that are not in the tree today (the previously present standalone-HM/SM machines)
are added back as manifests:

```nix
flake.hosts.archer = {
  username = "raison";
  modules = {
    bundles = [ "base" "desktop" "niri" ];
    homeManager = [ "develop" "neovim" "zsh" "alacritty" "tmux" "browser" ];
    nixos = [ "docker" ];                      # only if a NixOS target is wanted
  };
  homeManager = {};                            # standalone
  systemManager = {};                          # standalone
};
```

Acceptance: the full host matrix (NixOS, NixOS+HM, HM-only, HM-only+SM, remote, rpi)
is covered by the same schema; CI evaluates every target.

## 9. Mapping of the old API

| old | new |
|---|---|
| `mkSystems.linux` | `nixos = {}` + `nixos.homeManager.enable = true` |
| `mkSystems.linuxHomeManager` | `homeManager = {}` |
| `mkSystems.linuxSystemManager` | `systemManager = {}` |
| `mkSystems.remoteLinux` | `nixos = { constructor = "nixpkgs"; }` + `bundles = [ "remote-server" ]` (+ `admin-tools`) |
| `mkSystems.raspberry-pi-5` | `nixos = { constructor = "raspberry-pi-5"; }` |
| `personalNixosModule { hostname; module; }` | `config.nixos` of the same host |
| `personalHomeManagerModule` | `config.homeManager` |
| `personalSystemManagerModule` | `config.systemManager` |
| `personalRemoteNixosModule` | `config.nixos` (domain comes from `networking.domain`) |
| `modules = [ "a" "b" ]` | `modules.nixos` / `modules.homeManager` / `modules.systemManager` |
| `defaultAdminTools = true` | `bundles = [ "admin-tools" ]` |
| `addSelfModule` / `addSelfHomeManagerModule` | explicit `base` bundle (or omission for rpi) |
| `flake.ssh-keys` written by a host | `host.sshKeys` |
| `flake.desktop.secondary-monitors` written by a host | `host.desktop.secondaryMonitors` |
| `deploy.nodes` in `deploy.nix` | `host.deploy` |
| `flake.lib.mkXService {...}` | `modules.<class>.x` + option submodule |

## 10. Known defects to fix during the migration

1. **Strict lookup precedence** — `or throw "..."` must be `or (throw "...")`; as written it
   calls existing modules with the error string.
2. **`personaModuleName "rpi5" "sops"` and `personaModuleName "remote-servers"`** in
   `lib/configurations.nix` apply a string; the rpi/remote branches cannot evaluate as written.
3. **Missing personal module is fatal with strict lookup** — `remoteLinux` always appends
   `hosts/<name>`, but `generic` has no personal module. The manifest model removes this.
4. **Dead module names** in host lists — currently `user` (both remote servers),
   `bluetooth` (redundant: it is part of `nixos.desktop`). Previously `ownProxy`, `arc`,
   `mai-wifi-auto-login` were dead too.
5. **`home-manager-enabled`** is passed as a special arg but never read by any module
   (only `home-manager-standalone` is).
6. **`mkNixos` leaks all caller args** into `config._module.args` (`flakeConfig`, `modules`,
   …) via `extraArgs = { ... } // args`.
7. **`nixos.rpi5` baseline is never used** — `mkRpi5` passes `addSelfModule = false` and the
   broken `totalModules` line was the only place that (accidentally) tried to include it.
8. **`nixos.homeManager` as a NixOS module name** (`modules/hosts/default/nixos.nix`) is
   confusing next to `flake.modules.homeManager`; rename it (e.g. `hm-in-nixos`) when the
   `base` bundle is introduced.
9. **`flake.lib` is untyped and mixes modules with builders** — split in Phase 3/4.
10. **Untracked WIP** — `modules/hosts/laptop-tias.nix` and
    `modules/hosts/default/declarative-host.nix` are not part of the flake evaluation
    (Nix uses the git tree) and are currently not valid manifests; replace them with the
    Phase 2 forms.

## 11. Open questions

1. **Output key naming.** Today remote hosts are keyed by domain (`tias-dev.tech`) while the
   OS hostname is hyphenated (`tias-dev-tech`). Target keeps `flake.hosts."tias-dev.tech"`
   with `hostname = "tias-dev-tech"`. Decide whether to switch to hyphenated keys for
   consistency (breaks `nixos-rebuild --flake .#…` invocations).
2. **`domain`.** Keep `config.nixos.networking.domain` as the only source, or keep a
   manifest field for deploy/DNS purposes? The current recommendation is config-only.
3. **SSH keys.** `flake.ssh-keys` is global today, so every key reaches every server.
   Decide whether to keep the global list (and derive it from `host.sshKeys`) or make it
   per-host.
4. **`base` bundle.** Always required explicitly, or implicitly prepended by the generator?
   Recommendation: explicit — it keeps `addSelfModule`-style magic out.
5. **systemManager ↔ home-manager coupling.** The old `tabuchkin-nix` system-manager module
   reads `config.flake.homeConfigurations.<h>.config.home.packages`. The manifest model has
   no natural place for this; options: (a) duplicate the package list in `config.systemManager`,
   (b) expose a small `system-manager` option fed by the generator, (c) drop it.
6. **Cross-class bundles vs explicit lists.** `admin-tools` is a genuine cross-class bundle;
   `zsh` exists in two classes. Decide whether a name that exists in several classes should
   be listed per class (current proposal) or auto-expanded (rejected: implicit again).
