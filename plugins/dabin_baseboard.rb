# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_baseboard') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 걸레받이 (DabinBaseboard) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinBaseboard
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[마감] 걸레받이', 'dabin_baseboard/main')
    ext.description = '벽 아래 가로선에 마우스를 올리면 좌우 끝을 인식해 걸레받이를 미리 보여주고, 클릭하면 넣습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
