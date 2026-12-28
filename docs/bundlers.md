# Bundler support

InfoTable's Stimulus controllers are plain ES modules in the gem's `app/assets/javascripts/infotable/`, so any JavaScript setup can load them: importmap (the Rails default), esbuild, webpack, Vite or another bundler. This page says how the installer picks your setup and how to register the controllers by hand. [Installing InfoTable](installation.md#javascript-setup) shows what the installer writes.

## How the installer picks the setup

`bin/rails generate infotable:install` takes the first of these that matches:

| Check | Setup |
|-------|-------|
| `config/importmap.rb` exists | importmap |
| `esbuild.config.js` exists, or `package.json` lists `esbuild` | esbuild |
| `vite.config.ts` exists, or `package.json` lists `vite` | Vite |
| `webpack.config.js` exists, or `package.json` lists `webpack` | webpack |

With none of them, it prints a warning and registers nothing: register the controllers by hand.

- **Importmap.** The engine pins its modules itself (`infotable`, `controllers/infotable/*` and `sortablejs`), and Rails' default `eagerLoadControllersFrom("controllers", application)` registers the controllers. The installer changes no JavaScript.
- **esbuild, webpack and Vite.** The installer checks `package.json` for `@hotwired/stimulus` and `sortablejs`, then appends imports and `application.register(...)` calls to `app/javascript/controllers/index.js` (or `app/javascript/application.js`). The three bundlers get the same lines.

## The JavaScript package

The gem's root holds a `package.json` for the `infotable` package:

```json
{
  "name": "infotable",
  "main": "app/assets/javascripts/infotable/index.js",
  "exports": {
    ".": "./app/assets/javascripts/infotable/index.js",
    "./controllers/*": "./app/assets/javascripts/infotable/controllers/*.js"
  },
  "peerDependencies": {
    "@hotwired/stimulus": "^3.0.0",
    "@hotwired/turbo-rails": "^8.0.0",
    "sortablejs": "^1.15.0"
  }
}
```

Its entry point, `app/assets/javascripts/infotable/index.js`, exports the five controllers (`TableController`, `DrawerController`, `EditorController`, `KeyboardController` and `ThemeSwitcherController`) and `registerInfotableControllers(application)`, which registers all of them under their `infotable--*` names.

## Register the controllers by hand

Use this when the installer could not tell your setup, or when you register controllers yourself. Your bundler must resolve `infotable` to the gem's directory (`bundle show infotable` prints it).

```javascript
// app/javascript/application.js
import "@hotwired/turbo-rails"
import { Application } from "@hotwired/stimulus"
import { registerInfotableControllers } from "infotable"

const application = Application.start()
registerInfotableControllers(application)
```

The names matter: the gem's views call `infotable--table`, `infotable--drawer`, `infotable--editor`, `infotable--keyboard` and `infotable--theme-switcher`. To register one controller under its name:

```javascript
import { TableController } from "infotable"

application.register("infotable--table", TableController)
```

## Tailwind CSS

The Tailwind setup does not depend on the JavaScript setup: your Tailwind v4 entry file imports `../builds/tailwind/infotable`, which `tailwindcss-rails` (4.3+) or `bin/rails infotable:tailwind_sources` (Tailwind from npm) writes. See [Tailwind CSS](tailwind.md).

## Try a setup

```bash
rails new myapp --javascript=esbuild --css=tailwind   # or --javascript=webpack; Vite comes from the vite_rails gem
cd myapp
bundle add infotable
bin/rails generate infotable:install
```
