Name: dianmo
Version: 0.2.15
Release: 0.2.linux
Summary: Standalone Dianmo Chinese touch keyboard
License: GPL-3.0-only
URL: https://github.com/yzfly/dianmo
AutoReqProv: no
Requires: gtk3 >= 3.24, at-spi2-core >= 2.46, glib2 >= 2.68, glibc >= 2.34
Recommends: gtk-layer-shell
%global __os_install_post %{nil}
%global _build_id_links none
%description
Touch keyboard with offline pinyin, nine-key input and a local scratchpad.
%install
mkdir -p "%{buildroot}"
cp -a "$DIANMO_APPDIR/usr" "%{buildroot}/"
%files
/usr/bin/dianmo
/usr/libexec/dianmo-app
/usr/share/doc/dianmo
/usr/share/applications/io.yzfly.Dianmo.Keyboard.desktop
/usr/share/pixmaps/io.yzfly.Dianmo.Keyboard.png
