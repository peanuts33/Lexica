#!/usr/bin/env ruby
require 'xcodeproj'
require 'pathname'

ROOT = Pathname.new(File.expand_path(__dir__))
PROJECT_PATH = ROOT + 'Lexica.xcodeproj'
APP_NAME = 'Lexica'
BUNDLE_ID = 'com.tomoki.lexica'
EXT_NAME = 'LexicaShare'
EXT_BUNDLE_ID = "#{BUNDLE_ID}.#{EXT_NAME}"
DEPLOYMENT_TARGET = '17.0'

# Files compiled into BOTH the main app and the share extension. Relative to Lexica/.
SHARED_SOURCES = %w[
  Models/Word.swift
  Models/WordSheet.swift
  Models/LearningStatus.swift
  Models/ModelContainerFactory.swift
  Models/SharedDefaults.swift
  Shared/TranslationSupport.swift
  Shared/TextSanitizer.swift
]

# Wipe existing project to ensure clean regeneration
PROJECT_PATH.rmtree if PROJECT_PATH.exist?

project = Xcodeproj::Project.new(PROJECT_PATH)
project.root_object.attributes['LastUpgradeCheck'] = '1500'
project.root_object.attributes['LastSwiftUpdateCheck'] = '1500'

# ----------------------------------------------------------------------
# Main app target
# ----------------------------------------------------------------------
target = project.new_target(:application, APP_NAME, :ios, DEPLOYMENT_TARGET, nil, :swift)

target.build_configurations.each do |config|
  config.build_settings.merge!({
    'PRODUCT_BUNDLE_IDENTIFIER'                    => BUNDLE_ID,
    'PRODUCT_NAME'                                 => APP_NAME,
    'SWIFT_VERSION'                                => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET'                   => DEPLOYMENT_TARGET,
    'TARGETED_DEVICE_FAMILY'                       => '1',
    'GENERATE_INFOPLIST_FILE'                      => 'YES',
    'INFOPLIST_KEY_UIApplicationSceneManifest_Generation' => 'YES',
    'INFOPLIST_KEY_UILaunchScreen_Generation'      => 'YES',
    'INFOPLIST_KEY_UIStatusBarStyle'               => 'UIStatusBarStyleDefault',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations' => 'UIInterfaceOrientationPortrait',
    'INFOPLIST_KEY_CFBundleDisplayName'            => APP_NAME,
    'INFOPLIST_KEY_LSApplicationCategoryType'      => 'public.app-category.education',
    'ASSETCATALOG_COMPILER_APPICON_NAME'           => 'AppIcon',
    'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => 'AccentColor',
    'DEVELOPMENT_ASSET_PATHS'                      => '"Lexica/Preview Content"',
    'ENABLE_PREVIEWS'                              => 'YES',
    'CODE_SIGN_STYLE'                              => 'Automatic',
    'CODE_SIGN_ENTITLEMENTS'                       => 'Lexica/Lexica.entitlements',
    'SUPPORTS_MACCATALYST'                         => 'NO',
    'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD'        => 'NO',
    'CURRENT_PROJECT_VERSION'                      => '1',
    'MARKETING_VERSION'                            => '0.1.0',
  })
end

# ----------------------------------------------------------------------
# Share extension target
# ----------------------------------------------------------------------
ext_target = project.new_target(:app_extension, EXT_NAME, :ios, DEPLOYMENT_TARGET, nil, :swift)

ext_target.build_configurations.each do |config|
  config.build_settings.merge!({
    'PRODUCT_BUNDLE_IDENTIFIER'                    => EXT_BUNDLE_ID,
    'PRODUCT_NAME'                                 => EXT_NAME,
    'SWIFT_VERSION'                                => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET'                   => DEPLOYMENT_TARGET,
    'TARGETED_DEVICE_FAMILY'                       => '1',
    'INFOPLIST_FILE'                               => 'LexicaShare/Info.plist',
    'CODE_SIGN_STYLE'                              => 'Automatic',
    'CODE_SIGN_ENTITLEMENTS'                       => 'LexicaShare/LexicaShare.entitlements',
    'LD_RUNPATH_SEARCH_PATHS'                      => '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks',
    'SKIP_INSTALL'                                 => 'YES',
    'CURRENT_PROJECT_VERSION'                      => '1',
    'MARKETING_VERSION'                            => '0.1.0',
  })
end

# ----------------------------------------------------------------------
# File references
# ----------------------------------------------------------------------
shared_full_paths = SHARED_SOURCES.map { |p| ROOT + 'Lexica' + p }.to_set

