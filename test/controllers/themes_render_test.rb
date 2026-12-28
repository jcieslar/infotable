require "test_helper"

class ThemedScrollTable < Infotable::Base
  query { User.order(:name) }
  theme :comfortable
  infinite_scroll true
  per_page 1
  column :name
end

class ThemedMidRowsTable < Infotable::Base
  query { User.all }
  theme :compact, td: "text-gray-900"
  row_size :mid
  column :name
end

class ThemesRenderTest < ActionDispatch::IntegrationTest
  setup { create_users }

  def classes(node)
    node["class"].split.sort
  end

  def tokens(string)
    string.split.sort
  end

  def frame(table_name, **params)
    get "/infotable/tables/#{table_name}", params: params
    assert_response :success
    Nokogiri::HTML(response.body)
  end

  test "the default theme renders the classes InfoTable always rendered" do
    doc = frame(:themed_users_table)

    assert_equal tokens("px-6 py-4 whitespace-nowrap text-sm text-gray-700"), classes(doc.at_css("td[data-column-name=name]"))
    assert_equal tokens("px-6 py-3.5 text-left whitespace-nowrap text-xs font-medium tracking-wide text-gray-500 select-none bg-gray-50 sticky top-0 z-20"),
                 classes(doc.at_css("th[data-column-name=name]"))
    assert_equal tokens("infotable-row group relative border-t border-gray-100 first:border-t-0 hover:bg-gray-50 transition-colors duration-150"),
                 classes(doc.at_css("tbody tr"))
    assert_equal tokens("px-6 py-3.5 w-10 text-left bg-gray-50 sticky top-0 z-20"), classes(doc.at_css("thead th:first-child"))
    # a keyboard-focused row (infotable--keyboard) tints its pinned cells too
    assert_equal "!bg-white group-hover:!bg-gray-50 group-focus-visible:!bg-indigo-50", doc.at_css("table")["data-pinned-cell-class"]
  end

  test "each theme's classes reach the table frame" do
    { themed_users_table: :default, compact_users_table: :compact, comfortable_users_table: :comfortable }.each do |table_name, name|
      theme = Infotable::Themes.fetch(name)
      doc = frame(table_name)

      td = classes(doc.at_css("td[data-column-name=email]"))
      assert_empty tokens("#{theme[:cell_padding]} #{theme[:text_size]} #{theme[:td]}") - td, "#{name} td"
      assert_empty tokens("#{theme[:th]} #{theme[:th_bg]} #{theme[:header_padding]}") - classes(doc.at_css("th[data-column-name=email]")), "#{name} th"
      assert_empty tokens(theme[:row]) - classes(doc.at_css("tbody tr")), "#{name} row"
      assert_empty tokens(theme[:thead]) - classes(doc.at_css("thead")), "#{name} thead"
      assert_equal theme[:pinned_cell], doc.at_css("table")["data-pinned-cell-class"], "#{name} pinned cells"
      assert_equal theme[:row_focus], doc.at_css("table")["data-row-focus-class"], "#{name} focused row"
      assert_empty tokens(theme[:page_current]) - classes(doc.at_css("[aria-current=page]")), "#{name} current page"
      assert_empty tokens(theme[:pagination_select]) - classes(doc.at_css("select[id^=per_page_]")), "#{name} per page"
    end
  end

  test "each theme's classes reach the card around the frame" do
    get "/themes"
    doc = Nokogiri::HTML(response.body)

    { compact_users_table: :compact, themed_users_table: :default, comfortable_users_table: :comfortable }.each do |table_name, name|
      theme = Infotable::Themes.fetch(name)
      card = doc.at_css("section[data-theme-demo=#{table_name}]")

      assert card.css("div[class]").any? { |div| (tokens(theme[:container]) - classes(div)).empty? }, "#{name} container"
      assert_empty tokens(theme[:title]) - classes(card.at_css("h2:not(.text-lg)")), "#{name} title"
      assert_empty tokens(theme[:search]) - classes(card.at_css("input[type=search]")), "#{name} search"
    end
  end

  test "rows appended by infinite scroll use the table's theme" do
    get "/infotable/tables/themed_scroll_table/data", params: { page: 2 }, as: :turbo_stream
    assert_response :success
    row = Nokogiri::HTML(response.body).at_css("template tr")

    assert_empty tokens(Infotable::Themes.fetch(:comfortable)[:row]) - classes(row)
  end

  test "row_size and replaced slots reach the cells" do
    td = classes(frame(:themed_mid_rows_table).at_css("td[data-column-name=name]"))

    assert_equal tokens("px-4 py-2.5 whitespace-nowrap text-sm text-gray-900"), td
  end

  test "the theme is resolved once per render, not per row" do
    calls = 0
    resolve = CompactUsersTable.method(:table_theme)
    CompactUsersTable.stub(:table_theme, ->(name = nil) { calls += 1; resolve.call(name) }) do
      frame(:compact_users_table, per_page: 3)
    end

    assert_equal 1, calls
  end
end
