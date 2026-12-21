# encoding: UTF-8
require 'sketchup.rb'

module DabinJungmun
  FILES = %w[license core gen ui] unless defined?(FILES)

  def self.load_all
    FILES.each do |f|
      begin
        load File.join(File.dirname(__FILE__), f + '.rb')
        log("불러옴: #{f}") if respond_to?(:log)
      rescue Exception => e
        msg = "오류: #{f} #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}"
        respond_to?(:log) ? log(msg) : nil
      end
    end
  end

  load_all
end
