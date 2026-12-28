require "test_helper"

class LiveUpdatesEndpointTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper

  setup do
    @alice, @bob, = create_users
    @archived = User.create!(name: "Old", email: "old@example.com", status: "archived")
    @locked = User.create!(name: "Lou", email: "lou@example.com", status: "active", company: "Locked Inc")
  end

  def doc = Nokogiri::HTML5("<table>#{response.body}</table>") # a bare <tr>, as the table controller reads it

  test "rows#show renders one row as the table does, edit controls only where authorize_edit allows" do
    get "/infotable/tables/live_rows_table/rows/#{@alice.id}"

    assert_response :success
    assert_equal [ "user_#{@alice.id}" ], doc.css("tr").map { _1["id"] }
    assert doc.at_css("td[data-column-name=name][data-editable]")

    get "/infotable/tables/live_rows_table/rows/#{@locked.id}"
    assert_response :success
    assert_nil doc.at_css("td[data-editable]")
  end

  test "rows#show is a 404 outside the table's query and a 403 when authorize refuses" do
    get "/infotable/tables/live_rows_table/rows/#{@archived.id}"
    assert_response :not_found

    get "/infotable/tables/account_live_table/rows/#{@alice.id}", params: { let_me_in: "0" }
    assert_response :forbidden
  end

  test "rows#show renders in the requested theme" do
    get "/infotable/tables/live_rows_table/rows/#{@alice.id}", params: { theme: "compact" }
    assert_includes doc.at_css("tr")["class"], Infotable::Themes.fetch(:compact)[:row]
  end

  test "a broadcast appends a signal naming the row, never its data, to the table's stream" do
    stream = "infotable:LiveRowsTable"

    assert_broadcasts(stream, 3) do
      Infotable.broadcast_row_update(LiveRowsTable, @alice)
      Infotable.broadcast_row_remove(:live_rows_table, @bob)
      Infotable.broadcast_refresh(LiveRowsTable)
    end

    update, remove, refresh = broadcasts(stream).map { Nokogiri::HTML5.fragment(ActiveSupport::JSON.decode(_1)).at_css("turbo-stream") }
    assert_equal [ "append", %([data-infotable-live="LiveRowsTable"]) ], [ update["action"], update["targets"] ]
    signal = update.at_css("template > template")
    assert_equal({ "data-infotable--table-target" => "live", "data-live-action" => "update", "data-live-row" => "user_#{@alice.id}", "data-live-id" => @alice.id.to_s }, signal.to_h)
    assert_not_includes update.to_html, @alice.email
    assert_equal "remove", remove.at_css("template > template")["data-live-action"]
    assert_equal "refresh", refresh.at_css("template > template")["data-live-action"]
    assert_nil refresh.at_css("template > template")["data-live-row"]
  end

  test "to: picks the stream the table's live_updates block named" do
    assert_broadcasts("infotable:AccountLiveTable:7", 1) { Infotable.broadcast_refresh(AccountLiveTable, to: "7") }
  end

  test "broadcasting to a table without live_updates is a mistake" do
    error = assert_raises(ArgumentError) { Infotable.broadcast_refresh(DetailRowsTable) }
    assert_match(/DetailRowsTable has no live_updates/, error.message)
  end
end

class LiveUpdatesWrapperTest < ActionView::TestCase
  include Infotable::TablesHelper

  def wrapper(table)
    Nokogiri::HTML5.fragment(infotable(table)).at_css("[data-controller~='infotable--table']")
  end

  def signed(*streamables) = Turbo::StreamsChannel.signed_stream_name(streamables)

  test "a live table subscribes the page to its signed stream and names itself for broadcasts" do
    node = wrapper(:live_rows_table)

    assert_equal "LiveRowsTable", node["data-infotable-live"]
    assert_equal "/infotable/tables/live_rows_table/rows/__ID__", node["data-infotable--table-row-url-value"]
    source = node.at_css("turbo-cable-stream-source")
    assert_equal "Turbo::StreamsChannel", source["channel"]
    assert_equal signed("infotable", "LiveRowsTable"), source["signed-stream-name"]
  end

  test "the live_updates block splits the stream, and nil or a refusing authorize keeps the page off it" do
    controller.params[:account] = "7"
    assert_equal signed("infotable", "AccountLiveTable", "7"), wrapper(:account_live_table).at_css("turbo-cable-stream-source")["signed-stream-name"]

    controller.params[:account] = ""
    assert_nil wrapper(:account_live_table).at_css("turbo-cable-stream-source")
    assert_nil wrapper(:account_live_table)["data-infotable-live"]

    controller.params.merge!(account: "7", let_me_in: "0")
    assert_nil wrapper(:account_live_table).at_css("turbo-cable-stream-source")
  end

  test "tables without live_updates render no stream" do
    assert_nil wrapper(:detail_rows_table).at_css("turbo-cable-stream-source")
  end
end