# Helper: walk Lexica/ and add files to the main app group/target.
def add_app_path(group, path, target, shared_full_paths, ext_target)
  path.children.sort.each do |child|
    rel = child.basename.to_s
    next if rel.start_with?('.')

    if child.directory?
      if rel.end_with?('.xcassets')
        ref = group.new_file(child.relative_path_from(group.real_path))
        target.add_resources([ref])
      elsif rel == 'Preview Content'
        sub_group = group.new_group(rel, rel)
        child.children.sort.each do |inner|
          irel = inner.basename.to_s
          next if irel.start_with?('.')
          if irel.end_with?('.xcassets')
            ref = sub_group.new_file(inner.relative_path_from(sub_group.real_path))
            target.add_resources([ref])
          end
        end
      else
        sub_group = group.new_group(rel, rel)
        add_app_path(sub_group, child, target, shared_full_paths, ext_target)
      end
    elsif rel.end_with?('.swift')
      ref = group.new_file(child.relative_path_from(group.real_path))
      target.add_file_references([ref])
      # If shared, also add to the extension target.
      if shared_full_paths.include?(child)
        ext_target.add_file_references([ref])
      end
    elsif rel.end_with?('.csv') || rel.end_with?('.txt') || rel.end_with?('.tsv')
      ref = group.new_file(child.relative_path_from(group.real_path))
      target.add_resources([ref])
    elsif rel.end_with?('.entitlements')
      group.new_file(child.relative_path_from(group.real_path))
    end
  end
end

# Main app: Lexica/ group
app_group = project.new_group(APP_NAME, APP_NAME)
add_app_path(app_group, ROOT + 'Lexica', target, shared_full_paths, ext_target)

# Extension: LexicaShare/ group (excludes Info.plist and entitlements from compile sources)
ext_group = project.new_group(EXT_NAME, EXT_NAME)
(ROOT + 'LexicaShare').children.sort.each do |child|
  rel = child.basename.to_s
  next if rel.start_with?('.')
  if rel.end_with?('.swift')
    ref = ext_group.new_file(child.relative_path_from(ext_group.real_path))
    ext_target.add_file_references([ref])
  elsif rel.end_with?('.plist') || rel.end_with?('.entitlements')
    ext_group.new_file(child.relative_path_from(ext_group.real_path))
  end
end

# ----------------------------------------------------------------------
# Embed extension into the app bundle's PlugIns folder
# ----------------------------------------------------------------------
embed_phase = target.new_copy_files_build_phase('Embed App Extensions')
embed_phase.symbol_dst_subfolder_spec = :plug_ins
embed_phase.run_only_for_deployment_postprocessing = '0'
ext_product = ext_target.product_reference
embed_ref = embed_phase.add_file_reference(ext_product)
embed_ref.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
target.add_dependency(ext_target)

project.save

# ----------------------------------------------------------------------
# Shared schemes — create explicitly so both targets show up in Xcode's
# scheme picker (Xcode's autocreate doesn't always run on first open).
# ----------------------------------------------------------------------
[
  [target,     true],   # Lexica: runnable app
  [ext_target, false],  # LexicaShare: extension, no launch action
].each do |t, runnable|
  scheme = Xcodeproj::XCScheme.new
  scheme.add_build_target(t)
  if runnable
    scheme.set_launch_target(t)
  end
  scheme.save_as(PROJECT_PATH, t.name, true)
end

# Mark Lexica as the default scheme.
management_path = PROJECT_PATH + 'xcshareddata' + 'xcschemes' + 'xcschememanagement.plist'
if management_path.dirname.exist?
  require 'fileutils'
  FileUtils.mkdir_p(management_path.dirname)
  File.write(management_path, <<~PLIST)
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>SchemeUserState</key>
      <dict>
        <key>#{APP_NAME}.xcscheme_^#shared#^_</key>
        <dict>
          <key>orderHint</key>
          <integer>0</integer>
        </dict>
        <key>#{EXT_NAME}.xcscheme_^#shared#^_</key>
        <dict>
          <key>orderHint</key>
          <integer>1</integer>
        </dict>
      </dict>
    </dict>
    </plist>
  PLIST
end

puts "Generated #{PROJECT_PATH}"
puts "  Targets: #{APP_NAME}, #{EXT_NAME}"
puts "  Shared sources: #{SHARED_SOURCES.length}"
puts "  Schemes: #{APP_NAME} (runnable), #{EXT_NAME}"
