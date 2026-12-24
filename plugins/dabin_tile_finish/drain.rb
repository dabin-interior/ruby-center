# encoding: UTF-8
# 유가 넣기 (도무스 라인유가 / 트렌치유가)
#   타일 도구의 화면 아래 막대에서 '라인유가' / '트렌치유가' 를 누르고, 바닥(타일)에 마우스를 올려 클릭하면 들어간다.
#   - 소스와 무늬는 루비 폴더(drain/)에 들어 있다.
#   - Tab: 90도씩 돌리기 (글씨가 원하는 쪽에 오게)
#   - 트렌치유가: 길이만 바꿀 수 있다 (화면 아래 막대 − / + 또는 숫자+엔터). 폭·양 끝·가운데 배수구 모양은 그대로 두고 사이만 늘인다.
#   - 넣으면 유가 자리만큼 타일 면과 그 밑 바닥 면이 뚫린다.
module Dabin
  module TileFinish
    module Drain
      extend self
      MM = 1.0 / 25.4 unless const_defined?(:MM)
      DPREF = 'DABIN_Drain_v1' unless const_defined?(:DPREF)
      remove_const(:KINDS) if const_defined?(:KINDS)
      KINDS = { 'line' => { name: '라인유가', file: 'line_drain.skp' }, 'trench' => { name: '트렌치유가', file: 'trench_drain.skp' } }.freeze
      TOP = 60.0 unless const_defined?(:TOP)          # 소스 밑에서 그릴(타일 면과 맞는 곳)까지의 높이 (mm)

      def log(msg)
        dir = File.join(__dir__, '_info')
        Dir.mkdir(dir) unless File.directory?(dir)
        File.open(File.join(dir, 'drain_log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
      rescue StandardError
        nil
      end

      def path(kind)
        File.join(__dir__, 'drain', KINDS[kind][:file])
      end

      def trench_len
        v = Sketchup.read_default(DPREF, 'trench_len', 600.0).to_f
        v >= 300.0 && v <= 2400.0 ? v : 600.0
      end

      def start(kind)
        m = Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        return UI.messagebox("유가 소스 파일이 없습니다.\n#{path(kind)}") unless File.exist?(path(kind))
        m.select_tool(Tool.new(kind))
      end

      # 소스에서 읽은 크기: [길이, 폭, 가운데 y, 글씨 자리(가운데 x, 가운데 y)]  (인치)
      def info(model, kind)
        d = model.definitions.load(path(kind))
        child = (d.entities.grep(Sketchup::ComponentInstance) + d.entities.grep(Sketchup::Group)).first
        b = child ? child.bounds : d.bounds
        parts = child ? (child.definition.entities.grep(Sketchup::Group) + child.definition.entities.grep(Sketchup::ComponentInstance)) : []
        logo = parts.min_by { |q| q.bounds.width * q.bounds.height }
        lc = logo ? [logo.bounds.center.x.to_f - b.min.x.to_f, logo.bounds.center.y.to_f - b.min.y.to_f] : nil
        { d: d, l: b.width.to_f, w: b.height.to_f, x0: b.min.x.to_f, y0: b.min.y.to_f, z0: b.min.z.to_f, logo: lc }
      end

      # 한 부품을 길이 방향으로 늘인다: 촘촘한 모양(양 끝, 배수구, 살)은 그대로 두고 그 사이 빈 구간만 고르게 늘인다
      def stretch_part(defn, dl)
        # 둥근 선(호)은 먼저 낱선으로 푼다 (호째로 옮기면 모양이 틀어진다. 부드럽게 보이는 것은 그대로 남는다)
        defn.entities.grep(Sketchup::Edge).each { |e| e.explode_curve if e.valid? && e.curve }
        vs = defn.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq
        return if vs.empty?
        key = lambda { |x| (x * 25.4 * 100).round }
        xs = vs.map { |v| key.call(v.position.x.to_f) }.uniq.sort
        gaps = xs.each_cons(2).count { |a, b| b - a > 1000 }          # 10mm 넘게 빈 구간
        return if gaps.zero?
        add = dl / gaps
        acc = 0.0; shift = {}
        xs.each_with_index do |x, i|
          acc += add if i > 0 && x - xs[i - 1] > 1000
          shift[x] = acc
        end
        # 같은 만큼 가는 점들끼리 묶어서 옮긴다 (둥근 선도 모양이 안 깨지게)
        vs.group_by { |v| shift[key.call(v.position.x.to_f)] }.each do |d, list|
          next if d.abs < 1.0e-9
          defn.entities.transform_entities(Geom::Transformation.translation(Geom::Vector3d.new(d, 0, 0)), list)
        end
      end

      # 유가를 놓는다. ctr: 그릴 윗면 가운데(월드), u: 길이 방향, len_mm: 트렌치 길이. 돌려주는 것: 놓인 것
      def place(model, kind, ctr, u, len_mm)
        inf = info(model, kind)
        up = Geom::Vector3d.new(0, 0, 1)
        v = up * u
        l = inf[:l]
        dl = kind == 'trench' ? len_mm * MM - l : 0.0
        nl = l + dl
        o = ctr.offset(u, -nl / 2.0).offset(v, -inf[:w] / 2.0).offset(up, -TOP * MM)
        o = o.offset(u, -inf[:x0]).offset(v, -inf[:y0]).offset(up, -inf[:z0])
        tr = Geom::Transformation.axes(o, u, v, up)
        outer = model.entities.add_instance(inf[:d], tr)
        got = outer.explode
        obj = (got || []).find { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
        raise '유가 소스를 놓지 못했습니다.' unless obj
        if dl.abs > 0.01 * MM
          obj.make_unique
          parts = obj.definition.entities.grep(Sketchup::Group) + obj.definition.entities.grep(Sketchup::ComponentInstance)
          parts.each do |q|
            if q.bounds.width.to_f > l * 0.8
              q.make_unique
              stretch_part(q.definition, dl)
            else
              # 글씨 같은 작은 부품은 모양 그대로, 길이에 맞춰 자리만 옮긴다
              cx = q.bounds.center.x.to_f - inf[:x0]
              q.transform!(Geom::Transformation.translation(Geom::Vector3d.new(dl * cx / l, 0, 0)))
            end
          end
        end
        obj.name = KINDS[kind][:name]
        obj.set_attribute(DPREF, 'kind', kind)
        obj.set_attribute(DPREF, 'len', (nl / MM).round(1))
        obj
      end

      def drain?(e)
        e.respond_to?(:get_attribute) && !e.get_attribute(DPREF, 'kind').nil?
      end

      # 타일 면을 뚫는다 (bucket: 바닥 타일 그룹, tr: 그 그룹까지의 변환, pts: 월드 네 점, t: 타일 두께). 돌려주는 것: 뚫은 면 수
      def cut_tile(bucket, tr, pts, t)
        bucket.make_unique
        ents = bucket.entities
        inv = tr.inverse
        lp = pts.map { |q| q.transform(inv) }
        # 타일 윗면 위에 유가 자리 네모 면을 올리면, 타일 윗면이 그 모양으로 나뉜다. 그 면을 타일 두께만큼 밀어 넣어 뚫는다
        nf = ents.add_face(lp)
        return 0 unless nf
        nf.reverse! if nf.normal.z < 0
        nf.pushpull(-t)
        1
      end

      # 그 밑 바닥(천장·바닥 루비로 만든 바닥)을 dep(mm)만큼 판다
      def cut_slab(model, pts, dep)
        return false unless dep > 0.5 && defined?(::DabinSlab) && ::DabinSlab.const_defined?(:Sink)
        cx = pts.sum { |q| q.x.to_f } / 4.0; cy = pts.sum { |q| q.y.to_f } / 4.0
        room = { pts: pts.map { |q| [q.x.to_f / MM, q.y.to_f / MM] }, at: [cx / MM, cy / MM], ztop: pts[0].z.to_f + 2000.0 * MM }
        top = ::DabinSlab::Sink.floor_top(model, room[:at][0], room[:at][1], room[:ztop])
        return false unless top
        ::DabinSlab::Sink.apply(model, room, dep)
        true
      rescue StandardError => e
        log("바닥 뚫기 실패: #{e.message}")
        false
      end

      # ---------- 화면 아래 막대 ----------
      module DBar
        RH = 34 unless const_defined?(:RH)
        GAP = 8 unless const_defined?(:GAP)
        PAD = 14 unless const_defined?(:PAD)

        # kind: 지금 켜진 것 ('tile' / 'line' / 'trench')
        def self.row(kind)
          r = [['k_tile', '타일', 64, kind == 'tile' ? :on : :btn], ['k_line', '라인유가', 92, kind == 'line' ? :on : :btn], ['k_trench', '트렌치유가', 104, kind == 'trench' ? :on : :btn], ['k_sill', '식기', 64, kind == 'sill' ? :on : :btn]]
          r += [[nil, '길이', 40, :lab], ['l-', '', 34, :minus], [nil, Drain.trench_len.round.to_s, 72, :val], ['l+', '', 34, :plus], [nil, 'mm', 30, :lab]] if kind == 'trench'
          r += [[nil, 'Tab: 돌리기', 90, :lab]] unless kind == 'tile' || kind == 'sill'
          r
        end

        # lift: 다른 막대 위에 얹을 때 올리는 높이
        def self.layout(view, kind, lift = 0)
          r = row(kind)
          w = r.sum { |c| c[2] } + GAP * (r.size - 1)
          bw = w + PAD * 2; bh = RH + PAD * 2
          bx = ((view.vpwidth - bw) / 2.0).round; by = (view.vpheight - bh - 46.0 - lift).round
          x = bx + PAD; y = by + PAD
          cells = r.map { |id, t, cw, k| c = [id, x, y, cw, RH, t, k]; x += cw + GAP; c }
          [cells, [bx, by, bw, bh]]
        end

        def self.hit(view, x, y, kind, lift = 0)
          cells, box = layout(view, kind, lift)
          return nil if x < box[0] || x > box[0] + box[2] || y < box[1] || y > box[1] + box[3]
          c = cells.find { |q| q[0] && x >= q[1] && x <= q[1] + q[3] && y >= q[2] && y <= q[2] + q[4] }
          c ? c[0] : :bar
        rescue StandardError
          nil
        end

        def self.draw(view, kind, lift = 0)
          j = Jendai::JBar
          cells, box = layout(view, kind, lift)
          c = Sketchup::Color
          blue = c.new(20, 92, 214); dark = c.new(0, 0, 0); white = c.new(255, 255, 255)
          soft = c.new(236, 240, 246); edge = c.new(196, 203, 215)
          view.line_stipple = ''
          j.fill(view, box[0] + 2, box[1] + 3, box[2], box[3], 12, c.new(0, 0, 0, 40))
          j.fill(view, box[0], box[1], box[2], box[3], 12, c.new(252, 253, 255), edge)
          cells.each do |_id, x, y, w, h, t, kind2|
            ty = y + (h - 18) / 2.0
            case kind2
            when :on
              j.fill(view, x, y, w, h, 7, c.new(198, 220, 255), blue)
              view.line_width = 2; view.drawing_color = blue
              view.draw2d(GL_LINE_LOOP, j.round(x, y, w, h, 7))
              view.line_width = 1
              j.text(view, x + w / 2.0, ty, t)
            when :btn
              j.fill(view, x, y, w, h, 7, soft, edge)
              j.text(view, x + w / 2.0, ty, t)
            when :minus, :plus
              j.fill(view, x, y, w, h, 7, soft, edge)
              cx = x + w / 2.0; cy = y + h / 2.0
              l = [[cx - 6, cy], [cx + 6, cy]]
              l += [[cx, cy - 6], [cx, cy + 6]] if kind2 == :plus
              j.seg(view, l, dark, 2)
            when :val
              j.fill(view, x, y, w, h, 7, white, blue)
              j.text(view, x + w / 2.0, ty, t)
            else
              j.text(view, x + 2, ty, t, nil, false, TextAlignLeft)
            end
          end
          view.line_width = 1
        rescue StandardError
          nil
        end

        # 막대의 종류 버튼을 눌렀을 때
        def self.switch(id)
          case id
          when 'k_tile' then TileFinish.start
          when 'k_line' then Drain.start('line')
          when 'k_trench' then Drain.start('trench')
          when 'k_sill' then Entry.start(:sill)          # 식기(욕실 문턱)
          end
        end
      end

      class Tool
        @@cursor = nil unless defined?(@@cursor)

        def initialize(kind)
          @kind = kind
        end

        def activate
          @model = Sketchup.active_model
          @rot = Sketchup.read_default(DPREF, "rot_#{@kind}", 0).to_i % 4
          @hit = nil; @msg = nil
          begin
            @inf = Drain.info(@model, @kind)
          rescue StandardError => e
            Drain.log("소스 읽기 오류: #{e.class}: #{e.message}")
            @inf = nil
          end
          help
          @model.active_view.invalidate
        end

        def deactivate(view)
          UI.stop_timer(@tm) if @tm
          @tm = nil
          view.invalidate
        end

        def resume(view)
          help
          view.invalidate
        end

        def help
          nm = KINDS[@kind][:name]
          Sketchup.status_text = "#{nm}: 바닥(타일)에 마우스를 올리고 클릭하세요. Tab: 90도 돌리기#{@kind == 'trench' ? " · 숫자+엔터: 길이 (지금 #{Drain.trench_len.round})" : ''}#{@msg ? " — #{@msg}" : ''}"
          if @kind == 'trench'
            Sketchup.vcb_label = '길이'
            Sketchup.vcb_value = Drain.trench_len.round.to_s
          end
        end

        def enableVCB?
          @kind == 'trench'
        end

        def set_len(v, view)
          if v >= 300.0 && v <= 2400.0
            Sketchup.write_default(DPREF, 'trench_len', v)
          else
            UI.beep
          end
          @hit = probe(view, @lx, @ly) if @lx
          help
          view.invalidate
        end

        def onUserText(text, view)
          t = text.to_s.gsub(/[^0-9.]/, '')
          return UI.beep if t.empty?
          set_len(t.to_f, view)
        end

        def onSetCursor
          @@cursor ||= begin
            ic = File.join(__dir__, 'drain_cursor.png')
            File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        def onCancel(_reason, view)
          @hit = nil
          view.invalidate
        end

        def bar_paint(view)
          DBar.draw(view, @kind)
        end

        # 커서 아래 바닥(위를 보는 면)과, 거기에 놓일 유가 자리
        def probe(view, x, y)
          @msg = nil
          return nil unless @inf
          h = @model.raytest(view.pickray(x, y), true)
          return nil unless h
          path = h[1] || []
          return nil if path.any? { |e| Drain.drain?(e) }
          f = path.last
          return nil unless f.is_a?(Sketchup::Face)
          tr = Geom::Transformation.new
          path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          n = f.normal.transform(tr)
          if n.length.to_f < 1.0e-9 || n.normalize.z < 0.98
            @msg = '바닥(타일 윗면)에 올려 주세요'
            return nil
          end
          # 그 면의 가장 긴 변에 나란히 놓는다 (Tab 으로 90도씩 돌린다)
          e = f.outer_loop.edges.max_by { |q| q.length.to_f }
          d = e.start.position.transform(tr).vector_to(e.end.position.transform(tr))
          base = Geom::Vector3d.new(d.x, d.y, 0)
          base = Geom::Vector3d.new(1, 0, 0) if base.length.to_f < 1.0e-9
          base.normalize!
          base.reverse! if base.x < -1.0e-6 || (base.x.abs <= 1.0e-6 && base.y < 0)
          up = Geom::Vector3d.new(0, 0, 1)
          u = base.transform(Geom::Transformation.rotation(ORIGIN, up, Math::PI / 2 * @rot))
          v = up * u
          l = @kind == 'trench' ? Drain.trench_len * MM : @inf[:l]
          w = @inf[:w]
          c = h[0]
          at = lambda { |a, b| c.offset(u, a).offset(v, b) }
          pts = [at.call(-l / 2, -w / 2), at.call(l / 2, -w / 2), at.call(l / 2, w / 2), at.call(-l / 2, w / 2)]
          bucket = path.reverse.find { |q| q.is_a?(Sketchup::Group) && q.get_attribute(TileFinish::PREF, 'generated', false) && q.name == '바닥 타일' }
          btr = nil
          if bucket
            btr = Geom::Transformation.new
            path[0..path.index(bucket)].each { |q| btr *= q.transformation }
          end
          logo = nil
          if @inf[:logo]
            ratio = @inf[:logo][0] / @inf[:l]
            lx = -l / 2 + l * ratio; ly = -w / 2 + @inf[:logo][1]
            logo = [at.call(lx - 20 * MM, ly - 6.5 * MM), at.call(lx + 20 * MM, ly - 6.5 * MM), at.call(lx + 20 * MM, ly + 6.5 * MM), at.call(lx - 20 * MM, ly + 6.5 * MM)]
          end
          { c: c, u: u, pts: pts, l: l, w: w, bucket: bucket, btr: btr, logo: logo }
        rescue StandardError => e
          Drain.log("찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        def onMouseMove(_flags, x, y, view)
          @lx = x; @ly = y
          if DBar.hit(view, x, y, @kind)
            @hit = nil
            view.tooltip = '타일 / 라인유가 / 트렌치유가 를 고릅니다. 트렌치유가는 길이를 − / + 나 숫자 입력으로 바꿉니다.'
            return view.invalidate
          end
          @hit = probe(view, x, y)
          help
          view.invalidate
        end

        def onKeyDown(key, repeat, _flags, view)
          return false unless key == 9
          return true if repeat > 1
          @rot = (@rot + 1) % 4
          Sketchup.write_default(DPREF, "rot_#{@kind}", @rot)
          @hit = probe(view, @lx, @ly) if @lx
          view.invalidate
          true
        end

        def getExtents
          bb = Geom::BoundingBox.new
          @hit[:pts].each { |q| bb.add(q) } if @hit
          bb
        end

        def draw(view)
          DBar.draw(view, @kind)
          return unless @hit
          pts = @hit[:pts]
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(120, 130, 140, 150)
          view.draw(GL_QUADS, pts)
          view.drawing_color = Sketchup::Color.new(20, 92, 214)
          view.line_width = 3
          view.draw(GL_LINE_LOOP, pts)
          if @hit[:logo]
            # 글씨(DOMUS)가 오는 자리: 어느 쪽이 앞인지 보이게
            view.drawing_color = Sketchup::Color.new(215, 50, 40, 220)
            view.draw(GL_QUADS, @hit[:logo])
          end
          view.line_width = 1
          sc = view.screen_coords(pts[2])
          view.draw_text(Geom::Point3d.new(sc.x + 12, sc.y + 12, 0), "#{KINDS[@kind][:name]} #{(@hit[:l] / MM).round}×#{(@hit[:w] / MM).round} · 빨간 표시 = 글씨 자리#{@hit[:bucket] ? '' : ' · 타일이 없는 바닥'}")
        rescue StandardError => e
          Drain.log("미리보기 오류: #{e.class}: #{e.message}")
        end

        def onLButtonDown(_flags, x, y, view)
          id = DBar.hit(view, x, y, @kind)
          if id
            case id
            when 'l-' then set_len(Drain.trench_len - 50.0, view)
            when 'l+' then set_len(Drain.trench_len + 50.0, view)
            when :bar then nil
            else DBar.switch(id) unless id == "k_#{@kind}"
            end
            return
          end
          hit = probe(view, x, y)
          return UI.beep unless hit
          @model.start_operation(KINDS[@kind][:name], true)
          begin
            # 타일 두께: 타일 윗면 바로 밑에서 내려다봐서 처음 닿는 곳까지
            t = 0.0; cut = 0
            if hit[:bucket]
              r = @model.raytest([hit[:c].offset(Geom::Vector3d.new(0, 0, -1), 0.2 * MM), Geom::Vector3d.new(0, 0, -1)], true)
              t = r ? r[0].distance(hit[:c]).to_f : 0.0
              t = 0.0 if t > 60.0 * MM
              cut = Drain.cut_tile(hit[:bucket], hit[:btr], hit[:pts], t) if t > 0.5 * MM
            end
            low = hit[:pts].map { |q| Geom::Point3d.new(q.x, q.y, q.z - t) }
            slab = Drain.cut_slab(@model, low, TOP - t / MM)
            obj = Drain.place(@model, @kind, hit[:c], hit[:u], Drain.trench_len)
            @model.commit_operation
            Drain.log("#{KINDS[@kind][:name]}: #{(hit[:l] / MM).round}×#{(hit[:w] / MM).round} · 타일 두께 #{(t / MM).round(1)} 뚫은 타일 면 #{cut} · 바닥 뚫음 #{slab}")
            @msg = hit[:bucket] && cut.zero? ? '타일 면을 뚫지 못했습니다 (타일 가장자리나 이음매에 걸친 자리)' : nil
            @model.selection.clear
            @model.selection.add(obj) if obj && obj.valid?
          rescue StandardError => e
            @model.abort_operation
            Drain.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
            @msg = "만들지 못했습니다: #{e.message}"
            UI.beep
          end
          @hit = nil
          help
          view.invalidate
        end
      end
    end

    # 타일 도구의 막대 위에 유가 버튼 줄을 얹는다
    module DrainEntry
      LIFT = 50

      def draw(view)
        super
        Drain::DBar.draw(view, 'tile', LIFT)
      end

      def onMouseMove(flags, x, y, view)
        if Drain::DBar.hit(view, x, y, 'tile', LIFT)
          view.tooltip = '라인유가 / 트렌치유가 넣기'
          return view.invalidate
        end
        super
      end

      def onLButtonDown(flags, x, y, view)
        id = Drain::DBar.hit(view, x, y, 'tile', LIFT)
        if id
          Drain::DBar.switch(id) unless id == :bar || id == 'k_tile'
          return
        end
        super
      end
    end

    class FinishTool
      prepend DrainEntry
    end
  end
end
