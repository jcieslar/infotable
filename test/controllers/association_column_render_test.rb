require "test_helper"

# PostsTable's author and CommentsTable's post and author are `association: true` columns
class AssociationColumnRenderTest < ActionDispatch::IntegrationTest
  setup do
    @zed = Author.create!(name: "Zed", verified: true)
    @amy = Author.create!(name: "Amy")
    Author.create!(name: "Nobody")
    @one = Post.create!(author: @zed, title: "one", status: "draft", published_at: 2.days.ago)
    Post.create!(author: @amy, title: "two", status: "draft", published_at: 1.day.ago)
    Comment.create!(post: @one, author: @amy, body: "nice", status: "approved")
  end

  def queries_during
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      sqls << payload[:sql] unless payload[:name] == "SCHEMA" || payload[:cached] || payload[:sql].match?(/\A\s*(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/i)
    end
    yield
    sqls
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  def titles = css_select("tbody tr").map { _1.text[/\b(one|two)\b/] }

  test "the drawer lists the authors of the posts" do
    get "/posts"
    options = css_select("select[name='filters[author][value]'] option").map { [ _1.text, _1["value"] ] }

    assert_equal [ [ "All", "" ], [ "Amy", @amy.id.to_s ], [ "Zed", @zed.id.to_s ] ], options
  end

  test "filter, sort and search by the author on the posts table" do
    get "/infotable/tables/posts_table/data", params: { filters: { author: { value: @amy.id.to_s } } }
    assert_equal %w[two], titles
    assert_select "[data-active-filter='author']", text: /Amy/

    get "/infotable/tables/posts_table/data", params: { sort: "author:desc" }
    assert_equal %w[one two], titles

    get "/infotable/tables/posts_table/data", params: { search: "zed" }
    assert_equal %w[one], titles
  end

  test "the author cells come from one preload, not a query per row" do
    3.times { |i| Post.create!(author: Author.create!(name: "Extra #{i}"), title: "more #{i}", status: "draft") }
    sqls = queries_during { get "/infotable/tables/posts_table/data" }

    assert_response :success
    assert_equal 1, sqls.grep(/FROM "authors"/).size, sqls.join("\n")
  end

  test "the comments table filters and sorts by its post and author without joining them" do
    get "/infotable/tables/comments_table/data", params: { filters: { post: { value: @one.id.to_s } }, sort: "author:asc" }

    assert_response :success
    assert_select "tbody tr", 1
    assert_select "[data-active-filter='post']", text: /one/
  end
end
