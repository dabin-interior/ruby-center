# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_tour') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 [제안·영상] 둘러보기 (DabinTour) - 로더
require 'sketchup.rb'
load File.join(File.dirname(__FILE__), 'dabin_tour', 'main.rb')
