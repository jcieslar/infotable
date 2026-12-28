require "test_helper"
require "infotable/test_helpers"

class TestHelpersTest < ActionDispatch::IntegrationTest
  include Infotable::TestHelpers

  # Alice active (Acme), Bob inactive (Globex), Carol pending (no company); then Dan and Eve, active
  setup do
    @alice, @bob, @carol = create_users
    @dan = User.create!(name: "Dan Brown", email: "dan@example.com", company: "Acme", status: "active", age: 30, salary: 4000)
    @eve = User.create!(name: "Eve Adams", email: "eve@example.com", company: "Initech", status: "active", age: 51, salary: 9000)
  end

  # What the engine's own endpoint shows for the same params: row ids, total, scope tab counts
  def rendered(table_name, params)
    get "/infotable/tables/#{table_name}", params: params
    assert_response :success
    doc = Nokogiri::HTML(response.body)
    {
      ids: doc.css("tbody tr[id]").map { _1["id"].split("_").last.to_i },
      total: doc.at_css("[data-total-count]")&.[]("data-total-count")&.to_i,
      scope_counts: doc.css("nav[aria-label=Views] a").to_h { [ _1["data-scope"].to_sym, _1.at_css("span:last-child").text.delete(",").to_i ] }
    }
  end

  test "a run lists the rows, total and tab counts the engine renders for the same params" do
    [
      {},
      { search: "example.com" },
      { search: "a", sort: "age:desc,name:asc", per_page: "2", page: "2" },
      { filters: { status: "active" }, sort: "name:desc" },
      { filters: { name: { op: "starts_with", value: "e" } } },
      { filters: { age: { from: "25", to: "50" } }, scope: "active" },
      { scope: "pending" },
      { page: "99", per_page: "2" }
    ].each do |params|
      result = run_infotable(UsersTable, **params)
      expected = rendered(:users_table, params)

      assert_equal expected[:ids], result.ids, params.inspect
      assert_equal expected[:total], result.total, params.inspect
      assert_equal expected[:scope_counts], result.scope_counts, params.inspect
    end
  end

  test "search, filters, sort and scope narrow and order the rows" do
    assert_equal [ @alice ], run_infotable(UsersTable, search: "alice").records
    assert_equal [ @eve, @dan, @alice ], run_infotable(UsersTable, filters: { status: "active" }, sort: { name: :desc }).records
    assert_equal [ @eve, @alice, @dan ], run_infotable(UsersTable, scope: :active, sort: { age: :desc, name: :asc }).records
    assert_equal [ @eve, @alice, @dan ], run_infotable(UsersTable, scope: :active, sort: "age:desc,name:asc").records
    assert_equal [ @bob.id, @eve.id ], run_infotable(UsersTable, filters: { age: { op: "gt", value: 44 } }, sort: { age: :asc }).ids
  end

  test "pages: per_page, page, and the first page for one past the end" do
    result = run_infotable(UsersTable, sort: { name: :asc }, per_page: 2, page: 2)
    assert_equal [ @carol, @dan ], result.records
    assert_equal 2, result.page
    assert_equal 5, result.total

    past_end = run_infotable(UsersTable, sort: { name: :asc }, per_page: 2, page: 9)
    assert_equal 1, past_end.page
    assert_equal [ @alice, @bob ], past_end.records
  end

  test "scope counts follow the search and filters; tables whose tabs show no counts give nil" do
    assert_equal({ all: 5, active: 3, inactive: 1, pending: 1 }, run_infotable(UsersTable).scope_counts)
    assert_equal({ all: 2, active: 2, inactive: 0, pending: 0 }, run_infotable(UsersTable, filters: { company: "Acme" }).scope_counts)
    assert_nil run_infotable(CountlessScopedTable).scope_counts
    assert_nil run_infotable(TotalsTable).scope_counts
  end

  test "a countless table has no total" do
    assert_nil run_infotable(CountlessTable).total
  end

  test "cells read as the formatted text the table renders" do
    result = run_infotable(UsersTable)

    assert_equal "Alice Smith", result.cell(@alice, :name)
    assert_includes result.cell_html(@alice, :name), "<strong>Alice Smith</strong>"
    assert_equal "Inactive", result.cell(@bob, "status")
    assert_equal "$7,000.00", result.cell(@bob, :salary)
    assert_equal "View Edit Delete", result.cell(@bob, :actions)
    assert_raises(ArgumentError) { result.cell(@bob, :nope) }
  end

  test "column names are the columns shown by default" do
    names = run_infotable(ProductsTable).column_names

    assert_equal :id, names.first
    assert_includes names, :price
    assert_not_includes names, :created_at # visible: false
  end

  test "the footer has the aggregates over every matching row, nil without rows" do
    Product.create!(name: "Lamp", sku: "L1", price: 10, cost: 4, stock_quantity: 3)
    Product.create!(name: "Desk", sku: "D1", price: 30, cost: 20, stock_quantity: 1)
    Product.create!(name: "Sold out", sku: "S1", price: 99, cost: 50, stock_quantity: 0)

    result = run_infotable(ProductsTable, per_page: 10) # the default tab: in stock

    assert_equal 2, result.footer[:name]
    assert_equal 20, result.footer[:price]
    assert_equal 24, result.footer[:cost]
    assert_nil run_infotable(ProductsTable, search: "no such product").footer
    assert_nil run_infotable(UsersTable).footer
  end

  test "params reach the table's blocks as a request's strings" do
    result = run_infotable(ScopedUsersTable, scope: :company, company_of_user: "Acme", per_page: 10)

    assert_equal [ @alice, @dan ], result.records
  end

  test "a table is found by its URL name too" do
    assert_equal [ @alice ], run_infotable(:users_table, search: "alice").records
  end

  test "authorize runs on the as: context and refuses with Forbidden" do
    assert_raises(Infotable::TestHelpers::Forbidden) { run_infotable(GuardedTotalsTable) }
    assert_equal 5, run_infotable(GuardedTotalsTable, let_me_in: "1").total
  end

  test "as: a user is the blocks' current_user; anything with current_user is passed as it is" do
    table = build_table do
      query { |controller| User.where(company: controller.current_user.company) }
      authorize { |controller| controller.current_user.present? }
      default_sort :name
      column :name
    end

    assert_equal [ @alice, @dan ], run_infotable(table, as: @alice).records
    assert_raises(Infotable::TestHelpers::Forbidden) { run_infotable(table) }

    controller = Struct.new(:current_user).new(@eve)
    assert_equal [ @eve ], run_infotable(table, as: controller).records
  end

  test "assert_infotable_includes and assert_infotable_excludes check the page's rows" do
    result = run_infotable(UsersTable, filters: { status: "active" })

    assert_infotable_includes result, @alice, @dan
    assert_infotable_excludes result, [ @bob, @carol ]
    assert_raises(Minitest::Assertion) { assert_infotable_includes result, @bob }
    assert_raises(Minitest::Assertion) { assert_infotable_excludes result, @alice }
  end
end
