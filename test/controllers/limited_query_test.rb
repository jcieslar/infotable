require "test_helper"

# A query whose own LIMIT or OFFSET picks the rows ("the two oldest users"): paging, the total,
# search, filters, sorting, footer totals, scope counts, "select all" and the export see those rows only
class LimitedQueryTest < ActionDispatch::IntegrationTest
  setup { @alice, @bob, @carol = create_users } # ages 30, 45, 22: the two oldest are Bob and Alice

  def doc
    Nokogiri::HTML(response.body)
  end

  def names
    doc.css("tbody tr td[data-column-name=name]").map { _1.text.strip }
  end

  def total
    doc.at_css("[data-total-count]")&.[]("data-total-count")&.to_i
  end

  def tab_counts
    doc.css("nav[aria-label=Views] a").to_h { [ _1["data-scope"], _1.css("span").last.text.strip ] }
  end

  test "pages through the query's rows and counts only them" do
    get "/infotable/tables/oldest_users_table"
    assert_response :success
    assert_equal 2, total
    assert_equal [ "Bob_100%" ], names, "per_page 1: the oldest first, in the query's order"

    get "/infotable/tables/oldest_users_table", params: { page: 2 }
    assert_equal [ "Alice Smith" ], names

    get "/infotable/tables/oldest_users_table", params: { per_page: 10 }
    assert_equal [ "Bob_100%", "Alice Smith" ], names
  end

  test "search, filters and sorting work inside the query's rows" do
    get "/infotable/tables/oldest_users_table", params: { search: "carol" }
    assert_equal [ 0, [] ], [ total, names ]

    get "/infotable/tables/oldest_users_table", params: { filters: { status: { value: "pending" } } }
    assert_equal [ 0, [] ], [ total, names ]

    get "/infotable/tables/oldest_users_table", params: { filters: { status: { value: "active" } } }
    assert_equal [ 1, [ "Alice Smith" ] ], [ total, names ]

    get "/infotable/tables/oldest_users_table", params: { sort_column: "name", sort_direction: "asc", per_page: 10 }
    assert_equal [ "Alice Smith", "Bob_100%" ], names
  end

  test "footer totals, scope counts, select-all ids and the export cover the query's rows" do
    get "/infotable/tables/oldest_users_table"
    assert_equal "Sum 75", doc.at_css("tfoot td[data-column-name=age]").text.squish
    assert_equal({ "all" => "2", "active" => "1", "youngest" => "1" }, tab_counts)

    get "/infotable/tables/oldest_users_table/ids"
    assert_equal [ @alice.id, @bob.id ].map(&:to_s).sort, response.parsed_body["ids"].sort

    get "/infotable/tables/oldest_users_table/export", params: { visible_columns: "name" }
    assert_equal [ "Bob_100%", "Alice Smith" ], CSV.parse(response.body).drop(1).flatten
  end

  test "a scope's own LIMIT picks its rows inside the query's" do
    get "/infotable/tables/oldest_users_table", params: { scope: "youngest", per_page: 10 }
    assert_equal [ 1, [ "Alice Smith" ] ], [ total, names ], "the younger of the two oldest, not Carol"
  end

  test "an OFFSET skips rows on every page" do
    get "/infotable/tables/all_but_first_users_table"
    assert_equal 2, total
    assert_equal [ "Bob_100%", "Carol Jones" ], names.sort
  end

  test "query_sql with a LIMIT lists its rows only" do
    get "/infotable/tables/oldest_sql_users_table"
    assert_equal 2, total
    assert_equal [ "Alice Smith", "Bob_100%" ], names.sort
  end

  test "the query's preloads still apply" do
    author = Author.create!(name: "Ann")
    3.times { |i| Post.create!(author: author, title: "Post #{i}") }
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sqls << payload[:sql] if payload[:sql].include?('FROM "authors"') }

    get "/infotable/tables/latest_posts_table"

    assert_equal [ 2, [ "Post 2", "Post 1" ] ], [ total, doc.css("tbody tr td[data-column-name=title]").map { _1.text.strip } ]
    assert_equal 1, sqls.size, sqls.join("\n")
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end
end
