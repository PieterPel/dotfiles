{
  flake.modules.nixos.backup =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.modules.backup;
      inherit (lib) mkOption types;
      sqlite3 = lib.getExe' pkgs.sqlite "sqlite3";
      rclone = lib.getExe pkgs.rclone;

      schedule = mkOption {
        type = types.str;
        default = "03:00";
        description = "systemd `OnCalendar` expression for the backup.";
      };
      retentionDays = mkOption {
        type = types.ints.positive;
        default = 14;
        description = "Age at which a snapshot, or a version a sync replaced, is deleted.";
      };

      # rclone writes refreshed OAuth tokens back into its config, and a sops
      # secret is read-only, so every run works on a private copy.
      withTargets =
        body:
        lib.concatStrings (
          lib.mapAttrsToList (name: target: ''
            config="$work/${name}.conf"
            cp ${lib.escapeShellArg target.rcloneConfig} "$config"
            ${body target}
          '') cfg.targets
        );
      privateWork = ''
        work=$(mktemp -d)
        trap 'rm -rf "$work"' EXIT
      '';
      remote = target: name: "${target.remote}/${name}";

      sqliteScript =
        b:
        pkgs.writeShellScript "backup-${b.name}" ''
          set -euo pipefail
          mkdir -p "${b.root}/${b.name}"
          dest="${b.root}/${b.name}/${b.name}-$(date +%Y%m%d-%H%M%S).db"
          # sqlite3's own `.backup` takes a consistent snapshot even while the
          # database is being written to; `cp` can catch it mid-write.
          ${sqlite3} "${b.dbPath}" ".backup '$dest'"
          gzip "$dest"
          find "${b.root}/${b.name}" -name '*.db.gz' -mtime "+${toString b.retentionDays}" -delete
          ${privateWork}
          ${withTargets (target: ''
            ${rclone} --config "$config" copy "$dest.gz" "${remote target b.name}/"
            ${rclone} --config "$config" delete --min-age ${toString b.retentionDays}d "${remote target b.name}/"
          '')}
        '';

      directoryScript =
        d:
        pkgs.writeShellScript "backup-${d.name}" ''
          set -euo pipefail
          ${lib.optionalString (d.prepare != null) d.prepare}
          stamp=$(date +%Y%m%d-%H%M%S)
          ${privateWork}
          ${withTargets (target: ''
            # Files the sync would delete or overwrite move to a dated folder
            # instead, so a mistake on this host isn't mirrored away at once.
            ${rclone} --config "$config" sync "${d.path}" "${remote target d.name}/current" \
              --backup-dir "${remote target d.name}/replaced/$stamp" \
              ${lib.concatMapStringsSep " " (e: "--exclude ${lib.escapeShellArg e}") d.exclude}
            # A sync that replaced nothing never made the folder, and pruning a missing
            # folder fails the whole backup.
            ${rclone} --config "$config" mkdir "${remote target d.name}/replaced"
            ${rclone} --config "$config" delete --min-age ${toString d.retentionDays}d "${remote target d.name}/replaced/"
            ${rclone} --config "$config" rmdirs --leave-root "${remote target d.name}/replaced/"
          '')}
        '';

      unit = name: script: packages: environmentFile: {
        "backup-${name}" = {
          description = "Backup of ${name}";
          # Explicit tool paths: a systemd service's default PATH on NixOS is
          # minimal, so anything else only works by accident.
          path = [
            pkgs.coreutils
            pkgs.gzip
            pkgs.findutils
          ]
          ++ packages;
          serviceConfig = {
            Type = "oneshot";
            ExecStart = script;
            PrivateTmp = true;
          }
          // lib.optionalAttrs (environmentFile != null) { EnvironmentFile = environmentFile; };
        };
      };

      timer = name: onCalendar: {
        "backup-${name}" = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = onCalendar;
            Persistent = true;
          };
        };
      };
    in
    {
      options.modules.backup = {
        targets = mkOption {
          type = types.attrsOf (
            types.submodule {
              options = {
                remote = mkOption {
                  type = types.str;
                  example = "gdrive-personal:Backups/hetzner-app";
                  description = "rclone remote and folder every backup is copied under, by name.";
                };
                rcloneConfig = mkOption {
                  type = types.str;
                  description = "rclone config file defining the remote, e.g. a sops secret's path.";
                };
              };
            }
          );
          default = { };
          description = "Off-host destinations every backup below is also sent to.";
        };

        sqlite = mkOption {
          type = types.listOf (
            types.submodule {
              options = {
                name = mkOption {
                  type = types.str;
                  description = "Name of the unit and of the folder kept under `root` and each target.";
                };
                dbPath = mkOption {
                  type = types.str;
                  description = "Path of the live database.";
                };
                root = mkOption {
                  type = types.str;
                  default = "/mnt/data/backups";
                  description = "Directory the local snapshots are written to.";
                };
                inherit schedule retentionDays;
              };
            }
          );
          default = [ ];
          description = "SQLite databases to snapshot on a timer.";
        };

        directories = mkOption {
          type = types.listOf (
            types.submodule {
              options = {
                name = mkOption {
                  type = types.str;
                  description = "Name of the unit and of the folder under each target.";
                };
                path = mkOption {
                  type = types.str;
                  description = "Directory mirrored to every target.";
                };
                exclude = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "rclone `--exclude` patterns, relative to `path`.";
                };
                prepare = mkOption {
                  type = types.nullOr types.lines;
                  default = null;
                  description = "Runs first, e.g. to dump a database server into `path`.";
                };
                packages = mkOption {
                  type = types.listOf types.package;
                  default = [ ];
                  description = "Extra tools `prepare` needs on its PATH.";
                };
                environmentFile = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Credentials `prepare` needs, e.g. a sops secret's path.";
                };
                inherit schedule retentionDays;
              };
            }
          );
          default = [ ];
          description = "Directories mirrored to the targets on a timer.";
        };
      };

      config = lib.mkIf (cfg.sqlite != [ ] || cfg.directories != [ ]) {
        assertions = [
          {
            assertion = cfg.directories == [ ] || cfg.targets != { };
            message = "modules.backup.directories only go to targets; set modules.backup.targets.";
          }
        ];

        systemd.services = lib.mkMerge (
          map (b: unit b.name (sqliteScript b) [ ] null) cfg.sqlite
          ++ map (d: unit d.name (directoryScript d) d.packages d.environmentFile) cfg.directories
        );

        systemd.timers = lib.mkMerge (
          map (b: timer b.name b.schedule) cfg.sqlite ++ map (d: timer d.name d.schedule) cfg.directories
        );
      };
    };
}
