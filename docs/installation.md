# Installing InfoTable

InfoTable works in a Rails 8 app with any JavaScript setup: importmap, esbuild, webpack or Vite. It needs Tailwind CSS v4 and Hotwire (Turbo and Stimulus).

## Install

1. Add the gem:

   ```bash
   bundle add infotable
   ```

2. Make sure the app has Tailwind CSS v4. The installer stops, before it changes anything, without it. With `tailwindcss-rails` (4.3 or newer):

   ```bash
   bundle add tailwindcss-rails
   bin/rails tailwindcss:install
   ```

   Tailwind v4 from npm (`cssbundling-rails`) works too, see [Tailwind CSS](tailwind.md). The gem depends on neither: Tailwind is your app's build tool.

3. Run the installer:

   ```bash
   bin/rails generate infotable:install
   ```

4. Rebuild the CSS (and the JavaScript, with a bundler), then restart the server:

   ```bash
   bin/rails tailwindcss:build   # with Tailwind from npm: yarn build:css
   npm run build                 # esbuild, webpack or Vite only
   ```

The installer:

- checks for `tailwindcss-rails` 4.3+ or Tailwind v4 in `package.json`,
- mounts the engine at `/infotable` in `config/routes.rb`,
- creates the `app/infotable/` directory for your tables,
- registers the Stimulus controllers for your JavaScript setup (see below),
- adds `@import "../builds/tailwind/infotable";` to your Tailwind entry file,
- writes `config/initializers/infotable.rb`, with `config.parent_controller = "ApplicationController"` (see [Security](../README.md#security)).

## JavaScript setup

InfoTable has five Stimulus controllers, registered under these names:

| Name | Does |
|------|------|
| `infotable--table` | Loading, sorting, paging, selection, batch actions, export, expandable rows, live updates |
| `infotable--drawer` | The filters and columns drawer |
| `infotable--editor` | Inline and modal [editing](../README.md#editing) |
| `infotable--keyboard` | [Keyboard navigation](../README.md#keyboard-navigation) |
| `infotable--theme-switcher` | The [theme switcher](../README.md#letting-users-pick-a-theme) |

They need `@hotwired/stimulus`, `@hotwired/turbo-rails` and `sortablejs` (column drag and drop).

### Importmap

The engine adds its own pins; your `config/importmap.rb` needs none of them:

```ruby
# config/importmap.rb of the gem
pin "infotable", to: "infotable/index.js"
pin_all_from Infotable::Engine.root.join("app/assets/javascripts/infotable/controllers"), under: "controllers/infotable", to: "infotable/controllers"
pin "sortablejs", to: "infotable/vendor/sortable.esm.js"
```

Rails' default `app/javascript/controllers/index.js` (`eagerLoadControllersFrom("controllers", application)`) loads every pin under `controllers/`, so it registers `controllers/infotable/table_controller` as `infotable--table`, and so on. If your app registers its controllers by hand, register the five yourself, as the gem's dummy app does in `test/dummy/app/javascript/application.js`.

### esbuild, webpack and Vite

The installer first checks `package.json` for `@hotwired/stimulus` and `sortablejs`, and stops with the command to run when one is missing:

```bash
npm install @hotwired/stimulus sortablejs
```

It then appends the same lines for all three bundlers to `app/javascript/controllers/index.js` (or, without that file, to `app/javascript/application.js`):

```javascript
// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
application.register("infotable--table", InfoTableTableController)
application.register("infotable--drawer", InfoTableDrawerController)
application.register("infotable--editor", InfoTableEditorController)
application.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
application.register("infotable--keyboard", InfoTableKeyboardController)
```

The imports name the `infotable` JavaScript package: the gem's root holds its `package.json`, whose `exports` map `infotable/controllers/*` to `app/assets/javascripts/infotable/controllers/*.js`. Your bundler has to resolve `infotable` to the gem's directory (`bundle show infotable` prints it). The package also exports `registerInfotableControllers(application)`, which registers all five.

The installer leaves an app that already mentions `infotable` in that file alone. See [Bundler support](bundlers.md) for how it picks the bundler.

## Optional features

Some features need more than the gem:

| Feature | Needs |
|---------|-------|
| [XLSX export](../README.md#export-csv-excel-json) (`export_formats :xlsx`) | `gem "caxlsx"` in your Gemfile. Without it, `export_formats :xlsx` raises `Infotable::Error` when the table loads. CSV and JSON need nothing. |
| [Live updates](live_updates.md) (`live_updates`) | Action Cable with an adapter that all your processes share (Redis, Solid Cable or PostgreSQL) and `@hotwired/turbo-rails` in your JavaScript |
| [MCP server](../README.md#mcp-server-ai-assistants) (`bundle exec infotable-mcp`) | `gem "mcp", group: :development` |
| [Test helpers](../README.md#testing-your-tables) | Nothing: `require "infotable/test_helpers"` in your test helper |

## Tailwind CSS

InfoTable ships no CSS. Your Tailwind entry file imports the gem's sources, so your build generates the classes of its views and themes:

```css
/* app/assets/tailwind/application.css (tailwindcss-rails) */
@import "tailwindcss";
@import "../builds/tailwind/infotable";
```

`tailwindcss-rails` (4.3 or newer) writes `app/assets/builds/tailwind/infotable.css` on every build. With Tailwind from npm, `bin/rails infotable:tailwind_sources` writes it: run it before every Tailwind build. [Tailwind CSS](tailwind.md) has the details.

Your layout loads the stylesheet:

```erb
<%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
```

## Routes

The installer adds the mount:

```ruby
Rails.application.routes.draw do
  mount Infotable::Engine => "/infotable"
end
```

The engine serves each table's rows, exports, edits and batch actions under `/infotable/tables/:table_name`.

## Configuration

`config/initializers/infotable.rb` sets the defaults of every table. The options are in [Configuration](../README.md#configuration).

## Check the installation

1. Define a table in `app/infotable/test_table.rb`:

   ```ruby
   class TestTable < Infotable::Base
     query { User.all }

     column :id, label: "ID", type: :integer, sortable: true
     column :name, label: "Name", type: :string, sortable: true

     per_page 10
   end
   ```

2. Render it in a view:

   ```erb
   <%= infotable :test_table %>
   ```

3. Open the page. The table has a styled header bar, sortable columns and pagination.

Tables can live in subfolders of `app/infotable/`, see [Organizing tables in folders](../README.md#organizing-tables-in-folders).

## Troubleshooting

### Styles are missing (no shadows, no hover effects)

Tailwind did not generate the gem's classes, or the layout does not load them.

1. Rebuild Tailwind:

   ```bash
   bin/rails tailwindcss:build   # or yarn build:css with Tailwind from npm
   ```

2. Check that your layout loads the stylesheet:

   ```erb
   <%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
   ```

3. Check the Tailwind setup:

   - Your Tailwind entry file (`app/assets/tailwind/application.css`, or `app/assets/stylesheets/application.tailwind.css` with Tailwind from npm) has `@import "../builds/tailwind/infotable";`.
   - `app/assets/builds/tailwind/infotable.css` exists after a build. If not, run `bundle update tailwindcss-rails` (it needs 4.3 or newer), or `bin/rails infotable:tailwind_sources` with Tailwind from npm.
   - [Tailwind CSS troubleshooting](tailwind.md#troubleshooting) has more.

4. Restart the Rails server.

### Buttons do nothing (filters, sorting, export)

The Stimulus controllers are not registered. Open the browser console:

- `Stimulus.router.modulesByIdentifier` (with `window.Stimulus = application` in your entry file) lists `infotable--table`, `infotable--drawer`, `infotable--editor`, `infotable--keyboard` and `infotable--theme-switcher`.
- Importmap: `bin/importmap json` lists `infotable` and `controllers/infotable/table_controller`.
- esbuild, webpack and Vite: `app/javascript/controllers/index.js` (or `application.js`) has the lines from [esbuild, webpack and Vite](#esbuild-webpack-and-vite), and the build ran (`npm run build`). An import error in the console means the bundler cannot resolve `infotable`.

### Route errors

- Check that `config/routes.rb` mounts the engine.
- `bin/rails routes | grep infotable` lists the engine's routes.

## Next steps

The [README](../README.md) covers tables, columns, filters, formatters and the other features.
