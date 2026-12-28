require "test_helper"
require "zip"

class ExportFormatsTest < ActionDispatch::IntegrationTest
  setup { @alice, @bob, @carol = create_users }

  def export(format, params = {})
    get "/infotable/tables/export_formats_table/export.#{format}", params: params
    assert_response :success
  end

  # The cells of the first sheet, row by row: { type:, value:, formula: }
  def sheet_rows(body)
    xml = nil
    Zip::File.open_buffer(StringIO.new(body)) { |zip| xml = zip.read("xl/worksheets/sheet1.xml") }
    Nokogiri::XML(xml).remove_namespaces!.css("sheetData row").map do |row|
      row.css("c").map { |c| { type: c["t"], value: (c.at_css("is t") || c.at_css("v"))&.text, formula: c.at_css("f")&.text } }
    end
  end

  test "JSON: an object per row keyed by column name, with typed values" do
    export(:json)

    assert_equal "application/json", response.media_type
    rows = JSON.parse(response.body)
    assert_equal [ "Alice Smith", "Bob_100%", "Carol Jones" ], rows.map { _1["name"] }
    alice, _bob, carol = rows
    assert_equal %w[name company age salary active labels created_at], alice.keys
    assert_equal 30, alice["age"]
    assert_equal BigDecimal("5000"), BigDecimal(alice["salary"])
    assert_equal true, alice["active"]
    assert_equal %w[active Acme], alice["labels"]
    assert_in_delta @alice.created_at.to_f, Time.iso8601(alice["created_at"]).to_f, 0.001
    assert_nil carol["company"]
    assert_equal false, carol["active"]
  end

  test "JSON follows the requested columns, sort and search" do
    export(:json, visible_columns: "age,name", sort: "age:desc", search: "o")

    assert_equal [ { "age" => 45, "name" => "Bob_100%" }, { "age" => 22, "name" => "Carol Jones" } ], JSON.parse(response.body)
  end

  test "JSON of an export longer than one batch has every row once, in order" do
    now = Time.current
    User.insert_all(Array.new(2_100) { |i| { name: "User #{i}", email: "u#{i}@example.com", age: i % 50, created_at: now, updated_at: now } })

    export(:json, visible_columns: "name", sort: "age:desc,name:asc")

    assert_equal User.order(age: :desc, name: :asc).pluck(:name), JSON.parse(response.body).map { _1["name"] }
  end

  test "JSON of no rows is an empty array" do
    export(:json, search: "nobody")

    assert_equal [], JSON.parse(response.body)
  end

  test "XLSX: a header row of labels, then typed cells" do
    export(:xlsx)

    assert_equal Infotable::Export::FORMATS[:xlsx].mime, response.media_type
    header, alice, _bob, carol = sheet_rows(response.body)
    assert_equal %w[Name Company Age Salary Active Labels Joined], header.map { _1[:value] }
    assert_equal({ type: "inlineStr", value: "Alice Smith", formula: nil }, alice[0])
    assert_equal [ "n", "30" ], alice[2].values_at(:type, :value)
    assert_equal 5000, alice[3][:value].to_f
    assert_equal [ "b", "1" ], alice[4].values_at(:type, :value)
    assert_equal "active, Acme", alice[5][:value]
    # a time is an Excel date: days since 1899-12-30 in the time's own zone
    joined = @alice.created_at
    assert_in_delta (joined.to_f + joined.utc_offset - Time.utc(1899, 12, 30).to_f) / 86_400, alice[6][:value].to_f, 1.0 / 86_400
    assert_nil carol[1][:value]
  end

  test "XLSX text stays text: never a number, never a formula" do
    User.create!(name: "=HYPERLINK(\"http://evil\")", email: "x@example.com", company: "00123")

    export(:xlsx, visible_columns: "name,company", search: "evil")

    cells = sheet_rows(response.body).last
    assert_equal [ "inlineStr", "=HYPERLINK(\"http://evil\")", nil ], cells[0].values_at(:type, :value, :formula)
    assert_equal [ "inlineStr", "00123" ], cells[1].values_at(:type, :value)
  end

  test "the file name and type follow the format" do
    export(:xlsx)
    assert_match(/\Aattachment; filename="export_formats_table_\d{8}_\d{6}\.xlsx"\z/, response.headers["Content-Disposition"])

    export(:csv)
    assert_equal "text/csv", response.media_type
    assert_match(/\.csv"\z/, response.headers["Content-Disposition"])
  end

  test "without an extension the export is the table's first format" do
    get "/infotable/tables/json_first_export_table/export"
    assert_equal "application/json", response.media_type

    get "/infotable/tables/users_table/export"
    assert_equal "text/csv", response.media_type
  end

  test "a format the table does not offer is a 404" do
    get "/infotable/tables/users_table/export.json"
    assert_response :not_found

    get "/infotable/tables/export_formats_table/export.pdf"
    assert_response :not_found
  end

  test "export_formats rejects unknown formats" do
    error = assert_raises(ArgumentError) { build_table { export_formats :csv, :pdf } }
    assert_match(/Unknown export format :pdf. Must be one of csv, xlsx, json/, error.message)
  end

  test "export_formats :xlsx without the caxlsx gem says how to add it" do
    Infotable::Export.stub(:gem_available?, false) do
      error = assert_raises(Infotable::Error) { build_table { export_formats :csv, :xlsx } }
      assert_match(/needs the caxlsx gem: add `gem "caxlsx"` to your Gemfile/, error.message)
    end
  end

  test "subclasses inherit the export formats" do
    assert_equal %i[csv xlsx json], Class.new(ExportFormatsTable).export_format_list.map(&:name)
    assert_equal %i[csv], build_table.export_format_list.map(&:name)
  end
end
