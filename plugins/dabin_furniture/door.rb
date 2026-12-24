# encoding: UTF-8
# 가구: 창고장 도어(드레스룸 도어 겸용) · 페이크 도어 탭
#   창고장 도어 = 통(몸통) 없이 개구부에 문틀(좌·우·위 18T)과 가구 문짝만 다는 것
#   페이크 도어 = 열리지 않는 고정 문짝. 문짝이 문틀 앞을 다 덮어서 앞에서는 문짝만 보인다 (문틀은 문짝 뒤)
#   넣는 법은 샤시·중문과 같다: 한 꼭짓점을 클릭하고 대각선 꼭짓점을 클릭하면 그 크기대로 들어간다 (박스를 그릴 필요 없음)
module DabinFurniture
  module Door
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    NAMES = { 'gdoor' => '창고장 도어', 'fake' => '페이크 도어' }.freeze unless defined?(NAMES)
    DT = 18.0          # 문짝 두께
    ET = 18.0          # 문틀 두께
    GAP = 3.0          # 문짝 사이 · 문틀과의 틈
    FLOOR = 5.0        # 문짝 밑 틈 (바닥에서)
    INSET = 10.0       # 창고장 도어: 문틀(몰딩)이 문짝 앞면보다 앞으로 나온 길이 (문짝은 벽면과 일직선, 문틀만 튀어나온다)
    MAXW = 600.0       # 자동으로 나눌 때 문짝 한 짝의 최대 폭

    # 지금 고른 종류 (도어 탭 안에서 고른다)
    def self.kind
      k = Sketchup.read_default(DICT, 'door_kind', 'gdoor').to_s
      NAMES.key?(k) ? k : 'gdoor'
    end

    # 손잡이: 없음 / 붙박이장과 같은 플랩 손잡이 2종 (문 옆날에 붙는 흰색)
    def self.handles
      { 'none' => '없음' }.merge(Closet::HANDLES)
    end

    def self.handle
      h = Sketchup.read_default(DICT, 'door_handle', 'none').to_s
      handles.key?(h) ? h : 'none'
    end

    def self.opts(kind)
      dp = Sketchup.read_default(DICT, "#{kind}_depth", 100.0).to_f
      { kind: kind, n: [Sketchup.read_default(DICT, "#{kind}_n", 0).to_i, 0].max,
        frame: Sketchup.read_default(DICT, "#{kind}_frame", '1').to_s != '0',
        depth: [[dp, 20.0].max, 600.0].min,       # 문틀 깊이 (앞면에서 뒤까지 전체)
        handle: Door.handle }
    end

    # 계산. 돌려주는 것: { parts: [[이름, 종류, x0, x1, d0, d1, z0, z1]], info:, notes:, error: }
    #   x = 가로(왼쪽 0), d = 깊이(뒤 0 → 앞 dd), z = 높이(바닥 0)
    def self.calc(o, w, h, dd)
      out = { parts: [], plates: [], info: { n: 0, doors: [], frame: [], hands: [] }, notes: [], error: nil }
      fake = o[:kind] == 'fake'
      return out.merge(error: '박스가 너무 작습니다 (가로 300 · 높이 300 이상이어야 합니다).') if w < 300.0 || h < 300.0
      fr = o[:frame]
      fr = false if fake && dd - DT < 2.0                  # 페이크 도어: 문짝 뒤에 문틀이 들어갈 깊이가 없으면 문짝만
      # 창고장 도어 = 문짝이 문틀 안에 들어간다 (문틀이 앞에서 보인다)
      # 페이크 도어 = 문짝이 문틀 앞을 다 덮는다 (앞에서는 문짝만 보이고, 문틀은 문짝 뒤에 있다)
      x0 = fake ? 0.0 : (fr ? ET + GAP : GAP)
      x1 = fake ? w : w - (fr ? ET + GAP : GAP)
      z0 = FLOOR
      z1 = fake ? h : h - (fr ? ET + GAP : GAP)
      span = x1 - x0
      n = o[:n].to_i
      n = [(span / MAXW).ceil, 1].max if n < 1
      n = [[n, 1].max, [(span / 200.0).floor, 1].max].min
      dw = (span - GAP * (n - 1)) / n
      return out.merge(error: '문짝이 들어갈 자리가 없습니다.') if dw < 100.0 || z1 - z0 < 100.0
      df1 = fake ? dd : [dd - (fr ? INSET : 0.0), DT].max       # 문짝 앞면
      df0 = df1 - DT
      if fr
        fd = fake ? dd - DT : dd                              # 문틀 앞선 (페이크 도어는 문짝 뒤까지만)
        out[:parts] << ['문틀 (좌)', :ep, 0.0, ET, 0.0, fd, 0.0, h] << ['문틀 (우)', :ep, w - ET, w, 0.0, fd, 0.0, h] << ['문틀 (위)', :ep, ET, w - ET, 0.0, fd, h - ET, h]
        out[:info][:frame] = fake ? [] : [[0.0, ET, 0.0, h], [w - ET, w, 0.0, h], [ET, w - ET, h - ET, h]]      # 앞에서 보이는 문틀만 그림에 그린다
      end
      n.times do |k|
        a = x0 + k * (dw + GAP); b = a + dw
        out[:parts] << [fake ? "고정 문짝 #{k + 1}" : "문 #{k + 1}", :door, a, b, df0, df1, z0, z1]
        out[:info][:doors] << [a, b, z0, z1]
        # 손잡이 (붙박이장과 같은 규칙): 두 짝씩 마주 여는 것으로 보고 오른쪽 문의 여는 쪽 날에 하나. 짝이 없는 마지막 한 짝은 오른쪽 날에
        sh = Closet::SHAPES[o[:handle].to_s]
        next unless sh && o[:handle].to_s != 'none'
        pair_right = k.odd?
        alone = k.even? && k == n - 1
        next unless pair_right || alone
        e = pair_right ? a : b; sg = pair_right ? 1.0 : -1.0
        hl = [sh[:len], z1 - z0 - 200.0].min
        next if hl < 40.0
        hz = [[1000.0, z0 + hl / 2.0 + 60.0].max, z1 - hl / 2.0 - 60.0].min
        out[:plates] << { name: "#{fake ? '고정 문짝' : '문'} #{k + 1} #{sh[:name]}", e: e, sg: sg, df: df1, z0: hz - hl / 2.0, z1: hz + hl / 2.0, shape: sh }
        out[:info][:hands] << [e, sg, hz - hl / 2.0, hz + hl / 2.0]
      end
      out[:info].merge!(n: n, dw: dw, df: df1, auto: o[:n].to_i < 1)
      out[:notes] << "#{fake ? '고정 문짝' : '문짝'} #{n}짝 · 한 짝 #{dw.round(1)} × #{(z1 - z0).round(1)} × #{DT.round}T"
      out[:notes] << (fake ? "문짝 뒤 문틀 #{ET.round}T · 전체 깊이 #{dd.round} (앞에서는 문짝만 보입니다)" : "문틀 #{ET.round}T · 깊이 #{dd.round}") if fr
      out[:notes] << "손잡이: #{Closet::SHAPES[o[:handle].to_s][:name]} #{out[:plates].size}개 (두 짝이면 오른쪽 문에만)" unless out[:plates].empty?
      out[:notes] << "문짝 폭이 #{MAXW.round} 을 넘습니다 (#{dw.round}). 문짝 수를 늘리는 것이 좋습니다." if !fake && dw > MAXW + 0.5
      out
    end

    module Build
      def self.build(model, plan, h, dd, o)
        res = Door.calc(o, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        res[:parts].each { |part| DabinFurniture::Builder.box(g.entities, part, nil) }      # 문·문틀은 그룹 색을 따른다 (페인트통 한 번)
        res[:plates].each { |q| Closet::Build.billsbro(g.entities, model, q) }                # 손잡이 (붙박이장과 같은 것)
        g.material = Lower::Build.mat(model, :door)
        tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
        g.transformation = DabinFurniture.et.inverse * tr
        g.name = "#{NAMES[o[:kind]]} #{plan[:w].round}×#{h.round}×#{dd.round}"
        g.set_attribute(DICT, 'kind', o[:kind])
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        res
      end
    end

    # 박스를 고르기 전에 설정창만 보여 줄 때 쓰는 예시
    class Ghost
      def initialize(kind); @kind = kind; end
      attr_reader :kind
      def size; @kind == 'fake' ? [1200.0, 2300.0, 18.0] : [900.0, 2300.0, 100.0]; end
      def result; Door.calc(Door.opts(@kind), *size); end
      def ghost?; true; end
      def changed; Panel.push(self); end
      def step(by)
        Sketchup.write_default(DICT, "#{@kind}_n", [[result[:info][:n].to_i + by, 1].max, 12].min)
        changed
      end
      def commit; DabinFurniture::Hub.again; end
      def cancel; Panel.close; end
      def closed; end
    end

    class Tool
      attr_reader :kind

      def initialize(box, kind)
        @box = box
        @kind = kind
      end

      def ghost?; false; end

      def activate
        @view = Sketchup.active_model.active_view
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.show(self)
        help
        @view.invalidate
      end

      def deactivate(view)
        @done = true
        Panel.close
        DabinFurniture::Hub.leave(self)
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def help
        Sketchup.status_text = "#{NAMES[@kind]}: ← → = 문짝 수 | Enter = 만들기 | Esc = 취소"
      end

      def plan; @box[:plan]; end
      def size; [plan[:w], @box[:h], @box[:d]]; end
      def result; Door.calc(Door.opts(@kind), *size); end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def onReturn(_view); commit; end

      def step(by)
        Sketchup.write_default(DICT, "#{@kind}_n", [[result[:info][:n].to_i + by, 1].max, 12].min)
        changed
      end

      def onKeyDown(key, _repeat, _flags, _view)
        step(-1) if key == VK_LEFT
        step(1) if key == VK_RIGHT
      end
      def onCancel(_reason, _view); cancel; end
      def closed; cancel unless @done; end

      def back
        @done = true
        DabinFurniture::Hub.box = nil
        Panel.close
        Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
      end

      def cancel; back; end

      def commit
        return if @made                            # 이미 만든 도구(만들기가 여러 번 눌리거나 Enter 가 겹쳐 들어올 때)는 다시 만들지 않는다 — 가구가 겹쳐 생기지 않게
        model = Sketchup.active_model
        res = result
        return UI.messagebox("만들 수 없습니다.\n#{res[:error]}") if res[:error]
        model.start_operation("박스를 #{NAMES[@kind]}로", true)
        begin
          Build.build(model, plan, @box[:h], @box[:d], Door.opts(@kind))
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          model.commit_operation
          @made = true
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("박스→#{NAMES[@kind]} 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("#{NAMES[@kind]}로 바꾸지 못했습니다.\n#{e.message}")
          return
        end
        back
      end

      def world(x, d, z)
        plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM).offset(Z_AXIS, z * MM)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[0, 0, 0], [plan[:w], @box[:d] + 100, @box[:h]]].each { |q| bb.add(world(*q)) }
        bb
      end

      # 미리보기: 문짝(파랑) · 문틀(보라)
      def draw(view)
        res = result
        return if res[:error]
        inf = res[:info]
        view.line_stipple = ''
        inf[:frame].each do |a, b, z0, z1|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(x, @box[:d], z) }
          view.drawing_color = Sketchup::Color.new(120, 90, 200, 90); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(100, 70, 180); view.draw(GL_LINE_LOOP, fr)
        end
        inf[:doors].each do |a, b, z0, z1|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 70); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, fr)
        end
      rescue StandardError => e
        DabinFurniture.log("#{NAMES[@kind]} 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    # 넣기 도구 (샤시·중문과 같은 방식): 한 꼭지점을 클릭하고 대각선 꼭지점을 클릭하면 그 크기대로 바로 만든다.
    #   둘 다 문짝 앞면이 클릭한 벽면과 일직선. 창고장 도어는 문틀(몰딩)만 벽면보다 10 앞으로 나온다
    #   Tab = 앞뒤 뒤집기 · Esc = 첫 점부터 다시
    class PickTool
      @@cursor = nil unless defined?(@@cursor)
      attr_reader :kind

      def initialize(kind); @kind = kind; end
      def ghost?; true; end
      def pick?; true; end

      def activate
        @ip = Sketchup::InputPoint.new
        @p1 = nil; @fit = nil; @flip = false; @done = false
        hub = DabinFurniture::Hub
        hub.enter(self)
        hub.box = nil
        Panel.show(self) unless Panel.up?        # 창이 떠 있으면 그대로 둔다 (깜빡이지 않게)
        Panel.bind(self)
        Panel.push(self)
        hub.ghost = 'door'
        help
      end

      def deactivate(view)
        @done = true
        DabinFurniture::Hub.leave(self)       # 스페이스 등으로 나가도 설정창은 그대로 둔다
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def onSetCursor
        @@cursor ||= begin
          ic = File.join(File.dirname(__FILE__), 'cursor.png')
          File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
        end
        UI.set_cursor(@@cursor) if @@cursor
      end

      def help
        step = @p1 ? '대각선 꼭짓점을 클릭하세요' : '한 꼭짓점을 클릭하세요'
        Sketchup.status_text = "#{NAMES[@kind]}: #{step}. Tab = 앞뒤 뒤집기 | ← → = 문짝 수 | Esc = 다시#{@msg ? " — #{@msg}" : ''}"
      end

      # 설정창에 보여 줄 크기: 점을 찍는 중이면 그 크기, 아니면 예시 크기
      def size
        o = Door.opts(@kind)
        @fit ? [@fit[:plan][:w], @fit[:h], o[:depth]] : [@kind == 'fake' ? 1200.0 : 900.0, 2300.0, o[:depth]]
      end
      def result; Door.calc(Door.opts(@kind), *size); end

      def changed
        Panel.push(self)
        Sketchup.active_model.active_view.invalidate
        again
      end

      # 스페이스로 나간 뒤(또는 넣기 도구가 꺼져 있을 때) 설정창을 만지면 넣기 도구를 다시 켠다
      def again
        return if DabinFurniture::Hub.live.is_a?(PickTool)
        Sketchup.active_model.select_tool(PickTool.new(Door.kind))
        Sketchup.focus if Sketchup.respond_to?(:focus)
      rescue StandardError => e
        DabinFurniture.log("도어 넣기 다시 켜기 오류: #{e.class}: #{e.message}")
      end

      def step(by)
        Sketchup.write_default(DICT, "#{@kind}_n", [[result[:info][:n].to_i + by, 1].max, 12].min)
        changed
      end

      def commit; changed; end              # 설정창의 단추: 넣기 도구를 (다시) 켠다
      def cancel; Sketchup.active_model.select_tool(nil); end
      def closed; Sketchup.active_model.select_tool(nil) unless @done; end

      # 두 점으로 자리 잡기. 돌려주는 것: { plan:, h: } 또는 nil (@msg 에 이유)
      def fit_of(view, a, b)
        @msg = nil
        dh = Geom::Vector3d.new(b.x - a.x, b.y - a.y, 0)
        w = dh.length.to_f / MM
        h = (b.z - a.z).abs.to_f / MM
        (@msg = '두 점이 가로로 300 이상 떨어져야 합니다'; return nil) if w < 300.0
        (@msg = '두 점이 높이로 300 이상 떨어져야 합니다 (아래 꼭짓점과 위 꼭짓점)'; return nil) if h < 300.0
        u = dh.clone; u.normalize!
        out = Z_AXIS * u                                   # 면에 직각인 두 방향 가운데 보는 사람 쪽
        eye = view.camera.eye
        out.reverse! if (Geom::Vector3d.new(eye.x - a.x, eye.y - a.y, 0) % out) < 0
        out.reverse! if @flip
        right = Z_AXIS * out
        left = (dh % right) >= 0 ? a : b
        z0 = [a.z, b.z].min
        dd = Door.opts(@kind)[:depth]
        front = Geom::Point3d.new(left.x, left.y, z0)
        # 문짝 앞면이 클릭한 벽면과 일직선이 되게 놓는다 (몸체는 벽 속으로 들어간다)
        #   페이크 도어 = 문짝 앞면이 맨 앞 → 벽면에서 전체 깊이만큼 뒤로
        #   창고장 도어 = 문틀(몰딩)만 벽면보다 INSET 만큼 앞으로 나온다
        fr_on = Door.opts(@kind)[:frame]
        lead = @kind == 'fake' || !fr_on ? 0.0 : INSET
        origin = front.offset(out, lead * MM).offset(out.reverse, dd * MM)      # origin = 뒤·왼쪽·아래
        { plan: { origin: origin, right: right, out: out, w: w }, h: h, d: dd }
      end

      def onMouseMove(_flags, x, y, view)
        @ip.pick(view, x, y)
        was = @fit
        @fit = @p1 && @ip.valid? ? fit_of(view, @p1, @ip.position) : nil
        view.tooltip = @ip.tooltip
        Panel.push(self) if @fit || was          # 찍는 크기를 설정창 그림에도 보여 준다
        help
        view.invalidate
      end

      def onKeyDown(key, _repeat, _flags, view)
        if key == 9
          @flip = !@flip
          @fit = @p1 && @ip.valid? ? fit_of(view, @p1, @ip.position) : nil
          view.invalidate
          return true
        end
        step(-1) if key == VK_LEFT
        step(1) if key == VK_RIGHT
      end

      def onCancel(_reason, view)
        if @p1
          @p1 = nil; @fit = nil; @msg = nil
          Panel.push(self)
          help
          view.invalidate
        else
          view.model.select_tool(nil)
        end
      end

      def onLButtonDown(_flags, x, y, view)
        @ip.pick(view, x, y)
        return UI.beep unless @ip.valid?
        if @p1.nil?
          @p1 = @ip.position
          help
          return view.invalidate
        end
        fit = fit_of(view, @p1, @ip.position)
        (help; return UI.beep) unless fit
        res = Door.calc(Door.opts(@kind), fit[:plan][:w], fit[:h], fit[:d])
        (@msg = res[:error]; help; return UI.beep) if res[:error]
        model = view.model
        model.start_operation("#{NAMES[@kind]} 넣기", true)
        begin
          Build.build(model, fit[:plan], fit[:h], fit[:d], Door.opts(@kind))
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("#{NAMES[@kind]} 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("#{NAMES[@kind]}를 넣지 못했습니다.\n#{e.message}")
        end
        @p1 = nil; @fit = nil
        Sketchup.write_default(DICT, "#{@kind}_n", 0)       # 다음 것은 문짝 수를 다시 자동으로
        Panel.push(self)
        help
        view.invalidate
      end

      def world(pl, x, d, z)
        pl[:origin].offset(pl[:right], x * MM).offset(pl[:out], d * MM).offset(Z_AXIS, z * MM)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        bb.add(@p1) if @p1
        bb.add(@ip.position) if @ip && @ip.valid?
        if @fit
          pl = @fit[:plan]
          [[0, 0, 0], [pl[:w], @fit[:d] + 50, @fit[:h]]].each { |q| bb.add(world(pl, *q)) }
        end
        bb
      end

      # 미리보기: 문짝(파랑) · 문틀(보라) · 깊이 테두리(회색) · 앞쪽 화살표
      def draw(view)
        @ip.draw(view) if @ip && @ip.valid? && @ip.display?
        view.draw_points([@p1], 10, 2, Sketchup::Color.new(230, 60, 40)) if @p1
        return unless @fit
        pl = @fit[:plan]; dd = @fit[:d]; h = @fit[:h]; w = pl[:w]
        res = Door.calc(Door.opts(@kind), w, h, dd)
        return if res[:error]
        inf = res[:info]
        view.line_stipple = ''
        view.line_width = 1; view.drawing_color = Sketchup::Color.new(120, 120, 120)
        view.draw(GL_LINE_LOOP, [[0, 0], [w, 0], [w, h], [0, h]].map { |x, z| world(pl, x, 0, z) })                    # 뒤 테두리
        view.draw(GL_LINES, [[0, 0], [w, 0], [w, h], [0, h]].flat_map { |x, z| [world(pl, x, 0, z), world(pl, x, dd, z)] })
        inf[:frame].each do |a, b, z0, z1|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(pl, x, dd, z) }
          view.drawing_color = Sketchup::Color.new(120, 90, 200, 90); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(100, 70, 180); view.draw(GL_LINE_LOOP, fr)
        end
        inf[:doors].each do |a, b, z0, z1|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(pl, x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 70); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, fr)
        end
        view.line_width = 5; view.drawing_color = Sketchup::Color.new(20, 20, 24)
        inf[:hands].each { |e, sg, a, b| view.draw(GL_LINES, [world(pl, e + sg * 10.0, inf[:df] + 8.0, a), world(pl, e + sg * 10.0, inf[:df] + 8.0, b)]) }
        # 앞쪽(문짝이 보이는 쪽)을 가리키는 화살표
        c = world(pl, w / 2.0, dd, [h / 2.0, 1000.0].min); t = world(pl, w / 2.0, dd + 200.0, [h / 2.0, 1000.0].min)
        view.line_width = 3; view.drawing_color = Sketchup::Color.new(230, 60, 40)
        view.draw(GL_LINES, [c, t, t, world(pl, w / 2.0 - 50.0, dd + 140.0, [h / 2.0, 1000.0].min), t, world(pl, w / 2.0 + 50.0, dd + 140.0, [h / 2.0, 1000.0].min)])
        sc = view.screen_coords(world(pl, 0, dd, h))
        view.draw_text(Geom::Point3d.new(sc.x + 8, sc.y - 20, 0), "#{NAMES[@kind]} #{w.round} × #{h.round} · #{inf[:n]}짝 (빨간 화살표 = 앞)")
      rescue StandardError => e
        DabinFurniture.log("#{NAMES[@kind]} 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    module Panel
      # 도어 설정창이 떠 있는가
      def self.up?(_kind = nil)
        @dlg && @dlg.visible? ? true : false
      rescue StandardError
        false
      end

      # 떠 있는 설정창의 단추들이 이 도구로 가게 한다
      def self.bind(tool)
        @tool = tool
      end

      def self.close
        DabinFurniture::Hub.keep(@dlg)
        DabinFurniture::Hub.shut(@dlg)
      rescue StandardError
        nil
      end

      def self.state(tool)
        o = Door.opts(tool.kind)
        res = tool.result
        w, h, d = tool.size
        { kind: tool.kind, w: w.round(1), h: h.round(1), d: d.round(1), ghost: tool.ghost?, pick: tool.respond_to?(:pick?), depth: o[:depth].round(1), n: res[:info][:n].to_i, auto: o[:n].zero?, frame: o[:frame],
          handle: o[:handle], hands: res[:info][:hands].map { |q| q.map { |v| v.round(1) } }, dw: res[:info][:dw].to_f.round(1), doors: res[:info][:doors].map { |q| q.map { |v| v.round(1) } }, fr: res[:info][:frame].map { |q| q.map { |v| v.round(1) } },
          notes: res[:notes], error: res[:error] }
      end

      def self.push(tool)
        return unless @dlg && @dlg.visible?
        @dlg.execute_script("setState(#{state(tool).to_json})")
      rescue StandardError => e
        DabinFurniture.log("#{NAMES[tool.kind]} 설정창 오류: #{e.class}: #{e.message}")
      end

      def self.html(tool)
        fake = tool.kind == 'fake'
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.pic{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:6px;margin:10px 12px 0}
.row{display:flex;gap:10px;padding:10px 12px 0}
.box{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px}
.box h4{margin:0 0 8px;font-size:12px;color:#5d6877}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.line{display:flex;align-items:center;gap:8px;margin-bottom:8px}.line:last-child{margin-bottom:0}
.line>b{width:70px;font-weight:normal;color:#4a5564}
.num{min-width:150px;text-align:center;font-weight:bold;font-size:14px}
label{display:inline-flex;align-items:center;gap:5px;margin-right:12px}
#notes{font-size:12.5px;line-height:1.6;color:#4a5564}
#notes .err{color:#d03a2e;font-weight:bold}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
#{DabinFurniture::Hub.tabs_html('door')}
<div class="head"><span id="ttl" style="font-size:15px;font-weight:bold;color:#1f2733;margin:0"></span><span id="size"></span></div>
<div class="chips" id="kinds" style="padding:10px 12px 0"></div>
<div class="pic"><svg id="pic" width="680" height="330" viewBox="0 0 680 330"></svg></div>
<div class="row">
  <div class="box"><h4 id="h4"></h4>
    <div class="line"><b>문짝 수</b><div class="chips"><button onclick="sketchup.step(-1)">−</button><span class="num" id="cn"></span><button onclick="sketchup.step(1)">+</button><button id="cauto" onclick="sketchup.auto()">자동</button></div></div>
    <div class="line"><b>손잡이</b><div class="chips" id="handle"></div></div>
    <div class="line"><b>문틀</b><label><input type="checkbox" id="frame"><span id="frl"></span></label></div>
    <div class="line"><b id="dpl"></b><input id="depth" style="width:80px;padding:6px 8px;border:1px solid #cfd6e0;border-radius:8px;font:inherit;text-align:right"> <span style="color:#7a8494" id="dpn"></span></div>
  </div>
</div>
<div class="row"><div class="box"><h4>알림</h4><div id="notes"></div></div></div>
<div class="foot"><button id="cnb" onclick="sketchup.cancel()">취소</button><button id="okb" class="ok" onclick="mk()">만들기</button></div>
<script>
var S=null;function el(i){return document.getElementById(i);}
function pic(){var W=S.w,H=S.h,k=Math.min(600/W,270/H),x0=(680-W*k)/2,by=300,o='';
  function R(a,b,z0,z1,f,s,sw){return '<rect x="'+(x0+a*k)+'" y="'+(by-z1*k)+'" width="'+((b-a)*k)+'" height="'+((z1-z0)*k)+'" fill="'+f+'" stroke="'+s+'" stroke-width="'+sw+'"/>';}
  o+=R(0,W,0,H,'#f3f4f6','#c3c9d2',1);
  (S.fr||[]).forEach(function(q){o+=R(q[0],q[1],q[2],q[3],'#dcd6ee','#6a4cc0',1);});
  (S.doors||[]).forEach(function(q,i){o+=R(q[0],q[1],q[2],q[3],'#eef4ff','#1f64d6',1.2);
    o+='<text x="'+(x0+(q[0]+q[1])/2*k)+'" y="'+(by-(q[2]+q[3])/2*k+4)+'" font-size="12" fill="#1f64d6" text-anchor="middle">'+(S.kind=='fake'?'고정 ':'')+Math.round(q[1]-q[0])+'</text>';});
  (S.hands||[]).forEach(function(q){var hx=x0+(q[0]+q[1]*10)*k;o+='<rect x="'+(hx-3)+'" y="'+(by-q[3]*k)+'" width="6" height="'+Math.max((q[3]-q[2])*k,6)+'" rx="2.5" fill="#fff" stroke="#3a3f47" stroke-width="1.1"/>';});
  o+='<text x="340" y="'+(by+20)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">전체 '+Math.round(W)+' × '+Math.round(H)+' · 깊이 '+Math.round(S.d)+'</text>';
  el('pic').innerHTML=o;}
var KN=#{NAMES.to_json},HD=#{Door.handles.to_json};
var SENT=false;function mk(){if(SENT)return;SENT=true;sketchup.apply();setTimeout(function(){SENT=false;},1500);}
function setState(s){S=s;var fk=s.kind=='fake';
  el('ttl').textContent=KN[s.kind];el('h4').textContent=fk?'고정 문짝 (열리지 않는 문 · 문짝이 문틀 앞을 덮음)':'문짝 (문틀 안에 들어감)';
  el('frl').textContent=fk?'문짝 뒤에 좌·우·위 문틀 18T (앞에서는 안 보임)':'좌·우·위 문틀 18T';
  el('dpl').textContent=fk?'전체 깊이':'문틀 깊이';el('dpn').textContent=fk?'mm (문짝 앞면에서 뒤까지)':'mm (앞으로 10 나오는 것 포함)';
  var kh='';for(var k in KN)kh+='<button class="'+(k==s.kind?'on':'')+'" onclick="sketchup.kind(\\''+k+'\\')">'+KN[k]+'</button>';el('kinds').innerHTML=kh;
  el('size').textContent=s.pick?'한 꼭짓점을 클릭하고 대각선 꼭짓점을 클릭하면 그 크기대로 들어갑니다':(s.ghost?'예시 크기':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d));
  if(el('depth')&&document.activeElement!=el('depth'))el('depth').value=Math.round(s.depth);
  el('okb').style.display=s.pick?'none':'';el('cnb').style.display=s.pick?'none':'';
  el('cn').textContent=s.n+'짝 · 한 짝 '+Math.round(s.dw);el('cauto').className=s.auto?'on':'';
  if(el('frame'))el('frame').checked=s.frame;
  var hh='';for(var h in HD)hh+='<button class="'+(h==s.handle?'on':'')+'" onclick="sketchup.change(JSON.stringify({handle:\\''+h+'\\'}))">'+HD[h]+'</button>';el('handle').innerHTML=hh;
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});
  el('notes').innerHTML=n;pic();}
