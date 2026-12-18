# frozen_string_literal: true

module HiveCheck
  # One piece of artwork: only the facts the checks need, not the image itself.
  Image = Struct.new(:width, :height, :bytes, :digest, :type, :source, keyword_init: true) do
    def known_size?
      width.to_i.positive? && height.to_i.positive?
    end

    def shortest_side
      [width.to_i, height.to_i].min
    end

    def size_label
      known_size? ? "#{width}x#{height}" : "unknown size"
    end

    def self.from_data(data, type: nil, source: nil)
      return nil if data.nil? || data.empty?

      width, height = ImageInfo.dimensions(data)
      new(width: width, height: height, bytes: data.bytesize, digest: Digest::MD5.hexdigest(data), type: type, source: source)
    end
  end

  # Tags of one audio file.
  class Track
    TEXT_FIELDS = %i[title artist album albumartist genre].freeze

    attr_reader :path, :error, :images, :raw, :title, :artist, :album, :albumartist,
      :genre, :year, :track, :track_total, :disc, :disc_total

    def self.read(path)
      new(path, tag: WahWah.open(path))
    rescue StandardError, NotImplementedError => e
      new(path, error: e.message.to_s.empty? ? e.class.name : e.message)
    end

    def initialize(path, tag: nil, error: nil)
      @path = path
      @error = error
      @images = []
      @raw = {}
      return unless tag

      # Ogg files keep the real tag one level down
      inner = tag.is_a?(WahWah::OggTag) ? (tag.instance_variable_get(:@tag) || tag) : tag

      TEXT_FIELDS.each do |field|
        value = text(tag.public_send(field))
        @raw[field] = value
        instance_variable_set("@#{field}", value&.strip&.squeeze(" ")&.then { |v| v.empty? ? nil : v })
      end
      @year = tag.year.to_s[/\d{4}/]
      @track = positive(tag.track)
      @track_total = positive(tag.track_total || inner.instance_variable_get(:@track_total))
      @disc = positive(tag.disc)
      @disc_total = positive(tag.disc_total || inner.instance_variable_get(:@disc_total))
      @images = read_images(tag, inner)

      if tag.duration.nil? && tag.sample_rate.nil? && @raw.values.all?(&:nil?) && @images.empty?
        @error = "Doesn't look like a valid audio file (no audio info and no tags)"
      end
    end

    def file_name
      File.basename(path)
    end

    # The image a player would show: the front cover if one is marked, otherwise the first.
    def cover
      images.find { |img| %i[cover_front cover].include?(img.type) } || images.first
    end

    private

    def text(value)
      return nil if value.nil?

      value = value.join("; ") if value.is_a?(Array)
      value.to_s.encode("UTF-8", invalid: :replace, undef: :replace).delete("\u0000")
    end

    def positive(value)
      value = value.to_i
      value.positive? ? value : nil
    end

    def read_images(tag, inner)
      list = []
      begin
        tag.images.each { |img| list << Image.from_data(img[:data], type: img[:type], source: :embedded) }
      rescue StandardError
        # damaged picture data: treat as no art
      end
      if inner.respond_to?(:hivecheck_pictures)
        inner.hivecheck_pictures.each do |encoded|
          picture = FlacPicture.parse(encoded.unpack1("m"))
          list << Image.from_data(picture[:data], type: picture[:type], source: :embedded) if picture
        end
      end
      list.compact
    end
  end
end
