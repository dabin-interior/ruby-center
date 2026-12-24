# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_wall_tracer') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 벽라인 그리기 - 확장 프로그램 등록 파일
require 'sketchup.rb'
require 'extensions.rb'

module DabinWallTracer
  unless file_loaded?(__FILE__)
    ex = SketchupExtension.new('벽라인 그리기', File.join('dabin_wall_tracer', 'main'))
    ex.description = '오늘의집 도면 이미지에서 벽만 골라 테두리를 따라 벽 면/벽체를 자동으로 만듭니다.'
    ex.version     = '1.9.2'
    ex.creator     = '다빈인테리어'
    ex.copyright   = '2026 다빈인테리어'
    Sketchup.register_extension(ex, true)
    file_loaded(__FILE__)
  end
end
