# encoding: UTF-8
# 화면 아래 막대가, 휠·Shift 로 화면을 돌리거나 옮기는 동안에도 사라지지 않게 한다.
#   화면을 돌리는 동안에는 스케치업이 도구의 그리기를 멈추므로, 그동안만 오버레이(스케치업 2023부터)로 같은 막대를 그린다.
module Dabin
  module TileFinish
    # 발자국 기록: 스케치업이 갑자기 꺼졌을 때 직전에 무엇을 하고 있었는지 알 수 있게, 굵직한 순간만 한 줄씩 적어 둔다 (마우스 이동마다 적지 않으므로 가볍다)
      def self.crumb(msg)
      dir = File.join(File.dirname(__FILE__), '_info')
      Dir.mkdir(dir) unless File.directory?(dir)
      pth = File.join(dir, 'crumb.txt')
      File.delete(pth) if File.exist?(pth) && File.size(pth) > 200_000
      File.open(pth, 'a:UTF-8') { |f| f.puts("#{Time.now.strftime('%m-%d %H:%M:%S')} #{msg}") }
    rescue StandardError
      nil
    end

    module BarKeep
      ID = 'dabin.tile_finish.bar' unless const_defined?(:ID)
      if defined?(Sketchup::Overlay)
        class Ov < Sketchup::Overlay
          attr_accessor :painter
          def initialize
            super(ID, '타일 마감 — 화면 아래 막대', description: '화면을 돌리는 동안에도 화면 아래 설정 막대를 보여 줍니다.')
          end

          def draw(view)
            @painter.call(view) if @painter
          rescue StandardError
            nil
          end
        end
      end

      def self.hold(model, &blk)
        return unless defined?(Sketchup::Overlay) && model.respond_to?(:overlays)
        @ov ||= {}
        ov = @ov[model.object_id]
        unless ov
          ov = Ov.new
          model.overlays.add(ov)
          @ov[model.object_id] = ov
        end
        TileFinish.crumb('막대 유지 켬 (화면 돌리기 시작)')
        ov.painter = blk
        ov.enabled = true
      rescue StandardError => e
        puts "막대 유지: #{e.message}"
      end

      def self.release(model)
        ov = @ov && @ov[model.object_id]
        return unless ov
        ov.painter = nil
        ov.enabled = false
        TileFinish.crumb('막대 유지 끔 (화면 돌리기 끝)')
      rescue StandardError
        nil
      end

      # 도구에 끼워 넣는 부분: 화면을 돌리기 시작하면 막대를 오버레이로 넘기고, 돌아오면 거둔다
      module Keep
        def suspend(view)
          super if defined?(super)
          tool = self
          BarKeep.hold(view.model) { |v| tool.bar_paint(v) }
          view.invalidate
        end

        def resume(view)
          BarKeep.release(view.model)
          super if defined?(super)
        end
      end
    end

    class FinishTool
      prepend BarKeep::Keep
      def bar_paint(view)
        Bar.draw(view, '벽 마감 높이', height_label)
        Drain::DBar.draw(view, 'tile', DrainEntry::LIFT) if defined?(Drain::DBar)
      end
    end

    module Jendai
      class Tool
        def bar_paint(view); JBar.draw(view, self); end
      end
    end

    module Bath
      class Tool
        prepend BarKeep::Keep
        def bar_paint(view); BBar.draw(view); end
      end
    end

    module Drain
      class Tool
        prepend BarKeep::Keep
      end
    end

    module Entry
      class SillTool
        def bar_paint(_view); end          # 문턱 도구에는 막대가 없다
      end
    end
  end
end
