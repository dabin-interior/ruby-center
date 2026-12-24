# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_furniture') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 가구 (DabinFurniture) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinFurniture
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[가구·가전] 가구', 'dabin_furniture/main')
    ext.description = '통·문·옆 마감(EP)·몰딩·목대·선반을 칸마다 골라 가구를 만듭니다. 첫 버전은 상부장입니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
