#!/usr/bin/env bash
# Repackage the tested standalone .deb payload. No IBus or speech assets.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
arch=${ARCH:-$(dpkg --print-architecture)}
case $arch in
    amd64)
        cpu=x86_64; asset=657374641
        digest=617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46 ;;
    arm64)
        cpu=aarch64; asset=657373827
        digest=9a72a744d221576c9347ec074243acc5c3c7568896b12714e0e82e9f0bf47900 ;;
    *) exit 2 ;;
esac
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-1797465600}
out=$PWD/dist/linux
cache=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
mkdir -p "$cache" target
work=$(mktemp -d "$PWD/target/formats.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
app=$work/AppDir
dpkg-deb -x "$out/dianmo_$arch.deb" "$app"
export DIANMO_APPDIR=$app
rpmbuild --quiet -bb --target "$cpu" --define "_topdir $work" \
    --define 'use_source_date_epoch_as_buildtime 1' --define 'clamp_mtime_to_source_date_epoch 1' \
    --define '_buildhost dianmo' linux/dianmo.spec
mv "$work/RPMS/$cpu/"*.rpm "$out/"

runtime="$cache/runtime-$cpu"
if ! echo "$digest  $runtime" | sha256sum -c --status; then
    curl -fsSL --retry 2 -H 'Accept: application/octet-stream' \
        "https://api.github.com/repos/AppImage/type2-runtime/releases/assets/$asset" -o "$work/runtime" ||
    curl -fsSL --retry 2 "https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-$cpu" -o "$work/runtime"
    echo "$digest  $work/runtime" | sha256sum -c -
    mv "$work/runtime" "$runtime"
fi
cp "$app"/usr/share/applications/*.desktop "$app/"
cp "$app"/usr/share/pixmaps/*.png "$app/"
ln -s io.yzfly.Dianmo.Keyboard.png "$app/.DirIcon"
ln -s usr/libexec/dianmo-app/dianmo "$app/AppRun"
image="Dianmo-$cpu.AppImage"
env -u SOURCE_DATE_EPOCH mksquashfs "$app" "$work/root.sqfs" -noappend -all-root -no-xattrs \
    -processors 2 -comp gzip -mkfs-time "$SOURCE_DATE_EPOCH" -all-time "$SOURCE_DATE_EPOCH" -quiet -no-progress
cat "$runtime" "$work/root.sqfs" > "$work/$image"
chmod 755 "$work/$image"
mv "$work/$image" "$out/"
