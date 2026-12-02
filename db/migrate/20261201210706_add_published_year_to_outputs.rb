class AddPublishedYearToOutputs < ActiveRecord::Migration[8.1]
  def change
    add_column :outputs, :published_year, :integer
  end
end
