require "test_helper"

class ThemesTest < ActiveSupport::TestCase
  teardown { Infotable.reset_configuration! }

  test "ships default, compact and comfortable, each styling every slot" do
    assert_equal %i[default compact comfortable], Infotable::Themes.names

    Infotable::Themes.names.each do |name|
      theme = Infotable::Themes.fetch(name)
      assert_equal name, theme.name
      Infotable::Themes::SLOTS.each { |slot| assert_kind_of String, theme[slot], "#{name}[#{slot}]" }
    end
  end

  test "default is the look InfoTable always had" do
    theme = Infotable::Themes.fetch(:default)

    assert_equal "px-6 py-4", theme[:cell_padding]
    assert_equal "px-6 py-3.5", theme[:header_padding]
    assert_equal "text-sm", theme[:text_size]
    assert_equal "bg-white rounded-xl shadow-sm border border-gray-200", theme[:container]
  end

  test "the three themes look different where it matters" do
    default, compact, comfortable = %i[default compact comfortable].map { Infotable::Themes.fetch(_1) }

    %i[cell_padding text_size th row].each do |slot|
      assert_equal 3, [ default[slot], compact[slot], comfortable[slot] ].uniq.size, "#{slot} should differ"
    end
    assert_match(/uppercase/, compact[:th])
    assert_match(/nth-child\(even_of_.infotable-row\)/, comfortable[:row], "comfortable has zebra rows, counting table rows only")
  end

  test "no theme uses dark: classes (the table is always light)" do
    Infotable::Themes.built_in.each_value do |theme|
      assert_no_match(/(\A|\s)dark:/, theme.classes.values.join(" "), theme.name.to_s)
    end
  end

  test "fetch takes a Symbol or a String and names the themes when it does not know one" do
    assert_equal :compact, Infotable::Themes.fetch("compact").name

    error = assert_raises(ArgumentError) { Infotable::Themes.fetch(:dense) }
    assert_match(/:dense/, error.message)
    assert_match(/default, compact, comfortable/, error.message)
  end

  test "register makes a theme from a base with some slots replaced" do
    brand = Infotable::Themes.register(:brand, base: :compact, th: "text-xs font-bold text-rose-700")

    assert_equal brand, Infotable::Themes.fetch(:brand)
    assert_equal :brand, brand.name
    assert_equal "text-xs font-bold text-rose-700", brand[:th]
    assert_equal Infotable::Themes.fetch(:compact)[:td], brand[:td]
    assert_includes Infotable::Themes.names, :brand
  end

  test "config.register_theme defaults to the default theme as base" do
    Infotable.configure { |config| config.register_theme :plain, row: "border-t border-gray-100" }

    plain = Infotable::Themes.fetch(:plain)
    assert_equal "border-t border-gray-100", plain[:row]
    assert_equal Infotable::Themes.fetch(:default)[:cell_padding], plain[:cell_padding]
  end

  test "a registered theme can be the base of another one" do
    Infotable::Themes.register(:brand, base: :comfortable, title: "text-3xl font-bold")
    Infotable::Themes.register(:brand_dense, base: :brand, cell_padding: "px-4 py-2")

    dense = Infotable::Themes.fetch(:brand_dense)
    assert_equal "text-3xl font-bold", dense[:title]
    assert_equal "px-4 py-2", dense[:cell_padding]
  end

  test "register rejects unknown slots, unknown bases and values that are not class strings" do
    assert_raises(ArgumentError) { Infotable::Themes.register(:bad, tbody: "bg-white") }
    assert_raises(ArgumentError) { Infotable::Themes.register(:bad, base: :nope) }
    assert_raises(ArgumentError) { Infotable::Themes.register(:bad, td: %w[text-sm]) }
    assert_raises(ArgumentError) { Infotable::Themes.fetch(:bad) }
  end

  test "registered themes are part of the configuration" do
    Infotable::Themes.register(:brand)
    Infotable.reset_configuration!

    assert_raises(ArgumentError) { Infotable::Themes.fetch(:brand) }
  end

  test "a theme must style every slot" do
    error = assert_raises(ArgumentError) { Infotable::Theme.new(name: :half, classes: { td: "text-sm" }) }
    assert_match(/missing/, error.message)
  end

  test "merge replaces slots and leaves the theme itself alone" do
    compact = Infotable::Themes.fetch(:compact)
    merged = compact.merge(td: "text-gray-900")

    assert_equal "text-gray-900", merged[:td]
    assert_equal compact[:th], merged[:th]
    assert_not_equal "text-gray-900", Infotable::Themes.fetch(:compact)[:td]
    assert_raises(ArgumentError) { compact.merge(cell: "p-1") }
  end
end
