require "test_helper"

class ThemeSwitcherTest < ActiveSupport::TestCase
  teardown { Infotable.reset_configuration! }

  test "a theme picked for one render replaces the table's theme and its row size, not its replaced slots" do
    table = build_table { theme :comfortable, td: "text-gray-900"; row_size :slim }

    picked = table.table_theme(:compact)
    assert_equal Infotable::Themes.fetch(:compact)[:cell_padding], picked[:cell_padding]
    assert_equal "text-gray-900", picked[:td]
    assert_equal Infotable::Themes::ROW_SIZES[:slim][:cell_padding], table.table_theme[:cell_padding]
    assert_equal :comfortable, table.theme_name
  end

  test "theme_name falls back to config.theme" do
    Infotable.configure { _1.theme = :compact }
    assert_equal :compact, build_table.theme_name
  end

  test "theme_switcher offers compact, default and comfortable, or the themes you name" do
    assert_equal [], build_table.theme_switcher_themes
    assert_equal %i[compact default comfortable], build_table { theme_switcher }.theme_switcher_themes
    assert_equal %i[default comfortable], build_table { theme_switcher :default, "comfortable", :default }.theme_switcher_themes
    assert_equal [], build_table { theme_switcher false }.theme_switcher_themes
  end

  test "config.theme_switcher turns it on for every table; a table can still turn it off" do
    Infotable.configure { _1.theme_switcher = true }

    assert_equal %i[compact default comfortable], build_table.theme_switcher_themes
    assert_equal [], build_table { theme_switcher false }.theme_switcher_themes
  end

  test "registered themes can be offered; unknown ones fail when the table is defined" do
    Infotable.configure { _1.register_theme :brand, base: :compact, th: "text-brand" }

    assert_equal %i[brand default], build_table { theme_switcher :brand, :default }.theme_switcher_themes
    assert_raises(ArgumentError) { build_table { theme_switcher :nope } }
  end

  test "subclasses inherit the switcher" do
    parent = build_table { theme_switcher :compact, :default }
    assert_equal %i[compact default], Class.new(parent).theme_switcher_themes
  end
end
