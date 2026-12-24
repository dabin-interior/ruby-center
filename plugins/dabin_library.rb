# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_library') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 소스 보관함 (DabinLibrary) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinLibrary
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[조명·소품] 소스 보관함', 'dabin_library/main')
    ext.description = '자주 쓰는 소스를 탭(폴더)별로 모아 두고, 다른 작업에서 바로 불러와 넣습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
