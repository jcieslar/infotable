require "test_helper"

# POST tables/:table_name/batch_actions/:name: a `handler:` action run by the engine on the rows of the
# table's query that the JSON body selects, under the scope, filters and search of the query string
class BatchActionEndpointTest < ActionDispatch::IntegrationTest
  setup do
    author = Author.create!(name: "A")
    @draft = Post.create!(author: author, title: "Draft one", status: "draft", views_count: 0)
    @published = Post.create!(author: author, title: "Published one", status: "published", views_count: 0)
    @hidden = Post.create!(author: author, title: "Hidden one", status: "hidden", views_count: 0)
  end

  def run_action(name, body, query = {}, table: "batch_posts_table")
    post "/infotable/tables/#{table}/batch_actions/#{name}?#{query.to_query}", params: body.to_json,
         headers: { "Content-Type" => "application/json", "Accept" => "text/vnd.turbo-stream.html, text/html" }
  end

  def stream(target)
    Nokogiri::HTML(response.body).css("turbo-stream").find { _1["target"] == target }
  end

  def flash_message
    stream("batch_posts_table_batch_flash").at_css("template [role]")
  end

  def views
    [ @draft, @published, @hidden ].map { _1.reload.views_count }
  end

  test "runs the handler on the selected rows and answers with a message and the table reloaded" do
    run_action :touch, { ids: [ @draft.id, @published.id ] }, { scope: "all", page: "2", sort: "title:asc" }

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_equal [ 1, 1, 0 ], views
    assert_equal [ "status", "Touch: 2 rows" ], [ flash_message["role"], flash_message.at_css("p").text ]

    frame = stream("batch_posts_table_content")
    assert_equal "replace", frame["action"]
    assert_equal "/infotable/tables/batch_posts_table?page=2&scope=all&sort=title%3Aasc", frame.at_css("template turbo-frame")["src"]
  end

  test "ids outside the table's query are not touched" do
    run_action :touch, { ids: [ @hidden.id ] }

    assert_equal [ 0, 0, 0 ], views
    assert_equal "alert", flash_message["role"]
    assert_match(/applies to none/, flash_message.text)
  end

  test "every row matching the scope, filters and search of the query string, without ids" do
    run_action :touch, { all: true }, { filters: { status: { value: "published" } } }
    assert_equal [ 0, 1, 0 ], views

    run_action :touch, { all: true }, { scope: "drafts" }
    assert_equal [ 1, 1, 0 ], views
  end

  test "every matching row except the ones unticked" do
    run_action :touch, { all: true, except: [ @draft.id.to_s ] }, { search: "one" }

    assert_equal [ 0, 1, 0 ], views
  end

  test "if: is checked again: the handler gets the rows it accepts, the others are counted as skipped" do
    run_action :publish, { ids: [ @draft.id, @published.id ] }

    assert_equal "published", @draft.reload.status
    assert_equal "Publish: 1 row 1 selected row was skipped: the action does not apply to it.", flash_message.at_css("p").text
  end

  test "an action that applies to none of the rows does not run" do
    run_action :publish, { ids: [ @published.id ] }

    assert_equal "alert", flash_message["role"]
    assert_equal "Publish: the action applies to none of the selected rows.", flash_message.at_css("p").text
  end

  test "the handler gets the fields' values and the controller; its String is the message" do
    run_action :retitle, { ids: [ @draft.id ], fields: { title: "New", kind: "blog", notify: "1", status: "hidden" } }, { who: "Ann" }

    @draft.reload
    assert_equal [ "New", "blog", true, "draft" ], [ @draft.title, @draft.category, @draft.featured, @draft.status ]
    assert_equal "Retitled by Ann", flash_message.at_css("p").text
  end

  test "fields are checked again: a missing required value or a choice the select does not offer is a 422 in the dialog" do
    run_action :retitle, { ids: [ @draft.id ], fields: { title: "", kind: "vlog" } }

    assert_response :unprocessable_entity
    error = stream("batch_posts_table_batch_retitle_error")
    assert_equal "update", error["action"]
    assert_equal "Title is required and Kind: choose one of the options", error.at_css("template").text
    assert_equal "Draft one", @draft.reload.title
  end

  test "a handler's { alert: } is an alert" do
    run_action :refuse, { ids: [ @draft.id ] }

    assert_equal [ "alert", "Not today" ], [ flash_message["role"], flash_message.at_css("p").text ]
  end

  test "unknown actions and url: actions have no endpoint" do
    run_action :nope, { ids: [ @draft.id ] }
    assert_response :not_found

    run_action :export, { ids: [ @draft.id ] }
    assert_response :not_found
  end

  test "respects authorize" do
    run_action :touch, { ids: [ @draft.id ] }, {}, table: "guarded_batch_table"
    assert_response :forbidden
    assert_equal 0, @draft.reload.views_count

    run_action :touch, { ids: [ @draft.id ] }, { let_me_in: "1" }, table: "guarded_batch_table"
    assert_response :success
    assert_equal 1, @draft.reload.views_count
  end

  test "an id out of range is a bad request" do
    run_action :touch, { ids: [ (10**40).to_s ] }

    assert_includes [ 200, 400 ], response.status # SQLite compares it, PostgreSQL refuses it
    assert_equal [ 0, 0, 0 ], views
  end

  test "more ids than Rack takes as form fields (4096) go in the JSON body" do
    author = @draft.author
    now = Time.current
    Post.insert_all(Array.new(5200) { |i| { author_id: author.id, title: "Bulk #{i}", status: "draft", views_count: 0, created_at: now, updated_at: now } })
    ids = Post.where("title LIKE 'Bulk %'").pluck(:id).map(&:to_s)

    run_action :touch, { ids: ids }

    assert_response :success
    assert_equal "Touch: 5200 rows", flash_message.at_css("p").text
    assert_equal 5200, Post.where("title LIKE 'Bulk %'").where(views_count: 1).count

    # the same list as ids[] form fields is past Rack's limit
    post "/infotable/tables/batch_posts_table/batch_actions/touch", params: { ids: ids }
    assert_response :bad_request
  end
end
