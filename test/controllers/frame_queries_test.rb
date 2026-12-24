require "test_helper"

# Footer totals and scope tab counts run next to the page's own queries when the app has an async
# query executor (the dummy app's test env has one); the frame shows the same numbers either way
class FrameQueriesTest < ActionDispatch::IntegrationTest
  setup { create_users } # Alice active 5000, Bob inactive 7000, Carol pending 3000; per_page 1

  def frame_numbers
    doc = Nokogiri::HTML(response.body)
    {
      tabs: doc.css("nav[aria-label=Views] a").map { _1.text.squish },
      salary: doc.at_css("tfoot td[data-column-name=salary]")&.text&.squish
    }
  end

  EXPECTED = { tabs: [ "All 3", "Active 1", "Not active 2", "Company 1" ], salary: "Sum 5000.0" }.freeze

  test "with an async query executor" do
    assert ActiveRecord.async_query_executor, "the dummy app's test env configures one"

    get "/infotable/tables/scoped_users_table"

    assert_response :success
    assert_equal EXPECTED, frame_numbers
  end

  test "without an async query executor" do
    executor = ActiveRecord.async_query_executor
    ActiveRecord.async_query_executor = nil

    get "/infotable/tables/scoped_users_table"

    assert_response :success
    assert_equal EXPECTED, frame_numbers
  ensure
    ActiveRecord.async_query_executor = executor
  end

  test "inside a transaction, where Active Record runs no async query" do
    ActiveRecord::Base.transaction { get "/infotable/tables/scoped_users_table" }

    assert_response :success
    assert_equal EXPECTED, frame_numbers
  end

  test "a filter that matches nothing has no footer, the tabs still count" do
    get "/infotable/tables/scoped_users_table", params: { search: "nobody" }

    assert_equal({ tabs: [ "All 0", "Active 0", "Not active 0", "Company 0" ], salary: nil }, frame_numbers)
  end

  test "infinite scroll pages run neither" do
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sqls << payload[:sql] unless payload[:name] == "SCHEMA" }

    get "/infotable/tables/scoped_users_table/data", params: { page: 1 }, as: :turbo_stream

    assert_response :success
    assert_empty sqls.grep(/infotable_aggregate/), sqls.join("\n")
    assert_equal 1, sqls.grep(/COUNT\(\*\)/i).size, "the page total only"
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end
end
