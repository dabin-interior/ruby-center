# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_people') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
# 다빈 사람 (DabinPeople) - 로더
require 'sketchup.rb'
require 'extensions.rb'

module DabinPeople
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('[조명·소품] 사람', 'dabin_people/main')
    ext.description = '바닥을 클릭해 사람을 배치하면, 팔다리를 움직이며 방 안을 걸어 다닙니다. 벽을 만나면 방향을 바꿉니다.'
    ext.version     = '0.1.0'
    ext.creator     = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
