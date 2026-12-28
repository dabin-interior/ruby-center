# encoding: UTF-8
# 젠다이 · 조적파티션 — 화면 아래 막대
#   도구모음 버튼 하나로 켜고, 화면 아래 막대에서 종류(인조대리석 젠다이 / 졸리컷 젠다이 / 조적파티션 / 하프파티션)를 고른다. 따로 뜨는 창은 없다.
#   롱젠다이는 따로 된 종류가 아니라, 인조대리석 젠다이·졸리컷 젠다이와 같이 켜지는 윗줄 칸이다 (둘 다 롱젠다이로 만들 수 있다).
#   젠다이: '샤워공간'을 끄면 벽 좌우로 꽉 차고, 켜면 남길 폭(− / + / 숫자 입력)을 정한다. 젠다이는 마우스가 있는 쪽 벽에 붙고, Tab 으로 모양(기둥 쪽)을 바꾼다.
#   조적파티션: 두께(− / + / 숫자 입력). 하프파티션은 젠다이 높이까지만 올라가는 조적파티션이다.
require 'json'
module Dabin
  module TileFinish
    module Jendai
      remove_const(:MODES) if const_defined?(:MODES) && !MODES.include?('long')
      MODES = %w[stone jolly long part half].freeze unless const_defined?(:MODES)

      def panel_mode
        v = Sketchup.read_default(PREF, 'p_mode', 'stone').to_s
        v = 'stone' if v == 'long'          # 예전의 '롱젠다이' 종류 = 인조대리석 + 롱젠다이 체크
        MODES.include?(v) ? v : 'stone'
      end

      # 롱젠다이 체크 (인조대리석 젠다이·졸리컷 젠다이 둘 다에 쓰는 옵션)
      def panel_long?
        return true if Sketchup.read_default(PREF, 'p_mode', 'stone').to_s == 'long'
        Sketchup.read_default(PREF, 'p_long', false) ? true : false
      end

      def panel_state
        ex = Sketchup.read_default(PREF, 'p_width', 0.0).to_f
        ex = settings[:exclude].to_f if ex <= 0
        ex = 750.0 if ex <= 0
        { 'mode' => panel_mode,
          'space' => Sketchup.read_default(PREF, 'p_space', settings[:exclude].to_f > 0) ? true : false,
          'width' => ex,
          'rside' => Sketchup.read_default(PREF, 'p_rside', '오른쪽').to_s == '왼쪽' ? '왼쪽' : '오른쪽',
          'leg' => Sketchup.read_default(PREF, 'p_leg', '왼쪽').to_s == '오른쪽' ? '오른쪽' : '왼쪽',
          'pt' => Partition.settings[:thickness].to_f }
      end

      # 창에서 정한 값을 켜져 있는 도구에 넣는다
      def apply_panel(tool)
        st = panel_state
        if tool.is_a?(Partition::Tool)
          ps = Partition.settings
          ps[:height_mode] = '젠다이 높이' if st['mode'] == 'half'
          ps[:height_mode] = '타일 높이' if st['mode'] == 'part'
          tool.instance_variable_set(:@ps, ps)
          tool.instance_variable_set(:@js, settings)
        else
          js = settings
          js[:exclude] = st['width']
          tool.instance_variable_set(:@js, js)
          tool.instance_variable_set(:@side, st['leg'])
          tool.instance_variable_set(:@exclude, st['space'] && st['width'] > 0)
          tool.instance_variable_set(:@reserve_side, st['rside'])
        end
      end

      def run(mode)
        m = Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        long = panel_long?
        if mode == 'long'
          long = true; mode = 'stone'
        end
        Sketchup.write_default(PREF, 'p_long', long)
        Sketchup.write_default(PREF, 'p_mode', mode) if MODES.include?(mode)
        case mode
        when 'part', 'half' then m.select_tool(Partition::Tool.new)
        when 'jolly' then m.select_tool(long ? LongTool.new(:jolly) : Tool.new(:jolly))
        else m.select_tool(long ? LongTool.new(:stone) : Tool.new(:stone))
        end
      end

      # 도구모음 버튼: 마지막에 쓰던 종류로 넣기 도구를 켠다 (종류·설정은 화면 아래 막대에서 고른다)
      def open_panel
        run(panel_mode)
      end

      # 예전 버튼(인조대리석 젠다이 / 졸리컷 젠다이)도 같은 도구를 켠다
      def start(mode = :stone)
        m = Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        return m.select_tool(JollyTool.new) if mode == :convert
        run(mode == :jolly ? 'jolly' : 'stone')
      end

      def tool_mode(tool)
        if tool.is_a?(Partition::Tool)
          tool.instance_variable_get(:@ps)[:height_mode] == '젠다이 높이' ? 'half' : 'part'
        else
          tool.instance_variable_get(:@jolly) ? 'jolly' : 'stone'
        end
      end

      # 막대의 칸을 눌렀을 때
      def bar_click(tool, id, view)
        st = panel_state
        case id
        when 'm_long'                         # 롱젠다이: 인조대리석·졸리컷과 같이 켜지는 칸 (다시 누르면 꺼짐)
          jm = tool.is_a?(Partition::Tool) ? 'stone' : tool_mode(tool)
          Sketchup.write_default(PREF, 'p_long', !tool.is_a?(LongTool))
          Sketchup.write_default(PREF, 'p_mode', jm)
          return run(jm)
        when /\Am_(\w+)\z/ then return run($1)
        when 'space' then Sketchup.write_default(PREF, 'p_space', !st['space'])
        when 'w-' then Sketchup.write_default(PREF, 'p_width', [st['width'] - 50.0, 50.0].max)
        when 'w+' then Sketchup.write_default(PREF, 'p_width', [st['width'] + 50.0, 20000.0].min)
        when 'rl' then Sketchup.write_default(PREF, 'p_rside', '왼쪽')
        when 'rr' then Sketchup.write_default(PREF, 'p_rside', '오른쪽')
        when 'll' then Sketchup.write_default(PREF, 'p_leg', '왼쪽')
        when 'lr' then Sketchup.write_default(PREF, 'p_leg', '오른쪽')
        when 't-' then Sketchup.write_default(Partition::PREF, 'thickness', [st['pt'] - 10.0, 10.0].max)
        when 't+' then Sketchup.write_default(Partition::PREF, 'thickness', [st['pt'] + 10.0, 1000.0].min)
        else return
        end
        apply_panel(tool)
        tool.refresh(view)
      end

      # 숫자를 치고 Enter: 젠다이는 샤워공간 남길 폭, 파티션은 두께
      def bar_number(tool, text, view)
        t = text.to_s.gsub(/[^0-9.]/, '')
        return UI.beep if t.empty?
        v = t.to_f
        if tool.is_a?(Partition::Tool)
          return UI.beep unless v >= 10 && v <= 1000
          Sketchup.write_default(Partition::PREF, 'thickness', v)
        else
          return UI.beep unless v > 0 && v <= 20000
          Sketchup.write_default(PREF, 'p_width', v)
          Sketchup.write_default(PREF, 'p_space', true) unless tool.is_a?(LongTool)
        end
        apply_panel(tool)
        tool.refresh(view)
      end

      def bar_vcb(tool)
        st = panel_state
        if tool.is_a?(Partition::Tool)
          Sketchup.vcb_label = '두께'; Sketchup.vcb_value = st['pt'].round.to_s
        else
          Sketchup.vcb_label = '샤워공간 폭'; Sketchup.vcb_value = st['space'] ? st['width'].round.to_s : '없음'
        end
      rescue StandardError
        nil
      end

      # 화면 아래 막대 (두 줄: 윗줄 = 종류, 아랫줄 = 그 종류의 설정). 밝은 바탕에 진한 글씨로 또렷하게 그린다
      module JBar
        RH = 34 unless const_defined?(:RH)
        GAP = 8 unless const_defined?(:GAP)
        PAD = 14 unless const_defined?(:PAD)
        remove_const(:FONT) if const_defined?(:FONT)
        FONT = 'Gulim'
        remove_const(:TYPES) if const_defined?(:TYPES)
        TYPES = [['m_stone', '인조대리석 젠다이', 146], ['m_jolly', '졸리컷 젠다이', 122], ['m_long', '롱젠다이', 92], ['m_part', '조적파티션', 104], ['m_half', '하프파티션', 104]].freeze

        # [id, 글자, 폭, 모양]  모양: :btn 누르는 칸 / :on 켜진 칸 / :chk 체크 칸 / :minus / :plus / :val 값 칸 / :lab 글자만
        def self.rows(tool)
          st = Jendai.panel_state
          mode = Jendai.tool_mode(tool)
          r1 = TYPES.map { |id, t, w| [id, t, w, (id == "m_#{mode}" || (id == 'm_long' && tool.is_a?(LongTool))) ? :on : :btn] }
          if tool.is_a?(Partition::Tool)
            r2 = [[nil, '두께', 40, :lab], ['t-', '', 34, :minus], [nil, st['pt'].round.to_s, 72, :val], ['t+', '', 34, :plus], [nil, 'mm', 30, :lab],
                  [nil, mode == 'half' ? '젠다이 높이까지' : '타일 높이까지', 120, :lab]]
          elsif tool.is_a?(LongTool)
            r2 = [[nil, '샤워 쪽 폭', 76, :lab], ['w-', '', 34, :minus], [nil, st['width'].round.to_s, 72, :val], ['w+', '', 34, :plus], [nil, 'mm', 30, :lab],
                  [nil, '마우스 쪽이 선반', 120, :lab]]
          else
            r2 = [['space', '샤워공간', 104, st['space'] ? :chk_on : :chk]]
            if st['space']
              r2 += [['w-', '', 34, :minus], [nil, st['width'].round.to_s, 72, :val], ['w+', '', 34, :plus], [nil, 'mm', 30, :lab]]
            else
              r2 += [[nil, '벽 좌우로 꽉 채움', 130, :lab]]
            end
            r2 += [[nil, 'Tab: 모양 바꾸기', 130, :lab]]
          end
          [r1, r2]
        end

        # 칸마다 [id, x, y, w, h, 글자, 모양] 과 바탕 상자 [x, y, w, h]
        def self.layout(view, tool)
          rs = rows(tool)
          ws = rs.map { |r| r.sum { |c| c[2] } + GAP * (r.size - 1) }
          bw = ws.max + PAD * 2; bh = RH * 2 + GAP + PAD * 2
          bx = ((view.vpwidth - bw) / 2.0).round; by = (view.vpheight - bh - 46.0).round
          cells = []
          rs.each_with_index do |r, i|
            x = bx + PAD; y = by + PAD + i * (RH + GAP)
            r.each { |id, t, w, kind| cells << [id, x, y, w, RH, t, kind]; x += w + GAP }
          end
          [cells, [bx, by, bw, bh]]
        end

        # 누른 칸의 id / 막대 바탕이면 :bar / 막대 밖이면 nil
        def self.hit(view, x, y, tool)
          cells, box = layout(view, tool)
          return nil if x < box[0] || x > box[0] + box[2] || y < box[1] || y > box[1] + box[3]
          c = cells.find { |q| q[0] && x >= q[1] && x <= q[1] + q[3] && y >= q[2] && y <= q[2] + q[4] }
          c ? c[0] : :bar
        rescue StandardError
          nil
        end

        # 모서리가 둥근 사각형의 점들
        def self.round(x, y, w, h, r)
          pts = []
          [[x + w - r, y + r, -90], [x + w - r, y + h - r, 0], [x + r, y + h - r, 90], [x + r, y + r, 180]].each do |cx, cy, a0|
            (0..5).each do |k|
              a = (a0 + 18 * k) * Math::PI / 180.0
              pts << Geom::Point3d.new(cx + r * Math.cos(a), cy + r * Math.sin(a), 0)
            end
          end
          pts
        end

        def self.fill(view, x, y, w, h, r, col, line = nil)
          pts = round(x, y, w, h, r)
          view.drawing_color = col
          view.draw2d(GL_POLYGON, pts)
          return unless line
          view.drawing_color = line
          view.line_width = 1
          view.draw2d(GL_LINE_LOOP, pts)
        end

        # 글씨는 모두 같은 글씨체·크기·굵기·색(검정)으로 쓴다
        def self.text(view, x, y, t, _col = nil, _bold = false, align = TextAlignCenter)
          view.draw_text(Geom::Point3d.new(x.round, y.round, 0), t, { font: FONT, size: 11, bold: false, color: Sketchup::Color.new(0, 0, 0), align: align })
        end

        def self.seg(view, pts, col, lw)
          view.drawing_color = col
          view.line_width = lw
          view.draw2d(GL_LINES, pts.map { |a, b| Geom::Point3d.new(a, b, 0) })
        end

        def self.draw(view, tool)
          cells, box = layout(view, tool)
          c = Sketchup::Color
          blue = c.new(20, 92, 214); dark = c.new(0, 0, 0); gray = c.new(40, 44, 52); white = c.new(255, 255, 255)
          soft = c.new(236, 240, 246); edge = c.new(196, 203, 215)
          view.line_stipple = ''
          fill(view, box[0] + 2, box[1] + 3, box[2], box[3], 12, c.new(0, 0, 0, 40))            # 옅은 그림자
          fill(view, box[0], box[1], box[2], box[3], 12, c.new(252, 253, 255), edge)
          cells.each do |_id, x, y, w, h, t, kind|
            ty = y + (h - 18) / 2.0
            case kind
            when :on
              fill(view, x, y, w, h, 7, c.new(198, 220, 255), blue)
              view.line_width = 2
              view.drawing_color = blue
              view.draw2d(GL_LINE_LOOP, round(x, y, w, h, 7))
              view.line_width = 1
              text(view, x + w / 2.0, ty, t)
            when :btn
              fill(view, x, y, w, h, 7, soft, edge)
              text(view, x + w / 2.0, ty, t, dark, true)
            when :chk, :chk_on
              on = kind == :chk_on
              fill(view, x, y, w, h, 7, on ? c.new(229, 239, 255) : soft, on ? blue : edge)
              bx = x + 12; by = y + (h - 16) / 2.0
              fill(view, bx, by, 16, 16, 3, on ? blue : white, on ? blue : gray)
              seg(view, [[bx + 3.5, by + 8.5], [bx + 7, by + 12], [bx + 7, by + 12], [bx + 13, by + 4.5]], white, 2) if on
              text(view, x + 36, ty, t, on ? blue : dark, true, TextAlignLeft)
            when :minus, :plus
              fill(view, x, y, w, h, 7, soft, edge)
              cx = x + w / 2.0; cy = y + h / 2.0
              l = [[cx - 6, cy], [cx + 6, cy]]
              l += [[cx, cy - 6], [cx, cy + 6]] if kind == :plus
              seg(view, l, dark, 2)
            when :val
              fill(view, x, y, w, h, 7, white, blue)
              text(view, x + w / 2.0, ty, t, dark, true)
            else
              text(view, x + 2, ty, t, gray, false, TextAlignLeft)
            end
          end
          view.line_width = 1
        rescue StandardError
          nil
        end
      end

      # 젠다이 도구: 막대에서 정한 값으로 시작하고, Tab·S·D·J 로 바꾼 값도 막대에 반영한다
      class Tool
        unless method_defined?(:activate_plain)
          alias_method :activate_plain, :activate
          alias_method :key_plain, :onKeyDown
          alias_method :deactivate_plain, :deactivate if method_defined?(:deactivate)
        end
        unless method_defined?(:move_plain)
          alias_method :move_plain, :onMouseMove
          alias_method :down_plain, :onLButtonDown
          alias_method :draw_plain, :draw
          alias_method :refresh_plain, :refresh
        end
        unless method_defined?(:span_plain)
          alias_method :span_plain, :hit_wall_span
        end

        # 젠다이는 마우스가 있는 쪽 벽에 붙는다 (벽의 왼쪽 절반에 있으면 왼쪽 벽에 붙고 샤워공간은 오른쪽에 남는다)
        def hit_wall_span(p, base, height, depth)
          r = span_plain(p, base, height, depth)
          @reserve_side = ((r[2] + r[3]) / 2.0 > 0 ? '오른쪽' : '왼쪽') unless is_a?(Partition::Tool)
          r
        end

        def activate
          activate_plain
          Jendai.apply_panel(self)
          status
          Jendai.bar_vcb(self)
          @model.active_view.invalidate
        end

        def deactivate(view)
          deactivate_plain(view) if respond_to?(:deactivate_plain)
          view.invalidate
        end

        def enableVCB?; true; end

        def onUserText(text, view)
          Jendai.bar_number(self, text, view)
        end

        def refresh(view)
          refresh_plain(view)
          Jendai.bar_vcb(self)
          view.invalidate
        end

        def onMouseMove(flags, x, y, view)
          if JBar.hit(view, x, y, self)
            @preview = nil
            view.tooltip = '종류와 설정을 누르세요. 숫자를 치고 Enter 로도 값이 바뀝니다.'
            return view.invalidate
          end
          move_plain(flags, x, y, view)
        end

        def onLButtonDown(flags, x, y, view)
          id = JBar.hit(view, x, y, self)
          return Jendai.with_master(self, x, y, view) { down_plain(flags, x, y, view) } unless id
          Jendai.bar_click(self, id, view) unless id == :bar
        end

        def draw(view)
          draw_plain(view)
          JBar.draw(view, self)
        end

        def onKeyDown(key, repeat, flags, view)
          r = key_plain(key, repeat, flags, view)
          if r && !(repeat > 1)
            Sketchup.write_default(PREF, 'p_leg', @side)
            Sketchup.write_default(PREF, 'p_rside', @reserve_side)
            Sketchup.write_default(PREF, 'p_space', @exclude ? true : false) if [83, 115].include?(key)
            Sketchup.write_default(PREF, 'p_mode', @jolly ? 'jolly' : 'stone') if [74, 106].include?(key)
            Jendai.bar_vcb(self)
            view.invalidate
          end
          r
        end
      end

      # 롱젠다이: ㄱ자 젠다이에서 바닥까지 내려오는 쪽이 샤워공간을 지나 벽 끝까지 쭉 가는 모양 (벽 좌우로 꽉 참)
      #   마우스가 있는 쪽이 떠 있는 선반, 반대쪽(샤워공간 쪽)이 바닥까지 내려오는 부분이다
      class LongTool < Tool
        remove_method(:down_plain) if instance_methods(false).include?(:down_plain)     # 예전 방식의 흔적 지움
        def status
          Sketchup.set_status_text("롱젠다이 | 클릭: 생성 / J: 마감(#{@jolly ? '졸리컷' : '인조대리석'}) / B: 바닥 지정 / Esc: 취소", SB_PROMPT)
        end

        def build(p)
          return nil unless p && p[:kind] == :wall
          base = @datum || detect_floor(p)
          return nil unless base
          height = @js[:height].to_f.mm; depth = @js[:depth].to_f.mm; bridge = @js[:bridge].to_f.mm
          anchor, u, lo, hi, bounded = hit_wall_span(p, base, height, depth)
          span = hi - lo
          return nil unless span > 10.mm
          shower = @js[:exclude].to_f.mm.to_f
          shower = 750.mm.to_f if shower <= 0
          rest = span - shower
          ratio = @js[:leg].to_f / 100.0
          # 벽이 샤워공간 폭보다 짧으면 그냥 비율대로 나눈다
          leg = rest > 10.mm ? shower + rest * ratio : span * ratio
          side = @reserve_side          # 바닥까지 내려오는 쪽 = 샤워공간 쪽 (마우스 반대쪽)
          cut = @jolly ? @js[:cut].to_f.mm : 0.0
          dims = [span.to_f, height.to_f, depth.to_f, bridge.to_f, leg.to_f, side, cut.to_f]
          faces = J.faces(*dims)
          margins = [bounded[0] ? 0.0 : 10.mm.to_f, bounded[1] ? 0.0 : 10.mm.to_f]
          cap = @jolly ? [] : Jendai.cap_faces(dims, *margins)
          o = G.add(anchor, G.mul(u, lo))
          tr = Geom::Transformation.axes(Geom::Point3d.new(o), Geom::Vector3d.new(u), Geom::Vector3d.new(p[:normal]), Z_AXIS)
          { dims: dims, faces: faces, tr: tr, cap: cap, margins: margins, body_world: Jendai.points(faces, tr), cap_world: Jendai.points(cap, tr),
            world: Jendai.points(faces + cap, tr), span: span, reserve: 0.0, master: TileFinish.finish_master?(p[:root]) ? p[:root] : nil,
            long: rest > 10.mm, shower: shower }          # 롱젠다이라는 표시와 샤워공간 폭 (소스 보관함이 욕실장 길이를 맞출 때 읽는다)
        rescue StandardError => e
          puts "롱젠다이 preview: #{e.message}"
          nil
        end
      end
    end

    module Partition
      # 예전 조적파티션 버튼도 같은 도구를 켠다
      def start
        Jendai.run(Jendai.panel_mode == 'half' ? 'half' : 'part')
      end

      class Tool
        unless method_defined?(:pt_activate_plain)
          alias_method :pt_activate_plain, :activate
          alias_method :pt_key_plain, :onKeyDown
        end
        unless method_defined?(:pt_move_plain)
          alias_method :pt_move_plain, :onMouseMove
          alias_method :pt_down_plain, :onLButtonDown
        end

        def activate
          pt_activate_plain
          Jendai.apply_panel(self)
          status
          Jendai.bar_vcb(self)
          @model.active_view.invalidate
        end

        def onMouseMove(flags, x, y, view)
          if Jendai::JBar.hit(view, x, y, self)
            @preview = nil
            view.tooltip = '종류와 두께를 누르세요. 숫자를 치고 Enter 로도 두께가 바뀝니다.'
            return view.invalidate
          end
          pt_move_plain(flags, x, y, view)
        end

        def onLButtonDown(flags, x, y, view)
          id = Jendai::JBar.hit(view, x, y, self)
          return Jendai.with_master(self, x, y, view) { pt_down_plain(flags, x, y, view) } unless id
          Jendai.bar_click(self, id, view) unless id == :bar
        end

        def onKeyDown(key, repeat, flags, view)
          r = pt_key_plain(key, repeat, flags, view)
          if r && [72, 104].include?(key) && !(repeat > 1)
            Sketchup.write_default(Jendai::PREF, 'p_mode', @ps[:height_mode] == '젠다이 높이' ? 'half' : 'part')
            view.invalidate
          end
          r
        end
      end
    end
    # ---------------------------------------------------------------
    # (1) 젠다이·조적파티션은 그 방의 타일 묶음 안에 만든다 (맨벽을 눌러도 따로 된 묶음을 새로 만들지 않는다)
    # (2) 만든 조적파티션·젠다이를 직접 고쳤을 때(예: 푸시풀로 니치를 팠을 때), 그 그룹 편집에서 나오면
    #     고친 모양대로 졸리컷(모서리 2mm)을 다시 맞춘다.
    # ---------------------------------------------------------------
    module Jendai
      # 그 자리의 타일 묶음 (없으면 nil)
      def near_master(model, hit)
        mg = 100.0.mm
        ms = TileFinish.finish_groups(model).select { |q| TileFinish.finish_master?(q) && !q.locked? }
        near = ms.select do |q|
          b = q.bounds
          hit[0] > b.min.x - mg && hit[0] < b.max.x + mg && hit[1] > b.min.y - mg && hit[1] < b.max.y + mg && hit[2] > b.min.z - mg && hit[2] < b.max.z + mg
        end
        near.min_by { |q| q.bounds.diagonal }
      end

      # 클릭해서 만들 때: 누른 면이 타일이 아니어도 가까운 타일 묶음에 넣는다
      def with_master(tool, x, y, view)
        old = tool.instance_variable_get(:@target)
        begin
          if old.nil? || !old.valid?
            p = tool.pick_any(x, y, view)
            m = p && p[:hit] ? near_master(view.model, p[:hit]) : nil
            tool.instance_variable_set(:@target, m) if m
          end
          yield
        ensure
          tool.instance_variable_set(:@target, old)
        end
      end

      module Refit
        extend self
        G = Geometry; Q = JoinGeometry
        CUT = 2.0

        # 점이 닫힌 덩어리 안에 있는지 (삼각형들에 +x 방향 반직선을 쏴서 만나는 횟수가 홀수면 안)
        def inside?(tris, p)
          n = 0
          tris.each do |a, b, c|
            ymin = [a[1], b[1], c[1]].min; ymax = [a[1], b[1], c[1]].max
            next if p[1] < ymin || p[1] > ymax
            zmin = [a[2], b[2], c[2]].min; zmax = [a[2], b[2], c[2]].max
            next if p[2] < zmin || p[2] > zmax
            d1 = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
            next if d1.abs < 1e-12
            u = ((p[1] - a[1]) * (c[2] - a[2]) - (p[2] - a[2]) * (c[1] - a[1])) / d1
            v = ((b[1] - a[1]) * (p[2] - a[2]) - (b[2] - a[2]) * (p[1] - a[1])) / d1
            next if u < 0 || v < 0 || u + v > 1
            x = a[0] + u * (b[0] - a[0]) + v * (c[0] - a[0])
            n += 1 if x > p[0]
          end
          n.odd?
        end

        # 그룹의 지금 모양을 상자들로 읽는다 (직각 모양만. 졸리컷으로 깎인 2mm 띠는 원래 모양으로 채워서 읽는다)
        def read_boxes(g)
          faces = g.entities.grep(Sketchup::Face)
          return nil if faces.empty?
          return nil if g.entities.grep(Sketchup::Edge).any? { |e| e.faces.size != 2 }
          cut = CUT.mm.to_f
          tris = []
          faces.each do |f|
            n = f.normal.to_a.map(&:abs).sort
            straight = n[2] > 0.999
            bevel = n[0] < 0.01 && (n[1] - n[2]).abs < 0.01
            return nil unless straight || bevel
            mesh = f.mesh(0); pts = mesh.points.map { |q| q.to_a.map(&:to_f) }
            mesh.polygons.each { |poly| tris << poly.map { |i| pts[i.abs - 1] } }
          end
          vs = g.entities.grep(Sketchup::Edge).flat_map { |e| e.vertices }.uniq.map { |v| v.position.to_a.map(&:to_f) }
          axes = 3.times.map do |i|
            a = vs.map { |v| v[i] }.sort
            out = []
            a.each { |x| out << x if out.empty? || x - out.last > 1e-5 }
            out
          end
          return nil if axes.any? { |a| a.size < 2 } || axes.map { |a| a.size - 1 }.inject(:*) > 60000
          thin = axes.map { |a| a.each_cons(2).map { |p, q| q - p <= cut + 1e-4 } }
          nx, ny, nz = axes.map { |a| a.size - 1 }
          occ = {}
          nx.times do |i|
            next if thin[0][i]
            ny.times do |j|
              next if thin[1][j]
              nz.times do |k|
                next if thin[2][k]
                # 칸 한가운데는 면을 나눈 대각선 위에 딱 걸릴 수 있어서, 조금 비켜난 점으로 본다
                c = [axes[0][i] + (axes[0][i + 1] - axes[0][i]) * 0.5, axes[1][j] + (axes[1][j + 1] - axes[1][j]) * 0.37, axes[2][k] + (axes[2][k + 1] - axes[2][k]) * 0.41]
                occ[[i, j, k]] = true if inside?(tris, c)
              end
            end
          end
          return nil if occ.empty?
          # 졸리컷 띠(2mm 이하 칸)는 옆의 두꺼운 칸이 차 있으면 차 있는 것으로 본다
          3.times do |ax|
            n = [nx, ny, nz]
            add = {}
            occ.each_key do |id|
              [-1, 1].each do |s|
                t = id.dup
                loop do
                  t = t.dup; t[ax] += s
                  break if t[ax] < 0 || t[ax] >= n[ax] || !thin[ax][t[ax]]
                  add[t] = true
                end
              end
            end
            occ.merge!(add)
          end
          # x 방향으로 이어진 칸은 한 상자로 묶는다
          boxes = []
          ny.times do |j|
            nz.times do |k|
              i = 0
              while i < nx
                if occ[[i, j, k]]
                  i2 = i
                  i2 += 1 while i2 + 1 < nx && occ[[i2 + 1, j, k]]
                  boxes << [[axes[0][i], axes[1][j], axes[2][k]], [axes[0][i2 + 1], axes[1][j + 1], axes[2][k + 1]]]
                  i = i2 + 1
                else
                  i += 1
                end
              end
            end
          end
          boxes
        end

        # 손으로 고친 그룹이면 졸리컷을 다시 맞춘다. 고친 것이 없으면 아무것도 하지 않는다. 돌려주는 것: 맞췄으면 true
        def fix(g)
          return false unless g.is_a?(Sketchup::Group) && g.valid? && !g.locked?
          old = Join.boxes(g)
          return false unless old
          cut = [Join.cut(g), 0.0].max
          was = Q.volume(Q.faces(old, cut))
          now = g.volume
          return false if now <= 0 || (now - was).abs < 1e-3          # 그대로면 손대지 않는다
          bs = read_boxes(g)
          return false unless bs
          m = g.model
          TileFinish.crumb('졸리컷 맞추기 시작') if TileFinish.respond_to?(:crumb)
          m.start_operation('졸리컷 맞추기', true)
          begin
            g.make_unique
            Join.rebuild(g, bs, CUT.mm.to_f)
            m.commit_operation
            TileFinish.crumb('졸리컷 맞추기 끝') if TileFinish.respond_to?(:crumb)
            true
          rescue StandardError => e
            m.abort_operation
            puts "졸리컷 맞추기 실패: #{e.message}"
            false
          end
        end

        # 그룹 편집에서 나올 때를 본다 (가볍게: 경로가 바뀔 때만 한 번)
        class Watch < Sketchup::ModelObserver
          def onActivePathChanged(model)
            path = (model.active_path || []).to_a
            prev = @prev || []
            @prev = path
            return unless path.size < prev.size
            left = prev[path.size..-1].select { |e| e.is_a?(Sketchup::Group) && e.valid? && Join.boxes(e) }
            return if left.empty?
            UI.start_timer(0, false) { left.each { |g| Refit.fix(g) if g.valid? } }
          rescue StandardError => e
            puts "졸리컷 감시: #{e.message}"
          end
        end

        class AppWatch < Sketchup::AppObserver
          def onNewModel(model); Refit.attach(model); end
          def onOpenModel(model); Refit.attach(model); end
        end

        def attach(model)
          @seen ||= {}
          return if model.nil? || @seen[model.object_id]
          @seen[model.object_id] = true
          # 감시 객체는 꼭 붙잡아 둔다. 붙잡아 두지 않으면 루비가 치워 버린 뒤 스케치업이 그것을 부르다가 꺼질 수 있다
          @keep ||= []
          w = Watch.new
          @keep << w
          model.add_observer(w)
        end

        def install
          return if @installed
          @installed = true
          @keep ||= []
          aw = AppWatch.new
          @keep << aw
          Sketchup.add_observer(aw)
          attach(Sketchup.active_model)
        end
      end
    end
    Jendai::Refit.install
  end
end
