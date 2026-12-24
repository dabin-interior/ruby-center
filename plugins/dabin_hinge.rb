# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_hinge') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 경첩자리 (DabinHinge) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinHinge
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[벽·천장] 경첩자리', 'dabin_hinge/main')
    ext.description = '벽 끝 면을 클릭하면 맞은편 벽에서 경첩자리(기본 30)가 튀어나옵니다. 방향키로 치수, 탭으로 나오는 쪽을 바꿉니다.'
    ext.version = '1.0.0'
    ext.creator = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
