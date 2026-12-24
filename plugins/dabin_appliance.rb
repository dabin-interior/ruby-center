# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_appliance') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 가전 (DabinAppliance) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinAppliance
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[가구·가전] 가전', 'dabin_appliance/main')
    ext.description = '가전 품번을 고르면 그 품번의 실제 치수와 문 구성대로 가전을 넣습니다. (첫 버전: 삼성 키친핏 냉장고)'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
