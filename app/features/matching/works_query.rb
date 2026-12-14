module Matching::WorksQuery
  def self.author(name, query)
    { nested: { path: "authors", query: query, _name: name }.compact }
  end

  def self.text_phrase(name, phrase)
    { multi_match: { query: phrase, fields: %w[title abstract_text], type: "phrase", _name: name }.compact }
  end
end
