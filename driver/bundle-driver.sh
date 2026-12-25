#!/bin/bash
# Legt den fertigen Treiber ohne feste Pfade nach $2 (Aufbau wie in der App). Aufruf: buendeln.sh <Arbeitsordner> <Ziel>
set -e; O=$1/out; N=/opt/scanner-p-208ii; Q=$1/stage$N; S=$1/src; D=$2
mkdir -p "$D/bin" "$D/lib/sane" "$D/etc/sane.d" "$D/licenses"
cp $Q/bin/scanimage "$D/bin/"; cp -L $Q/lib/libsane.1.dylib $O/lib/{libusb-1.0.0,libpng16.16,libjpeg.8}.dylib "$D/lib/"; cp -L $Q/lib/sane/libsane-canon_dr.1.so "$D/lib/sane/"
echo canon_dr > "$D/etc/sane.d/dll.conf"; cp $Q/etc/sane.d/canon_dr.conf "$D/etc/sane.d/"
for f in COPYING LICENSE README; do cp $S/sane/$f "$D/licenses/sane-backends-$f"; done
cp $S/usb/COPYING "$D/licenses/libusb-COPYING"; cp $S/png/LICENSE "$D/licenses/libpng-LICENSE"
cp $S/jpeg/LICENSE.md "$D/licenses/jpeg-turbo-LICENSE.md"; cp $S/jpeg/README.ijg "$D/licenses/jpeg-turbo-README.ijg"
for f in "$D"/bin/* "$D"/lib/*.dylib "$D"/lib/sane/*; do
  case "$f" in */bin/*) r=@executable_path/../lib;; */lib/sane/*) r=@loader_path/..;; *) r=@loader_path;; esac
  chmod u+w "$f"; strip -x "$f" 2>/dev/null || true
  case "$f" in */bin/*) ;; *) install_name_tool -id "@rpath/$(basename "$f")" "$f" 2>/dev/null;; esac
  otool -L "$f" | awk '/^\t/{print $1}' | grep -E "^($O|$N|@rpath)/" | while read l; do [ "$(basename "$l")" = "$(basename "$f")" ] || install_name_tool -change "$l" "$r/$(basename "$l")" "$f" 2>/dev/null; done
  otool -l "$f" | awk '/LC_RPATH/{f=1} f&&/ path /{print $2;f=0}' | while read p; do install_name_tool -delete_rpath "$p" "$f" 2>/dev/null; done
  codesign --force --sign - "$f" 2>/dev/null
done
