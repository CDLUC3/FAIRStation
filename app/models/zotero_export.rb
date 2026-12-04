class ZoteroExport < ApplicationRecord
  belongs_to :candidate_match
  attribute :item_key, default: -> { SecureRandom.alphanumeric(8, chars: "23456789ABCDEFGHIJKLMNPQRSTUVWXYZ".chars) }
  has_secure_token :token

  validates :status, inclusion: { in: %w[pending delivered failed] }
end
