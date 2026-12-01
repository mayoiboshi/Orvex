Pod::Spec.new do |spec|
  spec.name = 'LibTorrent'
  spec.version = '2.0.11'
  spec.summary = 'Symbol-isolated libtorrent-rasterbar 2.x dynamic XCFramework for iOS arm64.'
  spec.homepage = 'https://www.libtorrent.org'
  spec.license = { :type => 'BSD-3-Clause', :file => 'LICENSE' }
  spec.author = 'Arvid Norberg'
  # Built locally by scripts/build-libtorrent-ios.sh as a dynamic framework exporting only _orvex_lt_*
  # so internal Boost/OpenSSL/libtorrent C++ symbols never collide with Pods or VLCKit.
  spec.source = { :git => 'https://github.com/arvidn/libtorrent.git', :tag => 'v2.0.11' }
  spec.ios.deployment_target = '26.0'
  spec.vendored_frameworks = 'orvex_libtorrent.xcframework'
  spec.frameworks = ['Foundation', 'Security', 'SystemConfiguration']
  spec.libraries = ['c++']
end
