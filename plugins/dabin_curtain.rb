# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_curtain') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 커튼 (DabinCurtain) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinCurtain
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[조명·소품] 커튼', 'dabin_curtain/main')
    ext.description = '벽에 마우스를 올리면 양옆 벽까지 폭을 인식해 물결 커튼을 만들고, 창호 앞에 블라인드를 답니다. 버튼으로 열고 닫습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
