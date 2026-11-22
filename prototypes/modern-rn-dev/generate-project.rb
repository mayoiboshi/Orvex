# Offline dev-only project. Uses existing immutable dependency products, no pods
# installation, dependency targets, shell phases, default scheme or stable edit.
require 'xcodeproj'
require 'pathname'
require 'digest'
root=Pathname.new(__dir__).parent.parent
variant=ENV.fetch('ORVEX_MODERN_DEV_VARIANT','sample')
out_name={'sample'=>'modern-rn-dev','stock-no-sub'=>'modern-rn-stock-dev','ass-fixture'=>'modern-rn-ass-dev','real-local'=>'modern-rn-real-local'}[variant]
abort 'Unknown isolated developer variant' unless out_name
ass_build=ENV.fetch('ORVEX_ASS_DEV_BUILD','1')
abort 'Unsupported ASS dev build' unless %w[1 2 3 4 5 6 7 8 9 10].include?(ass_build) && (variant=='ass-fixture' || ass_build=='1')
out_name+="-b#{ass_build}" if variant=='ass-fixture' && ass_build!='1'
out=root.join('build',out_name)
rn=Pathname.new(ENV.fetch('ORVEX_EXISTING_RN_ROOT'))
products=Pathname.new(ENV.fetch('ORVEX_EXISTING_RN_PRODUCTS'))
modern=out.join('WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework')
if variant=='real-local'
 stock=root.join('build/modern-rn-stock-dev')
 abort 'Unreviewed stock checkpoint' unless Digest::SHA256.file(stock.join('final-source-package-manifest.json')).hexdigest=='a7a88f174450bc663c75dfa31beeeca373404f1da0d355c58031c42337119f51'
 modern=stock.join('WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework')
 abort 'Stock wrapper hash mismatch' unless Digest::SHA256.file(modern.join('VLCKit')).hexdigest=='18e37a44380beb1e679e8fc9313b380ebdb900c53f0336427076188fbcdeae6e'
end
abort 'No cached RN products' unless products.join('ReactCodegen/libReactCodegen.a').file?
abort 'No rebuilt modern wrapper' unless modern.join('VLCKit').file?
abort 'No offline JS bundle' unless out.join('main.jsbundle').file?
xc=rn.join('ios/Pods/Target Support Files/Pods-OrvexRN/Pods-OrvexRN.test.xcconfig').read
xc=xc.gsub(/-framework\s+"MobileVLCKit"/,'').gsub(/"[^"\n]*MobileVLCKit[^"\n]*"/,'')
xc=xc.gsub(/^PODS_ROOT =.*$/, "PODS_ROOT = #{rn.join('ios/Pods')}")
xc=xc.gsub(/^PODS_PODFILE_DIR_PATH =.*$/, "PODS_PODFILE_DIR_PATH = #{rn.join('ios')}")
xc=xc.gsub(/^PODS_CONFIGURATION_BUILD_DIR =.*$/, "PODS_CONFIGURATION_BUILD_DIR = #{products}")
abort 'Legacy engine still present' if xc.include?('MobileVLCKit')
xcpath=out.join('ModernDependencies.xcconfig');xcpath.write(xc)
projectpath=out.join('OrvexModernDev.xcodeproj')
abort 'Project already exists; inspect rather than overwrite' if projectpath.exist?
project=Xcodeproj::Project.new(projectpath.to_s)
target=project.new_target(:application,'OrvexModernDev',:ios,'26.0')
configref=project.main_group.new_file(xcpath.to_s)
(%w[ass-fixture real-local].include?(variant) ? %w[ass-fixture/SceneAppDelegate.mm ModernNativePlayer.mm] : %w[AppDelegate.mm ModernNativePlayer.mm]).each{|f|target.source_build_phase.add_file_reference(project.main_group.new_file(root.join('prototypes/modern-rn-dev',f).to_s))}
%w[OrvexModernSession.mm OrvexModernTrackAdapter.mm].each{|f|target.source_build_phase.add_file_reference(project.main_group.new_file(root.join('prototypes/modern-rn-adapter',f).to_s))}
target.resources_build_phase.add_file_reference(project.main_group.new_file(out.join('main.jsbundle').to_s))
# Local-only opt-in: does not alter legacy sample resources by default. Never run
# this generator to import the synthetic asset onto a device without approval.
abort 'ASS variant requires explicit reviewed resource' if variant=='ass-fixture' && !ENV['ORVEX_ASS_FIXTURE_RESOURCE']
if variant=='ass-fixture' && ENV['ORVEX_ASS_FIXTURE_RESOURCE']
 require 'digest'
 fixture=Pathname.new(ENV.fetch('ORVEX_ASS_FIXTURE_RESOURCE')).expand_path
 abort 'Wrong ASS fixture name' unless fixture.basename.to_s=='single-ass-qa.mkv'
 abort 'Wrong authored ASS fixture bytes' unless fixture.file? && Digest::SHA256.file(fixture).hexdigest=='e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2'
 target.resources_build_phase.add_file_reference(project.main_group.new_file(fixture.to_s))
