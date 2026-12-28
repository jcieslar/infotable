require "application_system_test_case"

class DatePresetsTest < ApplicationSystemTestCase
  setup do
    create_users
    User.find_by!(name: "Carol Jones").update!(created_at: 40.days.ago)
  end

  def names(count)
    page.document.synchronize do
      list = all("turbo-frame#users_table_content tbody tr td strong").map(&:text)
      raise Capybara::ExpectationNotMet, "expected #{count} rows, got #{list.inspect}" unless list.size == count

      list.sort
    end
  end

  # The buttons are clicked where they are on screen, so wait until the drawer has slid in
  def open_filters
    find("button[data-action*='infotable--drawer#open']").click
    Timeout.timeout(5) { sleep 0.05 until evaluate_script("document.querySelector('[data-infotable--drawer-target=drawer]').getAnimations().length === 0") }
  end

  def quick_pick(label) = find("button[data-range-preset]", text: label)
  def chip = "[data-active-filter='created_at']"

  test "a quick pick filters by a relative range that a link keeps" do
    visit "/users"
    wait_for_table("users_table")
    open_filters

    quick_pick("Last 7 days").click
    assert_selector chip, text: "Last 7 days"
    assert_equal [ "Alice Smith", "Bob_100%" ], names(2)
    assert_equal "true", quick_pick("Last 7 days")["aria-pressed"]
    assert_equal "last_7_days", find("select[name='filters[created_at][op]']").value
    assert_no_selector "input[name='filters[created_at][from]']" # no date inputs for a preset

    visit current_url
    wait_for_table("users_table")
    assert_selector chip, text: "Last 7 days"
    names(2)
    open_filters
    assert_equal "true", quick_pick("Last 7 days")["aria-pressed"]

    quick_pick("Last 7 days").click
    assert_no_selector chip
    names(3)
    assert_equal "false", quick_pick("Last 7 days")["aria-pressed"]
    assert_selector "input[name='filters[created_at][from]']"
  end
end
