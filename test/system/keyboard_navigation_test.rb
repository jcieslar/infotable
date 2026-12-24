require "application_system_test_case"

class KeyboardNavigationTest < ApplicationSystemTestCase
  USERS = "editable_users_table".freeze # /editing: checkboxes, row_link "#user-<id>", editable cells

  setup do
    @users = 12.times.map { |i| User.create!(name: "User #{format('%02d', i)}", email: "u#{i}@example.com", status: "active", age: 20 + i) }
  end

  def open_page
    visit "/editing"
    wait_for_table(USERS)
  end

  # [row id, column name ("" on the row itself)] of the focused element
  def focused
    page.evaluate_script(<<~JS)
      (() => {
        const el = document.activeElement
        if (el.tagName === "TR") return [el.id, ""]
        if (el.tagName === "TD") return [el.closest("tr").id, el.dataset.columnName]
        return [el.tagName, el.getAttribute("name")]
      })()
    JS
  end

  # Focus moves in event handlers (and the rail's drawer opens first): retry until it settles
  def assert_focused(expected)
    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "focused #{focused.inspect}, expected #{expected.inspect}" unless focused == expected
    end
    assert_equal expected, focused
  end

  def row_id(user) = "user_#{user.id}"

  def press(*keys)
    page.driver.browser.keyboard.type(*keys)
  end

  # Focus the row Tab reaches (the only one with tabindex 0), once the controller has picked it
  def focus_entry_row(table = USERS)
    page.document.synchronize do
      ok = page.evaluate_script(%((() => { const row = document.querySelector("##{table}_content tr.infotable-row[tabindex='0']"); row?.focus(); return document.activeElement === row && !!row })()))
      raise Capybara::ExpectationNotMet, "no focusable row yet" unless ok
    end
  end

  def tab_stops
    page.evaluate_script(%(Array.from(document.querySelectorAll("##{USERS}_content tr.infotable-row")).filter(r => r.tabIndex === 0).map(r => r.id)))
  end

  test "one row is in the tab order; arrows, Home, End and PageDown move between rows" do
    open_page
    focus_entry_row
    assert_equal [ row_id(@users[0]) ], tab_stops
    assert_focused([ row_id(@users[0]), "" ])

    press(:down)
    assert_focused([ row_id(@users[1]), "" ])
    press(:down, :down, :up)
    assert_focused([ row_id(@users[2]), "" ])
    press(:end)
    assert_focused([ row_id(@users[9]), "" ]) # per_page 10
    press(:home)
    assert_focused([ row_id(@users[0]), "" ])
    press(:page_down)
    assert_operator focused.first.delete_prefix("user_").to_i, :>, @users[1].id

    # the row that had focus is the one Tab comes back to
    assert_equal [ focused.first ], tab_stops
  end

  test "Space ticks the row's checkbox, Enter follows the row link" do
    open_page
    focus_entry_row
    press(:down)

    checkbox = find("tr##{row_id(@users[1])} input[type=checkbox]")
    press(:space)
    assert_predicate checkbox, :checked?
    press(:space)
    assert_not_predicate checkbox, :checked?
    assert_focused([ row_id(@users[1]), "" ])

    press(:enter)
    Timeout.timeout(5) { sleep 0.05 until URI(current_url).fragment == "user-#{@users[1].id}" }
  end

  test "Right enters the editable cells; Enter there edits (the editor's key), Escape goes back to the row" do
    open_page
    focus_entry_row

    press(:right)
    assert_focused([ row_id(@users[0]), "name" ])
    press(:right)
    assert_focused([ row_id(@users[0]), "email" ])
    press(:down)
    assert_focused([ row_id(@users[1]), "email" ])
    press(:left, :left)
    assert_focused([ row_id(@users[1]), "" ])

    press(:right, :enter)
    input = find("##{USERS}_inline_editor input[name='row[name]']")
    input.send_keys([ :command, "a" ], "Renamed", :enter)
    assert_selector "tr##{row_id(@users[1])} td[data-column-name=name]", text: "Renamed"
    assert_focused([ row_id(@users[1]), "name" ])

    press(:escape)
    assert_focused([ row_id(@users[1]), "" ])
    press(:down) # the replaced row is still the current one
    assert_focused([ row_id(@users[2]), "" ])
  end

  test "/ jumps to the search box from a row, Escape there goes back to the row" do
    open_page
    focus_entry_row
    press(:down, :down, :down)

    press("/")
    assert_focused([ "INPUT", "search" ])
    assert_equal "", find("input[name=search]").value

    press(:escape)
    assert_focused([ row_id(@users[3]), "" ])
  end

  test "/ opens the drawer and focuses its search box with toolbar :rail" do
    Author.create!(name: "Ann")
    visit "/authors"
    wait_for_table("authors_table")
    focus_entry_row("authors_table")

    press("/")
    assert_focused([ "INPUT", "search" ])
  end
end
