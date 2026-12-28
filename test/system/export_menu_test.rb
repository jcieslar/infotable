require "application_system_test_case"

class ExportMenuTest < ApplicationSystemTestCase
  def visit_products
    %w[Desk Chair Lamp].each { |name| Product.create!(name: name, stock_quantity: 5, price: 10) }
    visit "/products"
    wait_for_table("products_table")
  end

  def export_link(format)
    find("details[data-infotable--table-target=exportMenu] a[data-export-format=#{format}]")
  end

  test "the Export button opens a menu of the table's formats" do
    visit_products
    assert_no_selector "a[data-export-format]"

    find("summary", text: "Export").click
    assert_equal [ "CSV", "Excel (.xlsx)", "JSON" ], all("details[open] a[data-export-format]").map(&:text)
  end

  test "Escape and a click elsewhere close the menu" do
    visit_products

    summary = find("summary", text: "Export")
    summary.click
    assert_selector "details[open]"
    summary.send_keys(:escape)
    assert_no_selector "details[open]"
    assert_equal "Export", page.evaluate_script("document.activeElement.textContent").strip

    summary.click
    assert_selector "details[open]"
    find("turbo-frame#products_table_content table thead").click
    assert_no_selector "details[open]"
  end

  test "every format's link follows the search" do
    visit_products
    fill_in "search", with: "desk"
    assert_selector "turbo-frame#products_table_content tbody tr", count: 1

    find("summary", text: "Export").click
    page.document.synchronize do
      hrefs = %w[csv xlsx json].map { export_link(_1)[:href] }
      raise Capybara::ExpectationNotMet, hrefs.inspect unless hrefs.all? { _1.include?("search=desk") }
    end
  end

  test "on the rail the menu opens next to its icon without toggling the drawer" do
    Author.create!(name: "Ann")
    visit "/authors"
    wait_for_table("authors_table")

    find("aside summary[title=Export]").click
    assert_selector "aside details[open] a[data-export-format=json]", text: "JSON"
    assert_no_selector "[data-infotable--drawer-target='drawer']:not([aria-hidden])"
  end
end
