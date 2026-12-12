class CreateDuplicatePersonPairs < ActiveRecord::Migration[8.1]
  def change
    create_table :duplicate_person_pairs do |t|
      t.references :person_a, null: false, type: :integer, foreign_key: { to_table: :people, on_delete: :cascade }
      t.references :person_b, null: false, type: :integer, foreign_key: { to_table: :people, on_delete: :cascade }
      t.integer :tier, null: false
      t.integer :status, null: false, default: 0
      t.references :reviewed_by, type: :integer, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :reviewed_at
      t.timestamps
    end

    add_index :duplicate_person_pairs, [:person_a_id, :person_b_id], unique: true
    add_index :duplicate_person_pairs, [:status, :tier]
    add_check_constraint :duplicate_person_pairs, "person_a_id < person_b_id", name: "duplicate_person_pairs_ordered"
  end
end
