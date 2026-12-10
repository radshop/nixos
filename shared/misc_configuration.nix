{
# Automatic Garbage Collection
nix.gc = {
					automatic = true;
					dates = "weekly";
					options = "--delete-older-than 100d";
			};

	# system.autoUpgrade removed 2026-12-10: it was channel-based and failed
	# nightly on these flake systems ("nixos-config not found"). Updates are
	# done via ./rebuild-flake --full instead.
}
