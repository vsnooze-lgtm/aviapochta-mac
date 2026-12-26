#!/bin/bash
set -euo pipefail
bin=${1:?Specify executable}
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export AVIAPOCHTA_TEST_DIR="$t/db"
"$bin" --export-data "$t/a.json" >/dev/null
"$bin" --import-data "$t/a.json" >/dev/null
"$bin" --export-data "$t/b.json" >/dev/null
python3 - "$t" <<'PY'
import json,sys,pathlib
root=pathlib.Path(sys.argv[1])
a,b,c=[json.loads((root/p).read_text()) for p in ['a.json','b.json','db/contacts.json']]
for k in ('senders','recipients'):
    assert len(c[k])==1 and c[k][0]['name'].startswith('Демо')
    assert a[k]==b[k]==c[k]
assert 'token' not in str(a).lower()
PY
"$bin" --export-pdf "$t/demo.pdf" >/dev/null
grep -aq '^%PDF-' "$t/demo.pdf"
rc=0
"$bin" --track INVALID >/dev/null || rc=$?
test "$rc" = 2
printf 'OK: synthetic contacts, backup roundtrip, PDF, invalid tracking number\n'
