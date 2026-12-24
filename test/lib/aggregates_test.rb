require "test_helper"

# Footer totals: `aggregate:` columns, computed in one SQL query over everything the query matches
class AggregatesTest < ActiveSupport::TestCase
  setup do
    create_users # salaries 5000, 7000, 3000; ages 30, 45, 22; scores 1.5, 2.5, nil
  end

  def capture_sql
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sqls << payload[:sql] unless payload[:name] == "SCHEMA" }
    yield
    sqls
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  test "sum, avg, min, max and count over every matching row, in one query" do
    table = build_table do
      column :salary, type: :decimal, aggregate: :sum
      column :age, type: :integer, aggregate: :avg
      column :name, aggregate: :min
      column :email, aggregate: :max
      column :score, type: :decimal, aggregate: :count
      column :company
    end

    values = nil
    sqls = capture_sql { values = table.aggregate_values(table.base_query.order(:name)) }

    assert_equal 1, sqls.size
    assert_equal BigDecimal("15000"), values[:salary]
    assert_in_delta 32.333, values[:age].to_f, 0.001
    assert_equal "Alice Smith", values[:name]
    assert_equal "carol@other.org", values[:email]
    assert_equal 2, values[:score] # count leaves NULLs out
    assert_not values.key?(:company)
  end

  test "the query's conditions narrow the totals" do
    table = build_table { column :salary, type: :decimal, aggregate: :sum }

    assert_equal BigDecimal("8000"), table.aggregate_values(User.where(status: %w[active pending]))[:salary]
  end

  test "a query that picks its rows with a LIMIT keeps its order" do
    table = build_table { column :salary, type: :decimal, aggregate: :sum }

    assert_equal BigDecimal("12000"), table.aggregate_values(User.order(salary: :desc).limit(2))[:salary]
    assert_equal BigDecimal("8000"), table.aggregate_values(User.order(:salary).limit(2))[:salary]
  end

  test "sums and extremes come back typed like the model's attributes on every database" do
    table = build_table do
      column :salary, type: :decimal, aggregate: :sum
      column :age, type: :integer, aggregate: :max
      column :created_at, type: :datetime, aggregate: :min
    end
    values = table.aggregate_values(table.base_query)

    assert_kind_of BigDecimal, values[:salary]
    assert_equal 45, values[:age]
    assert_kind_of ActiveSupport::TimeWithZone, values[:created_at]
    assert_equal User.minimum(:created_at).to_i, values[:created_at].to_i
  end

  test "no matching rows: sums are nil and counts are zero" do
    table = build_table do
      column :salary, type: :decimal, aggregate: :sum
      column :name, aggregate: :count
    end

    assert_equal({ salary: nil, name: 0 }, table.aggregate_values(User.none.or(User.where(id: -1))))
  end

  test "a sql: column is aggregated by its expression over the joined query" do
    alice = Author.create!(name: "Alice", followers_count: 10)
    bob = Author.create!(name: "Bob", followers_count: 32)
    [ alice, alice, bob ].each_with_index { |author, i| Post.create!(author: author, title: "Post #{i}") }
    table = build_table(Post) do
      column :title, aggregate: :count
      column :followers, type: :integer, sql: "authors.followers_count", value: ->(post) { post.author.followers_count }, aggregate: :sum
    end

    values = table.aggregate_values(Post.joins(:author))
    assert_equal 3, values[:title]
    assert_equal 52, values[:followers]
  end

  test "a virtual column of a grouped query is aggregated by its alias, one row per group" do
    alice = Author.create!(name: "Alice")
    bob = Author.create!(name: "Bob")
    Author.create!(name: "Nobody")
    [ alice, alice, bob ].each_with_index { |author, i| Post.create!(author: author, title: "Post #{i}") }
    table = build_table(Author) do
      column :name, aggregate: :count
      column :posts_n, type: :integer, virtual: true, virtual_sql: "COUNT(posts.id)", aggregate: :sum
    end
    query = Author.left_joins(:posts).group("authors.id").select("authors.*, COUNT(posts.id) AS posts_n")

    assert_equal({ name: 3, posts_n: 3 }, table.aggregate_values(query))
    assert_equal({ name: 2, posts_n: 3 }, table.aggregate_values(query.having("COUNT(posts.id) > 0")))
  end

  test "query_sql tables aggregate the SQL's own columns" do
    table = Class.new(Infotable::Base) do
      query_sql "SELECT u.*, u.age * 2 AS double_age FROM users u WHERE u.status <> 'pending'", model: User
      column :double_age, type: :integer, sql: "users.double_age", aggregate: :sum
      column :age, type: :integer, aggregate: :max
    end

    assert_equal({ double_age: 150, age: 45 }, table.aggregate_values(table.base_query))
  end

  test "a DISTINCT query keeps its rows once each" do
    alice = Author.create!(name: "Alice", followers_count: 10)
    2.times { |i| Post.create!(author: alice, title: "Post #{i}") }
    table = build_table(Author) { column :followers_count, type: :integer, aggregate: :sum }

    assert_equal 10, table.aggregate_values(Author.joins(:posts).distinct)[:followers_count]
  end

  test "tables without aggregate columns run no query" do
    table = build_table { column :name }

    assert_empty capture_sql { assert_equal({}, table.aggregate_values(table.base_query)) }
  end

  test "aggregate: takes a known function and a column SQL can read" do
    assert_raises(ArgumentError) { build_table { column :salary, aggregate: :median } }
    assert_raises(ArgumentError) { build_table { column :salary, aggregate: "sum" } }
    assert_raises(ArgumentError) { build_table { column :doubled, value: ->(user) { user.age * 2 }, aggregate: :sum } }
    assert_raises(ArgumentError) { build_table { column :actions, type: :action, aggregate: :count } }

    table = build_table { column :doubled, value: ->(user) { user.age * 2 }, sql: "users.age * 2", aggregate: :sum }
    assert_equal 194, table.aggregate_values(table.base_query)[:doubled]
  end

  test "subclasses inherit the aggregates" do
    parent = build_table { column :salary, type: :decimal, aggregate: :sum }
    child = Class.new(parent) { column :age, type: :integer, aggregate: :max }

    assert_equal %i[salary age], child.aggregate_columns.map { _1[:name] }
    assert_equal %i[salary], parent.aggregate_columns.map { _1[:name] }
  end
end
