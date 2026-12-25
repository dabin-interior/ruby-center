# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_finish') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
require 'sketchup.rb'
require 'extensions.rb'

module DabinFinish
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('마감재', 'dabin_finish/main')
    ext.description = '실제 도배지·마루·타일 제품을 실제 크기 그대로 면에 입힙니다.'
    ext.version     = '1.0.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
