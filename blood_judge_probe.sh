#!/usr/bin/env bash
# Sandbox judge probe for blood_qr (Blood 0.0.27).
set -euo pipefail
export PATH="/root/.blood/bin:/usr/local/bin:/usr/bin:/bin"

CACHE="$TMPDIR/blood-cache"
mkdir -p -m 700 "$CACHE"
export BLOOD_CACHE_DIR="$CACHE"
export BLOOD_NO_VERDICT_CACHE=1

PKG_FILE=$(find . -name package.blood -type f -print -quit)
[ -n "$PKG_FILE" ]
SRC=$(cd "$(dirname "$PKG_FILE")" && pwd)

for f in README.md LICENSE AGENTS.md .gitignore lib.blood lib_tests.blood REVIEW-minimax.md REVIEW-minimax-r2.md REVIEW-minimax-final.md package.blood; do
  [ -s "$SRC/$f" ]
done

RUN="$TMPDIR/pkg-run"
rm -rf "$RUN"
mkdir -p "$RUN"
cp "$SRC"/*.blood "$SRC/README.md" "$SRC/LICENSE" "$SRC/AGENTS.md" "$SRC/REVIEW-minimax-final.md" "$RUN/"
cd "$RUN"

echo "=== manifest, document and review-hash checks ==="
grep -q 'name: "blood_qr"' package.blood
grep -q 'version: "0.2.0"' package.blood
grep -q "pre-alpha, unaudited" README.md
grep -q "MIT License" LICENSE
grep -q "VERDICT: NO_BLOCKERS" REVIEW-minimax-final.md
for f in package.blood lib.blood lib_tests.blood README.md; do
  want=$(grep -F -- "- \`$f\` sha256 \`" REVIEW-minimax-final.md | head -n 1 | sed -E 's/.*sha256 `([0-9a-f]{64})`.*/\1/')
  got=$(sha256sum "$f" | cut -d' ' -f1)
  echo "$f: reviewed=$want actual=$got"
  [ -n "$want" ] && [ "$want" = "$got" ]
done

echo "=== blood --version / check / lint / fresh test ==="
VER=$(blood --version)
echo "$VER"
echo "$VER" | grep -q 'blood 0.0.27'
blood check
blood lint | tee "$TMPDIR/lint.log"
grep -q "ok: 0 lint findings" "$TMPDIR/lint.log"
blood test | tee "$TMPDIR/test.log"

echo "=== independent count assertions ==="
SUM=$(grep -E 'passed=[0-9]+' "$TMPDIR/test.log" | tail -n 1)
echo "summary: $SUM"
for field in failed skipped refused; do
  val=$(echo "$SUM" | grep -oE "${field}=[0-9]+" | tail -n 1 | cut -d= -f2)
  [ "$val" = "0" ]
done
EX=$(echo "$SUM" | grep -oE 'executed=[0-9]+' | tail -n 1 | cut -d= -f2)
PA=$(echo "$SUM" | grep -oE 'passed=[0-9]+' | tail -n 1 | cut -d= -f2)
DECL=$(grep -c '^test "' lib_tests.blood)
RE_README=$(grep -oE 'executed=[0-9]+' README.md | head -n 1 | cut -d= -f2)
EXPECTED=42
echo "expected=$EXPECTED executed=$EX passed=$PA declared=$DECL readme=$RE_README"
[ "$EX" = "$EXPECTED" ]
[ "$PA" = "$EX" ]
[ "$DECL" = "$EX" ]
[ "$RE_README" = "$EX" ]
echo "blood_judge_probe OK"
