require "rails_helper"

RSpec.describe FindDuplicatePeopleJob do
  let(:person_1) { people(:carmine_adams) }
  let(:person_2) { people(:alfreda_cruickshank) }

  def reshape(person, **attributes)
    person.update_columns({ gender: 0, email: nil, phone: nil, birthdate: nil, state_code: "CO" }.merge(attributes))
  end

  context "when the scan finds a new pair" do
    before do
      reshape(person_1, first_name: "Gregory", last_name: "Testerson", email: "greg@example.com")
      reshape(person_2, first_name: "Greg", last_name: "Testerson", email: "greg@example.com")
    end

    it "emails a report with the pending counts and a link" do
      expect { described_class.perform_now }
        .to have_enqueued_mail(AdminMailer, :job_report)
        .with(described_class.name,
              a_string_including("1 new possible duplicate pair.", "Definitive: 1", "/admin/duplicate_person_pairs"))
    end
  end

  context "when the scan finds nothing new" do
    it "sends no mail" do
      described_class.perform_now

      expect { described_class.perform_now }.not_to have_enqueued_mail(AdminMailer, :job_report)
    end
  end
end
