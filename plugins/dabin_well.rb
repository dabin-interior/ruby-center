# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_well') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 우물천장 (DabinWell) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinWell
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[벽·천장] 우물천장', 'dabin_well/main')
    ext.description = '천장에 마우스를 올리면 우물천장(등박스)을 미리 보여주고, 클릭하면 천장을 파서 만듭니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
