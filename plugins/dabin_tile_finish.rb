# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_tile_finish') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
require 'sketchup.rb'
require 'extensions.rb'
module Dabin
  module TileFinish
    unless file_loaded?(__FILE__)
      ext = SketchupExtension.new('[마감] 타일 마감', 'dabin_tile_finish/main')
      ext.description = '타일 마감층 및 ㄱ자 젠다이, 졸리컷, 인조대리석 상판 및 조적파티션을 생성합니다.'
      ext.version = '1.11.0'
      ext.creator = 'DABIN INTERIOR DESIGN'
      ext.copyright = '2026 DABIN INTERIOR DESIGN'
      Sketchup.register_extension(ext, true)
      file_loaded(__FILE__)
    end
  end
end
