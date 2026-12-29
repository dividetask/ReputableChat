# frozen_string_literal: true

require "digest"

module Ratings
  # Scores that rate one made-up account, a different one for each name: what
  # tells apart two attestations that are otherwise the same.
  def rating(name) = { Digest::SHA256.hexdigest(name) => { "reputation" => "0.5", "trust" => "0" } }
end
