#!/usr/bin/env ruby
require 'xcodeproj'
require 'pathname'

ROOT = Pathname.new(File.expand_path(__dir__))
PROJECT_PATH = ROOT + 'Lexica.xcodeproj'
APP_NAME = 'Lexica'
BUNDLE_ID = 'com.tomoki.lexica'
DEPLOYMENT_TARGET = '17.0'

# Wipe existing project to ensure clean regeneration
PROJECT_PATH.rmtree if PROJECT_PATH.exist?

project = Xcodeproj::Project.new(PROJECT_PATH)
project.root_object.attributes['LastUpgradeCheck'] = '1500'
project.root_object.attributes['LastSwiftUpdateCheck'] = '1500'

# App target
target = project.new_target(:application, APP_NAME, :ios, DEPLOYMENT_TARGET, nil, :swift)

# Build settings common to all configs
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
    'SUPPORTS_MACCATALYST'                         => 'NO',
    'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD'        => 'NO',
    'CURRENT_PROJECT_VERSION'                      => '1',
    'MARKETING_VERSION'                            => '0.1.0',
  })
end

# Group structure mirrors filesystem
app_group = project.new_group(APP_NAME, APP_NAME)

# Walk Lexica/ recursively and add all .swift files + .xcassets to project
def add_path(group, path, target)
  path.children.sort.each do |child|
    rel = child.basename.to_s
    next if rel.start_with?('.')

    if child.directory?
      # Asset catalogs: add as file ref to the bundle
      if rel.end_with?('.xcassets')
        ref = group.new_file(child.relative_path_from(group.real_path))
        target.add_resources([ref])
      elsif rel == 'Preview Content'
        # Add Preview Content's assets as resources (development assets)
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
        add_path(sub_group, child, target)
      end
    elsif rel.end_with?('.swift')
      ref = group.new_file(child.relative_path_from(group.real_path))
      target.add_file_references([ref])
    end
  end
end

lexica_dir = ROOT + 'Lexica'
add_path(app_group, lexica_dir, target)

project.save
puts "Generated #{PROJECT_PATH}"
