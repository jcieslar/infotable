require "application_system_test_case"

class ThemesPageTest < ApplicationSystemTestCase
  TABLES = %w[compact_users_table themed_users_table comfortable_users_table].freeze

  setup do
    8.times { |i| User.create!(name: "User #{i}", email: "user#{i}@example.com", company: "Acme", status: "active", age: 20 + i, salary: 1000 * i) }
    visit "/themes"
    TABLES.each { wait_for_table(_1) }
  end

  def measure(table, script)
    page.evaluate_script("(() => { const frame = document.querySelector('turbo-frame##{table}_content'); #{script} })()")
  end

  def row_height(table)
    measure(table, "return frame.querySelector('tbody tr').getBoundingClientRect().height")
  end

  def font_size(table)
    measure(table, "return getComputedStyle(frame.querySelector('tbody td[data-column-name=email]')).fontSize")
  end

  def background(table, row, column)
    measure(table, "return getComputedStyle(frame.querySelector('tbody tr:nth-child(#{row}) td[data-column-name=#{column}]')).backgroundColor")
  end

  test "the three themes render the same table at three densities" do
    compact, default, comfortable = TABLES.map { row_height(_1) }

    assert_operator compact, :<, default
    assert_operator default, :<, comfortable
    assert_equal %w[12px 14px 16px], TABLES.map { font_size(_1) }
  end

  test "comfortable stripes even rows, and the pinned column follows the stripe" do
    table = "comfortable_users_table"
    assert_selector "turbo-frame##{table}_content tbody td.infotable-pinned-left[data-column-name=id]"

    # Badges and links have their own colors, so read the row's color from the row itself
    stripe = measure(table, "return getComputedStyle(frame.querySelector('tbody tr:nth-child(2)')).backgroundColor")
    plain = measure(table, "return getComputedStyle(frame.querySelector('tbody tr:nth-child(1)')).backgroundColor")

    assert_not_equal plain, stripe
    assert_equal stripe, background(table, 2, "id")
    assert_equal "rgb(255, 255, 255)", background(table, 1, "id")
  end

  test "the compact header is small uppercase" do
    transform = measure("compact_users_table", "return getComputedStyle(frame.querySelector('thead th[data-column-name=email]')).textTransform")
    assert_equal "uppercase", transform
  end
end
