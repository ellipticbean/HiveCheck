# frozen_string_literal: true

module HiveCheck
  # Reads width and height straight from image file headers (JPEG, PNG, GIF, BMP, WebP),
  # so no image library is needed.
  module ImageInfo
    module_function

    def dimensions(data)
      return nil if data.nil? || data.bytesize < 24

      bytes = data.b
      if bytes.start_with?("\x89PNG\r\n\x1A\n".b)
        bytes[16, 8].unpack("NN")
      elsif bytes.start_with?("\xFF\xD8".b)
        jpeg_dimensions(bytes)
      elsif bytes.start_with?("GIF8".b)
        bytes[6, 4].unpack("vv")
      elsif bytes.start_with?("BM".b)
        width, height = bytes[18, 8].unpack("l<l<")
        [width, height.abs]
      elsif bytes[0, 4] == "RIFF".b && bytes[8, 4] == "WEBP".b
        webp_dimensions(bytes)
      end
    rescue StandardError
      nil
    end

    # Walks the JPEG segments until a start-of-frame marker, which holds the size.
    def jpeg_dimensions(bytes)
      pos = 2
      while pos + 9 < bytes.bytesize
        if bytes.getbyte(pos) != 0xFF
          pos += 1
          next
        end

        marker = bytes.getbyte(pos + 1)
        if marker == 0xFF # padding
          pos += 1
          next
        end
        if marker == 0x01 || (0xD0..0xD8).cover?(marker) # markers without a length
          pos += 2
          next
        end

        length = bytes[pos + 2, 2].unpack1("n")
        if (0xC0..0xCF).cover?(marker) && ![0xC4, 0xC8, 0xCC].include?(marker)
          height, width = bytes[pos + 5, 4].unpack("nn")
          return [width, height]
        end
        pos += 2 + length
      end
      nil
    end

    def webp_dimensions(bytes)
      case bytes[12, 4]
      when "VP8 ".b
        width, height = bytes[26, 4].unpack("vv")
        [width & 0x3fff, height & 0x3fff]
      when "VP8L".b
        bits = bytes[21, 4].unpack1("V")
        [(bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1]
      when "VP8X".b
        w = bytes[24, 3].unpack("C3")
        h = bytes[27, 3].unpack("C3")
        [1 + w[0] + (w[1] << 8) + (w[2] << 16), 1 + h[0] + (h[1] << 8) + (h[2] << 16)]
      end
    end
  end

  # A FLAC picture block (also used, base64-encoded, for cover art in Ogg Vorbis/Opus).
  module FlacPicture
    module_function

    def parse(raw)
      io = StringIO.new(raw.b)
      type_index, mime_length = io.read(8).unpack("NN")
      io.read(mime_length)
      description_length = io.read(4).unpack1("N")
      io.seek(description_length + 16, IO::SEEK_CUR) # description, width, height, depth, colours
      data_length = io.read(4).unpack1("N")
      { data: io.read(data_length), type: type_index == 3 ? :cover_front : :other }
    rescue StandardError
      nil
    end
  end
end
