# InfoTable

Modern, flexible datatable engine for Rails 8+ with Hotwire. Build beautiful, interactive tables with server-side filtering, sorting, searching, and pagination—without page reloads.

**[Live demo](https://infotable.infovation.eu/)** · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

## Features

- ✨ **Server-side operations** - Filtering, sorting, searching, pagination all on the backend
- ⚡ **No page reloads** - Built with Hotwire (Turbo + Stimulus)
- 🎨 **Pure Tailwind CSS** - Beautiful, modern UI using only Tailwind utility classes (no custom CSS!)
- 🖌️ **Themes** - Default, compact (dense grid) and comfortable (larger text, zebra rows), or your own; `theme_switcher` lets users pick; see [Themes & styling](#themes--styling)
- 🔧 **Highly customizable** - Easy to override defaults and add custom formatters
- 📦 **Works with any bundler** - Importmap, esbuild, webpack, vite—we support them all
- 🚀 **Rails 8+ ready** - Built for modern Rails applications
- 🌍 **i18n Support** - English, Polish, German, French, Spanish, Greek and Italian translations included
- ✏️ **Editing** - Edit cells in place or rows in a dialog, saved with Turbo Streams; see [Editing](#editing)
- ⌨️ **Keyboard navigation** - Arrow keys between rows and editable cells, Enter opens a row, Space selects it, `/` searches; see [Keyboard navigation](#keyboard-navigation)
- 🗂️ **Scope tabs** - `scope :active do |query| ... end` tabs above the rows, with counts; see [Scope tabs](#scope-tabs)
- 🧮 **Footer totals** - `aggregate: :sum` (and `:avg`, `:min`, `:max`, `:count`) over every matching row, in one SQL query; see [Footer totals](#footer-totals)
- ☑️ **Batch actions** - Run by the engine (`handler:`) or your endpoint (`url:`), per-row `if:`, a dialog with `fields:`, any number of rows; see [Batch actions](#batch-actions)
- 🔗 **Association columns** - `column :author, association: true` shows, sorts, searches and filters a `belongs_to` with no join or `filter_options` to write; see [Association columns](#association-columns)
- 🧩 **Rows** - Cells from your own partials, expandable rows with a lazy detail, rows that follow your broadcasts; see [Cells from partials](#cells-from-partials), [Expandable rows](#expandable-rows) and [Live updates](#live-updates)
- 📤 **Export** - CSV, Excel (XLSX) and JSON of every matching row, streamed, with a row limit and an audit hook; see [Export](#export-csv-excel-json)
- 📈 **Instrumentation** - `ActiveSupport::Notifications` events for page loads, exports, edits and batch actions; see [Instrumentation](#instrumentation)
- 🧪 **Test helpers** - `run_infotable(UsersTable, search: "ann", as: user)` runs a table in your tests without a browser; see [Testing your tables](#testing-your-tables)
- 🎯 **Advanced Features** - Infinite scroll, column pinning, drag-to-reorder, row links, and more

## Quick Start

1. Add the gem and run the installer:

   ```bash
   bundle add infotable
   bin/rails generate infotable:install
   bin/rails tailwindcss:build   # with Tailwind from npm: yarn build:css
   ```

2. Define a table in `app/infotable/users_table.rb`:

   ```ruby
   class UsersTable < Infotable::Base
     query { User.all }

     column :name, label: "Name", type: :string, sortable: true
     column :email, label: "Email", type: :string, sortable: true
     column :created_at, label: "Created", type: :datetime, sortable: true

     per_page 25
   end
   ```

3. Render it in a view:

   ```erb
   <%= infotable :users_table %>
   ```

The table sorts and pages on the server. The installer needs Tailwind CSS v4 in your app; see [Requirements](#requirements).

## Requirements

- Rails 8.0+
- Ruby 3.3+
- PostgreSQL or SQLite (other databases are not supported). On SQLite, text filters and search ignore case for ASCII letters only (`ś` does not match `Ś`); PostgreSQL matches all letters
- [Pagy](https://github.com/ddnexus/pagy) 43 (installed as a dependency)
- Tailwind CSS v4 in your app - **Required for styling**: `tailwindcss-rails` 4.3 or newer (its support for engines starts there), or Tailwind v4 from npm (`cssbundling-rails`). See [docs/tailwind.md](docs/tailwind.md)
- Hotwire (Turbo + Stimulus)

**Note:** InfoTable uses pure Tailwind CSS utility classes for all styling. No custom CSS is included or required. The gem does not depend on `tailwindcss-rails`: Tailwind is your app's build tool, and your build compiles the gem's classes with your own. A dependency would add a CSS build tool to every bundle, tie your Tailwind version to the gem's and rule out a Node build.

## Installation

### Automatic Installation (Recommended)

```bash
bundle add infotable
rails generate infotable:install
```

The installer will:
- Auto-detect your JavaScript bundler (importmap, esbuild, webpack, vite)
- Make your Tailwind v4 build scan the gem (`@import "../builds/tailwind/infotable";`), after checking for `tailwindcss-rails` 4.3+ or Tailwind v4 in `package.json`
- Mount engine routes
- Create `app/infotable/` directory
- Generate configuration file

**After installation:**
```bash
# Rebuild Tailwind to include InfoTable styles (with Tailwind from npm: yarn build:css)
bin/rails tailwindcss:build

# Restart your Rails server
rails server
```

**Important:** Verify your layout (`app/views/layouts/application.html.erb`) includes:
```erb
<%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
```

### Manual Installation

See [docs/installation.md](docs/installation.md) for detailed instructions for each bundler type.

## Bundler Support

InfoTable works seamlessly with:
- **Importmap** (Rails default)
- **esbuild**
- **webpack**
- **vite**
- Other JavaScript bundlers

The installer automatically detects and configures your setup.

---

## Configuration

### Global Configuration

Customize in `config/initializers/infotable.rb`:

```ruby
Infotable.configure do |config|
  # Pagination defaults
  config.default_per_page = 25
  config.per_page_options = [10, 25, 50, 100]

  # Drawer/side panel settings
  config.drawer_position = :right  # :left or :right
  config.drawer_width = "26rem"  # px, rem, em, vw or %

  # Controller the engine controllers inherit from, so authentication, locale,
  # tenant scoping etc. also protect the tables
  config.parent_controller = "ApplicationController"

  # Table height defaults
  config.table_min_height = "400px"
  config.table_max_height = "600px"

  # Filter behavior
  config.autofilter = true  # true = auto-apply filters (debounced), false = manual apply button

  # Look of every table (a table can pick its own with `theme`)
  config.theme = :default  # :default, :compact, :comfortable or a registered theme
  config.theme_switcher = false  # true: users pick compact / default / comfortable per table

  # Exports of more rows are refused (a table can set its own `max_export_rows`)
  config.max_export_rows = 50_000  # nil (default): no limit
end
```

### Security

Tables are served by the engine under `/infotable/tables/:name`: the table, its `data`, `export`, `ids` and
`footer`, single rows (`rows/:id`, for editing and live updates) and the `handler:` batch actions
(`batch_actions/:action`). Every one of them runs the table's `authorize` first. A table without an
`authorize { |controller| ... }` block is readable (and exportable) by **everyone who can reach the
route**, unless the engine controllers inherit your app's authentication. The installer therefore sets
`config.parent_controller = "ApplicationController"`; keep it (or point it at a controller with your
`before_action :authenticate_user!`) and add `authorize` to tables with restricted data. The engine's own
default (`ActionController::Base`) applies no authentication at all.

### Available Global Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `default_per_page` | Integer | `25` | Default number of rows per page |
| `per_page_options` | Array | `[10, 25, 50, 100]` | Available rows per page options |
| `drawer_position` | Symbol | `:right` | Position of filter/column drawer (`:left` or `:right`) |
| `drawer_width` | String | `"26rem"` | Width of the drawer (`px`, `rem`, `em`, `vw` or `%`; anything else falls back to the default) |
| `parent_controller` | String | `"ActionController::Base"` (the installer sets `"ApplicationController"`) | Controller the engine's controllers inherit from. Set it to `"ApplicationController"` to reuse your authentication |
| `max_export_rows` | Integer, nil | `nil` | An [export](#export-csv-excel-json) of more rows is refused and the user is asked to narrow the search or filters (`nil` = no limit). A table's own `max_export_rows` wins |
| `max_select_all` | Integer, nil | `50_000` | With "select all N matching", a `url:` batch action gets at most this many ids (a JSON body of about 500 KB; `nil` = no limit). `handler:` actions are not limited: the engine finds the rows itself |
| `table_min_height` | String | `"400px"` | Minimum table height |
| `table_max_height` | String | `"600px"` | Maximum table height (enables scrolling) |
| `autofilter` | Boolean | `true` | Auto-apply filters on change (debounced) vs manual apply |
| `url_state` | Boolean | `true` | Mirror search, filters, sort and page in the address bar (override per table with `url_state false`) |
| `max_filter_options` | Integer | `500` | Cap on `<option>`s in a select filter (`nil` = no cap) |
| `nil_value` | String | `"-"` | Shown in a cell whose value is `nil` (a table's `nil_value` wins) |
| `empty_value` | String | `"-"` | Shown in a cell whose value is `""` (a table's `empty_value` wins) |
| `theme` | Symbol | `:default` | Theme of every table without its own `theme`: `:default`, `:compact`, `:comfortable` or one added with `config.register_theme` (see [Themes & styling](#themes--styling)) |
| `theme_switcher` | Boolean | `false` | Give every table the [theme switcher](#letting-users-pick-a-theme) (a table can still say `theme_switcher false`) |

`turbo_enabled` and `pagination_gem` do nothing and are deprecated: setting either prints a deprecation warning, and both go away in 2.0. Remove them from your initializer.

---

## Table Definition

Generate a starting point from a model's columns:

```bash
rails generate infotable:table User
rails generate infotable:table Admin::Order --only=id number status   # or --skip=notes
rails generate infotable:table Order --per-page=50 --sort=placed_at:desc --toolbar=rail --checkbox \
  --authorize="controller.current_user&.admin?"   # also --row-click --infinite-scroll --countless
rails generate infotable:table Order --editable=status notes --edit-mode=both   # editable columns, see Editing
rails generate infotable:table Order --partial=status:orders/status --row-detail="main_app.order_path(record)" --live-updates
rails generate infotable:table Order --batch-actions=archive ship   # handler: batch actions to fill in
```

It writes `app/infotable/users_table.rb` with a column per attribute (types and filters inferred, enums become select filters, passwords/tokens are left out, a `belongs_to`'s foreign key becomes an [association column](#association-columns) named after the association, a polymorphic `belongs_to` a commented hint). `--only` and `--skip` take the association's name or its foreign key.

Or create table classes in `app/infotable/` by hand:

```ruby
class UsersTable < Infotable::Base
  # Define data source
  query { User.all }

  # Define columns
  column :name, label: "Full Name", type: :string, sortable: true

  # Configure table settings
  per_page 25
  default_sort :created_at, :desc
end
```

### Organizing Tables in Folders

You can organize table definitions in subfolders. Rails' Zeitwerk autoloader automatically creates namespaces from the directory structure:

**Single-level nesting:**
```ruby
# app/infotable/cms/users_table.rb
class Cms::UsersTable < Infotable::Base
  query { User.all }
  # ... columns
end
```

```erb
<%= infotable :cms_users_table %>
```

**Multi-level nesting:**
```ruby
# app/infotable/cms/admins/users_table.rb
class Cms::Admins::UsersTable < Infotable::Base
  query { User.where(admin: true) }
  # ... columns
end
```

```erb
<%= infotable :cms_admins_users_table %>
```

**How it works:**
- Rails' Zeitwerk autoloader infers namespaces from directory structure
- File path: `app/infotable/cms/users_table.rb` → Class: `Cms::UsersTable` → Symbol: `:cms_users_table`
- File path: `app/infotable/cms/admins/users_table.rb` → Class: `Cms::Admins::UsersTable` → Symbol: `:cms_admins_users_table`
- No need for `module` wrappers - the directory structure provides the namespace

**Naming convention:**
- Pattern: folder names joined with underscores, followed by the table name
- Example: folder `cms/admins` + file `users_table.rb` = symbol `:cms_admins_users_table`

### Data Source Methods

#### `query`
Define data source using ActiveRecord relation:

```ruby
query { User.includes(:company).where(active: true) }
```

The block receives the controller, so you can scope by the current user:

```ruby
query { |controller| controller.current_user.projects }
```

A `limit` or `offset` in the query picks the table's rows:

```ruby
query { Order.order(created_at: :desc).limit(100) } # the 100 newest orders, 25 per page
```

Pages, the total, search, filters, sorting, footer totals, scope tab counts, "select all matching", exports and editing then stay inside those 100 rows (a scope with a `limit` of its own works the same way). The `limit` picks the rows by primary key (`WHERE orders.id IN (...)` of a sub-select that keeps the query's `ORDER BY`), and everything else of the query stays: column SQL can name a joined table (`sql: "customers.name"`) or an aggregate of a grouped query (`virtual_sql: "COUNT(items.id)"`), and preloads apply. A grouped query whose `GROUP BY` leaves out the primary key (one row per category, say) is read as a sub-select aliased as the model's table instead, like `query_sql`; its column SQL names the sub-select's columns (`sql: "posts.category"`, a select alias).

#### `query_sql`
Define data source using raw SQL. A `model:` is required; it supplies the column types and the table alias. The SQL is wrapped in a sub-select, so filters, search, sorting, pagination and export all work:

```ruby
query_sql "SELECT * FROM users WHERE active = true", model: User
```

#### `authorize`
Return false to answer `403 Forbidden` for the table, its data and its export:

```ruby
authorize { |controller| controller.current_user&.admin? }
```

### Column Definition

```ruby
column :name, **options
```

#### Virtual/Computed Columns

For aggregates of a grouped query (`COUNT`, `SUM`, `AVG`...), mark the column `virtual: true` and give the aggregate as `virtual_sql:`. For a value with one result per row (a subquery, a calculation, a joined table's column), give the expression as `sql:` instead: in `HAVING`, without a `GROUP BY`, its filters would fail.

```ruby
query do
  Shop.select(
    "shops.*",
    "COUNT(products.id) AS products_count"
  )
    .left_joins(:products)
    .group("shops.id")
end

# Regular column
column :name, sortable: true, filterable: true

# Virtual column (aggregate)
column :products_count,
  type: :integer,
  sortable: true,        # ✅ Sorting works
  filterable: true,      # ✅ Filtering uses HAVING clause
  filter_type: :number,
  virtual: true,         # ⭐ Required for aggregates!
  virtual_sql: "COUNT(products.id)" # ⭐ SQL expression for filtering (without AS alias)
```

**Why `virtual: true` and `virtual_sql`?**
- Filters on an aggregate go in `HAVING`, not `WHERE`.
- `virtual_sql` is the expression without its alias. Filters and sorting use it: without it, sorting by the column fails.
- See [docs/virtual_columns.md](docs/virtual_columns.md) for both kinds of column, with examples.

#### Association columns

A column named after a `belongs_to` association, with `association: true`, shows the associated record and filters, sorts and searches by it:

```ruby
query { Post.all } # no join needed

column :author, association: true, sortable: true, searchable: true, filterable: true
column :author, association: { label: :full_name }             # label by another column of Author
column :editor_email, association: { name: :editor, label: :email } # the column's name is not the association's
```

- **Cell**: the associated record's label, read from the first of `name`, `title`, `label` and `email` that the associated model has (else its id), or from `label:`. The association is preloaded (`includes:` defaults to it), so a page costs one more query, not one per row. A `formatter:` gets the label as its value and the record as usual (`record.author.verified`).
- **Filter**: a select filter (`filter_type` defaults to `:select`, `filter_multi_select` and the "is not" operator work) listing the associated records the table's rows point at, by label: `SELECT id, name FROM authors WHERE id IN (SELECT author_id FROM <your query>)`. Because the list goes through your `query`, a tenant-scoped table never lists another account's records, and a chip only names a record that is in the table's rows. The chosen ids are compared with the foreign key, cast to its type (a value it cannot hold matches nothing). `filter_options:` on the column replaces the list.
- **Sort and search** read the label through a sub-select on the foreign key (`(SELECT name FROM authors WHERE authors.id = posts.author_id)`), so they work next to your own joins, grouping and `query_sql`, and a table may point at itself (`belongs_to :parent`).
- **Large associated tables**: `filter_options_cache` does not apply (the list follows the query). The drawer lists at most `filter_options_limit` (default `config.max_filter_options`, 500) records, the first ones by label, and says the list was cut without counting the rest. A record further down can still be filtered by a link (`?posts_table[filters][author][value]=42`). Listing the records takes a pass over the foreign key of your query's rows on every page load (an index on `author_id` keeps it cheap); give the column your own `filter_options:` (with `filter_options_cache:`) when that is too slow, or use a text filter on a `sql:` column instead.
- Not supported: polymorphic `belongs_to`, composite foreign keys, `has_many` / `has_one`, `aggregate:` and `editable:` on an association column (edit the foreign key column instead). A column that is not a `belongs_to` of the query's model, or a `label:` that is not a column, raises `ArgumentError` when the table runs; `validate_table` in the [MCP server](#mcp-server-ai-assistants) reports both.

#### Column Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `label` | String | Humanized column name | Display label for column header |
| `type` | Symbol | `:string` | Data type (see Column Types below) |
| `sortable` | Boolean | `false` | Enable sorting for this column |
| `searchable` | Boolean | `false` | Include in global search |
| `filterable` | Boolean | `false` | Enable filtering for this column |
| `visible` | Boolean | `true` | Show column by default |
| `pinned` | Symbol | `nil` | Pin column (`:left`, `:right`, or `nil`) |
| `width` | String | Auto (see defaults) | Column width (e.g., `"200px"`) |
| `formatter` | Symbol/Proc/Hash | `nil` | Custom formatter (see Formatters) |
| `formatter_options` | Hash | `nil` | Options of a named formatter, e.g. `{ format: :short }` for `:date` (see [Formatters](#formatters)) |
| `exportable` | Boolean | `true` (`false` for action columns) | `false` keeps the column out of every [export](#export-csv-excel-json) |
| `filter_type` | Symbol | Auto-detected | Filter UI type (`:text`, `:number`, `:date`, `:select`, `:boolean`) |
| `filter_options` | Array/Proc | `nil` | Options for select filters (`["a", "b"]`, `[["Label", value]]` or a Proc) |
| `filter_options_cache` | Duration | `nil` | Cache a Proc's result with `Rails.cache`, e.g. `5.minutes`. Keyed per table and column, so do not use it for options that depend on the current user |
| `filter_options_limit` | Integer | `max_filter_options` | Most `<option>`s rendered for this filter; the drawer says when the list was cut. For big lists use a text filter instead |
| `virtual` | Boolean | `false` | The value is an aggregate of a grouped query: filters go in `HAVING` (see [Virtual/Computed Columns](#virtualcomputed-columns)) |
| `virtual_sql` | String | `nil` | The aggregate's SQL expression, without its `AS` alias, for `HAVING` and `ORDER BY` |
| `sql` | String | `nil` | Row-level SQL expression to filter and search on instead of the column (e.g. `"comments.post_id"`). Not an aggregate, so it goes in `WHERE` |
| `sort_sql` | String | `nil` | SQL expression to sort by (e.g. `"authors.name"` for an association column) |
| `value` | Proc | `nil` | Computes the cell value from the record: `value: ->(post) { post.author.name }` |
| `includes` | Symbol/Array/Hash | `nil` | Association to preload for this column (avoids N+1 in the table and in exports) |
| `filter_multi_select` | Boolean | `false` | Let a `:select` filter take several values |
| `editable` | Boolean/Hash | `nil` | Users can edit the column: `true`, or `{ as:, options:, attribute:, required:, input: }` (see [Editing](#editing)) |
| `aggregate` | Symbol | `nil` | Footer total over every matching row: `:sum`, `:avg`, `:min`, `:max` or `:count` (see [Footer totals](#footer-totals)) |
| `association` | Boolean/Hash | `nil` | The column is a `belongs_to`: `true`, or `{ name:, label: }` (see [Association columns](#association-columns)) |
| `partial` | String | `nil` | Your partial renders the cell, with `record`, `value` and `column` locals; not with `formatter:` (see [Cells from partials](#cells-from-partials)) |

#### Column Types

Available types and their default widths:

| Type | Default Width | Description |
|------|---------------|-------------|
| `:string` | `200px` | Text string |
| `:text` | `300px` | Long text content |
| `:integer` | `100px` | Integer number |
| `:decimal` | `120px` | Decimal number |
| `:float` | `120px` | Float number |
| `:currency` | `120px` | Currency value |
| `:boolean` | `80px` | True/false value |
| `:date` | `120px` | Date only |
| `:datetime` | `180px` | Date and time |
| `:badge` | `120px` | Badge/status indicator |
| `:status` | `120px` | Alias for badge |
| `:action` | `100px` | Action buttons |
| `:actions` | `100px` | Alias for action |

### Table Configuration Methods

#### Pagination

```ruby
# Set rows per page
per_page 25

# Set per-page options dropdown
per_page_options [10, 25, 50, 100]
```

#### Sorting

```ruby
# Set default sort
default_sort :created_at, :desc  # column, direction (:asc or :desc)
```

Click a header to sort; **Shift+click** adds up to three sort columns (`?sort=name:asc,age:desc`). The table's sort (or `default_sort`) comes before the query's own `order`, which then breaks ties. The primary key is always appended as a tiebreaker, so pages never repeat or skip rows.

#### Search

Mark columns `searchable: true` to get a search box. Every word (up to 5) must match at least one searchable column, case-insensitively.

The box sits in the header bar. With `toolbar :rail` there is no header, so it moves to the top of the drawer: open it with the rail's filters or columns button. It works the same there (debounced, kept across sorting, filters and export, restored from the URL) and is shown only when at least one column is `searchable`.

#### Filters

Filter types are inferred from the column type or set with `filter_type:`. The operators below are the `filters[name][op]` values of the request; [Filter Types](#filter-types) has what the drawer shows.

| Type | Operators |
|------|-----------|
| text | `contains` (the default) `exact` `not_contain` `starts_with` `ends_with` `is_empty` `is_not_empty` |
| number | `eq` `neq` `gt` `gte` `lt` `lte` `between` `is_empty` `is_not_empty` (plain `from`/`to` still work; the drawer shows them as "Between") |
| date | `on` `before` `after` `between` `is_empty` `is_not_empty` (plain `from`/`to` still work), and the quick picks `today` `yesterday` `last_7_days` `last_30_days` `this_month` `last_month` `this_year` |
| boolean | `true` `false` `is_empty` `is_not_empty` in `filters[name][value]` (blank: any) |
| select | is (`in`, the default) or is not (`not_in`) one value, or several with `filter_multi_select: true` |

Filters, search and sort survive pagination, per-page changes and export.

#### Scope tabs

Tabs above the rows, each a named narrowing of the query (like "All / Active / Archived"):

```ruby
scope :all                                                   # no block: every row
scope :active, label: "Active", default: true do |query|
  query.where(active: true)
end
scope :mine do |query, controller|                           # the block also gets the controller
  query.where(owner: controller.current_user)
end
scope_counts false                                           # tabs without row counts
```

- The first scope is the default unless one says `default: true`. The chosen tab travels as `?scope=name` (and in the page URL with [URL state](#table-state-in-the-url)); a missing or unknown name means the default tab, so a stale link still works.
- Search and filters apply inside the chosen scope. Switching tabs goes back to page 1 and keeps the search, filters, sort and page size. Exports, "select all matching", footer totals and the selection follow the tab.
- Each tab shows how many rows it would show under the current search and filters: one `COUNT` per tab (the current tab reuses the page total), on every load of the table. Each is a scan of the matching rows (about 10 ms per tab on 100,000 PostgreSQL rows, several times that with a search over unindexed columns), so on big tables turn them off with `scope_counts false`; `countless` tables never count. With an async query executor they run while the page loads (see [Large tables](#large-tables)).
- Editing looks a row up in the table's `query`, not the scope, so a row an edit moves out of the current tab still saves (it stays on screen until the next load).
- Styling: the `scope_bar`, `scope_tab`, `scope_tab_active` and `scope_count` [theme slots](#slots).

#### Table state in the URL

Search, filters, sort, page, page size and scope tab are mirrored in the page's address bar, one namespace per table (`/users?users_table[search]=ann&users_table[page]=2`). Links can be shared and bookmarked, a reload keeps the table as it was, and the Back button steps through the states. Turn it off globally with `config.url_state = false` or per table with `url_state false` (e.g. tables inside modals or tabs).

#### Column widths, colors, small screens

- Every header has a drag handle on its right edge (keyboard: focus it, Left/Right, Shift for bigger steps; double-click resets). Widths are remembered in the browser. `resizable_columns false` removes the handles.
- The table is always light: it ignores the system color scheme (`prefers-color-scheme`) and your app's `dark:` variant, and sets `color-scheme: light` so date pickers, selects and scrollbars stay light too.
- On narrow screens the toolbar stacks and the table scrolls sideways inside its own box.

#### Export

```ruby
export_formats :csv, :xlsx, :json           # the export button's formats (default: CSV); :xlsx needs the caxlsx gem
max_export_rows 50_000                      # refuse bigger exports (default: config.max_export_rows)
on_export { |export| AuditLog.create!(user: export.controller.current_user, table: export.table.name, rows: export.rows) }

export_columns :name, :email, :created_at   # default list, and the only columns that can be exported
column :internal_note, exportable: false    # never exported
```

The export contains the columns the user sees, in the order they see them; action columns are never exported. See [Export](#export-csv-excel-json).

#### Large tables

```ruby
# Skip SELECT COUNT(*): only previous/next, no total or page numbers
countless
```

What gets slower as a table grows (times measured with 1M rows):

- **Sorting.** `default_sort` and every sortable column become an `ORDER BY` on the filtered rows: index the columns people sort by. A virtual (aggregate) column cannot be indexed and is computed for every row on each sort (about 1 s for a `comments_count` column over 1M posts on PostgreSQL).
- **Deep pages.** Pages use `OFFSET`, so page 5,000 reads and skips 500,000 rows first (0.3 s on PostgreSQL, 5 s on SQLite). `countless` drops the `COUNT(*)`, not the offset; search and filters are the way to reach old rows.
- **Search and `contains` filters** are `LIKE '%...%'` (`ILIKE` on PostgreSQL), which a regular index cannot serve: each search scans the table (about 0.3 s).
- **Select filter options** from a Proc (`-> { User.distinct.pluck(:company) }`) run on every page load. Add `filter_options_cache: 5.minutes` when they come from a big table. An [association column](#association-columns)'s options read the foreign key of the query's rows on every page load: index the foreign key.
- **Sorting by an association column** runs a sub-select per matching row (a primary key lookup each), like a join would cost; searching one reads the associated table once per search word.
- **Exports** count their rows first (one `COUNT`, stopping past `max_export_rows` when there is one), then run the query once and stream CSV and JSON in batches of 1,000 rows: a cursor on PostgreSQL (one transaction stays open while the file downloads), a stepped statement on SQLite. The app's memory does not grow with the row count. XLSX is built in memory before it is sent, so give tables that offer it a `max_export_rows`. A relation that eager loads (`eager_load`, or `includes` with `references`) is still exported with `LIMIT`/`OFFSET` batches, which get slower as the export goes on.
- **Scope tab counts and footer totals** are queries of their own on every load of the table (a `COUNT` per tab besides the current one, one query for all the totals). Give Active Record an async query executor and they run on other database connections while the page's own count and rows load:

  ```ruby
  # config/application.rb
  config.active_record.async_query_executor = :global_thread_pool
  ```

  A page with four tabs and two totals takes 57 ms instead of 82 ms over 100,000 PostgreSQL rows, 68 ms instead of 124 ms over 1M. Each of those queries holds a connection while it runs, so the pool (`max_connections`, `pool` before Rails 8.1, in `database.yml`) needs room for the executor's threads (`config.active_record.global_executor_concurrency`, default 4) besides the app's own, and settings your app makes on its request's connection (a `search_path` per tenant, a session variable) do not reach them. Without an executor, and inside a transaction (Active Record runs no async query there), they run one after another.
- **Infinite scroll** keeps every loaded row in the page. Thousands of rows work (a column change with 5,000 rows loaded takes about 0.4 s), but each one costs browser memory: pagination suits tables people read deep into.

To measure your own changes on big tables: `ruby script/benchmark.rb --help` (seeds 100k or 1M rows on PostgreSQL or SQLite and times every endpoint; `--browser` times infinite scroll in headless Chrome).

#### Batch actions

Row checkboxes plus an action bar. An action either sends the selected ids to your own endpoint
(`url:`), or is run by the engine on the selected rows (`handler:`):

```ruby
batch_actions do
  # Your endpoint gets params[:ids] (an Array of strings)
  action :feature, label: "Feature", url: "/posts/batch", method: :patch, color: :primary
  action :delete,  label: "Delete",  url: "/posts/batch", method: :delete, color: :danger,
                   confirm: "Delete %{count} posts?"

  # Run by the engine: no route or controller of yours
  action :archive, handler: ->(posts) { posts.update_all(archived_at: Time.current) }

  # Only for the rows it applies to
  action :publish, if: ->(post) { post.draft? },
                   handler: ->(posts) { posts.update_all(status: "published") }

  # Asks for values in a dialog first
  action :move, label: "Move", confirm: "Move %{count} posts?",
                fields: { category: { as: :select, options: Category.names, required: true }, note: :textarea },
                handler: ->(posts, fields, controller) {
                  posts.update_all(category: fields[:category])
                  "Moved #{posts.size} posts to #{fields[:category]}"
                }
end

batch_action :reindex, handler: ->(posts) { SearchIndex.update(posts) } # adds one action to the list

# Checkboxes only (read the selection from your own JavaScript)
checkbox_column
checkbox_column id_method: :uuid   # the value a row's checkbox sends (default :id)
```

`color:` is one of `:default`, `:primary`, `:success`, `:warning`, `:danger`; `method:` (for `url:`
actions) is one of `:get`, `:post`, `:put`, `:patch`, `:delete`. `confirm:` asks before the action runs
(`%{count}` is the number of rows it applies to). Every action is an `Infotable::BatchAction`
(`PostsTable.batch_action_list`, `PostsTable.find_batch_action(:move)`); a mistake in a definition
raises `ArgumentError` when the table is defined.

**`handler:`** actions post to the engine (`POST /infotable/tables/:name/batch_actions/:action`), which
checks the table's `authorize`, finds the selected rows through the table's `query` under the current scope
tab, filters and search (a row the user cannot see is never touched), runs the action's `if:` again on
each of them, and calls the handler with:

- `records`: the rows, as a relation of the model by primary key (`update_all`, `find_each`, `each`...),
- `fields`: the values of the action's `fields:` (strings; an unticked checkbox is `"0"`),
- `controller`: the engine's controller (`current_user`, `params`...).

The handler may take fewer arguments (`->(posts) { }`). A String it returns is the message shown above the
table (`{ alert: "..." }` shows an alert); otherwise the message is "Archive: 12 rows", plus how many
selected rows the action's `if:` skipped. Then the table reloads in place and the selection is cleared.

**`if:`** gets the record (and the controller, if it takes two arguments) and runs once per row as the rows
render, so keep it cheap. The bar shows how many of the selected rows each such action applies to
("Publish 2 of 5") and disables the action when it applies to none (with every matching row selected
only the engine knows, so the bar shows no count). The browser's count is a hint: the
engine checks `if:` again for a `handler:`. A `url:` action gets only the ids of the rows its `if:`
accepts, but your endpoint gets them from the browser, so check them there with
`PostsTable.batch_scope(:publish, params[:ids], self)`: the rows of the table's query among the ids that
the action's `if:` accepts (see [Write an endpoint for a `url:` action](docs/batch_actions.md#write-an-endpoint-for-a-url-action)).

**`fields:`** are the inputs of a `<dialog>` that opens before the action runs: a type (`:text`,
`:textarea`, `:number`, `:select`, `:checkbox`, `:date`, `:datetime`) or a Hash with `as:`, `label:`,
`options:` (an Array or a Proc, like `filter_options`; a select picks one of them) and `required:`. The
dialog shows `confirm:` and uses the editing dialog's theme slots (`dialog`, `dialog_title`, `form_label`,
`form_input`, `button`, `button_primary`). The engine checks the values again: a missing required value or a
choice the select does not offer leaves the dialog open with the error. A `url:` action gets them as
`params[:fields]`.

**How the selection travels.** The ids go in a JSON body (`{ "ids": [...], "fields": {...} }`), so
there is no limit on their number: form fields (`ids[]=`) stop at Rack's 4,096 parameters. Turbo
handles the answer like a form's: your endpoint redirects (use `status: :see_other`) or answers with a
Turbo Stream, and `params[:ids]` is the same Array as before. `put`, `patch` and `delete` go as a POST
with `X-HTTP-Method-Override` (what Rails' `_method` field does). A `get` action is a visit with the ids
in the URL, which gets long with thousands of rows: use another verb for large selections.

"Select all N matching" (once every loaded row is ticked) selects every row that matches the current
scope, filters and search without collecting their ids; unticking a row leaves it out. A `handler:`
action then sends only the table's state and the engine finds the rows itself. A `url:` action fetches the
ids when it runs, at most `config.max_select_all` of them (default 50,000, about 500 KB of JSON, under
nginx's 1 MB default `client_max_body_size`); with more rows than that, the user is asked before only the
first ones (in the table's order) are sent.

The table fires `infotable:selection-changed` on each change with `detail: { table, ids, all, count }`:
the ticked ids, or with every matching row selected `all: true`, the rows' `count` and no ids.

[docs/batch_actions.md](docs/batch_actions.md) compares `handler:` and `url:`, walks through a handler and an
endpoint, and lists what the engine checks and what your endpoint must check. The dummy app's `/moderation`
page (`test/dummy/app/infotable/moderation_posts_table.rb`) has both kinds of action.

#### Table Height

```ruby
# Override global height settings for this table
table_min_height "500px"
table_max_height "700px"

# Or size the table to the window: it grows until its bottom (with the pagination) sits
# 16px above the bottom of the viewport, and follows window resizes. table_min_height is the floor.
table_height :fill
table_height :fill, offset: 32   # keep 32px free below
```

#### Infinite Scroll

```ruby
# Enable infinite scroll (replaces pagination)
infinite_scroll true
```

#### Row Links

Make entire rows clickable:

```ruby
# Dynamic URL based on record
row_link ->(record) { "/users/#{record.id}" }

# Static URL
row_link "/users/show"
```

Features:
- Click row to navigate
- Cmd/Ctrl+Click to open in new tab
- Ignores clicks on buttons, links, and inputs (the [row_detail](#expandable-rows) toggle too)

#### Row click, classes and data attributes

```ruby
# Style rows by their data (write the Tailwind classes out in full so they are generated)
row_class ->(order) { "bg-red-50" if order.overdue? }

# data-* attributes on the <tr>, e.g. for your own Stimulus controller
row_data ->(post) { { post_id: post.id, status: post.status } }   # data-post-id, data-status

# Rows fire a cancelable `infotable:row-click` event (needs no row_link)
row_click
```

Every row also gets `id="<dom_id>"` (`order_42`), so Turbo Streams can target it (`turbo_stream.replace dom_id(order)`, `broadcasts_to`). Rows without a record id are left without one.

Clicking a row (not a link, button or input inside it) first dispatches `infotable:row-click` on the `<tr>`, with `detail: { id, url, data, originalEvent }`. If nothing calls `preventDefault()` and the table has a `row_link`, the click then falls back to following it, so the two compose:

```js
document.addEventListener("infotable:row-click", event => {
  if (event.detail.data.status === "locked") event.preventDefault()   // no navigation for locked rows
  else openPreview(event.detail.data.postId)                          // ...or handle it yourself
})
```

#### Row Size

Control table row padding and text size with three options. `row_size` replaces the padding and text size of the table's [theme](#themes--styling); without it the theme decides.

```ruby
# Slim - Compact padding (px-2 py-1) with smaller text
row_size :slim

# Mid - Medium padding (px-4 py-2.5) - default text size
row_size :mid

# Default - Full padding (px-6 py-4) with normal text, as the :default theme has
row_size :default
```

**Deprecated:** `slim_rows true` still maps to `row_size :slim` (`slim_rows false` leaves the size to the theme), but it prints a deprecation warning and goes away in 2.0. Use `row_size :slim`.

**Visual comparison:**
- **Slim**: Minimal padding, smaller text - ideal for dense data tables
- **Mid**: Moderate padding, normal text - balanced appearance
- **Default**: Generous padding, normal text - comfortable reading

#### Toolbar

```ruby
toolbar :rail   # :header (default) or :rail
```

`:rail` hides the header bar and puts filters (with a badge of active filters), columns, export and refresh on a slim vertical rail at the table's right edge. Search moves to the top of the drawer.

#### Filters Button Visibility

Show or hide the filters button:

```ruby
show_filters_button false  # Hide filters button
```

#### Title and empty cells

```ruby
table_title "Orders"                   # default: the class name, "Orders Table"
table_subtitle "Every order of the account"
nil_value "n/a"                        # a nil value (default: config.nil_value, "-")
empty_value ""                         # an empty string (default: config.empty_value, "-")
```

The view helper's `title:` and `subtitle:` win over these for one rendering. Boolean, action and avatar cells format `nil` themselves and ignore `nil_value`.

---

## Themes & styling

A theme is the set of Tailwind classes a table renders with: one class string per element ("slot"). Three themes ship with the gem:

| Theme | Look |
|-------|------|
| `:default` | The look InfoTable always had: gray header bar, `text-sm` cells with generous padding, row rules, gray hover |
| `:compact` | Dense data grid: `text-xs` text in rows under 30px high, hairline rules, small uppercase header, slim toolbar and pagination, no shadow |
| `:comfortable` | Readability first: `text-base` with a 28px line height, roomy cells, zebra rows instead of rules, a white header with dark semibold labels, larger controls |

The dummy app (see [Running the demo app](#running-the-demo-dummy-app)) has a `/themes` page with one table in all three.

```ruby
# config/initializers/infotable.rb: every table
config.theme = :compact

# app/infotable/orders_table.rb: one table
class OrdersTable < Infotable::Base
  theme :comfortable
end
```

### Changing parts of a theme

Pass slots to replace them; the rest of the theme stays. A name-less `theme` replaces slots on the inherited theme (or `config.theme`):

```ruby
class OrdersTable < Infotable::Base
  theme :compact, th: "text-[11px]/4 font-bold uppercase tracking-wider text-gray-700",
                  row: "border-t border-gray-200 first:border-t-0 hover:bg-amber-50"
end

class ArchivedOrdersTable < OrdersTable  # inherits :compact and the replaced slots
  theme td: "text-gray-500"              # ...and greys out the cells
end
```

`row_size :slim / :mid / :default` replaces the `header_padding`, `cell_padding` and `text_size` slots; slots you name in `theme` win over it. Subclasses inherit the theme, its replaced slots and `row_size`.

### Letting users pick a theme

```ruby
class OrdersTable < Infotable::Base
  theme_switcher                        # compact, default and comfortable
  # theme_switcher :default, :brand     # or the themes you name (registered ones too)
end
```

The Columns tab of the drawer gets a "Density" choice. The browser remembers it per table (`localStorage`, key `infotable_theme_<table>`) and sends it as `?theme=` with every request of the table: pages, sorting, filters, infinite scroll, editing and footer totals render in it. The server only accepts registered theme names; anything else renders the table's own theme. The page around the rows (header bar, toolbar buttons, search box, dialog) switches in the browser, from the classes of the offered themes. Until the user picks one, the table shows its own theme (or the `theme:` of the [view helper](#available-options)). The choice replaces the theme and `row_size`; slots the table replaced in `theme` still apply. `config.theme_switcher = true` gives every table the switcher.

With the switcher the table's frame starts `loading="lazy"`, and the `infotable--theme-switcher` Stimulus controller (registered by the installer; manual setups: see [Installation](#installation)) applies the stored choice before the frame loads, so the table renders once.

On one page you can also pick the theme for one rendering: `<%= infotable :orders_table, theme: :compact %>`.

### Your own theme

Register it once and use it like a built-in one. `base:` (default `:default`) gives every slot you leave out:

```ruby
Infotable.configure do |config|
  config.register_theme :brand, base: :comfortable,
    th: "text-sm font-semibold text-brand-900",
    page_current: "min-w-11 h-11 px-3 text-base font-semibold rounded-lg bg-brand-600 text-white border border-brand-600"
  config.theme = :brand
end
# or anywhere at boot: Infotable::Themes.register :brand, base: :comfortable, ...
```

Tailwind only generates classes it finds in your sources, so write them out in full in a file Tailwind scans. The built-in themes live in `lib/infotable/themes.rb`, which the engine's Tailwind entry point already scans; read it for every slot's classes. `Infotable::Themes.fetch(:compact)[:th]` returns one slot, `Infotable::Themes.names` the themes there are.

### Slots

| Slot | Element |
|------|---------|
| `container` | The card around the table (background, border, radius, shadow) |
| `header_bar`, `title`, `subtitle` | The bar above the table and its texts |
| `search`, `button` | The search box and the toolbar buttons (Export, Filters) |
| `table`, `thead` | The `<table>` (rules between header and body) and `<thead>` |
| `th`, `th_bg`, `header_padding` | Header labels, header cell background (also behind the select-all checkbox), header cell padding |
| `row` | Each `<tr>`: rules, hover, stripes |
| `td`, `cell_padding`, `text_size` | Body cells: color, padding, text size |
| `pinned_cell` | Classes a pinned column's cells get: an opaque background that follows the row (hover, stripes, keyboard focus) |
| `row_focus` | A row focused from the keyboard (`focus-visible:` classes; the [keyboard controller](#keyboard-navigation) adds them to the rows) |
| `scope_bar`, `scope_tab`, `scope_tab_active`, `scope_count` | The [scope tabs](#scope-tabs): the bar, a tab, the current tab, the row count in a tab |
| `footer`, `footer_label` | Footer total cells (an opaque background: the footer sticks over the rows) and the "Sum" / "Avg" label of a total |
| `pagination`, `pagination_text`, `pagination_select` | The pagination bar, its texts and the rows-per-page select |
| `page_link`, `page_current`, `page_nav`, `page_nav_disabled` | Page number links, the current page, Previous/Next, and Previous/Next when there is nowhere to go |
| `editable_cell`, `cell_editor`, `editor_error` | An editable cell (hover, focus ring), the field that replaces its content while editing (its negative margins line the text up with the cell's), the error under it |
| `row_edit_button` | The pencil button at the start of a row (`edit_mode :modal` / `:both`) |
| `dialog`, `dialog_title`, `form_label`, `form_input`, `button_primary` | The edit dialog, its title, labels, inputs and the Save button (Cancel uses `button`) |
| `detail_toggle`, `detail_row`, `detail_cell` | The [row_detail](#expandable-rows) chevron at the start of a row (`aria-expanded:` classes style it open), the detail row below and its one cell |

Layout classes (sticky header, widths, flex) stay in the views. `row_class` backgrounds win over the comfortable theme's stripes (the stripe selector has no specificity), but pinned cells keep the theme's `pinned_cell` background. The stripes count table rows only (`:nth-child(even of .infotable-row)`), so an open detail row does not shift them.

---

## Formatters

Formatters customize how values are displayed.

### Built-in Formatters

#### 1. Date Formatter (`:date`)

```ruby
column :created_at,
  type: :datetime,
  formatter: :date,
  formatter_options: { format: :short }  # :short, :long, :datetime
```

#### 2. Currency Formatter (`:currency`)

```ruby
column :price,
  type: :decimal,
  formatter: :currency,
  formatter_options: { precision: 2 }
```

#### 3. Boolean Formatter (`:boolean`)

```ruby
column :active,
  type: :boolean,
  formatter: :boolean
```

Displays checkmark (✓) for true, X (✗) for false.

#### 4. Badge Formatter (`:badge`)

```ruby
column :status,
  type: :badge,
  formatter: :badge,
  formatter_options: {
    colors: {
      "active" => "green",
      "inactive" => "gray",
      "pending" => "yellow"
    }
  }
```

Available colors: `green`, `red`, `yellow`, `blue`, `indigo`, `purple`, `pink`, `gray`, `cyan`

#### 5. Action Formatter (`:action`)

```ruby
column :actions,
  type: :action,
  formatter: :action,
  formatter_options: {
    actions: [
      {
        label: "View",
        url: ->(record) { "/users/#{record.id}" },
        color: "primary"  # primary, secondary, danger
      },
      {
        label: "Delete",
        url: ->(record) { "/users/#{record.id}" },
        method: :delete,
        color: "danger",
        confirm: "Are you sure?"
      }
    ],
    style: :buttons  # :buttons (default), :links or :dropdown (a keyboard-friendly menu, no JavaScript)
  }
```

`method:` and `confirm:` use Turbo (`data-turbo-method`, `data-turbo-confirm`). Labels are HTML-escaped.

Rows render inside the table's own `<turbo-frame>`, so every action link gets `data-turbo-frame="_top"` and navigates the whole page (a plain link would end in Turbo's "Content missing"). To load an action into another frame (a modal, a side panel), pass it: `{ label: "Edit", url: ..., data: { turbo_frame: "modal" } }`.

#### 6. Link Formatter (`:link`)

```ruby
column :website, formatter: :link, formatter_options: { external: true }   # the value is the URL

column :email,
  formatter: :link,
  formatter_options: { url: ->(record) { "mailto:#{record.email}" } }       # email / phone: mailto: and tel:

column :name,
  formatter: :link,
  formatter_options: { url: ->(record) { user_path(record) } }              # Proc (run in the view), Symbol or String
```

Only relative URLs, `http(s)`, `mailto` and `tel` are linked (`javascript:` and friends render as plain text). Options: `url`, `label`, `external` (`target="_blank"` + `rel="noopener noreferrer"`), `class`, `data` (data-* attributes). Like action links, the link navigates the whole page (`data-turbo-frame="_top"`) unless `data: { turbo_frame: "..." }` names another frame.

#### 7. Avatar Formatter (`:avatar`)

```ruby
column :avatar_url,
  formatter: :avatar,
  formatter_options: { name: ->(record) { record.name }, size: :md }   # :sm, :md, :lg
```

The value is the image URL; without one, the initials of `name` are shown on a coloured disc. `label: false` hides the name next to the picture.

#### 8. Percent Formatter (`:percent`)

```ruby
column :completion, formatter: :percent, formatter_options: { precision: 1, bar: true }
```

Options: `precision` (default 0), `scale: :percent` (0-100, default) or `:ratio` (0-1), `bar` (small progress bar).

#### 9. Number Formatter (`:number`)

```ruby
column :views_count, formatter: :number, formatter_options: { compact: true }          # 1.5k, 3.4M
column :latency,     formatter: :number, formatter_options: { unit: "ms", precision: 1 }
column :stock,       formatter: :number, formatter_options: { zero: "-" }
```

Options: `precision`, `delimiter` (`","`), `separator` (`"."`), `unit` (appended), `compact`, `zero` (shown instead of 0).

#### 10. Tags Formatter (`:tags`, alias `:list`)

```ruby
column :roles,
  formatter: :tags,
  formatter_options: { limit: 3, colors: { "admin" => "red" } }

# several values in a cell that is not an attribute: use `value:`
column :labels, value: ->(post) { post.tags.map(&:name) }, formatter: :tags, formatter_options: { limit: 2 }
```

The value is an Array, a relation or a comma separated string; each item is a small badge. `limit` shows N items and "+M" (the rest is in its tooltip), `label: ->(item) { item.name }` picks the text, `colors` maps item to badge colour (as in `:badge`), `separator: ", "` renders plain text instead of badges. The CSV and XLSX exports join the items with `", "`; JSON keeps them as an array.

#### 11. Truncate Formatter (`:truncate`)

```ruby
column :description, formatter: :truncate, formatter_options: { length: 80 }
```

Long text is cut to `length` (default 60, `omission` default `"…"`); the full text is in the cell's tooltip.

#### 12. Image Formatter (`:image`)

```ruby
column :photo_url,
  formatter: :image,
  formatter_options: { size: :md, alt: ->(record) { record.name }, link: true }   # :sm (32px), :md (48px), :lg (64px)
```

A square thumbnail (use `:avatar` for round pictures). Only http(s) and relative URLs are rendered. `link: true` opens the full image in a new tab.

#### 13. Filesize Formatter (`:filesize`)

```ruby
column :byte_size, formatter: :filesize        # 1536 => "1.5 KB"
```

`precision` is the number of significant digits (default 2).

#### 14. Duration Formatter (`:duration`)

```ruby
column :duration_seconds, formatter: :duration                                        # 3900 => "1h 05m"
column :duration_seconds, formatter: :duration, formatter_options: { format: :long }  # "1 hour 5 minutes"
```

The value is in seconds. `parts` limits how many units are shown (default 2). Translated through `infotable.formatters.duration` (Polish plural forms work out of the box).

The Date formatter's `format: :relative` keeps the exact time in a tooltip, and the Currency formatter takes `unit`, `precision`, `delimiter` and `separator` from your locale (`number.currency.format`) for whatever you do not pass.

### Custom Formatters

#### Lambda/Proc Formatter

```ruby
column :name,
  formatter: ->(value, record) { content_tag(:strong, value) }
```

The lambda receives:
- `value` - Column value
- `record` - Full record object

The returned string is rendered as-is when you mark it `html_safe`, so escape anything that comes from user data: `safe_join(["<strong>".html_safe, value, "</strong>".html_safe])` or `content_tag(:strong, value)`.

#### Hash Formatter

```ruby
column :status,
  formatter: {
    type: :badge,
    options: { colors: { "active" => "green" } }
  }
```

### Cells from partials

When a cell needs real markup (an avatar with a name, a status with an icon, a few buttons), render it with a partial of your app:

```ruby
column :status, partial: "orders/status"
```

```erb
<%# app/views/orders/_status.html.erb %>
<span class="<%= value == "late" ? "text-red-700" : "text-gray-700" %>"><%= value.humanize %></span>
<%= link_to "Track", order_tracking_path(record) if record.shipped? %>
```

- Locals: `record` (the row's record), `value` (the raw cell value: the attribute, or what `value:` returns, `nil` included) and `column` (the column's definition, e.g. `column[:name]`).
- The partial renders every cell of the column: on pages, rows added by infinite scroll, a row re-rendered after an [edit](#editing) or a [live update](#live-updates). It runs in the engine's view, so your app's route helpers need `main_app.` (`main_app.order_tracking_path(record)`); your app's helpers are there when `parent_controller` is your `ApplicationController` (the installer sets it).
- [Exports](#export-csv-excel-json) (CSV, JSON and XLSX) and [footer totals](#footer-totals) use the raw value, not the partial.
- `partial:` and `formatter:` cannot be combined; the table definition raises `ArgumentError`.
- A partial per cell costs a template render each: fine for a page of rows, keep it simple on tables with hundreds of rows per page.

---

## Filters

### Filter Types

Filters are automatically enabled for columns with `filterable: true`.

#### Text Filter (`:text`)

```ruby
column :name,
  filterable: true,
  filter_type: :text
```

Operators: Contains, Exact match, Does not contain, Starts with, Ends with, Is empty, Is not empty

#### Number Filter (`:number`)

```ruby
column :age,
  filterable: true,
  filter_type: :number
```

Operators: Between, Equals, Does not equal, Greater than, Greater than or equal, Less than, Less than or equal, Is empty, Is not empty

#### Date Filter (`:date`)

```ruby
column :created_at,
  filterable: true,
  filter_type: :date
```

Operators: On, Before, After, Between, Is empty, Is not empty

Quick picks: Today, Yesterday, Last 7 days, Last 30 days, This month, Last month, This year. They are buttons above the date inputs and options of the operator select, and the operator is what the request sends (`filters[created_at][op]=last_7_days`). The server turns it into whole days counted from today in `Time.zone` on every request, so a link kept in the address bar (`url_state`) or a bookmark still means "the last 7 days" tomorrow. "Last 7 days" and "Last 30 days" include today; "This month" and "This year" are the whole calendar month and year. On a `:datetime` column a day starts and ends in `Time.zone`. The chip shows the quick pick's name. `Infotable::DatePresets` lists them.

#### Select Filter (`:select`)

```ruby
column :status,
  filterable: true,
  filter_type: :select,
  filter_options: ["active", "inactive", "pending"]

# Or with dynamic options (Proc)
column :company,
  filterable: true,
  filter_type: :select,
  filter_options: -> { Company.pluck(:name) }

# Or with custom label/value pairs
column :status,
  filterable: true,
  filter_type: :select,
  filter_options: [["Active", "active"], ["Inactive", "inactive"]]
```

Every select filter starts with "Is" / "Is not". "Is not" (`filters[status][op]=not_in`) keeps the rows whose value is none of the chosen ones, rows without a value included, and its chip reads "Status: Is not archived". A multi-select sends its values as `filters[status][value][]`; links with the older `filters[status][]` still work. For a `belongs_to`, see [Association columns](#association-columns).

#### Boolean Filter (`:boolean`)

```ruby
column :active,
  filterable: true,
  filter_type: :boolean
```

Options: All, True, False, Empty, Not empty

### Auto-apply Filters

Control filter application behavior:

```ruby
# config/initializers/infotable.rb: every table
config.autofilter = true  # Apply filters automatically (debounced)
config.autofilter = false # Require "Apply Filters" button click
```

```erb
<%# One rendering of a table %>
<%= infotable :users_table, autofilter: false %>
```

---

## View Helpers

### Basic Usage

```erb
<%= infotable :users_table %>
```

### Available Options

```erb
<%= infotable :users_table,
    title: "Active Users",
    subtitle: "Currently logged in users",
    autofilter: false,
    per_page: 50,
    per_page_options: [25, 50, 100],
    drawer_position: :left,
    drawer_width: "500px",
    theme: :default
%>
```

| Option | Type | Description |
|--------|------|-------------|
| `title` | String | Table title (defaults to table class name) |
| `subtitle` | String | Optional subtitle (not shown if nil) |
| `autofilter` | Boolean | Override global autofilter setting |
| `per_page` | Integer | Override default per page |
| `per_page_options` | Array | Override per page options |
| `drawer_position` | Symbol | Override drawer position |
| `drawer_width` | String | Override drawer width |
| `theme` | Symbol | This rendering's theme (a registered name; unknown names raise `ArgumentError`). It replaces the table's theme and `row_size`, its replaced slots still apply. With the [theme switcher](#letting-users-pick-a-theme) it is the starting point until the user picks one |

---

## Internationalization (i18n)

InfoTable includes English, Polish, German, French, Spanish, Greek and Italian translations. Any key can be overridden in your app.

### Set Locale

```ruby
# config/application.rb
config.i18n.default_locale = :en
config.i18n.available_locales = [:en, :pl]

# Or per-request
class ApplicationController < ActionController::Base
  before_action :set_locale

  def set_locale
    I18n.locale = params[:locale] || I18n.default_locale
  end
end
```

### Available Languages

- English (`:en`) - Default
- Polish (`:pl`), German (`:de`), French (`:fr`), Spanish (`:es`), Greek (`:el`), Italian (`:it`)

### Customize Translations

Override translations in your app:

```yaml
# config/locales/infotable.en.yml
en:
  infotable:
    table:
      buttons:
        export_csv: "Download CSV"
```

### Add Another Language

```yaml
# config/locales/infotable.pt.yml
pt:
  infotable:
    table:
      buttons:
        export_csv: "Exportar CSV"
        filters: "Filtros"
      # ... see config/locales/en.yml for full structure
```

See [docs/i18n.md](docs/i18n.md) for complete translation documentation.

---

## Advanced Features

### Column Visibility & Ordering

Users can:
- Show/hide columns
- Drag to reorder columns
- Pin columns to left or right
- Reset to defaults

Changes persist in localStorage per table.

### Pinned Columns

Pin columns by default:

```ruby
column :id, pinned: :left   # Pin to left
column :actions, pinned: :right  # Pin to right
```

Users can also pin/unpin columns via the UI.

### Sticky Header

Table headers remain visible while scrolling through table content.

### Keyboard navigation

Every table can be used from the keyboard. Tab reaches one row (the rest are skipped, so the table is a single stop); then:

| Key | On a row | On an editable cell |
|-----|----------|---------------------|
| Up / Down | Previous / next row (past open detail rows) | Same column in the previous / next row |
| Home / End, PageUp / PageDown | First / last row, a screenful up / down | |
| Right / Left | Right opens the row's [detail](#expandable-rows), then goes into its first editable cell; Left closes the detail | Next / previous editable cell (Left from the first goes back to the row) |
| Enter | Follows the `row_link`, or fires `infotable:row-click` (`row_click`); Ctrl/Cmd+Enter opens the link in a new tab | Edits the cell (F2 too, see [Editing](#editing)) |
| Space | Ticks the row's checkbox | |
| Escape | Leaves the table | Back to the row |

`/` anywhere in the table (outside a field) jumps to the search box, opening the drawer with `toolbar :rail`; Escape there goes back to the row you were on. The focused row is outlined with the theme's `row_focus` [slot](#slots); the row stays clear of the sticky header and footer as it scrolls into view. The `infotable--keyboard` Stimulus controller does this; the installer registers it (manual setups: see [Installation](#installation)).

### Export (CSV, Excel, JSON)

The export button downloads every row that matches the current scope, filters, search and sort (all pages, not just the one on screen), with the columns the user sees, in their order. A table offers CSV unless it says otherwise:

```ruby
export_formats :csv, :xlsx, :json
```

With one format the toolbar has an "Export CSV" button; with several, an "Export" menu with a link per format (on the rail, the export icon opens it). The links are `GET /infotable/tables/:name/export.:format` with the table's params; a format the table does not offer is a 404.

| Format | File |
|--------|------|
| `:csv` | A header row of labels, then the raw values (formatters are for the screen): dates and times in ISO 8601, `true`/`false`, lists joined with `", "`, `nil` and `""` as the table's `nil_value` / `empty_value`. Text that a spreadsheet would run as a formula (`=`, `+`, `-`, `@` at the start, except plain numbers) gets a leading `'`. Streamed. |
| `:json` | An array with an object per row, keyed by column name. Values keep their type: numbers, booleans, `null`, lists as arrays; times and dates are ISO 8601 strings and decimals strings, as Rails encodes them. Streamed. |
| `:xlsx` | One sheet named after the table, with a bold header row that stays in view. Numbers, booleans, dates and times are Excel values; text is always text (`"00123"` stays `00123`, `"=1+1"` is never run as a formula); `nil` is an empty cell. Built in memory. A sheet holds 1,048,575 rows, so an XLSX export of more rows is refused like one over the [row limit](#row-limit). |

XLSX needs the [caxlsx](https://github.com/caxlsx/caxlsx) gem, which is not a dependency of infotable:

```ruby
# Gemfile
gem "caxlsx"
```

Without it, `export_formats :xlsx` raises `Infotable::Error` (with the line to add) when the table is loaded.

#### Row limit

```ruby
max_export_rows 50_000   # per table; config.max_export_rows for every table; nil: no limit
```

An export of more rows is refused, not cut short: a cut file looks like the whole result, and nothing in a CSV or JSON file could say otherwise. When the table shows a row count, a click on the export button shows "More than 50,000 rows match. Narrow the search or filters to export them." above the rows and no download starts. Without a count on screen (`countless`), or for a request from elsewhere, the endpoint answers the same text as a `422`. Before it writes anything, the endpoint counts the matching rows, reading at most the limit plus one. A table's `max_export_rows nil` lifts a global limit for that table.

#### Audit log

`on_export` runs before every export is sent, with an `Infotable::Export::Context`:

```ruby
on_export do |export|
  ExportLog.create!(
    user: export.controller.current_user,
    table: export.table.name,   # the table class
    format: export.format,      # :csv, :xlsx or :json
    rows: export.rows,          # rows in the file
    columns: export.columns,    # column names, in file order
    filters: export.filters,    # { "status" => { "value" => "active" } }
    search: export.search,      # String or nil
    sort: export.sort,          # [["created_at", "desc"]] (the default_sort when the user chose none)
    scope: export.scope         # the scope tab's name, or nil
  )
end
```

An exception in the block stops the export (no audit entry, no file). A refused export does not call it. For every table at once, subscribe to [`export.infotable`](#instrumentation).

### Footer totals

`aggregate:` puts a total under a column, in a footer that stays at the bottom of the rows area:

```ruby
column :total, type: :decimal, formatter: :currency, aggregate: :sum
column :quantity, type: :integer, aggregate: :avg
column :shipped_at, type: :datetime, formatter: :date, aggregate: :max
column :email, aggregate: :count        # rows with an email (NULLs are not counted)
```

- The totals cover every row that matches the current filters, search and scope, not just the page on screen. They come from one SQL query per load: the table's query becomes a sub-select and each total is `SUM(...)`, `AVG(...)` and so on over it. A query that picks its rows with `limit` keeps its order, so a "top 10" table totals those 10.
- The value goes through the column's formatter (a Proc formatter gets `nil` as the record), except `:count`, which is a plain number. An average of a column without a formatter is rounded to 2 decimals.
- Plain columns are aggregated as `table.column`, `sql:` columns by their expression, and `virtual:` columns of a grouped query by their alias (so `aggregate: :sum` on a `COUNT(...)` column adds up the groups). `query_sql` tables work the same way. A `value:` or action column needs `sql:`, or the table definition raises `ArgumentError`.
- Cost: the query reads every matching row on each load of the table (pages and sorting too), like the page total does. On 100,000 rows it took about 12 ms on PostgreSQL and 6 ms on SQLite (a full scan; filters that use an index make it cheaper).
- The footer cells follow the user's column order, visibility, widths and pins. After an inline or modal edit the footer is reloaded (`GET tables/:table_name/footer` with the table's filters), so the totals stay right. An export has no totals row.
- Styling: the `footer` and `footer_label` [theme slots](#slots).

---

## Editing

Mark columns `editable:` and users can change them in the table. A save goes through your model's validations and answers with a Turbo Stream that re-renders the row.

```ruby
class OrdersTable < Infotable::Base
  query { Order.where(account: Current.account) }

  column :number                                              # not editable
  column :notes,  type: :text, editable: true                 # a textarea, picked from the type
  column :status, type: :badge, filter_options: %w[new paid shipped], editable: true   # a select of the filter options
  column :total,  type: :currency, editable: { input: { min: 0 } }
  column :title,  editable: { required: true, input: { maxlength: 120 } }
  column :customer, value: ->(order) { order.customer.name },
                    editable: { attribute: :customer_id, as: :select, options: -> { Customer.pluck(:name, :id) } }

  edit_mode :both                                   # :inline (default), :modal or :both
  authorize_edit { |controller, order| order.open? && controller.current_user.can_edit?(order) }
  on_update { |order, attributes, controller| order.update(attributes.merge(edited_by: controller.current_user)) }
end
```

| `editable:` key | Default | |
|-----|---------|---|
| `as` | From the column type: `:text` columns get a textarea, `:boolean` a checkbox, `:date`/`:datetime` date pickers, numbers (`:integer`, `:decimal`, `:currency`, `:percent`...) a number field, columns with `filter_options` a select, the rest a text field | `:text`, `:textarea`, `:number`, `:select`, `:checkbox`, `:date`, `:datetime` |
| `options` | The column's `filter_options` | A select's choices: an Array (`%w[a b]` or `[["Label", value]]`) or a Proc run in the view. A save with any other value is refused |
| `attribute` | The column name | The record attribute written. Needed for `virtual`, `value:` and action columns |
| `required` | `false` | The browser asks for a value before saving |
| `input` | `{}` | Extra HTML attributes of the field (`maxlength`, `min`, `step`, `placeholder`...) |

Unknown keys and an `as:` that cannot work (a select without options, a computed column without `attribute:`) raise `ArgumentError` when the table is defined. Subclasses inherit `edit_mode`, `authorize_edit` and `on_update`.

**Inline** (`edit_mode :inline`): double-click an editable cell, or focus it (Tab) and press Enter or F2. Enter or leaving the field saves, a select or checkbox saves when it changes, Escape puts the cell back. A textarea saves with Ctrl/Cmd+Enter. A validation error shows under the field, which stays open. Clicks on editable cells do not follow `row_link`.

**Modal** (`edit_mode :modal`): a pencil button at the start of each row opens a form with every editable column in a `<dialog>`. Save closes it, Escape or Cancel closes it without saving. `:both` gives both.

After a save the row is read again through the table's query, so computed columns update too (a row the edit took out of the query is removed). It keeps the user's column order, hidden and pinned columns, widths and checkbox, and fires `infotable:row-updated` (bubbles; `detail: { id, recordId, table }`):

```js
document.addEventListener("infotable:row-updated", (event) => console.log(event.detail.recordId))
```

**Security.** Editing uses two engine routes, `GET /tables/:table_name/rows/:id/edit` and `PATCH /tables/:table_name/rows/:id`, with the checks in this order:

1. The table's `authorize` (403).
2. The row is looked up through the table's own query (`query` / `query_sql`, with your scoping, and its `limit` / `offset`), so a row the user cannot see in the table is a 404.
3. `authorize_edit` (403). Rows it refuses render without edit controls, so it runs once per shown row: keep it cheap, or preload what it needs in the `query`.
4. Only the editable columns' attributes are accepted (only the edited cell's for an inline edit); everything else in the request is dropped. Never make an ownership or role column editable unless `authorize_edit` and your model guard it.
5. A select takes only one of its `options` (a Proc is run again for the save, in the same view context as for the form), and blank only where the select offers a blank option (the attribute is empty and the select is not `required`). Any other value is a 422 with an error on the attribute ("is not included in the list") and nothing is saved.
6. A number its column cannot hold (an integer past the column's size, a decimal past its precision: `numeric(8,2)` on PostgreSQL holds less than 10^6) is a 422 with "is invalid" on the attribute, and nothing is saved.

These checks guard the form, not your data: keep the model's own validations (`inclusion`, `numericality`, `presence`...), because other code paths write the same records.

The forms carry Rails' CSRF token, so the host app's forgery protection applies. Without `authorize_edit` every user who passes `authorize` can edit every row they can see.

Styling: the `editable_cell`, `cell_editor`, `editor_error`, `row_edit_button`, `dialog`, `dialog_title`, `form_label`, `form_input` and `button_primary` [theme slots](#slots). Texts are under `infotable.editing` in the locale files. The `infotable--editor` Stimulus controller must be registered (the installer does it; see [Installation](#installation) for manual setups).

---

## Expandable rows

`row_detail` puts a chevron at the start of each row. It opens a full-width row below, which loads the record's detail URL into a lazy `<turbo-frame>`:

```ruby
class OrdersTable < Infotable::Base
  query { Order.where(account: Current.account) }
  row_detail { |order| main_app.order_details_path(order) }   # or row_detail ->(order) { "/orders/#{order.id}/details" }
end
```

```ruby
# config/routes.rb
resources :orders do
  get :details, on: :member
end

# app/controllers/orders_controller.rb
def details
  @order = Current.account.orders.find(params[:id])   # the detail is your page: authorize it as one
end
```

```erb
<%# app/views/orders/details.html.erb: a frame request renders without your layout %>
<dl>...</dl>
<%= render @order.line_items %>
```

- The block gets the record and runs in the engine's view: use `main_app.` for your routes. A row whose block returns `nil` has no chevron.
- The detail is your own action and view. Turbo renders frame requests without your layout; the response's body goes into the row (a `<turbo-frame>` with the id Turbo sends in the `Turbo-Frame` header works too). An error status shows "The details could not be loaded." Links in the detail navigate the whole page (the frame has `target="_top"`).
- The frame loads when the row first opens; closing hides the row and keeps its content for the next open. Paging, sorting or filtering closes every detail.
- The detail row spans the visible columns and follows the user's column changes. A row re-rendered by an [edit](#editing) or a [live update](#live-updates) keeps its detail open; a row that goes away takes its detail with it. The chevron is a button, so a `row_link` does not fire, and "select all" counts rows, not details.
- Keyboard: Right on a focused row opens its detail (Right again goes into its editable cells), Left closes it, Up/Down skip detail rows. The chevron has `aria-expanded` and `aria-controls` and the label "Row details" (`infotable.row_detail` in the locale files).
- Styling: the `detail_toggle`, `detail_row` and `detail_cell` [theme slots](#slots). The table controller does the work: there is no new Stimulus controller to register.

## Live updates

`live_updates` keeps open pages in step with changes your app makes elsewhere (another user's edit, a background job). The page subscribes to the table's stream; your app broadcasts after a change:

```ruby
class OrdersTable < Infotable::Base
  query { |controller| Order.where(account: controller.current_account) }
  live_updates { |controller| controller.current_account }   # one stream per account; plain `live_updates`: one for the table
end

class Order < ApplicationRecord
  after_update_commit  { Infotable.broadcast_row_update(OrdersTable, self, to: account) }
  after_destroy_commit { Infotable.broadcast_row_remove(OrdersTable, self, to: account) }
  after_create_commit  { Infotable.broadcast_refresh(OrdersTable, to: account) }
end
```

| Call | What open pages do |
|------|--------------------|
| `Infotable.broadcast_row_update(TableClass, record, to: nil)` | A page that shows the row reads it again and replaces it; a page without it does nothing |
| `Infotable.broadcast_row_remove(TableClass, record, to: nil)` | The row (and its open detail) goes away |
| `Infotable.broadcast_refresh(TableClass, to: nil)` | The rows load again, with the user's search, filters, sort and page: for new records, whose place depends on each user's sort and filters |

- `to:` is what the `live_updates` block returns for the pages that should hear it (an account, a project, `[account, :admins]`). The table may be a class or a name (`:orders_table`). A table without `live_updates` raises `ArgumentError`.
- A broadcast names the row, never its data. Each page reads the row again from `GET /infotable/tables/:table_name/rows/:id` with its own session, so `authorize`, the table's `query` (a row outside it is removed from that page), `authorize_edit` and the user's theme apply per user. The stream name is signed, and a page gets a stream only when `authorize` accepts the user and the block returns a value.
- A replaced row keeps the user's column layout, its checkbox and its open detail, and fires `infotable:row-updated`. A row with an open inline editor is left alone; a refresh waits until the editor closes, and refreshes that arrive together reload once. A row update does not re-apply the user's filters or reload footer totals: broadcast a refresh when they matter.
- Broadcast from `after_commit` callbacks or after the transaction: a broadcast inside it makes pages read the row before the change is visible.
- Needs Action Cable with an adapter that all your processes share (the `async` adapter of a new app's development config only delivers broadcasts made in the server process) and `@hotwired/turbo-rails` in your JavaScript. Nothing new to register: the table controller handles the signals.

[docs/live_updates.md](docs/live_updates.md) covers the Action Cable setup, `to:` and callbacks, the security model and troubleshooting. The dummy app's `/rows` page (`test/dummy/app/infotable/detailed_users_table.rb`) has a live table.

---

## Testing your tables

`Infotable::TestHelpers` runs a table in a test without a browser. It goes through the same code as the engine's endpoint: `authorize`, the `query`, the scope tab, filters, search, sort and the page.

```ruby
# test/test_helper.rb
require "infotable/test_helpers"

class ActiveSupport::TestCase
  include Infotable::TestHelpers
end

# RSpec (spec/rails_helper.rb): config.include Infotable::TestHelpers
```

```ruby
test "admins see active users by name" do
  result = run_infotable(UsersTable,
    search: "ann", filters: { status: "active" }, sort: { name: :asc },
    scope: :active, page: 1, per_page: 25, as: users(:admin))

  assert_equal [ users(:ann), users(:annabel) ], result.records
  assert_equal "Active", result.cell(users(:ann), :status)
  assert_infotable_excludes result, users(:ann_archived)
end
```

The table is its class or its name as in the URL (`:users_table`, `:cms_admins_users_table`). The other keywords are the request's params, written as the table's URL has them:

| Param | Example |
|-------|---------|
| `search:` | `"ann smith"` (every word must match a searchable column) |
| `filters:` | `{ status: "active" }`, `{ status: { value: %w[active pending] } }`, `{ name: { op: "starts_with", value: "a" } }`, `{ age: { from: 18, to: 65 } }`, `{ age: { op: "gt", value: 40 } }`, `{ created_at: { from: "2026-01-01" } }` |
| `sort:` | `{ name: :asc, age: :desc }` or `"name:asc,age:desc"` |
| `scope:` | `:active` (an unknown name is the default tab) |
| `page:`, `per_page:` | `2`, `50` (a page past the end gives the first page, as in the browser) |
| anything else | a param your table's blocks read, e.g. `account_id: 7` for `controller.params[:account_id]` |

The params are encoded as a query string and parsed back, so the table gets strings, as from a browser, and a filter shape the browser would not send is ignored in the test as it is in the app.

`as:` is what the table's blocks get as `controller`. A user (or nil) is wrapped in an object with `current_user` (that user) and `params`. Anything that responds to `current_user` (your own stub, a controller) is passed as it is, so `controller.current_account` works when your stub has it. The table's `authorize` runs on it and raises `Infotable::TestHelpers::Forbidden` when it refuses; without `as:` it runs for a signed-out user.

The result:

| Method | Gives |
|--------|-------|
| `records`, `ids` | The page's rows and their primary keys, in the table's order |
| `total` | Rows over every page (`nil` for a `countless` table) |
| `page` | The page shown |
| `cell(record, :name)` | The cell as text, after the column's formatter (`"$7,000.00"`, `"Active"`) |
| `cell_html(record, :name)` | The cell's HTML |
| `column_names` | The columns shown by default, in table order |
| `footer` | The [footer totals](#footer-totals), `{ price: 19.99, ... }`; `nil` when the table shows no footer (no `aggregate:` columns or no rows) |
| `scope_counts` | Rows per [scope tab](#scope-tabs) under the search and filters, `{ all: 120, active: 80 }`; `nil` when the tabs show no counts |

`assert_infotable_includes(result, *records)` and `assert_infotable_excludes(result, *records)` check the page's rows (Minitest, and RSpec example groups from rspec-rails; in plain RSpec use `expect(result.records).to include(user)`).

The gem's own `test/integration/test_helpers_test.rb` runs `run_infotable` against the dummy app's tables and compares each result with what the engine's endpoint renders for the same params.

---

## Instrumentation

InfoTable publishes `ActiveSupport::Notifications` events, so your logs, APM or metrics see the tables' work:

| Event | When | Payload |
|-------|------|---------|
| `query.infotable` | A page of rows loads (the table, a page change, sort, filters, infinite scroll). The duration covers the count and the page's rows, not footer totals or scope tab counts. | `table` (class name), `rows` (on the page), `total` (matching rows, `nil` for a `countless` table), `page`, `per_page` |
| `export.infotable` | An export file is written, from its first row to its last. Published once the last chunk is written, so the duration is the whole download as the server produced it. | `table`, `format` (`:csv`, `:xlsx`, `:json`), `rows` (written) |
| `update.infotable` | A row edit is saved or refused. | `table`, `id` (the record's), `attributes` (names of the attributes sent, no values), `saved` (`true` or `false`) |
| `batch.infotable` | A `handler:` batch action runs; the duration is the handler's. | `table`, `action` (its name), `rows` (the rows the handler got), `selected` (the rows the user selected, those the action's `if:` refused included) |

```ruby
# config/initializers/infotable.rb
ActiveSupport::Notifications.subscribe("query.infotable") do |event|
  Rails.logger.info("[infotable] #{event.payload[:table]} page #{event.payload[:page]}: #{event.payload[:rows]} rows in #{event.duration.round(1)} ms")
end

ActiveSupport::Notifications.subscribe("export.infotable") do |event|
  StatsD.histogram("infotable.export.rows", event.payload[:rows], tags: [ "table:#{event.payload[:table]}", "format:#{event.payload[:format]}" ])
end
```

Subscribers run in the request's thread, so `Current` attributes (your `Current.user`) are set. A `url:` batch action has no event: it posts to your app's own route.

## MCP Server (AI assistants)

The gem ships an [MCP](https://modelcontextprotocol.io) server, so an AI assistant (Claude Code, Cursor, ...) can create tables in your app: it reads your models, asks you how the table should look, generates `app/infotable/*_table.rb` and checks that it works. It talks to your app over stdio on your machine, no port is opened.

Add the `mcp` gem to the app (it is not a dependency of infotable):

```ruby
# Gemfile
gem "mcp", group: :development
```

Register the server in the client, from the app's root. For Claude Code:

```bash
claude mcp add infotable -- bundle exec infotable-mcp
```

or commit a `.mcp.json` (Cursor: `.cursor/mcp.json`):

```json
{
  "mcpServers": {
    "infotable": { "command": "bundle", "args": ["exec", "infotable-mcp"] }
  }
}
```

Then ask: *"create an InfoTable table for Order"*. Or use the `new_table` prompt, which makes the assistant ask for the settings first.

| Tool | What it does |
|------|--------------|
| `list_models` | Models with column types, enums and associations |
| `list_tables` | Tables that already exist, with their settings (the house style) |
| `describe_dsl` | Column options, types, filters, formatters, themes, editing options, batch action options, settings and test helpers of the installed version |
| `table_options` | Questions about a new table (columns, sort, per page, toolbar, selection, editable columns, batch actions, export formats and limit, authorization...) with defaults proposed from the model |
| `generate_table` | Renders the table with the `infotable:table` generator. Only shows the code; `write: true` saves it, an existing file is replaced only with `overwrite: true` |
| `validate_table` | Loads a table by name or from source and reports missing columns, a bad `default_sort`, a failing query or a missing `authorize`; `preview: 5` returns the first rows |

The full README is available to the assistant as the `infotable://readme` resource.

Notes: the server boots your app (development environment unless `RAILS_ENV` is set) and reads the development database; it writes only to `app/infotable/`. Tables are generated without `authorize` unless you give one, and `validate_table` warns about that (see [Security](#security)).

## Examples

### Basic Table

```ruby
class UsersTable < Infotable::Base
  query { User.all }

  column :id, sortable: true
  column :name, sortable: true, searchable: true
  column :email, sortable: true
  column :created_at, type: :datetime, sortable: true

  per_page 25
  default_sort :created_at, :desc
end
```

### Table with Filters

```ruby
class ProductsTable < Infotable::Base
  query { Product.all }

  column :name,
    sortable: true,
    filterable: true,
    filter_type: :text

  column :category,
    sortable: true,
    filterable: true,
    filter_type: :select,
    filter_options: -> { Product.distinct.pluck(:category) }

  column :price,
    type: :decimal,
    sortable: true,
    filterable: true,
    filter_type: :number,
    formatter: :currency

  column :in_stock,
    type: :boolean,
    filterable: true,
    formatter: :boolean

  per_page 25
end
```

### Table with Custom Formatters

```ruby
class OrdersTable < Infotable::Base
  query { Order.includes(:customer) }

  column :order_number,
    formatter: ->(value, record) {
      tag.code(value, class: "font-mono")
    }

  column :customer,
    formatter: ->(value, record) { record.customer.name }

  column :status,
    type: :badge,
    formatter: :badge,
    formatter_options: {
      colors: {
        "pending" => "yellow",
        "processing" => "blue",
        "shipped" => "green",
        "delivered" => "green",
        "cancelled" => "red"
      }
    }

  column :total,
    type: :currency,
    formatter: :currency,
    formatter_options: { precision: 2 }

  column :actions,
    type: :action,
    formatter: :action,
    formatter_options: {
      actions: [
        { label: "View", url: ->(r) { "/orders/#{r.id}" } },
        { label: "Invoice", url: ->(r) { "/orders/#{r.id}/invoice" } }
      ]
    }
end
```

### Infinite Scroll Table

```ruby
class PostsTable < Infotable::Base
  query { Post.published }

  column :title, sortable: true
  column :author, association: true, sortable: true   # preloads the author, sorts by its name
  column :published_at, type: :datetime, sortable: true

  infinite_scroll true
  per_page 50
  default_sort :published_at, :desc
end
```

### Clickable Rows Table

```ruby
class CommentsTable < Infotable::Base
  query { Comment.includes(:post) }

  column :body, type: :text
  column :author_name
  column :created_at, type: :datetime

  # Make rows clickable
  row_link ->(record) { "/comments/#{record.id}" }

  # Use slim rows for compact display
  row_size :slim
end
```

### Table with Pinned Columns

```ruby
class SalesTable < Infotable::Base
  query { Sale.all }

  column :id, pinned: :left, width: "60px"
  column :product_name
  column :quantity
  column :price, type: :currency
  column :total, type: :currency
  column :actions, pinned: :right, type: :action
end
```

### Tables with Different Row Sizes

```ruby
# Slim - Compact for dense data
class CompactDataTable < Infotable::Base
  query { Measurement.all }

  column :id
  column :name
  column :value

  row_size :slim # Minimal padding, smaller text
end

# Mid - Balanced appearance
class BalancedTable < Infotable::Base
  query { Product.all }

  column :id
  column :name
  column :price, type: :currency

  row_size :mid # Medium padding, normal text
end

# Default - Comfortable reading
class ReadableTable < Infotable::Base
  query { Article.all }

  column :title
  column :author
  column :published_at, type: :datetime

  row_size :default # Full padding (without row_size, the table's theme decides)
end
```

### Table with Virtual (Aggregated) Columns

```ruby
class ShopsTable < Infotable::Base
  # Query with aggregated columns
  query do
    Shop.select(
      "shops.*",
      "COUNT(products.id) AS products_count",
      "COUNT(accessories.id) AS accessories_count",
      "SUM(products.price) AS total_products_value"
    )
      .left_joins(:products, :accessories)
      .group("shops.id")
  end

  # Regular columns - use WHERE for filtering
  column :id, sortable: true
  column :name, sortable: true, filterable: true, filter_type: :text
  column :active, type: :boolean, sortable: true, filterable: true

  # Virtual columns - use HAVING for filtering
  column :products_count,
    label: "Products",
    type: :integer,
    sortable: true,
    filterable: true,
    filter_type: :number,
    virtual: true,  # ⭐ Enables HAVING clause for filters
    virtual_sql: "COUNT(products.id)"  # SQL expression for filtering

  column :accessories_count,
    label: "Accessories",
    type: :integer,
    sortable: true,
    filterable: true,
    filter_type: :number,
    virtual: true,  # ⭐ Enables HAVING clause for filters
    virtual_sql: "COUNT(accessories.id)"  # SQL expression for filtering

  column :total_products_value,
    label: "Total Value",
    type: :decimal,
    sortable: true,
    filterable: true,
    filter_type: :number,
    virtual: true,  # ⭐ Enables HAVING clause for filters
    virtual_sql: "SUM(products.price)",  # SQL expression for filtering
    formatter: :currency

  per_page 25
end
```

**See [docs/virtual_columns.md](docs/virtual_columns.md) for more examples and detailed explanation.**

---

## Roadmap

- [ ] Server-side persistence of column settings

---

## Documentation

- [Installing InfoTable](docs/installation.md): the installer, JavaScript setup per bundler, optional gems
- [Upgrading](docs/upgrading.md): what to change between versions, 1.8 to 1.9 included
- [Tailwind CSS](docs/tailwind.md): how your Tailwind build picks up the gem's classes
- [Bundler support](docs/bundlers.md): how the installer picks your JavaScript setup, registering the controllers by hand
- [Batch actions](docs/batch_actions.md): `handler:` or `url:`, writing an endpoint, what is checked where
- [Live updates](docs/live_updates.md): Action Cable setup, broadcasting, the security model
- [Virtual columns](docs/virtual_columns.md): aggregates and computed columns
- [Translating InfoTable](docs/i18n.md): locales, the translation keys, adding a language
- [Changelog](CHANGELOG.md)

---

## Running the demo (dummy) app

The repo has a Rails app in `test/dummy` that uses the gem from the working tree, with sample tables for users, products, authors, posts and comments (`test/dummy/app/infotable/`). Use it to try a change by hand:

```bash
git clone https://github.com/jcieslar/infotable.git && cd infotable
bundle install
bin/rails app:db:create app:db:schema:load app:db:seed   # PostgreSQL; add DB=sqlite3 to every command for SQLite
bin/rails app:tailwindcss:build                          # CSS of the dummy app
cd test/dummy && bin/rails server                        # http://localhost:3000
```

The seeds do not create products: run `bin/rails app:db:seed_products` (100k+ rows, good for trying big tables) before opening `/products`.

Open `/` for the list of demo pages. Another port: `bin/rails server -p 3001`. Each page runs tables from `test/dummy/app/infotable/`, so you can read the definition behind what you see:

| Page | Table | Shows |
|------|-------|-------|
| `/` | `cms/users_table.rb`, `cms/admins/users_table.rb` | Tables in subfolders |
| `/users` | `users_table.rb` | Filters, search, scope tabs, action links |
| `/products` | `products_table.rb` | 100k+ rows, infinite scroll, footer totals, CSV, XLSX and JSON export |
| `/authors` | `authors_table.rb` | `toolbar :rail`, `table_height :fill`, CSV and JSON export |
| `/posts` | `posts_table.rb` | An association column, infinite scroll, `url:` batch actions (`PostsController#batch` shows what it gets) |
| `/comments` | `comments_table.rb` | Association and virtual columns, row links, `row_class`, `row_data`, `row_click` |
| `/themes` | `compact_users_table.rb`, `themed_users_table.rb`, `comfortable_users_table.rb`, `switchable_users_table.rb` | The three themes and the theme switcher |
| `/editing` | `editable_users_table.rb`, `editable_posts_table.rb` | Inline and modal editing, footer totals |
| `/moderation` | `moderation_posts_table.rb` | `handler:` batch actions with `if:` and a dialog, next to a `url:` action |
| `/rows` | `detailed_users_table.rb` | Cells from a partial, expandable rows, live updates |

While you work on views or JavaScript, `cd test/dummy && bin/dev` runs the server together with `tailwindcss:watch` (it needs the `foreman` gem, `bin/dev` installs it). Restart the server after changing Ruby code of the gem.

If the page is blank or unstyled, rebuild the CSS (`bin/rails app:tailwindcss:build`); if it errors on the database, run `bin/rails app:db:prepare` (SQLite: `DB=sqlite3`).

To try the MCP server on the demo tables: `cd test/dummy && bundle exec infotable-mcp` (see [MCP Server](#mcp-server-ai-assistants)).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/jcieslar/infotable. See [CONTRIBUTING.md](CONTRIBUTING.md) for the setup and the checks a change has to pass, and [SECURITY.md](SECURITY.md) for reporting vulnerabilities.

---

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
