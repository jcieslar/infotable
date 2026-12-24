require "test_helper"

class KeyboardWiringTest < ActionDispatch::IntegrationTest
  def wrapper(path, table)
    get path
    Nokogiri::HTML(response.body).at_css("[data-infotable--table-name-value='#{table}']")
  end

  def actions(node)
    node["data-action"].split
  end

  test "every table gets the keyboard controller, after the editor's keys when it edits" do
    users = wrapper("/users", "users_table")
    assert_includes users["data-controller"].split, "infotable--keyboard"
    assert_equal %w[keydown->infotable--keyboard#keydown focusin->infotable--keyboard#focusin infotable:row-updated->infotable--keyboard#reset], actions(users)
    assert_includes actions(users.at_css("turbo-frame#users_table_content")), "turbo:frame-load->infotable--keyboard#reset"

    editing = actions(wrapper("/editing", "editable_users_table"))
    # Stimulus runs one element's actions in order: the editor claims Enter/F2 on a cell first
    assert_operator editing.index("keydown->infotable--editor#keydown"), :<, editing.index("keydown->infotable--keyboard#keydown")
  end

  test "the search box advertises its / shortcut, in the header and in the rail's drawer" do
    assert_equal "/", wrapper("/users", "users_table").at_css("input[name=search]")["aria-keyshortcuts"]
    assert_equal "/", wrapper("/authors", "authors_table").at_css("input[name=search]")["aria-keyshortcuts"]
  end
end
