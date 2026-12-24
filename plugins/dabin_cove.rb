# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_cove') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 간접등 (DabinCove) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinCove
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[조명·소품] 간접등', 'dabin_cove/main')
    ext.description = '상부장 하단·신발장 하단·커튼박스처럼 등기구가 안 보이는 간접등을, 빛 띠와 빛 번짐으로 표현해 넣습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
