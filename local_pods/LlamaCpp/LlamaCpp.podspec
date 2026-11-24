Pod::Spec.new do |spec|
  spec.name = 'LlamaCpp'
  spec.version = '1.0.0'
  spec.summary = 'llama.cpp dynamic Metal XCFramework for on-device offline translation.'
  spec.homepage = 'https://github.com/ggml-org/llama.cpp'
  spec.license = { :type => 'MIT' }
  spec.author = 'Georgi Gerganov'
  # Built locally by scripts/build-llama-ios.sh as a dynamic framework exporting only _llama_*
  # so internal ggml symbols do not collide with static whisper.xcframework.
  spec.source = { :git => 'https://github.com/ggml-org/llama.cpp.git' }
  spec.ios.deployment_target = '26.0'
  spec.vendored_frameworks = 'llama.xcframework'
  spec.frameworks = ['Accelerate', 'Foundation', 'Metal', 'MetalKit']
  spec.libraries = ['c++']
end
