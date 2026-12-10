#!/usr/bin/env bash
#
# QC fixture for the NerdMiner support serial: the six factory MAC bytes
# AA:BB:CC:DD:EE:FF must derive to BZ-NMV2-17226B1F68AEBACD, and the cases
# the spec rules out -- hashing the formatted string, reversed bytes, a
# short buffer, something that is not a MAC -- must not produce it.
#
# The real module is exercised, never a copy of the arithmetic: read
# straight from source where node can strip types (node >= 22.6), else
# compiled with the project's own tsc. Neither available is a failure and
# not a skip either: a fixture that cannot run is a fixture nobody ran.
#
# Usage:   ./scripts/support-serial-fixture.sh
#
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
cd "$SRC"

TEST_BODY='
import assert from "node:assert";
const mod = await import(process.argv[1]);
const { deriveSupportSerial, macStringToBytes, QC_FIXTURE_SERIAL } = mod;
const EXPECTED = "BZ-NMV2-17226B1F68AEBACD";

assert.strictEqual(QC_FIXTURE_SERIAL, EXPECTED, "the QC constant moved");
assert.strictEqual(
  deriveSupportSerial(macStringToBytes("AA:BB:CC:DD:EE:FF")),
  EXPECTED,
  "the fixture MAC must derive to the fixture serial",
);
assert.strictEqual(
  deriveSupportSerial(new Uint8Array([0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff])),
  EXPECTED,
  "the raw six bytes must derive to the fixture serial",
);
assert.match(
  deriveSupportSerial(macStringToBytes("11:22:33:44:55:66")),
  /^BZ-NMV2-[0-9A-F]{16}$/,
  "any other board still gets the serial shape",
);

// What it must never be: the formatted string hashed, the bytes reversed,
// a short buffer, or something that is not a MAC at all.
assert.throws(
  () => deriveSupportSerial(new TextEncoder().encode("AA:BB:CC:DD:EE:FF")),
  "the formatted string is not what gets hashed",
);
assert.notStrictEqual(
  deriveSupportSerial(new Uint8Array([0xff, 0xee, 0xdd, 0xcc, 0xbb, 0xaa])),
  EXPECTED,
  "reversed bytes must not land on the fixture serial",
);
assert.throws(() => deriveSupportSerial(new Uint8Array([1, 2, 3])));
assert.throws(() => macStringToBytes("not-a-mac"));

console.log("support serial fixture: PASS");
'

# Preferred path: the TypeScript itself, types stripped by node.
if node --experimental-strip-types -e '1' 2>/dev/null; then
  SPEC="file://$SRC/src/lib/bitzy/supportSerial.ts"
  node --experimental-strip-types --input-type=module -e "$TEST_BODY" "$SPEC"
  exit $?
fi

# CI's node (20) cannot strip types: compile the module with the
# project's own tsc and run the same assertions against the output.
TSC="$SRC/node_modules/.bin/tsc"
if [[ ! -x "$TSC" ]]; then
  echo "support serial fixture: cannot run -- node cannot strip types" >&2
  echo "  (node >= 22.6 required) and $TSC is missing (run npm ci)." >&2
  exit 1
fi
OUT="$(mktemp -d "${TMPDIR:-/tmp}/support-serial.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT
"$TSC" src/lib/bitzy/supportSerial.ts \
  --outDir "$OUT" --module esnext --target es2020 --strict --skipLibCheck
mv "$OUT/supportSerial.js" "$OUT/supportSerial.mjs"
node --input-type=module -e "$TEST_BODY" "file://$OUT/supportSerial.mjs"
