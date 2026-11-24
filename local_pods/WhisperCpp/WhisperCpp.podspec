Pod::Spec.new do |spec|
  spec.name = 'WhisperCpp'
  spec.version = '1.0.0'
  spec.summary = 'whisper.cpp static Metal XCFramework for on-device ASR.'
  spec.homepage = 'https://github.com/ggml-org/whisper.cpp'
  spec.license = { :type => 'MIT' }
  spec.author = 'Georgi Gerganov'
  # Built locally by scripts/build-whisper-ios.sh.
  spec.source = { :git => 'https://github.com/ggml-org/whisper.cpp.git' }
  spec.ios.deployment_target = '26.0'
  spec.vendored_frameworks = 'whisper.xcframework'
  spec.frameworks = ['Accelerate', 'Foundation', 'Metal', 'MetalKit']
  spec.libraries = ['c++']
end
