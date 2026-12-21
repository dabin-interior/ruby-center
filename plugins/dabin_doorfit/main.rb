# encoding: UTF-8
require 'sketchup.rb'

module DabinDoorFit
  def self.plugin_dir
    File.dirname(__FILE__)
  end

  def self.menu
    @menu ||= UI.menu('Extensions').add_submenu('문 넣기')
  end

  # 불러오기 결과를 기록해 두어 문제가 생기면 원인을 볼 수 있게 한다
  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end
end

%w[license tool].each do |f|
  begin
    load File.join(File.dirname(__FILE__), f + '.rb')
    DabinDoorFit.log("불러옴: #{f}")
  rescue Exception => e
    DabinDoorFit.log("오류: #{f} #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
  end
end