end

font=project.main_group.new_file(root.join('ios/OrvexRN/Fonts').to_s);font.last_known_file_type='folder';target.resources_build_phase.add_file_reference(font)
frameworks=[modern,
 products.join('XCFrameworkIntermediates/ExpoModulesJSI/ExpoModulesJSI.framework'),
 products.join('XCFrameworkIntermediates/React-Core-prebuilt/React.framework'),
 products.join('XCFrameworkIntermediates/ReactNativeDependencies/ReactNativeDependencies.framework'),
 products.join('XCFrameworkIntermediates/hermes-engine/Pre-built/hermesvm.framework')]
embed=target.new_copy_files_build_phase('Embed reviewed runtime frameworks (no signing)');embed.dst_subfolder_spec='10'
frameworks.each do |f|
 abort "Missing #{f}" unless f.directory?
 ref=project.frameworks_group.new_file(f.to_s)
 target.frameworks_build_phase.add_file_reference(ref)
 item=embed.add_file_reference(ref);item.settings={'ATTRIBUTES'=>['RemoveHeadersOnCopy']}
end
%w[AVKit Metal UniformTypeIdentifiers].each{|name|target.add_system_framework(name)}
target.build_configurations.each do |c|
 c.base_configuration_reference=configref
 c.build_settings.merge!({'PRODUCT_BUNDLE_IDENTIFIER'=>(variant=='ass-fixture' ? 'dev.orvex.orvex.rn.modern-ass-dev' : 'dev.orvex.orvex.rn.modern-dev'),'PRODUCT_NAME'=>'OrvexModernDev','INFOPLIST_FILE'=>root.join(variant=='ass-fixture' ? 'prototypes/modern-rn-dev/ass-fixture/Info.plist' : 'prototypes/modern-rn-dev/Info.plist').to_s,'CODE_SIGNING_ALLOWED'=>'NO','CODE_SIGNING_REQUIRED'=>'NO','CODE_SIGN_IDENTITY'=>'','DEVELOPMENT_TEAM'=>'','ARCHS'=>'arm64','SUPPORTED_PLATFORMS'=>'iphoneos','SDKROOT'=>'iphoneos','IPHONEOS_DEPLOYMENT_TARGET'=>'26.0','CLANG_CXX_LANGUAGE_STANDARD'=>'c++20','CLANG_ENABLE_MODULES'=>'YES','CLANG_ENABLE_OBJC_ARC'=>'YES','HEADER_SEARCH_PATHS'=>['$(inherited)',root.join('prototypes/modern-rn-adapter').to_s],'FRAMEWORK_SEARCH_PATHS'=>['$(inherited)',modern.parent.to_s],'LD_RUNPATH_SEARCH_PATHS'=>['$(inherited)','@executable_path/Frameworks'],'GCC_PREPROCESSOR_DEFINITIONS'=>['$(inherited)','RCT_NEW_ARCH_ENABLED=1','USE_HERMES=1'],'ENABLE_USER_SCRIPT_SANDBOXING'=>'YES','ASSETCATALOG_COMPILER_APPICON_NAME'=>'','DEBUG_INFORMATION_FORMAT'=>(variant=='ass-fixture' ? 'dwarf-with-dsym' : 'dwarf')})
 if variant=='real-local'
  c.build_settings['PRODUCT_BUNDLE_IDENTIFIER']='dev.orvex.orvex.rn.real-local-pip-dev'
  c.build_settings['INFOPLIST_FILE']=root.join('prototypes/modern-rn-dev/real-local/Info.plist').to_s
  c.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] << 'ORVEX_REAL_LOCAL_PIP_CANDIDATE=1'
  c.build_settings['DEBUG_INFORMATION_FORMAT']='dwarf-with-dsym'
 end
 # ORVEX_ASS_BUILD_SETTINGS_BEGIN
 if variant=='ass-fixture'
  c.build_settings['ORVEX_ASS_DEV_BUILD']=ass_build
  # Version is validated at entry. Once introduced, diagnostics stay on for
  # later fixture builds; changing the build number cannot silently erase them.
  defines=c.build_settings['GCC_PREPROCESSOR_DEFINITIONS']
  defines << 'ORVEX_ASS_FIRST_FAILURE=1' if ass_build.to_i>=3
  defines << 'ORVEX_ASS_LIVE_CAUSES=1' if ass_build.to_i>=4
  defines << 'ORVEX_ASS_PIPELINE_TRACE=1' if ass_build.to_i>=8
  defines << 'ORVEX_ASS_CONFIG_BEFORE_MEDIA=1' if ass_build.to_i>=9
  defines << 'ORVEX_ASS_POOL_PRESSURE=1' if ass_build=='10'
 end
 # ORVEX_ASS_BUILD_SETTINGS_END
end
project.save
scheme=Xcodeproj::XCScheme.new;scheme.add_build_target(target);scheme.set_launch_target(target);scheme.save_as(projectpath.to_s,'OrvexModernDev',true)
puts projectpath
