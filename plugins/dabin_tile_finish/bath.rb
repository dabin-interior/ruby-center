# encoding: UTF-8
# 아크릴욕조 넣기: 욕조 자리에 그려 둔 바닥 사각형에 마우스를 올리고 클릭하면, 그 크기에 맞춘 매립형 욕조가 생긴다.
#   - 욕조 소스(bath/acryl_bath_1500x750.skp)를 통째로 늘리지 않고, 가운데 구간만 늘이거나 줄인다.
#     그래서 배수구·오버플로 같은 크롬 부속의 크기와 끝에서의 자리, 모서리 둥글기, 림 폭이 그대로 남는다.
#   - Tab: 머리 쪽 앞뒤 바꾸기 / 숫자+엔터: 욕조 윗면(림) 높이 / 스페이스·Esc: 끄기
#   - 만든 것은 '아크릴욕조'라는 그룹 하나가 된다.
# 욕조 옆 타일: 버튼을 누르고 욕조 옆면에 마우스를 올려 클릭하면, 타일 마감 그룹 안에 그 면의 타일이 생긴다.
#   - 타일은 바닥에서 욕조 림 밑면까지 올라가고, 림 끝선보다 안쪽으로 들어가 림이 타일 위를 덮는다.
#   - 타일 그룹 안에 따로 그룹을 만들지 않고, 타일 그룹의 면으로 바로 들어간다.
#   - 한 번에 마우스를 올린 한 면만. 숫자+엔터: 림 끝에서 타일 겉면까지 들어가는 깊이
require 'sketchup.rb'
module Dabin
  module TileFinish
    module Bath
      extend self
      PREF = 'DABIN_Bath_v1' unless defined?(PREF)
      FILE = File.join(__dir__, 'bath', 'acryl_bath_1500x750.skp') unless defined?(FILE)
      NAME = '아크릴욕조' unless defined?(NAME)
      MARGIN = 15.0 unless defined?(MARGIN)          # 크롬 부속 둘레로 남겨 두는 여유 (mm)
      LIMIT = { l: [1000.0, 2400.0], w: [550.0, 1300.0] }.freeze unless defined?(LIMIT)

      def log(msg)
        dir = File.join(__dir__, '_info')
        Dir.mkdir(dir) unless File.directory?(dir)
        File.open(File.join(dir, 'bath_log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
      rescue StandardError
        nil
      end

      # 욕조 윗면(림) 높이 (바닥 사각형에서, mm)
      def rim
        v = Sketchup.read_default(PREF, 'rim', 550.0).to_f
        v >= 100.0 && v <= 1500.0 ? v : 550.0
      end

      def start
        unless File.exist?(FILE)
          UI.messagebox("욕조 소스 파일이 없습니다.\n#{FILE}")
          return
        end
        Sketchup.active_model.select_tool(Tool.new)
      end

      # ---- 욕조 소스 읽기 ----
      def definition(model)
        d = model.definitions.find { |x| x.valid? && x.get_attribute(PREF, 'src') == File.basename(FILE) }
        return d if d
        d = model.definitions.load(FILE)
        d.set_attribute(PREF, 'src', File.basename(FILE))
        d
      end

      # 안 되는 이유를 커서 옆에 빨간 글자로 보여 준다 (알림창은 띄우지 않는다)
      def why(view, msg, x, y)
        return unless msg && x && y
        view.draw_text(Geom::Point3d.new(x + 18, y + 18, 0), msg, color: Sketchup::Color.new(200, 40, 30), size: 12, bold: true)
      rescue StandardError
        nil
      end

      # 덩어리 속까지 돌면서 면을 하나씩 넘겨준다 (면, 소스 기준 자리로 바꾸는 값, 물려받은 재질)
      def each_face(ents, tr, mat, &blk)
        ents.each do |e|
          if e.is_a?(Sketchup::Face)
            blk.call(e, tr, e.material || mat)
          elsif e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
            each_face(e.definition.entities, tr * e.transformation, e.material || mat, &blk)
          end
        end
      end

      # 소스의 크기, 긴 방향, 크롬 부속 자리, 늘일 자리를 읽는다. 길이 단위는 인치(스케치업 안쪽 단위)
      def analyze(d)
        bb = Geom::BoundingBox.new
        prot = Geom::BoundingBox.new
        each_face(d.entities, Geom::Transformation.new, nil) do |f, tr, mat|
          chrome = mat && mat.name.to_s.include?('크롬')
          f.vertices.each do |v|
            q = v.position.transform(tr)
            bb.add(q)
            prot.add(q) if chrome
          end
        end
        raise '욕조 소스에 면이 없습니다.' if bb.empty?
        long = bb.width >= bb.height ? 0 : 1          # 0: x 가 긴 방향, 1: y 가 긴 방향
        u0 = bb.min.to_a[long].to_f; u1 = bb.max.to_a[long].to_f
        v0 = bb.min.to_a[1 - long].to_f; v1 = bb.max.to_a[1 - long].to_f
        m = MARGIN.mm.to_f
        if prot.empty?
          pu = nil; pv = nil
        else
          pu = [prot.min.to_a[long].to_f - m, prot.max.to_a[long].to_f + m]
          pv = [prot.min.to_a[1 - long].to_f - m, prot.max.to_a[1 - long].to_f + m]
        end
        # 길이: 가운데 한 곳을 잘라 그 너머를 민다. 가운데가 부속 자리에 걸리면 부속을 비켜난 쪽으로 옮긴다
        ucut = (u0 + u1) / 2.0
        if pu && ucut > pu[0] && ucut < pu[1]
          ucut = (pu[1] - (u0 + u1) / 2.0).abs <= ((u0 + u1) / 2.0 - pu[0]).abs ? pu[1] : pu[0]
        end
        # 폭: 부속이 있는 가운데 띠는 그대로 두고 양옆을 똑같이 민다 (부속이 폭 가운데에 그대로 남는다)
        vc = (v0 + v1) / 2.0
        band = pv ? [[pv[0], vc].min, [pv[1], vc].max] : [vc, vc]
        drain_low = pu ? ((pu[0] + pu[1]) / 2.0 < (u0 + u1) / 2.0) : true     # 배수구가 긴 방향의 작은 쪽 끝에 있나
        { long: long, u: [u0, u1], v: [v0, v1], z: [bb.min.z.to_f, bb.max.z.to_f], ucut: ucut, band: band,
          pu: pu, pv: pv, drain_low: drain_low,
          drain: pu ? [(prot.min.to_a[long].to_f + prot.max.to_a[long].to_f) / 2.0, (prot.min.to_a[1 - long].to_f + prot.max.to_a[1 - long].to_f) / 2.0] : nil }
      end

      # 소스 기준 자리(q)가 얼마나 밀리는지 [긴 방향, 폭 방향]
      def shift(info, q, dl, dw)
        a = q.to_a
        u = a[info[:long]].to_f; v = a[1 - info[:long]].to_f
        du = u > info[:ucut] + 1.0e-4 ? dl : 0.0
        dv = if v > info[:band][1] + 1.0e-4 then dw / 2.0
             elsif v < info[:band][0] - 1.0e-4 then -dw / 2.0
             else 0.0
             end
        [du, dv]
      end

      def vec(info, s)
        info[:long].zero? ? Geom::Vector3d.new(s[0], s[1], 0) : Geom::Vector3d.new(s[1], s[0], 0)
      end

      # 덩어리 속까지 들어가며 꼭짓점을 민다. 통째로 같은 만큼 밀리는 덩어리(부속)는 모양을 건드리지 않고 자리만 옮긴다
      def stretch(ents, tr, info, dl, dw, stat)
        inv = tr.inverse
        verts = ents.grep(Sketchup::Edge).flat_map(&:vertices).uniq
        mv = []; vs = []
        verts.each do |vt|
          s = shift(info, vt.position.transform(tr), dl, dw)
          next if s[0].abs < 1.0e-6 && s[1].abs < 1.0e-6
          mv << vt
          vs << vec(info, s).transform(inv)
        end
        ents.transform_by_vectors(mv, vs) unless mv.empty?
        stat[:verts] += mv.size
        ents.to_a.each do |e|
          next unless e.valid? && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
          t2 = tr * e.transformation
          b = e.definition.bounds
          ss = (0..7).map { |i| shift(info, b.corner(i).transform(t2), dl, dw) }
          if ss.all? { |s| (s[0] - ss[0][0]).abs < 1.0e-6 && (s[1] - ss[0][1]).abs < 1.0e-6 }
            unless ss[0][0].abs < 1.0e-6 && ss[0][1].abs < 1.0e-6
              e.transform!(Geom::Transformation.translation(vec(info, ss[0]).transform(inv)))
              stat[:moved] += 1
            end
          else
            e.make_unique
            stat[:split] += 1
            stretch(e.definition.entities, tr * e.transformation, info, dl, dw, stat)
          end
        end
      end

      # 바닥 사각형(월드 기준 네 꼭짓점)에 맞춰 욕조를 만든다. flip: 머리 쪽을 반대로
      def build(model, corners, flip)
        d = definition(model)
        info = analyze(d)
        fit = layout(corners, flip)
        sl = info[:u][1] - info[:u][0]; sw = info[:v][1] - info[:v][0]
        dl = fit[:l] - sl; dw = fit[:w] - sw
        ents = model.active_entities
        g = ents.add_group
        inst = g.entities.add_instance(d, Geom::Transformation.new)
        inst.explode
        before = count_edges(g.entities)
        stat = { verts: 0, moved: 0, split: 0 }
        stretch(g.entities, Geom::Transformation.new, info, dl, dw, stat) if dl.abs > 1.0e-6 || dw.abs > 1.0e-6
        after = count_edges(g.entities)
        g.name = NAME
        g.set_attribute(PREF, 'bath', true)
        g.set_attribute(PREF, 'rim', rim)
        g.transformation = model.edit_transform.inverse * place(info, fit, dl)
        mm = lambda { |x| (x * 25.4).round(1) }
        log("만듦: 자리 #{mm.call(fit[:l])}×#{mm.call(fit[:w])} (소스 #{mm.call(sl)}×#{mm.call(sw)}) 림높이 #{rim.round} 머리 #{flip ? '뒤집음' : '기본'} | 긴방향 #{info[:long].zero? ? 'x' : 'y'} 자른곳 #{mm.call(info[:ucut])} 폭띠 #{info[:band].map(&mm).inspect} 크롬 #{info[:pu] ? "#{info[:pu].map(&mm).inspect} / #{info[:pv].map(&mm).inspect}" : '못 찾음'} | 민 꼭짓점 #{stat[:verts]} 옮긴 부속 #{stat[:moved]} 속까지 늘인 덩어리 #{stat[:split]} | 선 #{before[0]}→#{after[0]} 보이는선 #{before[1]}→#{after[1]}")
        g
      end

      def count_edges(ents)
        all = 0; vis = 0
        walk = nil
        walk = lambda do |es|
          es.each do |e|
            if e.is_a?(Sketchup::Edge)
              all += 1
              vis += 1 unless e.soft? || e.hidden?
            elsif e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
              walk.call(e.definition.entities)
            end
          end
        end
        walk.call(ents)
        [all, vis]
      end

      # 사각형에서 긴 변 방향·폭 방향·가운데·크기를 읽는다 (월드 기준)
      def layout(c, flip)
        e1 = c[1] - c[0]; e2 = c[3] - c[0]
        if e1.length >= e2.length
          ld = e1; wd = e2
        else
          ld = e2; wd = e1
        end
        l = ld.length.to_f; w = wd.length.to_f
        ld = Geom::Vector3d.new(ld.x, ld.y, ld.z); ld.normalize!
        ld.reverse! if flip
        ctr = Geom::Point3d.new((c[0].x + c[2].x) / 2.0, (c[0].y + c[2].y) / 2.0, (c[0].z + c[2].z) / 2.0)
        { l: l, w: w, ld: ld, ctr: ctr }
      end

      # 늘인 뒤의 욕조(소스 기준 자리)를 사각형 자리에 놓는 변환
      def place(info, fit, dl)
        up = Geom::Vector3d.new(0, 0, 1)
        if info[:long].zero?
          xa = fit[:ld]; ya = up.cross(xa)
        else
          ya = fit[:ld]; xa = ya.cross(up)
        end
        cu = (info[:u][0] + info[:u][1] + dl) / 2.0          # 늘인 뒤 긴 방향 가운데 (작은 쪽 끝은 그대로, 큰 쪽이 dl 만큼 감)
        cv = (info[:v][0] + info[:v][1]) / 2.0               # 폭은 양옆으로 똑같이 늘어 가운데가 그대로
        cx, cy = info[:long].zero? ? [cu, cv] : [cv, cu]
        zoff = rim.mm.to_f - info[:z][1]
        o = fit[:ctr].offset(xa, -cx).offset(ya, -cy).offset(up, zoff)
        Geom::Transformation.axes(o, xa, ya, up)
      end

      class Tool
        @@cursor = nil unless defined?(@@cursor)

        def activate
          @hit = nil
          @flip = Sketchup.read_default(PREF, 'flip', false) == true
          @info = nil
          @msg = nil
          begin
            @info = Bath.analyze(Bath.definition(Sketchup.active_model))
          rescue StandardError => e
            Bath.log("소스 읽기 오류: #{e.class}: #{e.message}")
            @broken = '욕조 소스를 이 파일로 불러오지 못했습니다 (욕조 소스 파일 자체를 열어 둔 상태에서는 넣을 수 없습니다. 다른 파일에서 써 주세요)'
          end
          help
        end

        def deactivate(view)
          @hit = nil
          view.invalidate
        end

        def resume(view)
          help
          view.invalidate
        end

        def help
          Sketchup.status_text = "#{NAME}: 욕조 자리에 그린 바닥 사각형에 마우스를 올리고 클릭하세요. Tab: 머리 쪽 바꾸기 · 숫자+엔터: 윗면 높이 (지금 #{Bath.rim.round})#{@msg ? " — #{@msg}" : ''}"
          Sketchup.vcb_label = '윗면 높이'
          Sketchup.vcb_value = Bath.rim.round.to_s
        end

        def enableVCB?
          true
        end

        def onUserText(text, view)
          v = text.to_s.gsub(/[^0-9.]/, '').to_f
          if v >= 100.0 && v <= 1500.0
            Sketchup.write_default(PREF, 'rim', v)
          else
            UI.beep
          end
          help
          view.invalidate
        end

        def onSetCursor
          @@cursor ||= begin
            ic = File.join(__dir__, 'bath_cursor.png')
            File.exist?(ic) ? UI.create_cursor(ic, 3, 3) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        # 한 면이 욕조 자리로 쓸 수 있는 바닥 사각형인지 본다. 돌려주는 값: [결과, 안 되는 이유]
        def rect_of(f, tr)
          n = f.normal.transform(tr)
          return [nil, nil] if n.length.to_f < 1.0e-9 || (n.z.to_f / n.length.to_f).abs < 0.98
          pts = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
          # 한 줄로 이어진 점은 뺀다
          pts = pts.each_with_index.reject do |q, i|
            a = pts[i - 1]; b = pts[(i + 1) % pts.size]
            v1 = q - a; v2 = b - q
            v1.length.to_f < 0.01.mm || v2.length.to_f < 0.01.mm || v1.parallel?(v2)
          end.map(&:first)
          square = pts.size == 4 && (0..3).all? do |i|
            a = pts[i] - pts[i - 1]; b = pts[(i + 1) % 4] - pts[i]
            ((a % b) / (a.length.to_f * b.length.to_f)).abs < 0.02
          end
          return [nil, '네모난(직사각형) 바닥 면에 올려 주세요'] unless square
          fit = Bath.layout(pts, @flip)
          lmm = fit[:l] * 25.4; wmm = fit[:w] * 25.4
          if lmm < LIMIT[:l][0] || lmm > LIMIT[:l][1] || wmm < LIMIT[:w][0] || wmm > LIMIT[:w][1]
            return [nil, "사각형 #{lmm.round}×#{wmm.round} 은 욕조로 만들 수 없는 크기입니다 (길이 #{LIMIT[:l].map(&:round).join('~')}, 폭 #{LIMIT[:w].map(&:round).join('~')})"]
          end
          [{ pts: pts, face: f, fit: fit, area: fit[:l] * fit[:w] }, nil]
        end

        # 그 사각형 자리에 이미 욕조가 놓여 있는가
        def taken?(model, hit)
          c = hit[:fit][:ctr]
          near = [hit[:fit][:l], hit[:fit][:w]].min / 3.0
          model.active_entities.any? do |e|
            next false unless Bath.bath?(e)
            bc = e.bounds.center
            Math.hypot(bc.x - c.x, bc.y - c.y) < near && (e.bounds.min.z - c.z).abs < 100.0.mm
          end
        rescue StandardError
          false
        end

        # 커서 아래의 바닥 사각형. 커서 아래에 겹쳐 있는 면을 모두 살펴서(바닥·타일·이미 놓인 욕조에 가려져 있어도) 욕조 자리로 쓸 수 있는 사각형을 찾는다.
        # 여러 개면 가장 작은 것(그려 둔 욕조 자리)을 고른다.
        def probe(view, x, y)
          @msg = @broken
          return nil if @broken
          ph = view.pick_helper
          ph.do_pick(x, y, 12)
          best = nil; why = nil; seen = {}
          ph.count.times do |i|
            path = ph.path_at(i) || []
            next if path.any? { |e| Bath.bath?(e) }          # 이미 놓인 욕조의 면은 건너뛴다
            leaf = path.last
            faces = if leaf.is_a?(Sketchup::Face) then [leaf]
                    elsif leaf.is_a?(Sketchup::Edge) then leaf.faces          # 사각형 테두리 선에 올려도 된다
                    else []
                    end
            tr = ph.transformation_at(i) || Geom::Transformation.new
            faces.each do |f|
              next if !f.valid? || seen[[f, tr.to_a]]
              seen[[f, tr.to_a]] = true
              hit, w = rect_of(f, tr)
              why ||= w
              best = hit if hit && (best.nil? || hit[:area] < best[:area])
            end
          end
          unless best
            @msg = why
            return nil
          end
          if taken?(view.model, best)
            @msg = '이 자리에는 이미 욕조가 있습니다 (겹쳐 넣지 않습니다)'
            return nil
          end
          best
        rescue StandardError => e
          Bath.log("찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        def onMouseMove(_flags, x, y, view)
          @lx = x; @ly = y
          @hit = probe(view, x, y)
          help
          view.invalidate
        end

        def onKeyDown(key, _repeat, _flags, view)
          return false unless key == 9          # Tab: 머리 쪽 앞뒤 바꾸기
          @flip = !@flip
          Sketchup.write_default(PREF, 'flip', @flip)
          @hit = probe(view, @lx, @ly) if @lx
          view.invalidate
          true
        end

        def onCancel(_reason, view)
          view.model.select_tool(nil)
        end

        def getExtents
          bb = Geom::BoundingBox.new
          if @hit
            up = Geom::Vector3d.new(0, 0, Bath.rim.mm.to_f)
            @hit[:pts].each { |q| bb.add(q); bb.add(q.offset(up)) }
          end
          bb
        end

        # 넣기 전 미리보기: 욕조 윗면 테두리, 물 담기는 안쪽, 배수구 쪽 표시, 머리 쪽 글자
        def draw(view)
          Bath.why(view, @msg, @lx, @ly) unless @hit
          return unless @hit
          fit = @hit[:fit]
          up = Geom::Vector3d.new(0, 0, 1)
          ld = fit[:ld]; wd = up.cross(ld)
          h = Bath.rim.mm.to_f
          l = fit[:l]; w = fit[:w]
          at = lambda { |a, b, z| fit[:ctr].offset(ld, a).offset(wd, b).offset(up, z) }
          top = [at.call(-l / 2, -w / 2, h), at.call(l / 2, -w / 2, h), at.call(l / 2, w / 2, h), at.call(-l / 2, w / 2, h)]
          blue = Sketchup::Color.new(30, 90, 200)
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 60)
          view.draw(GL_POLYGON, top)
          view.line_width = 3
          view.drawing_color = blue
          view.draw(GL_LINE_LOOP, top)
          view.line_width = 1
          legs = []
          @hit[:pts].each { |q| legs << q << q.offset(up, h) }
          view.draw(GL_LINES, legs)
          rimw = 45.0.mm.to_f
          inner = [at.call(-l / 2 + rimw, -w / 2 + rimw, h), at.call(l / 2 - rimw, -w / 2 + rimw, h), at.call(l / 2 - rimw, w / 2 - rimw, h), at.call(-l / 2 + rimw, w / 2 - rimw, h)]
          view.line_width = 2
          view.draw(GL_LINE_LOOP, inner)
          # 배수구 쪽: 소스에서 배수구가 긴 방향의 작은 쪽 끝이면 -ld 쪽, 아니면 +ld 쪽
          low = @info ? @info[:drain_low] : true
          dsign = low ? -1.0 : 1.0
          dd = @info && @info[:drain] ? (low ? @info[:drain][0] - @info[:u][0] : @info[:u][1] - @info[:drain][0]) : 250.0.mm.to_f
          dc = at.call(dsign * (l / 2 - dd), 0, h)
          circ = (0...16).map { |i| a = Math::PI * 2 * i / 16; dc.offset(ld, 35.0.mm.to_f * Math.cos(a)).offset(wd, 35.0.mm.to_f * Math.sin(a)) }
          view.drawing_color = Sketchup::Color.new(215, 50, 40)
          view.draw(GL_LINE_LOOP, circ)
          txt = lambda do |pt, s, col|
            sc = view.screen_coords(pt)
            begin
              view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y - 10, 0), s, color: col, size: 13, bold: true)
            rescue StandardError
              view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y - 10, 0), s)
            end
          end
          txt.call(at.call(-dsign * (l / 2 - 200.0.mm.to_f), 0, h), '머리', blue)
          txt.call(at.call(dsign * (l / 2 - dd), w / 4, h), '배수구', Sketchup::Color.new(215, 50, 40))
          sc = view.screen_coords(@hit[:pts][0].offset(up, h))
          view.draw_text(Geom::Point3d.new(sc.x + 12, sc.y + 12, 0), "#{NAME} #{(l * 25.4).round}×#{(w * 25.4).round} · 윗면 높이 #{Bath.rim.round}")
        rescue StandardError => e
          Bath.log("미리보기 오류: #{e.class}: #{e.message}")
        end

        def onLButtonDown(_flags, x, y, view)
          hit = probe(view, x, y)
          unless hit
            UI.beep
            help
            return
          end
          model = view.model
          model.start_operation(NAME, true)
          begin
            g = Bath.build(model, hit[:pts], @flip)
            model.commit_operation
            model.selection.clear
            model.selection.add(g) if g && g.valid?
          rescue StandardError => e
            model.abort_operation
            Bath.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
            @msg = "만들지 못했습니다: #{e.message}"
            UI.beep
          end
          @hit = nil
          help
          view.invalidate
        end
      end
      # ================= 욕조 옆 타일 =================
      def apron_start
        Sketchup.active_model.select_tool(ApronTool.new)
      end

      # 림 끝선에서 타일 겉면까지 들어가는 깊이 (mm)
      def tuck
        v = Sketchup.read_default(PREF, 'tuck', 10.0).to_f
        v >= 0.0 && v <= 100.0 ? v : 10.0
      end

      def bath?(e)
        e.is_a?(Sketchup::Group) && e.valid? && (e.get_attribute(PREF, 'bath') == true || e.name == NAME)
      end

      # 타일을 넣을 타일 마감 그룹: 골라 둔 것 → 욕조와 겹치는 것 → 하나뿐인 것 → 없으면 새로
      def master_for(model, tub)
        sel = model.selection.to_a.select { |g| TileFinish.finish_master?(g) }
        return sel.first if sel.size == 1
        all = model.entities.grep(Sketchup::Group).select { |g| TileFinish.finish_master?(g) }
        return TileFinish.mark_master(model.entities.add_group) if all.empty?
        tb = tub.bounds
        all.find { |g| !g.bounds.intersect(tb).empty? } || all.min_by { |g| g.bounds.center.distance(tb.center) }
      end

      class ApronTool
        @@cursor = nil unless defined?(@@cursor)

        def activate
          @hit = nil
          @s = TileFinish.settings
          help
        end

        def deactivate(view)
          @hit = nil
          view.invalidate
        end

        def resume(view)
          help
          view.invalidate
        end

        def help
          Sketchup.status_text = "욕조 옆 타일: 욕조 옆면에 마우스를 올리고 클릭하세요 (타일 #{@s[:wall].to_f.round(1)}mm, 바닥에서 림 밑면까지). 숫자+엔터: 림 끝에서 들어가는 깊이 (지금 #{Bath.tuck.round})#{@msg ? " — #{@msg}" : ''}"
          Sketchup.vcb_label = '들어가는 깊이'
          Sketchup.vcb_value = Bath.tuck.round.to_s
        end

        def enableVCB?
          true
        end

        def onUserText(text, view)
          t = text.to_s.strip
          v = t.gsub(/[^0-9.]/, '').to_f
          if t =~ /\d/ && v >= 0.0 && v <= 100.0
            Sketchup.write_default(PREF, 'tuck', v)
          else
            UI.beep
          end
          @hit = probe(view, @lx, @ly) if @lx
          help
          view.invalidate
        end

        def onSetCursor
          @@cursor ||= begin
            ic = File.join(__dir__, 'bathtile_cursor.png')
            File.exist?(ic) ? UI.create_cursor(ic, 3, 3) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        def onCancel(_reason, view)
          view.model.select_tool(nil)
        end

        # 커서 아래의 욕조와, 그 욕조의 어느 옆면인지 읽어 타일이 생길 자리를 구한다 (모델은 안 바꿈)
        def probe(view, x, y)
          @msg = nil
          model = view.model
          if model.active_path
            @msg = '그룹 편집을 끝낸 뒤에 쓰세요'
            return nil
          end
          ph = view.pick_helper
          ph.do_pick(x, y)
          tub = nil; ttr = nil
          @msg = '욕조(이 버튼으로 넣은 아크릴욕조)의 옆면에 올려 주세요' if ph.count > 0
          (0...ph.count).each do |i|
            path = ph.path_at(i)
            k = path.index { |e| Bath.bath?(e) }
            next unless k
            tub = path[k]
            ttr = Geom::Transformation.new
            path[0..k].each { |e| ttr *= e.transformation if e.respond_to?(:transformation) }
            break
          end
          return nil unless tub
          @msg = nil
          b = tub.definition.bounds
          inv = ttr.inverse
          ray = view.pickray(x, y)
          o = ray[0].transform(inv); dv = ray[1].transform(inv)
          # 보는 선이 욕조 상자의 어느 옆면으로 들어오는지 (윗면으로 들어오면 가장 가까운 옆면)
          lo = [b.min.x.to_f, b.min.y.to_f, b.min.z.to_f]; hi = [b.max.x.to_f, b.max.y.to_f, b.max.z.to_f]
          oa = o.to_a.map(&:to_f); da = dv.to_a.map(&:to_f)
          tin = -1.0e18; axis = nil; sgn = 0
          3.times do |a|
            next if da[a].abs < 1.0e-12
            t1 = (lo[a] - oa[a]) / da[a]; t2 = (hi[a] - oa[a]) / da[a]
            tn = [t1, t2].min
            if tn > tin
              tin = tn; axis = a; sgn = t1 < t2 ? -1 : 1
            end
          end
          return nil unless axis
          if axis == 2
            q = [oa[0] + da[0] * tin, oa[1] + da[1] * tin]
            cand = [[(q[0] - lo[0]).abs, 0, -1], [(hi[0] - q[0]).abs, 0, 1], [(q[1] - lo[1]).abs, 1, -1], [(hi[1] - q[1]).abs, 1, 1]].min_by(&:first)
            axis = cand[1]; sgn = cand[2]
          end
          other = 1 - axis
          t = @s[:wall].to_f.mm.to_f
          tk = Bath.tuck.mm.to_f
          edge = sgn > 0 ? hi[axis] : lo[axis]                 # 그 면의 림 끝선
          lp = lambda do |along, depth, z|                     # 욕조 기준 자리 → 월드. depth: 림 끝선에서 안쪽으로 들어간 깊이
            a = [0.0, 0.0, z]
            a[axis] = edge - sgn * depth
            a[other] = along
            Geom::Point3d.new(a).transform(ttr)
          end
          nw = Geom::Vector3d.new(axis.zero? ? sgn : 0, axis.zero? ? 0 : sgn, 0).transform(ttr); nw.normalize!   # 그 면이 보는 쪽
          aw = Geom::Vector3d.new(axis.zero? ? 0 : 1, axis.zero? ? 1 : 0, 0).transform(ttr); aw.normalize!       # 면을 따라가는 쪽
          up = Geom::Vector3d.new(0, 0, 1)
          ztop = hi[2]
          topw = lp.call((lo[other] + hi[other]) / 2.0, 0.0, ztop)
          # 바닥 높이: 타일이 설 바로 그 자리(림 밑)와 그 면 바로 바깥을 내려다봐서 닿는 곳 중 가장 높은 곳.
          # (바닥 타일이 욕조 자리까지만 깔려 있어도, 타일이 그 바닥 타일 위에 서게 한다)
          zf = nil
          [0.5, 0.2, 0.8].each do |k|
            along = lo[other] + (hi[other] - lo[other]) * k
            under = lp.call(along, tk + t / 2.0, ztop)
            starts = [Geom::Point3d.new(under.x, under.y, topw.z.to_f - 80.0.mm.to_f), lp.call(along, 0.0, ztop).offset(nw, 30.0.mm.to_f)]
            starts.each do |st|
              h = model.raytest([st, up.reverse])
              next unless h && h[0].z.to_f < topw.z.to_f - 100.0.mm.to_f && !(h[1] || []).include?(tub)
              zf = zf ? [zf, h[0].z.to_f].max : h[0].z.to_f
            end
          end
          # 옆에 바닥 면이 없으면(욕조 크기만 한 사각형 위에 놓은 경우 등) 욕조를 놓을 때의 바닥 높이를 쓴다
          zf ||= topw.z.to_f - (tub.get_attribute(PREF, 'rim') || Bath.rim).to_f.mm.to_f
          # 림 밑면 높이: 타일이 설 자리에서 올려다봐서 욕조에 처음 닿는 곳
          zr = nil
          [0.5, 0.25, 0.75].each do |k|
            st = lp.call(lo[other] + (hi[other] - lo[other]) * k, tk + t / 2.0, ztop)
            st = Geom::Point3d.new(st.x, st.y, zf + 1.0.mm.to_f)
            h = nil
            6.times do            # 전에 만든 옆 타일 같은 다른 것에 먼저 닿으면 그 너머로 계속 올려다본다
              h = model.raytest([st, up])
              break if h.nil? || (h[1] || []).include?(tub)
              st = Geom::Point3d.new(st.x, st.y, h[0].z.to_f + 0.5.mm.to_f)
              h = nil
            end
            next unless h
            zr = zr ? [zr, h[0].z.to_f].min : h[0].z.to_f
          end
          zr ||= topw.z.to_f - 40.0.mm.to_f
          if zr - zf < 20.0.mm.to_f
            @msg = '림 밑에 타일이 들어갈 높이가 없습니다'
            return nil
          end
          # 양 끝: 벽이 바로 붙어 있으면 벽까지, 아니면 옆면 타일 겉면 자리까지
          ends = [[lo[other], -1.0], [hi[other], 1.0]].map do |pos, dir|
            st = lp.call(pos - dir * 5.0.mm.to_f, tk + t / 2.0, ztop)
            st = Geom::Point3d.new(st.x, st.y, (zf + zr) / 2.0)
            h = model.raytest([st, dir > 0 ? aw : aw.reverse])
            d = h ? h[0].distance(st).to_f : nil
            if d && d < 45.0.mm.to_f && !(h[1] || []).include?(tub)
              pos + dir * (d - 5.0.mm.to_f)
            else
              pos - dir * tk
            end
          end
          base = [[ends[0], tk], [ends[1], tk], [ends[1], tk + t], [ends[0], tk + t]].map do |along, depth|
            q = lp.call(along, depth, ztop)
            Geom::Point3d.new(q.x, q.y, zf)
          end
          side = "#{axis}#{sgn > 0 ? '+' : '-'}"
          { tub: tub, side: side, base: base, h: zr - zf, len: (ends[1] - ends[0]).abs, t: t }
        rescue StandardError => e
          Bath.log("욕조 옆 타일 찾기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
          nil
        end

        def onMouseMove(_flags, x, y, view)
          @lx = x; @ly = y
          @hit = probe(view, x, y)
          help
          view.invalidate
        end

        def getExtents
          bb = Geom::BoundingBox.new
          if @hit
            up = Geom::Vector3d.new(0, 0, @hit[:h])
            @hit[:base].each { |q| bb.add(q); bb.add(q.offset(up)) }
          end
          bb
        end

        # 넣기 전 미리보기: 타일이 생길 자리를 주황색 판으로
        def draw(view)
          Bath.why(view, @msg, @lx, @ly) unless @hit
          return unless @hit
          up = Geom::Vector3d.new(0, 0, @hit[:h])
          b = @hit[:base]; tp = b.map { |q| q.offset(up) }
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(245, 157, 50, 90)
          view.draw(GL_QUADS, [b[0], b[1], tp[1], tp[0]])
          view.line_width = 2
          view.drawing_color = Sketchup::Color.new(245, 140, 25)
          view.draw(GL_LINE_LOOP, b)
          view.draw(GL_LINE_LOOP, tp)
          view.draw(GL_LINES, b.zip(tp).flatten)
          sc = view.screen_coords(tp[0])
          view.draw_text(Geom::Point3d.new(sc.x + 12, sc.y - 22, 0), "욕조 옆 타일 #{(@hit[:t] * 25.4).round(1)}mm · 길이 #{(@hit[:len] * 25.4).round} · 높이 #{(@hit[:h] * 25.4).round} · 림 안쪽 #{Bath.tuck.round}")
        rescue StandardError => e
          Bath.log("욕조 옆 타일 미리보기 오류: #{e.class}: #{e.message}")
        end

        def onLButtonDown(_flags, x, y, view)
          hit = probe(view, x, y)
          unless hit
            UI.beep
            help
            return
          end
          model = view.model
          model.start_operation('욕조 옆 타일', true)
          begin
            master = Bath.master_for(model, hit[:tub])
            key = "#{hit[:tub].persistent_id}:#{hit[:side]}"
            me = master.entities
            # 같은 면에 전에 만든 것이 있으면 지우고 새로 만든다 (예전 방식으로 따로 덩어리가 된 것도 같이)
            me.grep(Sketchup::Group).each do |b|
              next unless b.valid?
              b.erase! if b.get_attribute(PREF, 'apron') == key
              next unless b.valid?
              b.entities.grep(Sketchup::Group).select { |g| g.get_attribute(PREF, 'apron') == key }.each(&:erase!)
            end
            old = me.grep(Sketchup::Face).select { |f| f.get_attribute(PREF, 'apron') == key }
            unless old.empty?
              oe = old.flat_map(&:edges).uniq
              me.erase_entities(old)
              me.erase_entities(oe.select { |e| e.valid? && e.faces.empty? })
            end
            # 타일 그룹 안에 따로 덩어리를 두지 않고, 타일 그룹의 면으로 바로 넣는다 (임시 덩어리로 만든 뒤 풀어 넣음)
            inv = master.transformation.inverse
            g = me.add_group
            f = g.entities.add_face(hit[:base].map { |q| q.transform(inv) })
            f.pushpull(f.normal.z > 0 ? hit[:h] : -hit[:h])
            made = g.explode
            (made || []).each { |e| e.set_attribute(PREF, 'apron', key) if e.valid? && (e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge)) }
            model.commit_operation
            Bath.log("욕조 옆 타일: 면 #{hit[:side]} 길이 #{(hit[:len] * 25.4).round} 높이 #{(hit[:h] * 25.4).round} 두께 #{(hit[:t] * 25.4).round(1)} 림 안쪽 #{Bath.tuck.round} | 타일 그룹 #{master.name}")
          rescue StandardError => e
            model.abort_operation
            Bath.log("욕조 옆 타일 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
            @msg = "만들지 못했습니다: #{e.message}"
            UI.beep
          end
          @hit = nil
          help
          view.invalidate
        end
      end
    end
  end
end
