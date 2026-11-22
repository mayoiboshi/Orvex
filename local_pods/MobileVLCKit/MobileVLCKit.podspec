Pod::Spec.new do |spec|
  spec.name = 'MobileVLCKit'
  spec.version = '3.7.5'
  spec.summary = 'VideoLAN libVLC bindings for iOS.'
  spec.homepage = 'https://github.com/videolan/vlckit'
  spec.license = { :type => 'LGPL-2.1-or-later', :file => 'COPYING.txt' }
  spec.author = 'VideoLAN'
  # Base source; local reviewed patch/artifact provenance is in docs/tasks/ass-font-fallback.
  # This path pod must be prepared by scripts/bootstrap-mobilevlckit.sh.
  spec.source = {
    :git => 'https://github.com/videolan/vlckit.git',
    :commit => 'a213fd113c5c014556b40765966e77d439f0ddf9'
  }
  spec.ios.deployment_target = '26.0'
  spec.vendored_frameworks = 'MobileVLCKit.xcframework'
  spec.frameworks = [
    'AVFoundation', 'AudioToolbox', 'CoreFoundation', 'CoreGraphics', 'CoreMedia',
    'CoreText', 'CoreVideo', 'Foundation', 'QuartzCore', 'Security', 'UIKit',
    'VideoToolbox'
  ]
  spec.libraries = ['bz2', 'c++', 'iconv', 'xml2']
end
