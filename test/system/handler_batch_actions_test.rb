require "application_system_test_case"

# /moderation: batch actions the engine runs (handler:), one with an `if:`, one with a dialog, and a
# url: action with an `if:`
class HandlerBatchActionsTest < ApplicationSystemTestCase
  TABLE = "moderation_posts_table".freeze

  setup do
    @author = Author.create!(name: "Writer", email: "writer@example.com")
    @posts = 15.times.map { |i| Post.create!(author: @author, title: "Post #{format('%02d', i)}", status: i.even? ? "draft" : "published", category: "Technology", featured: false) }
    visit "/moderation"
    wait_for_table(TABLE)
  end

  teardown { Infotable.reset_configuration! }

  def box(post)
    find("turbo-frame##{TABLE}_content tbody input[value='#{post.id}']")
  end

  def select_all_matching
    find("thead input[data-infotable--table-target='selectAll']").check
    find("[data-infotable--table-target='selectAllMatching']").click
  end

  test "an action with fields asks for them in a dialog, then the engine runs it and the table reloads" do
    box(@posts[0]).check
    box(@posts[1]).check
    click_button "Move"

    within "dialog#moderation_posts_table_batch_move[open]" do
      assert_text "Move 2 posts to another category?"
      click_button "Move" # the category is required: the browser keeps the dialog open
    end
    assert_selector "dialog#moderation_posts_table_batch_move[open]"

    within "dialog#moderation_posts_table_batch_move" do
      select "Design", from: "Category"
      fill_in "Note", with: "Reorganised"
      click_button "Move"
    end

    assert_no_selector "dialog[open]"
    assert_selector "##{TABLE}_batch_flash [role=status]", text: "Moved 2 posts to Design"
    assert_selector "turbo-frame##{TABLE}_content tbody tr", text: "Design", count: 2
    assert_equal %w[Design Design Technology], @posts.first(3).map { _1.reload.category }
    assert_no_text "2 selected"
    assert(all("turbo-frame##{TABLE}_content tbody input[type=checkbox]").none?(&:checked?))
  end

  test "Cancel closes the dialog without running the action" do
    box(@posts[0]).check
    click_button "Move"
    within("dialog[open]") { click_button "Cancel" }

    assert_no_selector "dialog[open]"
    assert_text "1 selected"
    assert_equal "Technology", @posts[0].reload.category
  end

  test "an action with an if: says how many selected rows it applies to, and is disabled for none" do
    publish = "button[data-batch-name=publish]"
    box(@posts[1]).check # published
    assert_selector "#{publish}[disabled][title='Applies to none of the selected rows']"

    box(@posts[0]).check # a draft
    assert_selector "#{publish}:not([disabled])", text: "Publish 1 of 2", normalize_ws: true
    box(@posts[2]).check
    box(@posts[1]).uncheck
    assert_selector publish, exact_text: "Publish"

    box(@posts[1]).check
    click_button "Publish"
    assert_selector "##{TABLE}_batch_flash", text: "Publish: 2 rows 1 selected row was skipped: the action does not apply to it."
    assert_equal %w[published published published], @posts.first(3).map { _1.reload.status }
  end

  test "every matching row: the engine finds them itself, less the ones unticked" do
    select_all_matching
    assert_text "15 selected"
    box(@posts[3]).uncheck
    assert_text "14 selected"

    click_button "Feature"
    assert_selector "##{TABLE}_batch_flash", text: "Feature: 14 rows"
    assert_equal 14, Post.where(featured: true).count
    assert_not @posts[3].reload.featured
  end

  test "a url: action with an if: gets only the ids of the rows it applies to" do
    @posts[1].update!(status: "archived")
    visit "/moderation"
    wait_for_table(TABLE)

    box(@posts[0]).check
    box(@posts[1]).check
    assert_selector "button[data-batch-name=archive]", text: "Archive 1 of 2", normalize_ws: true
    click_button "Archive"

    assert_selector "#batch-result", exact_text: "PATCH ids=#{@posts[0].id}"
  end

  test "every matching row sends a url: action thousands of ids, past Rack's 4096 form fields" do
    now = Time.current
    Post.insert_all(Array.new(5000) { |i| { author_id: @author.id, title: "Bulk #{i}", status: "draft", created_at: now, updated_at: now } })
    visit "/moderation"
    wait_for_table(TABLE)

    select_all_matching
    assert_text "5015 selected"
    click_button "Archive"

    assert_selector "#batch-result", text: "(5015 ids)"
  end
end
