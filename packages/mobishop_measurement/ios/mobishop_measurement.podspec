Pod::Spec.new do |s|
  s.name = 'mobishop_measurement'
  s.version = '0.1.0'
  s.summary = 'Typed optional commerce measurement.'
  s.description = 'Uses the existing Meta SDK with explicit device consent and destination checks.'
  s.homepage = 'https://woomobile.app'
  s.license = { :type => 'Proprietary' }
  s.author = { 'WooMobile' => 'support@woomobile.app' }
  s.source = { :path => '.' }
  s.source_files = 'mobishop_measurement/Sources/mobishop_measurement/**/*.swift'
  s.dependency 'Flutter'
  s.dependency 'FBSDKCoreKit', '18.1.1'
  s.dependency 'FirebaseCore', '12.19.0'
  s.dependency 'FirebasePerformance', '12.19.0'
  s.platform = :ios, '15.0'
  s.swift_version = '5.9'
end
