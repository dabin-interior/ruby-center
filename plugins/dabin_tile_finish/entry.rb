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

      # 디딤판을 바닥 타일과 같은 '바닥 타일' 그룹 안에 한 덩어리로 넣는다 (그룹 속에 또 그룹을 만들지 않는다).
      # 디딤판 면에는 디딤판 재질을 칠하고 '디딤판' 표시를 해 둔다 (걸레받이가 디딤판 위쪽 벽을 건너뛰는 데 쓴다)
      def step_solid(model, pts, z0, z1, material)
        cx = pts.map { |q| q.x.to_f }.inject(:+) / pts.size; cy = pts.map { |q| q.y.to_f }.inject(:+) / pts.size
        ms = master(model, Geom::Point3d.new(cx, cy, z0))
        bucket = ms.entities.grep(Sketchup::Group).find { |q| q.valid? && q.name == '바닥 타일' && q.get_attribute(TileFinish::PREF, 'generated', false) }
        if bucket
          bucket.make_unique
        else
          bucket = ms.entities.add_group; bucket.name = '바닥 타일'; bucket.set_attribute(TileFinish::PREF, 'generated', true)
        end
        ents = bucket.entities
        # 전에 면마다 따로 만든 바닥 타일 그룹('바닥 1' 등)은 풀어서 한 덩어리로 합친다
        ents.grep(Sketchup::Group).select { |q| q.get_attribute(TileFinish::PREF, 'generated', false) }.each(&:explode)
        # 예전 방식으로 묶음 안에 따로 들어 있던 디딤판 그룹도 이 그룹으로 옮겨 합친다
        inv = (ms.transformation * bucket.transformation).inverse
        tr = ms.transformation * bucket.transformation
        up = Geom::Vector3d.new(0, 0, 1).transform(inv)
        zof = lambda { |v| v.position.transform(tr).z.to_f }
        tile_tops = lambda do
          ents.grep(Sketchup::Face).select { |q| q.valid? && (q.normal % up).abs > 0.99 && q.vertices.all? { |v| (zof.call(v) - z0).abs < 0.05 * MM } }
        end
        # 타일 윗면에 디딤판 자리 테두리를 긋고, 그 자리를 위로 끌어올린다.
        # (따로 만든 상자를 얹으면 먼저 만든 디딤판과 맞닿는 곳에 속면·이음매가 남는다. 끌어올리면 옆 디딤판과 한 덩어리로 이어진다)
        vs = tile_tops.call.flat_map(&:vertices).uniq.map(&:position)
        loop_pts = pts.map { |q| p = Geom::Point3d.new(q.x, q.y, z0).transform(inv); vs.find { |v| v.distance(p) < 1.0 * MM } || p }
        loop_pts.each_index do |k|
          a = loop_pts[k - 1]; b = loop_pts[k]
          next if a.distance(b) < 0.05 * MM
          begin
            ents.add_edges(a, b)
          rescue StandardError
            nil
          end
        end
        poly = pts.map { |q| [q.x.to_f, q.y.to_f] }
        inside_xy = lambda do |x, y|
          c = false
          poly.each_index do |k|
            a = poly[k]; b = poly[k - 1]
            next unless (a[1] > y) != (b[1] > y)
            c = !c if x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]
          end
          c
        end
        region = tile_tops.call.select do |q|
          mesh = q.mesh
          ins = (1..mesh.count_polygons).map do |k|
            t = mesh.polygon_points_at(k)
            next nil if t.size < 3 || ((t[1] - t[0]) * (t[2] - t[0])).length < 2.0 * MM * MM
            c = Geom::Point3d.new(t.sum { |v| v.x.to_f } / 3.0, t.sum { |v| v.y.to_f } / 3.0, t.sum { |v| v.z.to_f } / 3.0).transform(tr)
            inside_xy.call(c.x.to_f, c.y.to_f)
          end.compact
          !ins.empty? && ins.all?
        end
        raise '디딤판 자리에 타일 바닥이 없습니다.' if region.empty?
        region.each { |q| q.reverse! if q.valid? && (q.normal % up) < 0 }
        region.each { |q| q.pushpull(z1 - z0) if q.valid? }
        # 2) 디딤판 면에 재질과 표시를 한다: 디딤판 자리(위에서 본 범위) 안에 있고 타일 윗면보다 위로 올라온 면
        xs = pts.map { |q| q.x.to_f }; ys = pts.map { |q| q.y.to_f }
        tol = 0.5 * MM
        ents.grep(Sketchup::Face).each do |q|
          ps = q.vertices.map { |v| v.position.transform(tr) }
          flat_low = ps.all? { |v| v.z.to_f < z0 + 0.05 * MM }
          inside = ps.all? { |v| v.x > xs.min - tol && v.x < xs.max + tol && v.y > ys.min - tol && v.y < ys.max + tol && v.z > z0 - tol && v.z < z1 + tol }
          if inside && !flat_low
            q.material = material
            q.set_attribute(PREF, 'step', true)
          elsif q.get_attribute(PREF, 'step') && ps.all? { |v| v.z.to_f < z0 + 0.05 * MM }
            # 전에 잘못 옮겨 붙은 표시·재질을 지운다 (타일 면)
            q.delete_attribute(PREF, 'step')
            q.material = nil if q.material == material
          end
        end
        # 3) 같은 평면·같은 재질 사이에 남은 선, 낱선을 지운다
        weld(ents)
        bucket
      end

      # 한 그룹 안에서 맞닿아 속에 묻힌 면, 같은 평면·같은 재질 사이에 남은 선을 지워 한 덩어리로 만든다
      def weld(ents)
        3.times do
          inner = ents.grep(Sketchup::Face).select { |q| q.valid? && q.edges.all? { |e| e.faces.length != 2 } }      # 겉면은 변마다 면이 둘씩 만난다. 그렇지 않은 면은 속에 묻힌 면
          break if inner.empty?
          ents.erase_entities(inner)
        end
        flat = ents.grep(Sketchup::Edge).select { |e| e.valid? && e.faces.length == 2 && e.faces[0].normal.dot(e.faces[1].normal) > 0.999999 && e.faces[0].material == e.faces[1].material }
        ents.erase_entities(flat) unless flat.empty?
        lone = ents.grep(Sketchup::Edge).select { |e| e.valid? && e.faces.empty? }
        ents.erase_entities(lone) unless lone.empty?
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
              # 도면 그림(이미지)은 바닥이 아니다 → 건너뛴다
              out[path[0...-1].map(&:entityID)] ||= path[0...-1] if path.last.is_a?(Sketchup::Face) && path.none? { |e| e.is_a?(Sketchup::Image) }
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
      # 디딤판 — 누르는 방식 (2026-12-22 바꿈)
      #   1) 현관 타일 바닥(낮은 바닥)의 가장자리 선을 클릭한다. 그 선 전체 길이로 잡힌다 (벽 앞이든 턱 앞이든).
      #      꼭짓점(코너) 가까이를 누르면 그 코너의 두 선으로 ㄱ자
      #   2) 마우스를 움직이면 그 선에서 타일 안쪽으로 디딤판이 늘어난다
      #   3) 원하는 자리를 클릭하면 그 폭으로 생긴다. 숫자를 치고 Enter 를 눌러도 된다
      #   윗면은 방바닥(턱 윗면) 높이. 바닥 타일과 같은 '바닥 타일' 그룹 안에 한 덩어리로 들어간다
      # ---------------------------------------------------------------
      class StepTool
        CORNER_NEAR = 150.0 unless defined?(CORNER_NEAR)     # 꼭짓점에서 이 거리(mm) 안을 누르면 코너로 본다
        CORNER_ON = false unless defined?(CORNER_ON)       # 코너(ㄱ자) 인식은 뺐다: 일자로 두 번 만들면 이음매가 합쳐진다
        EDGE_NEAR = 90.0 unless defined?(EDGE_NEAR)          # 선에서 이 거리(mm) 안이면 그 선으로 본다

        def activate
          @model = Sketchup.active_model
          @ip = Sketchup::InputPoint.new
          @base = nil; @hover = nil; @timer = nil
          @cache = {}
          help
        end

        def deactivate(view)
          UI.stop_timer(@timer) if @timer
          @timer = nil
          view.invalidate
        end

        def help
          Sketchup.status_text = if @base
            "디딤판: 마우스를 움직여 폭을 정하고 클릭하세요 (그 자리까지 생깁니다). 숫자 입력 + Enter = 그 폭으로 만들기 | Esc = 다시 고르기"
          else
            "디딤판: 타일 바닥의 가장자리 선을 클릭하세요. 꺾인 곳은 선마다 따로 만들면 이음매 없이 합쳐집니다 | Esc = 취소"
          end
          Sketchup.vcb_label = '폭'
          Sketchup.vcb_value = @base ? ((@w1 || 0) / MM).round.to_s : ''
        end

        def onKeyDown(_key, _repeat, _flags, _view); false; end

        def onCancel(_reason, view)
          @base = nil; @hover = nil
          help
          view.invalidate
        end

        def onUserText(text, view)
          return UI.beep unless @base
          v = text.to_s.gsub(/[^0-9.]/, '').to_f
          return UI.beep unless v >= 10.0 && v <= 3000.0
          build(view, v, v)
        end

        # 그 자리(수평 위치)에서 내려다본 맨 위 면: [높이, 면, 변환] 또는 nil
        def top_at(x, y, zfrom)
          r = @model.raytest([Geom::Point3d.new(x, y, zfrom), DOWN], true)
          return nil unless r
          path = r[1] || []
          return nil if path.any? { |e| e.is_a?(Sketchup::Image) }      # 바닥에 깔아 둔 도면 그림은 바닥이 아니다
          f = path.last
          tr = Geom::Transformation.new
          path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          [r[0].z.to_f, f, tr, path]
        end

        # p0 근처의 낮은 바닥 면(타일 바닥)과 그 테두리에서, 마우스에 가까운 선(또는 코너)을 찾는다.
        # 돌려주는 것: { a:, b: 선의 양 끝(높이는 hi), n: 타일 안쪽 방향, lo:, hi:, corner: { v:, p:, q:, n1:, n2: } 또는 nil }
        def line_from(p0, _dirs = [])
          zfrom = p0.z + 400.0 * MM
          cands = []
          [[0, 0], [20, 0], [-20, 0], [0, 20], [0, -20], [20, 20], [-20, -20], [20, -20], [-20, 20]].each do |dx, dy|
            t = top_at(p0.x + dx * MM, p0.y + dy * MM, zfrom)
            next unless t && t[1].is_a?(Sketchup::Face)
            nz = t[1].normal.transform(t[2]).z.abs
            # 타일 바닥 면만 본다 (타일 루비로 깐 바닥 타일의 윗면. 이미 만든 디딤판 윗면은 뺀다)
            next unless nz > 0.99 && t[0] > p0.z - 300.0 * MM && t[0] < p0.z + 5.0 * MM
            next unless t[3].any? { |e| e.respond_to?(:get_attribute) && e.get_attribute(TileFinish::PREF, 'generated', false) }
            cands << t
          end
          return nil if cands.empty?
          z, face, tr = cands.min_by { |t| t[0] }          # 타일 바닥
          lp = face.outer_loop.vertices.map { |v| v.position.transform(tr) }
          lp = straight(lp)
          return nil if lp.size < 3
          area = 0.0
          lp.each_index { |i| a = lp[i]; b = lp[(i + 1) % lp.size]; area += a.x * b.y - b.x * a.y }
          lp.reverse! if area < 0                          # 왼쪽이 안쪽이 되게
          best = nil
          lp.each_index do |i|
            a = lp[i]; b = lp[(i + 1) % lp.size]
            d = seg_dist2(p0, a, b)
            best = [d, i] if best.nil? || d < best[0]
          end
          return nil if best[0] > EDGE_NEAR * MM
          i = best[1]
          a = lp[i]; b = lp[(i + 1) % lp.size]
          lo = z
          hi = top_height(lp, lo)
          inward = lambda { |p, q| v = p.vector_to(q); Geom::Vector3d.new(-v.y, v.x, 0).normalize }
          up = lambda { |q| Geom::Point3d.new(q.x, q.y, hi) }
          line = { a: up.call(a), b: up.call(b), n: inward.call(a, b), lo: lo, hi: hi, loop: lp }
          # 코너: 이 선의 끝점 가운데 누른 자리에 가까운 쪽
          near_a = Math.hypot(p0.x - a.x, p0.y - a.y); near_b = Math.hypot(p0.x - b.x, p0.y - b.y)
          if CORNER_ON && [near_a, near_b].min <= CORNER_NEAR * MM
            if near_a <= near_b
              pv = lp[i - 1]; v = a; nx = b
            else
              pv = a; v = b; nx = lp[(i + 2) % lp.size]
            end
            n1 = inward.call(pv, v); n2 = inward.call(v, nx)
            if (n1 % n2).abs < 0.2      # 직각으로 꺾이는 코너만
              turn = pv.vector_to(v).x * v.vector_to(nx).y - pv.vector_to(v).y * v.vector_to(nx).x
              line[:corner] = { v: up.call(v), p: up.call(pv), q: up.call(nx), n1: n1, n2: n2, convex: turn > 0 }
            end
          end
          line
        rescue StandardError => e
          Entry.log("디딤판 선 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        # 일직선 위에 놓인 꼭짓점을 뺀다 (타일 선이 끊기지 않고 한 줄로 잡히게)
        def straight(lp)
          lp = lp.dup
          changed = true
          while changed && lp.size > 3
            changed = false
            lp.each_index do |i|
              a = lp[i - 1]; b = lp[i]; c = lp[(i + 1) % lp.size]
              ab = a.vector_to(b); bc = b.vector_to(c)
              if ab.length < 0.5 * MM
                lp.delete_at(i); changed = true; break
              end
              next if bc.length < 0.5 * MM || a.distance(c) < 0.5 * MM
              cr = (ab.x * bc.y - ab.y * bc.x).abs / a.distance(c)
              next unless cr < 0.3 * MM && (ab % bc) > 0
              lp.delete_at(i); changed = true; break
            end
          end
          lp
        end

        def seg_dist2(p, a, b)
          vx = b.x - a.x; vy = b.y - a.y
          l2 = vx * vx + vy * vy
          t = l2 < 1.0e-12 ? 0.0 : (((p.x - a.x) * vx + (p.y - a.y) * vy) / l2)
          t = [[t, 0.0].max, 1.0].min
          Math.hypot(p.x - (a.x + vx * t), p.y - (a.y + vy * t))
        end

        # 디딤판 윗면 높이 = 이 바닥 둘레에서 바로 바깥이 조금 높은 바닥(턱)인 곳의 높이. 못 찾으면 바닥 + 40
        def top_height(lp, lo)
          hs = []
          lp.each_index do |i|
            a = lp[i]; b = lp[(i + 1) % lp.size]
            len = a.distance(b)
            next if len < 60.0 * MM
            v = a.vector_to(b); out = Geom::Vector3d.new(v.y, -v.x, 0).normalize
            [0.2, 0.5, 0.8].each do |k|
              m = Geom::Point3d.linear_combination(1.0 - k, a, k, b).offset(out, 25.0 * MM)
              t = top_at(m.x, m.y, lo + 500.0 * MM)
              next unless t
              dz = t[0] - lo
              hs << t[0] if dz >= 5.0 * MM && dz <= 400.0 * MM
            end
          end
          return lo + 40.0 * MM if hs.empty?
          hs.group_by { |h| (h / (0.5 * MM)).round }.max_by { |_k, g| g.size }[1].first
        end

        def find_line(view, x, y)
          @ip.pick(view, x, y)
          return nil unless @ip.valid?
          line_from(@ip.position)
        end

        # 폭(w1 = 첫 선에서, w2 = 코너의 둘째 선에서)으로 디딤판 윗면 모양(점들)을 만든다
        def shape(base, w1, w2)
          c = base[:corner]
          return [base[:a], base[:b], base[:b].offset(base[:n], w1), base[:a].offset(base[:n], w1)] unless c
          if c[:convex]       # 안쪽 코너: 폭이 맞은편 선 길이를 넘지 않게
            w1 = [w1, c[:v].distance(c[:q])].min; w2 = [w2, c[:p].distance(c[:v])].min
          end
          [c[:p], c[:v], c[:q], c[:q].offset(c[:n2], w2), c[:v].offset(c[:n1], w1).offset(c[:n2], w2), c[:p].offset(c[:n1], w1)]
        end

        # 마우스 자리로 폭을 정한다
        def widths(base, pt)
          c = base[:corner]
          o = c ? c[:v] : base[:a]
          v = Geom::Vector3d.new(pt.x - o.x, pt.y - o.y, 0)
          n1 = c ? c[:n1] : base[:n]
          w1 = v % n1
          w2 = c ? (v % c[:n2]) : w1
          # 타일 바닥 밖으로는 나가지 않게: 그 방향으로 타일 바닥이 뻗은 만큼까지만
          reach = lambda { |n| (base[:loop] || []).map { |q| Geom::Vector3d.new(q.x - o.x, q.y - o.y, 0) % n }.max || 1.0e9 }
          w1 = [w1, reach.call(n1)].min
          w2 = c ? [w2, reach.call(c[:n2])].min : w1
          [[w1, 10.0 * MM].max, [w2, 10.0 * MM].max]
        end

        def label
          return '' unless @base && @w1
          c = @base[:corner]
          "디딤판 #{c ? 'ㄱ자' : '일자'} · 폭 #{(@w1 / MM).round}#{c ? " × #{(@w2 / MM).round}" : ''} · 두께 #{((@base[:hi] - @base[:lo]) / MM).round}"
        end

        def onMouseMove(_flags, x, y, view)
          @last = [x, y]
          if @base
            @ip.pick(view, x, y)
            pt = @ip.valid? ? @ip.position : nil
            if pt
              @w1, @w2 = widths(@base, pt)
              Sketchup.vcb_value = (@w1 / MM).round.to_s
              view.tooltip = label
            end
            view.invalidate
            return
          end
          # 선을 고르기 전: 마우스가 잠깐 멈추면 그 자리의 선을 찾아 보여 준다
          UI.stop_timer(@timer) if @timer
          @timer = UI.start_timer(0.12, false) do
            @timer = nil
            @hover = find_line(view, *@last)
            view.tooltip = if @hover
              @hover[:corner] ? '코너 (ㄱ자) — 클릭하면 여기서 시작' : "선 길이 #{(@hover[:a].distance(@hover[:b]) / MM).round} — 클릭하면 여기서 시작"
            else
              '타일을 깐 바닥의 가장자리 선에 마우스를 올려 주세요 (타일 바닥에서만 잡힙니다)'
            end
            view.invalidate
          end
        end

        def getExtents
          bb = Geom::BoundingBox.new
          [@base, @hover].compact.each do |l|
            pts = [l[:a], l[:b]]
            pts += [l[:corner][:p], l[:corner][:q]] if l[:corner]
            pts.each { |q| bb.add(q); bb.add(q.offset(l[:n], 3000.0 * MM)); bb.add(Geom::Point3d.new(q.x, q.y, l[:lo])) }
          end
          bb
        end

        def draw(view)
          @ip.draw(view) if @ip && @ip.valid? && @ip.display?
          view.line_stipple = ''
          if @base.nil?
            return unless @hover
            view.drawing_color = Sketchup::Color.new(10, 140, 150)
            view.line_width = 5
            c = @hover[:corner]
            view.draw(GL_LINES, c ? [c[:p], c[:v], c[:v], c[:q]] : [@hover[:a], @hover[:b]])
            return
          end
          return unless @w1
          hi = shape(@base, @w1, @w2)
          lo = hi.map { |q| Geom::Point3d.new(q.x, q.y, @base[:lo]) }
          begin
            view.drawing_color = Sketchup::Color.new(40, 190, 200, 90)
            view.draw(GL_TRIANGLES, Geom.tesselate([hi]))
          rescue StandardError
            nil
          end
          view.drawing_color = Sketchup::Color.new(10, 140, 150)
          view.line_width = 3
          view.draw(GL_LINE_LOOP, hi)
          view.line_width = 1
          view.draw(GL_LINE_LOOP, lo)
          view.draw(GL_LINES, hi.each_index.flat_map { |k| [hi[k], lo[k]] })
          view.draw_text(Geom::Point3d.new(@last[0] + 16, @last[1] + 16, 0), label) if @last
        end

        def build(view, w1mm, w2mm)
          base = @base
          return unless base
          pts = shape(base, w1mm * MM, w2mm * MM)
          c = base[:corner]
          name = "현관 디딤판 #{c ? 'ㄱ자' : '일자'} | 폭 #{w1mm.round}#{c && (w1mm - w2mm).abs >= 1 ? "×#{w2mm.round}" : ''}"
          @model.start_operation('디딤판 만들기', true)
          begin
            Entry.step_solid(@model, pts, base[:lo], base[:hi], Entry.mat(@model, '디딤판', [232, 230, 224]))
            @model.commit_operation
            Entry.log("디딤판: #{name} 높이 #{(base[:lo] / MM).round(1)}~#{(base[:hi] / MM).round(1)}")
          rescue StandardError => e
            @model.abort_operation
            Entry.log("디딤판 만들기 오류: #{e.class}: #{e.message}")
            UI.messagebox("디딤판을 만들지 못했습니다.\n#{e.message}")
          end
          @base = nil; @hover = nil; @w1 = @w2 = nil
          help
          view.invalidate
        end

        def onLButtonDown(_flags, x, y, view)
          @last = [x, y]
          UI.stop_timer(@timer) if @timer
          @timer = nil
          if @base.nil?
            line = find_line(view, x, y)
            return UI.beep unless line
            @base = line; @hover = nil
            @w1 = @w2 = 10.0 * MM
            help
            view.invalidate
            return
          end
          @ip.pick(view, x, y)
          pt = @ip.valid? ? @ip.position : nil
          return UI.beep unless pt
          w1, w2 = widths(@base, pt)
          # 선을 고른 자리에서 그대로 한 번 더 누른 것(폭이 거의 없음)은 만들지 않는다
          return UI.beep if w1 < 30.0 * MM || (@base[:corner] && w2 < 30.0 * MM)
          build(view, w1 / MM, w2 / MM)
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
          return nil if under && under[1].any? { |e| (e.respond_to?(:name) && e.name.to_s.start_with?('현관 디딤판')) || (e.is_a?(Sketchup::Face) && e.get_attribute(PREF, 'step') && e.material && e.material.name == '디딤판') }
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

      # ---------------------------------------------------------------
      # 욕실 문턱 (인조대리석 식기) — 문틀 밑, 욕실 쪽에 서는 판
      #   욕실 바닥(타일 윗면)에서 방바닥 높이(문틀 밑)까지 올라가고, 문틀 바깥 폭 전체 길이로, 벽 타일 면에서 욕실 쪽으로 조금(기본 13) 나온다.
      #   개구부 안쪽(문틀 폭에서 양쪽 5씩 뺀 구간)은 벽 타일 두께만큼 뒤로 더 들어가 턱 면에 닿는다.
      #   문틀을 넣은 문에 마우스를 올리고 클릭. 문틀이 없으면 개구부 옆면(벽 두께면)에 올리고 클릭.
      #   숫자 입력 = 나오는 두께 (화면 아래 막대는 없다).  타일과 따로 된 '욕실 문턱' 그룹 하나로 만든다.
      # ---------------------------------------------------------------
      def sill_t
        v = Sketchup.read_default(PREF, 'sill_p', 13.0).to_f
        v < 3.0 ? 3.0 : (v > 100.0 ? 100.0 : v)
      end

      def sill_t=(v)
        Sketchup.write_default(PREF, 'sill_p', v.to_f) if v.to_f >= 3.0 && v.to_f <= 100.0
      end

      class SillTool
        @@cursor = nil
        DOWN = Geom::Vector3d.new(0, 0, -1) unless defined?(DOWN)
        INSET = 5.0 unless defined?(INSET)          # 문틀이 개구부보다 양쪽으로 나온 만큼 (mm)

        def activate
          @model = Sketchup.active_model
          @plan = nil; @timer = nil; @last = nil; @msg = nil
          help
          @model.active_view.invalidate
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
            ic = File.join(File.dirname(__FILE__), 'sill_cursor.png')
            File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        def help
          Sketchup.status_text = "욕실 문턱 (인조대리석 식기 · 나오는 두께 #{Entry.sill_t.round}): 문 밑에 보이는 턱 면(또는 문틀을 넣은 문)에 마우스를 올리고 클릭하세요. 숫자 입력 = 나오는 두께 | Esc = 취소#{@msg ? " — #{@msg}" : ''}"
          Sketchup.vcb_label = '나오는 두께'
          Sketchup.vcb_value = Entry.sill_t.round.to_s
        end

        def enableVCB?; true; end

        def set_t(v, view)
          if v >= 3.0 && v <= 100.0
            Entry.sill_t = v
            @plan = @last ? find(view, *@last) : nil
          else
            UI.beep
          end
          help
          view.invalidate
        end

        def onUserText(text, view)
          t = text.to_s.gsub(/[^0-9.]/, '')
          return UI.beep if t.empty?
          set_t(t.to_f, view)
        end

        def onCancel(_reason, view)
          @plan = nil
          view.invalidate
        end

        def skip?(e, door = nil)
          return true if door && e == door
          e.respond_to?(:get_attribute) && (e.get_attribute('DabinDoorFit', 'door') || e.get_attribute('DabinJungmun', 'door') || e.get_attribute(PREF, 'sill')) ? true : false
        end

        # 마우스 밑의 문(다빈 문 넣기로 넣은 것)과 거기까지의 변환
        def door_at(view, x, y)
          ph = view.pick_helper
          ph.do_pick(x, y, 3)
          (0...ph.count).each do |i|
            path = ph.path_at(i)
            k = path.index { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute('DabinDoorFit', 'door') }
            next unless k
            tr = Geom::Transformation.new
            path[0..k].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
            return [path[k], tr]
          end
          nil
        end

        def find(view, x, y)
          @msg = nil
          d = door_at(view, x, y)
          return plan_for(*d) if d
          # 문 밑에 보이는 턱 면(방바닥과 욕실 바닥 사이의 낮은 세로 면)에 올리면 그 면으로 바로 잡는다.
          # 얇은 면이라 마우스가 조금 비껴 있어도(선 위에 있어도) 잡히게, 커서 둘레의 면을 모두 살핀다
          ph = view.pick_helper
          ph.do_pick(x, y, 12)
          seen = {}
          ray = view.pickray(x, y)
          ph.count.times do |i|
            path = ph.path_at(i) || []
            next if path.any? { |e| skip?(e) }
            leaf = path.last
            faces = if leaf.is_a?(Sketchup::Face) then [leaf]
                    elsif leaf.is_a?(Sketchup::Edge) then leaf.faces
                    else []
                    end
            tr = ph.transformation_at(i) || Geom::Transformation.new
            faces.each do |f|
              next if !f.valid? || seen[f]
              seen[f] = true
              pf = plan_face(f, tr, ray)
              return pf if pf
            end
          end
          @ip ||= Sketchup::InputPoint.new
          @ip.pick(view, x, y)
          return nil unless @ip.valid?
          plan_open(detect_open(@ip))
        end

        # 턱 면: 높이가 낮고(400 이하) 옆으로 긴 세로 면. 그 면의 폭 = 개구부 폭
        def plan_face(f, tr, ray = nil)
          n = f.normal.transform(tr)
          return nil if n.length.to_f < 1.0e-9 || (n.z.to_f / n.length.to_f).abs > 0.05
          bd = Geom::Vector3d.new(n.x, n.y, 0).normalize
          pts = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
          zs = pts.map { |q| q.z.to_f }
          h = zs.max - zs.min
          return nil if h < 5.0 * MM || h > 400.0 * MM
          wv = Z_AXIS * bd
          ss = pts.map { |q| (q - pts[0]) % wv }
          len = ss.max - ss.min
          return nil if len < 300.0 * MM || len > 3000.0 * MM
          a = pts[0].offset(wv, ss.min)
          ztop = zs.max
          mid = a.offset(wv, len / 2.0)
          # 욕실 쪽 = 그 면 앞뒤 가운데 바닥이 낮은 쪽 (면이 뒤집혀 있어도 되게 양쪽을 다 본다)
          za = floor_under(mid.offset(bd, 80.0 * MM), ztop, nil)
          zb = floor_under(mid.offset(bd, -80.0 * MM), ztop, nil)
          if za && za < ztop - 5.0 * MM && (zb.nil? || za <= zb)
            zlow = za
          elsif zb && zb < ztop - 5.0 * MM
            zlow = zb; bd = bd.reverse; wv = Z_AXIS * bd
            ss = pts.map { |q| (q - pts[0]) % wv }
            a = pts[0].offset(wv, ss.min)
          else
            return nil
          end
          # 턱 면은 문 자리보다 길게(옆 벽 밑·방 모서리까지) 이어져 있을 수 있다. 그 길이를 그대로 쓰면 문턱이 문 옆으로 넘어간다.
          # (1) 그 턱 위에 다빈 문이 서 있으면 그 문틀 폭으로 만든다
          cur = ray ? Geom.intersect_line_plane(ray, [a, bd]) : nil
          sc = cur ? (cur - a) % wv : len / 2.0
          sc = len / 2.0 unless sc > 0.0 && sc < len
          dr = door_over(a, wv, bd, len, ztop, sc)
          if dr
            pd = plan_for(*dr)
            return pd if pd
          end
          # (2) 문이 없으면 마우스가 있는 자리의 개구부(양옆 벽 사이)까지만
          ls = []; rs = []
          [20.0, 50.0].each do |dp|
            st = a.offset(wv, sc).offset(bd, -dp * MM)
            st = Geom::Point3d.new(st.x, st.y, ztop + 150.0 * MM)
            hl = wall_hit(st, wv.reverse, nil)
            hr = wall_hit(st, wv, nil)
            ls << sc - hl.distance(st).to_f if hl
            rs << sc + hr.distance(st).to_f if hr
          end
          s0 = [ls.max || 0.0, 0.0].max
          s1 = [rs.min || len, len].min
          if s1 - s0 >= 300.0 * MM && (s0 > 1.0 * MM || s1 < len - 1.0 * MM)
            a = a.offset(wv, s0)
            len = s1 - s0
          end
          o = a.offset(wv, -INSET * MM)
          shape(Geom::Point3d.new(o.x, o.y, ztop), wv, len + 2 * INSET * MM, bd, zlow, ztop, nil).merge(open: true)
        rescue StandardError => e
          Entry.log("문턱 자리(턱 면) 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        # 모델 안의 다빈 문들 [문, 놓인 자리]. 3초에 한 번만 다시 읽는다 (마우스를 옮길 때마다 읽지 않는다)
        def dabin_doors
          now = Time.now.to_f
          return @doors if @doors && now - (@doors_at || 0.0) < 3.0
          out = []
          walk = lambda do |ents, tr, depth|
            ents.each do |e|
              next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
              next unless e.visible? && e.layer.visible?
              if e.get_attribute('DabinDoorFit', 'door')
                out << [e, tr * e.transformation]
              elsif depth < 2 && e.is_a?(Sketchup::Group)
                walk.call(e.entities, tr * e.transformation, depth + 1)
              end
            end
          end
          walk.call(@model.entities, Geom::Transformation.new, 0)
          @doors_at = now
          @doors = out
        rescue StandardError
          @doors = []
        end

        # 그 턱 면(a 에서 wv 로 len) 바로 위에 서 있는 다빈 문
        def door_over(a, wv, bd, len, ztop, sc)
          best = nil
          dabin_doors.each do |door, tr|
            next unless door.valid?
            cs = (0..7).map { |k| door.definition.bounds.corner(k).transform(tr) }
            zmin = cs.map { |q| q.z.to_f }.min
            next if (zmin - ztop).abs > 80.0 * MM
            c = Geom::Point3d.new(cs.sum { |q| q.x.to_f } / 8.0, cs.sum { |q| q.y.to_f } / 8.0, ztop)
            s = (c - a) % wv
            d = ((c - a) % bd).abs
            next if s < -100.0 * MM || s > len + 100.0 * MM || d > 400.0 * MM
            k = (s - sc).abs
            best = [k, door, tr] if best.nil? || k < best[0]
          end
          best ? [best[1], best[2]] : nil
        rescue StandardError
          nil
        end

        # 문틀 = 문짝이 아닌 부품 가운데 가장 큰 것. 그 밑면(바깥 폭 × 깊이)에서 자리를 잡는다
        def plan_for(door, tr)
          subs = door.definition.entities.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
          frame = subs.reject { |e| e.get_attribute('DabinDoorFit', 'leaf') }.max_by { |e| e.bounds.diagonal }
          return nil unless frame
          lb = Geom::BoundingBox.new
          (0..7).each { |i| lb.add(frame.definition.bounds.corner(i).transform(frame.transformation)) }
          cs = (0..7).map { |k| lb.corner(k).transform(tr) }
          ztop = cs.map { |q| q.z.to_f }.min          # 문틀 밑면 높이 = 문턱 윗면
          base = cs.select { |q| q.z.to_f < ztop + 1.0 * MM }
          return nil unless base.size == 4
          gx = base.sum { |q| q.x.to_f } / 4.0; gy = base.sum { |q| q.y.to_f } / 4.0
          r = base.sort_by { |q| Math.atan2(q.y - gy, q.x - gx) }
          r = [r[1], r[2], r[3], r[0]] if r[0].distance(r[1]) < r[1].distance(r[2])
          wvec = r[0].vector_to(r[1]); dvec = r[0].vector_to(r[3])
          wlen = wvec.length.to_f; dlen = dvec.length.to_f
          return nil if wlen < 100.0 * MM || dlen < 1.0 * MM
          wvec = Geom::Vector3d.new(wvec.x, wvec.y, 0).normalize; dvec = Geom::Vector3d.new(dvec.x, dvec.y, 0).normalize
          riser(r[0], wvec, wlen, dvec, dlen, ztop, door)
        rescue StandardError => e
          Entry.log("문턱 자리 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        def detect_open(ip)
          if defined?(::DabinDoorFit) && ::DabinDoorFit.const_defined?(:Detector)
            f = ::DabinDoorFit::Detector.detect(ip, @model)
            return { o: f[:o], u: f[:u], n: f[:n], w: f[:w].to_f, t: f[:t].to_f } if f
          end
          own_detect(ip)
        end

        # 문틀이 없는 개구부: 문틀이 있었다면 차지했을 폭(개구부 폭 + 양쪽 5)으로 잡는다
        def plan_open(fit)
          return nil unless fit
          wvec = Geom::Vector3d.new(fit[:u].x, fit[:u].y, 0).normalize
          dvec = Geom::Vector3d.new(-fit[:n].x, -fit[:n].y, 0).normalize
          return nil if fit[:w] < 300.0 * MM || fit[:t] < 30.0 * MM
          p0 = fit[:o].offset(wvec, -INSET * MM)
          riser(p0, wvec, fit[:w] + 2 * INSET * MM, dvec, fit[:t], nil, nil)
        rescue StandardError => e
          Entry.log("문턱 자리(문틀 없음) 찾기 오류: #{e.class}: #{e.message}")
          nil
        end

        # 문 넣기 루비가 없을 때 쓰는 간단한 개구부 찾기: 마우스 밑의 세로 면을 벽 두께면으로 보고, 맞은편 벽까지를 폭으로 잰다
        def own_detect(ip)
          f = ip.face
          return nil unless f
          tr = ip.transformation
          nrm = f.normal.transform(tr)
          return nil if nrm.z.abs > 0.05
          u = Geom::Vector3d.new(nrm.x, nrm.y, 0).normalize
          tv = Z_AXIS * u
          pts = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
          pos = ip.position
          ts = pts.map { |q| (q - pos) % tv }
          zs = pts.map { |q| q.z.to_f }
          thick = ts.max - ts.min
          return nil if thick < 30.0 * MM || thick > 600.0 * MM || zs.max - zs.min < 500.0 * MM
          c = pos.offset(tv, (ts.max + ts.min) / 2.0)
          c = Geom::Point3d.new(c.x, c.y, zs.min + (zs.max - zs.min) * 0.5)
          r = @model.raytest([c.offset(u, 1.0 * MM), u], true)
          return nil unless r
          w = r[0].distance(c).to_f
          return nil if w < 300.0 * MM || w > 3000.0 * MM
          o = pos.offset(tv, ts.max)
          { o: Geom::Point3d.new(o.x, o.y, zs.min), u: u, n: tv, w: w, t: thick }
        end

        # 그 자리의 바닥 높이 (문과 전에 만든 문턱은 지나친다. 타일 윗면은 바닥으로 본다)
        def floor_under(pt, zref, door)
          o = Geom::Point3d.new(pt.x, pt.y, zref + 300.0 * MM)
          12.times do
            r = @model.raytest([o, DOWN], true)
            return nil unless r
            return r[0].z.to_f unless (r[1] || []).any? { |e| skip?(e, door) }
            o = r[0].offset(DOWN, 0.5 * MM)
          end
          nil
        end

        # 그 점에서 그 쪽으로 처음 닿는 곳 (문과 전에 만든 문턱은 지나친다)
        def wall_hit(pt, dir, door)
          o = pt
          12.times do
            r = @model.raytest([o, dir], true)
            return nil unless r
            return r[0] unless (r[1] || []).any? { |e| skip?(e, door) }
            o = r[0].offset(dir, 0.5 * MM)
          end
          nil
        end

        # 문틀 밑 자리(p0 에서 폭 wvec·wlen, 깊이 dvec·dlen)에서 식기 모양을 구한다
        def riser(p0, wvec, wlen, dvec, dlen, ztop, door)
          zref = ztop || p0.z.to_f
          mid = p0.offset(wvec, wlen / 2.0)
          fa = floor_under(mid.offset(dvec, -80.0 * MM), zref, door)
          fb = floor_under(mid.offset(dvec, dlen + 80.0 * MM), zref, door)
          ztop ||= [fa, fb].compact.max
          return nil unless ztop
          low = [[fa, -1.0], [fb, 1.0]].select { |z, _s| z && z < ztop - 5.0 * MM }.min_by { |z, _s| z }
          unless low
            @msg = '문 한쪽(욕실 쪽) 바닥이 방바닥보다 낮아야 합니다'
            return nil
          end
          zlow, side = low
          bd = side > 0 ? dvec : dvec.reverse          # 욕실 쪽 방향
          zm = (zlow + ztop) / 2.0
          far = mid.offset(dvec, side > 0 ? dlen : 0.0).offset(bd, 150.0 * MM)
          # 턱 면(방바닥이 끝나는 세로 면): 욕실 쪽에서 문 밑을 들여다봐서 닿는 곳
          hw = wall_hit(Geom::Point3d.new(far.x, far.y, zm), bd.reverse, door)
          unless hw
            @msg = '문 밑의 턱 면을 찾지 못했습니다'
            return nil
          end
          qw = (hw - p0) % bd
          shape(p0.offset(bd, qw), wvec, wlen, bd, zlow, ztop, door)
        end

        # o: 턱 면 위의 시작점(폭 방향 0), bd: 욕실 쪽 방향. 벽 타일 두께를 재서 식기 모양(밑그림·윗그림)을 만든다
        def shape(o, wvec, wlen, bd, zlow, ztop, door)
          zm = (zlow + ztop) / 2.0
          # 벽 타일 겉면: 문틀 바로 옆 벽을 같은 높이에서 본다 (타일이 없으면 0)
          tt = 0.0
          [-40.0, wlen / MM + 40.0].each do |sx|
            st = o.offset(wvec, sx * MM).offset(bd, 150.0 * MM)
            ht = wall_hit(Geom::Point3d.new(st.x, st.y, zm), bd.reverse, door)
            next unless ht
            d = (ht - o) % bd
            tt = d if d > 0.5 * MM && d < 40.0 * MM && d > tt
          end
          pr = Entry.sill_t * MM
          ins = INSET * MM
          sq = if tt > 0
                 [[ins, 0.0], [wlen - ins, 0.0], [wlen - ins, tt], [wlen, tt], [wlen, tt + pr], [0.0, tt + pr], [0.0, tt], [ins, tt]]
               else
                 [[0.0, 0.0], [wlen, 0.0], [wlen, pr], [0.0, pr]]
               end
          at = lambda { |sx, q, z| pt = o.offset(wvec, sx).offset(bd, q); Geom::Point3d.new(pt.x, pt.y, z) }
          { lo: sq.map { |sx, q| at.call(sx, q, zlow) }, hi: sq.map { |sx, q| at.call(sx, q, ztop) }, zlow: zlow, ztop: ztop, w: wlen, tile: tt, open: door.nil? }
        end

        def label
          "욕실 문턱#{@plan[:open] ? ' (문틀 없음)' : ''} · 길이 #{(@plan[:w] / MM).round} · 높이 #{((@plan[:ztop] - @plan[:zlow]) / MM).round} · 나오는 두께 #{Entry.sill_t.round}#{@plan[:tile] > 0 ? " (+벽 타일 #{(@plan[:tile] / MM).round})" : ''}"
        end

        # 화면 아래 막대 (타일 · 라인유가 · 트렌치유가 · 식기): 식기 도구에서도 보이고, 눌러서 다른 것으로 넘어갈 수 있다
        def bar
          defined?(TileFinish::Drain::DBar) ? TileFinish::Drain::DBar : nil
        end

        def onMouseMove(_flags, x, y, view)
          @last = [x, y]
          UI.stop_timer(@timer) if @timer
          if bar && bar.hit(view, x, y, 'sill')
            @timer = nil
            @plan = nil
            view.tooltip = '타일 / 라인유가 / 트렌치유가 / 식기 를 고릅니다'
            return view.invalidate
          end
          @timer = UI.start_timer(0.1, false) do
            @timer = nil
            @plan = find(view, *@last)
            view.tooltip = @plan ? label : (@msg || '문 밑에 보이는 턱 면(또는 문틀을 넣은 문)에 마우스를 올려 주세요')
            help
            view.invalidate
          end
        end

        def getExtents
          bb = Geom::BoundingBox.new
          (@plan ? @plan[:lo] + @plan[:hi] : []).each { |q| bb.add(q) }
          bb
        end

        def draw(view)
          bar.draw(view, 'sill') if bar
          return unless @plan
          hi = @plan[:hi]; lo = @plan[:lo]
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(230, 120, 40, 110)
          view.draw(GL_POLYGON, hi)
          view.drawing_color = Sketchup::Color.new(200, 90, 20)
          view.line_width = 3
          view.draw(GL_LINE_LOOP, hi)
          view.draw(GL_LINE_LOOP, lo)
          view.line_width = 1
          view.draw(GL_LINES, hi.each_index.flat_map { |k| [hi[k], lo[k]] })
          view.draw_text(Geom::Point3d.new(@last[0] + 16, @last[1] + 16, 0), label) if @last
        end

        def onLButtonDown(_flags, x, y, view)
          @last = [x, y]
          UI.stop_timer(@timer) if @timer
          @timer = nil
          id = bar ? bar.hit(view, x, y, 'sill') : nil
          if id
            bar.switch(id) unless id == :bar || id == 'k_sill'
            return
          end
          plan = find(view, x, y)
          return UI.beep unless plan
          @model.start_operation('욕실 문턱 만들기', true)
          begin
            Entry.sill_solid(@model, plan)
            @model.commit_operation
            Entry.log("문턱: 길이 #{(plan[:w] / MM).round} 높이 #{((plan[:ztop] - plan[:zlow]) / MM).round(1)} 나오는 두께 #{Entry.sill_t.round} 벽 타일 #{(plan[:tile] / MM).round(1)}")
            Sketchup.status_text = '욕실 문턱을 만들었습니다.'
          rescue StandardError => e
            @model.abort_operation
            Entry.log("문턱 만들기 오류: #{e.class}: #{e.message}")
            UI.messagebox("문턱을 만들지 못했습니다.\n#{e.message}")
          end
          @plan = nil
          view.invalidate
        end
      end

      # 문턱(식기)을 만든다: 밑그림(욕실 바닥 높이)을 방바닥 높이까지 세운 덩어리. 타일과 따로 된 '욕실 문턱' 그룹 하나
      def sill_solid(model, plan)
        g = model.entities.add_group
        g.name = '욕실 문턱'
        g.set_attribute(PREF, 'sill', true)
        f = g.entities.add_face(plan[:lo])
        raise '모양을 만들지 못했습니다.' unless f
        f.reverse! if f.normal.z < 0
        f.pushpull(plan[:ztop] - plan[:zlow])
        stone = model.materials['인조대리석'] || mat(model, '인조대리석', [244, 242, 238])
        # 밝은 대리석 무늬 (루비 폴더의 sill_marble.jpg). 이미 무늬가 있는 재질이면 그대로 둔다
        if stone.texture.nil?
          img = File.join(File.dirname(__FILE__), 'sill_marble.jpg')
          if File.exist?(img)
            begin
              stone.texture = img
              stone.texture.size = [800.0 * MM, 800.0 * MM]
            rescue StandardError => e
              log("문턱 무늬 입히기 실패: #{e.message}")
            end
          end
        end
        g.entities.grep(Sketchup::Face).each { |q| q.material = stone }
        @last_sill = g
        g
      end

      def start(kind)
        m = Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        m.select_tool(kind == :skirt ? SkirtTool.new : (kind == :sill ? SillTool.new : StepTool.new))
      end

      def commands
        st = UI::Command.new('현관 디딤판') { Entry.start(:step) }
        st.tooltip = '현관 디딤판'
        st.status_bar_text = '현관 타일 바닥의 가장자리 선을 클릭하고 마우스를 움직이면 그쪽으로 디딤판이 늘어납니다. 원하는 자리를 클릭하면 생깁니다'
        sk = UI::Command.new('타일 걸레받이') { Entry.start(:skirt) }
        sk.tooltip = '타일 걸레받이'
        sk.status_bar_text = '현관 벽 아래쪽에 마우스를 올리고 클릭하면 바닥 위에 타일 걸레받이가 생깁니다'
        si = UI::Command.new('욕실 문턱') { Entry.start(:sill) }
        si.tooltip = '욕실 문턱 (인조대리석)'
        si.status_bar_text = '문틀을 넣은 문(문틀이 없으면 개구부 옆면)에 마우스를 올리고 클릭하면, 문틀 밑 욕실 쪽에 인조대리석 식기가 생깁니다 | 숫자: 나오는 두께'
        [[st, 'step'], [sk, 'skirt'], [si, 'sill']].each do |c, icon|
          c.small_icon = File.join(File.dirname(__FILE__), "#{icon}24.png")
          c.large_icon = File.join(File.dirname(__FILE__), "#{icon}48.png")
        end
        [st, sk, si]
      end
    end
  end
end

# ---------------------------------------------------------------
# 칠 나누기: 타일 묶음(바닥 타일 · 벽 타일 · 젠다이가 한 묶음)을 밖에서 페인트통으로 칠하면 스케치업은 묶음 전체를 칠한다.
# 그래서 칠한 순간 마우스가 가리키던 것(바닥 타일이면 바닥 타일만)에만 색이 가게 옮겨 준다.
# 무엇을 가리켰는지 못 읽으면 아무것도 바꾸지 않는다(전처럼 묶음 전체가 칠해진다).
# ---------------------------------------------------------------
module Dabin
  module TileFinish
    module PaintSplit
      extend self
      @obs ||= {}
      @seen ||= {}
      @seenb ||= {}
      @busy = false

      class MObs < Sketchup::ModelObserver
        def onTransactionCommit(model)
          Dabin::TileFinish::PaintSplit.check(model)
        end
      end

      class AObs < Sketchup::AppObserver
        def onNewModel(model)
          Dabin::TileFinish::PaintSplit.attach(model)
        end

        def onOpenModel(model)
          Dabin::TileFinish::PaintSplit.attach(model)
        end
      end

      def masters(model)
        TileFinish.finish_groups(model).select { |g| TileFinish.finish_master?(g) }
      end

      def attach(model)
        return unless model
        @seen.delete_if { |g, _| !g.valid? }
        masters(model).each { |g| @seen[g] = g.material unless @seen.key?(g) }
        @seenb.delete_if { |b, _| !b.valid? }
        masters(model).each { |g| g.entities.grep(Sketchup::Group).each { |b| @seenb[b] = b.material unless @seenb.key?(b) } }
        return if @obs[model]
        o = MObs.new
        model.add_observer(o)
        @obs[model] = o
      rescue StandardError => e
        Entry.log("칠 나누기 준비 오류: #{e.class}: #{e.message}")
      end

      # 지금 마우스가 있는 자리 (보기 창 안의 좌표). 못 읽으면 nil
      def cursor_xy(view)
        return nil unless Sketchup.platform == :platform_win
        require 'fiddle'
        @u32 ||= Fiddle.dlopen('user32')
        @f_pos ||= Fiddle::Function.new(@u32['GetCursorPos'], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT)
        @f_win ||= Fiddle::Function.new(@u32['WindowFromPoint'], [Fiddle::TYPE_LONG_LONG], Fiddle::TYPE_VOIDP)
        @f_cli ||= Fiddle::Function.new(@u32['ScreenToClient'], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT)
        @f_rect ||= Fiddle::Function.new(@u32['GetClientRect'], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT)
        pt = Fiddle::Pointer.malloc(8)
        return nil if @f_pos.call(pt).zero?
        x, y = pt[0, 8].unpack('l2')
        v = ((y & 0xffffffff) << 32) | (x & 0xffffffff)
        v -= 2**64 if v >= 2**63
        hwnd = @f_win.call(v)
        return nil if hwnd.null?
        return nil if @f_cli.call(hwnd, pt).zero?
        cx, cy = pt[0, 8].unpack('l2')
        rc = Fiddle::Pointer.malloc(16)
        return nil if @f_rect.call(hwnd, rc).zero?
        _l, _t, rw, rh = rc[0, 16].unpack('l4')
        return nil if rw < 50 || rh < 50 || cx < 0 || cy < 0 || cx > rw || cy > rh
        # 마우스 밑의 창이 보기 창이어야 한다 (크기 비율이 가로·세로 같아야 한다)
        sx = view.vpwidth.to_f / rw; sy = view.vpheight.to_f / rh
        return nil if (sx - sy).abs > 0.03 || sx < 0.4 || sx > 4.0
        [(cx * sx).round, (cy * sy).round]
      rescue StandardError, LoadError
        nil
      end

      def check(model)
        return if @busy
        hit = nil
        masters(model).each do |g|
          m = g.material
          prev = @seen[g]
          next if m == prev
          if m.nil?
            @seen[g] = m
            next
          end
          (hit ||= []) << g
        end
        redo_list = nil
        masters(model).each do |g|
          g.entities.grep(Sketchup::Group).each do |b|
            mb = b.material
            next if @seenb.key?(b) ? mb == @seenb[b] : mb.nil?
            @seenb[b] = mb
            (redo_list ||= []) << [g, b] if needs_remap?(b, mb)
          end
        end
        UI.start_timer(0, false) { redo_list.each { |g, b| relay(model, g, b) } } if redo_list
        return unless hit
        target = {}
        UI.start_timer(0, false) { fix(model, hit, target) }
      rescue StandardError => e
        Entry.log("칠 나누기 확인 오류: #{e.class}: #{e.message}")
      end

      # 줄눈 맞추기: 덩어리(바닥 타일 · 벽 타일 …)에 무늬 있는 마감재를 칠하면, 면마다 따로 놀던 무늬를
      # 온 집이 같은 기준(가로는 모델 원점, 세로는 그 덩어리의 맨 아래)으로 이어지게 다시 놓는다.
      # 그래야 바닥의 줄눈과 턱·벽의 줄눈이 모서리에서 딱 맞는다. 디딤판처럼 따로 색을 준 면은 건드리지 않는다.
      def own_faces(b)
        b.entities.grep(Sketchup::Face).select { |f| f.material.nil? || f.get_attribute(PREF, 'pm') }
      end

      def needs_remap?(b, m)
        fs = b.entities.grep(Sketchup::Face)
        if m && m.texture
          k = b.get_attribute(PREF, 'rot', 0).to_i % 4
          fs.any? { |f| (f.material.nil? || f.get_attribute(PREF, 'pm')) && !(f.material == m && f.get_attribute(PREF, 'pm') == m.name && f.get_attribute(PREF, 'pr', 0).to_i == k) }
        else
          fs.any? { |f| f.get_attribute(PREF, 'pm') }
        end
      end

      def map_world(f, m, tr, zmin, k = 0)
        w = m.texture.width.to_f; h = m.texture.height.to_f
        n = f.normal.transform(tr); n.normalize!
        zax = Geom::Vector3d.new(0, 0, 1)
        if n.parallel?(zax)
          u = Geom::Vector3d.new(1, 0, 0); v = Geom::Vector3d.new(0, 1, 0); off = 0.0
        else
          u = zax * n; u.normalize!
          v = n * u; v.normalize!
          v.reverse! if v.z < 0
          off = zmin * v.z
        end
        # 면 위의 세 점 (꼭짓점 세 개가 한 줄로 늘어선 면도 있어서, 꼭짓점 대신 면 위에 직각으로 세 점을 잡는다)
        q0 = f.vertices.first.position
        far = f.vertices.map(&:position).max_by { |q| q.distance(q0) }
        ax = far - q0
        return false if ax.length < 0.001
        ax.normalize!
        ay = f.normal * ax
        ay.normalize!
        pts = []
        [q0, q0.offset(ax, 10.0), q0.offset(ay, 10.0)].each do |q|
          pw = q.transform(tr)
          pv = Geom::Vector3d.new(pw.x, pw.y, pw.z)
          ca = pv % u; cb = (pv % v) - off              # ca = 가로 방향 자리, cb = 위쪽(바닥이면 세로) 방향 자리
          st = case k % 4
               when 1 then [cb / w, -ca / h]             # 90도: 무늬의 가로가 위쪽으로 선다 (300×600 을 세로로)
               when 2 then [-ca / w, -cb / h]
               when 3 then [-cb / w, ca / h]
               else [ca / w, cb / h]
               end
          pts << q << Geom::Point3d.new(st[0], st[1], 0)
        end
        f.position_material(m, pts, true)
      end

      def floor_part?(b)
        b.is_a?(Sketchup::Group) && b.name.to_s.start_with?('바닥')
      end

      # 한 번에 같이 칠할 것들: 바닥 타일을 누르면 바닥 타일만, 벽·젠다이·파티션을 누르면 그 묶음의 벽 쪽 전부(바닥 타일만 빼고)
      def mates(g, t)
        return [t] if floor_part?(t)
        g.entities.grep(Sketchup::Group).reject { |q| floor_part?(q) }
      end

      # 세로 줄눈의 기준 높이: 바닥 타일은 자기 맨 아래, 벽 쪽은 그 묶음 벽 쪽 전체의 맨 아래 (벽과 젠다이의 가로 줄눈이 같은 높이로 이어지게)
      def zref(g, b)
        list = floor_part?(b) ? [b] : [g] + g.entities.grep(Sketchup::Group).reject { |q| floor_part?(q) }
        zs = list.flat_map do |q|
          tr = q == g ? g.transformation : g.transformation * q.transformation
          q.entities.grep(Sketchup::Face).flat_map { |f| f.vertices.map { |v| v.position.transform(tr).z.to_f } }
        end
        zs.min || 0.0
      end

      # g = 타일 묶음, b = 그 안의 덩어리 (b 가 g 자신이면 묶음에 바로 든 면)
      def relay_faces(g, b, m, only = nil)
        tr = b == g ? g.transformation : g.transformation * b.transformation
        fs = only ? b.entities.grep(Sketchup::Face).select { |f| f.material == only } : own_faces(b)
        return if fs.empty?
        if m && m.texture
          zmin = zref(g, b)
          k = b.get_attribute(PREF, 'rot', 0).to_i % 4
          bad = 0
          fs.each do |f|
            begin
              map_world(f, m, tr, zmin, k)
              f.set_attribute(PREF, 'pm', m.name)
              f.set_attribute(PREF, 'pr', k)
            rescue StandardError => e
              bad += 1                                   # 이 면만 건너뛴다 (칠은 그대로 남는다)
              Entry.log("줄눈 맞추기: 면 하나 건너뜀 #{e.class}: #{e.message}") if bad == 1
            end
          end
        else                                             # 무늬 없는 색: 면에 넣어 둔 예전 무늬를 빼서 새 색이 그대로 보이게
          fs.each do |f|
            next unless f.get_attribute(PREF, 'pm')
            f.material = nil
            f.delete_attribute(PREF, 'pm')
          end
        end
      end

      # 타일 방향 90도 돌리기 (마감재 루비에서 Tab 을 누르면 부른다): 그 덩어리(벽 타일이면 벽 타일 전체)만 돈다.
      # 줄눈 기준은 그대로라 돌린 뒤에도 바닥에서 온장으로 시작한다. 돌린 방향은 덩어리에 적어 둬서 다시 칠해도 유지된다.
      def turn(model, g, b)
        return '타일 묶음이 아님' unless g && g.valid? && b && b.valid?
        m = b == g ? g.material : (b.material || g.material)
        only = nil
        unless m && m.texture
          # 묶음째가 아니라 안에 들어가서 면에 바로 칠한 경우: 그 덩어리 면에 가장 많이 칠해진 무늬를 돌린다
          tally = b.entities.grep(Sketchup::Face).map(&:material).compact.select(&:texture).tally
          m = tally.max_by { |_q, n| n }&.first
          only = m
        end
        return '무늬 있는 마감재가 아님' unless m && m.texture
        k = (b.get_attribute(PREF, 'rot', 0).to_i + 1) % 4
        @busy = true
        begin
          model.start_operation('타일 방향 돌리기', true)
          b.make_unique if b.is_a?(Sketchup::Group)
          b.set_attribute(PREF, 'rot', k)
          relay_faces(g, b, m, only)
          model.commit_operation
          Entry.log("타일 방향: #{b.name} #{k * 90}도")
          Sketchup.status_text = "#{b.name}: 타일 방향 #{k * 90}도. Tab = 90도 더 돌리기"
          nil
        rescue StandardError => e
          model.abort_operation
          Entry.log("타일 방향 돌리기 오류: #{e.class}: #{e.message}")
          "오류 #{e.message}"
        ensure
          @busy = false
        end
      end

      def relay(model, g, b)
        return unless g.valid? && b.valid?
        m = b.material
        return unless needs_remap?(b, m)
        @busy = true
        begin
          model.start_operation('타일 줄눈 맞추기', true, false, true)
          b.make_unique
          relay_faces(g, b, m)
          model.commit_operation
          Entry.log("줄눈 맞추기: #{b.name} #{m ? m.name : '색 없음'}")
        rescue StandardError => e
          model.abort_operation
          Entry.log("줄눈 맞추기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
        ensure
          @busy = false
        end
      end

      # 묶음을 칠하면 그 안의 전부(바닥 타일 · 벽 타일 · 젠다이 · 바로 든 면)가 한 번에 칠해지고, 줄눈도 같은 기준으로 맞는다
      def fix(model, list, _target = nil)
        list.each do |g|
          next unless g.valid?
          m = g.material
          unless m
            @seen[g] = m
            next
          end
          @busy = true
          begin
            model.start_operation('타일 칠하기', true, false, true)
            # 마감재 창에서 바닥 타일 · 벽 타일을 한 벌로 골라 두었으면: 바닥 타일에는 바닥 것, 나머지(벽 · 젠다이 · 파티션)에는 벽 것을 칠한다
            set = defined?(DabinFinish) && DabinFinish.respond_to?(:tile_set) ? DabinFinish.tile_set(m) : nil
            mfl = set ? (set[:floor] || m) : m
            mwl = set ? (set[:wall] || m) : m
            parts = g.entities.grep(Sketchup::Group)
            parts.each do |q|
              q.make_unique
              mq = floor_part?(q) ? mfl : mwl
              q.set_attribute(PREF, 'rot', floor_part?(q) ? 0 : set[:rot].to_i) if set
              q.material = mq
              relay_faces(g, q, mq)
              @seenb[q] = mq
            end
            g.set_attribute(PREF, 'rot', set[:rot].to_i) if set
            # 묶음에 바로 든 면: 무늬가 있으면 줄눈을 맞춰 넣고, 없는 색이면 그대로 면에 칠한다
            if mwl.texture
              relay_faces(g, g, mwl)
            else
              g.entities.grep(Sketchup::Face).each do |f|
                next unless f.material.nil? || f.get_attribute(PREF, 'pm')
                f.material = mwl
                f.set_attribute(PREF, 'pm', mwl.name)
              end
            end
            # 묶음 자체의 색은 비워 둔다: 그래야 같은 타일로 다시 눌러도(방향·바닥 타일만 바꿨을 때) 매번 새로 칠해진다
            g.material = nil
            model.commit_operation
            Entry.log(set ? "한 번에 칠하기: 바닥 #{mfl.name} · 벽 #{mwl.name} (#{set[:rot].to_i == 1 ? '세로' : '가로'}) — #{parts.map(&:name).join(' · ')}" : "한 번에 칠하기: #{parts.map(&:name).join(' · ')} 에 #{m.name}")
          rescue StandardError => e
            model.abort_operation
            Entry.log("한 번에 칠하기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
          ensure
            @busy = false
          end
          @seen[g] = g.material
        end
      end

      def boot
        unless @app
          @app = AObs.new
          Sketchup.add_observer(@app)
        end
        UI.start_timer(1.0, false) { attach(Sketchup.active_model) }
      end
    end
    PaintSplit.boot
  end
end
