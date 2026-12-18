# frozen_string_literal: true

module HiveCheck
  Issue = Struct.new(:check, :message, :files, keyword_init: true) do
    def severity
      check.severity
    end
  end

  # The tracks of one album in one folder, plus any loose image files in that folder.
  class Album
    attr_reader :folder, :tracks, :folder_images, :issues

    def initialize(folder, tracks, folder_images)
      @folder = folder
      @tracks = tracks
      @folder_images = folder_images
      @issues = []
    end

    def readable_tracks
      tracks.reject(&:error)
    end

    def name
      return File.basename(folder) if readable_tracks.empty?

      most_common(readable_tracks.map(&:album)) || "(no album name)"
    end

    def artist
      return "Unreadable files" if readable_tracks.empty?

      album_artist = most_common(readable_tracks.map(&:albumartist))
      return album_artist if album_artist

      artists = readable_tracks.map(&:artist).compact.reject { |a| a.match?(Checker::PLACEHOLDER) }
      return "Various artists" if artists.map(&:downcase).uniq.size > 1

      artists.first || "(no artist)"
    end

    def add(check_id, message, files: [])
      check = CHECKS.fetch(check_id)
      @issues << Issue.new(check: check, message: message, files: files.map { |f| f.respond_to?(:path) ? f.path : f })
    end

    def worst_rank
      issues.map { |i| SEVERITY_RANK[i.severity] }.min || 99
    end

    def label
      "#{artist} - #{name}"
    end

    private

    # Most frequent value; on a tie, the one that appears first.
    def most_common(values)
      values = values.compact
      tally = values.tally
      values.uniq.max_by { |value| [tally[value], -values.index(value)] }
    end
  end
end
