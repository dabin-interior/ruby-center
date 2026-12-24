# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_doorfit') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 문 넣기 (DabinDoorFit) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinDoorFit
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[도어·창] 문 넣기', 'dabin_doorfit/main')
    ext.description = '벽 개구부의 경첩 쪽 꼭지점을 클릭하면 문·문틀 소스를 벽두께와 개구부 크기에 맞춰 넣습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
