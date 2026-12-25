#!/bin/bash
# Baut SANE (nur canon_dr) samt libusb, libpng, libjpeg-turbo fuer macOS 14, Apple-Chip. Aufruf: bauen.sh <Arbeitsordner mit src/>
W=$1; O=$W/out
export MACOSX_DEPLOYMENT_TARGET=14.0 PKG_CONFIG=/opt/homebrew/bin/pkg-config PKG_CONFIG_LIBDIR=$O/lib/pkgconfig
export PATH=/usr/bin:/bin:/usr/sbin:/sbin CFLAGS="-O2 -arch arm64 -mmacosx-version-min=14.0 -Werror=unguarded-availability-new" LDFLAGS="-arch arm64 -mmacosx-version-min=14.0 -Wl,-headerpad_max_install_names"
( cd $W/src/usb && ac_cv_func_pipe2=no ./configure --prefix=$O --disable-static && make -j4 && make install ) > $W/usb.log 2>&1 && echo usb ok || echo usb FEHLER &
( cd $W/src/png && ./configure --prefix=$O --disable-static && make -j4 && make install ) > $W/png.log 2>&1 && echo png ok || echo png FEHLER &
( cd $W/src/jpeg && /opt/homebrew/bin/cmake -S . -B b -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$O -DCMAKE_INSTALL_LIBDIR=lib -DWITH_JPEG8=1 -DWITH_TURBOJPEG=0 -DENABLE_STATIC=0 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_INSTALL_NAME_DIR=$O/lib && /opt/homebrew/bin/cmake --build b -j4 && /opt/homebrew/bin/cmake --install b ) > $W/jpeg.log 2>&1 && echo jpeg ok || echo jpeg FEHLER &
wait
# neutraler Pfad im Programm (gibt es auf keinem Mac, nur root koennte ihn anlegen), installiert wird nach $W/stage
N=/opt/scanner-p-208ii
cd $W/src/sane && { make distclean > /dev/null 2>&1; true; } && CPPFLAGS="-I$O/include" LDFLAGS="$LDFLAGS -L$O/lib" BACKENDS=canon_dr PRELOADABLE_BACKENDS= ac_cv_func_pipe2=no ac_cv_func_strchrnul=no ./configure --prefix=$N --enable-local-backends --without-gphoto2 --without-snmp --without-avahi --without-libcurl --without-poppler-glib --without-v4l --with-usb=yes --disable-nls --disable-static > $W/sane-conf.log 2>&1 && make -j6 > $W/sane.log 2>&1 && make install DESTDIR=$W/stage >> $W/sane.log 2>&1 && echo sane ok || echo sane FEHLER
