class AddEvidenceAtReviewToDuplicatePersonPairs < ActiveRecord::Migration[8.1]
  def change
    add_column :duplicate_person_pairs, :evidence_at_review, :jsonb
  end
end
