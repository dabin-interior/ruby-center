# encoding: UTF-8
# --- 설치센터 사용 등록 확인 (배포할 때 자동으로 붙는다) ---
begin
  _dc = File.join(File.dirname(__FILE__), 'dabin_center', 'lic.rb')
  load _dc if !defined?(DabinCenter::Lic) && File.exist?(_dc)
rescue Exception
  nil
end
return unless defined?(DabinCenter::Lic) && (DabinCenter::Lic.respond_to?(:allowed?) ? DabinCenter::Lic.allowed?('dabin_lintel') : DabinCenter::Lic.ok?)
# -----------------------------------------------------------
require 'sketchup.rb'
require 'extensions.rb'

module DabinLintel
  PLUGIN_ROOT = File.dirname(__FILE__)
  unless defined?(@extension_loaded) && @extension_loaded
    ext = SketchupExtension.new('[벽·천장] 인방막기',
                                File.join(PLUGIN_ROOT, 'dabin_lintel', 'main.rb'))
    ext.description = '뚫린 인방(문 윗부분)의 안쪽 면을 클릭하면 반대쪽까지 채워서 막는 도구'
    ext.version = '1.0.0'
    ext.creator = '다빈인테리어'
    Sketchup.register_extension(ext, true)
    @extension_loaded = true
  end
end
