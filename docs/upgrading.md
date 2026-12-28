# Upgrading InfoTable

This guide lists what can break between versions and what to change. The [changelog](../CHANGELOG.md) lists everything that changed.

## 1.8 to 1.9

Most apps upgrade with no code change. The table DSL of 1.8 works in 1.9, and your batch action endpoints still get `params[:ids]` as an Array. Work through the steps below in order; each says who it affects.

### 1. Update the gem and rebuild the CSS

```bash
bundle update infotable
bin/rails tailwindcss:build   # with Tailwind from npm: yarn build:css
```

1.9 adds the `detail_toggle`, `detail_row` and `detail_cell` theme slots, whose classes are new to your stylesheet. Tailwind generates them on the next build.

A theme you made with `config.register_theme` (or `Infotable::Themes.register`) takes the new slots from its `base:` theme. A theme built with `Infotable::Theme.new` and a full Hash of slots raises `ArgumentError` until you add the three slots.

### 2. Fix the deprecation warnings

**Who:** apps that set `config.turbo_enabled` or `config.pagination_gem`, or call `slim_rows` or `slim_rows_enabled?`. These print a deprecation warning in 1.9 and go away in 2.0. With `config.active_support.deprecation = :raise` (common in `config/environments/test.rb`), they raise.

`turbo_enabled` and `pagination_gem` never had an effect. Delete them:

```ruby
# Before: config/initializers/infotable.rb
Infotable.configure do |config|
  config.turbo_enabled = true
  config.pagination_gem = :pagy
  config.default_per_page = 25
end

# After
Infotable.configure do |config|
  config.default_per_page = 25
end
```

Replace `slim_rows` with `row_size`:

```ruby
# Before
class OrdersTable < Infotable::Base
  slim_rows true
end

# After
class OrdersTable < Infotable::Base
  row_size :slim
end
```

For `slim_rows false`, delete the line: without `row_size`, the table's theme decides. Replace `OrdersTable.slim_rows_enabled?` with `OrdersTable.row_size_value == :slim`.

### 3. Read batch actions as objects

**Who:** code that reads `batch_action_list`, for example a custom view or a test.

`batch_action_list` holds `Infotable::BatchAction` values instead of Hashes, and `Infotable::BatchActions` is gone. A Hash lookup raises `NoMethodError`:

```ruby
# Before
PostsTable.batch_action_list.map { |action| [action[:name], action[:method]] }

# After
PostsTable.batch_action_list.map { |action| [action.name, action.http_method] }
```

| 1.8 | 1.9 |
|-----|-----|
| `action[:name]`, `action[:label]`, `action[:url]`, `action[:confirm]`, `action[:color]` | `action.name`, `action.label`, `action.url`, `action.confirm`, `action.color` |
| `action[:method]` | `action.http_method` |
| `batch_action_list.find { _1[:name] == :archive }` | `find_batch_action(:archive)` |

A mistake in a definition now raises `ArgumentError` when the table class loads: an action without `url:` (or `handler:`), an unknown option, or the same name twice, also in a subclass that adds an action its parent has.

### 4. Handle "select all matching" in selection listeners

**Who:** JavaScript that listens to `infotable:selection-changed`.

With every matching row selected, the browser no longer collects the rows' ids. The event's `detail` is `{ table, ids, all, count }`, and with `all: true`, `ids` is empty:

```javascript
// Before
document.addEventListener("infotable:selection-changed", (event) => {
  updateCounter(event.detail.ids.length)
})

// After
document.addEventListener("infotable:selection-changed", (event) => {
  const { ids, all, count } = event.detail
  updateCounter(all ? count : ids.length)
})
```

When you need the ids of every matching row, read them from `GET /infotable/tables/:table_name/ids` with the table's params (see [Read the selection in JavaScript](batch_actions.md#read-the-selection-in-javascript)).

### 5. Check your batch action endpoints

**Who:** apps with `url:` batch actions.

The ids arrive in a JSON body (`{ "ids": [...], "fields": {...} }`) through a Turbo form submission, instead of `ids[]` form fields, which stopped at Rack's 4,096 parameters. Rails parses the body into `params`, so `params[:ids]` is the same Array of strings. Check these cases:

- **Other verbs.** `put`, `patch` and `delete` actions arrive as a POST with an `X-HTTP-Method-Override` header, instead of a `_method` field. Rails' `Rack::MethodOverride` middleware reads either. If your app removed that middleware, the request reaches your POST route.
- **Redirects.** Turbo follows a redirect after the submission. Answer with `status: :see_other`, so the next request is a GET:

  ```ruby
  # Before
  redirect_to posts_path

  # After
  redirect_to posts_path, status: :see_other
  ```

