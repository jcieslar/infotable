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

  def titles
    doc.css("tbody tr td[data-column-name=title]").map { _1.text.strip }
  end

  def footer(column)
    doc.at_css("tfoot td[data-column-name=#{column}]").text.squish
  end

  test "column SQL can name a table the query joins" do
    ann = Author.create!(name: "Ann", followers_count: 10)
    zed = Author.create!(name: "Zed", followers_count: 1)
    posts = [ zed, ann, zed, ann ].each_with_index.map { |author, i| Post.create!(author: author, title: "Post #{i + 1}") }
    table = "/infotable/tables/latest_authored_posts_table" # the three latest: Post 4 (Ann), Post 3 (Zed), Post 2 (Ann)

    get table
    assert_response :success
    assert_equal [ 3, [ "Post 4", "Post 3" ] ], [ total, titles ]
    assert_equal "Sum 21", footer(:followers), "the three posts' authors, not Post 1's"
    get table, params: { page: 2 }
    assert_equal [ "Post 2" ], titles

    get table, params: { filters: { author: { value: "Zed" } } }
    assert_equal [ 1, [ "Post 3" ], "Sum 1" ], [ total, titles, footer(:followers) ], "not Post 1, also Zed's"
    get table, params: { search: "zed" }
    assert_equal [ 1, [ "Post 3" ] ], [ total, titles ]

    get table, params: { sort_column: "author_id", sort_direction: "asc", per_page: 10 }
    assert_equal [ "Post 4", "Post 2", "Post 3" ], titles, "by author name, then the query's own order"

    get "#{table}/ids"
    assert_equal posts.drop(1).map(&:id).map(&:to_s).sort, response.parsed_body["ids"].sort
    get "#{table}/export", params: { visible_columns: "title,author" }
    assert_equal [ [ "Post 4", "Ann" ], [ "Post 3", "Zed" ], [ "Post 2", "Ann" ] ], CSV.parse(response.body).drop(1)
  end

  test "an eager_load of the query joins its table and loads it in the same query" do
    ann = Author.create!(name: "Ann")
    zed = Author.create!(name: "Zed")
    [ zed, ann, zed ].each_with_index { |author, i| Post.create!(author: author, title: "Post #{i + 1}") }
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sqls << payload[:sql] if payload[:sql].start_with?("SELECT") && payload[:sql].include?('FROM "authors"') }

    get "/infotable/tables/latest_eager_posts_table", params: { filters: { author: { value: "Zed" } } }

    assert_response :success
    assert_equal [ 1, [ "Post 3" ] ], [ total, titles ]
    assert_empty sqls, "the authors come with the posts"
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  test "a grouped query's aggregate filters, sorts and totals inside its rows" do
    authors = 5.times.map { |i| Author.create!(name: "Author #{i}").tap { |author| i.times { Post.create!(author: author, title: "p") } } }
    table = "/infotable/tables/top_authors_table" # the three with most posts: Author 4, 3 and 2

    get table
    assert_response :success
    assert_equal [ 3, [ "Author 4", "Author 3" ] ], [ total, names ]
    assert_match(/\ASum 9(\.0)?\z/, footer(:posts_n))
    get table, params: { page: 2 }
    assert_equal [ "Author 2" ], names

    get table, params: { filters: { posts_n: { to: "2" } } }
    assert_equal [ 1, [ "Author 2" ] ], [ total, names ], "not Author 1 and 0, also at most 2"
    assert_match(/\ASum 2(\.0)?\z/, footer(:posts_n))
    get table, params: { sort_column: "posts_n", sort_direction: "asc" }
    assert_equal [ "Author 2", "Author 3" ], names

    get "#{table}/ids"
    assert_equal authors.last(3).map(&:id).map(&:to_s).sort, response.parsed_body["ids"].sort
    get "#{table}/export", params: { visible_columns: "name,posts_n" }
    assert_equal [ [ "Author 4", "4" ], [ "Author 3", "3" ], [ "Author 2", "2" ] ], CSV.parse(response.body).drop(1)
  end

  test "a query grouped by another column than the primary key lists its groups" do
    { "news" => 3, "tips" => 2, "misc" => 1 }.each { |category, n| n.times { Post.create!(author: Author.create!(name: "A"), title: "p", category: category) } }

    get "/infotable/tables/top_categories_table"

    assert_response :success
    assert_equal 2, total
    assert_equal [ [ "news", "3" ], [ "tips", "2" ] ], doc.css("tbody tr").map { |row| %w[category posts_n].map { row.at_css("td[data-column-name=#{_1}]").text.strip } }
  end

  test "a sort of the table comes before the query's own ORDER BY" do
    User.create!(name: "Dave", email: "dave@example.com", age: 50)

    get "/infotable/tables/ordered_users_table"
    assert_equal [ "Dave", "Bob_100%", "Alice Smith", "Carol Jones" ], names, "the query's order until the table sorts"
    get "/infotable/tables/ordered_users_table", params: { sort_column: "name", sort_direction: "desc" }
    assert_equal [ "Dave", "Carol Jones", "Bob_100%", "Alice Smith" ], names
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
