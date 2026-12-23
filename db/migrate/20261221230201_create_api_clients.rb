class CreateApiClients < ActiveRecord::Migration[8.1]
  def change
    create_table :api_clients do |t|
      t.string :name, null: false
      t.string :token_digest, limit: 64, null: false, index: { unique: true }
      t.boolean :active, null: false, default: true
      t.timestamps
    end

    create_grants
  end

  private

  def create_grants
    create_table :api_client_stations do |t|
      t.references :api_client, null: false, foreign_key: true, index: false
      t.references :station, null: false, foreign_key: true
      t.index [ :api_client_id, :station_id ], unique: true
      t.timestamps
    end
  end
end
