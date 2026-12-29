#!/usr/bin/env bash
# Light checks of the Config Editor Fullpage card (WOOW pipeline component-updates/396, Q604). Needs node and
# python3 with PyYAML. Run from the repository root: .github/ci/lint.sh
set -uo pipefail
status=0
fail() { echo "::error title=lint::$*"; status=1; }

# 1. JavaScript syntax: the card HACS installs, its copy in the test HA config, and the Playwright scripts.
n=0
while IFS= read -r -d '' f; do
  n=$((n + 1)); node --check "$f" || fail "$f: JavaScript syntax error"
done < <(git ls-files -z '*.js')
echo "node --check: ${n} file(s)"

# 2. HACS metadata: hacs.json parses and its filename is the card at the repository root.
python3 - <<'PY' || status=1
import json, pathlib, sys
hacs = json.loads(pathlib.Path('hacs.json').read_text(encoding='utf-8'))
for key in ('name', 'filename'):
    if not hacs.get(key):
        print(f'::error title=lint::hacs.json has no {key}'); sys.exit(1)
if not pathlib.Path(hacs['filename']).is_file():
    print(f"::error title=lint::hacs.json filename {hacs['filename']} is not in the repository root"); sys.exit(1)
print(f"hacs.json: {hacs['name']} -> {hacs['filename']}")
PY

# 3. The test HA config's copy of the card should be the card itself (a warning: it is only a test fixture).
if ! cmp -s config-editor-fullpage.js test-ha/config/www/config-editor-fullpage.js; then
  echo "::warning title=lint::test-ha/config/www/config-editor-fullpage.js differs from config-editor-fullpage.js"
fi

# 4. The test HA config: every JSON file parses, every YAML file parses (HA tags such as !include and !secret are
#    accepted as tags), and the bundled custom component's Python compiles.
python3 - <<'PY' || status=1
import json, pathlib, subprocess, sys, yaml

class Loader(yaml.SafeLoader):
    pass
Loader.add_multi_constructor('!', lambda loader, suffix, node: None)
files = subprocess.check_output(['git', 'ls-files', '-z', 'test-ha']).decode().split('\0')
bad = 0; counts = {'json': 0, 'yaml': 0, 'py': 0}
for name in filter(None, files):
    p = pathlib.Path(name)
    try:
        if p.suffix == '.json' or p.name.startswith('lovelace.'):
            json.loads(p.read_text(encoding='utf-8')); counts['json'] += 1
        elif p.suffix in ('.yaml', '.yml'):
            yaml.load(p.read_text(encoding='utf-8'), Loader=Loader); counts['yaml'] += 1
        elif p.suffix == '.py':
            compile(p.read_text(encoding='utf-8'), name, 'exec'); counts['py'] += 1
    except Exception as e:
        bad += 1; print(f'::error file={name},title=lint::{type(e).__name__}: {e}')
print(f"test-ha: {counts['json']} JSON, {counts['yaml']} YAML, {counts['py']} Python file(s), {bad} problem(s)")
sys.exit(1 if bad else 0)
PY
exit "${status}"
