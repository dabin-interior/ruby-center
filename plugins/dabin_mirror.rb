# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_mirror') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 거울 (DabinMirror) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinMirror
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('거울', 'dabin_mirror/main')
    ext.description = '벽에 그려 둔 네모를 클릭하면 그 크기대로 거울을 만듭니다. 직각 · 아치 · 비정형(물결 · 조약돌 · 구름), 두께 8mm.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
