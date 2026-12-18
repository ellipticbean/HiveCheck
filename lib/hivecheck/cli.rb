# frozen_string_literal: true

module HiveCheck
  class CLI
    def initialize(argv, out: $stdout, err: $stderr)
      @argv = argv.dup
      @out = out
      @err = err
      @options = { html: "hivecheck-report.html", csv: nil, min_art: 400, skip: [], open: true, color: out.tty? }
    end

    def run
      folders = parse_options
      return 0 if folders.nil?

      if folders.empty?
        @err.puts @parser.help
        return 2
      end

      folders = folders.map { |f| File.expand_path(f.tr("\\", "/")) }
      missing = folders.reject { |f| File.directory?(f) }
      unless missing.empty?
        missing.each { |f| @err.puts "Can't find the folder: #{f}" }
        return 2
      end

      terminal = Reports::Terminal.new(nil, io: @out, color: @options[:color])
      @out.puts "HiveCheck #{VERSION}: checking #{folders.map { |f| HiveCheck.display_path(f) }.join(", ")}"
      result = Scanner.new(folders, min_art: @options[:min_art], skip: @options[:skip],
        progress: ->(done, total) { terminal.progress(done, total) }).run

      if result.track_count.zero?
        @out.puts "No music files found there. Point HiveCheck at the folder that holds your albums."
        return 1
      end

      written = []
      if @options[:html]
        written << File.expand_path(Reports::Html.new(result).write(@options[:html]))
      end
      written << File.expand_path(Reports::Csv.new(result).write(@options[:csv])) if @options[:csv]

      Reports::Terminal.new(result, io: @out, color: @options[:color]).print_summary(written)
      open_in_browser(written.first) if @options[:open] && @options[:html]
      0
    rescue Interrupt
      @err.puts "\nStopped."
      130
    end

    private

    def parse_options
      @parser = OptionParser.new do |o|
        o.banner = "Usage: hivecheck [options] MUSIC_FOLDER [MORE_FOLDERS...]"
        o.separator ""
        o.separator "Finds missing album art and messy tags, and writes an HTML report."
        o.separator ""
        o.on("-o", "--output FILE", "Where to save the HTML report (default: hivecheck-report.html)") { |v| @options[:html] = v }
        o.on("--csv FILE", "Also save every issue as a spreadsheet (CSV)") { |v| @options[:csv] = v }
        o.on("--min-art PIXELS", Integer, "Covers smaller than this are flagged (default: 400)") { |v| @options[:min_art] = v }
        o.on("--skip CHECKS", Array, "Checks to leave out, e.g. no_genre,no_year (see --list-checks)") do |v|
          @options[:skip] = v.map { |id| id.strip.tr("-", "_").to_sym }
        end
        o.on("--list-checks", "Show every check and its name") do
          CHECKS.each_value { |c| @out.puts "  #{c.id.to_s.ljust(20)} #{SEVERITY_LABEL[c.severity].ljust(13)} #{c.title}" }
          return nil
        end
        o.on("--no-open", "Don't open the report when done") { @options[:open] = false }
        o.on("--no-color", "Plain text output") { @options[:color] = false }
        o.on("-v", "--version", "Show the version") do
          @out.puts "HiveCheck #{VERSION}"
          return nil
        end
        o.on("-h", "--help", "Show this help") do
          @out.puts o.help
          return nil
        end
      end

      folders = @parser.parse(@argv)
      unknown = @options[:skip] - CHECKS.keys
      raise OptionParser::InvalidArgument, "unknown check #{unknown.join(", ")} (see --list-checks)" unless unknown.empty?

      folders
    rescue OptionParser::ParseError => e
      @err.puts e.message
      @err.puts "Run hivecheck --help to see the options."
      []
    end

    def open_in_browser(path)
      if Gem.win_platform?
        system("cmd", "/c", "start", "", path)
      elsif RUBY_PLATFORM.include?("darwin")
        system("open", path)
      elsif ENV["DISPLAY"] || ENV["WAYLAND_DISPLAY"]
        system("xdg-open", path, out: File::NULL, err: File::NULL)
      end
    rescue SystemCallError
      nil
    end
  end
end
