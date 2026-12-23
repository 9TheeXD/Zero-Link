Pod::Spec.new do |s|
  s.name = 'zl_video'
  s.version = '0.0.1'
  s.summary = 'The texture a Zero Link video decoder draws to.'
  s.homepage = 'https://github.com/9TheeXD/Zero-Link'
  s.license = { :type => 'Unlicensed', :text => 'Unlicensed' }
  s.author = '9TheeXD'
  s.source = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'
  s.swift_version = '5.0'
end
