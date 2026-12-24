require "test_helper"

class EditingEndpointTest < ActionDispatch::IntegrationTest
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", status: "active", age: 30, company: "Acme")
    @archived = User.create!(name: "Old", email: "old@example.com", status: "archived", company: "Acme")
    @locked = User.create!(name: "Lou", email: "lou@example.com", status: "active", company: "Locked Inc")
  end

  def edit_path(user, table: "edit_users_table", **params)
    "/infotable/tables/#{table}/rows/#{user.id}/edit#{"?#{params.to_query}" if params.any?}"
  end

  def row_path(user, table: "edit_users_table")
    "/infotable/tables/#{table}/rows/#{user.id}"
  end

  def doc
    Nokogiri::HTML5(response.body)
  end

  test "the inline editor of one cell is a PATCH form for that attribute, in the table's inline frame" do
    get edit_path(@alice, column: "name")

    assert_response :success
    frame = doc.at_css("turbo-frame#edit_users_table_inline_editor")
    form = frame.at_css("form")
    assert_equal row_path(@alice), form["action"]
    assert_equal "patch", form.at_css("input[name=_method]")["value"]
    assert_equal "name", form.at_css("input[type=hidden][name=column]")["value"]

    input = form.at_css("input[name='row[name]']")
    assert_equal "Alice", input["value"]
    assert_equal "name", input["aria-label"], "the column label"
    assert input.key?("required")
    assert_equal [ "row[name]" ], form.css("[name^='row[']").map { _1["name"] }
  end

  test "the modal form has every editable column, labelled, and nothing else" do
    get edit_path(@alice)

    assert_response :success
    form = doc.at_css("turbo-frame#edit_users_table_row_editor form")
    assert_equal %w[row[name] row[email] row[status] row[age]], form.css("[name^='row[']").map { _1["name"] }
    form.css("[name^='row[']").each { |field| assert form.at_css("label[for='#{field['id']}']"), "#{field['name']} has no label" }
    assert_equal "active", form.at_css("select[name='row[status]'] option[selected]")["value"]
    assert_equal "number", form.at_css("input[name='row[age]']")["type"]
    assert form.at_css("button[type=submit]")
  end

  test "a save updates the record and replaces the row of this table with the re-rendered row" do
    patch row_path(@alice), params: { column: "name", row: { name: "Alicia" } }, headers: STREAM

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_equal "Alicia", @alice.reload.name

    stream = doc.at_css("turbo-stream")
    assert_equal "replace", stream["action"]
    assert_equal %([id="edit_users_table_tbody"] > [id="user_#{@alice.id}"]), stream["targets"]
    row = stream.at_css("template tr#user_#{@alice.id}")
    assert_equal "updatedRow", row["data-infotable--editor-target"]
    assert_equal @alice.id.to_s, row["data-record-id"]
    assert_equal "Alicia", row.at_css("td[data-column-name=name]").text.strip
    assert row.at_css("td[data-column-name=name][data-editable]")
  end

  test "the modal form saves every editable attribute at once" do
    patch row_path(@alice), params: { row: { name: "Al", email: "al@example.com", status: "pending", age: "31" } }, headers: STREAM

    assert_response :success
    @alice.reload
    assert_equal [ "Al", "al@example.com", "pending", 31 ], [ @alice.name, @alice.email, @alice.status, @alice.age ]
  end

  test "attributes that are not editable are dropped, and an inline save writes only its own column" do
    patch row_path(@alice), params: { row: { name: "Alicia", company: "Evil Corp", salary: "1" } }, headers: STREAM
    assert_response :success
    @alice.reload
    assert_equal [ "Alicia", "Acme", nil ], [ @alice.name, @alice.company, @alice.salary ]

    patch row_path(@alice), params: { column: "name", row: { name: "Ali", email: "evil@example.com" } }, headers: STREAM
    assert_response :success
    assert_equal [ "Ali", "alice@example.com" ], [ @alice.reload.name, @alice.email ]
  end

  test "a row outside the table's query is not found, for the editor and for a save" do
    get edit_path(@archived, column: "name")
    assert_response :not_found

    patch row_path(@archived), params: { row: { name: "Hacked" } }, headers: STREAM
    assert_response :not_found
    assert_equal "Old", @archived.reload.name

    get "/infotable/tables/edit_users_table/rows/0/edit?column=name"
    assert_response :not_found
  end

  test "the query's LIMIT and OFFSET bound the rows that can be edited" do
    bob = User.create!(name: "Bob", email: "bob@example.com", age: 50)

    get edit_path(@alice, table: "oldest_edit_table", column: "age")
    assert_response :not_found
    patch row_path(@alice, table: "oldest_edit_table"), params: { column: "age", row: { age: "99" } }, headers: STREAM
    assert_response :not_found
    assert_equal 30, @alice.reload.age

    patch row_path(bob, table: "oldest_edit_table"), params: { column: "age", row: { age: "60" } }, headers: STREAM
    assert_response :success
    assert_equal "replace", doc.at_css("turbo-stream")["action"]
    patch row_path(bob, table: "oldest_edit_table"), params: { column: "age", row: { age: "10" } }, headers: STREAM
    assert_response :success
    assert_equal "remove", doc.at_css("turbo-stream")["action"], "no longer the oldest: out of the query"

    get edit_path(@alice, table: "all_but_first_edit_table", column: "name")
    assert_response :not_found
    get edit_path(@archived, table: "all_but_first_edit_table", column: "name")
    assert_response :success, "an OFFSET row is found"

    get edit_path(bob, table: "oldest_sql_edit_table", column: "age")
    assert_response :not_found
    get edit_path(@alice, table: "oldest_sql_edit_table", column: "age")
    assert_response :success
  end

  test "a grouped query with a LIMIT edits only its rows and re-renders their computed columns" do
    busy = Author.create!(name: "Busy")
    2.times { |i| Post.create!(author: busy, title: "Post #{i}") }
    idle = Author.create!(name: "Idle")
    path = ->(author) { "/infotable/tables/top_author_edit_table/rows/#{author.id}" }

    get "#{path.(idle)}/edit?column=name"
    assert_response :not_found

    patch path.(busy), params: { column: "name", row: { name: "Busier" } }, headers: STREAM
    assert_response :success
    assert_equal "Busier", busy.reload.name
    assert_equal "2", doc.at_css("turbo-stream template td[data-column-name=posts_n]").text.strip
  end

  test "authorize_edit refusing a row is a 403 and changes nothing" do
    get edit_path(@locked)
    assert_response :forbidden

    patch row_path(@locked), params: { row: { name: "Hacked" } }, headers: STREAM
    assert_response :forbidden
    assert_equal "Lou", @locked.reload.name
  end

  test "the table's authorize runs first" do
    get edit_path(@alice, table: "guarded_edit_table", column: "name")
    assert_response :forbidden

    patch row_path(@alice, table: "guarded_edit_table"), params: { column: "name", row: { name: "Hacked" } }, headers: STREAM
    assert_response :forbidden
    assert_equal "Alice", @alice.reload.name

    get edit_path(@alice, table: "guarded_edit_table", column: "name", let_me_in: "1")
    assert_response :success
  end

  test "columns that are not editable, and modes the table does not use, have no editor" do
    get edit_path(@alice, column: "company")
    assert_response :not_found

    get edit_path(@alice, table: "modal_only_edit_table", column: "name")
    assert_response :not_found

    get edit_path(@alice, table: "guarded_edit_table", let_me_in: "1")
    assert_response :not_found, "an inline-only table has no modal form"

    get edit_path(@alice, table: "users_table")
    assert_response :not_found, "a table without editable columns"
  end

  test "a failed validation answers 422 with the editor and the errors, and saves nothing" do
    patch row_path(@alice), params: { column: "name", row: { name: "" } }, headers: STREAM

    assert_response :unprocessable_entity
    assert_equal "Alice", @alice.reload.name
    frame = doc.at_css("turbo-frame#edit_users_table_inline_editor")
    input = frame.at_css("input[name='row[name]']")
    assert_equal "true", input["aria-invalid"]
    assert_equal "Name can't be blank", frame.at_css("##{input['aria-describedby']}[role=alert]").text.strip

    patch row_path(@alice), params: { row: { name: "", email: "" } }, headers: STREAM
    assert_response :unprocessable_entity
    frame = doc.at_css("turbo-frame#edit_users_table_row_editor")
    assert_equal [ "Name can't be blank", "Email can't be blank" ], frame.css("p[role=alert]").map { _1.text.strip }
  end

  test "a select takes only one of its options, inline and in the modal form" do
    patch row_path(@alice), params: { column: "status", row: { status: "superadmin" } }, headers: STREAM

    assert_response :unprocessable_entity
    assert_equal "active", @alice.reload.status
    frame = doc.at_css("turbo-frame#edit_users_table_inline_editor")
    assert_equal "Status is not included in the list", frame.at_css("[role=alert]").text.strip

    patch row_path(@alice), params: { row: { name: "Al", status: "superadmin", age: "31" } }, headers: STREAM

    assert_response :unprocessable_entity
    @alice.reload
    assert_equal [ "Alice", "active", 30 ], [ @alice.name, @alice.status, @alice.age ], "nothing is saved"
    form = doc.at_css("turbo-frame#edit_users_table_row_editor form")
    assert_equal [ "Status is not included in the list" ], form.css("p[role=alert]").map { _1.text.strip }
    assert_equal "Al", form.at_css("input[name='row[name]']")["value"], "the other fields keep what was typed"
    assert_equal "active", form.at_css("select[name='row[status]'] option[selected]")["value"]
  end

  test "Proc options are the ones the form shows, and blank is taken only where the select offers it" do
    path = ->(user) { row_path(user, table: "proc_select_edit_table") }

    patch path.(@alice), params: { column: "company", row: { company: "Globex" } }, headers: STREAM
    assert_response :unprocessable_entity

    patch path.(@alice), params: { column: "company", extra_company: "Globex", row: { company: "Globex" } }, headers: STREAM
    assert_response :success
    assert_equal "Globex", @alice.reload.company

    patch path.(@alice), params: { column: "company", row: { company: "Acme" } }, headers: STREAM
    assert_response :success, "the value of a [label, value] pair"
    assert_equal "Acme", @alice.reload.company

    patch path.(@alice), params: { column: "company", row: { company: "" } }, headers: STREAM
    assert_response :unprocessable_entity, "a select with a value offers no blank"

    nobody = User.create!(name: "Nobody", email: "nobody@example.com")
    get edit_path(nobody, table: "proc_select_edit_table", column: "company")
    assert doc.at_css("select[name='row[company]'] option[value='']"), "an empty attribute offers a blank"
    patch path.(nobody), params: { column: "company", row: { company: "" } }, headers: STREAM
    assert_response :success

    patch path.(nobody), params: { column: "status", row: { status: "" } }, headers: STREAM
    assert_response :unprocessable_entity, "a required select takes no blank"

    get edit_path(@alice, table: "proc_select_edit_table", column: "status")
    assert_response :success
    select = doc.at_css("select[name='row[status]'][required]")
    assert_equal [ "", "active", "inactive" ], select.css("option").map { _1["value"] }, "a required select keeps its blank placeholder"
  end

  test "a number too large for its column is an error on the attribute, inline and in the modal form" do
    json = STREAM.merge("Content-Type" => "application/json")

    patch row_path(@alice), params: { column: "age", row: { age: 1e30 } }.to_json, headers: json

    assert_response :unprocessable_entity
    assert_equal 30, @alice.reload.age
    assert_equal "Age is invalid", doc.at_css("turbo-frame#edit_users_table_inline_editor [role=alert]").text.strip

    patch row_path(@alice), params: { row: { name: "Al", age: 1e30 } }.to_json, headers: json

    assert_response :unprocessable_entity
    assert_equal [ "Alice", 30 ], [ @alice.reload.name, @alice.age ], "nothing is saved"
    form = doc.at_css("turbo-frame#edit_users_table_row_editor form")
    assert_equal [ "Age is invalid" ], form.css("p[role=alert]").map { _1.text.strip }
    assert_equal "Al", form.at_css("input[name='row[name]']")["value"]
  end

  test "a decimal past its column's precision is an error on the attribute, inline and in the modal form" do
    skip "SQLite does not check a decimal's precision" unless Infotable::Sql.postgresql?(User.connection)
    @alice.update!(balance: 10)
    path = row_path(@alice, table: "balance_edit_table")

    patch path, params: { column: "balance", row: { balance: "1000000" } }, headers: STREAM

    assert_response :unprocessable_entity
    assert_equal BigDecimal("10"), @alice.reload.balance
    assert_equal "Balance is invalid", doc.at_css("turbo-frame#balance_edit_table_inline_editor [role=alert]").text.strip

    patch path, params: { row: { name: "Al", balance: "-1000000" } }, headers: STREAM

    assert_response :unprocessable_entity
    assert_equal [ "Alice", BigDecimal("10") ], [ @alice.reload.name, @alice.balance ], "nothing is saved"
    form = doc.at_css("turbo-frame#balance_edit_table_row_editor form")
    assert_equal [ "Balance is invalid" ], form.css("p[role=alert]").map { _1.text.strip }
    assert_equal "Al", form.at_css("input[name='row[name]']")["value"]

    patch path, params: { column: "balance", row: { balance: "999999.99" } }, headers: STREAM

    assert_response :success
    assert_equal BigDecimal("999999.99"), @alice.reload.balance
  end

  test "on_update decides how the row is saved" do
    patch row_path(@alice, table: "custom_save_table"),
          params: { column: "name", company_from_request: "From request", row: { name: "shout", company: "Evil Corp" } }, headers: STREAM

    assert_response :success
    assert_equal [ "SHOUT", "From request" ], [ @alice.reload.name, @alice.company ]
    assert_equal "SHOUT", doc.at_css("turbo-stream template td[data-column-name=name]").text.strip
  end

  test "on_update returning false without errors is a failed save with a message" do
    patch row_path(@alice, table: "custom_save_table"), params: { column: "name", row: { name: "nope" } }, headers: STREAM

    assert_response :unprocessable_entity
    assert_equal "Alice", @alice.reload.name
    assert_equal I18n.t("infotable.editing.not_saved"), doc.at_css("[role=alert]").text.strip
  end

  test "a save that takes the row out of the table's query removes the row" do
    patch row_path(@alice), params: { column: "status", row: { status: "archived" } }, headers: STREAM

    assert_response :success
    stream = doc.at_css("turbo-stream")
    assert_equal "remove", stream["action"]
    assert_equal %([id="edit_users_table_tbody"] > [id="user_#{@alice.id}"]), stream["targets"]
  end

  test "a save without row params is a bad request" do
    patch row_path(@alice), params: { column: "name" }, headers: STREAM
    assert_response :bad_request

    patch row_path(@alice), params: { column: "name", row: "Alicia" }, headers: STREAM
    assert_response :bad_request
    assert_equal "Alice", @alice.reload.name
  end

  test "a query_sql table saves through its model and re-renders the row from the SQL" do
    patch row_path(@alice, table: "sql_edit_table"), params: { column: "age", row: { age: "40" } }, headers: STREAM

    assert_response :success
    assert_equal 40, @alice.reload.age
    assert_equal "80", doc.at_css("turbo-stream template td[data-column-name=double_age]").text.strip
  end

  test "the forms carry the CSRF token and a save without it is rejected" do
    ActionController::Base.allow_forgery_protection = true

    get edit_path(@alice, column: "name")
    assert doc.at_css("form input[name=authenticity_token]")["value"].present?

    patch row_path(@alice), params: { column: "name", row: { name: "Forged" } }, headers: STREAM
    assert_response :unprocessable_entity
    assert_equal "Alice", @alice.reload.name
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "editable cells and the edit button render on the rows authorize_edit allows" do
    get "/infotable/tables/edit_users_table"
    assert_response :success

    alice = doc.at_css("tr#user_#{@alice.id}")
    assert_equal @alice.id.to_s, alice["data-record-id"]
    editable = alice.css("td[data-editable]")
    assert_equal %w[name email status age], editable.map { _1["data-column-name"] }
    editable.each do |cell|
      assert_equal "0", cell["tabindex"]
      assert_equal "edit_users_table_edit_hint", cell["aria-describedby"]
    end
    assert alice.at_css("button[data-infotable-edit-row][aria-label]")
    assert doc.at_css("thead th:not([data-column-name]) .sr-only"), "the edit column has a header"

    locked = doc.at_css("tr#user_#{@locked.id}")
    assert_empty locked.css("td[data-editable]")
    assert_nil locked.at_css("button[data-infotable-edit-row]")
    assert_equal alice.css("td").size, locked.css("td").size, "rows keep the same cells"
    assert_nil doc.at_css("tr#user_#{@archived.id}")
  end

  test "tables without editable columns render no editing markup" do
    get "/infotable/tables/users_table"

    assert_select "td[data-editable]", 0
    assert_select "tr[data-record-id]", 0
    assert_select "button[data-infotable-edit-row]", 0
  end

  test "the host page wires the editor controller, the keyboard hint and the dialog for the modes in use" do
    get "/editing"
    wrappers = doc.css("[data-controller~='infotable--editor']").index_by { _1["data-infotable--table-name-value"] }

    users = wrappers.fetch("editable_users_table")
    assert_equal "/infotable/tables/editable_users_table/rows/__ID__/edit", users["data-infotable--editor-edit-url-value"]
    assert_equal "editable_users_table_inline_editor", users["data-infotable--editor-inline-frame-value"]
    assert_match "keydown->infotable--editor#keydown", users["data-action"]
    assert users.at_css("#editable_users_table_edit_hint[hidden]")
    assert_nil users.at_css("dialog"), "inline-only: no dialog"

    posts = wrappers.fetch("editable_posts_table")
    dialog = posts.at_css("dialog[data-infotable--editor-target=dialog]")
    assert_equal "editable_posts_table_row_editor_title", dialog["aria-labelledby"]
    assert dialog.at_css("turbo-frame#editable_posts_table_row_editor[data-infotable--editor-target=modalFrame]")
    assert_nil posts.at_css("#editable_posts_table_edit_hint"), "modal-only: no inline hint"

    get "/users"
    assert_empty doc.css("[data-controller~='infotable--editor'], dialog")
  end
end
