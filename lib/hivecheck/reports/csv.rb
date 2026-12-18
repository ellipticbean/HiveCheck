# frozen_string_literal: true

module HiveCheck
  module Reports
    # One row per issue (or per affected file), ready for Excel or Google Sheets.
    class Csv
      HEADERS = ["Severity", "Check", "Album artist", "Album", "Folder", "File", "Details"].freeze

      def initialize(result)
        @result = result
      end

      def write(path)
        File.open(path, "wb") do |f| # binary: the \r\n line endings are written as-is on Windows too
          f.write("\uFEFF") # tells Excel the file is UTF-8
          f.write(row(HEADERS))
          @result.albums.each do |album|
            album.issues.each do |issue|
              files = issue.files.empty? ? [""] : issue.files
              files.each do |file|
                f.write(row([SEVERITY_LABEL[issue.severity], issue.check.title, album.artist, album.name,
                  HiveCheck.display_path(album.folder), file.empty? ? "" : File.basename(file), issue.message]))
              end
            end
          end
        end
        path
      end

      private

      def row(values)
        values.map { |v| quote(v.to_s) }.join(",") + "\r\n"
      end

      def quote(value)
        # a leading = + - @ would be run as a formula by spreadsheet apps
        value = "'#{value}" if value.match?(/\A[=+\-@]/)
        value.match?(/[",\r\n]/) || value != value.strip ? "\"#{value.gsub('"', '""')}\"" : value
      end
    end
  end
end
