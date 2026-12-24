# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_partition') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 유리파티션 (DabinPartition) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinPartition
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[도어·창] 유리파티션', 'dabin_partition/main')
    ext.description = '그려 둔 면을 고르고 누르면, 그 면 모양대로 유리파티션(벽·천장·바닥에 닿는 변에 ㄷ자 프레임 + 유리)을 만드는 도구'
    ext.version = '1.0.0'
    ext.creator = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
