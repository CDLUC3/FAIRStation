require "digest"
require "securerandom"

class ApiClient < ApplicationRecord
  has_many :api_client_stations, dependent: :delete_all
  has_many :stations, through: :api_client_stations

  validates :name, presence: true, length: { maximum: 255 }
  validates :token_digest, format: { with: /\A[a-f0-9]{64}\z/ }, uniqueness: true
  validates :stations, presence: true, on: :create

  # Only the caller receives the secret. Neither the model nor the database retains it.
  def self.issue!(name:, stations:)
    token = generate_token
    client = create!(name:, stations:, token_digest: Digest::SHA256.hexdigest(token))
    [ client, token ]
  end

  def self.authenticate(token)
    return unless token&.match?(/\Afs_[A-Za-z0-9_-]{43}\z/)

    find_by(active: true, token_digest: Digest::SHA256.hexdigest(token))
  end

  def station_for!(source, reserve_id)
    stations.joins(:source_identifiers).find_by!(source_identifiers: source.merge(external_id: reserve_id))
  end

  def rotate_token!
    token = self.class.generate_token
    update!(token_digest: Digest::SHA256.hexdigest(token))
    token
  end

  def self.generate_token
    "fs_#{SecureRandom.urlsafe_base64(32)}"
  end
end
