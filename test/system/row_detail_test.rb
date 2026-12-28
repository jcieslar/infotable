require "application_system_test_case"

# DetailedUsersTable on /rows: row_detail, a checkbox column, row_link "#user-<id>", an editable name
class RowDetailTest < ApplicationSystemTestCase
  TABLE = "detailed_users_table".freeze

  setup do
    @ann = User.create!(name: "Ann", email: "ann@example.com", company: "Acme", status: "active", age: 30)
    @bob = User.create!(name: "Bob", email: "bob@example.com", company: "Globex", status: "pending", age: 40)
    visit "/rows"
    wait_for_table(TABLE)
  end

  def row(user) = find("##{TABLE}_content tbody > tr#user_#{user.id}")
  def toggle(user) = row(user).find("button[data-detail-url]")
  def detail_id(user) = "#{TABLE}_user_#{user.id}_detail"

  def press(*keys)
    page.driver.browser.keyboard.type(*keys)
  end

  def focused_row
    page.evaluate_script("document.activeElement.closest('tr')?.id")
  end

  test "the toggle opens the record's detail in a row below it, across the visible columns, and closes it" do
    assert_equal "false", toggle(@ann)["aria-expanded"]

    toggle(@ann).click

    detail = find("tr##{detail_id(@ann)}")
    assert_selector "tr##{detail_id(@ann)} [data-user-details='#{@ann.id}']", text: "Acme"
    assert_equal "true", toggle(@ann)["aria-expanded"]
    assert_equal detail_id(@ann), toggle(@ann)["aria-controls"]
    assert_equal detail_id(@ann), page.evaluate_script("document.getElementById('user_#{@ann.id}').nextElementSibling.id")
    # toggle, checkbox, name, email, status, age (company is hidden)
    assert_equal 6, detail.find("td")["colspan"].to_i
    assert_no_current_path(/#user-/, url: true) # the row_link was not followed

    toggle(@ann).click
    assert_no_selector "tr##{detail_id(@ann)}", visible: true
    assert_equal "false", toggle(@ann)["aria-expanded"]

    # checkboxes count rows, not detail rows
    find("##{TABLE}_content thead input[type=checkbox]").check
    assert_equal 2, all("##{TABLE}_content tbody input[type=checkbox]:checked").size
  end

  test "Right opens a focused row's detail, Left closes it, and Down moves past an open detail to the next row" do
    # the row Tab reaches (the first one), once the keyboard controller has picked it
    assert_selector "tr#user_#{@ann.id}[tabindex='0']"
    page.execute_script("document.getElementById('user_#{@ann.id}').focus()")

    press(:right)
    assert_selector "tr##{detail_id(@ann)}", visible: true
    assert_equal "user_#{@ann.id}", focused_row

    press(:left)
    assert_no_selector "tr##{detail_id(@ann)}", visible: true

    press(:right, :down)
    assert_selector "tr##{detail_id(@ann)}", visible: true
    assert_equal "user_#{@bob.id}", focused_row
    press(:up)
    assert_equal "user_#{@ann.id}", focused_row
  end

  test "a row re-rendered by a save keeps its open detail" do
    toggle(@ann).click
    assert_selector "tr##{detail_id(@ann)} [data-user-details]"

    row(@ann).find("td[data-column-name=name]").double_click
    find("##{TABLE}_inline_editor input[name='row[name]']").send_keys([ :command, "a" ], "Annie", :enter)

    assert_selector "tr#user_#{@ann.id} td[data-column-name=name]", text: "Annie"
    assert_equal "true", toggle(@ann)["aria-expanded"]
    assert_equal detail_id(@ann), page.evaluate_script("document.getElementById('user_#{@ann.id}').nextElementSibling.id")
    assert_selector "tr##{detail_id(@ann)} [data-user-details]", visible: true
  end
end
