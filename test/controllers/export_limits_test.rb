require "test_helper"

class ExportLimitsTest < ActionDispatch::IntegrationTest
  setup do
    create_users
    AuditedExportTable.exports = []
  end

  teardown { Infotable.reset_configuration! }

  test "more rows than max_export_rows: the export is refused with what to do" do
    get "/infotable/tables/limited_export_table/export.csv"

    assert_response :unprocessable_entity
    assert_equal "text/plain", response.media_type
    assert_equal "More than 2 rows match. Narrow the search or filters to export them.", response.body
  end

  test "every format is refused, XLSX too" do
    get "/infotable/tables/export_formats_table/export.xlsx", params: { search: "o" }
    assert_response :success

    Infotable.configuration.max_export_rows = 1
    get "/infotable/tables/export_formats_table/export.xlsx", params: { search: "o" }
    assert_response :unprocessable_entity
  end

  test "a file never holds more rows than its limit, even when rows were added after the count" do
    columns = ExportFormatsTable.columns_for_export(%w[name])
    body = Infotable::Export.body(Infotable::Export::FORMATS[:json], table: ExportFormatsTable, columns: columns, query: User.order(:name), limit: 2)

    assert_equal [ "Alice Smith", "Bob_100%" ], JSON.parse(body.to_a.join).map { _1["name"] }
    assert_equal 3, User.count, "the connection is usable after a cut cursor"
  end

  test "up to max_export_rows the export has every row" do
    get "/infotable/tables/limited_export_table/export.json", params: { search: "o" }

    assert_response :success
    assert_equal [ "Bob_100%", "Carol Jones" ], JSON.parse(response.body).map { _1["name"] }.sort
  end

  test "config.max_export_rows limits every table without its own" do
    Infotable.configuration.max_export_rows = 2

    get "/infotable/tables/users_table/export"
    assert_response :unprocessable_entity

    get "/infotable/tables/unlimited_export_table/export"
    assert_response :success
    assert_equal 4, CSV.parse(response.body).size
  end

  test "the refusal is in the user's language, with the number formatted for it" do
    Infotable.configuration.max_export_rows = 1_000
    now = Time.current
    User.insert_all(Array.new(1_001) { |i| { name: "U#{i}", email: "u#{i}@example.com", created_at: now, updated_at: now } })

    get "/infotable/tables/users_table/export"
    assert_equal "More than 1,000 rows match. Narrow the search or filters to export them.", response.body

    I18n.with_locale(:pl) { get "/infotable/tables/users_table/export" }
    assert_equal "Pasuje ponad 1 000 wierszy. Zawęź wyszukiwanie lub filtry, aby je wyeksportować.", response.body
  ensure
    I18n.locale = I18n.default_locale
  end

  test "the limit counts grouped, eager-loading and query_sql tables by their rows" do
    ann = Author.create!(name: "Ann")
    bo = Author.create!(name: "Bo")
    3.times { |i| Post.create!(author: i.zero? ? bo : ann, title: "Post #{i}") }

    { "author_stats_table" => 2, "latest_eager_posts_table" => 2, "top_authors_table" => 2, "sql_source_table" => 2 }.each do |table, rows|
      Infotable.configuration.max_export_rows = rows
      get "/infotable/tables/#{table}/export"
      assert_response :success, table
      assert_equal rows, CSV.parse(response.body).size - 1, table

      Infotable.configuration.max_export_rows = rows - 1
      get "/infotable/tables/#{table}/export"
      assert_response :unprocessable_entity, table
    end
  end

  test "max_export_rows takes a positive Integer or nil" do
    [ 0, -1, "10", 1.5 ].each do |rows|
      assert_raises(ArgumentError) { build_table { max_export_rows rows } }
    end
  end

  test "an XLSX file holds at most what an Excel sheet does" do
    xlsx, csv = Infotable::Export::FORMATS.values_at(:xlsx, :csv)

    assert_equal 1_048_575, build_table.export_row_limit(xlsx)
    assert_nil build_table.export_row_limit(csv)
    assert_equal 10, build_table { max_export_rows 10 }.export_row_limit(xlsx)
  end

  test "on_export gets who exported what, before the file is sent" do
    get "/infotable/tables/audited_export_table/export.json",
        params: { scope: "active", search: "ali", filters: { name: { op: "contains", value: "smith" } }, sort: "age:desc", visible_columns: "age,name" }

    assert_response :success
    assert_equal 1, AuditedExportTable.exports.size
    export = AuditedExportTable.exports.first
    assert_equal AuditedExportTable, export.table
    assert_equal "ali", export.controller.params[:search]
    assert_equal :json, export.format
    assert_equal 1, export.rows
    assert_equal %i[age name], export.columns
    assert_equal({ "name" => { "op" => "contains", "value" => "smith" } }, export.filters)
    assert_equal "ali", export.search
    assert_equal [ [ "age", "desc" ] ], export.sort
    assert_equal :active, export.scope
  end

  test "on_export counts every matching row and is called for each export" do
    get "/infotable/tables/audited_export_table/export.csv", params: { scope: "all" }
    get "/infotable/tables/audited_export_table/export.json", params: { scope: "all" }

    assert_equal [ [ :csv, 3 ], [ :json, 3 ] ], AuditedExportTable.exports.map { [ _1.format, _1.rows ] }
    assert_equal [], AuditedExportTable.exports.first.sort
  end

  test "on_export is not called for an export that does not happen" do
    Infotable.configuration.max_export_rows = 2
    get "/infotable/tables/audited_export_table/export.csv", params: { scope: "all" }
    assert_response :unprocessable_entity

    get "/infotable/tables/audited_export_table/export.xlsx"
    assert_response :not_found

    assert_empty AuditedExportTable.exports
  end

  test "an exception in on_export stops the export" do
    error = assert_raises(RuntimeError) { get "/infotable/tables/failing_audit_export_table/export.csv" }
    assert_equal "audit log is down", error.message
  end

  test "the export links carry their limit and the note says it" do
    Infotable.configuration.max_export_rows = 50_000
    get "/products"
    links = Nokogiri::HTML(response.body).css("a[data-export-format]").index_by { _1["data-export-format"] }

    assert_equal %w[50000 50000 50000], links.values_at("csv", "xlsx", "json").map { _1["data-max-rows"] }
    assert_equal "More than 50,000 rows match. Narrow the search or filters to export them.", links["csv"]["data-limit-message"]
    assert_select "p[role=alert][hidden][data-infotable--table-target=exportNote]"
  end

  test "without a limit only an XLSX link carries one" do
    get "/products"
    links = Nokogiri::HTML(response.body).css("a[data-export-format]").index_by { _1["data-export-format"] }

    assert_nil links["csv"]["data-max-rows"]
    assert_equal "1048575", links["xlsx"]["data-max-rows"]
  end
end
