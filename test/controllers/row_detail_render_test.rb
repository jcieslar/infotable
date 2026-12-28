require "test_helper"

class RowDetailRenderTest < ActionDispatch::IntegrationTest
  setup { @alice, @bob, @carol = create_users }

  def doc = Nokogiri::HTML5(response.body)

  test "each row starts with a toggle holding its detail URL, from the block run in the view" do
    get "/infotable/tables/detail_rows_table"

    assert_response :success
    rows = doc.css("tbody > tr")
    assert_equal [ "/users/#{@alice.id}/details", "/users/#{@bob.id}/details", nil ], rows.map { _1.at_css("td:first-child button[data-detail-url]")&.[]("data-detail-url") }
    toggle = rows.first.at_css("button[data-detail-url]")
    assert_equal "false", toggle["aria-expanded"]
    assert_equal "Row details", toggle["aria-label"]
    assert_equal "infotable--table#toggleDetail", toggle["data-action"]
    assert_equal 4, rows.last.css("td").size, "a row without a detail keeps the toggle's cell"
  end

  test "the header, the footer and the detail row template line up with the toggle column" do
    get "/infotable/tables/detail_rows_table"

    assert_equal "Details", doc.at_css("thead th:first-child .sr-only").text
    assert_equal 4, doc.css("thead th").size
    assert_equal 4, doc.css("tfoot td").size
    detail = doc.at_css("template[data-infotable-detail-template]").children.at_css("tr[data-infotable-detail]")
    frame = detail.at_css("td turbo-frame")
    assert_equal "lazy", frame["loading"]
    assert_equal "_top", frame["target"]
    assert_equal "The details could not be loaded.", frame["data-failed-text"]
  end

  test "rows appended by infinite scroll and re-rendered rows get the toggle too" do
    get "/infotable/tables/detail_rows_table/data", params: { per_page: 1, page: 2 }, as: :turbo_stream
    assert_equal "/users/#{@bob.id}/details", doc.at_css("tr#user_#{@bob.id} button[data-detail-url]")["data-detail-url"]
  end

  test "row_detail takes a block or a Proc; subclasses inherit it" do
    assert_raises(ArgumentError) { build_table { row_detail "/static" } }
    assert build_table { row_detail ->(user) { "/u/#{user.id}" } }.row_detail?
    assert_not build_table.row_detail?

    get "/infotable/tables/inherited_detail_rows_table"
    assert_equal "/users/#{@alice.id}/details", doc.at_css("tr#user_#{@alice.id} button[data-detail-url]")["data-detail-url"]
  end
end
