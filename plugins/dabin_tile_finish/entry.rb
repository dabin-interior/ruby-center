# encoding: UTF-8
# 현관: 디딤판 · 타일 걸레받이 (타일 마감 그룹 안에 타일 객체로 만든다)
#   디딤판      = 현관 타일 바닥(낮은 바닥)과 방바닥(높은 바닥) 사이 턱 선을 따라, 턱에서 현관 쪽으로 폭만큼 나온 돌판.
#                 윗면은 방바닥과 같은 높이, 아래는 현관 바닥까지 막힌 덩어리(떠 있지 않다).
#                 턱이 꺾이는 코너에 마우스를 대면 ㄱ자(ㄴ자), 턱 선 위에 대면 그 선 길이만큼 일자.  ↑↓ = 폭 ±10, 숫자 입력 = 폭
#   타일 걸레받이 = 현관 벽 아래에 마우스를 올리면, 그 벽에서 같은 높이의 바닥이 이어지는 구간만큼 바닥 위에 두께 10.
#                 높이는 디딤판(방바닥) 높이에 맞춘다 (턱을 못 찾으면 100). 그 자리의 타일 묶음 안에 넣는다(타일과 한 그룹)
module Dabin
  module TileFinish
    module Entry
      extend self
      PREF = 'TileEntry_v1' unless defined?(PREF)
      MM = 1.0 / 25.4 unless defined?(MM)
      SKIRT_H = 100.0      # 타일 걸레받이 높이 (맞출 턱을 못 찾았을 때)
      SKIRT_T = 10.0       # 타일 걸레받이 두께

      def width
        v = Sketchup.read_default(PREF, 'step_w', 300.0).to_f
        v < 30.0 ? 30.0 : (v > 2000.0 ? 2000.0 : v)
      end

      def width=(v)
        Sketchup.write_default(PREF, 'step_w', v.to_f) if v.to_f >= 30.0 && v.to_f <= 2000.0
      end

      def log(msg)
        dir = File.join(File.dirname(__FILE__), '_info')
        Dir.mkdir(dir) unless File.directory?(dir)
        File.open(File.join(dir, 'entry_log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
      rescue StandardError
        nil
      end

      def mat(model, name, rgb)
        m = model.materials[name]
        unless m
          m = model.materials.add(name)
          m.color = Sketchup::Color.new(*rgb)
        end
        m
      end

      # 들어갈 타일 묶음: 그 자리에 이미 만든 타일 묶음이 있으면 거기(타일과 한 그룹), 없으면 새로 만든다
      def master(model, pt = nil)
        ms = TileFinish.finish_groups(model).select { |q| TileFinish.finish_master?(q) && !q.locked? }
        g = nil
        if pt
          m = 100.0 * MM
          near = ms.select do |q|
            b = q.bounds
            pt.x > b.min.x - m && pt.x < b.max.x + m && pt.y > b.min.y - m && pt.y < b.max.y + m && pt.z > b.min.z - m && pt.z < b.max.z + m
          end
          g = near.min_by { |q| q.bounds.diagonal }
        end
        g ||= ms.find { |q| q.get_attribute(PREF, 'entry') }
        if g
          g.make_unique
          return TileFinish.mark_master(g)
        end
        g = TileFinish.mark_master(model.entities.add_group)
        g.set_attribute(PREF, 'entry', true)
        g
      end

      # 위에서 본 모양(pts = 모델 좌표의 점들, 높이는 z0)을 z0~z1 로 세운 덩어리를 타일 객체로 만든다
      def solid(model, name, pts, z0, z1, material)
        cx = pts.map { |q| q.x.to_f }.inject(:+) / pts.size; cy = pts.map { |q| q.y.to_f }.inject(:+) / pts.size
        ms = master(model, Geom::Point3d.new(cx, cy, z0))
        inv = ms.transformation.inverse
        g = ms.entities.add_group
        f = g.entities.add_face(pts.map { |q| Geom::Point3d.new(q.x, q.y, z0).transform(inv) })
        raise '모양을 만들지 못했습니다.' unless f
        up = Geom::Vector3d.new(0, 0, 1).transform(inv)
        f.reverse! if (f.normal % up) < 0
        f.pushpull(z1 - z0)
        g.material = material
        g.name = name
        g.set_attribute(TileFinish::PREF, 'generated', true)
        g
      end

      # 수평으로만 본 두 직선의 만나는 점 (a + da*s, b + db*t). 나란하면 nil
      def cross2(a, da, b, db)
        den = da.x * db.y - da.y * db.x
        return nil if den.abs < 1.0e-9
        s = ((b.x - a.x) * db.y - (b.y - a.y) * db.x) / den
        Geom::Point3d.new(a.x + da.x * s, a.y + da.y * s, a.z)
      end

      # ---------------------------------------------------------------
      # 디딤판
      # ---------------------------------------------------------------
      class StepTool
        @@cursor = nil unless defined?(@@cursor)

        def activate
          @model = Sketchup.active_model
          @ip = Sketchup::InputPoint.new
          @plan = nil
          @cache = {}
          help
        end

        def deactivate(view); view.invalidate; end

        def resume(view)
          help
          view.invalidate
        end

        def onSetCursor
          @@cursor ||= begin
            ic = File.join(File.dirname(__FILE__), 'step_cursor.png')
            File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        def help
          Sketchup.status_text = "디딤판 (폭 #{Entry.width.round}): 현관 바닥 코너에 대면 ㄱ자, 가장자리 선에 대면 그 선 길이만큼 일자. 클릭 = 만들기 | ↑↓ = 폭 ±10 | 숫자 입력 = 폭 | Esc = 취소"
          Sketchup.vcb_label = '폭'
          Sketchup.vcb_value = Entry.width.round.to_s
        end

        def enableVCB?; true; end

        def onUserText(text, view)
          v = text.to_s.gsub(/[^0-9.]/, '').to_f
          if v >= 30.0 && v <= 2000.0
            Entry.width = v
            relook(view)
          else
            UI.beep
          end
        end

        def onKeyDown(key, _repeat, _flags, view)
          if key == VK_UP || key == VK_DOWN
            Entry.width = [[Entry.width + (key == VK_UP ? 10.0 : -10.0), 30.0].max, 2000.0].min
            relook(view)
            return true
          end
          false
        end

        def onCancel(_reason, view)
          @plan = nil
          view.invalidate
        end

        def relook(view)
          @plan = @last ? find(view, *@last) : nil
          help
          view.invalidate
        end

        DOWN = Geom::Vector3d.new(0, 0, -1) unless defined?(DOWN)

        # 마우스 근처 바닥이 들어 있는 그룹들 (그 안에서만 턱 면을 찾는다 → 모델 전체를 뒤지지 않는다)
        def floors_near(p)
          out = {}
          r = 40.0 * MM
          [[0, 0], [r, 0], [-r, 0], [0, r], [0, -r], [r, r], [-r, -r], [r, -r], [-r, r]].each do |dx, dy|
            q = Geom::Point3d.new(p.x + dx, p.y + dy, p.z + 30.0 * MM)
            top = q.z
            3.times do
              h = @model.raytest([q, DOWN])
              break unless h && top - h[0].z < 600.0 * MM
              path = h[1]
              out[path[0...-1].map(&:entityID)] ||= path[0...-1] if path.last.is_a?(Sketchup::Face)
              q = Geom::Point3d.new(q.x, q.y, h[0].z - 0.5 * MM)
            end
          end
          out
        end

        # 그 그룹 안의 '턱 면' 후보: 세워진 면이고 높이가 5~400 인 것 (한 번만 찾아 둔다)
        def raw_risers(key, path)
          @cache ||= {}
          return @cache[key] if @cache[key] && (@cache[key].empty? || @cache[key][0].key?(:z0))
          tr = Geom::Transformation.new
          path.each { |e| tr *= e.transformation }
          ents = path.empty? ? @model.entities : (path.last.respond_to?(:definition) ? path.last.definition.entities : path.last.entities)
          out = []
          if ents.length <= 30_000
            ents.grep(Sketchup::Face).each do |f|
              nrm = f.normal.transform(tr)
              next if nrm.length < 1.0e-9 || (nrm.z / nrm.length).abs > 0.02
              pts = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
              zs = pts.map { |q| q.z.to_f }
              zlo = zs.min; zhi = zs.max
              h = zhi - zlo
              next if h < 5.0 * MM || h > 400.0 * MM
              n = Geom::Vector3d.new(nrm.x, nrm.y, 0); n.normalize!
              t = Z_AXIS * n
              ss = pts.map { |q| Geom::Vector3d.new(q.x, q.y, 0) % t }
              pa = pts[ss.index(ss.min)]; pb = pts[ss.index(ss.max)]
              a = Geom::Point3d.new(pa.x, pa.y, zhi); b = Geom::Point3d.new(pb.x, pb.y, zhi)
              next if a.distance(b) < 30.0 * MM
              out << { a: a, b: b, n: n, zlo: zlo, zhi: zhi, z0: zlo, z1: zhi }
            end
          end
          @cache[key] = out
        end

        # 진짜 턱인가: 한쪽은 낮은 바닥, 반대쪽은 높은 바닥이고, 높은 쪽에 벽이 서 있지 않아야 한다. 맞으면 n 을 낮은 쪽으로 돌려 둔다
        def real?(r)
          return r[:ok] unless r[:ok].nil?
          len = r[:a].distance(r[:b])
          dir = r[:b] - r[:a]
          spots = [0.3, 0.7].map { |k| r[:a].offset(dir, len * k) }
          low = nil
          side = [r[:n], r[:n].reverse].find do |d|
            zs = []
            good = spots.all? do |m|
              up = Geom::Point3d.new(m.x, m.y, r[:zhi] + 10.0 * MM)
              lo = @model.raytest([up.offset(d, 25.0 * MM), DOWN])
              hi = @model.raytest([up.offset(d.reverse, 25.0 * MM), DOWN])
              zs << lo[0].z.to_f if lo
              # 낮은 쪽은 훨씬 위에서 내려다봐도 낮아야 한다 (바닥 덩어리 속에서 잰 것을 턱으로 잘못 보지 않게)
              over = @model.raytest([Geom::Point3d.new(m.x, m.y, r[:zhi] + 300.0 * MM).offset(d, 25.0 * MM), DOWN])
              next false unless over && over[0].z.to_f < r[:zhi] - 4.0 * MM
              lo && lo[0].z.to_f < r[:zhi] - 4.0 * MM && lo[0].z.to_f > r[:zlo] - 3.0 * MM &&
                hi && hi[0].z.to_f > r[:zhi] - 3.0 * MM && hi[0].z.to_f < r[:zhi] + 30.0 * MM
            end
            low = zs.max if good
            good
          end
          # 단차가 너무 크면(180 넘으면) 턱이 아니라 바닥판의 바깥 옆면이다
          r[:why] = '양쪽 바닥 높이가 턱 모양이 아님' unless side
          if side && r[:zhi] - low > 180.0 * MM
            r[:why] = "단차가 큼 #{((r[:zhi] - low) / MM).round}"
            side = nil
          end
          if side
            # 낮은 쪽이 방이어야 한다: 턱 면에서 낮은 쪽으로 350 안에 어느 높이에서나 막혀 있으면 벽 속(벽 밑 틈)이다
            room = spots.any? do |m|
              [300.0, 1000.0, 1700.0].any? do |z|
                from = Geom::Point3d.new(m.x, m.y, r[:zhi] + z * MM).offset(side, 30.0 * MM)
                h = @model.raytest([from, side])
                h.nil? || from.distance(h[0]) >= 320.0 * MM
              end
            end
            r[:why] = '낮은 쪽이 방이 아님(350 안에 막힘)' unless room
            side = nil unless room
          end
          if side
            # 벽: 턱 면에서 60 들어간 자리(높은 쪽)가 여러 높이에서 모두 벽 속이다 = 거기서 낮은 쪽으로 쏘면 바로 벽 면(45~75)에서 막힌다.
            # 문짝·중문·유리처럼 얇은 것이 서 있거나 뚫려 있으면 벽이 아니다 (현관 턱 위에 중문이 서 있어도 턱으로 본다)
            wall = spots.all? do |m|
              [300.0, 1000.0, 1700.0].all? do |z|
                from = Geom::Point3d.new(m.x, m.y, r[:zhi] + z * MM).offset(side.reverse, 60.0 * MM)
                h = @model.raytest([from, side])
                d = h ? from.distance(h[0]).to_f : nil
                d && d > 45.0 * MM && d < 75.0 * MM
              end
            end
            r[:why] = '벽' if wall
            side = nil if wall
          end
          if side
            r[:n] = side
            r[:zlo] = low            # 디딤판 밑은 실제 낮은 바닥에 닿는다 (떠 있지도, 바닥을 뚫고 내려가지도 않는다)
          end
          r[:ok] = side ? true : false
        end

        def same_line?(r, o)
          (r[:zhi] - o[:zhi]).abs < 1.0 * MM && (r[:n] % o[:n]).abs > 0.999 &&
            ((o[:a] - r[:a]) % r[:n]).abs < 1.0 * MM
        end

        # 같은 줄로 이어진 턱 면들을 하나로 잇는다 (면이 여러 조각으로 나뉘어 있어도 한 줄로)
        def joined(r, all)
          a = r[:a]; b = r[:b]
          changed = true
          while changed
            changed = false
            all.each do |o|
              next unless same_line?(r, o) && real?(o)
              [[o[:a], o[:b]], [o[:b], o[:a]]].each do |q1, q2|
                if q1.distance(b) < 2.0 * MM && q2.distance(a) > a.distance(b) + 1.0 * MM
                  b = q2; changed = true
                elsif q1.distance(a) < 2.0 * MM && q2.distance(b) > a.distance(b) + 1.0 * MM
                  a = q2; changed = true
                end
              end
            end
          end
          { a: a, b: b, n: r[:n], zlo: r[:zlo], zhi: r[:zhi] }
        end

        def seg_dist(p, a, b)
          d = Geom::Vector3d.new(b.x - a.x, b.y - a.y, 0)
          l2 = d % d
          k = l2 < 1.0e-12 ? 0.0 : (Geom::Vector3d.new(p.x - a.x, p.y - a.y, 0) % d) / l2
          k = [[k, 0.0].max, 1.0].min
          Math.hypot(p.x - (a.x + d.x * k), p.y - (a.y + d.y * k))
        end

        def find(view, x, y)
          @ip.pick(view, x, y)
          return nil unless @ip.valid?
          plan_at(@ip.position)
        end

        # 타일 바닥의 가장자리 조각인가: 한쪽은 그 바닥(안쪽), 반대쪽은 벽 밑이거나 더 높은 바닥(방바닥)이다.
        # 맞으면 { a, b, n(안쪽 방향), slab(바닥판 높이), floor(타일까지 깔린 실제 바닥 높이) }
        def edge_of(r)
          return r[:edge] unless r[:edge].nil?
          len = r[:a].distance(r[:b])
          dir = r[:b] - r[:a]
          spots = (len < 200.0 * MM ? [0.5] : [0.3, 0.7]).map { |k| r[:a].offset(dir, len * k) }
          res = false
          [r[:z0], r[:z1]].each do |lv|
            [r[:n], r[:n].reverse].each do |d|
              zs = []
              ok = spots.all? do |m|
                top = Geom::Point3d.new(m.x, m.y, lv + 120.0 * MM)
                hi = @model.raytest([top.offset(d, 25.0 * MM), DOWN])
                ho = @model.raytest([top.offset(d.reverse, 25.0 * MM), DOWN])
                zi = hi ? hi[0].z.to_f : nil
                zo = ho ? ho[0].z.to_f : nil
                zs << zi if zi
                zi && zi > lv - 3.0 * MM && zi < lv + 40.0 * MM && (zo.nil? || zo < lv - 3.0 * MM || zo > zi + 4.0 * MM)
              end
              next unless ok
              res = { a: Geom::Point3d.new(r[:a].x, r[:a].y, lv), b: Geom::Point3d.new(r[:b].x, r[:b].y, lv), n: d, slab: lv, floor: zs.max }
              break
            end
            break if res
          end
          r[:edge] = res
        end

        # 같은 줄로 이어진 가장자리 조각들을 하나로 잇는다 (턱 부분과 벽 부분이 섞여 있어도 한 줄로 쭉)
        def edge_line(e, all)
          a = e[:a]; b = e[:b]; fl = e[:floor]
          changed = true
          while changed
            changed = false
            all.each do |r|
              o = edge_of(r)
              next unless o && (o[:slab] - e[:slab]).abs < 1.0 * MM && (o[:n] % e[:n]) > 0.999 && ((o[:a] - e[:a]) % e[:n]).abs < 1.0 * MM
              [[o[:a], o[:b]], [o[:b], o[:a]]].each do |q1, q2|
                if q1.distance(b) < 15.0 * MM && q2.distance(a) > a.distance(b) + 1.0 * MM
                  b = q2; changed = true; fl = [fl, o[:floor]].max
                elsif q1.distance(a) < 15.0 * MM && q2.distance(b) > a.distance(b) + 1.0 * MM
                  a = q2; changed = true; fl = [fl, o[:floor]].max
                end
              end
            end
          end
          { a: a, b: b, n: e[:n], slab: e[:slab], floor: fl }
        end

        # 디딤판 윗면 높이 = 이 바닥에서 올라가는 턱의 윗높이(방바닥). 못 찾으면 nil
        def top_of(slab, all)
          zs = all.select { |r| (r[:z0] - slab).abs < 1.0 * MM && r[:z1] - slab > 5.0 * MM && r[:z1] - slab < 180.0 * MM }.map { |r| (r[:z1] / MM).round(1) }
          zs.empty? ? nil : zs.max * MM          # 타일 옆면(바닥~타일 윗면)도 섞여 있으므로 가장 높은 것 = 방바닥
        end

        # 마우스 자리의 디딤판 모양: 타일 바닥 가장자리 선을 따라 일자, 두 선이 만나는 코너에서는 ㄱ자
        def plan_at(p)
          @model ||= Sketchup.active_model
          w = Entry.width * MM
          all = floors_near(p).flat_map { |key, path| raw_risers(key, path) }
          near = all.select { |r| p.z.to_f > r[:z0] - 30.0 * MM && p.z.to_f < r[:z1] + 250.0 * MM && seg_dist(p, r[:a], r[:b]) < 60.0 * MM }
          lines = near.map { |r| edge_of(r) }.select { |e| e }.map { |e| edge_line(e, all) }
          lines = lines.uniq { |r| [r[:a], r[:b]].map { |q| [(q.x / MM).round, (q.y / MM).round] }.sort }
          return nil if lines.empty?
          lines.combination(2).each do |r1, r2|
            next unless (r1[:n] % r2[:n]).abs < 0.3 && (r1[:slab] - r2[:slab]).abs < 1.0 * MM
            c = Entry.cross2(r1[:a], r1[:b] - r1[:a], r2[:a], r2[:b] - r2[:a])
            next unless c
            next unless [r1, r2].all? { |r| [r[:a], r[:b]].any? { |q| q.distance(c) < 15.0 * MM } }
            next unless Math.hypot(p.x - c.x, p.y - c.y) < 100.0 * MM
            top = top_of(r1[:slab], all)
            next unless top
            a = [r1[:a], r1[:b]].max_by { |q| q.distance(c) }
            b = [r2[:a], r2[:b]].max_by { |q| q.distance(c) }
            a2 = a.offset(r1[:n], w); b2 = b.offset(r2[:n], w)
            v2 = Entry.cross2(a2, c - a, b2, c - b)
            next unless v2
            return { pts: [a, c, b, b2, v2, a2], zlo: [r1[:floor], r2[:floor]].max, zhi: top, shape: 'ㄱ자', len: a.distance(c) + c.distance(b) }
          end
          r = lines.min_by { |q| seg_dist(p, q[:a], q[:b]) }
          top = top_of(r[:slab], all)
          return nil unless top && top - r[:floor] > 3.0 * MM
          { pts: [r[:a], r[:b], r[:b].offset(r[:n], w), r[:a].offset(r[:n], w)], zlo: r[:floor], zhi: top, shape: '일자', len: r[:a].distance(r[:b]) }
        rescue StandardError => e
          Entry.log("디딤판 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        def label
          "디딤판 #{@plan[:shape]} · 폭 #{Entry.width.round} · 길이 #{(@plan[:len] / MM).round} · 두께 #{((@plan[:zhi] - @plan[:zlo]) / MM).round}"
        end

        def onMouseMove(_flags, x, y, view)
          @last = [x, y]
          @plan = find(view, x, y)
          view.tooltip = @plan ? label : '현관 타일 바닥의 코너나 가장자리 선에 마우스를 올려 주세요'
          view.invalidate
        end

        def getExtents
          bb = Geom::BoundingBox.new
          (@plan ? @plan[:pts] : []).each { |q| bb.add(q); bb.add(Geom::Point3d.new(q.x, q.y, @plan[:zlo])) }
          bb
        end

        def draw(view)
          @ip.draw(view) if @ip && @ip.valid? && @ip.display?
          return unless @plan
          hi = @plan[:pts]
          lo = hi.map { |q| Geom::Point3d.new(q.x, q.y, @plan[:zlo]) }
          begin
            view.drawing_color = Sketchup::Color.new(40, 190, 200, 90)
            view.draw(GL_TRIANGLES, Geom.tesselate([hi]))
          rescue StandardError
            nil
          end
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(10, 140, 150)
          view.line_width = 3
          view.draw(GL_LINE_LOOP, hi)
          view.line_width = 1
          view.draw(GL_LINE_LOOP, lo)
          view.draw(GL_LINES, hi.each_index.flat_map { |i| [hi[i], lo[i]] })
          sc = view.screen_coords(hi[1])
          view.draw_text(Geom::Point3d.new(sc.x + 14, sc.y - 22, 0), label)
        end

        def onLButtonDown(_flags, x, y, view)
          @last = [x, y]
          plan = find(view, x, y)
          return UI.beep unless plan
          @model.start_operation('디딤판 만들기', true)
          begin
            Entry.solid(@model, "현관 디딤판 #{plan[:shape]} | 폭 #{Entry.width.round}", plan[:pts], plan[:zlo], plan[:zhi], Entry.mat(@model, '디딤판', [232, 230, 224]))
            @model.commit_operation
            Entry.log("디딤판: #{plan[:shape]} 폭 #{Entry.width.round} 길이 #{(plan[:len] / MM).round} 높이 #{(plan[:zlo] / MM).round(1)}~#{(plan[:zhi] / MM).round(1)}")
          rescue StandardError => e
            @model.abort_operation
            Entry.log("디딤판 만들기 오류: #{e.class}: #{e.message}")
            UI.messagebox("디딤판을 만들지 못했습니다.\n#{e.message}")
          end
          @plan = nil
          view.invalidate
        end
      end

      # ---------------------------------------------------------------
      # 타일 걸레받이
      # ---------------------------------------------------------------
      class SkirtTool
        @@cursor = nil unless defined?(@@cursor)

        def activate
          @model = Sketchup.active_model
          @plan = nil
          @timer = nil
          @step = nil
          help
        end

        def deactivate(view)
          UI.stop_timer(@timer) if @timer
          @timer = nil
          view.invalidate
        end

        def resume(view)
          help
          view.invalidate
        end

        def onSetCursor
          @@cursor ||= begin
            ic = File.join(File.dirname(__FILE__), 'skirt_cursor.png')
            File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        def help
          Sketchup.status_text = "타일 걸레받이 (높이 = 디딤판 높이 · 두께 #{SKIRT_T.round}): 현관 벽 아래쪽에 마우스를 올리고 클릭하세요. 그 벽 길이만큼 타일 바닥 위에 생깁니다 | Esc = 취소"
        end

        def onCancel(_reason, view)
          @plan = nil
          view.invalidate
        end

        # 벽 앞 d 지점에서 내려다본 바닥 높이 (없으면 nil)
        def floor_z(pt)
          r = @model.raytest([pt, Geom::Vector3d.new(0, 0, -1)])
          r ? r[0].z.to_f : nil
        end

        # 그 자리에 벽이 그대로 있는가 (벽 앞 30 에서 벽 쪽으로 쏘아 30 근처에서 맞는가)
        def wall_at?(pt, n)
          r = @model.raytest([pt, n.reverse])
          r && (pt.distance(r[0]) - 30.0 * MM).abs < 1.5 * MM
        end

        def find(view, x, y)
          plan_from(view.pickray(x, y))
        end

        def plan_from(ray)
          @model ||= Sketchup.active_model
          hit = @model.raytest(ray)
          return nil unless hit
          face = hit[1].last
          return nil unless face.is_a?(Sketchup::Face)
          tr = Geom::Transformation.new
          hit[1][0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          nrm = face.normal.transform(tr)
          return nil if nrm.length < 1.0e-9 || (nrm.z / nrm.length).abs > 0.02
          n = Geom::Vector3d.new(nrm.x, nrm.y, 0); n.normalize!
          n.reverse! if (n % ray[1]) > 0                     # 보는 사람 쪽(방 쪽)을 향하게
          t = Z_AXIS * n
          p0 = hit[0]
          # 디딤판 위쪽 벽에는 붙이지 않는다 (걸레받이 윗선 = 디딤판 윗면이라 붙일 높이가 없다)
          under = @model.raytest([p0.offset(n, 30.0 * MM), Geom::Vector3d.new(0, 0, -1)])
          return nil if under && under[1].any? { |e| e.respond_to?(:name) && e.name.to_s.start_with?('현관 디딤판') }
          zf = floor_z(p0.offset(n, 30.0 * MM))
          return nil unless zf && p0.z.to_f - zf < 2000.0 * MM && p0.z.to_f - zf > -1.0 * MM
          zc = zf + 50.0 * MM                                 # 이 높이에서 벽과 바닥이 이어지는지 본다
          ok = lambda do |s|
            q = Geom::Point3d.new(p0.x, p0.y, zc).offset(n, 30.0 * MM).offset(t, s)
            z = floor_z(q)
            z && (z - zf).abs < 2.0 * MM && wall_at?(q, n)
          end
          return nil unless ok.call(0.0)
          ends = [1.0, -1.0].map do |dir|
            lo = 0.0; s = 100.0 * MM
            while s < 20_000.0 * MM && ok.call(dir * s)
              lo = s; s += 100.0 * MM
            end
            hi = s
            12.times { mid = (lo + hi) / 2.0; ok.call(dir * mid) ? (lo = mid) : (hi = mid) }
            dir * lo
          end
          s1, s0 = ends
          # 옆 벽(보이는 면)이나 먼저 붙인 걸레받이·가구를 넘어가지 않게 거기서 멈춘다
          [5.0, 30.0].each do |off|
            base = Geom::Point3d.new(p0.x, p0.y, zc).offset(n, off * MM)
            [[t, 0], [t.reverse, 1]].each do |d, i|
              r = @model.raytest([base, d])
              next unless r
              lim = base.distance(r[0]).to_f
              ends[i] = (i == 0 ? [ends[i], lim].min : [ends[i], -lim].max)
            end
          end
          s1, s0 = ends
          return nil if s1 - s0 < 50.0 * MM
          wall = Geom::Point3d.new(p0.x, p0.y, zf)
          a = wall.offset(t, s0); b = wall.offset(t, s1)
          top = step_top(wall, zf)
          { pts: [a, b, b.offset(n, SKIRT_T * MM), a.offset(n, SKIRT_T * MM)], z0: zf, z1: top || zf + SKIRT_H * MM, len: a.distance(b), fit: !top.nil? }
        rescue StandardError => e
          Entry.log("타일 걸레받이 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        # 이 바닥에서 올라가는 가장 가까운 턱의 윗높이 = 디딤판(방바닥) 높이. 걸레받이 윗선을 여기에 맞춘다
        def step_top(pt, zf)
          @step ||= StepTool.new
          @step.instance_variable_set(:@model, @model)
          base = Geom::Point3d.new(pt.x, pt.y, zf)
          all = @step.floors_near(base).flat_map { |key, path| @step.raw_risers(key, path) }
          # 이 바닥(타일 밑 바닥판 포함: 타일 윗면에서 40 아래까지)에서 올라가는 턱 면의 윗높이 = 방바닥 = 디딤판 윗면.
          # 디딤판을 이미 놓아서 턱이 가려져 있어도 찾는다
          zs = all.select do |r|
            r[:z0] < zf + 1.0 * MM && r[:z0] > zf - 40.0 * MM && r[:z1] > zf + 5.0 * MM && r[:z1] - r[:z0] < 180.0 * MM &&
              @step.seg_dist(base, r[:a], r[:b]) < 8000.0 * MM
          end.map { |r| r[:z1] }
          zs.max
        rescue StandardError => e
          Entry.log("디딤판 높이 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        def label
          h = ((@plan[:z1] - @plan[:z0]) / MM).round
          "타일 걸레받이 · 길이 #{(@plan[:len] / MM).round} · 높이 #{h}#{@plan[:fit] ? ' (디딤판 높이)' : ''} · 두께 #{SKIRT_T.round}"
        end

        # 마우스가 잠깐 멈추면 찾는다 (움직이는 동안 계속 계산하지 않게)
        def onMouseMove(flags, x, y, view)
          @last = [x, y]
          UI.stop_timer(@timer) if @timer
          @timer = nil
          return if (flags & (MK_MBUTTON | MK_RBUTTON | MK_LBUTTON)) != 0
          @timer = UI.start_timer(0.15, false) do
            @timer = nil
            @plan = find(view, *@last)
            view.tooltip = @plan ? label : '현관 벽 아래쪽에 마우스를 올려 주세요'
            view.invalidate
          end
        end

        def getExtents
          bb = Geom::BoundingBox.new
          (@plan ? @plan[:pts] : []).each { |q| bb.add(Geom::Point3d.new(q.x, q.y, @plan[:z0])); bb.add(Geom::Point3d.new(q.x, q.y, @plan[:z1])) }
          bb
        end

        def draw(view)
          return unless @plan
          lo = @plan[:pts].map { |q| Geom::Point3d.new(q.x, q.y, @plan[:z0]) }
          hi = @plan[:pts].map { |q| Geom::Point3d.new(q.x, q.y, @plan[:z1]) }
          front = [lo[3], lo[2], hi[2], hi[3]]
          view.drawing_color = Sketchup::Color.new(40, 190, 200, 100)
          view.draw(GL_QUADS, front)
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(10, 140, 150)
          view.line_width = 3
          view.draw(GL_LINE_LOOP, front)
          view.line_width = 1
          view.draw(GL_LINE_LOOP, hi)
          sc = view.screen_coords(hi[3])
          view.draw_text(Geom::Point3d.new(sc.x + 14, sc.y - 22, 0), label)
        end

        def onLButtonDown(_flags, x, y, view)
          UI.stop_timer(@timer) if @timer
          @timer = nil
          plan = find(view, x, y)
          return UI.beep unless plan
          @model.start_operation('타일 걸레받이 만들기', true)
          begin
            Entry.solid(@model, "타일 걸레받이 | #{((plan[:z1] - plan[:z0]) / MM).round}×#{SKIRT_T.round}", plan[:pts], plan[:z0], plan[:z1], Entry.mat(@model, '타일 걸레받이', [214, 216, 218]))
            @model.commit_operation
            Entry.log("타일 걸레받이: 길이 #{(plan[:len] / MM).round} 바닥 높이 #{(plan[:z0] / MM).round(1)}")
          rescue StandardError => e
            @model.abort_operation
            Entry.log("타일 걸레받이 만들기 오류: #{e.class}: #{e.message}")
            UI.messagebox("타일 걸레받이를 만들지 못했습니다.\n#{e.message}")
          end
          @plan = nil
          view.invalidate
        end
      end

      def start(kind)
        m = Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        m.select_tool(kind == :skirt ? SkirtTool.new : StepTool.new)
      end

      def commands
        st = UI::Command.new('현관 디딤판') { Entry.start(:step) }
        st.tooltip = '현관 디딤판'
        st.status_bar_text = '현관 바닥 코너에 대면 ㄱ자, 가장자리 선에 대면 그 선 길이만큼 일자 디딤판이 생깁니다 | ↑↓: 폭'
        sk = UI::Command.new('타일 걸레받이') { Entry.start(:skirt) }
        sk.tooltip = '타일 걸레받이'
        sk.status_bar_text = '현관 벽 아래쪽에 마우스를 올리고 클릭하면 바닥 위에 타일 걸레받이가 생깁니다'
        [[st, 'step'], [sk, 'skirt']].each do |c, icon|
          c.small_icon = File.join(File.dirname(__FILE__), "#{icon}24.png")
          c.large_icon = File.join(File.dirname(__FILE__), "#{icon}48.png")
        end
        [st, sk]
      end
    end
  end
end
