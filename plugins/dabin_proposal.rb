# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_proposal') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 제안서 (DabinProposal) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinProposal
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[제안·영상] 제안서', 'dabin_proposal/main')
    ext.description = '스케치업 화면을 자동으로 캡처해 평면도·아이소메트릭·조명 배치도·구역별 마감재/조명/재사용 표가 들어간 인테리어 제안서(A4 가로)를 만드는 도구'
    ext.version = '0.1.0'
    ext.creator = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
