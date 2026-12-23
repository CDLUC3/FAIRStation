class CreateApiClients < ActiveRecord::Migration[8.1]
  def change
    create_table :api_clients do |t|
      t.string :name, null: false
      t.string :source_instance, limit: 128, null: false
      t.string :token_digest, limit: 64, null: false, index: { unique: true }
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end
end
