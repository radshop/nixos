{ ... }:

# All nixhq data storage beyond the install-time basics.
# hardware-configuration.nix keeps only what nixos-generate-config owns:
# "/", "/boot" and swap on nvme1n1 (WD SN850X 4TB, unencrypted).
#
#   md0        2x Samsung 870 QVO 2TB  -> mdadm RAID1 -> ext4 -> /mnt/raid (unencrypted)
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

  # ---- LUKS ----------------------------------------------------------------
  # Unlocked in stage 2 by systemd-cryptsetup (not initrd), so the keyfiles
  # never get copied into the initrd on the unencrypted /boot ESP.
  environment.etc."crypttab".text = ''
    vms   UUID=0817a1f7-8f98-46dd-8fb7-a04c464686b7  /root/.luks/vms.key   luks,discard,nofail,no-read-workqueue,no-write-workqueue
    bulk  UUID=70e2bc6b-6dc3-4f68-84b2-ff3bb475a8af  /root/.luks/bulk.key  luks,discard,nofail
  '';

  # ---- md0: old 2TB mirror -------------------------------------------------
  fileSystems."/mnt/raid" = {
    device = "/dev/disk/by-uuid/8596ae61-f8da-4ec7-be26-797262f556d0";
    fsType = "ext4";
  };

  # NOTE: fsType "ext4" on these binds is ignored by mount (bind mounts take
  # the source's fs). Left as-is so this move doesn't restart the mounts under
  # the running OneDrive client; can become "none" on a quiet rebuild.
  fileSystems."/home/miscguy/github" = {
    device = "/mnt/raid/github";
    fsType = "ext4";
    options = [ "bind" ];
  };

  fileSystems."/home/miscguy/OneDrive" = {
    device = "/mnt/raid/OneDrive";
    fsType = "ext4";
    options = [ "bind" ];
  };

  fileSystems."/home/miscguy/coding" = {
    device = "/mnt/raid/coding";
    fsType = "none";
    options = [ "bind" ];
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

  fileSystems."/home/miscguy/sync" = {
    device = "/mnt/bulk/sync";
    fsType = "none";
    options = [ "bind" "nofail" ];
  };
}
