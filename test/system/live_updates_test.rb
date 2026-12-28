require "application_system_test_case"

# DetailedUsersTable on /rows has live_updates: the page hears the table's stream and re-reads the
# rows a broadcast names
class LiveUpdatesTest < ApplicationSystemTestCase
  TABLE = "detailed_users_table".freeze

  setup do
    @ann = User.create!(name: "Ann", email: "ann@example.com", status: "active", age: 30)
    @bob = User.create!(name: "Bob", email: "bob@example.com", status: "pending", age: 40)
  end

  def open_page
    visit "/rows"
    wait_for_table(TABLE)
    assert_selector "turbo-cable-stream-source[connected]", visible: :all # broadcasts before this are lost
  end

  def cell(user, column) = find("##{TABLE}_content tr#user_#{user.id} td[data-column-name=#{column}]")

  test "a broadcast row update re-renders the row on an open page, in the user's column layout" do
    visit "/rows"
    page.execute_script(%(localStorage.setItem("infotable_columns_#{TABLE}", JSON.stringify({ email: false }))))
    open_page
    page.execute_script(%(window.updated = []; document.addEventListener("infotable:row-updated", e => window.updated.push(e.detail.id))))
    email = "##{TABLE}_content tr#user_#{@ann.id} td[data-column-name=email]"
    assert_selector email, visible: :hidden

    @ann.update!(name: "Annie", status: "inactive", email: "annie@example.com")
    Infotable.broadcast_row_update(DetailedUsersTable, @ann)

    assert_selector "tr#user_#{@ann.id} td[data-column-name=name]", text: "Annie"
    assert_equal "Inactive", cell(@ann, :status).text.strip # the partial cell
    assert_selector email, visible: :hidden, text: "annie@example.com" # the new row, laid out like the others
    assert_equal [ "user_#{@ann.id}" ], page.evaluate_script("window.updated")
  ensure
    page.execute_script("localStorage.clear()")
  end

  test "a ticked row stays ticked when a broadcast re-renders it, and its batch actions follow the new row" do
    open_page
    checkbox = "##{TABLE}_content tr#user_#{@bob.id} input[data-infotable--table-target=rowCheckbox]"
    find(checkbox).click
    assert_selector "[data-infotable--table-target=batchCount]", text: "1 selected"
    assert_button "Activate", disabled: false # Bob is pending

    @bob.update!(name: "Bobby", status: "active")
    Infotable.broadcast_row_update(DetailedUsersTable, @bob)

    assert_selector "tr#user_#{@bob.id} td[data-column-name=name]", text: "Bobby"
    assert find(checkbox).checked?
    assert_selector "[data-infotable--table-target=batchCount]", text: "1 selected"
    assert_button "Activate", disabled: true # its `if:` no longer applies to the re-rendered row
  end

  test "a broadcast removal takes the row away, and a refresh reloads the rows" do
    open_page

    Infotable.broadcast_row_remove(DetailedUsersTable, @bob)
    assert_no_selector "tr#user_#{@bob.id}"

    carl = User.create!(name: "Carl", email: "carl@example.com", status: "active", age: 50)
    Infotable.broadcast_refresh(:detailed_users_table)
    assert_selector "tr#user_#{carl.id}", text: "Carl"
    assert_selector "tr#user_#{@bob.id}" # still in the query: the reload brings it back
  end
end
