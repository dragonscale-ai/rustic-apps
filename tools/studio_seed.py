"""Builds Rustic Studio's seed blueprints from packed apps, or checks them.

Studio still seeds the apps listed in studio-seed.json from JSON files in
rustic-ui/electron-resources/rustic-seed/blueprints. Their source lives here;
this script keeps the two in step.

  python3 tools/studio_seed.py write <packages dir> <out dir>
  python3 tools/studio_seed.py check <packages dir> <Studio's blueprints dir>

The packages must come from `forge app pack` (locks aren't needed). Only the
standard library is used.
"""
import json
import os
import re
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIELDS = ('name', 'description', 'version', 'exposure', 'category_name', 'icon',
          'intro_msg', 'starter_prompts', 'commands', 'tags', 'spec')


def seed_files():
    with open(os.path.join(ROOT, 'studio-seed.json')) as f:
        return json.load(f)


def seed_version(version):
    """Studio's seed labels versions vN; the packages use N.0.0."""
    match = re.fullmatch(r'(\d+)\.0\.0', version)
    return f'v{match.group(1)}' if match else f'v{version}'


def package_blueprint(packages, app_id):
    names = [n for n in os.listdir(packages)
             if n.startswith(app_id + '-') and n.endswith('.rustic')
             and re.fullmatch(r'\d', n[len(app_id) + 1])]
    if len(names) != 1:
        raise SystemExit(f'expected one package for {app_id} in {packages}, found {len(names)}')
    with zipfile.ZipFile(os.path.join(packages, names[0])) as package:
        return json.loads(package.read('blueprint.json'))


def seed_blueprint(doc):
    seed = {key: doc[key] for key in FIELDS if doc.get(key) not in (None, '', [])}
    seed['version'] = seed_version(doc['version'])
    seed['spec'] = doc['spec']
    return seed


def normalised(blueprint):
    """Fields as Forge stores them: empty values dropped, exposure private by default."""
    out = {key: blueprint.get(key) for key in FIELDS if blueprint.get(key) not in (None, '', [])}
    out.setdefault('exposure', 'private')
    return out


def differences(a, b, path):
    if type(a) is not type(b):
        return [f'{path}: {type(a).__name__} here, {type(b).__name__} in Studio']
    if isinstance(a, dict):
        out = []
        for key in sorted(set(a) | set(b)):
            if key not in b:
                out.append(f'{path}.{key}: missing in Studio')
            elif key not in a:
                out.append(f'{path}.{key}: only in Studio')
            else:
                out += differences(a[key], b[key], f'{path}.{key}')
        return out
    if isinstance(a, list):
        if len(a) != len(b):
            return [f'{path}: {len(a)} items here, {len(b)} in Studio']
        out = []
        for i, (x, y) in enumerate(zip(a, b)):
            out += differences(x, y, f'{path}[{i}]')
        return out
    return [] if a == b else [f'{path}: differs']


def write(packages, out):
    os.makedirs(out, exist_ok=True)
    for app_id, file in sorted(seed_files().items()):
        with open(os.path.join(out, file), 'w') as f:
            json.dump(seed_blueprint(package_blueprint(packages, app_id)), f, indent=2, ensure_ascii=False)
            f.write('\n')
        print(f'wrote {file} from {app_id}')


def check(packages, studio):
    failed = False
    for app_id, file in sorted(seed_files().items()):
        with open(os.path.join(studio, file)) as f:
            current = json.load(f)
        expected = seed_blueprint(package_blueprint(packages, app_id))
        problems = differences(normalised(expected), normalised(current), file)
        if problems:
            failed = True
            print(f'{app_id} differs from Studio\'s {file}:')
            for problem in problems[:20]:
                print('  ' + problem)
        else:
            print(f'{app_id} matches {file}')
    if failed:
        raise SystemExit('Studio\'s seed blueprints differ from the app sources')


if __name__ == '__main__':
    if len(sys.argv) != 4 or sys.argv[1] not in ('write', 'check'):
        raise SystemExit(__doc__)
    (write if sys.argv[1] == 'write' else check)(sys.argv[2], sys.argv[3])
