# frozen_string_literal: true

# Run with: ruby test/hivecheck_test.rb
require "minitest/autorun"
require "tmpdir"
require_relative "../lib/hivecheck"

FIXTURES = File.expand_path("fixtures", __dir__)
LIBRARY = File.join(FIXTURES, "library")

class ImageInfoTest < Minitest::Test
  %w[jpg png gif bmp webp].each do |ext|
    define_method("test_reads_#{ext}_size") do
      data = File.binread(File.join(FIXTURES, "images", "sample.#{ext}"))
      assert_equal [321, 123], HiveCheck::ImageInfo.dimensions(data)
    end
  end

  def test_reads_lossless_webp_size
    data = File.binread(File.join(FIXTURES, "images", "lossless.webp"))
    assert_equal [321, 123], HiveCheck::ImageInfo.dimensions(data)
  end

  def test_unknown_data_gives_nil
    assert_nil HiveCheck::ImageInfo.dimensions("not an image at all, just text....")
    assert_nil HiveCheck::ImageInfo.dimensions(nil)
  end
end

class TrackTest < Minitest::Test
  def test_reads_mp3_tags_and_cover
    track = HiveCheck::Track.read(File.join(LIBRARY, "Good Artist/Perfect Album/01 Opening.mp3"))
    assert_nil track.error
    assert_equal ["Opening", "Good Artist", "Perfect Album", "Good Artist"], [track.title, track.artist, track.album, track.albumartist]
    assert_equal [1, 3, "2020"], [track.track, track.track_total, track.year]
    assert_equal [600, 600], [track.cover.width, track.cover.height]
  end

  def test_reads_cover_art_inside_opus_and_vorbis_comments
    opus = HiveCheck::Track.read(File.join(LIBRARY, "Ogg Album/Opus Songs/01 First.opus"))
    vorbis = HiveCheck::Track.read(File.join(LIBRARY, "Ogg Album/Vorbis Single/Single.ogg"))
    assert_equal 700, opus.cover&.width
    assert_equal 800, vorbis.cover&.width
    assert_equal 2, opus.track_total
  end

  def test_reads_flac_track_total
    track = HiveCheck::Track.read(File.join(LIBRARY, "Radiohead/In Rainbows/01 15 Step.flac"))
    assert_equal 5, track.track_total
  end

  def test_keeps_raw_values_for_whitespace_check
    track = HiveCheck::Track.read(File.join(LIBRARY, "Messy/Unsorted Rip/a.m4a"))
    assert_includes track.raw[:artist], "The  Band" # double space kept (the M4A reader trims the end)
    assert_equal "The Band", track.artist
    assert_equal 400, track.cover.width
  end

  def test_broken_files_are_errors
    assert_match(/empty/i, HiveCheck::Track.read(File.join(LIBRARY, "Broken/empty.mp3")).error)
    assert_match(/valid audio/i, HiveCheck::Track.read(File.join(LIBRARY, "Broken/garbage.flac")).error)
  end
end

class ScanTest < Minitest::Test
  def setup
    @result = HiveCheck::Scanner.new([LIBRARY]).run
  end

  def album(name)
    @result.albums.find { |a| a.name == name } || flunk("no album #{name}")
  end

  def checks(name)
    album(name).issues.map { |i| i.check.id }.sort
  end

  def test_counts
    assert_equal 25, @result.track_count
    assert_equal({ "ape" => 1 }, @result.unsupported)
  end

  def test_clean_albums_have_no_issues
    assert_empty checks("Perfect Album")
    assert_empty checks("Opus Songs")
    assert_empty checks("Vorbis Single")
  end

  def test_folder_art_counts_but_small_art_is_flagged
    # 2 of 5 tracks: kept favourites, so no "gaps" heads-up
    assert_equal %i[small_art track_numbers], checks("In Rainbows")
    assert_match(/300x300 \(in the folder as cover.jpg\)/, album("In Rainbows").issues.find { |i| i.check.id == :small_art }.message)
  end

  def test_compilation
    assert_equal %i[album_artist no_art year_mismatch], checks("Now 100")
    assert_equal "Various artists", album("Now 100").artist
  end

  def test_messy_rip
    # its 400x400 cover is fine at the default threshold
    assert_equal %i[filename_title no_genre no_year partial_art placeholder track_numbers whitespace], checks("Unsorted Rip")
    assert_equal "The Band", album("Unsorted Rip").artist
  end

  def test_album_name_variants
    assert_equal %i[album_name_mismatch album_name_mismatch mixed_art], checks("Kid A")
    assert_equal %i[album_name_mismatch], checks("Kid A (Disc 2)")
  end

  def test_multi_disc
    messages = album("Double Album").issues.map(&:message)
    assert_includes messages, "The album has several discs, but 1 of 4 tracks has no disc number"
    assert_includes messages, "Track 2 on disc 1 is used by more than one song"
  end

  def test_missing_tags_and_unreadable_files
    assert_equal %i[missing_artist missing_title], checks("No Tags")
    broken = album("Broken")
    assert_equal "Unreadable files", broken.artist
    assert_equal %i[unreadable unreadable], broken.issues.map { |i| i.check.id }
  end

  def test_skip_option
    result = HiveCheck::Scanner.new([LIBRARY], skip: %i[no_year no_genre]).run
    ids = result.albums.flat_map { |a| a.issues.map { |i| i.check.id } }
    refute_includes ids, :no_year
    refute_includes ids, :no_genre
  end

  def test_min_art_option
    result = HiveCheck::Scanner.new([LIBRARY], min_art: 200).run
    refute(result.albums.any? { |a| a.issues.any? { |i| i.check.id == :small_art } })
    strict = HiveCheck::Scanner.new([LIBRARY], min_art: 500).run
    assert(strict.albums.find { |a| a.name == "Unsorted Rip" }.issues.any? { |i| i.check.id == :small_art })
  end
