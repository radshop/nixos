{ lib, config, pkgs, ... }:


let
  # Import the Brother printer drivers directly
  # Adjust the path if necessary to point to your mfcj995dw directory
  brotherPkgs = import ../pkgs/mfcj995dw { inherit pkgs; };
in
{
  imports =
    [ 
      ./hardware-configuration.nix
      ./storage.nix
      ./vm-backup.nix
      #<home-manager/nixos>
      ../shared/locale.nix
      ../shared/services.nix
      ../shared/misc_configuration.nix
      ../shared/miscguy.nix
      #../shared/sql1-backup-permissions.nix
      ../common/nix/flakes.nix
      #../shared/nextcloud-server.nix
      ../shared/greek-reader.nix
    ];

  home-manager = {
    users.miscguy = import ./home.nix;
  };

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # memtest86+ boot entry (added for 4x32GB RAM upgrade testing)
  boot.loader.systemd-boot.memtest86.enable = true;

  networking.hostName = "nixhq"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Enable networking
  networking.networkmanager.enable = true;
  #systemd.network.enable = true;

  # Trust the Tailscale interface: all services (RDP 3389, Anki 27701, etc.)
  # are reachable over the tailnet without opening ports to the LAN.
  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  # for vm macvtap
  networking.dhcpcd.denyInterfaces = [ "macvtap0@*" ];

  # Enable sound with pipewire.
  # Remove sound.enable or set it to false if you had it set previously, as sound.enable is only meant for ALSA-based configurations
  # sound.enable = true;
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;


  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    wget
    docker-compose
    virt-manager virtiofsd 
    zoom-us
    pv
    calibre
    xournalpp
    wireplumber
    sqlcmd
    cryptsetup sshfs
    pciutils
    gnome-remote-desktop  # provides grdctl for RDP credential/remote-login setup
    claude-code
    mcp-nixos
    gdal
    (python3.withPackages (ps: with ps; [
      pip
      inotify
      requests
      flask
      pyyaml
      gunicorn
      geopandas
      pyproj
    ]))
  ];


  # fuse
  programs.fuse.userAllowOther = true;
  users.groups.fuse.members = [ "misguy" ];

  virtualisation = {
    # libvirt/qemu/kvm enable
    libvirtd = {
      enable = true;
      extraOptions = [ "--timeout" "0" ]; # disable 120s idle timeout that drops virt-manager
      qemu = {
        package = pkgs.qemu_kvm;
      };
    };
    # docker
    docker = {
      enable = true;
    };
  };
  # dconf for kvm
  programs.dconf.enable = true;

  # ssh keyring - GNOME's gcr-ssh-agent handles this now
  programs.sway.extraSessionCommands = ''
      eval $(gnome-keyring-daemon --start --components=pkcs11,secrets,ssh);
      export SSH_AUTH_SOCK;
  '';
	services.openssh = {
		enable = true;
		# require public key authentication for better security
		settings.PasswordAuthentication = false;
		settings.KbdInteractiveAuthentication = false;
		#settings.PermitRootLogin = "yes";
	};

  # required for Zoom screen sharing
  xdg.portal = {
    enable = true;
    extraPortals = [pkgs.xdg-desktop-portal pkgs.kdePackages.xdg-desktop-portal-kde];
  };

  # Enable CUPS to print documents.
  services.printing.enable = true;
  services.avahi.enable = true;
  services.avahi.nssmdns4 = true; # For network printer discovery

  # Add the Brother drivers
  services.printing.drivers = [
    brotherPkgs.mfcj995dwlpr
    brotherPkgs.mfcj995dwcupswrapper
  ];

  # Brother driver binaries have hardcoded /opt/brother paths - create symlinks
  systemd.tmpfiles.rules = [
    # Printer driver symlinks
    "d /opt/brother/Printers/mfcj995dw 0755 root root -"
    "L+ /opt/brother/Printers/mfcj995dw/inf - - - - ${brotherPkgs.mfcj995dwlpr}/opt/brother/Printers/mfcj995dw/inf"
    "L+ /opt/brother/Printers/mfcj995dw/lpd - - - - ${brotherPkgs.mfcj995dwlpr}/opt/brother/Printers/mfcj995dw/lpd"
    # Scanner driver symlinks (brscan4)
    "d /opt/brother/scanner 0755 root root -"
    "L+ /opt/brother/scanner/brscan4 - - - - ${brotherPkgs.brscan4}/opt/brother/scanner/brscan4"
    # Scanner config directory - library looks in /etc/opt/... for these
    "d /etc/opt/brother/scanner/brscan4 0755 root root -"
    "L+ /etc/opt/brother/scanner/brscan4/models4 - - - - ${brotherPkgs.brscan4}/opt/brother/scanner/brscan4/models4"
    "L+ /etc/opt/brother/scanner/brscan4/Brsane4.ini - - - - ${brotherPkgs.brscan4}/opt/brother/scanner/brscan4/Brsane4.ini"
  ];

  # Enable scanning - use our patched brscan4
  hardware.sane.enable = true;
  hardware.sane.extraBackends = [ brotherPkgs.brscan4 ];

  # Anki sync server (accessible via Tailscale)
  services.anki-sync-server = {
    enable = true;
    address = "0.0.0.0";
    port = 27701;
    users = [
      {
        username = "miscguy";
        passwordFile = "/etc/anki-sync-password";
      }
    ];
  };

  services.postgresql = {
    enable = true;
    authentication = pkgs.lib.mkForce ''
    # Generated file; do not edit!
    # TYPE  DATABASE        USER            ADDRESS                 METHOD
    local   all             all                                     trust
    host    all             all             127.0.0.1/32            trust
    host    all             all             ::1/128                 trust
    '';
  };
  services.onedrive.enable = true;
  
  services.xserver = {
    # Configure keymap in X11
    xkb.layout = "us";
    xkb.variant = "";
    # Enable the X11 windowing system.
    enable = true;
    # Enable DisplayLink
    videoDrivers = [ "displaylink" "modesetting" ];
    
    # DisplayLink configuration
    displayManager.setupCommands = ''
      ${pkgs.xrandr}/bin/xrandr --setprovideroutputsource 1 0
      ${pkgs.xrandr}/bin/xrandr --setprovideroutputsource 2 0
    '';
  };
  # Enable the GNOME Desktop Environment.
  services.desktopManager.gnome.enable = true;
  services.displayManager = {
    gdm.enable = true;
    # Default to Wayland, but X11 remains available as fallback
    defaultSession = "gnome";
  };


  # DisplayLink configuration
  systemd.services.dlm.wantedBy = [ "multi-user.target" ];
  nixpkgs.config.displaylink = {
    enable = true;
  };
  # DisplayLink kernel modules
  # boot.kernelModules = [ "evdi" ];
  # boot.extraModulePackages = with config.boot.kernelPackages; [ evdi ];

  # Waydroid configuration
  virtualisation.waydroid.enable = true;
  # Kernel 6.18 ships without CONFIG_NETFILTER_XTABLES_LEGACY, so the
  # iptables-legacy that waydroid-net.sh prefers can't load ip_tables and the
  # container never starts. Point it at the nft-backed iptables instead.
  virtualisation.waydroid.package = pkgs.waydroid.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace data/scripts/waydroid-net.sh \
        --replace-fail 'iptables-legacy' 'iptables-nft' \
        --replace-fail 'ip6tables-legacy' 'ip6tables-nft'
    '';
  });

  # Enable binder kernel module required by Waydroid
  boot.kernelModules = [ "binder_linux" "ashmem_linux" "usblp" ];
  boot.extraModulePackages = with config.boot.kernelPackages; [ ];
  
  # Add kernel parameters for Waydroid
  boot.kernelParams = [ "psi=1" ];

  # Remote desktop: GNOME-native RDP (works on Wayland). Connect with Remmina
  # over Tailscale. Enable "Desktop Sharing" once in
  # Settings -> System -> Remote Desktop while physically at the machine.
  # NOTE: xrdp intentionally disabled - it collides with gnome-remote-desktop
  # on TCP 3389 (only one can bind the RDP port). RDP is exposed only on the
  # tailscale0 interface via networking.firewall.trustedInterfaces below.
  services.gnome.gnome-remote-desktop.enable = true;
  # Headless "Remote Login": enable the SYSTEM grd daemon (fresh GDM session over
  # RDP, no console login needed). The gnome-remote-desktop module ships this
  # system unit but leaves it disabled; NixOS won't let `grdctl --system rdp
  # enable` create the enable symlink (/etc is read-only), so enable it here.
  # One-time imperative setup (persists in /var/lib/gnome-remote-desktop, so it
  # survives rebuilds):
  #   sudo grdctl --system rdp set-tls-cert/-key <paths in that dir>
  #   sudo grdctl --system rdp set-credentials   # gateway user+pass for GDM greeter
  #   sudo grdctl --system rdp enable            # after this rebuild makes it work
  systemd.services.gnome-remote-desktop.wantedBy = [ "graphical.target" ];
  # Disable the GNOME3/GDM auto-suspend feature that cannot be disabled in GUI!
  # If no user is logged in, the machine will power down after 20 minutes.
  systemd.targets.sleep.enable = false;
  systemd.targets.suspend.enable = false;
  systemd.targets.hibernate.enable = false;
  systemd.targets.hybrid-sleep.enable = false;  

	# services.ollama = {
	# 	enable = true;
	# 	# Optional: load models on startup
    # loadModels = [ "deepseek-r1" "llama2-uncensored" ];
    # acceleration = "cuda";
  # };
  # services.open-webui.enable = true;

  # hardware.nvidia = {
    # package = config.boot.kernelPackages.nvidiaPackages.stable;
    # open = true;
    # modesetting.enable = true;
  # };

  # networking.extraHosts =
  #   ''
  #     172.17.0.2 mssql1
  #   '';

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # Udev rules for DisplayLink devices
  services.udev.extraRules = ''
    # DisplayLink USB devices
    SUBSYSTEM=="usb", ATTR{idVendor}=="17e9", MODE="0666"
    KERNEL=="card[0-9]*", SUBSYSTEM=="drm", ATTRS{vendor}=="0x17e9", TAG+="seat", TAG+="master-of-seat"
    # Brother MFC-J995DW - scanner access for users in scanner group
    SUBSYSTEM=="usb", ATTR{idVendor}=="04f9", MODE="0666", GROUP="scanner"
  '';

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.05"; # Did you read the comment?
}
