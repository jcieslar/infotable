# InfoTable Configuration
# For more configuration options, see: https://github.com/jcieslar/infotable

Infotable.configure do |config|
  # Default number of items per page
  config.default_per_page = 25

  # Available per-page options
  config.per_page_options = [ 10, 25, 50, 100 ]

  # Filter drawer position (:left or :right)
  config.drawer_position = :right

  # Drawer width
  config.drawer_width = "26rem" # px, rem, em, vw or %

  # SECURITY: tables are served under /infotable/tables/:name (rows, export, ids, footer, row
  # edits, batch actions). The engine controllers inherit from this controller, so authentication,
  # locale, tenant scoping etc. of your app also protect the tables. With the default
  # (ActionController::Base) nothing does: anyone can read and export every table that has no
  # `authorize { ... }` block.
  config.parent_controller = "ApplicationController"

  # Look of every table: :default, :compact (dense grid) or :comfortable (larger text, zebra rows).
  # A table picks its own with `theme :compact`; see "Themes & styling" in the README.
  # config.theme = :default

  # Mirror search, filters, sort and page in the address bar (shareable links, Back button)
  # config.url_state = true

  # Filter behavior: true = auto-apply filters (debounced, no Apply button), false = manual apply button
  config.autofilter = true

  # Refuse exports of more rows (the user is asked to narrow the search or filters); nil = no limit.
  # A table sets its own with `max_export_rows 10_000`; see "Export" in the README.
  # config.max_export_rows = 50_000

  # "Select all N matching" sends a `url:` batch action at most this many ids (a JSON body of
  # about 500 KB at 50,000); `handler:` actions have no limit. See "Batch actions" in the README.
  # config.max_select_all = 50_000
end