end

# Rules tuned on a real 2,000-track library, using made-up tracks
class CheckerRulesTest < Minitest::Test
  def track(path, **tags)
    t = HiveCheck::Track.new(path)
    { artist: "Band", albumartist: "Band", album: "Album", title: File.basename(path), year: "2000", genre: "Rock" }.merge(tags).each do |key, value|
      t.instance_variable_set("@#{key}", value)
      t.raw[key] = value if HiveCheck::Track::TEXT_FIELDS.include?(key)
    end
    t.instance_variable_set(:@images, [HiveCheck::Image.new(width: 600, height: 600, digest: "same", type: :cover_front, source: :embedded)])
    t
  end

  def check(*tracks)
    albums = tracks.group_by { |t| t.album.to_s.downcase }.map { |_, group| HiveCheck::Album.new("/music/x", group, []) }
    HiveCheck::Checker.new.check_folder(albums)
    albums.flat_map { |a| a.issues.map { |i| [i.check.id, i.message] } }
  end

  def test_a_few_favourites_from_an_album_are_not_gaps
    issues = check(track("a", track: 3, track_total: 13), track("b", track: 7, track_total: 13))
    assert_empty issues
  end

  def test_mostly_complete_album_reports_the_gap
    issues = check(*[1, 2, 3, 5].map { |n| track("t#{n}", track: n, track_total: 5) })
    assert_includes issues, [:missing_tracks, "Missing track 4"]
  end

  def test_numbered_sequels_are_not_misspellings
    issues = check(track("a", album: "Led Zeppelin III"), track("b", album: "Led Zeppelin IV"),
      track("c", album: "VeggieTunes"), track("d", album: "VeggieTunes 2"))
    refute(issues.any? { |id, _| id == :album_name_mismatch })
  end

  def test_similar_names_by_different_artists_are_fine
    issues = check(track("a", album: "Paradise", artist: "Sturgill Simpson", albumartist: nil),
      track("b", album: "Parade", artist: "Prince", albumartist: nil))
    refute(issues.any? { |id, _| id == :album_name_mismatch })
  end

  def test_punctuation_difference_is_a_misspelling
    issues = check(track("a", album: "Lola Versus Powerman, Part One"), track("b", album: "Lola Versus Powerman Part One"))
    assert_equal 2, issues.count { |id, _| id == :album_name_mismatch }
  end

  def test_duplicate_numbers_without_discs_hint_at_missing_disc_numbers
    issues = check(*%w[1.01 1.02 2.01 2.02].map { |name| track(name, track: name.split(".").last.to_i) })
    assert_includes issues, [:track_numbers, "Tracks 1, 2 are each used by more than one song. If it's a multi-disc album, the disc numbers are missing"]
  end
end

class ReportTest < Minitest::Test
  def setup
    @result = HiveCheck::Scanner.new([LIBRARY]).run
  end

  def test_html_report_embeds_safe_json
    html = HiveCheck::Reports::Html.new(@result).render
    data = JSON.parse(html[%r{<script type="application/json" id="data">(.*?)</script>}m, 1])
    assert_equal 25, data["tracks"]
    assert_equal 8, data["problemAlbums"].size
    refute_includes html[%r{id="data">(.*?)</script>}m, 1], "</"
    assert_equal 11, data["shelf"].size
    flagged = data["shelf"].select { |entry| entry[4] >= 0 }
    assert_equal 8, flagged.size
    flagged.each { |entry| assert_equal entry[1], data["problemAlbums"][entry[4]]["name"] }
  end

  def test_csv_report
    Dir.mktmpdir do |dir|
      path = HiveCheck::Reports::Csv.new(@result).write(File.join(dir, "r.csv"))
      lines = File.read(path, encoding: "bom|utf-8").lines
      assert_equal "Severity,Check,Album artist,Album,Folder,File,Details", lines.first.chomp
      assert lines.size > 20
    end
  end

  def test_csv_blocks_spreadsheet_formulas
    csv = HiveCheck::Reports::Csv.new(@result)
    assert_equal "'=SUM(1)", csv.send(:quote, "=SUM(1)")
    assert_equal "\"a, b\"", csv.send(:quote, "a, b")
  end

  def test_cli_runs_end_to_end
    Dir.mktmpdir do |dir|
      out = StringIO.new
      code = HiveCheck::CLI.new(["--no-open", "-o", File.join(dir, "r.html"), "--csv", File.join(dir, "r.csv"), LIBRARY], out: out).run
      assert_equal 0, code
      assert_match(/25 tracks in 11 albums/, out.string)
      assert File.exist?(File.join(dir, "r.html"))
    end
  end

  def test_cli_rejects_missing_folder_and_bad_check
    err = StringIO.new
    assert_equal 2, HiveCheck::CLI.new(["/no/such/folder"], out: StringIO.new, err: err).run
    assert_equal 2, HiveCheck::CLI.new(["--skip", "nope", LIBRARY], out: StringIO.new, err: err).run
    assert_match(/unknown check/, err.string)
  end
end
