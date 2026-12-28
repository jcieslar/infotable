require "test_helper"

class SelectFilterRenderTest < ActionView::TestCase
  include Infotable::TablesHelper

  def drawer_field(**options)
    table = build_table { column :status, filterable: true, filter_type: :select, filter_options: %w[active pending], **options }
    Nokogiri::HTML.fragment(render(partial: "infotable/tables/filters/select", locals: { column: table.columns.first, table_name: "t", table_class: table }))
  end

  test "a select filter picks is or is not before its options" do
    doc = drawer_field
    op = doc.at_css("select[name='filters[status][op]']")

    assert_equal [ "", "not_in" ], op.css("option").map { _1["value"] }
    assert_equal [ "Is", "Is not" ], op.css("option").map(&:text)
    assert_equal [ "", "active", "pending" ], doc.css("select[name='filters[status][value]'] option").map { _1["value"] }
  end

  test "a multi-select sends its values next to the operator" do
    doc = drawer_field(filter_multi_select: true)

    assert doc.at_css("select[name='filters[status][op]']")
    assert doc.at_css("select[name='filters[status][value][]'][multiple]")
    assert_nil doc.at_css("select[name='filters[status][]']")
  end
end
