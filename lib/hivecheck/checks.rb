# frozen_string_literal: true

module HiveCheck
  SEVERITY_RANK = { error: 0, warning: 1, info: 2 }.freeze
  SEVERITY_LABEL = { error: "Problem", warning: "Worth fixing", info: "Heads-up" }.freeze

  Check = Struct.new(:id, :severity, :title, :fix, keyword_init: true)

  CHECKS = [
    Check.new(id: :unreadable, severity: :error, title: "File can't be read",
      fix: "The file may be damaged, or its extension doesn't match what's inside. Try playing it in MusicBee and replace it if it won't play."),
    Check.new(id: :no_art, severity: :error, title: "No album art",
      fix: "Add a cover in MusicBee's tag editor (the artwork section), or let MusicBee's Auto-Tag by Album look one up. A cover.jpg or folder.jpg saved in the album's folder works too."),
    Check.new(id: :missing_title, severity: :error, title: "Missing title",
      fix: "Fill in the title in MusicBee's tag editor, or use Auto-Tag by Album to fetch the whole album's tags."),
    Check.new(id: :missing_artist, severity: :error, title: "Missing artist",
      fix: "Fill in the artist in MusicBee's tag editor, or use Auto-Tag by Album."),
    Check.new(id: :partial_art, severity: :warning, title: "Art missing on some tracks",
      fix: "Select all of the album's tracks in the tag editor and give them the same cover, or save a cover.jpg in the folder."),
    Check.new(id: :small_art, severity: :warning, title: "Low-resolution art",
      fix: "Replace it with a bigger image. 500px or more looks sharp in MusicBee and on Discord."),
    Check.new(id: :missing_album, severity: :warning, title: "Missing album name",
      fix: "Give these tracks an album name, or MusicBee files them under an empty album."),
    Check.new(id: :placeholder, severity: :warning, title: "Placeholder tags",
      fix: "Tags like \"Unknown Artist\" or \"Track 01\" usually come from a CD rip that didn't look the album up. Auto-Tag by Album can fix the whole album at once."),
    Check.new(id: :filename_title, severity: :warning, title: "Title looks like a file name",
      fix: "The title still has a track number, underscores or a file extension in it. Clean it up in the tag editor or with Auto-Tag."),
    Check.new(id: :album_artist, severity: :warning, title: "Album artist problems",
      fix: "Give every track of the album the same Album Artist (\"Various Artists\" for compilations). MusicBee groups albums by album artist, so a mismatch can show one album as several."),
    Check.new(id: :album_name_mismatch, severity: :warning, title: "Album name spelled differently",
      fix: "Make the Album tag exactly the same on every track, or MusicBee may list them as separate albums."),
    Check.new(id: :year_mismatch, severity: :warning, title: "Year differs between tracks",
      fix: "Usually the album's release year goes on every track, so it sorts as one album."),
    Check.new(id: :track_numbers, severity: :warning, title: "Track number problems",
      fix: "Fix missing or duplicate track and disc numbers so the album plays in the right order."),
    Check.new(id: :mixed_art, severity: :info, title: "Different covers in one album",
      fix: "Fine for deluxe editions or singles collections. If it's one album, giving every track the same cover keeps it consistent."),
    Check.new(id: :missing_tracks, severity: :info, title: "Gaps in track numbers",
      fix: "The album might be incomplete. Ignore this if you only kept some of the songs."),
    Check.new(id: :whitespace, severity: :info, title: "Extra spaces in tags",
      fix: "Spaces at the start or end, or double spaces, can make \"Artist\" and \"Artist \" look like two different artists."),
    Check.new(id: :no_year, severity: :info, title: "No year",
      fix: "Optional, but a year helps sorting and smart playlists."),
    Check.new(id: :no_genre, severity: :info, title: "No genre",
      fix: "Optional, but genres make browsing and smart playlists work better."),
  ].to_h { |check| [check.id, check] }.freeze

  # Runs every check on an album and stores the issues on it.
  class Checker
    PLACEHOLDER = /\A(?:unknown(?: artist| album| title)?|<unknown>|\[unknown\]|(?:audio\s*)?track\s*\d{1,3}|untitled album|new album)\z/i
    FILENAME_TITLE = [
      /\.(?:mp3|flac|m4a|ogg|opus|wav|wma|aac|ape)\z/i, # extension left in
      /\A\d{1,3}\s*[-_.)]\s+\S/,                          # "01 - Song", "01. Song"
      /\A\d{1,3}_\S/,                                     # "01_Song"
      /\A[^\s_]+(?:_[^\s_]+){2,}\z/,                      # "my_song_name"
    ].freeze
    FEAT = /\s+(?:feat\.?|ft\.?|featuring)\s+/i

    def initialize(min_art: 400, skip: [])
      @min_art = min_art
      @skip = skip
    end

    def check_folder(albums)
      albums.each { |album| check_album(album) }
      check_album_names_across(albums)
      albums.each { |album| album.issues.reject! { |issue| @skip.include?(issue.check.id) } }
    end

    def check_album(album)
      album.tracks.select(&:error).each do |track|
        album.add(:unreadable, "#{track.file_name}: #{track.error}")
      end

      tracks = album.readable_tracks
      return if tracks.empty?

      check_missing(album, tracks)
      check_values(album, tracks)
      check_art(album, tracks)
      check_album_artist(album, tracks)
      check_album_name(album, tracks)
      check_years(album, tracks)
      check_numbers(album, tracks)
      album.add(:no_genre, "No genre on any track") if tracks.all? { |t| t.genre.nil? }
    end

    private

    def check_missing(album, tracks)
      { title: :missing_title, artist: :missing_artist, album: :missing_album }.each do |field, check_id|
        missing = tracks.select { |t| t.public_send(field).nil? }
        next if missing.empty?

        album.add(check_id, "#{count(missing.size, tracks.size)} no #{field}", files: missing)
      end
    end

    def check_values(album, tracks)
      placeholders = tracks.select { |t| %i[title artist album albumartist].any? { |f| t.public_send(f)&.match?(PLACEHOLDER) } }
      unless placeholders.empty?
        values = placeholders.flat_map { |t| %i[title artist album albumartist].map { |f| t.public_send(f) } }
          .compact.select { |v| v.match?(PLACEHOLDER) }.uniq.first(3)
        album.add(:placeholder, "#{count(placeholders.size, tracks.size)} placeholder tags like #{values.map { |v| "\"#{v}\"" }.join(", ")}", files: placeholders)
      end

      filenames = tracks.select { |t| t.title && FILENAME_TITLE.any? { |re| t.title.match?(re) } }
      unless filenames.empty?
        album.add(:filename_title, "#{count(filenames.size, tracks.size)} titles like \"#{filenames.first.title}\"", files: filenames)
      end

      spaced = tracks.select do |t|
        Track::TEXT_FIELDS.any? { |f| (v = t.raw[f]) && !v.strip.empty? && (v != v.strip || v.strip.include?("  ")) }
      end
      album.add(:whitespace, "#{count(spaced.size, tracks.size)} extra spaces in a tag", files: spaced) unless spaced.empty?
    end

    def check_art(album, tracks)
      embedded = tracks.select(&:cover)
      folder_art = album.folder_images
      if embedded.empty? && folder_art.empty?
        album.add(:no_art, "No cover embedded in the tracks and no image file in the folder")
        return
      end

      if folder_art.empty? && embedded.size < tracks.size
        album.add(:partial_art, "Cover embedded in only #{embedded.size} of #{tracks.size} tracks", files: tracks - embedded)
      end

      covers = embedded.map(&:cover)
      distinct = covers.map(&:digest).uniq.size
      if distinct > 1
        album.add(:mixed_art, "#{distinct} different covers are embedded across #{embedded.size} tracks", files: embedded)
      end

      best = (covers + folder_art).select(&:known_size?).max_by(&:shortest_side)
      return unless best && best.shortest_side < @min_art

      where = best.source == :embedded ? "embedded" : "in the folder as #{File.basename(best.source.to_s)}"
      album.add(:small_art, "Biggest cover is only #{best.size_label} (#{where})")
    end

    def check_album_artist(album, tracks)
      album_artists = tracks.map(&:albumartist).compact
      distinct = album_artists.map(&:downcase).uniq
      artists = tracks.map(&:artist).compact.reject { |a| a.match?(PLACEHOLDER) }
        .map { |a| a.split(FEAT).first.split(";").first.strip.downcase }.uniq

      if distinct.size > 1
        names = album_artists.uniq { |a| a.downcase }.first(3).map { |a| "\"#{a}\"" }.join(", ")
        album.add(:album_artist, "Album artist differs between tracks: #{names}")
      elsif album_artists.empty? && artists.size > 1 && tracks.size > 1
        album.add(:album_artist, "Tracks have #{artists.size} different artists but no album artist, so MusicBee may split this album up")
      elsif album_artists.any? && album_artists.size < tracks.size
        missing = tracks.select { |t| t.albumartist.nil? }
        album.add(:album_artist, "Album artist missing on #{count(missing.size, tracks.size, verb: false)}", files: missing)
      end
    end

    def check_album_name(album, tracks)
      variants = tracks.map(&:album).compact.uniq
      return if variants.size < 2

      album.add(:album_name_mismatch, "Tracks use #{variants.first(3).map { |v| "\"#{v}\"" }.join(" and ")}")
    end

    # Different album tags in one folder that are almost the same, e.g. "Kid A" and "Kid A (Disc 2)".
    def check_album_names_across(albums)
      named = albums.select { |a| a.readable_tracks.any?(&:album) }
      named.combination(2).each do |a, b|
        next unless a.artist.casecmp?(b.artist) && similar_names?(a.name, b.name)

        message = "This folder also has tracks tagged \"%s\""
        a.add(:album_name_mismatch, format(message, b.name))
        b.add(:album_name_mismatch, format(message, a.name))
      end
    end

    def similar_names?(first, second)
      a = loose(first)
      b = loose(second)
      return false if a.empty? || b.empty?
      return true if a == b

      # "Kid A" and "Kid A (Disc 2)", but not "Led Zeppelin III" and "IV" or "VeggieTunes" and "VeggieTunes 2"
      short, long = [a, b].sort_by(&:length)
      long.start_with?(short) && long.delete_prefix(short).match?(/\A(?:disc|disk|cd)\d{1,2}\z/)
    end

    def loose(name)
      name.to_s.downcase.gsub(/[^\p{Alnum}]/, "")
    end

    def check_years(album, tracks)
      years = tracks.map(&:year).compact.uniq.sort
      if years.size > 1
        album.add(:year_mismatch, "Tracks are tagged with #{years.first(4).join(", ")}")
      elsif years.empty?
        album.add(:no_year, "No year on any track")
      end
    end

    def check_numbers(album, tracks)
      return if tracks.size < 2

      unnumbered = tracks.select { |t| t.track.nil? }
      unless unnumbered.empty?
        album.add(:track_numbers, "#{count(unnumbered.size, tracks.size)} no track number", files: unnumbered)
      end

      discs = tracks.group_by { |t| t.disc || 1 }
      if discs.size > 1 && tracks.any? { |t| t.disc.nil? }
        no_disc = tracks.select { |t| t.disc.nil? }
        album.add(:track_numbers, "The album has several discs, but #{count(no_disc.size, tracks.size)} no disc number", files: no_disc)
      end

      discs.sort.each do |disc, disc_tracks|
        on_disc = discs.size > 1 ? " on disc #{disc}" : ""
        numbers = disc_tracks.map(&:track).compact
        duplicates = numbers.tally.select { |_, n| n > 1 }.keys.sort
        unless duplicates.empty?
          files = disc_tracks.select { |t| duplicates.include?(t.track) }
          listed = duplicates.size == 1 ? "Track #{duplicates.first}" : "Tracks #{duplicates.join(", ")}"
          verb = duplicates.size == 1 ? "is" : "are each"
          hint = tracks.none?(&:disc) && duplicates.size > 1 ? ". If it's a multi-disc album, the disc numbers are missing" : ""
          album.add(:track_numbers, "#{listed}#{on_disc} #{verb} used by more than one song#{hint}", files: files)
        end
        next if numbers.empty?

        highest = [numbers.max, disc_tracks.map(&:track_total).compact.max.to_i].max
        next if highest > 99

        gaps = (1..highest).to_a - numbers
        # keeping a few favourites from an album is normal; only flag albums that are mostly there
        next if gaps.empty? || numbers.uniq.size < highest * 0.6

        detail = gaps.size <= 6 ? "Missing track#{"s" if gaps.size > 1} #{gaps.join(", ")}" : "Only #{numbers.uniq.size} of #{highest} tracks"
        album.add(:missing_tracks, "#{detail}#{on_disc}")
      end
    end

    def count(part, whole, verb: true)
      phrase = if whole == 1
        "The track"
      elsif part == whole
        "All #{whole} tracks"
      else
        "#{part} of #{whole} tracks"
      end
      verb ? "#{phrase} #{part == 1 ? "has" : "have"}" : phrase
    end
  end
end