- **Large selections.** "Select all N matching" sends a `url:` action at most `config.max_select_all` ids. Its default went from 4,000 to 50,000, about 500 KB of JSON, which is under nginx's 1 MB default `client_max_body_size`. With a lower limit in front of your app (a proxy, a WAF), set `config.max_select_all` to fit it, or raise that limit.
- **`get` actions** still put `ids[]` in the URL.

New in 1.9, and worth a look while you are here: `handler:` actions that the engine runs without an endpoint, per-row `if:`, and `fields:` dialogs. `PostsTable.batch_scope(:name, params[:ids], self)` checks the ids an endpoint gets against the table's query. See [Batch actions](batch_actions.md).

### 6. Update overridden views and JavaScript

**Who:** apps that copied the gem's views into `app/views/infotable/`, or that call the table controller's actions from their own markup.

- The export action is `infotable--table#export` (was `infotable--table#exportCsv`):

  ```erb
  <%# Before %>
  <a href="..." download data-action="click->infotable--table#exportCsv">Export CSV</a>

  <%# After %>
  <a href="..." data-action="click->infotable--table#export">Export CSV</a>
  ```

- Export links have no `download` attribute. The response is an attachment either way, and without the attribute a refused export (over `max_export_rows`) can show its message.
- Copy the current versions of the views you override. 1.9 changed `_table`, `_rail`, `_table_rows`, `_table_footer`, `show`, `filters/_range` and `filters/_select` in `app/views/infotable/tables/`, and added `_export`, `_batch_dialog`, `_batch_flash` and `_frame`.

### 7. Update your translations

**Who:** apps that override InfoTable's texts or add a language of their own.

- `infotable.batch.truncated` is gone. Its replacement is `infotable.batch.send_first`.
- 1.9 adds keys under `infotable.table.buttons` (`export`, `export_xlsx`, `export_json`), `infotable.table.export`, `infotable.filters` (`quick_picks`, `date_presets`, `select_ops`, `options_truncated_first`), `infotable.batch` and `infotable.row_detail`. A language you added shows "translation missing" for them (or the English text, with `config.i18n.fallbacks`) until you translate them. [Translating InfoTable](i18n.md) lists the keys.

### 8. Check code that patches the engine's controller

**Who:** apps that subclass, patch or call private methods of `Infotable::TablesController`.

The request handling (params, query, scope, filters, search, sort, pagination and scope tab counts) moved from `Infotable::TablesController` into `Infotable::TableQuery`. The CSV writing moved into `Infotable::Export::Csv`. The methods that left the controller include `build_query`, `apply_sorting`, `parse_sorts`, `paginate`, `scope_counts` and `csv_safe`. Their behavior did not change. Move a patch to the new class, or better, use the DSL (`sort_sql:`, `sql:`, `scope`) or a [test helper](../README.md#testing-your-tables) instead of the patch.

### 9. Check links with multi-select filters

**Who:** code that builds table URLs or reads `params[:filters]` in a table's blocks.

A multi-select filter sends its values as `filters[status][value][]`, next to `filters[status][op]`, instead of `filters[status][]`. Links and bookmarks in the old shape still filter. Code that reads the filter from `controller.params` sees the new shape:

```ruby
# Before
controller.params.dig(:filters, :status)            # ["active", "pending"]

# After
controller.params.dig(:filters, :status, :value)    # ["active", "pending"]
```

### 10. Smaller changes you may notice

- The `:comfortable` theme's zebra stripes count table rows only (`:nth-child(even of .infotable-row)`), so an open detail row does not shift them.
- The table, keyboard and editor Stimulus controllers act only on their own table's rows and cells, not on those of a table rendered inside one of its rows.
- Batch action messages, the "Is" / "Is not" select filter operator and the date filter's quick picks are new texts in the table.

### New in 1.9

None of these needs a change to existing tables:

- [Cells from partials](../README.md#cells-from-partials): `column :status, partial: "orders/status"`.
- [Expandable rows](../README.md#expandable-rows): `row_detail { |order| main_app.order_details_path(order) }`.
- [Live updates](live_updates.md): `live_updates` and `Infotable.broadcast_row_update`.
- [Export formats](../README.md#export-csv-excel-json): `export_formats :csv, :xlsx, :json`, `max_export_rows` and `on_export`. XLSX needs `gem "caxlsx"`.
- [Instrumentation](../README.md#instrumentation): `query.infotable`, `export.infotable`, `update.infotable` and `batch.infotable`.
- [Date filter quick picks](../README.md#date-filter-date) and the [select filter's "Is not"](../README.md#select-filter-select).
- [Association columns](../README.md#association-columns): `column :author, association: true`.
- [Batch actions run by the engine](batch_actions.md): `handler:`, `if:` and `fields:`.
- [Test helpers](../README.md#testing-your-tables): `run_infotable(UsersTable, search: "ann", as: user)`.
