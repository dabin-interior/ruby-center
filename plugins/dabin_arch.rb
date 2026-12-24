# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_arch') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 아치게이트 (DabinArch) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinArch
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[도어·창] 아치게이트', 'dabin_arch/main')
    ext.description = '위가 뚫린 개구부의 안쪽 옆면을 클릭하면 아치게이트(9mm 문선, 앞뒤 12mm)를 만들고 위 인방을 막는 도구'
    ext.version = '1.0.0'
    ext.creator = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
