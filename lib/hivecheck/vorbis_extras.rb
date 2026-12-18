# frozen_string_literal: true

module HiveCheck
  # wahwah skips a few Vorbis comment fields that matter here: cover art in Ogg/Opus files
  # (METADATA_BLOCK_PICTURE) and the total track / disc counts used by FLAC and Ogg.
  module VorbisExtras
    def parse_vorbis_comment(comment_content)
      super

      io = StringIO.new(comment_content.b)
      vendor_length = io.read(4).unpack1("V")
      io.seek(vendor_length, IO::SEEK_CUR)
      io.read(4).unpack1("V").times do
        length = io.read(4).unpack1("V")
        name, value = io.read(length).to_s.split("=", 2)
        next if name.nil? || value.nil?

        case name.upcase
        when "METADATA_BLOCK_PICTURE"
          (@hivecheck_pictures ||= []) << value
        when "TRACKTOTAL", "TOTALTRACKS"
          @track_total ||= value.to_i
        when "DISCTOTAL", "TOTALDISCS"
          @disc_total ||= value.to_i
        when "TRACKNUMBER"
          @track_total ||= value.split("/")[1].to_i if value.include?("/")
        when "DISCNUMBER"
          @disc_total ||= value.split("/")[1].to_i if value.include?("/")
        end
      end
    rescue StandardError
      nil
    end

    # Base64-encoded FLAC picture blocks found in the comments.
    def hivecheck_pictures
      @hivecheck_pictures || []
    end
  end
end

WahWah::Ogg::VorbisComment.prepend(HiveCheck::VorbisExtras)
