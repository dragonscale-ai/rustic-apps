// Writes the icon Rustic Studio draws for each app that has none of its own,
// so the store shows the same picture as Studio's App Store.
//
//   node tools/store_icons.mjs [node_modules folder]
//   make store-icons DICEBEAR=../rustic-ui/node_modules
//
// Studio draws a DiceBear "shapes" avatar seeded with the app's id
// (rustic-ui src/components/avatars.tsx). This writes the same avatar, as
// store/assets/app-icons/<app id>.svg, for every app in apps/; the store's
// cards and app pages use it when a package has no icon. Run it after
// adding an app, and commit the files.
//
// It needs @dicebear/core and @dicebear/collection at the version Studio
// uses (9.4.3), either installed where Node finds them or in the
// node_modules folder given, such as a rustic-ui checkout's. The shapes
// style is DiceBear's, licensed CC0 1.0.
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const DICEBEAR_VERSION = '9.4.3'
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const out = join(root, 'store', 'assets', 'app-icons')

async function load(name, modules) {
  if (!modules) {
    return import(name)
  }
  const dir = join(resolve(modules), name)
  const pkg = JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8'))
  if (pkg.version !== DICEBEAR_VERSION) {
    console.warn(`${name} is ${pkg.version}, not ${DICEBEAR_VERSION} as in Studio: icons may differ`)
  }
  return import(pathToFileURL(join(dir, pkg.exports?.['.'] ?? pkg.main)).href)
}

const modules = process.argv[2]
const { createAvatar } = await load('@dicebear/core', modules)
const { shapes } = await load('@dicebear/collection', modules)

mkdirSync(out, { recursive: true })
let count = 0
for (const name of readdirSync(join(root, 'apps')).sort()) {
  let manifest
  try {
    manifest = readFileSync(join(root, 'apps', name, 'rustic-app.yaml'), 'utf8')
  } catch {
    continue
  }
  const id = manifest.match(/^id:[ \t]*["']?([^"'\s#]+)/m)?.[1]
  if (!id) {
    throw new Error(`apps/${name}/rustic-app.yaml: no top-level id`)
  }
  writeFileSync(join(out, `${id}.svg`), createAvatar(shapes, { seed: id }).toString() + '\n')
  count++
}
console.log(`wrote ${count} icons to ${out}`)
