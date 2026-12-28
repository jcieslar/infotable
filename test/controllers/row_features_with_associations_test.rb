require "test_helper"

# partial:, row_detail and live updates on an association: column, in rows with batch checkboxes
class RowFeaturesWithAssociationsTest < ActionDispatch::IntegrationTest
  setup do
    @amy = Author.create!(name: "Amy")
    @zed = Author.create!(name: "Zed")
    @draft = Post.create!(title: "A draft", status: "draft", author: @amy)
    @live = Post.create!(title: "B live", status: "published", author: @amy)
  end

  def doc = Nokogiri::HTML5("<table>#{response.body}</table>")
  def row(post) = doc.at_css("tr#post_#{post.id}")
  def author_cell(post) = row(post).at_css("[data-partial-cell=author]")
  def batch_actions(post) = row(post).at_css("input[type=checkbox][data-infotable--table-target=rowCheckbox]")&.[]("data-batch-actions")

  test "a page renders the association's label through the partial, the detail toggle and each row's batch actions" do
    get "/infotable/tables/authored_rows_table"

    assert_equal %("Amy"), author_cell(@draft).text
    assert_equal "/posts/#{@draft.id}", row(@draft).at_css("button[data-detail-url]")["data-detail-url"]
    assert_equal "publish", batch_actions(@draft)
    assert_equal "", batch_actions(@live)
  end

  test "a live-updated row is read again with its new association, partial and batch actions" do
    @draft.update!(author: @zed, status: "published")

    get "/infotable/tables/authored_rows_table/rows/#{@draft.id}"

    assert_response :success
    assert_equal %("Zed"), author_cell(@draft).text
    assert_equal "", batch_actions(@draft)
    assert row(@draft).at_css("button[data-detail-url]")
  end

  test "a row the query no longer has is a 404, so the page removes it" do
    @draft.update!(status: "hidden")
    get "/infotable/tables/authored_rows_table/rows/#{@draft.id}"
    assert_response :not_found
  end
end
