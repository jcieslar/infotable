require "test_helper"

class ExportButtonRenderTest < ActionDispatch::IntegrationTest
  def page_doc(path)
    get path
    assert_response :success
    Nokogiri::HTML(response.body)
  end

  test "a table with one format has one export link, named after the format" do
    doc = page_doc("/users")

    links = doc.css("a[data-export-format]")
    assert_equal 1, links.size
    assert_match %r{\A/infotable/tables/users_table/export\.csv\?}, links.first["href"]
    assert_equal "Export CSV", links.first.at_css("[data-infotable--table-target=exportButtonText]").text
    assert_equal "false", links.first["data-turbo"]
    assert_nil doc.at_css("details[data-infotable--table-target=exportMenu]")
  end

  test "a table with several formats has an Export menu with a link per format" do
    doc = page_doc("/products?products_table[search]=desk")

    menu = doc.at_css("details[data-infotable--table-target=exportMenu]")
    assert_equal "Export", menu.at_css("summary").text.strip
    links = menu.css("a[data-export-format]")
    assert_equal [ "CSV", "Excel (.xlsx)", "JSON" ], links.map { _1.text.strip }
    assert_equal %w[csv xlsx json], links.map { URI.parse(_1["href"]).path[/export\.(\w+)\z/, 1] }
    assert(links.all? { Rack::Utils.parse_nested_query(URI.parse(_1["href"]).query)["search"] == "desk" })
    assert(links.all? { _1["data-action"] == "click->infotable--table#export" })
  end
end
