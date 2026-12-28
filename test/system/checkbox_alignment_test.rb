require "application_system_test_case"

class CheckboxAlignmentTest < ApplicationSystemTestCase
  test "the select-all checkbox lines up with the row checkboxes" do
    User.create!(name: "Ann", email: "ann@example.com", status: "active", age: 30)
    visit "/rows"
    wait_for_table("detailed_users_table")

    head_x = page.evaluate_script("document.querySelector('thead input[type=checkbox]').getBoundingClientRect().left")
    row_x = page.evaluate_script("document.querySelector('tbody input[type=checkbox]').getBoundingClientRect().left")
    assert_in_delta head_x, row_x, 0.5
  end
end
