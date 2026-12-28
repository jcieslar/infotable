require "test_helper"

class InstrumentationTest < ActionDispatch::IntegrationTest
  setup { create_users }

  # The events `name` published while the block runs
  def events(name)
    events = []
    ActiveSupport::Notifications.subscribed(->(event) { events << event }, name) { yield }
    events
  end

  test "query.infotable: a page load, with its rows, total and page" do
    loaded = events("query.infotable") { get "/infotable/tables/users_table", params: { per_page: 2, page: 2 } }

    assert_equal 1, loaded.size
    assert_equal({ table: "UsersTable", rows: 1, total: 3, page: 2, per_page: 2 }, loaded.first.payload)
    assert_operator loaded.first.duration, :>=, 0
  end

  test "query.infotable: infinite scroll pages and countless tables (no total)" do
    loaded = events("query.infotable") do
      get "/infotable/tables/users_table/data", params: { page: 1 }, headers: { "Accept" => "text/vnd.turbo-stream.html" }
      get "/infotable/tables/countless_table"
    end

    assert_equal [ [ "UsersTable", 3 ], [ "CountlessTable", nil ] ], loaded.map { _1.payload.values_at(:table, :total) }
  end

  test "export.infotable: published once the file is written, with its row count" do
    exported = events("export.infotable") { get "/infotable/tables/export_formats_table/export.xlsx", params: { search: "o" } }

    assert_response :success
    assert_equal [ { table: "ExportFormatsTable", format: :xlsx, rows: 2 } ], exported.map(&:payload)
  end

  test "export.infotable is not published for a refused export" do
    assert_empty events("export.infotable") { get "/infotable/tables/limited_export_table/export.csv" }
  end

  test "batch.infotable: a handler batch action, with the rows it ran on and the rows selected" do
    author = Author.create!(name: "A")
    draft = Post.create!(author: author, title: "Draft", status: "draft", views_count: 0)
    published = Post.create!(author: author, title: "Published", status: "published", views_count: 0)

    ran = events("batch.infotable") do
      post "/infotable/tables/batch_posts_table/batch_actions/publish", params: { ids: [ draft.id, published.id ] }.to_json,
           headers: { "Content-Type" => "application/json", "Accept" => "text/vnd.turbo-stream.html, text/html" }
    end

    assert_response :success
    assert_equal [ { table: "BatchPostsTable", action: :publish, rows: 1, selected: 2 } ], ran.map(&:payload)
  end

  test "update.infotable: a row edit, saved or not" do
    alice = User.find_by!(name: "Alice Smith")
    stream = { "Accept" => "text/vnd.turbo-stream.html, text/html" }

    updated = events("update.infotable") do
      patch "/infotable/tables/edit_users_table/rows/#{alice.id}", params: { column: "name", row: { name: "Alicia" } }, headers: stream
      patch "/infotable/tables/edit_users_table/rows/#{alice.id}", params: { column: "status", row: { status: "nope" } }, headers: stream
    end

    assert_equal [
      { table: "EditUsersTable", id: alice.id, attributes: [ "name" ], saved: true },
      { table: "EditUsersTable", id: alice.id, attributes: [ "status" ], saved: false }
    ], updated.map(&:payload)
  end
end
