require "test_helper"

class AssociationFilterTest < ActionView::TestCase
  include Infotable::TablesHelper

  setup do
    Infotable.reset_configuration!
    @zed = Author.create!(name: "Zed")
    @amy = Author.create!(name: "Amy")
    @nobody = Author.create!(name: "Nobody") # wrote nothing
    Post.create!(author: @zed, title: "one")
    Post.create!(author: @amy, title: "two")
    @table = build_table(Post) { column :author, association: true, filterable: true }
  end

  teardown { Infotable.reset_configuration! }

  def column(table = @table) = table.columns.first

  test "the options are the associated records the table's rows point at, by label" do
    assert_equal [ [ [ "Amy", @amy.id ], [ "Zed", @zed.id ] ], 2 ], infotable_filter_options(@table, column)
  end

  test "the options follow the table's query, so another account's records are not listed" do
    table = build_table(Post) do
      query { |controller| Post.where(title: controller.params[:title]) }
      column :author, association: true, filterable: true
    end
    params[:title] = "one"

    assert_equal [ [ [ "Zed", @zed.id ] ], 1 ], infotable_filter_options(table, column(table))
  end

  test "a large associated table is cut at the limit without counting it" do
    Infotable.configuration.max_filter_options = 1
    assert_equal [ [ [ "Amy", @amy.id ] ], nil ], infotable_filter_options(@table, column)

    html = render(partial: "infotable/tables/filters/select", locals: { column: column, table_name: "t", table_class: @table })
    assert_includes Nokogiri::HTML.fragment(html).at_css("[data-filter-options-truncated]").text, "Showing the first 1 options"
  end

  test "filter_options given on the column replace the association's" do
    table = build_table(Post) { column :author, association: true, filterable: true, filter_options: [ [ "Only Zed", 1 ] ] }
    assert_equal [ [ [ "Only Zed", 1 ] ], 1 ], infotable_filter_options(table, column(table))
  end

  test "chips name the chosen records, only those in the table's rows" do
    chips = ->(ids) { infotable_active_filters(@table, { "author" => { "value" => ids } }).map { _1[:text] } }

    assert_equal [ "Amy, Zed" ], chips.([ @amy.id.to_s, @zed.id.to_s ])
    assert_equal [ @nobody.id.to_s ], chips.([ @nobody.id.to_s ])
    assert_equal [ "abc" ], chips.([ "abc" ])
  end
end
