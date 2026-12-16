Pod::Spec.new do |s|
  s.name = 'external_camera_ios'
  s.version = '1.0.0'
  s.summary = 'External UVC preview and JPEG capture for Scalp Scope.'
  s.description = 'AVFoundation external cameras only; no built-in camera fallback.'
  s.homepage = 'https://developer.apple.com/av-foundation/'
  s.license = { :type => 'Proprietary' }
  s.author = { 'Scalp Scope' => 'development@example.invalid' }
  s.source = { :path => '.' }
  s.source_files = 'external_camera_ios/Sources/external_camera_ios/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'
  s.swift_version = '5.0'
  s.frameworks = 'AVFoundation', 'AVKit', 'CoreImage', 'UIKit'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
