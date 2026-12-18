# frozen_string_literal: true

module HiveCheck
  VERSION = "1.0.0"

  # Paths are handled with forward slashes inside; show them the way the OS writes them.
  def self.display_path(path)
    Gem.win_platform? ? path.to_s.tr("/", "\\") : path.to_s
  end
end
