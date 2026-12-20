#!/bin/bash
set -euo pipefail

# Review copy: the original local test-host IP is deliberately not embedded.
: "${HARQ_CORE_IP:?Export HARQ_CORE_IP before running this script}"
K=$(cd "$(dirname "$0")" && pwd)
L=$HOME/harq_research
exec 8>"$L/ft.lock"
flock -n 8
export OAI_FT=${1:?native or MCS,5,bytes}
[[ $OAI_FT == native || $OAI_FT =~ ^[0-9],5,[0-9]+$ ]]
[[ $2 == 16 || $2 == 32 ]]
test -x "$L/ft_bin/nr-softmodem"
sudo -v
for c in mysql oai-nrf oai-amf oai-smf oai-upf oai-ausf oai-udm oai-udr oai-ext-dn; do
 [[ $(sudo docker inspect -f '{{.State.Health.Status}}' "$c") == healthy ]] || { echo "Unhealthy $c"; exit 1; }
done
if [[ -n $(ss -H -ltn 'sport = :9090') ]] || nc -z -w2 "${HARQ_CORE_IP:?required}" 5202; then echo PORT_BUSY; exit 1; fi
export FT_POINTER=$(mktemp "$L/backup/ft_run.XXXXXX")
status=0
bash "$K/runner.sh" "$2" -6.25 35K auto 238.74 2>&1 | tee "$FT_POINTER.log" || status=$?
R=$(cat "$FT_POINTER")
test -d "$R"
echo "Directory $R"
if ((status)) || ! grep -qx OUTCOME=COMPLETE "$R/outcome.txt"; then
 grep -E 'FT_RB|FT_TBS|FT_INVALID|fatal|Error|Assert|failed' "$R/gnb.log" | tail -12 || true
 tail -6 "$R/ue.log" || true
 exit 1
fi
python3 "$K/check.py" "$R" "$OAI_FT" "$2"
