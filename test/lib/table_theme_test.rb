require "test_helper"

class TableThemeTest < ActiveSupport::TestCase
  teardown { Infotable.reset_configuration! }

  def theme(name)
    Infotable::Themes.fetch(name)
  end

  test "a table without a theme follows config.theme, read at render time" do
    table = build_table
    assert_equal theme(:default), table.table_theme

    Infotable.configuration.theme = :compact
    assert_equal theme(:compact), table.table_theme
  end

  test "theme picks a built-in or registered theme for one table" do
    Infotable::Themes.register(:brand, base: :comfortable, title: "text-3xl")

    assert_equal theme(:comfortable), build_table { theme :comfortable }.table_theme
    assert_equal "text-3xl", build_table { theme :brand }.table_theme[:title]
    assert_equal theme(:compact), build_table { theme "compact" }.table_theme
  end

  test "a table's theme wins over config.theme" do
    Infotable.configuration.theme = :comfortable
    assert_equal :compact, build_table { theme :compact }.table_theme.name
  end

  test "theme replaces slots for one table" do
    table = build_table { theme :compact, td: "text-gray-900", row: "border-t" }

    assert_equal "text-gray-900", table.table_theme[:td]
    assert_equal "border-t", table.table_theme[:row]
    assert_equal theme(:compact)[:th], table.table_theme[:th]
  end

  test "slot overrides without a name apply to config.theme" do
    table = build_table { theme td: "text-gray-900" }
    Infotable.configuration.theme = :comfortable

    assert_equal "text-gray-900", table.table_theme[:td]
    assert_equal theme(:comfortable)[:th], table.table_theme[:th]
  end

  test "unknown themes and slots fail when the table is defined" do
    assert_raises(ArgumentError) { build_table { theme :dense } }
    assert_raises(ArgumentError) { build_table { theme :compact, cell: "p-1" } }
    assert_raises(ArgumentError) { build_table { theme } }
  end

  test "an unknown config.theme fails loudly when a table renders" do
    Infotable.configuration.theme = :dense
    assert_raises(ArgumentError) { build_table.table_theme }
  end

  test "row_size replaces the theme's padding and text size, nothing else" do
    table = build_table do
      theme :comfortable
      row_size :slim
    end
    slim = Infotable::Themes::ROW_SIZES[:slim]

    assert_equal slim[:cell_padding], table.table_theme[:cell_padding]
    assert_equal slim[:header_padding], table.table_theme[:header_padding]
    assert_equal slim[:text_size], table.table_theme[:text_size]
    assert_equal theme(:comfortable)[:row], table.table_theme[:row]
  end

  test "without row_size the theme keeps its own padding" do
    table = build_table { theme :compact }

    assert_equal theme(:compact)[:cell_padding], table.table_theme[:cell_padding]
    assert_equal :default, table.row_size_value
  end

  test "row_size :default on a compact table brings back the default padding" do
    table = build_table do
      theme :compact
      row_size :default
    end

    assert_equal theme(:default)[:cell_padding], table.table_theme[:cell_padding]
    assert_equal theme(:default)[:text_size], table.table_theme[:text_size]
  end

  test "slim_rows still works, warns, and slim_rows false leaves the theme alone" do
    slim = assert_deprecated(/slim_rows is deprecated.*row_size :slim/, Infotable.deprecator) { build_table { slim_rows } }
    assert_equal Infotable::Themes::ROW_SIZES[:slim][:cell_padding], slim.table_theme[:cell_padding]
    assert assert_deprecated(/slim_rows_enabled\? is deprecated/, Infotable.deprecator) { slim.slim_rows_enabled? }

    table = assert_deprecated(Infotable.deprecator) do
      build_table do
        theme :compact
        slim_rows false
      end
    end
    assert_equal theme(:compact)[:cell_padding], table.table_theme[:cell_padding]
    assert_not assert_deprecated(Infotable.deprecator) { table.slim_rows_enabled? }
  end

  test "row_size does not warn" do
    assert_not_deprecated(Infotable.deprecator) { build_table { row_size :slim }.table_theme }
  end

  test "a slot the table replaces wins over row_size" do
    table = build_table do
      row_size :mid
      theme cell_padding: "px-3 py-3"
    end

    assert_equal "px-3 py-3", table.table_theme[:cell_padding]
    assert_equal Infotable::Themes::ROW_SIZES[:mid][:header_padding], table.table_theme[:header_padding]
  end

  test "subclasses inherit the theme, its replaced slots and row_size" do
    parent = build_table do
      theme :compact, td: "text-gray-900"
      row_size :mid
    end
    child = Class.new(parent)

    assert_equal parent.table_theme, child.table_theme
  end

  test "a subclass can replace more slots or pick another theme without touching its parent" do
    parent = build_table { theme :compact, td: "text-gray-900" }
    layered = Class.new(parent) { theme th: "text-xs" }
    switched = Class.new(parent) { theme :comfortable }

    assert_equal "text-gray-900", layered.table_theme[:td]
    assert_equal "text-xs", layered.table_theme[:th]
    assert_equal :compact, layered.table_theme.name
    assert_equal theme(:comfortable), switched.table_theme
    assert_equal theme(:compact)[:th], parent.table_theme[:th]
  end
end
