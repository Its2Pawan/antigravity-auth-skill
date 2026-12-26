#!/usr/bin/env bash
# verify.sh — antigravity-auth skill + source module verification
# Checks: SKILL.md exists + frontmatter name, references/ files, source npm test.
# Usage: ./verify.sh [SOURCE_DIR]
#   SOURCE_DIR defaults to $ANTIGRAVITY_AUTH_SOURCE or
#   ~/workspace/your_files/antigravity-auth-system
# Exit 0 = all checks pass, 1 = at least one failure.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SKILL_MD="$SKILL_DIR/SKILL.md"
REF_DIR="$SKILL_DIR/references"
SOURCE_DIR="${1:-${ANTIGRAVITY_AUTH_SOURCE:-$HOME/workspace/your_files/antigravity-auth-system}}"

PASS=0
FAIL=0
ok()   { echo "PASS: $1"; PASS=$((PASS + 1)); }
bad()  { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }
warn() { echo "WARN: $1"; }

echo "== antigravity-auth verify =="
echo "skill_dir:  $SKILL_DIR"
echo "source_dir: $SOURCE_DIR"
echo

# --- 1. SKILL.md exists + frontmatter name ---
if [ -f "$SKILL_MD" ] && [ -s "$SKILL_MD" ]; then
  ok "SKILL.md exists and is non-empty ($SKILL_MD)"
  # Frontmatter = block between first '---' line and the next '---' line.
  FRONTMATTER="$(awk 'NR==1 && $0=="---" {in_fm=1; next} in_fm && $0=="---" {exit} in_fm {print}' "$SKILL_MD")"
  if [ -n "$FRONTMATTER" ]; then
    ok "SKILL.md has YAML frontmatter"
    NAME="$(printf '%s\n' "$FRONTMATTER" | sed -n 's/^[[:space:]]*name:[[:space:]]*//p' | head -n1 | tr -d '"'"'"' \r')"
    if [ -n "$NAME" ]; then
      ok "frontmatter name present: $NAME"
      [ "$NAME" = "antigravity-auth" ] || warn "frontmatter name is '$NAME', expected 'antigravity-auth'"
    else
      bad "frontmatter has no 'name:' field"
    fi
    printf '%s\n' "$FRONTMATTER" | grep -q '^[[:space:]]*description:' \
      && ok "frontmatter description present" \
      || warn "frontmatter has no 'description:' field"
  else
    bad "SKILL.md has no YAML frontmatter (must start with --- ... ---)"
  fi
else
  bad "SKILL.md missing or empty ($SKILL_MD)"
fi

# --- 2. references/ files ---
if [ -d "$REF_DIR" ]; then
  REF_COUNT="$(find "$REF_DIR" -type f | wc -l | tr -d ' ')"
  if [ "$REF_COUNT" -gt 0 ]; then
    ok "references/ exists with $REF_COUNT file(s)"
    while IFS= read -r f; do
      if [ -s "$f" ]; then
        echo "  - ${f#"$SKILL_DIR"/} ($(wc -c < "$f" | tr -d ' ') bytes)"
      else
        bad "reference file is empty: ${f#"$SKILL_DIR"/}"
      fi
    done <<EOF
$(find "$REF_DIR" -type f | sort)
EOF
  else
    bad "references/ exists but contains no files ($REF_DIR)"
  fi
else
  bad "references/ directory missing ($REF_DIR)"
fi

# --- 2b. Required references + code-system anchors + secret scan ---
for req in cli.md integration.md security.md code-system.md; do
  if [ -s "$REF_DIR/$req" ] && [ "$(wc -c < "$REF_DIR/$req")" -gt 500 ]; then
    ok "required reference present: references/$req"
  else
    bad "required reference missing/stub: references/$req"
  fi
done
grep -q 'references/code-system.md' "$SKILL_MD" \
  && ok "SKILL.md links references/code-system.md" \
  || bad "SKILL.md does not link references/code-system.md"
for anchor in codegen mock PKCE S256 state agy generateContent; do
  grep -qi "$anchor" "$REF_DIR/code-system.md" \
    && ok "code-system anchor: $anchor" \
    || bad "code-system missing anchor: $anchor"
done
if grep -RInE 'ya29\.|BEGIN [A-Z ]*PRIVATE KEY|GOCSPX-[A-Za-z0-9_-]{10,}' "$SKILL_DIR" --exclude=verify.sh >/dev/null 2>&1; then
  bad "possible secret pattern found in skill files"
else
  ok "no secret patterns in skill files"
fi
FENCES="$(grep -c '^```' "$REF_DIR/code-system.md" || true)"
[ $((FENCES % 2)) -eq 0 ] && ok "code-system code fences balanced ($FENCES)" || bad "code-system code fences unbalanced ($FENCES)"

# --- 3. Source module tests ---
if [ -f "$SOURCE_DIR/package.json" ]; then
  ok "source package.json exists ($SOURCE_DIR/package.json)"
  echo "-- running: npm test (in $SOURCE_DIR) --"
  TEST_OUT="$(cd "$SOURCE_DIR" && npm test 2>&1)"
  TEST_EXIT=$?
  printf '%s\n' "$TEST_OUT"
  echo "-- npm test exit: $TEST_EXIT --"
  # Node test runner summary lines, e.g. "ℹ pass 11" / "ℹ fail 0"
  T_PASS="$(printf '%s\n' "$TEST_OUT" | sed -n 's/.*pass[[:space:]]\{1,\}\([0-9]\{1,\}\).*/\1/p' | tail -n1)"
  T_FAIL="$(printf '%s\n' "$TEST_OUT" | sed -n 's/.*fail[[:space:]]\{1,\}\([0-9]\{1,\}\).*/\1/p' | tail -n1)"
  [ -n "$T_PASS" ] && echo "source tests: pass=${T_PASS} fail=${T_FAIL:-?}"
  if [ "$TEST_EXIT" -eq 0 ]; then
    ok "source module tests pass (npm test exit 0${T_PASS:+, $T_PASS passed})"
  else
    bad "source module tests FAILED (npm test exit $TEST_EXIT)"
  fi
else
  bad "source package.json missing ($SOURCE_DIR/package.json)"
fi

echo
echo "== summary: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
