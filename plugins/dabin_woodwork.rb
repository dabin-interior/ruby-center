# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_woodwork') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 목공 (DabinWoodwork) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinWoodwork
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('목공', 'dabin_woodwork/main')
    ext.description = '벽에 그려 둔 네모를 클릭하면 그 크기대로 TV 반매립 벽을 만듭니다. 디자인 3가지, 벽 끝 라운드, 필름(메지)·도장 마감을 고를 수 있습니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
