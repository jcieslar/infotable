# Tailwind CSS Setup for InfoTable

InfoTable needs **Tailwind CSS v4** in your app: `tailwindcss-rails` 4.3 or newer (the Rails default), or Tailwind v4 from npm (`cssbundling-rails`, or your own build). The gem ships no CSS. Tailwind only generates the classes it finds in the files it scans, so your build has to scan the gem's views, helpers, formatters, themes and JavaScript.

## Why the gem does not depend on tailwindcss-rails

Tailwind is a build tool of your app, not something the gem calls at runtime. Your Tailwind build compiles the gem's classes into your stylesheet, together with your own. A dependency would pull a CSS build tool (and its Tailwind binary) into every bundle that installs the gem, pin your Tailwind version to the gem's range, and rule out a Node build. The gem's own dummy app uses `tailwindcss-rails` as a development dependency.

## tailwindcss-rails (4.3 or newer)

The gem ships `app/assets/tailwind/infotable/engine.css`, the entry point `tailwindcss-rails` looks for in Rails engines (its engine support starts in 4.3.0):

```css
@source "../../../views/infotable";
@source "../../../helpers/infotable";
@source "../../../../lib/infotable/formatters";
@source "../../../../lib/infotable/themes.rb";
@source "../../javascripts/infotable";
```

On every `tailwindcss:build` / `tailwindcss:watch`, `tailwindcss-rails` writes `app/assets/builds/tailwind/infotable.css`, which imports that file. Your Tailwind entry file imports the generated one:

```css
/* app/assets/tailwind/application.css */
@import "tailwindcss";
@import "../builds/tailwind/infotable";
```

The generated file points at the installed gem, so this works the same in development, Docker, CI and production, for any way of installing the gem (RubyGems, `path:`, `git:`, vendored). There is nothing to commit: `app/assets/builds` is not in version control.

`rails generate infotable:install` adds the import line (and stops with a message on `tailwindcss-rails` older than 4.3: `bundle update tailwindcss-rails`). To do it by hand, add it after `@import "tailwindcss";` and build:

```bash
bin/rails tailwindcss:build
```

## Tailwind v4 from npm (cssbundling-rails)

Without `tailwindcss-rails`, `bin/rails infotable:tailwind_sources` writes the same `app/assets/builds/tailwind/infotable.css`. Import it from your Tailwind entry file:

```css
/* app/assets/stylesheets/application.tailwind.css */
@import "tailwindcss";
@import "../builds/tailwind/infotable";
```

The file holds the gem's path on the machine that writes it, so write it before every Tailwind build instead of committing it. In `package.json`:

```json
"scripts": {
  "build:css": "bin/rails infotable:tailwind_sources && tailwindcss -i ./app/assets/stylesheets/application.tailwind.css -o ./app/assets/builds/application.css --minify"
}
```

`bin/dev` (`yarn build:css --watch`) and `assets:precompile` (through `css:build`) then run it first. The installer adds the import line and writes the file once when it finds Tailwind v4 in `package.json` and no `tailwindcss-rails`.

A setup that lists its sources itself can use `Infotable.tailwind_content_paths`, the globs of the same files (`@source` them, or put them in a JS config's `content`).

## Troubleshooting

**Styles missing (no spacing, spinner, drawer, ...)**

1. Check the import exists:
   ```bash
   grep -r "builds/tailwind/infotable" app/assets/
   ```
2. Rebuild, which also rewrites `app/assets/builds/tailwind/infotable.css`:
   ```bash
   bin/rails tailwindcss:build   # tailwindcss-rails
   yarn build:css                # Tailwind from npm, with the script above
   ```
3. Check that your layout loads the stylesheet:
   ```erb
   <%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
   ```

**`Can't resolve '../builds/tailwind/infotable'`:** the generated file is missing. With `tailwindcss-rails` older than 4.3 it is never written: `bundle update tailwindcss-rails`. With Tailwind from npm, run `bin/rails infotable:tailwind_sources` (and add it to `build:css`).

**A 404 in the browser console for `/…/app/assets/tailwind/infotable/engine.css`:** the layout links `app/assets/builds/tailwind/infotable.css`, a Tailwind input, as a stylesheet. Propshaft's `stylesheet_link_tag :app` (the Rails 8 default layout) links every `.css` file under `app/assets`, so the browser follows its `@import` to a path on the server. Link your stylesheets by name instead: `stylesheet_link_tag "tailwind", "application", "data-turbo-track": "reload"`.

**Styles missing after upgrading to a version with themes:** the table's classes moved from the views into `lib/infotable/themes.rb`. The `@import "../builds/tailwind/infotable";` setup picks it up on the next build. If you list the gem's paths yourself (`@source` lines from an older installer, or a JS config's `content`), add `lib/infotable/themes.rb` and `app/helpers/infotable` next to `lib/infotable/formatters`, or switch to the import.

**Upgrading from 0.x:** delete `app/assets/stylesheets/infotable.css(.erb)` and `app/assets/tailwind/infotable.css(.erb)`, replace `@import './infotable';` with `@import "../builds/tailwind/infotable";`, and drop the `infotable.css` entries from `.gitignore`.

**Tailwind v3:** not supported. The gem's sources use Tailwind v4 (`@source`), and its classes are v4 classes.
