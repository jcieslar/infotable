require "test_helper"

class AggregatesRenderTest < ActionDispatch::IntegrationTest
  setup { create_users } # salaries 5000, 7000, 3000; ages 30, 45, 22; scores 1.5, 2.5, nil

  def footer_texts(body = response.body)
    Nokogiri::HTML(body).css("tfoot td[data-column-name]").to_h { [ _1["data-column-name"], _1.text.squish ] }
  end

  test "the footer totals every page, formatted like the column's cells" do
    get "/infotable/tables/totals_table"
    assert_response :success

    assert_select "tbody tr", 2
    assert_select "tfoot#totals_table_tfoot.sticky.bottom-0 tr", 1
    texts = footer_texts
    assert_equal "Sum $15,000.00", texts["salary"]
    assert_equal "Avg 32.33", texts["age"]
    assert_equal "Count 3", texts["email"]
    assert_equal "Max ~2.5", texts["score"] # a Proc formatter gets the total (and nil for the record)
    assert_equal "", texts["name"]
  end

  test "the footer has a cell per body cell, in the same order, with the theme's classes" do
    get "/infotable/tables/totals_table"
    doc = Nokogiri::HTML(response.body)
    theme = Infotable::Themes.fetch(:default)

    assert_equal doc.css("tbody tr:first-child td").size, doc.css("tfoot td").size
    assert_equal doc.css("tbody tr:first-child td[data-column-name]").map { _1["data-column-name"] }, doc.css("tfoot td[data-column-name]").map { _1["data-column-name"] }
    assert_empty theme[:footer].split - doc.at_css("tfoot td[data-column-name=salary]")["class"].split
    assert_empty theme[:footer_label].split - doc.at_css("tfoot td[data-column-name=salary] span")["class"].split
  end

  test "filters and search narrow the totals" do
    get "/infotable/tables/totals_table", params: { filters: { status: { value: %w[active pending] } } }
    assert_equal "Sum $8,000.00", footer_texts["salary"]
    assert_equal "Count 2", footer_texts["email"]

    get "/infotable/tables/totals_table/data", params: { search: "bob" }
    assert_equal "Sum $7,000.00", footer_texts["salary"]
    assert_equal "Avg 45.0", footer_texts["age"]
  end

  test "a page past the end, a sort or a page size do not change the totals" do
    get "/infotable/tables/totals_table", params: { page: 2, per_page: 1, sort_column: "name", sort_direction: "desc" }
    assert_equal "Sum $15,000.00", footer_texts["salary"]
  end

  test "no footer without aggregate columns, nor for an empty result" do
    get "/infotable/tables/users_table"
    assert_select "tfoot", 0

    get "/infotable/tables/totals_table", params: { search: "nobody-matches" }
    assert_select "tfoot", 0
  end

  test "the footer endpoint answers a Turbo Stream for the current filters" do
    get "/infotable/tables/totals_table/footer", params: { filters: { status: { value: "inactive" } }, page: 3 }
    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type

    stream = Nokogiri::HTML(response.body).at_css("turbo-stream")
    assert_equal "replace", stream["action"]
    assert_equal "totals_table_tfoot", stream["target"]
    texts = footer_texts(stream.at_css("template").inner_html)
    assert_equal "Sum $7,000.00", texts["salary"]
    assert_includes stream.at_css("template").inner_html, %(data-infotable--editor-target="updatedFooter")
  end

  test "the footer endpoint is 404 without aggregates and keeps the table's authorize" do
    get "/infotable/tables/users_table/footer"
    assert_response :not_found

    get "/infotable/tables/guarded_totals_table/footer"
    assert_response :forbidden
    get "/infotable/tables/guarded_totals_table/footer", params: { let_me_in: "1" }
    assert_response :success
  end

  test "the CSV export has no totals row" do
    get "/infotable/tables/totals_table/export", params: { visible_columns: "name,salary" }
    assert_equal 4, CSV.parse(response.body).size # header + 3 users
  end

  test "infinite scroll appends rows only" do
    get "/infotable/tables/totals_table/data", params: { page: 2 }, as: :turbo_stream
    assert_no_match(/tfoot/, response.body)
  end
end
