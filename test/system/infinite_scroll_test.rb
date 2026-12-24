require "application_system_test_case"

class InfiniteScrollSystemTest < ApplicationSystemTestCase
  setup do
    author = Author.create!(name: "Writer", email: "writer@example.com")
    60.times { |i| Post.create!(author: author, title: "Post #{format('%02d', i)}", body: "Body", status: "published", category: "tech") }
    visit "/posts"
    wait_for_table("posts_table")
  end

  # Scrolls until the next page is in: a scroll made while the frame is about to be replaced
  # (right after a search) is lost, so it is repeated
  def scroll_until_rows(count)
    20.times do
      page.execute_script("document.querySelector('#posts_table_content .overflow-y-auto').scrollTop = 1e6")
      break if table_rows("posts_table") == count

      sleep 0.25
    end
  end

  # Visible column names of the header and of one body row, in on-screen order
  def visible_columns(selector)
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(#{selector.to_json}))
        .filter(cell => getComputedStyle(cell).display !== "none").map(cell => cell.dataset.columnName)
    JS
  end

  def last_row_cells = "turbo-frame#posts_table_content tbody tr:last-child td[data-column-name]"
  def header_cells = "turbo-frame#posts_table_content thead th[data-column-name]"

  def cell_style(name, property)
    page.evaluate_script("getComputedStyle(document.querySelector('#{last_row_cells}[data-column-name=\"#{name}\"]')).#{property}")
  end

  test "rows loaded by scrolling hide the hidden-by-default columns and keep the pinned ones sticky" do
    scroll_until_rows(60)

    assert_not_includes visible_columns(header_cells), "created_at"
    assert_equal visible_columns(header_cells), visible_columns(last_row_cells)
    assert_equal "sticky", cell_style("id", "position")
    assert_equal "sticky", cell_style("actions", "position")
  end

  test "rows loaded by scrolling follow the user's column order, visibility and widths" do
    order = page.evaluate_script("Array.from(document.querySelectorAll('#{header_cells}')).map(th => th.dataset.columnName)")
    order[1], order[2] = order[2], order[1]
    page.execute_script(<<~JS)
      localStorage.setItem("infotable_column_order_posts_table", JSON.stringify(#{order.to_json}))
      localStorage.setItem("infotable_columns_posts_table", JSON.stringify({ views_count: false }))
      localStorage.setItem("infotable_column_widths_posts_table", JSON.stringify({ title: 240 }))
    JS
    visit "/posts"
    wait_for_table("posts_table")
    scroll_until_rows(60)

    assert_not_includes visible_columns(header_cells), "views_count"
    assert_equal visible_columns(header_cells), visible_columns(last_row_cells)
    assert_equal "240px", cell_style("title", "width")
  end

  def header_box_state
    page.evaluate_script(<<~JS)
      (() => { const box = document.querySelector("thead input[data-infotable--table-target='selectAll']"); return [box.checked, box.indeterminate] })()
    JS
  end

  test "the header checkbox follows the loaded rows as pages are appended" do
    find("thead input[data-infotable--table-target='selectAll']").check
    assert_text "50 selected"
    assert_equal [ true, false ], header_box_state

    scroll_until_rows(60) # ten more rows, not ticked
    assert_equal [ false, true ], header_box_state

    # Reloading brings back the first 50 rows only, every one of them selected
    page.execute_script("document.getElementById('posts_table_content').reload()")
    assert_selector "turbo-frame#posts_table_content tbody tr", count: 50
    assert_equal [ true, false ], header_box_state

    first("turbo-frame#posts_table_content tbody input[type=checkbox]").uncheck
    assert_text "49 selected"
    assert_equal [ false, true ], header_box_state

    fill_in "search", with: "Post" # a new search clears the selection and reloads the rows
    assert_no_text "49 selected"
    assert_equal [ false, false ], header_box_state
  end

  test "scrolling loads the next page" do
    assert_equal 50, table_rows("posts_table")
    scroll_until_rows(60)
    assert_selector "turbo-frame#posts_table_content tbody tr", count: 60
  end

  test "scrolling still loads the next page after a search" do
    fill_in "search", with: "Post"
    assert_selector "turbo-frame#posts_table_content tbody tr", count: 50
    scroll_until_rows(60)
    assert_selector "turbo-frame#posts_table_content tbody tr", count: 60
  end
end
