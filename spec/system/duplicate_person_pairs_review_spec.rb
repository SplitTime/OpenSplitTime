require "rails_helper"

RSpec.describe "review duplicate people", :js do
  let(:admin) { users(:admin_user) }
  let(:people_in_pair) { [people(:carmine_adams), people(:alfreda_cruickshank)].sort_by(&:id) }
  let(:person_a) { people_in_pair.first }
  let(:person_b) { people_in_pair.last }
  let!(:pair) { DuplicatePersonPair.create!(person_a: person_a, person_b: person_b, tier: :definitive) }

  before { login_as admin, scope: :user }

  scenario "An admin dismisses a pair" do
    visit admin_duplicate_person_pairs_path
    expect(page).to have_content(person_a.full_name)

    click_button(id: "dismiss_pair_#{pair.id}")

    expect(page).to have_no_css("#duplicate_person_pair_#{pair.id}")
    expect(pair.reload).to be_dismissed
  end

  scenario "An admin merges a pair, keeping the left person" do
    visit admin_duplicate_person_pairs_path

    page.accept_confirm do
      click_button(id: "keep_person_a_#{pair.id}")
    end

    expect(page).to have_content("was merged into")
    expect(page).to have_current_path(admin_duplicate_person_pairs_path)
    expect(Person.find_by(id: person_b.id)).to be_nil
    expect(page).to have_content("No likely duplicates are waiting for review.")
  end
end
