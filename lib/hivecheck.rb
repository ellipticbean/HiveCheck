# frozen_string_literal: true

# HiveCheck: finds missing album art and messy tags in a music library.

if Gem::Version.new(RUBY_VERSION) < Gem::Version.new("3.0")
  abort "HiveCheck needs Ruby 3.0 or newer (you have #{RUBY_VERSION})."
end

# wahwah (MIT, https://github.com/aidewoode/wahwah) is bundled so nothing needs installing
$LOAD_PATH.unshift File.expand_path("../vendor/wahwah/lib", __dir__)
require "wahwah"

require "digest"
require "find"
require "json"
require "optparse"
require "stringio"

require_relative "hivecheck/version"
require_relative "hivecheck/image_info"
require_relative "hivecheck/vorbis_extras"
require_relative "hivecheck/track"
require_relative "hivecheck/album"
require_relative "hivecheck/checks"
require_relative "hivecheck/scanner"
require_relative "hivecheck/reports/terminal"
require_relative "hivecheck/reports/html"
require_relative "hivecheck/reports/csv"
require_relative "hivecheck/cli"
