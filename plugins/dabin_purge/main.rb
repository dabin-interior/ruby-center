# encoding: UTF-8
# 다빈 정리: 모델 안에서 쓰이지 않는 것(컴포넌트·그룹 정의, 재질·텍스처, 태그, 스타일)을 버튼 한 번으로 지운다.
# 화면에 놓여 있는 것은 건드리지 않는다. 되돌리기(Ctrl+Z) 한 번으로 되돌릴 수 있다.
require 'sketchup.rb'

module DabinPurge
  def self.count(model)
    { '컴포넌트·그룹' => model.definitions.size, '재질·텍스처' => model.materials.size, '태그' => model.layers.size, '스타일' => model.styles.size }
  end

  def self.run
    model = Sketchup.active_model
    before = count(model)
    model.start_operation('안 쓰는 것 지우기', true)
    begin
      # 컴포넌트를 지우면 거기서만 쓰이던 재질·태그가 새로 '안 쓰는 것'이 되므로, 더 줄지 않을 때까지 되풀이한다
      5.times do
        was = count(model).values.inject(:+)
        model.definitions.purge_unused
        model.materials.purge_unused
        model.layers.purge_unused
        model.styles.purge_unused
        break if count(model).values.inject(:+) == was
      end
      model.commit_operation
    rescue StandardError => e
      model.abort_operation
      Sketchup.status_text = "지우지 못했습니다: #{e.message}"
      UI.beep
      return
    end
    after = count(model)
    parts = before.map { |k, v| v - after[k] > 0 ? "#{k} #{v - after[k]}개" : nil }.compact
    msg = parts.empty? ? '안 쓰는 것이 없습니다. (지운 것 없음)' : "안 쓰는 것을 지웠습니다: #{parts.join(', ')}  (Ctrl+Z 로 되돌릴 수 있습니다)"
    Sketchup.status_text = msg
    begin
      @ext ||= SketchupExtension.new('다빈 정리', 'dabin_purge/main')
      n = UI::Notification.new(@ext, msg)
      n.show
    rescue StandardError
      nil       # 알림을 못 띄우는 판이면 화면 아래 상태줄 글만 남긴다
    end
  end

  unless file_loaded?(__FILE__)
    cmd = UI::Command.new('안 쓰는 것 지우기') { DabinPurge.run }
    ic = File.join(File.dirname(__FILE__), 'icon.png')
    cmd.small_icon = ic
    cmd.large_icon = ic
    cmd.tooltip = '안 쓰는 것 지우기'
    cmd.status_bar_text = '모델에서 쓰이지 않는 컴포넌트·재질·텍스처·태그·스타일을 한 번에 지웁니다.'
    tb = UI::Toolbar.new('다빈 정리')
    tb.add_item(cmd)
    tb.restore
    UI.menu('Extensions').add_item(cmd)
    file_loaded(__FILE__)
  end
end
