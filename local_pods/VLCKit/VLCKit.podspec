Pod::Spec.new do |spec|
  spec.name = 'VLCKit'
  spec.version = '4.0.0-alpha'
  spec.summary = 'VideoLAN libVLC bindings for iOS.'
  spec.homepage = 'https://github.com/videolan/vlckit'
  spec.license = { :type => 'LGPL-2.1-or-later', :file => 'COPYING.txt' }
  spec.author = 'VideoLAN'
  # Built reproducibly by scripts/build-modern-vlckit-pip.sh and prepared by scripts/bootstrap-vlckit.sh.
  spec.source = {
    :git => 'https://github.com/videolan/vlckit.git',
    :commit => '3d0f0fa7031eab1a67c817c98a495e1c68fc998c'
  }
  spec.ios.deployment_target = '26.0'
  spec.vendored_frameworks = 'VLCKit.xcframework'
  spec.frameworks = [
    'AVFoundation', 'AVKit', 'AudioToolbox', 'CoreFoundation', 'CoreGraphics',
    'CoreImage', 'CoreMedia', 'CoreText', 'CoreVideo', 'Foundation', 'QuartzCore',
    'Security', 'UIKit', 'VideoToolbox'
  ]
  spec.libraries = ['bz2', 'c++', 'iconv', 'xml2']
end
