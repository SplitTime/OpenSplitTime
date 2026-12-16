require "rails_helper"

RSpec.describe DuplicatePeople::EffortComparison do
  subject(:comparison) { described_class.new(Effort.where(id: ids).includes(event: :event_group)) }

  let(:effort_2014) { efforts(:hardrock_2014_rachelle_eichmann) }
  let(:effort_2015) { efforts(:hardrock_2015_rachelle_eichmann) }
  let(:effort_2016) { efforts(:hardrock_2016_brinda_fisher) }
  let(:ids) { [effort_2014.id, effort_2015.id, effort_2016.id] }

  before do
    effort_2016.update_columns(first_name: "Rachelle", last_name: "Eichmann", gender: :female, age: 24)
    effort_2014.update_columns(email: "rachelle.runs@trailmail.net", phone: nil, birthdate: nil)
    effort_2015.update_columns(email: "rachelle.runs@trailmail.net", phone: "(720) 418-2296", birthdate: nil)
    effort_2016.update_columns(email: nil, phone: "7204182296", birthdate: nil)
  end

  it "groups efforts joined through one another by a matching detail" do
    expect(comparison.groups.map(&:sort)).to eq([ids.sort])
  end

  it "compares phones as the evidence does, whatever their formatting" do
    pair = comparison.pairs.find { |candidate| candidate[:effort_ids].sort == [effort_2015.id, effort_2016.id].sort }

    expect(pair).to include(phone: "same", email: nil, matches: [:phone], conflicts: [])
  end

  it "doesn't count a contact that many person records hold as a match" do
    stub_const("DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT", 0)
    people(:rachelle_eichmann).update_columns(email: "rachelle.runs@trailmail.net")

    expect(comparison.statuses(effort_2014.id)).to include(email: "shared")
    expect(comparison.groups.map(&:sort)).to contain_exactly([effort_2014.id], [effort_2015.id, effort_2016.id].sort)
  end

  it "keeps only the pairs that include a focus effort" do
    expect(comparison.pairs([effort_2016.id]).pluck(:effort_ids)).to all(include(effort_2016.id))
    expect(comparison.pairs([effort_2016.id]).size).to eq(2)
  end
end
