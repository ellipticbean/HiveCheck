# frozen_string_literal: true

module HiveCheck
  Result = Struct.new(:roots, :albums, :track_count, :unsupported, :seconds, keyword_init: true) do
    def albums_with_issues
      albums.reject { |a| a.issues.empty? }
    end

    def issue_counts
      albums.flat_map { |a| a.issues.map(&:check) }.uniq.map do |check|
        [check, albums.count { |a| a.issues.any? { |i| i.check == check } }]
      end.sort_by { |check, n| [SEVERITY_RANK[check.severity], -n] }
    end
  end

  # Walks the music folders, reads every track and groups them into albums.
  class Scanner
    AUDIO = %w[mp3 flac m4a ogg oga opus wav wma].freeze
    OTHER_AUDIO = %w[aac aif aiff ape wv mpc dsf dff tta m4b mp4 mka alac].freeze
    IMAGES = %w[jpg jpeg png gif webp bmp].freeze
    SKIP_DIRS = ["$RECYCLE.BIN", "System Volume Information"].freeze

    def initialize(roots, min_art: 400, skip: [], progress: nil)
      @roots = roots
      @checker = Checker.new(min_art: min_art, skip: skip)
      @progress = progress
    end

    def run
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      folders, unsupported = collect_files
      total = folders.values.sum { |entry| entry[:audio].size }

      done = 0
      albums = []
      folders.sort_by { |folder, _| folder.downcase }.each do |folder, entry|
        next if entry[:audio].empty?

        tracks = entry[:audio].sort.map do |path|
          track = Track.read(path)
          done += 1
          @progress&.call(done, total)
          track
        end
        images = entry[:images].sort.filter_map { |path| folder_image(path) }

        folder_albums = tracks.group_by { |t| album_key(t) }.map { |_, group| Album.new(folder, group, images) }
        @checker.check_folder(folder_albums)
        albums.concat(folder_albums)
      end

      Result.new(
        roots: @roots,
        albums: albums,
        track_count: total,
        unsupported: unsupported,
        seconds: Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      )
    end

    private

    def collect_files
      folders = Hash.new { |h, k| h[k] = { audio: [], images: [] } }
      unsupported = Hash.new(0)
      @roots.each do |root|
        Find.find(root) do |path|
          name = File.basename(path)
          if File.directory?(path)
            Find.prune if path != root && (name.start_with?(".") || SKIP_DIRS.include?(name))
            next
          end

          ext = File.extname(name).delete_prefix(".").downcase
          if AUDIO.include?(ext)
            folders[File.dirname(path)][:audio] << path
          elsif IMAGES.include?(ext)
            folders[File.dirname(path)][:images] << path
          elsif OTHER_AUDIO.include?(ext)
            unsupported[ext] += 1
          end
        rescue Errno::EACCES, Errno::ENOENT, Errno::EPERM
          Find.prune
        end
      end
      [folders, unsupported]
    end

    # Tracks in one folder belong together unless their album tags really differ.
    def album_key(track)
      track.album.to_s.downcase
    end

    def folder_image(path)
      head = File.open(path, "rb") { |f| f.read(512 * 1024) }
      image = Image.from_data(head, source: path)
      image&.tap { |img| img.bytes = File.size(path) }
    rescue SystemCallError
      nil
    end
  end
end
