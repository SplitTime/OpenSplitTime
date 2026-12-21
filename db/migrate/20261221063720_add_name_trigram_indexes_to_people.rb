class AddNameTrigramIndexesToPeople < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def change
    add_index :people, :first_name, using: :gin, opclass: :gin_trgm_ops,
                                    name: "index_people_on_first_name_trigram", algorithm: :concurrently
    add_index :people, :last_name, using: :gin, opclass: :gin_trgm_ops,
                                   name: "index_people_on_last_name_trigram", algorithm: :concurrently
    add_index :people, "regexp_replace((first_name || last_name), '[^a-zA-Z0-9]+', '', 'g') gin_trgm_ops",
              using: :gin, name: "index_people_on_normalized_full_name_trigram", algorithm: :concurrently
  end
end
