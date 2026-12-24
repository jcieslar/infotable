# InfoTable Installation Guide

InfoTable works with any Rails 8+ application regardless of your JavaScript bundler setup.

## Quick Installation

### Step 1: Add the Gem

Add to your `Gemfile`:

```ruby
gem 'infotable'
```

Then run:

```bash
bundle install
```

### Step 2: Tailwind CSS v4

InfoTable needs Tailwind CSS v4 in your app, and the installer stops (before changing anything) without it. With `tailwindcss-rails` (4.3 or newer):

```bash
bundle add tailwindcss-rails
bin/rails tailwindcss:install
```

Tailwind v4 from npm (`cssbundling-rails`) works too, see [Tailwind CSS](tailwind.md). The gem does not depend on either: Tailwind is your app's build tool.

### Step 3: Run the Installer

The installer will automatically detect your setup and configure accordingly:

```bash
rails generate infotable:install
```

This will:
- ✅ Check for `tailwindcss-rails` 4.3+ or Tailwind v4 in `package.json`
- ✅ Mount the engine routes
- ✅ Create `app/infotable/` directory for your table definitions
- ✅ Detect your JavaScript bundler and configure it
- ✅ Make your Tailwind build scan the gem (`@import "../builds/tailwind/infotable";`)
- ✅ Create an initializer for configuration

## Manual Setup (by Bundler)

### Importmap (Rails Default)

The engine automatically configures importmap. No additional JavaScript setup needed!

**Verify your `config/importmap.rb` includes:**

```ruby
# This is added automatically by the engine
pin "infotable", to: "infotable/index.js"
pin_all_from Infotable::Engine.root.join("app/assets/javascripts/infotable/controllers"),
  under: "controllers/infotable",
  to: "infotable/controllers"
```

### esbuild

The installer automatically configures esbuild! It will:
- ✅ Add direct imports for InfoTable controllers
- ✅ Update `app/javascript/controllers/index.js` or `app/javascript/application.js`
- ✅ Check for required npm dependencies

**What the installer adds:**

To your `app/javascript/controllers/index.js`:
```javascript
// InfoTable Stimulus controllers
import "/path/to/gem/app/assets/javascripts/infotable/controllers/table_controller.js"
import "/path/to/gem/app/assets/javascripts/infotable/controllers/drawer_controller.js"
import "/path/to/gem/app/assets/javascripts/infotable/controllers/editor_controller.js"
import "/path/to/gem/app/assets/javascripts/infotable/controllers/theme_switcher_controller.js"
import "/path/to/gem/app/assets/javascripts/infotable/controllers/keyboard_controller.js"
```

**How it works:**

esbuild doesn't have native glob support, so we import the controllers directly from the gem path. The controllers are automatically registered with your Stimulus application.

**Required npm dependencies:**
```bash
npm install @hotwired/stimulus sortablejs
```

### Webpack

The installer automatically configures webpack using `require.context`:

**Added to `app/javascript/controllers/index.js`:**
```javascript
// InfoTable Stimulus controllers
const infotableControllers = require.context("/path/to/gem/app/assets/javascripts/infotable/controllers", true, /_controller\.js$/)
infotableControllers.keys().forEach(infotableControllers)
```

**How it works:**

Webpack's `require.context` dynamically imports all controller files from the gem directory. This is the recommended Rails 7+ pattern for loading Stimulus controllers from engines.

**Required npm dependencies:**
```bash
npm install @hotwired/stimulus sortablejs
```

### Vite

The installer automatically configures Vite using `import.meta.glob`:

**Added to `app/javascript/controllers/index.js`:**
```javascript
// InfoTable Stimulus controllers
import.meta.glob("../../../../path/to/gem/app/assets/javascripts/infotable/controllers/**/*_controller.js", { eager: true })
```

**How it works:**

Vite's `import.meta.glob` dynamically imports all controller files from the gem directory using a relative path. The `eager: true` option ensures controllers are loaded immediately.

**Required npm dependencies:**
```bash
npm install @hotwired/stimulus sortablejs
```

**Benefits of these approaches:**
- ✅ No stimulus-loading dependency needed
- ✅ Controllers stay in the gem and auto-update
- ✅ Standard Rails 7+ pattern for bundlers
- ✅ Direct, explicit loading with no magic

## Tailwind CSS Configuration

InfoTable uses **pure Tailwind CSS** - no custom CSS required! Your Tailwind entry file imports the gem's sources:

```css
/* app/assets/tailwind/application.css (tailwindcss-rails) */
@import "tailwindcss";
@import "../builds/tailwind/infotable";
```

`tailwindcss-rails` (4.3 or newer) writes `app/assets/builds/tailwind/infotable.css` on every build, from the gem's `app/assets/tailwind/infotable/engine.css`. With Tailwind from npm, `bin/rails infotable:tailwind_sources` writes it: run it before every Tailwind build (see [Tailwind CSS](tailwind.md)).

**After installation:**

1. Rebuild Tailwind:
```bash
bin/rails tailwindcss:build   # or yarn build:css with Tailwind from npm
```

2. Verify your layout loads Tailwind CSS:
```erb
<!-- In app/views/layouts/application.html.erb -->
<%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
```

## Routes Configuration

The installer adds this to `config/routes.rb`:

```ruby
Rails.application.routes.draw do
  mount Infotable::Engine => "/infotable"

  # Your routes...
end
```

