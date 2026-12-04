"""Works out what a release publishes, and checks that published versions
haven't changed.

A release publishes each app version once: every package is signed when it
is published, signatures differ every time, and a store refuses two
different packages with the same id and version. So a release only packs
the apps whose version no earlier release has published, and a published
app can't change unless its version is bumped.

  python3 tools/release_plan.py unreleased <releases>
      Prints the directory of every app whose id and version no release
      has published, one per line.
  python3 tools/release_plan.py check <releases>
      Fails if an app's directory changed since the release that published
      its version: bump the version in its rustic-app.yaml.

<releases> lists the repository's releases, one JSON object per line, as
`make releases` writes them:

  {"tag": "v1.0.0", "draft": false, "assets": ["ai.rustic.todo-11.0.0.rustic"]}

check compares with git, so the release tags must be fetched. Only the
standard library is used.
"""
import glob
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def apps():
    """(directory, id, version) of every app, by directory."""
    found = []
    for manifest in sorted(glob.glob(os.path.join(ROOT, 'apps', '*', 'rustic-app.yaml'))):
        with open(manifest) as f:
            text = f.read()
        fields = {}
        for key in ('id', 'version'):
            # Top-level keys only: manifests are written by hand, but these
            # two are always plain scalars at the top of the file.
            match = re.search(rf'^{key}:[ \t]*["\']?([^"\'\s#]+)', text, re.MULTILINE)
            if not match:
                raise SystemExit(f'{os.path.relpath(manifest, ROOT)}: no top-level {key}')
            fields[key] = match.group(1)
        directory = os.path.relpath(os.path.dirname(manifest), ROOT)
        found.append((directory, fields['id'], fields['version']))
    return found


def published(path):
    """Package file name -> tags of the published releases that have it,
    oldest first."""
    tags = {}
    with open(path) as f:
        releases = [json.loads(line) for line in f if line.strip()]
    # The API lists the newest release first.
    for release in reversed(releases):
        if release.get('draft'):
            continue
        for name in release.get('assets', []):
            if name.endswith('.rustic'):
                tags.setdefault(name, []).append(release['tag'])
    return tags


def package_name(app_id, version):
    return f'{app_id}-{version}.rustic'


def unreleased(releases):
    tags = published(releases)
    for directory, app_id, version in apps():
        if package_name(app_id, version) not in tags:
            print(directory)


def check(releases):
    tags = published(releases)
    failed = False
    for directory, app_id, version in apps():
        name = package_name(app_id, version)
        if name not in tags:
            continue
        tag = tags[name][0]
        if subprocess.run(['git', 'rev-parse', '--verify', '--quiet', f'refs/tags/{tag}'],
                          cwd=ROOT, stdout=subprocess.DEVNULL).returncode != 0:
            raise SystemExit(f'tag {tag} is not fetched: fetch the tags (git fetch --tags) and run again')
        diff = subprocess.run(['git', 'diff', '--quiet', tag, 'HEAD', '--', directory], cwd=ROOT)
        if diff.returncode == 1:
            print(f'::error file={directory}/rustic-app.yaml::{directory} changed since {tag} published '
                  f'{app_id} {version}. A published version must not change: bump version in '
                  f'{directory}/rustic-app.yaml.')
            failed = True
        elif diff.returncode != 0:
            raise SystemExit(f'git diff {tag} HEAD -- {directory} failed')
    if failed:
        sys.exit(1)


def main(argv):
    commands = {'unreleased': unreleased, 'check': check}
    if len(argv) != 3 or argv[1] not in commands:
        raise SystemExit(__doc__)
    commands[argv[1]](argv[2])


if __name__ == '__main__':
    main(sys.argv)
