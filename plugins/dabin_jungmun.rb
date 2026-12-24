# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_jungmun') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 중문 (DabinJungmun) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinJungmun
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[도어·창] 중문', 'dabin_jungmun/main')
    ext.description = '개구부 옆면을 클릭하면 옵션에 맞춰 중문(3연동 등)을 치수에 맞게 그려 넣습니다.'
    ext.version     = '1.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
