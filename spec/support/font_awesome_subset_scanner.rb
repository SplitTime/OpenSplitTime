# The app vendors a subset of Font Awesome 6 Pro. An icon missing from the subset
# renders as an empty 0x0 <i> with no error, so this scans the source for icon names
# and checks them against the names defined in the vendored _variables.scss.
#
# Known limitations:
# - Names passed in variables, method results or constants are not caught, except
#   literals assigned to a local named `icon` or `icon_name` (or passed as an
#   `icon:` / `icon_name:` option).
# - _variables.scss is shared across styles, so this confirms a name exists, not that
#   its glyph is in the regular or brands font file. Regenerate the subset with both
#   solid and regular glyphs for every icon.
module FontAwesomeSubsetScanner
  VARIABLES_PATH = "app/assets/stylesheets/vendor/fontawesome/_variables.scss".freeze
  SOURCE_GLOB = "{app,lib}/**/*.{rb,erb,js,ts,jsx,tsx}".freeze
  CLASS_DIRS = %w[app/views app/helpers app/javascript app/presenters app/view_models lib].freeze
  EXCLUDED_DIRS = %w[app/assets/builds].freeze

  NAME = "[a-z0-9][a-z0-9_-]*".freeze
  HELPER_CALL = /\bfa6?_icon\(?\s*(?:"([^"]+)"|'([^']+)'|:(#{NAME}))/
  ICON_OPTION = /(?<![\w-])icon(?:_name)?:\s*(?:"(#{NAME})"|'(#{NAME})'|:(#{NAME}))/
  ICON_ASSIGNMENT = /\bicon(?:_name)?\s*=\s*(?!=)([^()]*)$/
  QUOTED_LITERAL = /"(#{NAME})"|'(#{NAME})'/
  FA_CLASS = /(?<![\w-])fa-([a-z0-9]+(?:-[a-z0-9]+)*)(?![\w-])/

  NON_ICON_CLASSES = %w[
    solid regular brands light thin duotone
    xs sm lg xl 2xs 2xl 1x 2x 3x 4x 5x 6x 7x 8x 9x 10x
    fw
    spin pulse beat fade beat-fade bounce shake flip spin-pulse spin-reverse
    rotate-90 rotate-180 rotate-270 rotate-by
    flip-horizontal flip-vertical flip-both
    stack stack-1x stack-2x
    inverse border pull-left pull-right li ul sr-only sr-only-focusable
  ].freeze

  module_function

  def available_names
    Rails.root.join(VARIABLES_PATH).read.scan(/^\$fa-var-([a-z0-9-]+):/).flatten.to_set
  end

  def missing_names
    used_names.except(*available_names)
  end

  def used_names
    usages = Hash.new { |hash, key| hash[key] = [] }

    source_files.each do |path|
      scan_classes = CLASS_DIRS.any? { |dir| path.start_with?("#{dir}/") }

      Rails.root.join(path).each_line.with_index(1) do |line, number|
        names_in(line, scan_classes:).each do |name|
          name = name.tr("_", "-")
          usages[name] << "#{path}:#{number}" unless NON_ICON_CLASSES.include?(name)
        end
      end
    end

    usages
  end

  def names_in(line, scan_classes:)
    names = []
    line.scan(HELPER_CALL) { |match| names.concat(match.compact.first.split) }
    line.scan(ICON_OPTION) { |match| names << match.compact.first }
    line.match(ICON_ASSIGNMENT) { |assignment| names.concat(assignment[1].scan(QUOTED_LITERAL).map { |m| m.compact.first }) }
    names.concat(line.scan(FA_CLASS).flatten) if scan_classes
    names
  end

  def source_files
    Dir.glob(SOURCE_GLOB, base: Rails.root).reject { |path| EXCLUDED_DIRS.any? { |dir| path.start_with?("#{dir}/") } }
  end
end
