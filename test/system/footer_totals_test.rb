require "application_system_test_case"

# The /editing page's users table totals salary (sum) and age (average) in a sticky footer
class FooterTotalsTest < ApplicationSystemTestCase
  USERS = "editable_users_table".freeze

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", company: "Acme", age: 30, salary: 1000)
    @bob = User.create!(name: "Bob", email: "bob@example.com", company: "Globex", age: 40, salary: 2500)
    @carol = User.create!(name: "Carol", email: "carol@example.com", company: "Acme", age: 50, salary: 500)
  end

  def open_page
    visit "/editing"
    wait_for_table(USERS)
  end

  def total(column)
    find("##{USERS}_tfoot td[data-column-name=#{column}] [data-aggregate]").text
  end

  test "the totals follow the filters" do
    open_page
    assert_equal "$4,000.00", total(:salary)
    assert_equal "40.0", total(:age)

    within("[data-editing-demo=inline]") { find("button[data-action*='infotable--drawer#open']").click }
    find("select[name='filters[company][value]']").select "Acme"

    assert_selector "##{USERS}_tfoot [data-aggregate]", text: "$1,500.00"
    assert_equal "40.0", total(:age)
  end

  test "the totals follow an inline edit" do
    open_page
    find("tr#user_#{@bob.id} td[data-column-name=salary]").double_click
    find("##{USERS}_inline_editor input[name='row[salary]']").send_keys([ :command, "a" ], "3500", :enter)

    assert_selector "##{USERS}_tfoot td[data-column-name=salary] [data-aggregate]", text: "$5,000.00"
    assert_equal BigDecimal("3500"), @bob.reload.salary
  end

  test "footer cells follow the column order, visibility and pins" do
    visit "/editing"
    page.execute_script(<<~JS)
      localStorage.setItem("infotable_columns_#{USERS}", JSON.stringify({ email: false }))
      localStorage.setItem("infotable_column_order_#{USERS}", JSON.stringify(["salary", "id", "name", "email", "company", "status", "age", "created_at"]))
      localStorage.setItem("infotable_column_pinned_#{USERS}", JSON.stringify({ age: "left" }))
    JS
    open_page
    assert_selector "##{USERS}_content thead th.infotable-pinned-left[data-column-name=age]"

    headers = all("##{USERS}_content thead th[data-column-name]", visible: :all).map { [ _1["data-column-name"], _1.visible? ] }
    footer = all("##{USERS}_tfoot td[data-column-name]", visible: :all).map { [ _1["data-column-name"], _1.visible? ] }
    assert_equal headers, footer
    assert_equal %w[age salary], footer.first(2).map(&:first)
    assert_equal [ "email", false ], footer.find { _1.first == "email" }
    assert_equal "sticky", find("##{USERS}_tfoot td[data-column-name=age]").evaluate_script("getComputedStyle(this).position")

    # The footer a save reloads is laid out the same way
    find("tr#user_#{@bob.id} td[data-column-name=salary]").double_click
    find("##{USERS}_inline_editor input[name='row[salary]']").send_keys([ :command, "a" ], "3500", :enter)
    assert_selector "##{USERS}_tfoot td[data-column-name=salary] [data-aggregate]", text: "$5,000.00"
    reloaded = all("##{USERS}_tfoot td[data-column-name]", visible: :all).map { [ _1["data-column-name"], _1.visible? ] }
    assert_equal footer, reloaded
    assert_equal "sticky", find("##{USERS}_tfoot td[data-column-name=age]").evaluate_script("getComputedStyle(this).position")
  ensure
    page.execute_script("localStorage.clear()")
  end
end
