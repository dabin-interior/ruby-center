# encoding: UTF-8
# 아크릴욕조 넣기 — 덧붙인 기능
#   1) 네모를 그려 두지 않아도, 벽(과 젠다이·파티션 끝)으로 둘러싸인 욕조 자리에 마우스를 올리면 그 공간을 읽어 자리를 잡는다.
#      (그려 둔 네모가 있으면 전처럼 그 네모를 쓴다)
#   2) 네모로 만든 경우, 욕조를 만들고 나면 그 네모 면은 지운다.
#   3) 화면 아래 막대의 '타일 마감'을 켜 두면, 욕조를 만들 때 벽에 붙지 않은 옆면을 타일 그룹의 타일로 바로 막는다.
#      '에이프런 마감'을 켜 두면, 그 옆면을 욕조와 같은 재질·색의 판으로 막고 그 판은 욕조 그룹 안에 들어간다.
module Dabin
  module TileFinish
    module Bath
      # 욕조 옆면 마감: 'none' 안 막음 / 'tile' 타일 그룹의 타일로 막음 / 'apron' 욕조와 같은 재질의 에이프런으로 막음(욕조 그룹 안)
      def side_mode
        v = Sketchup.read_default(PREF, 'side_mode', 'none').to_s
        %w[none tile apron].include?(v) ? v : 'none'
      end

      # ---------- 1) 공간 읽기 ----------
      module Space
        extend self
        FAR = 6000.0
        WIDE = 900.0 unless defined?(WIDE)        # 짧은 쪽이 이보다 넓으면 욕조 자리가 아니라 욕실 전체다
        TUB_W = 750.0 unless defined?(TUB_W)      # 그때 잡는 욕조 폭

        def world_normal(path)
          f = path.last
          return nil unless f.is_a?(Sketchup::Face)
          tr = Geom::Transformation.new
          path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          n = f.normal.transform(tr)
          n.length.to_f < 1.0e-9 ? nil : n.normalize
        end

        # 젠다이 위의 인조대리석 상판(끝이 10 나와 있음)과 욕조 옆 타일은 벽으로 치지 않는다
        # 세면대·수전·욕실장·양변기 같은 소스(소스 보관함·소스넣기로 넣은 것)도 벽이 아니다.
        # (이것들을 벽으로 쳐서, 세면대나 욕실장이 있는 욕실에서는 욕조 자리가 그 앞까지만 좁게 잡혔다)
        def skip?(e)
          if e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group)
            return true if e.get_attribute(Jendai::PREF, 'stone_cap')
            return true if e.definition.get_attribute('DabinLibrary', 'src') || e.get_attribute('DabinLibrary', 'src') || e.get_attribute('DabinLight', 'light')
          end
          e.is_a?(Sketchup::Face) && e.get_attribute(PREF, 'apron') ? true : false
        end

        # 그 점에서 그 쪽으로 처음 닿는 곳까지의 거리 (욕조는 지나친다). 안 닿으면 nil
        def reach(model, pt, dir)
          o = pt
          40.times do            # 소스 하나를 지나는 데 면을 여러 번 만난다
            h = model.raytest([o, dir], true)
            return nil unless h
            return [h[0].distance(pt).to_f, h[1]] unless (h[1] || []).any? { |e| Bath.bath?(e) || skip?(e) }
            o = h[0].offset(dir, 1.0.mm)
          end
          nil
        end

        # 돌려주는 값: [자리, 안 되는 이유]
        def find(view, x, y, flip)
          model = view.model
          h = model.raytest(view.pickray(x, y), true)
          return [nil, nil] unless h
          path = h[1] || []
          return [nil, nil] if path.any? { |e| Bath.bath?(e) }
          n = world_normal(path)
          return [nil, nil] unless n && n.z > 0.98          # 바닥(위를 보는 면)에 올렸을 때만
          p0 = h[0]
          up = Geom::Vector3d.new(0, 0, 1)
          # 바닥 가까이부터 젠다이 선반 높이까지 본다 (선반이 떠 있는 젠다이도 그 앞면에서 멈추게)
          hs = [150.0, 450.0, 750.0, 1000.0, 1150.0].map { |q| q.mm.to_f }
          far = FAR.mm.to_f
          # 가장 가까운 벽을 찾아 그 벽에 맞춘 방향을 쓴다
          base = p0.offset(up, hs[0])
          best = nil
          24.times do |i|
            a = Math::PI * 2 * i / 24
            d = Geom::Vector3d.new(Math.cos(a), Math.sin(a), 0)
            r = reach(model, base, d)
            next unless r && r[0] < far
            best = [r[0], d, r[1]] if best.nil? || r[0] < best[0]
          end
          return [nil, '벽으로 둘러싸인 욕조 자리에 올려 주세요 (또는 바닥에 네모를 그려 주세요)'] unless best
          wn = world_normal(best[2])
          av = wn && wn.z.abs < 0.1 ? Geom::Vector3d.new(-wn.x, -wn.y, 0) : best[1]
          av.normalize!
          av.reverse! if (av % best[1]) < 0
          bv = up * av
          dirs = [av, av.reverse, bv, bv.reverse]
          dist = dirs.map do |d|
            hs.map { |z| r = reach(model, p0.offset(up, z), d); r ? r[0] : far }.min
          end
          # 옆으로 훑어서 젠다이·파티션 끝 같은 튀어나온 것까지 줄인다
          3.times do
            4.times do |k|
              d = dirs[k]
              cross = k < 2 ? [dirs[2], dist[2], dist[3]] : [dirs[0], dist[0], dist[1]]
              lo = -cross[2]; hi = cross[1]
              len = hi - lo
              next if len <= 40.0.mm.to_f
              inset = 15.0.mm.to_f
              ss = [lo + inset, lo + len * 0.25, lo + len * 0.5, lo + len * 0.75, hi - inset]
              m = far
              ss.each do |s|
                hs.each do |z|
                  r = reach(model, p0.offset(cross[0], s).offset(up, z), d)
                  m = r[0] if r && r[0] < m
                end
              end
              dist[k] = m
            end
          end
          return [nil, '벽으로 둘러싸인 욕조 자리에 올려 주세요 (또는 바닥에 네모를 그려 주세요)'] if dist.any? { |q| q >= far - 1.0 }
          c = lambda { |a, b| Geom::Point3d.new(p0.x, p0.y, p0.z).offset(av, a).offset(bv, b) }
          pts = [c.call(-dist[1], -dist[3]), c.call(dist[0], -dist[3]), c.call(dist[0], dist[2]), c.call(-dist[1], dist[2])]
          # 욕조 자리가 따로 없는 넓은 욕실(짧은 쪽이 900 넘음): 방 전체를 욕조로 잡지 않는다.
          # 욕조는 방의 짧은 쪽으로 벽에서 벽까지 놓고(길이), 긴 쪽의 두 끝 가운데 마우스에 가까운 끝 벽에 붙인다. 폭은 TUB_W
          sa = dist[0] + dist[1]
          sb = dist[2] + dist[3]
          if [sa, sb].min > WIDE.mm.to_f
            tw = TUB_W.mm.to_f
            if sa <= sb          # 짧은 쪽 = av 방향 → 욕조 길이는 av 로, 끝은 bv 의 가까운 벽
              b0, b1 = dist[2] <= dist[3] ? [dist[2] - tw, dist[2]] : [-dist[3], -dist[3] + tw]
              pts = [c.call(-dist[1], b0), c.call(dist[0], b0), c.call(dist[0], b1), c.call(-dist[1], b1)]
            else                 # 짧은 쪽 = bv 방향
              a0, a1 = dist[0] <= dist[1] ? [dist[0] - tw, dist[0]] : [-dist[1], -dist[1] + tw]
              pts = [c.call(a0, -dist[3]), c.call(a1, -dist[3]), c.call(a1, dist[2]), c.call(a0, dist[2])]
            end
          end
          fit = Bath.layout(pts, flip)
          lmm = fit[:l] * 25.4; wmm = fit[:w] * 25.4
          if lmm < LIMIT[:l][0] || lmm > LIMIT[:l][1] || wmm < LIMIT[:w][0] || wmm > LIMIT[:w][1]
            return [nil, "이 공간 #{lmm.round}×#{wmm.round} 은 욕조 크기가 아닙니다 (길이 #{LIMIT[:l].map(&:round).join('~')}, 폭 #{LIMIT[:w].map(&:round).join('~')}). 바닥에 네모를 그려서 넣을 수 있습니다"]
          end
          [{ pts: pts, face: nil, fit: fit, area: fit[:l] * fit[:w], auto: true }, nil]
        rescue StandardError => e
          Bath.log("공간 읽기 오류: #{e.class}: #{e.message}")
          [nil, nil]
        end
      end

      # ---------- 2) 그려 둔 네모 지우기 ----------
      # 따로 그린 네모면 면과 선을 지우고, 바닥 면 위에 그어 둔 네모면 선만 지워 바닥 면으로 되돌린다
      def drop_rect(face)
        return unless face && face.valid?
        ents = face.parent.entities
        edges = face.edges
        if edges.all? { |e| e.faces.size == 1 }
          ents.erase_entities([face] + edges)
        else
          others = edges.flat_map(&:faces).uniq - [face]
          if others.size == 1 && edges.all? { |e| e.faces.size == 2 } && others[0].normal.parallel?(face.normal)
            # 바닥 면 한가운데에 그어 둔 네모: 선을 지우면 바닥 면도 같이 없어지므로, 지운 뒤 바닥 면을 다시 채운다
            big = others[0]
            return unless big.loops.size == 2          # 다른 구멍이 더 있는 면은 건드리지 않는다
            pts = big.outer_loop.vertices.map(&:position)
            mat = big.material; back = big.back_material; layer = big.layer; nrm = big.normal
            ents.erase_entities(edges)
            nf = ents.add_face(pts)
            if nf
              nf.reverse! if (nf.normal % nrm) < 0
              nf.material = mat; nf.back_material = back; nf.layer = layer
            end
          else
            # 바닥 면과 맞닿아 있던 선만 지운다. 한꺼번에 지우면 바닥 면까지 같이 없어지므로 하나씩 지워 바닥 면과 합친다
            shared = edges.select { |e| e.faces.size == 2 && e.faces[0].normal.parallel?(e.faces[1].normal) }
            shared.each { |e| e.erase! if e.valid? }
          end
        end
      rescue StandardError => e
        Bath.log("네모 지우기 오류: #{e.class}: #{e.message}")
      end

      # ---------- 3) 옆면 타일로 막기 ----------
      FakePick = Struct.new(:tub) do
        def do_pick(*_a); 1; end
        def count; 1; end
        def path_at(_i); [tub]; end
      end unless const_defined?(:FakePick)
      FakeView = Struct.new(:model, :tub, :ray) do
        def pick_helper; FakePick.new(tub); end
        def pickray(_x, _y); ray; end
      end unless const_defined?(:FakeView)

      # 욕조 옆 타일 한 면을 타일 그룹에 넣는다 (욕조 옆 타일 도구가 하는 것과 같다. 작업 묶음은 부르는 쪽에서 연다)
      def apron_make(model, hit)
        master = master_for(model, hit[:tub])
        master.make_unique
        key = "#{hit[:tub].persistent_id}:#{hit[:side]}"
        me = master.entities
        old = me.grep(Sketchup::Face).select { |f| f.get_attribute(PREF, 'apron') == key }
        unless old.empty?
          oe = old.flat_map(&:edges).uniq
          me.erase_entities(old)
          me.erase_entities(oe.select { |e| e.valid? && e.faces.empty? })
        end
        inv = master.transformation.inverse
        g = me.add_group
        f = g.entities.add_face(hit[:base].map { |q| q.transform(inv) })
        f.pushpull(f.normal.z > 0 ? hit[:h] : -hit[:h])
        made = g.explode
        (made || []).each { |e| e.set_attribute(PREF, 'apron', key) if e.valid? && (e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge)) }
        true
      end

      # 욕조에서 가장 넓게 쓰인 재질 (에이프런을 같은 질감·색으로 만들려고)
      def tub_material(tub)
        area = Hash.new(0.0)
        walk = lambda do |ents, inherit, depth|
          ents.each do |e|
            if e.is_a?(Sketchup::Face)
              m = e.material || inherit
              area[m] += e.area if m
            elsif depth < 3 && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
              walk.call(e.definition.entities, e.material || inherit, depth + 1)
            end
          end
        end
        walk.call(tub.entities, tub.material, 0)
        area.max_by { |_m, a| a }&.first
      end

      # 에이프런 한 면을 욕조 그룹 안에 넣는다 (욕조와 같은 재질)
      def apron_panel(_model, hit, mat)
        tub = hit[:tub]
        key = "panel:#{hit[:side]}"
        te = tub.entities
        old = te.grep(Sketchup::Face).select { |f| f.get_attribute(PREF, 'apron') == key }
        unless old.empty?
          oe = old.flat_map(&:edges).uniq
          te.erase_entities(old)
          te.erase_entities(oe.select { |e| e.valid? && e.faces.empty? })
        end
        inv = tub.transformation.inverse
        g = te.add_group
        f = g.entities.add_face(hit[:base].map { |q| q.transform(inv) })
        f.pushpull(f.normal.z > 0 ? hit[:h] : -hit[:h])
        g.entities.grep(Sketchup::Face).each { |q| q.material = mat } if mat
        made = g.explode
        (made || []).each { |e| e.set_attribute(PREF, 'apron', key) if e.valid? && (e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge)) }
        true
      end

      # 벽에 붙지 않은 옆면마다 막는다 (mode: 'tile' 타일 / 'apron' 에이프런). 돌려주는 값: 막은 면 수
      def close_sides(model, tub, mode = 'tile')
        return 0 if model.active_path
        b = tub.definition.bounds
        ttr = tub.transformation
        lo = [b.min.x.to_f, b.min.y.to_f, b.min.z.to_f]; hi = [b.max.x.to_f, b.max.y.to_f, b.max.z.to_f]
        made = 0
        mat = mode == 'apron' ? tub_material(tub) : nil
        @tuck_force = 0.0          # 욕조를 넣으면서 바로 막을 때는 욕조 끝선(림 끝)에 딱 맞춘다
        [[0, -1], [0, 1], [1, -1], [1, 1]].each do |axis, sgn|
          other = 1 - axis
          nw = Geom::Vector3d.new(axis.zero? ? sgn : 0, axis.zero? ? 0 : sgn, 0).transform(ttr); nw.normalize!
          at = lambda do |k, z|
            a = [0.0, 0.0, z]
            a[axis] = sgn > 0 ? hi[axis] : lo[axis]
            a[other] = lo[other] + (hi[other] - lo[other]) * k
            Geom::Point3d.new(a).transform(ttr)
          end
          # 림 바깥 가까이(150 안)에 벽(또는 벽 타일)이 있는 면은 막지 않는다 (보이지 않는 틈에 얇은 판이 생기지 않게)
          closed = [0.25, 0.5, 0.75].count do |k|
            st = at.call(k, hi[2] - 10.0.mm.to_f).offset(nw, 1.0.mm.to_f)
            h = model.raytest([st, nw], true)
            h && h[0].distance(st).to_f < 150.0.mm.to_f && !(h[1] || []).include?(tub)
          end
          # 그 면 바로 바깥 위쪽에 젠다이 선반 같은 것이 덮고 있으면(욕조 끝이 젠다이에 붙은 자리) 막지 않는다
          over = [0.25, 0.5, 0.75].count do |k|
            st = at.call(k, hi[2]).offset(nw, 5.0.mm.to_f)
            h = model.raytest([st, Geom::Vector3d.new(0, 0, 1)], true)
            h && h[0].distance(st).to_f < 1300.0.mm.to_f && !(h[1] || []).include?(tub)
          end
          next if closed >= 2 || over >= 2
          mid = at.call(0.5, (lo[2] + hi[2]) / 2.0)
          tool = ApronTool.new
          tool.instance_variable_set(:@s, TileFinish.settings)
          hit = tool.probe(FakeView.new(model, tub, [mid.offset(nw, 1000.0.mm.to_f), nw.reverse]), 0, 0)
          next unless hit
          made += 1 if mode == 'apron' ? apron_panel(model, hit, mat) : apron_make(model, hit)
        end
        made
      rescue StandardError => e
        Bath.log("옆면 막기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
        0
      ensure
        @tuck_force = nil
      end

      # 림 끝선에서 타일 겉면까지 들어가는 깊이 (mm). 욕조를 넣으면서 바로 막을 때는 0 (끝선에 맞춤)
      def tuck
        return @tuck_force if @tuck_force
        v = Sketchup.read_default(PREF, 'tuck', 10.0).to_f
        v >= 0.0 && v <= 100.0 ? v : 10.0
      end

      # ---------- 화면 아래 막대 ----------
      module BBar
        RH = 34 unless const_defined?(:RH)
        GAP = 8 unless const_defined?(:GAP)
        PAD = 14 unless const_defined?(:PAD)

        def self.layout(view)
          sm = Bath.side_mode
          row = [['tile', '타일 마감', 104, sm == 'tile' ? :chk_on : :chk], ['apron', '에이프런 마감', 132, sm == 'apron' ? :chk_on : :chk], [nil, '윗면 높이', 70, :lab], ['r-', '', 34, :minus], [nil, Bath.rim.round.to_s, 72, :val], ['r+', '', 34, :plus], [nil, 'mm', 30, :lab]]
          w = row.sum { |c| c[2] } + GAP * (row.size - 1)
          bw = w + PAD * 2; bh = RH + PAD * 2
          bx = ((view.vpwidth - bw) / 2.0).round; by = (view.vpheight - bh - 46.0).round
          x = bx + PAD; y = by + PAD
          cells = row.map { |id, t, cw, kind| c = [id, x, y, cw, RH, t, kind]; x += cw + GAP; c }
          [cells, [bx, by, bw, bh]]
        end

        def self.hit(view, x, y)
          cells, box = layout(view)
          return nil if x < box[0] || x > box[0] + box[2] || y < box[1] || y > box[1] + box[3]
          c = cells.find { |q| q[0] && x >= q[1] && x <= q[1] + q[3] && y >= q[2] && y <= q[2] + q[4] }
          c ? c[0] : :bar
        rescue StandardError
          nil
        end

        def self.draw(view)
          j = Jendai::JBar
          cells, box = layout(view)
          c = Sketchup::Color
          blue = c.new(20, 92, 214); dark = c.new(0, 0, 0); white = c.new(255, 255, 255)
          soft = c.new(236, 240, 246); edge = c.new(196, 203, 215)
          view.line_stipple = ''
          j.fill(view, box[0] + 2, box[1] + 3, box[2], box[3], 12, c.new(0, 0, 0, 40))
          j.fill(view, box[0], box[1], box[2], box[3], 12, c.new(252, 253, 255), edge)
          cells.each do |_id, x, y, w, h, t, kind|
            ty = y + (h - 18) / 2.0
            case kind
            when :chk, :chk_on
              on = kind == :chk_on
              j.fill(view, x, y, w, h, 7, on ? c.new(198, 220, 255) : soft, on ? blue : edge)
              bx = x + 12; by = y + (h - 16) / 2.0
              j.fill(view, bx, by, 16, 16, 3, on ? blue : white, on ? blue : c.new(40, 44, 52))
              j.seg(view, [[bx + 3.5, by + 8.5], [bx + 7, by + 12], [bx + 7, by + 12], [bx + 13, by + 4.5]], white, 2) if on
              j.text(view, x + 36, ty, t, nil, false, TextAlignLeft)
            when :minus, :plus
              j.fill(view, x, y, w, h, 7, soft, edge)
              cx = x + w / 2.0; cy = y + h / 2.0
              l = [[cx - 6, cy], [cx + 6, cy]]
              l += [[cx, cy - 6], [cx, cy + 6]] if kind == :plus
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
      end

      class Tool
        unless method_defined?(:probe_plain)
          alias_method :probe_plain, :probe
          alias_method :draw_plain, :draw
          alias_method :deactivate_plain, :deactivate
          alias_method :activate_plain, :activate
        end

        def activate
          activate_plain
          Sketchup.active_model.active_view.invalidate
        end

        def help
          Sketchup.status_text = "#{NAME}: 욕조 자리(벽으로 둘러싸인 공간이나 그려 둔 바닥 네모)에 마우스를 올리고 클릭하세요. Tab: 머리 쪽 바꾸기 · 숫자+엔터: 윗면 높이 (지금 #{Bath.rim.round})#{@msg ? " — #{@msg}" : ''}"
          Sketchup.vcb_label = '윗면 높이'
          Sketchup.vcb_value = Bath.rim.round.to_s
        end

        def deactivate(view)
          UI.stop_timer(@tm) if @tm
          @tm = nil
          deactivate_plain(view)
        end

        # 그려 둔 네모가 먼저, 없으면 공간을 읽는다
        # 그려 둔 네모로 잡힌 것이 욕조 폭보다 훨씬 넓으면(짧은 쪽 900 넘음) 욕조 네모가 아니라 욕실 바닥 면이다 → 네모로 치지 않는다
        def plain_rect(view, x, y)
          h = probe_plain(view, x, y)
          if h && h[:fit] && h[:fit][:w].to_f > Space::WIDE.mm.to_f
            @msg = nil
            return nil
          end
          h
        end

        def probe(view, x, y)
          h = plain_rect(view, x, y)
          return h if h || @broken
          keep = @msg
          a, why = Space.find(view, x, y, @flip)
          if a && taken?(view.model, a)
            @msg = '이 자리에는 이미 욕조가 있습니다 (겹쳐 넣지 않습니다)'
            return nil
          end
          @msg = a ? nil : (keep || why)
          a
        end

        def onMouseMove(_flags, x, y, view)
          @lx = x; @ly = y
          UI.stop_timer(@tm) if @tm
          @tm = nil
          if BBar.hit(view, x, y)
            @hit = nil; @msg = nil
            view.tooltip = '타일 마감: 벽에 붙지 않은 옆면을 타일 그룹의 타일로 막습니다 / 에이프런 마감: 욕조와 같은 재질로 막습니다 (둘 다 끄면 안 막음)'
            help
            return view.invalidate
          end
          @hit = plain_rect(view, x, y)
          if @hit.nil? && !@broken
            # 공간 읽기는 마우스가 잠깐 멈췄을 때만 한다 (가볍게)
            @tm = UI.start_timer(0.12, false) do
              @tm = nil
              @hit = probe(view, x, y)
              help
              view.invalidate
            end
          end
          help
          view.invalidate
        end

        def draw(view)
          draw_plain(view)
          BBar.draw(view)
        end

        def onLButtonDown(_flags, x, y, view)
          id = BBar.hit(view, x, y)
          if id
            case id
            when 'tile', 'apron' then Sketchup.write_default(PREF, 'side_mode', Bath.side_mode == id ? 'none' : id)
            when 'r-' then Sketchup.write_default(PREF, 'rim', [Bath.rim - 10.0, 100.0].max)
            when 'r+' then Sketchup.write_default(PREF, 'rim', [Bath.rim + 10.0, 1500.0].min)
            end
            help
            return view.invalidate
          end
          UI.stop_timer(@tm) if @tm
          @tm = nil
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
            Bath.drop_rect(hit[:face]) if hit[:face]
            sm = Bath.side_mode
            n = sm == 'none' ? 0 : Bath.close_sides(model, g, sm)
            model.commit_operation
            model.selection.clear
            model.selection.add(g) if g && g.valid?
            Bath.log("넣기: #{hit[:auto] ? '공간 읽기' : '그려 둔 네모(지움)'} · 옆면 마감 #{sm} #{n}면")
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
    end
  end
end
