{ ... }:

# Additional storage added 2026-12-09 (kept out of hardware-configuration.nix
# so a regenerate doesn't clobber it).
#
#   nvme0n1p1  Samsung 990 PRO 4TB  -> LUKS2 "vms"  -> ext4 -> libvirt images (no mirror)
#   sda1+sdb1  Samsung 870 QVO 4TB  -> mdadm RAID1 md1 -> LUKS2 "bulk" -> ext4 -> /mnt/bulk
#
# Encryption threat model: protects data on drives that are removed, RMA'd or
# discarded. Keyfiles live on the (unencrypted) root disk in /root/.luks/ so the
# volumes unlock unattended at boot and remote login after reboot keeps working.
# They do NOT protect against theft of the whole machine.
#
# Keyfiles are NOT in this repo. If the root disk dies, they are gone: each LUKS
# header also has a recovery passphrase slot (kept in the password manager).
#
# md0 (2x 870 QVO 2TB, /mnt/raid) still holds github + OneDrive; see
# hardware-configuration.nix.

{
  # Unlocked in stage 2 by systemd-cryptsetup (not initrd), so the keyfiles
  # never get copied into the initrd on the unencrypted /boot ESP.
  environment.etc."crypttab".text = ''
    vms   UUID=0817a1f7-8f98-46dd-8fb7-a04c464686b7  /root/.luks/vms.key   luks,discard,nofail,no-read-workqueue,no-write-workqueue
    bulk  UUID=70e2bc6b-6dc3-4f68-84b2-ff3bb475a8af  /root/.luks/bulk.key  luks,discard,nofail
  '';

  # Fast unmirrored NVMe for VM disk images. Mounted directly at libvirt's
  # default pool path so existing domain XML paths keep working.
  fileSystems."/var/lib/libvirt/images" = {
    device = "/dev/mapper/vms";
    fsType = "ext4";
    options = [ "noatime" "nofail" ];
  };

  # Mirrored bulk storage.
  fileSystems."/mnt/bulk" = {
    device = "/dev/mapper/bulk";
    fsType = "ext4";
    options = [ "nofail" ];
  };

  # TEMP: still on old raid until the /mnt/bulk/sync copy + Syncthing cutover
  # is done. Switch to "/mnt/bulk/sync" then.
  fileSystems."/home/miscguy/sync" = {
    device = "/mnt/raid/sync";
    fsType = "none";
    options = [ "bind" "nofail" ];
  };
}
