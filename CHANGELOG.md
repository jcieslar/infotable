# Changelog

## Unreleased

### Fixed
- The select-all checkbox in the header lines up with the row checkboxes. The header cells of the checkbox, row-detail and edit columns were centred (the browser default for `th`) while the row cells are left-aligned, so the header checkbox drifted right whenever the column was wider than the checkbox, e.g. next to the row-detail chevron.

## 1.9.1

### Fixed
- Translations in the app's `config/locales` override the gem's texts, as the README and docs/i18n.md say. The engine added its locale files to `I18n.load_path` a second time, after the app's, so the gem's text always won (since 1.0.0).
- The gem ships `docs/*.md` and `CHANGELOG.md`, so the README's links to the guides (upgrading, batch actions, live updates, installation, i18n...) work from the installed gem and the MCP server's `infotable://readme`, not only on GitHub.

## 1.9.0

### Added
- Date filter quick picks: Today, Yesterday, Last 7 days, Last 30 days, This month, Last month and This year, as buttons in the date filter and options of its operator select. The quick pick is the filter's operator (`filters[created_at][op]=last_7_days`), so a link kept by `url_state` or bookmarked stays relative: the server resolves it on every request into whole days counted from today in `Time.zone` (a `:datetime` column's days start and end in `Time.zone`). Chips show the quick pick's name. `Infotable::DatePresets` holds the list; `infotable.filters.quick_picks` and `infotable.filters.date_presets.*` in all 7 locales.
- Select filters take an operator: "Is" (`in`, the default) or "Is not" (`filters[status][op]=not_in`), for single and multi-selects. "Is not" keeps rows whose value is none of the chosen ones, rows without a value included; the chip reads "Is not archived". `infotable.filters.select_ops` in all 7 locales.
- Association columns: `column :author, association: true` (or `association: { label: :full_name }`, `association: { name: :editor, label: :email }`) on a `belongs_to`. The cell shows the associated record's `name`, `title`, `label` or `email` (or `label:`), preloaded. The select filter lists the associated records that the table's rows point at, by label (through the table's `query`, so a tenant-scoped table lists only its own records, and chips name only those), and filters by the foreign key cast to its type. Sort and search read the label through a sub-select on the foreign key, so the query needs no join and may join the same table itself. A long list is cut at `filter_options_limit` / `max_filter_options` without a `COUNT` (new `infotable.filters.options_truncated_first`). Polymorphic and composite-key associations are not supported. See "Association columns" in the README.
- `infotable:table` writes an `association: true` column for each `belongs_to` in place of its foreign key (a polymorphic one stays a commented hint); `--only` / `--skip` take the association or the foreign key. The MCP server's `describe_dsl` lists the association options, `select_filter_ops` and `date_presets`, `list_tables` shows a column's association, `table_options` says what a `belongs_to` becomes, and `validate_table` checks association columns against the model.
- Test helpers for host apps: `require "infotable/test_helpers"` and `include Infotable::TestHelpers` (Minitest or RSpec), then `result = run_infotable(UsersTable, search: "ann", filters: { status: "active" }, sort: { name: :asc }, scope: :active, page: 1, per_page: 25, as: user)` runs the table without a browser, through the same code as the engine's endpoint: `authorize` (`Infotable::TestHelpers::Forbidden` when it refuses), the `query`, the scope tab, filters, search, sort and the page. The params are encoded as a URL and parsed back, so the table gets what a browser's request gives it. `as:` is the blocks' `controller`: a user becomes `current_user` (with `params`), anything that responds to `current_user` is passed as it is. The result has `records`, `ids`, `total`, `page`, `cell(record, :name)` (the formatted text), `cell_html`, `column_names`, `footer` (the `aggregate:` values) and `scope_counts`; `assert_infotable_includes` / `assert_infotable_excludes` check the page's rows. The MCP server's `describe_dsl` lists them. See "Testing your tables" in the README.
- Batch actions run by the engine: `action :archive, handler: ->(records, fields, controller) { ... }` (or `batch_action :archive, handler: ...` next to `batch_actions`). A new route, `POST tables/:table_name/batch_actions/:action`, checks the table's `authorize`, finds the selected rows through the table's `query` under the current scope tab, filters and search (rows the user cannot see are never touched), and calls the handler with them as a relation of the model by primary key, the values of the action's fields and the controller (a handler may take fewer arguments). It answers with a Turbo Stream: a message above the table (the handler's String, `{ alert: }`, or "Archive: 12 rows") and the table reloaded in place.
- Per-row conditions: `action :publish, if: ->(post) { post.draft? }` (the Proc may also take the controller). Each row's checkbox lists the actions that apply to it, the bar shows "Publish 2 of 5" and disables an action that applies to none of the selected rows. The engine runs `if:` again before a handler (the rows it refuses are counted in the message as skipped); a `url:` action gets only the ids `if:` accepts, and `PostsTable.batch_scope(:publish, params[:ids], self)` re-checks them in your endpoint.
- Dialog fields: `fields: { reason: :textarea, status: { as: :select, options: [...], required: true } }` opens a `<dialog>` (the `dialog`, `dialog_title`, `form_label`, `form_input`, `button`, `button_primary` theme slots) with the action's `confirm:` text before it runs; the values go with the ids (`params[:fields]` for a `url:` action). The engine checks required values and select choices again (a 422 shows the error in the dialog).
- "Select all N matching" no longer collects ids: it selects every row matching the table's state, and unticking a row leaves it out. A `handler:` action sends only the state (`{ all: true, except: [...] }`) and the engine finds the rows, so it has no limit; a `url:` action fetches the ids when it runs (`GET tables/:name/ids?batch_action=` gives only the rows its `if:` accepts) and asks before sending only the first `max_select_all`.
- Batch actions are `Infotable::BatchAction` values (`batch_action_list`, `find_batch_action`); a mistake in a definition (no `url:` or `handler:`, both, an unknown option or field type, a select without options) raises `ArgumentError` when the table is defined. New `infotable.batch` texts in all 7 locales; the `/moderation` page of the dummy app shows the new actions.
- `infotable:table --batch-actions=archive ship` writes a `handler:` action to fill in for each name; the MCP server's `describe_dsl` lists the batch action options, `list_tables` describes each action, `table_options` asks for them and `generate_table` takes `batch_actions`.
- Cells from partials: `column :status, partial: "orders/status"` renders the app's partial with `record`, `value` and `column` locals, on pages, rows added by infinite scroll and rows re-rendered after an edit or a live update. The CSV export and footer totals keep the raw value. `partial:` with `formatter:` raises `ArgumentError` when the table is defined. See "Cells from partials" in the README.
- Expandable rows: `row_detail { |order| main_app.order_details_path(order) }` (or a Proc) puts a chevron at the start of each row that opens a full-width row below with a lazy `<turbo-frame>` of the URL (`target="_top"`); a response without a matching frame has its body shown, an error status a message. The block runs in the view; a row whose block returns `nil` has no chevron. The detail row spans the visible columns and follows column changes, survives a save or a live update of its row, and goes away with it; the chevron does not trigger `row_link`. Keyboard: Right opens the detail, Left closes it, Up/Down skip detail rows. New `detail_toggle`, `detail_row` and `detail_cell` theme slots in all three themes (rebuild your Tailwind CSS: they are new classes), `infotable.row_detail` texts in all 7 locales. No new Stimulus controller. See "Expandable rows" in the README.
- Live updates: `live_updates` (or `live_updates { |controller| controller.current_account }` for a stream per account) subscribes the table's page to a signed Turbo stream; `Infotable.broadcast_row_update(TableClass, record, to:)`, `Infotable.broadcast_row_remove` and `Infotable.broadcast_refresh` (call them from `after_commit`) update open pages. A broadcast names the row, never its data: each page reads the row again from a new engine route (`GET tables/:table_name/rows/:id`) through `authorize`, the table's query (a row outside it is removed), `authorize_edit` and its theme, so a broadcast cannot show a row the table would not. The row gets the user's column layout and selection, keeps its open detail and fires `infotable:row-updated`; a row being edited is left alone. `broadcast_refresh` reloads the rows with the user's search, filters, sort and page. Needs Action Cable and `@hotwired/turbo-rails`. See "Live updates" in the README.
- `infotable:table --partial=status:orders/status --row-detail="main_app.order_path(record)" --live-updates`; the MCP server's `describe_dsl`, `list_tables`, `table_options` and `generate_table` know `partial:`, `row_detail` and `live_updates`.
- Export formats: `export_formats :csv, :xlsx, :json` (default: CSV). With several formats the export button becomes an "Export" menu (also on the rail) with a link per format; the endpoint answers `export.csv`, `export.xlsx`, `export.json` (no extension: the table's first format, one the table does not offer: 404). JSON is an array of objects keyed by column name with typed values, streamed in batches like CSV. XLSX needs the `caxlsx` gem (optional, like `mcp`; `export_formats :xlsx` without it raises `Infotable::Error` naming the Gemfile line): typed cells, a bold frozen header row, text never read as a number or run as a formula, built in memory and capped at the 1,048,575 rows of an Excel sheet. New `infotable.table.buttons.export`, `export_xlsx`, `export_json` and `infotable.table.export` texts in all 7 locales. See "Export" in the README.
- `max_export_rows 50_000` per table and `config.max_export_rows` for every table (default `nil`, no limit; `max_export_rows nil` lifts a global limit). A bigger export is refused, not cut short: with a row count on screen the export button shows "More than 50,000 rows match. Narrow the search or filters to export them." instead of downloading, and the endpoint answers the same text as a `422` (it counts at most the limit plus one rows first).
- `on_export { |export| }` runs before every export is sent, for audit logs: `export.table`, `controller`, `format`, `rows`, `columns`, `filters`, `search`, `sort` and `scope` (an `Infotable::Export::Context`). An exception in it stops the export; a refused export does not call it.
- Instrumentation: `query.infotable` (a page of rows: `table`, `rows`, `total`, `page`, `per_page`), `export.infotable` (an export file, published when its last row is written: `table`, `format`, `rows`) and `update.infotable` (a row edit: `table`, `id`, `attributes` (names), `saved`) and `batch.infotable` (a `handler:` batch action: `table`, `action`, `rows`, `selected`) through `ActiveSupport::Notifications`. See "Instrumentation" in the README.
- `infotable:table --export-formats=csv xlsx --max-export-rows=50000`; the MCP server's `describe_dsl` lists `export_formats`, `max_export_rows`, `on_export` and the formats the app can offer, `list_tables` shows a table's formats and limit, `table_options` asks for them and `generate_table` takes `export_formats` and `max_export_rows`.
- Guides in `docs/`: `upgrading.md` (1.8 to 1.9, with before and after code), `batch_actions.md` (`handler:` or `url:`, writing an endpoint, what is checked where) and `live_updates.md` (Action Cable setup, broadcasting, the security model). `docs/installation.md` shows what the installer writes for each bundler and which features need another gem. `script/check_docs.rb` (run by the test suite) checks that the docs' Ruby blocks parse and their links resolve.

### Changed
- Export links no longer have the `download` attribute (the response is an attachment either way), so a refused export shows its message instead of a failed download. The table controller's export action is `infotable--table#export` (was `exportCsv`), and the CSV writing moved from `Infotable::TablesController` into `Infotable::Export::Csv`; the CSV is unchanged.
- A multi-select filter sends its values as `filters[name][value][]` (next to `filters[name][op]`) instead of `filters[name][]`. Links and bookmarks with the old shape still filter and fill the drawer.
- The demo app's posts and comments tables use `association: true` instead of `sql:` + `sort_sql:` + `filter_options:` and a join.
- The table's request handling (params, query, scope, filters, search, sort, pagination, scope tab counts) moved from `Infotable::TablesController` into `Infotable::TableQuery`, which the test helpers share. Behavior is unchanged.
- Batch actions send the selected ids in a JSON body (`{ "ids": [...], "fields": {...} }`) through a Turbo form submission instead of `ids[]` form fields, which stopped at Rack's 4,096 parameters. Your endpoint still gets `params[:ids]` as an Array and Turbo still follows its redirect or renders its Turbo Stream; `put`/`patch`/`delete` go as a POST with `X-HTTP-Method-Override` (as `_method` did). `get` actions still put `ids[]` in the URL.
- `config.max_select_all` defaults to 50,000 (was 4,000): it now only caps the ids a `url:` action gets for "select all matching", sent as JSON (about 500 KB, under nginx's 1 MB default `client_max_body_size`).
- `infotable:selection-changed` has `detail: { table, ids, all, count }`: with every matching row selected, `all` is true and `ids` holds no ids (the rows are not collected any more). `batch_action_list` holds `Infotable::BatchAction` values instead of Hashes (`action.name`, not `action[:name]`), and `Infotable::BatchActions` is gone. The `infotable.batch.truncated` text is replaced by `infotable.batch.send_first`.
- The `:comfortable` theme's zebra stripes count table rows only (`:nth-child(even of .infotable-row)`), so an open detail row does not shift them.
- The table, keyboard and editor Stimulus controllers act only on their own table's rows and cells, not on those of a table rendered inside one of its rows.

### Deprecated
- `config.turbo_enabled` and `config.pagination_gem` have never had an effect. Setting either now prints a deprecation warning. Both go away in 2.0, so remove them from your initializer. The defaults do not warn.
- `slim_rows` and `slim_rows_enabled?` print a deprecation warning and go away in 2.0. Use `row_size :slim` instead. For `slim_rows false`, leave `row_size` out. Warnings come from `Infotable.deprecator`, which is registered in `Rails.application.deprecators`, so `config.active_support.deprecation` (`:raise`, `:log`, ...) applies to it.

### Fixed
- `docs/virtual_columns.md` showed subquery and calculated columns with `virtual: true` and `virtual_sql:`. Their filters go in `HAVING` and fail on a query without `GROUP BY`; such columns take `sql:`, which the guide now shows. The README's infinite scroll example sorted by a `posts.author` column that does not exist; it uses `association: true` now.
- The README's "Table with Custom Formatters" example built HTML with `"<code>#{value}</code>".html_safe`, so it rendered values unescaped (XSS). It now uses `tag.code(value, class: "font-mono")`, which escapes the value.

### Upgrade notes
[docs/upgrading.md](docs/upgrading.md) has these steps with before and after code.
- Batch actions: an endpoint that reads `params[:ids]` keeps working. Code that reads `batch_action_list` entries as Hashes (`action[:name]`) must use `action.name`, and a listener of `infotable:selection-changed` must handle `all: true` with an empty `ids` (every matching row selected).
- Views or JavaScript overridden from the gem: the export action is `infotable--table#export` (was `exportCsv`) and export links have no `download` attribute.
- XLSX export needs `gem "caxlsx"` in the host app; CSV and JSON need nothing.
- Deprecation warnings: remove `config.turbo_enabled` and `config.pagination_gem` from the initializer and replace `slim_rows` with `row_size :slim`. With `config.active_support.deprecation = :raise` (common in tests) they fail until you do.
- Live updates and row details need no new Stimulus controller; live updates need Action Cable (`turbo_stream_from`) in the host app.

## 1.8.0

### Added
- Themes: `config.theme = :compact` for every table or `theme :comfortable` per table. Three ship with the gem: `:default` (the look so far, unchanged), `:compact` (dense data grid: `text-xs`, tight cells, hairline rules, small uppercase header, slim toolbar and pagination) and `:comfortable` (`text-base` with a taller line height, roomy cells, zebra rows, a white header with dark labels). A theme is one Tailwind class string per slot (`Infotable::Themes::SLOTS`: `container`, `th`, `row`, `td`, `cell_padding`, `pagination`...). Replace slots per table (`theme :compact, td: "text-gray-900"`, or a name-less `theme td: ...` on the inherited theme) or register your own (`config.register_theme :brand, base: :comfortable, th: "..."`, also `Infotable::Themes.register`). Subclasses inherit the theme. Unknown themes and slots raise `ArgumentError` when the table is defined. See "Themes & styling" in the README.
- `infotable:table --theme=compact`; the MCP server's `describe_dsl` lists the themes and slots, `table_options` asks for a theme and `generate_table` takes `theme`.
- Editing: `column :status, editable: true` (or `editable: { as:, options:, attribute:, required:, input: }`, the input picked from the column's type and `filter_options` by default). `edit_mode :inline` (default: double-click, or Enter/F2 on a focused cell; Enter or leaving the field saves, Escape cancels), `:modal` (a pencil button per row opens a `<dialog>` with every editable column) or `:both`. `authorize_edit { |controller, record| }` decides per row, `on_update { |record, attributes, controller| }` replaces `record.update`. Two engine routes (`GET tables/:table_name/rows/:id/edit`, `PATCH tables/:table_name/rows/:id`): the table's `authorize`, a lookup through the table's own query (a row outside it, also one past the query's `limit` or `offset`, is a 404), `authorize_edit`, and only the editable attributes are accepted; a select takes only one of its `options` (blank only where it offers a blank option), anything else is a 422 with an error on the attribute, and so is a number too large for its column. A save re-renders the row with a Turbo Stream (it keeps the user's column layout and selection) and fires `infotable:row-updated`. New `infotable--editor` Stimulus controller (registered by the installer), new theme slots (`editable_cell`, `cell_editor`, `editor_error`, `row_edit_button`, `dialog`, `dialog_title`, `form_label`, `form_input`, `button_primary`) in all three themes, `infotable.editing` texts in all 7 locales. See "Editing" in the README.
- `infotable:table --editable=status notes --edit-mode=modal`; the MCP server's `describe_dsl` lists the editing options, `list_tables` shows editable columns and the edit mode, `table_options` asks for them and `generate_table` takes `editable` and `edit_mode`.
- Footer totals: `column :total, aggregate: :sum` (also `:avg`, `:min`, `:max`, `:count`). A sticky `<tfoot>` shows them for every row that matches the current filters and search (not one page), from one SQL query that wraps the table's query in a sub-select, so grouped (`virtual:`) and `query_sql` tables work. Values go through the column's formatter (`:count` is a plain number). The footer cells follow the user's column order, visibility, widths and pins, and the editor reloads the footer after a save (new `GET tables/:table_name/footer` endpoint, a Turbo Stream). New `footer` and `footer_label` theme slots, `infotable.aggregates` texts in all 7 locales. `infotable:table --aggregate=price:sum`; the MCP server's `describe_dsl`, `list_tables`, `table_options` and `generate_table` know about it. See "Footer totals" in the README.
- Scope tabs: `scope :active, label: "Active", default: true do |query| query.where(active: true) end` (the block also gets the controller; no block = every row), shown as tabs above the rows with a row count each under the current search and filters (one `COUNT` per tab, the current one reuses the page total; `scope_counts false` or `countless` hides them). `?scope=name` picks a tab (an unknown name is the default), it is kept in the page URL with `url_state`, and search, filters, sort, CSV export, "select all matching" and footer totals apply inside it; switching resets to page 1. Editing still finds rows through the table's `query`. New `scope_bar`, `scope_tab`, `scope_tab_active`, `scope_count` theme slots and `infotable.scopes.label` in all 7 locales. `infotable:table --scopes=status` writes a tab per value of an enum; the MCP server knows `scope` and `scope_counts`. See "Scope tabs" in the README.
- Keyboard navigation: Tab reaches one row of the table (roving `tabindex`), Up/Down/Home/End/PageUp/PageDown move between rows, Enter follows the row link or fires the row click (Ctrl/Cmd+Enter: new tab), Space ticks the row's checkbox, Right/Left move through the editable cells (where Enter/F2 still edit) and Up/Down keep the column, Escape steps back out. `/` focuses the search box (opening the drawer with `toolbar :rail`), Escape there returns to the row. New `row_focus` theme slot; `pinned_cell` tints a focused row's pinned cells. New `infotable--keyboard` Stimulus controller (registered by the installer). See "Keyboard navigation" in the README.
- Theme switcher: `theme_switcher` (or `theme_switcher :default, :brand`; `config.theme_switcher = true` for every table) adds a "Density" choice (compact / default / comfortable) to the drawer's Columns tab. The choice is kept in `localStorage` per table and sent as `?theme=` with every request of the table (pages, sort, filters, infinite scroll, editing, footer totals); the engine accepts only registered theme names and ignores anything else. The page around the frame (header bar, toolbar, search box, dialog) switches in the browser. Tables with the switcher render their frame `loading="lazy"` so a stored choice is applied before the first fetch. New `infotable--theme-switcher` Stimulus controller (registered by the installer), `infotable.theme_switcher` texts in all 7 locales, `infotable:table --theme-switcher`, and the MCP server knows `theme_switcher`.

### Changed
- `<%= infotable :orders, theme: :compact %>` now renders the table in that theme (it was accepted and ignored); the theme replaces the table's own theme and `row_size` for that rendering, its replaced slots still apply. An unknown name raises `ArgumentError`.
- `row_size` (and `slim_rows`) now replaces the theme's padding and text-size slots; without it the theme decides. `slim_rows false` leaves the size to the theme instead of forcing `:default`. Tables that use neither render exactly as before.
- Pinned cells take their background from the theme (`pinned_cell` slot, read by the table controller from `data-pinned-cell-class` on the `<table>`); pinned header cells keep the header's own background.
- The table's classes moved from the views into `lib/infotable/themes.rb`, a new Tailwind source: the engine's `engine.css` (used through `@import "../builds/tailwind/infotable";`) scans it, and `Infotable.tailwind_content_paths` lists it.
- Tailwind is the host app's build tool, not a dependency: the gemspec still declares none, now on purpose (README "Requirements" says why), and `tailwindcss-rails` (`>= 4.3`) is a development dependency for the dummy app, whose CSS now imports the engine's sources the way a host app does. The installer checks the app's Tailwind before changing anything: `tailwindcss-rails` older than 4.3 (the first version that builds an engine's `app/assets/tailwind/<engine>/engine.css`), Tailwind v3 from npm, or no Tailwind v4 at all stop it with what to run. With Tailwind v4 from npm and no `tailwindcss-rails`, it adds the import to `app/assets/stylesheets/application.tailwind.css` instead of stopping.
- New `bin/rails infotable:tailwind_sources` writes `app/assets/builds/tailwind/infotable.css` (what `tailwindcss-rails` writes on every build) for a Tailwind build without `tailwindcss-rails`; run it in `build:css` before `tailwindcss`. See docs/tailwind.md.

### Removed
- The installer's Tailwind v3 `tailwind.config.js` template (no step used it, and Tailwind v3 is not supported) and the Tailwind v3 instructions in the docs. The installer no longer treats `app/assets/stylesheets/application.tailwind.css` as a `tailwindcss-rails` entry file (`tailwindcss-rails` 4 builds `app/assets/tailwind/application.css`).

### Fixed
- A `query` with its own `limit` or `offset` (`User.order(age: :desc).limit(10)`) lists only the rows they pick. The page's `LIMIT`/`OFFSET` replaced the query's, so the table listed every row while the total said 10, and search and filters ran before the `LIMIT` (a search found rows outside the ten). The `limit` now picks the rows by primary key (`WHERE users.id IN (...)` of a sub-select that keeps the query's `ORDER BY`) and the rest of the query stays: pages, the total, search, filters, sorting, footer totals, scope tab counts, "select all matching", CSV export and editing stay inside its rows, its `ORDER BY` decides which rows (and their order until the user sorts), column SQL can name a joined table (`sql:`, `sort_sql:`) or an aggregate of a grouped query (`virtual_sql:`), and its preloads and `eager_load` still apply. A scope with a `limit` of its own works the same way. A grouped query whose `GROUP BY` leaves out the primary key is read as a sub-select aliased as the model's table, like `query_sql`.
- A table's sort (a header click or `default_sort`) comes before the query's own `order`, which now breaks ties. A query with an `order` kept it first, so clicking a header did not change the rows' order.
- A grouped query ordered by a select alias (`.select("authors.*, COUNT(posts.id) AS posts_n").order("posts_n DESC")`) renders: the total and the scope tab counts are counted without the `ORDER BY`, which named a column the count did not select (an SQL error).
- An edit the database refuses as out of range (a decimal past its column's precision: `numeric(8,2)` on PostgreSQL holds less than 10^6) is a 422 with "is invalid" on the attribute and the form re-rendered, like a number too large for an integer column. It was a 500 (`ActiveRecord::RangeError`). SQLite does not check a decimal's precision and keeps saving such numbers.
- Classes written in the gem's helpers (batch action button colours, the drawer's rounded corners next to the rail) reach the host's CSS: `engine.css` and `Infotable.tailwind_content_paths` now scan `app/helpers/infotable`. Before, only the dummy app (which lists the folder itself) had them.
- Content after `<%= infotable %>` stays inside its container: the table partial closed one `<div>` more than it opened, so the browser ended the host page's wrapper early (following tables or text lost their margins).
- Rows loaded by infinite scroll (every page after the first) get the user's column layout: hidden columns (including `visible: false` ones) stay hidden, moved columns stay moved, resized widths and pinned (sticky) columns apply. They were rendered in the server's layout, so their cells did not line up with the header. Any row inserted into a loaded table, for example by a Turbo Stream, gets the layout too.
- The app boots when something loads `ActionController::Base` before the autoloader is ready, e.g. another gem or an initializer (it failed with `uninitialized constant Infotable::ApplicationHelper`).
- The chip of an active select filter shows the label of the chosen option instead of its value (`filter_options: [ [ "Yes", true ] ]` gives "Yes", not "true").
- `GET /tables/:table_name` requested as a Turbo Stream (`format: :turbo_stream`, or a form or link that accepts streams) replaces the table's frame with one that loads the requested state. It ended in a "Missing template" error.
- No more "Table not found" warnings in the browser console on every page load and for a table without rows.
- Column resize handles have `aria-valuenow`, `aria-valuemin` and `aria-valuemax` (the width in px), kept current while dragging, with the arrow keys and after a reset. Screen readers and axe require them on a separator that takes focus.
- Address bar state goes through Turbo's own history. Turbo used to cache the filtered rows under the previous address, so Back could show them there, and it lost the order of the entries the table added.
- A table that Turbo restores from its cache works again: the columns can be resized, "select all matching" is offered, and the next filter or page adds a history entry instead of replacing the restored one.
- Rows that arrive after the user pressed Back no longer write the table's state into the address of the other page.

### Performance
- Scope tab counts and footer totals run next to the page's own queries when the app has an async query executor (`config.active_record.async_query_executor = :global_thread_pool`): they start before the page's count and rows, each on a connection of its own, and the view reads the totals after the rows. A page with four scope tabs and two footer totals on PostgreSQL: 82 ms to 57 ms over 100,000 rows, 124 ms to 68 ms over 1M (medians of alternating runs, 12 and 5 processes). Without an executor, and inside a transaction, they run one after another as before; infinite scroll pages run neither. `script/benchmark.rb --async` with the `scope_tabs_totals` cases measures it.
- CSV export reads the rows from one run of the query (a cursor on PostgreSQL, one stepped statement on SQLite) instead of `LIMIT 1000 OFFSET n` batches, which re-sorted and skipped every earlier row for each batch. 100k rows: 44 s to 2 s on SQLite, 6.2 s to 3.3 s on PostgreSQL. With the two changes below, 1M rows export in 27 s on PostgreSQL (4.8 minutes before) and 12 s on SQLite (over an hour before), and the process no longer grows with the export (100k rows on PostgreSQL: 82 MB to 2 MB peak RSS growth). The export also sees one consistent snapshot, so rows changed during a long export are no longer skipped or repeated at batch boundaries. Other adapters, and queries that use `eager_load`, keep the OFFSET batches. On PostgreSQL the export holds one transaction open for the whole download (the cursor lives in it), so a slow client keeps it open longer; the server's `idle_in_transaction_session_timeout` is lifted for that transaction only (`SET LOCAL`), so it no longer ends the download.
- CSV export writes each batch of 1000 rows with one CSV writer and sends it as one chunk, instead of building a writer per line: 40% fewer allocations, 100k rows 2.0 s to 1.4 s on SQLite.
- Changing columns in the drawer (hide, show, reorder, pin) with many rows loaded no longer restyles every cell: rows already in order are not rearranged, cells that are not pinned are not reset, and cells that stay pinned are updated in place. With 5000 rows loaded by infinite scroll, a column toggle takes 0.4 s instead of 1.2 s (2.2 s with a custom column order).
- Tables with checkboxes no longer slow down as infinite scroll loads more rows: updating the selection bar and the header checkbox after each page scanned every loaded row (Stimulus collects all matches for each target lookup) and took 35 ms per page with 5000 rows loaded; it now takes under 0.1 ms.
- The rows partial works out what is the same for every row (the theme's classes, checkbox label, column width styles) once per page instead of once per row: 15% fewer allocations for a page of 200 rows.
- A table page runs one query fewer: the page's rows are loaded once, before the view asks whether there are any (that check was a `SELECT 1 AS one ... LIMIT` query of its own on every page).
- Reading a cell calls the record's reader directly when the model defines it, instead of `try` (which asks Active Record's `respond_to?` first): a third fewer allocations in an export, 100k rows 1.4 s to 1.2 s on SQLite.

### Upgrade notes
- Stimulus: a setup that registers the gem's controllers by hand must also import and register `infotable--editor` (editing), `infotable--keyboard` (`infotable/controllers/keyboard_controller`; without it the table works as before, minus the keys) and `infotable--theme-switcher` (the switcher). The installer registers all three.
- Tailwind: `tailwindcss-rails` must be 4.3 or newer (`bundle update tailwindcss-rails`); older versions never write `app/assets/builds/tailwind/infotable.css`, so the import fails. If your setup lists the gem's paths itself (`@source` lines, or a JS config's `content`), add `lib/infotable/themes.rb` and `app/helpers/infotable`, or the table loses its spacing and colors.
- Tailwind: with `stylesheet_link_tag :app` in the layout (the Rails 8 default), the browser also loads `app/assets/builds/tailwind/infotable.css`, which `tailwindcss-rails` writes as a Tailwind input, and requests the gem's `engine.css` by its path on the server (a 404 in the console). Link stylesheets by name instead: `stylesheet_link_tag "tailwind", "application"`. See docs/tailwind.md.

## 1.7.1

### Fixed
- Action links (`formatter: :action`, all styles: buttons, links, dropdown) and `formatter: :link` navigate the whole page. They render inside the table's `<turbo-frame>`, so following one ended in Turbo's "Content missing"; they now carry `data-turbo-frame="_top"`. A `data: { turbo_frame: "modal" }` on the action (or in the link's new `data:` option) still wins.

## 1.7.0

### Changed
- The table is always light: dark mode is removed (no `dark:` classes in the views, formatters or JavaScript), so neither the system color scheme nor a host app's `.dark` class changes it. The table root sets `color-scheme: light` (`scheme-light`), keeping native controls (date pickers, selects, checkboxes, scrollbars) light as well.

## 1.6.0

### Added
- Translations for German, French, Spanish, Greek and Italian (`de`, `fr`, `es`, `el`, `it`) next to English and Polish. Every key can be overridden in the host app's `config/locales`. Adds a `rails-i18n` dependency (month names, plural rules, number formats).
- Formatters `:number` (delimiter, precision, `unit`, `compact` 1.5k, `zero`), `:tags` / `:list` (badges from an Array, relation or comma string, `limit` with "+N"), `:truncate` (full text in a tooltip), `:image` (square thumbnail), `:filesize` and `:duration` (translated).
- README documents the `:link`, `:avatar` and `:percent` formatters (they were added earlier) and the Roadmap no longer lists them.
- MCP server (`bundle exec infotable-mcp`, needs the `mcp` gem in the host app) that lets an AI assistant create tables: `list_models`, `list_tables`, `describe_dsl`, `table_options`, `generate_table`, `validate_table`, the `new_table` prompt and the `infotable://readme` resource. See "MCP Server" in the README.
- `infotable:table` generator options: `--per-page`, `--sort=column:direction`, `--toolbar`, `--row-click`, `--infinite-scroll`, `--countless`, `--checkbox`, `--authorize`.

### Changed
- Pagination summary is one string, `infotable.pagination.summary_html` (and `summary_no_total_html`), so word order can differ per language. The keys `pagination.showing`, `to`, `of` and `results` are removed; apps that overrode them must override the new keys.
- Date formats `:short`, `:long`, `:time` and `:datetime` are localized (`infotable.formatters.date.*`, locale month names); English output is unchanged.
- Built-in formatters live in one registry, `Infotable::Formatters.built_in`; the "Unknown formatter" error lists them all.
- `:currency` takes the options you leave out from I18n (`number.currency.format`) instead of fixed `$ , .`; `:date` with `format: :relative` adds the exact time as a tooltip.
- CSV export joins an Array cell value with `", "`.
- Reordering columns in the drawer keeps the pins: dragging a pinned column among the pinned ones keeps it pinned, dragging it out unpins it, dragging an unpinned column among the pins pins it (it used to unpin everything).
- Pinned columns move to their edge, keeping their order, so several pinned columns sit side by side with no gap; unpinning restores the order.
- Pinned columns: only the innermost pinned column on each side gets an edge (an inset 1px line that sticks with the column) instead of every pinned cell carrying a gradient, so they no longer look like a layer under the table.
- `toolbar :rail`: the open drawer sits flush against the rail (no rounded corners, no heavy shadow), so there is no notch between them.
- Filters form: flat fields separated by hairlines, soft grey inputs with an indigo focus ring, a quiet "Clear all" button.

## 1.5.0

### Added
- `row_class ->(record) { }`, `row_data ->(record) { { key: value } }` (data-* on the `<tr>`) and `id="<dom_id>"` on every row (a base for Turbo Streams).
- `row_click`: rows fire a cancelable `infotable:row-click` event (`detail: { id, url, data, originalEvent }`); without `preventDefault()` the click falls back to the table's `row_link`. Rows are clickable with `row_click` alone, `row_link` keeps working as before.

### Security
- The installer's initializer now sets `config.parent_controller = "ApplicationController"` (it was commented out), and the README has a Security section: with the engine's default parent (`ActionController::Base`) a table without `authorize` is readable and exportable by anyone.

### Fixed
- CSV export no longer prefixes plain numbers (`-5`, `+48123456789`) with `'`; text that could be a formula still is.
- Infinite scroll kept working only until the first sort, search or per-page change.
- A column pinned by default (`pinned: :left`) can be unpinned in the columns drawer, and "reset" restores the default pins instead of unpinning them. Pinning from the drawer no longer paints cells white in dark mode: the drawer asks the table to apply order, visibility and pinning (the duplicated code is gone).
- Clicking an action `:dropdown` in a `row_link` table no longer follows the row link; row links use `Turbo.visit`.
- A subclassed table keeps its parent's `toolbar` and `export_columns`.
- Changing a filter keeps the rows-per-page choice.
- "Select all N matching" stays offered after infinite scroll loads more rows.
- An infinite-scroll request past the last page no longer appends the first page again; the end-of-list marker is translated and themed (`_end_indicator`).
- Text filters on a non-text column (`filter_type: :text` on an integer) no longer fail on PostgreSQL.
- A datetime filter's "from" starts at the beginning of the day in `Time.zone`, like "to" ends it.
- No primary-key tiebreaker is added to grouped queries (it broke `GROUP BY` on another column).
- The columns drawer survives browsers without `localStorage`; the history state no longer needs `crypto.randomUUID` (plain-HTTP origins).
- `BooleanFormatter` `style: :icon` has an accessible name.
- A capped "select all matching" (`max_select_all`) takes the first N rows in the table's sort order instead of arbitrary ones.
- Selecting 500 rows renders the selection once instead of once per row; applying column visibility is a single pass over the cells.

### Changed
- `config.max_select_all` defaults to 4000 (was 10000): every id is sent as `ids[]` and Rack accepts 4096 parameters per request. A GET batch action with thousands of ids can also exceed URL limits; use `post`/`patch`/`delete` for large selections.
- sortablejs is served with the gem (`infotable/vendor/sortable.esm.js`) instead of a jsDelivr CDN pin.
- Unknown `column` options (a typo like `sortble:`) are logged as a warning.
- `TableResolver` memoizes the class names it tries.
- Fresher table look: quieter header (medium weight, grey), flat row hover instead of the lifted row, lighter row dividers.
- Pinned columns show a pushpin in their header, tilted to the side they are pinned to; the pin buttons in the column list use the same icon instead of chevrons.
- Pinned cells no longer use hard-coded white/grey backgrounds with `!important`; they follow dark mode and the row hover.

### Removed
- Unused `build_export_params` helper, `showLoading` / `hideLoading` and the no-op `config.infotable` engine options.
- `package.json` `files` listed a nonexistent `app/assets/stylesheets`; it now ships `app/assets/tailwind`.

## 1.4.1

### Fixed
- Action columns are no longer clipped to their width: it is a minimum now, and the column grows to show all its buttons (a `width: "150px"` column with three buttons used to hide the last ones).

## 1.4.0

### Added
- `table_height :fill` (optionally `offset: 32`): the rows area grows until the table and its pagination end `offset` px above the bottom of the window, and follows window resizes. `table_min_height` is the floor. `:fixed` (default) keeps `table_max_height`.

### Changed
- `toolbar :rail`: the rail slides left to stay visible beside the open drawer; clicking anywhere on it (or its active tab's button) collapses the drawer.
- Filter drawer restyle: grey body with white filter cards, small uppercase labels, correct rounded corners and a softer shadow.

## 1.3.0

### Added
- CSV export follows the user's on-screen column order, never exports action columns, and has `export_columns :a, :b` (default list and pool) and `exportable: false` per column.
- "Select all N matching" in batch actions: new `tables/:name/ids` endpoint, capped by `config.max_select_all` (default 10000); hidden for countless tables.
- Active filter chips above the rows (each removable, "Clear all filters" from two on) and a filtered empty state with a clear button.
- Column widths: drag the handle on a header's right edge (or focus it and press Left/Right, Shift for bigger steps); double-click resets. Widths are remembered per browser; `resizable_columns false` turns it off.
- Mobile layout: the toolbar stacks on narrow screens, the search takes the full width, chips and the batch bar wrap.
- Dark mode (`prefers-color-scheme`; for a `.dark` class add `@custom-variant dark (&:where(.dark, .dark *));` to your Tailwind CSS).

### Changed
- Action columns are never part of a CSV export, even when named in `visible_columns`.

## 1.2.0

### Added
- Number and date filters in the drawer have an operator select: Between (from/to, the default), Equals, Greater than, Before, After, Is empty, ... Single-value operators show one input; the choice is kept in shared links (`url_state`).

## 1.1.0

### Added
- `toolbar :rail`: hides the header bar and puts the controls on a slim vertical rail at the table's right edge: filters (with a badge counting the columns that have an active filter), columns, CSV export and refresh. Global search moves to the top of the drawer. The default stays `toolbar :header`.

## 1.0.1

### Fixed
- Tailwind did not scan the gem's views when the gem was installed outside the app (no styles for the drawer, spinner, ...). The gem now ships `app/assets/tailwind/infotable/engine.css` and the installer adds `@import "../builds/tailwind/infotable";` to the Tailwind entry file. The generated `infotable.css(.erb)`, its Rake task, the `INFOTABLE_*_PATH` env variables and `Infotable.views_path` / `formatters_path` are gone; upgrade steps are in `docs/tailwind.md`.

## 1.0.0

### Breaking / behaviour changes
- Requires Ruby >= 3.3 (Pagy 43).
- `query_sql` requires `model:`.
- Requires Pagy 43 (`~> 43.0`); the host app's own Pagy usage must be on 43 too. Pagy is no longer included anywhere except the engine's controller (`Pagy::Method`).
- PostgreSQL and SQLite are the supported databases (SQLite matches case-insensitively for ASCII only).
- Unknown formatter names (`formatter: :curency`) now raise `Infotable::Error` instead of rendering `value.to_s`.
- `nil_value` / `empty_value` placeholders now also apply to named formatters (`:currency`, `:date`, `:badge`, ...).
- The default `drawer_width` is `"26rem"` (what the drawer always used); `drawer_position` and `drawer_width` now take effect.
- `theme`, `turbo_enabled` and `pagination_gem` configuration options remain accepted but have no effect.
- Pagy is no longer included into every host controller and view.
- Actions with `method:` use `data-turbo-method` / `data-turbo-confirm` (they relied on rails-ujs before).

### Added
- SQLite support: text filters and global search use `LIKE ... ESCAPE` there (`Infotable::Sql`); the suite runs on both databases (`DB=sqlite3 bin/rails test`).
- Browser system tests (Capybara + Cuprite, `bin/rails test:system`) for search, sorting, the filter drawer, per-page/pagination, batch actions and URL state; JavaScript errors fail the test.
- `rails generate infotable:table MODEL [--only=..] [--skip=..]` writes a table definition from the model's columns (enums become select filters, secrets and foreign keys are skipped, `belongs_to` come as hints).
- Formatters `:link` (only http(s), mailto, tel and relative URLs are linked), `:avatar` and `:percent`.
- Select filter options: `filter_options_cache:` caches a Proc's result, `filter_options_limit:` / `config.max_filter_options` (500) cap the `<option>`s and the drawer says when a list was cut.
- Table state in the URL (`?users_table[search]=..&users_table[page]=2`): shareable links, reload keeps the table, Back works. `config.url_state` / `url_state false` per table.
- `aria-current="page"` on the current page number.
- Action column `style: :dropdown` is a real menu (`<details>`), not a list of links.
- Drawer accessibility: `role=dialog`, labelled, `inert` while closed, focus in/out.
- `query_sql "SELECT ...", model: User` now works: the SQL becomes an aliased sub-select, so filters, search, sorting, pagination and export apply (it used to return a bare `ActiveRecord::Result` and could not). `model:` is required.
- Multi-column sorting: `sort=name:asc,age:desc` (Shift+click on headers, max 3, numbered indicators); `sort_column`/`sort_direction` keep working.
- `countless` tables: pagination without `COUNT(*)` (prev/next only).
- Batch actions: `checkbox_column`, `batch_actions { action ... }`, selection bar, `ids[]` sent to your endpoint.
- Global search over `searchable: true` columns.
- `authorize { |controller| ... }` per table (403), `config.parent_controller`, and `query { |controller| ... }`.
- Column option `includes:` preloads associations used by `value:`/formatters (no N+1) for the table and CSV export.
- Column options `sql:`, `sort_sql:` and `value:` for association and computed columns.
- Number filter operators (`eq neq gt gte lt lte between is_empty is_not_empty`) and date operators (`on before after between is_empty is_not_empty`); `from`/`to` ranges keep working.
- `Infotable::TableResolver`: multi-word and namespaced table names (`:order_items_table`, `cms_admins_users_table`).
- en/pl translations for filter operators, placeholders, formatters and the drawer title.
- Dummy-app formatters escape user data (XSS regression test).
- Test suite (minitest, PostgreSQL) and CI with a Postgres service.

### Fixed
- Several tables per page: filter control ids are prefixed with the table name (they collided for tables sharing column names); the text-filter inline `<script>` is gone (works under a strict CSP) and clearing filters finds controls by name inside the table's own form.
- Hostile/random params no longer 500 (select filters cast to column type, NUL bytes, NaN, non-string params, out-of-range values -> 400); covered by a seeded fuzz test.
- No more `ostruct` dependency (removed from default gems in Ruby 3.5; the `_table` partial also failed with `uninitialized constant OpenStruct` when rendered before the helper).
- Filters are kept across sorting, pagination, per-page changes and CSV export.
- Stable pagination: primary key is appended as the last `ORDER BY`.
- CSV export respects sorting, is streamed in batches, guards against formula injection and quotes the filename.
- Invalid `per_page` / `page` / `filters` params no longer return 500; `per_page` is capped at 500.
- Decimal bounds against integer columns in number filters no longer raise.
- Per-page selector uses the table's `per_page_options`.
- `pinned:` defaults apply on first load; `row_link` data attributes are no longer HTML-escaped.
- Subclassed tables inherit their parent's definition; `filter_multi_select` is stored.
- Badge `cyan`, `DateFormatter` with String values, escaped action labels.
- Drawer click-outside listener leak and nested table controller on the per-page select.
