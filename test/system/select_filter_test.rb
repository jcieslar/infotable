require "application_system_test_case"

class SelectFilterTest < ApplicationSystemTestCase
  setup do
    { "Ann" => "PL", "Ben" => "DE", "Cy" => "FR", "Dee" => nil }.each_with_index do |(name, country), i|
      Author.create!(name: name, country: country, email: "a#{i}@example.com", created_at: i.days.ago)
    end
  end

  def names(count)
    page.document.synchronize do
      list = all("turbo-frame#authors_table_content tbody tr td strong").map(&:text)
      raise Capybara::ExpectationNotMet, "expected #{count} rows, got #{list.inspect}" unless list.size == count

      list.sort
    end
  end

  def country_select = find("select[name='filters[country][value][]']")

  test "a link from before the operator restores the multi-select and keeps it on the next change" do
    visit "/authors?authors_table[filters][country][]=PL&authors_table[filters][country][]=DE"
    wait_for_table("authors_table")

    assert_equal %w[Ann Ben], names(2)
    find("button[data-action*='infotable--drawer#toggleFilters']").click
    assert_equal %w[DE PL], country_select.all("option").select(&:selected?).map(&:value).sort

    find("select[name='filters[country][op]']").select("Is not")
    assert_selector "[data-active-filter='country']", text: "Is not DE, PL"
    assert_equal %w[Cy Dee], names(2)
  end
end
