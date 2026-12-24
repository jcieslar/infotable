require "application_system_test_case"

class EditingTest < ApplicationSystemTestCase
  USERS = "editable_users_table".freeze
  POSTS = "editable_posts_table".freeze

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", company: "Acme", status: "active", age: 30)
    @bob = User.create!(name: "Bob", email: "bob@example.com", company: "Globex", status: "inactive", age: 40)
    author = Author.create!(name: "Ann")
    @post = Post.create!(author: author, title: "First post", category: "Design", status: "draft", featured: false, reading_time: 3)
  end

  def open_page
    visit "/editing"
    wait_for_table(USERS)
    wait_for_table(POSTS)
  end

  def cell(record, column, table: USERS)
    find("turbo-frame##{table}_content tr##{ActionView::RecordIdentifier.dom_id(record)} td[data-column-name=#{column}]")
  end

  def focused_cell
    page.evaluate_script("(() => { const el = document.activeElement; return el.tagName === 'TD' ? [el.closest('tr').id, el.dataset.columnName] : el.tagName })()")
  end

  test "double-click edits a cell in place and Enter saves it, keeping focus on the cell" do
    open_page
    page.execute_script(%(window.updated = []; document.addEventListener("infotable:row-updated", e => window.updated.push(e.detail))))

    cell(@alice, :name).double_click
    input = find("##{USERS}_inline_editor input[name='row[name]']")
    assert_equal "Alice", input.value
    input.send_keys([ :command, "a" ], "Alicia", :enter)

    assert_selector "tr#user_#{@alice.id} td[data-column-name=name]", text: "Alicia"
    assert_no_selector "##{USERS}_inline_editor"
    assert_equal "Alicia", @alice.reload.name
    assert_equal [ "user_#{@alice.id}", "name" ], focused_cell
    assert_equal [ { "id" => "user_#{@alice.id}", "recordId" => @alice.id.to_s, "table" => USERS } ], page.evaluate_script("window.updated")
  end

  test "Enter on a focused cell opens a select that saves when an option is picked" do
    open_page
    cell(@alice, :status).send_keys(:enter)

    find("##{USERS}_inline_editor select[name='row[status]']").select("pending")

    # the open select lists "pending" too: wait for the re-rendered row
    assert_no_selector "##{USERS}_inline_editor"
    assert_equal "Pending", cell(@alice, :status).text.strip
    assert_equal "pending", @alice.reload.status
  end

  test "Escape puts the cell back without saving" do
    open_page
    cell(@alice, :email).send_keys(:f2)

    find("##{USERS}_inline_editor input[name='row[email]']").send_keys("x", :escape)

    assert_no_selector "##{USERS}_inline_editor"
    assert_equal "alice@example.com", cell(@alice, :email).text.strip
    assert_equal "alice@example.com", @alice.reload.email
    assert_equal [ "user_#{@alice.id}", "email" ], focused_cell
  end

  test "a failed validation shows the error under the field and keeps the editor open" do
    open_page
    cell(@alice, :email).double_click

    input = find("##{USERS}_inline_editor input[name='row[email]']")
    input.send_keys([ :command, "a" ], "bob@example.com", :enter)

    assert_selector "##{USERS}_inline_editor [role=alert]", text: "Email has already been taken"
    assert_equal "true", find("##{USERS}_inline_editor input[name='row[email]']")["aria-invalid"]
    assert_equal "alice@example.com", @alice.reload.email

    find("##{USERS}_inline_editor input[name='row[email]']").send_keys(:escape)
    assert_equal "alice@example.com", cell(@alice, :email).text.strip
  end

  test "clicking an editable cell does not follow the row link, other cells still do" do
    open_page

    cell(@alice, :name).click
    assert_equal "", page.evaluate_script("location.hash")

    cell(@alice, :created_at).click
    assert_equal "#user-#{@alice.id}", page.evaluate_script("location.hash")
  end

  test "the modal form edits every editable column of a row" do
    open_page
    find("tr#post_#{@post.id} button[data-infotable-edit-row]").click

    within "dialog[open]" do
      assert_selector "h2", text: "Edit row"
      fill_in "Title", with: "Edited post"
      select "published", from: "Status"
      check "Featured"
      fill_in "Read time", with: "7"
      click_button "Save"
    end

    assert_no_selector "dialog[open]"
    assert_selector "tr#post_#{@post.id} td[data-column-name=title]", text: "Edited post"
    @post.reload
    assert_equal [ "Edited post", "published", true, 7 ], [ @post.title, @post.status, @post.featured, @post.reading_time ]
  end

  test "Escape closes the modal without saving" do
    open_page
    find("tr#post_#{@post.id} button[data-infotable-edit-row]").click
    within("dialog[open]") { fill_in "Title", with: "Not saved" }

    find("dialog[open] input[name='row[title]']").send_keys(:escape)

    assert_no_selector "dialog[open]"
    assert_equal "First post", @post.reload.title
    assert_equal "First post", cell(@post, :title, table: POSTS).text.strip
  end

  test "a saved row keeps the user's hidden columns, column order, pins and its checkbox" do
    visit "/editing"
    wait_for_table(USERS)
    headers = page.evaluate_script("Array.from(document.querySelectorAll('##{USERS}_content thead th[data-column-name]')).map(th => th.dataset.columnName)")
    order = [ "age" ] + (headers - [ "age" ])
    page.execute_script(<<~JS)
      localStorage.setItem("infotable_columns_#{USERS}", JSON.stringify({ email: false }))
      localStorage.setItem("infotable_column_order_#{USERS}", JSON.stringify(#{order.to_json}))
      localStorage.setItem("infotable_column_pinned_#{USERS}", JSON.stringify({ name: "left" }))
    JS
    open_page
    find("tr#user_#{@alice.id} input[type=checkbox]").check

    cell(@alice, :age).double_click
    find("##{USERS}_inline_editor input[name='row[age]']").send_keys([ :command, "a" ], "31", :enter)
    assert_selector "tr#user_#{@alice.id} td[data-column-name=age]", text: "31"

    row = "##{USERS}_content tr#user_#{@alice.id}"
    names = ->(selector) { page.evaluate_script("Array.from(document.querySelectorAll(#{selector.to_json})).map(el => el.dataset.columnName)") }
    assert_equal names.call("##{USERS}_content thead th[data-column-name]"), names.call("#{row} td[data-column-name]")
    assert_equal %w[name age], names.call("#{row} td[data-column-name]").first(2)
    assert_equal "none", page.evaluate_script("document.querySelector('#{row} td[data-column-name=email]').style.display")
    assert page.evaluate_script("document.querySelector('#{row} td[data-column-name=name]').classList.contains('infotable-pinned-left')")
    assert find("#{row} input[type=checkbox]").checked?
  ensure
    page.execute_script("localStorage.clear()")
  end
end
