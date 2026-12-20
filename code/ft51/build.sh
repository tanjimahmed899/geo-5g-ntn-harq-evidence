#!/bin/bash
set -euo pipefail
K=$(cd "$(dirname "$0")" && pwd)
L=$HOME/harq_research
cd "$L/openairinterface5g"
B=$PWD/cmake_targets/ran_build/build
S=openair2/LAYER2/NR_MAC_gNB/gNB_scheduler_ulsch.c
test "$(git rev-parse HEAD)" = 2b69bde6aeafe892cda1531a0f0cbba2e37792cd
echo "659aaedb96aa51f3f2d69ca89116144313344cbc75d880ba08aef83a07fd18b1  $S" | sha256sum -c -
exec 8>"$L/ft.lock"
flock -n 8
if pgrep -x nr-softmodem || pgrep -x nr-uesoftmodem; then exit 1; fi
git apply --check "$K/fixed.patch"
D=$(mktemp -d "$L/backup/ft.XXXXXXXX")
echo "Recovery folder $D"
cp -p "$S" "$B/nr-softmodem" "$D/"
restore() {
 cp -p "$D/gNB_scheduler_ulsch.c" "$S"
 touch "$S"
 cp "$D/nr-softmodem" "$B/nr-softmodem"
 cmp "$D/nr-softmodem" "$B/nr-softmodem"
 echo NATIVE_RESTORED
}
trap restore EXIT
git apply "$K/fixed.patch"
cmake --build "$B" --parallel 2 --target nr-softmodem > "$D/build.log" 2>&1 || { tail -45 "$D/build.log"; exit 1; }
grep -aq FT_GRANT "$B/nr-softmodem"
mkdir -p "$L/ft_bin"
cp -L "$B"/{nr-softmodem,nr-uesoftmodem,*.so*} "$L/ft_bin/"
trap - EXIT
restore
sha256sum "$L/ft_bin/nr-softmodem"
echo FT_BUILD_OK
