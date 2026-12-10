{ pkgs, lib, ... }:

# Nightly live backups of the libvirt VMs to /mnt/backup (md0, LUKS mirror).
#
# Tool: virtnbdbackup. Uses libvirt's backup API + qcow2 persistent dirty
# bitmaps ("checkpoints"), so running VMs are backed up without shutdown.
# With the QEMU guest agent present, Windows is frozen via VSS for an
# application-consistent image; without it, backups are crash-consistent.
#
# Layout: /mnt/backup/vm/<vm>/<YYYY-MM>/ = one chain (full + nightly incs).
# A new month starts a new full chain. Retention: before starting a new chain,
# all but the newest existing chain are deleted -> steady state = current
# month + previous month (peak disk use = 2 chains).
#
# Restore (as root), e.g. latest state of kpff into a new image dir:
#   virtnbdrestore -U qemu:///system -i /mnt/backup/vm/kpff/2026-12 -o /var/lib/libvirt/images/restore-kpff
#   (add  --until virtnbdbackup.N  to restore a specific night)
# Note: with checkpoints present, undefine a VM with
#   virsh undefine <vm> --checkpoints-metadata

let
  vms = [ "kpff" "vmDevLtsc" "fsvs" ];
  root = "/mnt/backup/vm";

  vmBackup = pkgs.writeShellApplication {
    name = "vm-backup";
    runtimeInputs = with pkgs; [ virtnbdbackup libvirt coreutils findutils ];
    text = ''
      month=$(date +%Y-%m)
      rc=0
      for vm in ${lib.escapeShellArgs vms}; do
        if ! virsh -c qemu:///system dominfo "$vm" >/dev/null 2>&1; then
          echo "skip $vm: not defined"; continue
        fi
        dir="${root}/$vm/$month"
        fresh=0
        if [ ! -d "$dir" ]; then
          mkdir -p "${root}/$vm"
          mapfile -t chains < <(find "${root}/$vm" -mindepth 1 -maxdepth 1 -type d \
                                  -name '[0-9][0-9][0-9][0-9]-[0-9][0-9]' | sort)
          n=''${#chains[@]}
          if [ "$n" -gt 1 ]; then
            for c in "''${chains[@]:0:n-1}"; do echo "retention: removing $c"; rm -rf -- "$c"; done
          fi
          mkdir -p "$dir"; fresh=1
        fi
        echo "=== $vm -> $dir ($(virsh -c qemu:///system domstate "$vm"))"
        if virtnbdbackup -U qemu:///system -d "$vm" -l auto -z -n --nocolor -o "$dir"; then
          echo "=== $vm OK ($(du -sh "$dir" | cut -f1) in chain)"
        else
          echo "!!! $vm backup FAILED"; rc=1
          # a failed first (full) run leaves an unusable chain: drop it so the
          # next night retries a full instead of failing incs forever
          if [ "$fresh" = 1 ]; then echo "removing incomplete new chain $dir"; rm -rf -- "$dir"; fi
        fi
      done
      exit "$rc"
    '';
  };
in
{
  environment.systemPackages = [ pkgs.virtnbdbackup vmBackup ];  # virtnbdrestore, manual runs

  systemd.services.vm-backup = {
    description = "Nightly libvirt VM backups (virtnbdbackup) to /mnt/backup";
    after = [ "libvirtd.service" ];
    wants = [ "libvirtd.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/backup" "/var/lib/libvirt/images" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${vmBackup}/bin/vm-backup";
      Nice = 10;
      IOSchedulingClass = "idle";
    };
  };

  systemd.timers.vm-backup = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 02:00:00";
      RandomizedDelaySec = "10m";
      # No catch-up at boot: an offline backup locks the image and would block
      # starting the VM right after a reboot.
      Persistent = false;
    };
  };
}
