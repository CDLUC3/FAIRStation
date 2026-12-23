class ApiClientStation < ApplicationRecord
  belongs_to :api_client
  belongs_to :station

  validates :station_id, uniqueness: { scope: :api_client_id }
end
