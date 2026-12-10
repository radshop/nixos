{ lib, stdenv, dpkg, makeWrapper, patchelf, coreutils, ghostscript, gnugrep, gnused, which, a2ps, file, perl, pkgsi686Linux }:

stdenv.mkDerivation rec {
  pname = "mfcj995dwlpr";
  version = "1.0.5-0";

  src = ./mfcj995dwpdrv-1.0.5-0.i386.deb;

  nativeBuildInputs = [ dpkg makeWrapper patchelf ];

  # The Brother binary is 32-bit, needs 32-bit libraries
  buildInputs = [ perl pkgsi686Linux.glibc ];

  unpackPhase = ''
    dpkg-deb -x $src $out
  '';

  installPhase = ''
    # Fix permissions first - deb extracts with restrictive perms
    chmod -R u+w $out

    # Patch shebangs - Brother scripts use /usr/bin/perl which doesn't exist on NixOS
    # Target ALL files that might contain perl shebangs, not just executable ones
    find $out -type f \( -name "*.pl" -o -name "filter*" -o -name "br*" \) -exec sed -i 's|#! */usr/bin/perl|#!${perl}/bin/perl|g' {} \; 2>/dev/null || true
    find $out -type f -exec grep -l "^#!.*/usr/bin/perl" {} \; 2>/dev/null | xargs -r sed -i 's|#! */usr/bin/perl|#!${perl}/bin/perl|g' || true

    # List contents of extracted package
    echo "Contents of the extracted package:"
    find $out -type d | sort | head -20
    
    # Find the printer model directory
    PRINTER_MODEL="mfcj995dw"
    if [ ! -d "$out/opt/brother/Printers/$PRINTER_MODEL" ]; then
      # Try to find the actual directory
      PRINTER_DIR=$(find $out/opt/brother/Printers -mindepth 1 -maxdepth 1 -type d | head -1 || echo "")
      if [ -z "$PRINTER_DIR" ]; then
        echo "Error: Could not find printer directory in the .deb package"
        exit 1
      fi
      PRINTER_MODEL=$(basename "$PRINTER_DIR")
      echo "Found printer model directory: $PRINTER_MODEL"
    fi
    
    BASEDIR="$out/opt/brother/Printers/$PRINTER_MODEL"
    echo "Base directory: $BASEDIR"
    
    mkdir -p $out/lib/cups/filter/
    mkdir -p $out/share/cups/model/Brother/

    # Find and copy the PPD file - check multiple locations
    PPD_FILE=""
    if [ -d "$BASEDIR/cupswrapper" ]; then
      PPD_FILE=$(find "$BASEDIR/cupswrapper" -name "*.ppd" | head -1 || echo "")
    fi
    if [ -z "$PPD_FILE" ] && [ -d "$BASEDIR/inf" ]; then
      PPD_FILE=$(find "$BASEDIR/inf" -name "*.ppd" | head -1 || echo "")
    fi
    if [ -z "$PPD_FILE" ]; then
      PPD_FILE=$(find "$BASEDIR" -name "*.ppd" | head -1 || echo "")
    fi

    if [ -n "$PPD_FILE" ]; then
      echo "Found PPD file: $PPD_FILE"
      cp -v "$PPD_FILE" $out/share/cups/model/Brother/
    else
      echo "Warning: No PPD file found!"
      find $BASEDIR -type f | grep -i "ppd"
    fi
    
    # Find and link the filter
    FILTER_FILE=""
    if [ -d "$BASEDIR/lpd" ]; then
      FILTER_FILE=$(find "$BASEDIR/lpd" -name "filter*" | head -1 || echo "")
    fi
    if [ -z "$FILTER_FILE" ]; then
      FILTER_FILE=$(find "$BASEDIR" -name "filter*" | head -1 || echo "")
    fi

    if [ -n "$FILTER_FILE" ]; then
      echo "Found filter file: $FILTER_FILE"
      chmod +x "$FILTER_FILE"

      # Create a wrapper script that sets up PATH but preserves the original script's $0
      # The original Perl script uses realpath($0) to find its data files
      cat > $out/lib/cups/filter/brother_lpdwrapper_$PRINTER_MODEL <<WRAPPER
#!/bin/sh
export PATH="${lib.makeBinPath [ coreutils ghostscript gnugrep gnused which a2ps file perl ]}:\$PATH"
exec "$FILTER_FILE" "\$@"
WRAPPER
      chmod +x $out/lib/cups/filter/brother_lpdwrapper_$PRINTER_MODEL
      echo "Created wrapper: $out/lib/cups/filter/brother_lpdwrapper_$PRINTER_MODEL"
    else
      echo "Warning: No filter file found!"
      find $BASEDIR -type f | grep -i "filter"
    fi

    # Patch the 32-bit ELF binary to use NixOS interpreter and libraries
    # The brmfcj995dwfilter is a 32-bit binary that needs 32-bit glibc and libstdc++
    BINARY="$BASEDIR/lpd/brmfcj995dwfilter"
    if [ -f "$BINARY" ]; then
      echo "Patching 32-bit binary: $BINARY"
      patchelf --set-interpreter ${pkgsi686Linux.glibc}/lib/ld-linux.so.2 "$BINARY"
      patchelf --set-rpath ${pkgsi686Linux.glibc}/lib:${pkgsi686Linux.stdenv.cc.cc.lib}/lib "$BINARY"
      echo "Binary patched successfully"
    fi
    
    # Make sure the filter is executable
    if [ -f "$out/lib/cups/filter/brother_lpdwrapper_$PRINTER_MODEL" ]; then
      chmod +x "$out/lib/cups/filter/brother_lpdwrapper_$PRINTER_MODEL"
    fi
    
    # Print the results for debugging
    echo "Contents of $out/lib/cups/filter:"
    ls -la $out/lib/cups/filter/ || echo "Directory empty or not found"
    echo "Contents of $out/share/cups/model/Brother:"
    ls -la $out/share/cups/model/Brother/ || echo "Directory empty or not found"
  '';

  meta = with lib; {
    description = "Brother MFC-J995DW CUPS driver";
    homepage = "https://support.brother.com/";
    license = licenses.unfree;
    platforms = platforms.linux;
    maintainers = [ ];
  };
}
