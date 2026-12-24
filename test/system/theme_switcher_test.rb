require "application_system_test_case"

# /themes: SwitchableUsersTable has `theme_switcher`; the page starts it with `theme: :compact`
class ThemeSwitcherTest < ApplicationSystemTestCase
  TABLE = "switchable_users_table".freeze

  setup do
    create_users
    7.times { |i| User.create!(name: "Extra #{i}", email: "extra#{i}@example.com", status: "active") } # per_page 6: two pages
  end

  def section
    find("[data-theme-demo=#{TABLE}]")
  end

  def first_row_classes
    page.evaluate_script(%(document.querySelector("##{TABLE}_content tbody tr")?.className || "")).split
  end

  def assert_theme(name)
    theme = Infotable::Themes.fetch(name)
    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "rows not #{name}: #{first_row_classes.inspect}" unless (theme[:row].split - first_row_classes).empty?
    end
    assert_empty theme[:button].split - section.find("[data-infotable-slot=button]", match: :first)[:class].split, "#{name} toolbar button"
    assert_empty theme[:container].split - section.find("[data-infotable-slot=container]")[:class].split, "#{name} card"
  end

  def choose_density(label)
    section.find("button[data-action*='drawer#open']").click
    section.find("button[data-tab=columns]").click
    section.find("label", text: label).click
  end

  test "the user's choice re-renders the table, is remembered and survives a reload" do
    visit "/themes"
    wait_for_table(TABLE)
    assert_theme(:compact)

    choose_density("Comfortable")
    assert_theme(:comfortable)
    assert_equal "comfortable", page.evaluate_script(%(localStorage.getItem("infotable_theme_#{TABLE}")))
    assert_nil Rack::Utils.parse_nested_query(URI(current_url).query.to_s).dig(TABLE, "theme")

    # paging keeps it
    page.driver.browser.keyboard.type(:escape)
    assert_selector "[data-theme-demo=#{TABLE}] [data-drawer-side][aria-hidden=true]", visible: :all
    section.find("a[href*='page=2']", match: :first).click
    assert_selector "##{TABLE}_content [aria-current=page]", text: "2"
    assert_theme(:comfortable)

    visit current_url
    wait_for_table(TABLE)
    assert_theme(:comfortable)
    assert section.find("input[value=comfortable]", visible: :all).checked?
  end

  test "the frame is fetched once, already in the stored theme" do
    visit "/themes"
    page.execute_script(%(localStorage.setItem("infotable_theme_#{TABLE}", "default")))
    visit "/themes?reload=1"
    wait_for_table(TABLE)
    assert_theme(:default)

    requests = page.evaluate_script(%(performance.getEntriesByType("resource").map(e => e.name).filter(n => n.includes("/tables/#{TABLE}"))))
    assert_equal 1, requests.size, requests.inspect
    assert_includes requests.first, "theme=default"
  end

  test "a stored theme the table no longer offers is ignored" do
    visit "/themes"
    page.execute_script(%(localStorage.setItem("infotable_theme_#{TABLE}", "brand")))
    visit "/themes?reload=1"
    wait_for_table(TABLE)
    assert_theme(:compact)
  end
end
