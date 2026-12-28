require "test_helper"

class CellPartialTest < ActionDispatch::IntegrationTest
  setup { @alice, @bob, @carol = create_users }

  def cells(column)
    Nokogiri::HTML5(response.body).css("td[data-column-name=#{column}] [data-partial-cell=#{column}]").map { [ _1["data-record"], _1.text ] }
  end

  test "the app's partial renders the cell with the record, the raw value and the column" do
    get "/infotable/tables/partial_cells_table"

    assert_response :success
    assert_equal [ [ @alice.id.to_s, '"active"' ], [ @bob.id.to_s, '"inactive"' ] ], cells(:status)
    assert_equal [ [ @alice.id.to_s, "30" ], [ @bob.id.to_s, "45" ] ], cells(:age)
  end

  test "rows appended by infinite scroll render the partial" do
    get "/infotable/tables/partial_cells_table/data", params: { page: 2 }, as: :turbo_stream

    assert_response :success
    assert_equal [ [ @carol.id.to_s, '"pending"' ] ], cells(:status)
  end

  test "a row re-rendered after an edit renders the partial" do
    patch "/infotable/tables/partial_cells_table/rows/#{@alice.id}", params: { column: "name", row: { name: "Alicia" } },
                                                                    headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_equal [ [ @alice.id.to_s, '"active"' ] ], cells(:status)
  end

  test "the CSV export and the footer total keep the raw value" do
    get "/infotable/tables/partial_cells_table/export"

    assert_equal [ %w[active 30], %w[inactive 45], %w[pending 22] ], CSV.parse(response.body, headers: true).map { [ _1["status"], _1["age"] ] }

    get "/infotable/tables/partial_cells_table"
    assert_equal "97", Nokogiri::HTML5(response.body).at_css("tfoot td[data-column-name=age] [data-aggregate]").text.strip
  end

  test "partial: and formatter: cannot be combined" do
    error = assert_raises(ArgumentError) { build_table { column :status, partial: "users/status_cell", formatter: :badge } }
    assert_match(/column :status: partial: and formatter:/, error.message)
  end
end
