{ lib, ... }:

# All nixhq data storage beyond the install-time basics.
# hardware-configuration.nix keeps only what nixos-generate-config owns:
# "/", "/boot" and swap on nvme1n1 (WD SN850X 4TB, unencrypted).
#
#   md0        2x Samsung 870 QVO 2TB  -> mdadm RAID1 -> LUKS2 "backup" -> ext4 -> /mnt/backup
#   nvme0n1p1  Samsung 990 PRO 4TB     -> LUKS2 "vms"  -> ext4 -> libvirt images (no mirror)
#   sda1+sdb1  Samsung 870 QVO 4TB     -> mdadm RAID1 md1 -> LUKS2 "bulk" -> ext4 -> /mnt/bulk
#
# Encryption threat model: protects data on drives that are removed, RMA'd or
# discarded. Keyfiles live on the (unencrypted) root disk in /root/.luks/ so the
# volumes unlock unattended at boot and remote login after reboot keeps working.
# They do NOT protect against theft of the whole machine.
#
# Keyfiles are NOT in this repo. If the root disk dies, they are gone: each LUKS
# header also has a recovery passphrase slot (kept in the password manager).

{
  # ---- MD RAID -------------------------------------------------------------
  # Arrays assemble from their superblocks; this only sets monitoring mail.
  boot.swraid.mdadmConf = "MAILADDR root";

  # ---- Swap ----------------------------------------------------------------
  # nvme1n1p3 re-keyed with a fresh random key every boot, so swapped-out
  # memory (passwords, keys) is unreadable once the machine is off.
  # Overrides the plain by-uuid entry in hardware-configuration.nix; must use
  # by-partuuid because the swap UUID/label are erased on each boot.
  # Hibernation is already disabled (hq/configuration.nix), which this requires.
  swapDevices = lib.mkForce [{
    device = "/dev/disk/by-partuuid/aed9b9ed-a271-cc46-89cb-0126d84c03a6";
    randomEncryption = {
      enable = true;
      allowDiscards = true;
    };
  }];

  # ---- LUKS ----------------------------------------------------------------
  # Unlocked in stage 2 by systemd-cryptsetup (not initrd), so the keyfiles
  # never get copied into the initrd on the unencrypted /boot ESP.
  environment.etc."crypttab".text = ''
    vms   UUID=0817a1f7-8f98-46dd-8fb7-a04c464686b7  /root/.luks/vms.key   luks,discard,nofail,no-read-workqueue,no-write-workqueue
    bulk  UUID=70e2bc6b-6dc3-4f68-84b2-ff3bb475a8af  /root/.luks/bulk.key  luks,discard,nofail
    backup UUID=0eaaef0d-a39e-4b84-93a4-47423597912b /root/.luks/backup.key luks,discard,nofail
  '';

  # ---- backup: md0, 2TB mirror ------------------------------------------
  # Wiped (blkdiscard) and LUKS-encrypted 2026-12-10. Dedicated backup target
  # (VM backups), on different physical disks from the VMs and from bulk.
  fileSystems."/mnt/backup" = {
    device = "/dev/mapper/backup";
    fsType = "ext4";
    options = [ "nofail" ];
  };

  # ---- vms: 990 PRO --------------------------------------------------------
  # Fast unmirrored NVMe for VM disk images. Mounted directly at libvirt's
  # default pool path so existing domain XML paths keep working.
  fileSystems."/var/lib/libvirt/images" = {
    device = "/dev/mapper/vms";
    fsType = "ext4";
    options = [ "noatime" "nofail" ];
  };

  # ---- bulk: new 4TB mirror ------------------------------------------------
  fileSystems."/mnt/bulk" = {
    device = "/dev/mapper/bulk";
    fsType = "ext4";
    options = [ "nofail" ];
  };

  # Home-directory data lives here (moved from md0 2026-12-10; user may move
  # coding/github/OneDrive back to md0 later).
  fileSystems."/home/miscguy/sync" = {
    device = "/mnt/bulk/sync";
    fsType = "none";
    options = [ "bind" "nofail" ];
  };

  fileSystems."/home/miscguy/coding" = {
    device = "/mnt/bulk/coding";
    fsType = "none";
    options = [ "bind" "nofail" ];
  };

  fileSystems."/home/miscguy/github" = {
    device = "/mnt/bulk/github";
    fsType = "none";
    options = [ "bind" "nofail" ];
  };

  fileSystems."/home/miscguy/OneDrive" = {
    device = "/mnt/bulk/OneDrive";
    fsType = "none";
    options = [ "bind" "nofail" ];
  };
}
