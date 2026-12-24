require "test_helper"

class ScopesRenderTest < ActionDispatch::IntegrationTest
  setup { @alice, @bob, @carol = create_users } # Alice active, Bob inactive, Carol pending; per_page 1

  def capture_sql
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sqls << payload[:sql] unless payload[:name] == "SCHEMA" }
    yield
    sqls
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  def doc
    Nokogiri::HTML(response.body)
  end

  def tabs
    doc.css("nav[aria-label=Views] a").map do |link|
      { scope: link["data-scope"], text: link.text.squish, current: link["aria-current"], href: link["href"] }
    end
  end

  def total
    doc.at_css("[data-total-count]")&.[]("data-total-count")&.to_i
  end

  test "the default scope narrows the rows and the tabs show counts" do
    get "/infotable/tables/scoped_users_table"
    assert_response :success

    assert_equal 1, total
    assert_select "tbody tr td[data-column-name=name]", text: "Alice Smith"
    assert_equal [ [ "all", "All 3", nil ], [ "active", "Active 1", "true" ], [ "others", "Not active 2", nil ], [ "company", "Company 1", nil ] ], # no company param: company IS NULL
                 tabs.map { [ _1[:scope], _1[:text], _1[:current] ] }
  end

  test "?scope= picks a tab; an unknown or tampered scope is the default" do
    get "/infotable/tables/scoped_users_table", params: { scope: "others" }
    assert_equal 2, total
    assert_equal "others", tabs.find { _1[:current] }[:scope]

    [ { scope: "drop table" }, { scope: [ "others" ] }, { scope: { x: "others" } }, { scope: "others" * 1000 } ].each do |params|
      get "/infotable/tables/scoped_users_table", params: params
      assert_response :success
      assert_equal 1, total, params.inspect
    end
  end

  test "a scope block can read the controller" do
    get "/infotable/tables/scoped_users_table", params: { scope: "company", company_of_user: "Globex" }
    assert_select "tbody tr td[data-column-name=name]", text: "Bob_100%"
  end

  test "search and filters apply inside the scope, and the counts follow them" do
    get "/infotable/tables/scoped_users_table", params: { scope: "others", search: "carol" }
    assert_equal 1, total
    assert_equal [ "All 1", "Active 0", "Not active 1", "Company 1" ], tabs.map { _1[:text] }

    get "/infotable/tables/scoped_users_table", params: { scope: "all", filters: { status: { value: "inactive" } } }
    assert_equal [ "All 1", "Active 0", "Not active 1", "Company 0" ], tabs.map { _1[:text] }
  end

  test "tab links start at page 1 and keep search, filters, sort and page size; the default tab has no scope param" do
    get "/infotable/tables/scoped_users_table", params: { scope: "others", search: "o", page: 2, per_page: 5, sort_column: "name", sort_direction: "desc", filters: { status: { value: "pending" } } }

    links = tabs.index_by { _1[:scope] }.transform_values { Rack::Utils.parse_nested_query(URI(_1[:href]).query) }
    assert_equal({ "search" => "o", "page" => "1", "per_page" => "5", "sort_column" => "name", "sort_direction" => "desc",
                   "filters" => { "status" => { "value" => "pending" } }, "scope" => "all" }, links["all"])
    assert_not links["active"].key?("scope")
  end

  test "pagination, sort and page-size links keep the scope" do
    get "/infotable/tables/scoped_users_table", params: { scope: "others" }

    assert_includes doc.at_css("a[href*='page=2']")["href"], "scope=others"
    assert_includes doc.at_css("thead th a")["href"], "scope=others"
    assert_includes doc.at_css("select[id^=per_page_]")["data-current-query"], "scope=others"
  end

  test "the current scope's count comes from the page total: one COUNT per other tab" do
    counts = capture_sql { get "/infotable/tables/scoped_users_table" }.grep(/COUNT\(\*\)/i)

    assert_equal 4, counts.size # the page total + 3 other tabs
  end

  test "countless tables and scope_counts false show the tabs without counts" do
    { "countless_scoped_table" => 0, "uncounted_scoped_table" => 1 }.each do |name, page_total_counts|
      sqls = capture_sql { get "/infotable/tables/#{name}" }
      assert_equal [ "All", "Active", "Not active", "Company" ], tabs.map { _1[:text] }, name
      assert_equal page_total_counts, sqls.grep(/COUNT\(\*\)/i).size, name
    end
  end

  test "export, select-all ids and the footer use the scope" do
    get "/infotable/tables/scoped_users_table/export", params: { scope: "others", visible_columns: "name" }
    assert_equal [ "Bob_100%", "Carol Jones" ], CSV.parse(response.body).drop(1).flatten

    get "/infotable/tables/scoped_users_table/ids", params: { scope: "others" }
    assert_equal [ @bob.id, @carol.id ].map(&:to_s).sort, response.parsed_body["ids"].sort

    get "/infotable/tables/scoped_users_table/footer", params: { scope: "others" }
    assert_includes response.body, "10000"
  end

  test "an edited row is looked up in the table's query, not the scope" do
    patch "/infotable/tables/scoped_users_table/rows/#{@bob.id}", params: { column: "name", row: { name: "Robert" }, scope: "active" }, as: :turbo_stream
    assert_response :success
    assert_equal "Robert", @bob.reload.name
  end
end
