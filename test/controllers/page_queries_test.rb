require "test_helper"

# What a page of a plain table costs: the total and the rows, nothing else
class PageQueriesTest < ActionDispatch::IntegrationTest
  setup do
    3.times { |i| User.create!(name: "User #{i}", email: "user#{i}@example.com") }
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

  test "a page of a table without footer totals reads the count and the rows once" do
    sqls = queries_during { get "/infotable/tables/odd_per_page_table/data" }

    assert_response :success
    assert_select "tbody tr", 3
    assert_equal 2, sqls.size, sqls.join("\n")
    assert_equal 1, sqls.grep(/COUNT/i).size
  end

  test "an infinite scroll page reads its rows once" do
    author = Author.create!(name: "A")
    3.times { |i| Post.create!(author: author, title: "Post #{i}", status: "draft") }

    sqls = queries_during { get "/infotable/tables/posts_table/data", params: { per_page: 2, page: 2 }, as: :turbo_stream }

    assert_response :success
    assert_equal 1, Nokogiri::HTML5.fragment(response.body).css("turbo-stream[action=append] template tr").size
    assert_equal 1, sqls.grep(/FROM "posts"/).grep_v(/COUNT/i).size, sqls.join("\n")
  end
end
