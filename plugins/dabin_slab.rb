# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_slab') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 천장·바닥 (DabinSlab) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinSlab
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[벽·천장] 천장·바닥', 'dabin_slab/main')
    ext.description = '벽으로 둘러싸인 빈 방에 마우스를 올리면 테두리를 알아서 인식해 천장(300)이나 바닥(200)을 만듭니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
