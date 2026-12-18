#!/usr/bin/env bash
# Package the explicit voice build for RPM desktops. Model is shared across CPUs.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-1797465600}
work=$(mktemp -d "$PWD/target/voice-rpm.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
case ${1:-$(dpkg --print-architecture)} in
    amd64) cpu=x86_64; name=dianmo-qwen; arch=amd64 ;;
    arm64) cpu=aarch64; name=dianmo-qwen; arch=arm64 ;;
    model) cpu=noarch; name=dianmo-qwen-model; arch=all ;;
    *) echo "usage: $0 [amd64|arm64|model]" >&2; exit 2 ;;
esac
export DIANMO_APPDIR=$work/payload
dpkg-deb -x "dist/linux/${name}_$arch.deb" "$DIANMO_APPDIR"
rpmbuild --quiet -bb --target "$cpu" --define "_topdir $work" --define "_binary_payload w1.gzdio" \
    --define 'use_source_date_epoch_as_buildtime 1' --define 'clamp_mtime_to_source_date_epoch 1' \
    --define '_buildhost dianmo' --define "component $name" linux/dictation.spec
mv "$work/RPMS/$cpu/"*.rpm dist/linux/
