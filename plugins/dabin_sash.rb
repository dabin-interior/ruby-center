# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_sash') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 샤시 (DabinSash) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinSash
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[도어·창] 샤시 넣기', 'dabin_sash/main')
    ext.description = '샤시 종류와 비율(1:1, 1:2, 1:2:1 …)을 정하고 개구부의 꼭짓점과 대각선 꼭짓점을 클릭하면, 그 크기와 비율에 맞춘 샤시를 넣는 도구'
    ext.version = '1.0.0'
    ext.creator = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