## Configuration

Customize InfoTable in `config/initializers/infotable.rb`:

```ruby
Infotable.configure do |config|
  config.default_per_page = 25
  config.per_page_options = [10, 25, 50, 100]
  config.drawer_position = :right  # or :left
  config.drawer_width = "400px"
  config.theme = :default
  config.turbo_enabled = true
end
```

## Verification

After installation, rebuild your assets and test:

```bash
# If using esbuild/webpack/vite
npm run build

# Tailwind (yarn build:css with Tailwind from npm)
bin/rails tailwindcss:build

# Restart your Rails server
rails server
```

Then create a test table:

1. **Create a test table definition** in `app/infotable/test_table.rb`:

```ruby
class TestTable < Infotable::Base
  query { User.all }

  column :id, label: "ID", type: :integer, sortable: true
  column :name, label: "Name", type: :string, sortable: true

  per_page 10
end
```

2. **Add to a view**:

```erb
<%= infotable :test_table %>
```

3. **Visit the page** - you should see a fully styled, interactive table!

### Organizing Tables in Folders

You can organize your table definitions in subfolders. Rails' Zeitwerk autoloader automatically creates namespaces from the directory structure:

```ruby
# app/infotable/cms/users_table.rb
class Cms::UsersTable < Infotable::Base
  query { User.all }
  column :id, sortable: true
  column :name, sortable: true
  per_page 25
end

# Use in views:
<%= infotable :cms_users_table %>
```

Or with deeper nesting:

```ruby
# app/infotable/cms/admins/users_table.rb
class Cms::Admins::UsersTable < Infotable::Base
  query { User.where(admin: true) }
  column :id, sortable: true
  column :name, sortable: true
  per_page 25
end

# Use in views:
<%= infotable :cms_admins_users_table %>
```

**Important:** With Rails' Zeitwerk autoloader, the directory structure provides the namespace automatically. Don't wrap classes in `module` blocks - use the `class Cms::UsersTable` syntax instead.

## Troubleshooting

### Styles not loading (no shadows, no hover effects)

This is the most common issue! It means Tailwind CSS is either:
1. Not configured to scan InfoTable's views
2. Not rebuilt after installation
3. Not loaded in your layout

**Fix steps:**

1. **Rebuild Tailwind:**
```bash
bin/rails tailwindcss:build   # or yarn build:css with Tailwind from npm
```

2. **Verify your layout loads Tailwind CSS:**

Your `app/views/layouts/application.html.erb` should include:
```erb
<%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
```
or
```erb
<%= stylesheet_link_tag "application", "data-turbo-track": "reload" %>
```

3. **Check Tailwind configuration:**

- Your Tailwind entry file (`app/assets/tailwind/application.css`, or `app/assets/stylesheets/application.tailwind.css` with Tailwind from npm) includes `@import "../builds/tailwind/infotable";`
- `app/assets/builds/tailwind/infotable.css` exists after a build. If not: `bundle update tailwindcss-rails` (it needs 4.3 or newer), or run `bin/rails infotable:tailwind_sources` with Tailwind from npm
- More in [Tailwind CSS](tailwind.md#troubleshooting)

4. **Restart your Rails server**

**Note:** InfoTable uses pure Tailwind CSS with no custom stylesheets. All styling (shadows, hover effects, colors) comes from Tailwind utility classes, so proper Tailwind configuration is essential.

### JavaScript not loading

**For esbuild:**
- Check browser console for import errors
- Verify `controllers/index.js` or `application.js` contains direct imports:
  ```javascript
  import "/path/to/gem/app/assets/javascripts/infotable/controllers/table_controller.js"
  import "/path/to/gem/app/assets/javascripts/infotable/controllers/drawer_controller.js"
  import "/path/to/gem/app/assets/javascripts/infotable/controllers/editor_controller.js"
  import "/path/to/gem/app/assets/javascripts/infotable/controllers/theme_switcher_controller.js"
  import "/path/to/gem/app/assets/javascripts/infotable/controllers/keyboard_controller.js"
  ```
- Rebuild JavaScript: `npm run build`
- Ensure required dependencies are installed: `npm install @hotwired/stimulus sortablejs`

**For webpack:**
- Check browser console for import errors
- Verify `controllers/index.js` contains:
  ```javascript
  const infotableControllers = require.context("path/to/gem/...", true, /_controller\.js$/)
  infotableControllers.keys().forEach(infotableControllers)
  ```
- Rebuild JavaScript: `npm run build`
- Ensure required dependencies are installed: `npm install @hotwired/stimulus sortablejs`

**For vite:**
- Check browser console for import errors
- Verify `controllers/index.js` contains:
  ```javascript
  import.meta.glob("path/to/gem/**/*_controller.js", { eager: true })
  ```
- Rebuild JavaScript: `npm run build`
- Ensure required dependencies are installed: `npm install @hotwired/stimulus sortablejs`

**For Importmap:**
- Check `bin/importmap json` to see if infotable is pinned
- The engine automatically configures importmap

### Filters button doesn't work

- Make sure JavaScript is loading (check console)
- Ensure Stimulus is properly initialized
- Rebuild assets and restart server

### Route errors

- Verify engine is mounted in `config/routes.rb`
- Check `rails routes | grep infotable`

## Next Steps

See the [README](../README.md) for creating tables, formatters and advanced features.
