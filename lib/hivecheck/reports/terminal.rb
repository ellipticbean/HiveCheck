# frozen_string_literal: true

module HiveCheck
  module Reports
    # Short summary printed when the scan finishes. Plain ASCII so it looks right in any console.
    class Terminal
      COLORS = { error: 31, warning: 33, info: 36, dim: 90, bold: 1, good: 32 }.freeze
      MARKS = { error: "x", warning: "!", info: "-" }.freeze

      def initialize(result, io: $stdout, color: io.tty?)
        @result = result
        @io = io
        @color = color
      end

      def print_summary(report_paths = [])
        r = @result
        line
        line "#{paint(:bold, number(r.track_count))} tracks in #{paint(:bold, number(r.albums.size))} albums, scanned in #{duration(r.seconds)}"
        unless r.unsupported.empty?
          formats = r.unsupported.sort_by { |_, n| -n }.map { |ext, n| ".#{ext} (#{number(n)})" }.join(", ")
          line paint(:dim, "Skipped files in formats HiveCheck can't read yet: #{formats}")
        end
        line

        if r.albums_with_issues.empty?
          line paint(:good, "Everything looks tidy. Nothing to fix!")
        else
          width = r.issue_counts.map { |check, _| check.title.length }.max + 3
          r.issue_counts.each do |check, n|
            dots = "." * (width - check.title.length)
            line "  #{paint(check.severity, MARKS[check.severity])} #{check.title} #{paint(:dim, dots)} #{number(n)} #{n == 1 ? "album" : "albums"}"
          end
          line
          line paint(:dim, "  x = problem   ! = worth fixing   - = heads-up")
          print_worst
        end

        report_paths.each_with_index do |path, i|
          line if i.zero?
          line "#{i.zero? ? "Full report" : "Spreadsheet"}: #{paint(:bold, HiveCheck.display_path(path))}"
        end
        line
      end

      def progress(done, total)
        return unless @io.tty?
        return unless done == total || (done % 25).zero?

        percent = total.zero? ? 100 : (done * 100 / total)
        @io.print "\r  Reading tags... #{number(done)} of #{number(total)} (#{percent}%)   "
        @io.print "\n" if done == total
      end

      private

      def print_worst
        worst = @result.albums_with_issues
          .sort_by { |a| [a.worst_rank, -a.issues.size, a.label.downcase] }
          .first(10)
        line
        line "Albums to look at first:"
        worst.each_with_index do |album, i|
          sev = album.issues.min_by { |issue| SEVERITY_RANK[issue.severity] }.severity
          count = album.issues.size
          line "  #{(i + 1).to_s.rjust(2)}. #{paint(sev, MARKS[sev])} #{album.label} #{paint(:dim, "(#{count} #{count == 1 ? "issue" : "issues"})")}"
        end
      end

      def line(text = "")
        @io.puts text
      end

      def paint(style, text)
        @color ? "\e[#{COLORS.fetch(style)}m#{text}\e[0m" : text.to_s
      end

      def number(n)
        n.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
      end

      def duration(seconds)
        return "#{seconds.round(1)}s" if seconds < 60

        "#{(seconds / 60).floor}m #{(seconds % 60).round}s"
      end
    end
  end
end
