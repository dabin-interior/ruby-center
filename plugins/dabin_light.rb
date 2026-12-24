# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_light') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 조명 (DabinLight) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinLight
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[조명·소품] 소스넣기', 'dabin_light/main')
    ext.description = '조명 종류와 크기를 고른 뒤 천장을 클릭하면, 타공(개구부)을 내고 조명을 넣습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