document.addEventListener('keydown',function(e){if(e.target.tagName=='INPUT'&&e.target.type!='checkbox')return;
  if(e.key=='ArrowLeft'){sketchup.step(-1);e.preventDefault();}if(e.key=='ArrowRight'){sketchup.step(1);e.preventDefault();}
  if(e.key=='Enter'&&!(S&&S.pick)){e.preventDefault();if(!e.repeat)mk();}});
if(el('frame'))el('frame').onchange=function(){el('frame').blur();sketchup.change(JSON.stringify({frame:el('frame').checked?'1':'0'}));};
if(el('depth')){el('depth').onchange=function(){sketchup.change(JSON.stringify({depth:el('depth').value}));};el('depth').onkeydown=function(e){if(e.key=='Enter'){el('depth').blur();e.stopPropagation();}};}
setState(#{state(tool).to_json});
</script></body></html>
        HTML
      end

      def self.show(tool)
        close
        kind = tool.kind
        @kind = kind
        @tool = tool
        Sketchup.write_default(DICT, "#{kind}_n", 0) unless tool.ghost?       # 박스를 새로 고르면 문짝 수는 가로에 맞춰 다시 자동으로
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구', preferences_key: 'DabinFurnitureDoor1', width: 730, height: 720, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        cur = lambda { @dlg == dlg && @tool ? @tool : tool }       # 지금 이 창을 쓰는 도구
        dlg.add_action_callback('change') do |_ctx, json|
          v = begin
            JSON.parse(json.to_s)
          rescue StandardError
            {}
          end
          kd = cur.call.kind
          Sketchup.write_default(DICT, "#{kd}_frame", v['frame'].to_s) if %w[0 1].include?(v['frame'].to_s)
          Sketchup.write_default(DICT, "#{kd}_depth", v['depth'].to_f) if v['depth'].to_f >= 20.0
          Sketchup.write_default(DICT, 'door_handle', v['handle'].to_s) if Door.handles.key?(v['handle'].to_s)
          cur.call.changed
        end
        dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }
        dlg.add_action_callback('step') { |_ctx, by| cur.call.step(by.to_i) }
        dlg.add_action_callback('auto') do |_ctx|
          Sketchup.write_default(DICT, "#{cur.call.kind}_n", 0)
          cur.call.changed
        end
        # 종류(창고장 도어 · 페이크 도어)를 고르면 그 종류의 넣기 도구를 바로 켠다 (스페이스로 나가 있었어도 다시 켜진다)
        dlg.add_action_callback('kind') do |_ctx, k|
          if NAMES.key?(k.to_s)
            Sketchup.write_default(DICT, 'door_kind', k.to_s)
            Sketchup.active_model.select_tool(PickTool.new(k.to_s))
            Sketchup.focus if Sketchup.respond_to?(:focus)
          end
        end
        dlg.add_action_callback('apply') { |_ctx| cur.call.commit }
        dlg.add_action_callback('cancel') { |_ctx| cur.call.cancel }
        dlg.set_html(html(tool))
        dlg.set_on_closed { cur.call.closed }
        DabinFurniture::Hub.present(dlg)
      end
    end
  end
end
