# Runs the Compass CLI on Ruby 3.2+, which removed File.exists?. Compass is no
# longer maintained and still calls it. Usage (from the repository root):
#   bundle exec ruby scripts/compass.rb compile ./styles

# The stylesheets contain non-ASCII characters, so don't depend on the locale
Encoding.default_external = Encoding::UTF_8

unless File.respond_to?(:exists?)
    def File.exists?(path)
        exist?(path)
    end
end

load Gem.bin_path('compass', 'compass')
