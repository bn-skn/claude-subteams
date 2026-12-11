#!/usr/bin/env bash
# test-check-plan.sh — check-plan.sh on the project roadmap (living-plan §7):
# absent → OK, template stub → FAIL, populated → PASS, item without status → FAIL.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CP="$DIR/scripts/check-plan.sh"
T=$(mktemp -d) && [ -d "$T" ] || { echo "mktemp failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
FAILS=0
check() { # name expected-rc
  bash "$CP" "$T/p" >/dev/null 2>&1; local rc=$?
  if [ "$rc" -eq "$2" ]; then echo "PASS $1"; else echo "FAIL $1 (rc=$rc, want $2)"; FAILS=$((FAILS+1)); fi
}
mkdir -p "$T/p/docs"
check "no roadmap → ok" 0
printf '# Roadmap\n\n- [ ] our own free-form plan\n' > "$T/p/docs/ROADMAP.md"
check "free-form roadmap without the subteams marker → left alone" 0
cp "$DIR/templates/ROADMAP.md" "$T/p/docs/ROADMAP.md"
check "template sentinel → fail" 1
sed -i.bak '/STATUS: TEMPLATE/d' "$T/p/docs/ROADMAP.md"
check "populated template → pass" 0
cp "$T/p/docs/ROADMAP.md" "$T/good.md"
echo "- [ ] item with no status token" >> "$T/p/docs/ROADMAP.md"
check "item without status → fail" 1
cp "$T/good.md" "$T/p/docs/ROADMAP.md"; echo "- [ ] item — TODOISH" >> "$T/p/docs/ROADMAP.md"
check "status word without a token boundary → fail" 1
cp "$T/good.md" "$T/p/docs/ROADMAP.md"; echo "- [x] item — TODO" >> "$T/p/docs/ROADMAP.md"
check "checked item not DONE → fail" 1
cp "$T/good.md" "$T/p/docs/ROADMAP.md"; sed -i.bak '/^|/d' "$T/p/docs/ROADMAP.md"
check "Rollup heading without a table → fail" 1
[ "$FAILS" -eq 0 ] && { echo "ALL PASS"; exit 0; }
echo "$FAILS FAILED"; exit 1
