{ lib, stdenv, dpkg, makeWrapper, patchelf, coreutils, udev, glibc, avahi, libusb1 }:

stdenv.mkDerivation rec {
  pname = "brscan4";
  version = "0.4.11-1";

  src = ./brscan4-0.4.11-1.amd64.deb;

  nativeBuildInputs = [ dpkg makeWrapper patchelf ];

  unpackPhase = ''
    dpkg-deb -x $src $out
  '';

  installPhase = ''
    # Debug output
    echo "=== Contents of extracted package ==="
    find $out -type f | head -30

    mkdir -p $out/etc/sane.d/dll.d
    mkdir -p $out/lib/udev/rules.d
    mkdir -p $out/lib/sane

    # Create SANE configuration to load brother4 backend
    echo "brother4" > $out/etc/sane.d/dll.d/brother4.conf

    BRSCAN_DIR="$out/opt/brother/scanner/brscan4"

    # Copy network configuration if available
    if [ -f "$BRSCAN_DIR/brsanenetdevice4.cfg" ]; then
      cp -v "$BRSCAN_DIR/brsanenetdevice4.cfg" $out/etc/sane.d/
    fi

    # The SANE library is in /usr/lib64/sane/ in the deb package
    # The symlinks in the deb are absolute and broken, so we need to fix them
    SANE_LIB_DIR="$out/usr/lib64/sane"

    if [ -d "$SANE_LIB_DIR" ]; then
      echo "Found SANE library directory: $SANE_LIB_DIR"

      # Find the actual .so file (not symlinks)
      ACTUAL_LIB=$(find "$SANE_LIB_DIR" -name "libsane-brother4.so.*" -type f | head -1)

      if [ -n "$ACTUAL_LIB" ]; then
        echo "Found actual library: $ACTUAL_LIB"
        LIBNAME=$(basename "$ACTUAL_LIB")

        # Copy the actual library to our lib/sane directory
        cp -v "$ACTUAL_LIB" "$out/lib/sane/$LIBNAME"

        # Create the necessary symlinks with correct relative paths
        # libsane-brother4.so.1 -> libsane-brother4.so.1.0.7
        # libsane-brother4.so -> libsane-brother4.so.1
        ln -sfv "$LIBNAME" "$out/lib/sane/libsane-brother4.so.1"
        ln -sfv "libsane-brother4.so.1" "$out/lib/sane/libsane-brother4.so"
      else
        echo "Error: Could not find libsane-brother4.so library"
        find "$SANE_LIB_DIR" -type f -o -type l
        exit 1
      fi
    else
      echo "Error: SANE library directory not found at $SANE_LIB_DIR"
      find $out -name "*.so*" -type f
      exit 1
    fi

    # Fix permissions on all binaries first
    chmod -R u+w $out

    # Build rpath with all needed libraries
    RPATH="${glibc}/lib:${stdenv.cc.cc.lib}/lib:${avahi}/lib:${libusb1}/lib"

    # Patch all ELF binaries in the brscan4 directory
    echo "=== Patching ELF binaries ==="
    for BINARY in "$BRSCAN_DIR/brsaneconfig4" "$BRSCAN_DIR/brscan_cnetconfig" "$BRSCAN_DIR/brscan_gnetconfig"; do
      if [ -f "$BINARY" ]; then
        echo "Patching: $BINARY"
        patchelf --set-interpreter ${glibc}/lib/ld-linux-x86-64.so.2 "$BINARY" || echo "Failed to patch interpreter for $BINARY"
        patchelf --set-rpath "$RPATH" "$BINARY" || echo "Failed to patch rpath for $BINARY"
        chmod +x "$BINARY"
      fi
    done

    # Also patch the SANE library
    if [ -f "$out/lib/sane/libsane-brother4.so.1.0.7" ]; then
      echo "Patching SANE library"
      patchelf --set-rpath "$RPATH" "$out/lib/sane/libsane-brother4.so.1.0.7" || true
    fi

    # Find and wrap the brsaneconfig utility
    BRSANECONFIG="$BRSCAN_DIR/brsaneconfig4"
    if [ -f "$BRSANECONFIG" ]; then
      echo "Found brsaneconfig: $BRSANECONFIG"
      chmod +x "$BRSANECONFIG"
      wrapProgram "$BRSANECONFIG" \
        --prefix PATH ":" ${lib.makeBinPath [ coreutils ]}

      # Create symlinks in bin for easy access
      mkdir -p $out/bin
      ln -sv "$BRSANECONFIG" $out/bin/brsaneconfig4
      ln -sv "$BRSCAN_DIR/brscan_cnetconfig" $out/bin/brscan_cnetconfig
      ln -sv "$BRSCAN_DIR/brscan_gnetconfig" $out/bin/brscan_gnetconfig
    fi

    # Print final configuration
    echo "=== Final SANE configuration ==="
    echo "Contents of $out/etc/sane.d/dll.d:"
    ls -la $out/etc/sane.d/dll.d/
    echo "Contents of $out/lib/sane:"
    ls -la $out/lib/sane/
  '';

  meta = with lib; {
    description = "Brother brscan4 SANE scanner driver (supports MFC-J995DW)";
    homepage = "https://support.brother.com/";
    license = licenses.unfree;
    platforms = platforms.linux;
    maintainers = [ ];
  };
}
