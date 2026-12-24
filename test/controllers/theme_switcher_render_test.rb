require "test_helper"

class SwitcherScrollTable < Infotable::Base
  query { User.order(:name) }
  infinite_scroll true
  per_page 1
  column :name
end

class ThemeSwitcherRenderTest < ActionDispatch::IntegrationTest
  setup { create_users }
  teardown { Infotable.reset_configuration! }

  def doc
    Nokogiri::HTML(response.body)
  end

  def tokens(string) = string.split.sort

  def frame(table_name, **params)
    get "/infotable/tables/#{table_name}", params: params
    assert_response :success
    doc
  end

  def row_classes(page)
    page.at_css("tbody tr")["class"].split
  end

  test "?theme= renders the frame in another registered theme and keeps it in its links" do
    compact = Infotable::Themes.fetch(:compact)
    page = frame(:themed_users_table, theme: "compact")

    assert_empty tokens(compact[:row]) - row_classes(page)
    assert_equal compact[:pinned_cell], page.at_css("table")["data-pinned-cell-class"]
    hrefs = page.css("thead th a, a[href*='page=2']").map { _1["href"] }
    assert hrefs.any? && hrefs.all? { _1.include?("theme=compact") }, hrefs.inspect
    assert_includes page.at_css("select[id^=per_page_]")["data-current-query"], "theme=compact"
  end

  test "anything but a registered theme name is ignored" do
    default_row = row_classes(frame(:themed_users_table))

    [ "nope", "Compact", "compact ", [ "compact" ], { name: "compact" }, "<script>" ].each do |value|
      assert_equal default_row, row_classes(frame(:themed_users_table, theme: value)), value.inspect
      assert_not_includes response.body, "theme=compact"
    end
  end

  test "registered themes are accepted" do
    Infotable.configure { _1.register_theme :brand, base: :compact, row: "brand-row" }
    assert_includes row_classes(frame(:themed_users_table, theme: "brand")), "brand-row"
  end

  test "infinite scroll pages, the footer and the edit form keep the theme" do
    get "/infotable/tables/switcher_scroll_table/data", params: { theme: "comfortable", page: 2, format: :turbo_stream }
    assert_response :success
    assert_includes CGI.unescapeHTML(response.body), Infotable::Themes.fetch(:comfortable)[:row]
    assert_includes response.body, "page=3&amp;theme=comfortable"

    get "/infotable/tables/totals_table/footer", params: { theme: "comfortable" }
    assert_includes response.body, Infotable::Themes.fetch(:comfortable)[:footer]

    user = User.first
    get "/infotable/tables/editable_users_table/rows/#{user.id}/edit", params: { column: "name", theme: "compact" }
    assert_includes doc.at_css("form")["action"], "theme=compact"
    assert_includes doc.at_css("input[name='row[name]']")["class"], Infotable::Themes.fetch(:compact)[:cell_editor].split.first
  end

  test "the next-page frame of an infinite-scroll table keeps the theme" do
    page = frame(:switcher_scroll_table, theme: "compact")
    assert_includes page.at_css("turbo-frame[src*='page=2']")["src"], "theme=compact"
  end

  test "the page with `infotable ..., theme:` renders the page around the frame in that theme and asks the frame for it" do
    get "/themes"
    wrapper = doc.at_css("[data-infotable--table-name-value=switchable_users_table]")
    compact = Infotable::Themes.fetch(:compact)

    assert_includes wrapper.at_css("[data-infotable-slot=header_bar]")["class"], compact[:header_bar]
    assert_includes wrapper.css("[data-infotable-slot=button]").map { _1["class"] }.uniq.join, compact[:button]
    frame_src = wrapper.at_css("turbo-frame#switchable_users_table_content")["src"]
    assert_equal "compact", Rack::Utils.parse_query(URI(frame_src).query)["theme"]
  end

  test "the switcher: a lazy frame, the choices with the current one checked, every offered theme's page slots" do
    get "/themes"
    wrapper = doc.at_css("[data-infotable--table-name-value=switchable_users_table]")

    assert_includes wrapper["data-controller"].split, "infotable--theme-switcher"
    assert_equal "lazy", wrapper.at_css("turbo-frame#switchable_users_table_content")["loading"]
    choices = wrapper.css("input[data-infotable--theme-switcher-target=choice]")
    assert_equal %w[compact default comfortable], choices.map { _1["value"] }
    assert_equal [ "compact" ], choices.select { _1["checked"] }.map { _1["value"] }
    assert_equal [ "Compact", "Default", "Comfortable" ], choices.map { _1.parent.text.squish }

    slots = JSON.parse(wrapper["data-infotable--theme-switcher-slots-value"])
    assert_equal %w[compact default comfortable], slots.keys
    assert_equal Infotable::Themes.fetch(:comfortable)[:container], slots.dig("comfortable", "container")
    assert_equal Infotable::Themes::CHROME_SLOTS.map(&:to_s), slots["default"].keys
    assert_equal "switchable_users_table", wrapper["data-infotable--theme-switcher-name-value"]
    assert_equal "compact", wrapper["data-infotable--theme-switcher-current-value"]
  end

  test "tables without the switcher: no controller, no choices, an eager frame" do
    get "/themes"
    wrapper = doc.at_css("[data-infotable--table-name-value=themed_users_table]")

    assert_not_includes wrapper["data-controller"].split, "infotable--theme-switcher"
    assert_nil wrapper.at_css("input[data-infotable--theme-switcher-target]")
    assert_nil wrapper.at_css("turbo-frame#themed_users_table_content")["loading"]
    assert_not_includes wrapper.at_css("turbo-frame#themed_users_table_content")["src"], "theme="
  end
end
