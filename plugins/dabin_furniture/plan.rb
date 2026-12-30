# encoding: UTF-8
# 가구 · 도안 탭: 하부장·아일랜드 박스를 위에서 본 모양 그대로 띄우고, 선을 그어 네모 구역으로 나눈 뒤
#   구역마다 쓰임(장 · 의자 자리 · 막음)과 문 방향을 고른다. (1단계: 도안 화면까지. 구역대로 만들기는 다음 단계)
require 'json'

module DabinFurniture
  module Plan
    MM = 1.0 / 25.4 unless defined?(MM)

    # 점이 모양 안에 있는가 (위에서 본 좌표)
    def self.inside?(px, py, poly)
      c = false
      j = poly.size - 1
      poly.each_with_index do |a, i|
        b = poly[j]
        c = !c if ((a[1] > py) != (b[1] > py)) && px < (b[0] - a[0]) * (py - a[1]) / (b[1] - a[1]) + a[0]
        j = i
      end
      c
    end

    # 박스마다 나눠 둔 도안을 기억해 둔다 (스페이스로 나갔다가 같은 박스를 다시 눌러도 그대로 이어서 한다)
    def self.memo; @memo ||= {}; end

    # 한 장짜리 상판: 장마다의 상판 테두리(둥근 끝 포함) + 의자 자리·막음 네모를 이어 붙여 한 묶음으로 만든다.
    #   조각(테두리 · 구멍)을 상판에 적어 둔다 — 나중에 그 장을 고쳐 다시 만들면 그 조각만 바꿔 다시 한 장으로 만든다 (retop)
    def self.make_top(model, pieces, extras, tz, top_t, region, pbox = nil)
      tg = model.active_entities.add_group
      flat = lambda { |pts| pts.map { |x, y| Geom::Point3d.new(x, y, tz) } }
      # 조각끼리 변의 일부만 맞닿는 곳(깊이가 다른 장이 나란히 선 곳 등): 맞닿는 변에 상대 조각의 꼭짓점을 미리 끼워 넣어야 같은 선으로 합쳐져 이음선이 지워진다
      polys = pieces.map { |pc| pc['o'] } + extras
      vs = polys.flatten(1)
      tol2 = (0.05 * MM)**2
      cut = lambda do |poly|
        out = []
        poly.each_with_index do |pa, i|
          pb = poly[(i + 1) % poly.size]
          out << pa
          dx = pb[0] - pa[0]; dy = pb[1] - pa[1]; len2 = dx * dx + dy * dy
          next if len2 < 1.0e-12
          mids = vs.map do |q|
            t = ((q[0] - pa[0]) * dx + (q[1] - pa[1]) * dy) / len2
            next nil if t <= 1.0e-6 || t >= 1.0 - 1.0e-6
            ex = pa[0] + dx * t - q[0]; ey = pa[1] + dy * t - q[1]
            ex * ex + ey * ey < tol2 ? [t, q] : nil
          end.compact.sort_by(&:first)
          last = nil
          mids.each { |t, q| next if last && (t - last).abs < 1.0e-6; out << q; last = t }
        end
        out
      end
      polys.each { |pts| (tg.entities.add_face(flat.call(cut.call(pts))) rescue nil) }
      inner = tg.entities.grep(Sketchup::Edge).select { |e| e.faces.size == 2 }      # 조각끼리 맞닿은 선을 지워 한 장으로 합친다
      tg.entities.erase_entities(inner) unless inner.empty?
      pieces.each do |pc|
        (pc['h'] || []).each do |hp|
          hf = (tg.entities.add_face(flat.call(hp)) rescue nil)
          hf.erase! if hf && hf.valid?
        end
      end
      tg.entities.grep(Sketchup::Face).to_a.each do |tf|
        next unless tf.valid?
        tf.reverse! if tf.normal.z < 0
        tf.pushpull(top_t * MM)
      end
      flatv = tg.entities.grep(Sketchup::Edge).select { |e| (e.start.position.z - e.end.position.z).abs > 0.01 && e.faces.size == 2 && e.faces[0].normal.angle_between(e.faces[1].normal) < 0.001 }
      tg.entities.erase_entities(flatv) unless flatv.empty?      # (끼워 넣은 꼭짓점 때문에 옆면에 생긴 세로선은 지운다 — 같은 면 위의 선)
      # 둥근 모서리의 세로 줄눈은 부드럽게 (각진 모서리 선은 그대로 둔다)
      tg.entities.grep(Sketchup::Edge).each { |e| e.soft = e.smooth = true if (e.start.position.z - e.end.position.z).abs > 0.01 && e.faces.size == 2 && e.faces[0].normal.angle_between(e.faces[1].normal) < 0.6 }
      tg.name = '상판'
      tg.set_attribute('DabinFurniture', 'kind', 'ptop')
      tg.set_attribute('DabinFurniture', 'ptop', { 'pieces' => pieces, 'extras' => extras, 'tz' => tz, 'tt' => top_t, 'region' => region }.to_json)
      tg.set_attribute('DabinFurniture', 'pbox', pbox) if pbox          # 도안 (박스 자리 · 나눈 구역 · 구역마다 정한 구성) — 상판을 눌러 다시 열 때 쓴다
      tg
    end

    # 도안으로 만든 가구의 상판을 가리켰다: 만들 때의 도안(구역 · 문 방향 · 구역마다 정한 구성)을 그대로 다시 연다. 만들기를 누르면 예전 것을 지우고 새로 만든다
    def self.read_made(model, tg)
      pb = JSON.parse(tg.get_attribute('DabinFurniture', 'pbox').to_s)
      info = JSON.parse(tg.get_attribute('DabinFurniture', 'ptop').to_s)
      region = info['region']
      all = model.active_entities.grep(Sketchup::Group).select(&:valid?)
      ents = all.select do |g|
        next true if g.equal?(tg)
        k = g.get_attribute('DabinFurniture', 'kind').to_s
        next false unless %w[lower set pside].include?(k) || g.name == '막음'
        # 하부장 세트(코너에서 만난 장들을 한데 싼 것)는 묶음의 한가운데가 ㄱ자 · ㄷ자의 빈 곳에 떨어질 수 있으므로, 안에 든 장 하나하나의 자리로 본다.
        # (가운데만 보면 세트가 빠져서 지워지지 않고, 만들 때 그 세트가 풀리며 장이 한 벌 더 생겨 겹친다)
        pts = [g.bounds.center]
        if k == 'set'
          legs = begin
            JSON.parse(g.get_attribute('DabinFurniture', 'legs').to_s)
          rescue StandardError
            []
          end
          legs.each do |lg|
            next unless lg['t'].is_a?(Array) && lg['dim'].is_a?(Array)
            tw = g.transformation * Geom::Transformation.new(lg['t'])
            pts << tw.origin.offset(tw.xaxis.normalize, lg['dim'][0].to_f * MM / 2).offset(tw.yaxis.normalize.reverse, lg['dim'][2].to_f * MM / 2)
          end
        end
        pts.any? { |c| in_poly?(c.x.to_f, c.y.to_f, region) }
      end
      sids = ents.select { |g| g.get_attribute('DabinFurniture', 'kind').to_s == 'set' }.map { |g| g.get_attribute('DabinFurniture', 'sid') }.compact
      ents += all.select { |g| g.get_attribute('DabinFurniture', 'kind').to_s == 'top' && sids.include?(g.get_attribute('DabinFurniture', 'of')) } unless sids.empty?      # 그 세트에 딸린 상판도 함께
      { ents: ents, plan: { origin: Geom::Point3d.new(pb['o']), right: Geom::Vector3d.new(pb['r']), out: Geom::Vector3d.new(pb['u']), w: pb['w'].to_f },
        h: pb['h'].to_f, d: pb['d'].to_f, label: '도안 다시 열기 (만든 것 고치기)', poly2: pb['poly'], pedit: pb }
    rescue StandardError => e
      DabinFurniture.log("도안 다시 열기 오류: #{e.class}: #{e.message}")
      nil
    end

    def self.in_poly?(px, py, poly)
      c = false; j = poly.size - 1
      poly.each_with_index do |a, i|
        b = poly[j]
        c = !c if ((a[1] > py) != (b[1] > py)) && px < (b[0] - a[0]) * (py - a[1]) / (b[1] - a[1]) + a[0]
        j = i
      end
      c
    end

    # 옆판 잇기: 등을 맞댄 두 장이 같은 끝에서 만나면 EP 가 장마다 따로 서서 옆판이 둘로 갈라져 보인다.
    #   같은 면 · 같은 높이로 맞닿은 EP(둥근 EP 는 빼고)를 한 장짜리 옆판으로 바꾼다. 장을 고쳐 EP 가 다시 생겨도 다시 한 장으로 합친다
    # 같은 면에 나란히 선 장들의 걸레받이: 끝과 끝이 맞닿은 자리의 이음선을 숨겨 한 줄로 보이게 한다 (장은 깊이가 달라 따로지만 앞에서 보면 한 줄이므로)
    def self.join_kicks(model, region)
      tol = 0.6 * MM
      items = []
      model.active_entities.grep(Sketchup::Group).each do |g|
        next unless g.valid? && g.get_attribute('DabinFurniture', 'kind') == 'lower'
        c = g.bounds.center
        next unless in_poly?(c.x.to_f, c.y.to_f, region)
        g.entities.grep(Sketchup::Group).each do |q|
          next unless q.name.to_s =~ /걸레받이/
          bb = Geom::BoundingBox.new
          (0..7).each { |i| bb.add(q.bounds.corner(i).transform(g.transformation)) }
          items << [g, q, bb]
        end
      end
      items.combination(2) do |a, b|
        next if a[0].equal?(b[0])
        ba = a[2]; bb = b[2]
        next unless (ba.min.z - bb.min.z).abs < tol && (ba.max.z - bb.max.z).abs < tol
        [[0, 1], [1, 0]].each do |ax, ot|
          next unless (ba.min.to_a[ot] - bb.min.to_a[ot]).abs < tol && (ba.max.to_a[ot] - bb.max.to_a[ot]).abs < tol
          plane = if (ba.max.to_a[ax] - bb.min.to_a[ax]).abs < tol then ba.max.to_a[ax]
                  elsif (bb.max.to_a[ax] - ba.min.to_a[ax]).abs < tol then bb.max.to_a[ax]
                  end
          next unless plane
          [a, b].each do |g, q, _|
            q.make_unique if q.definition.count_instances > 1
            tr = g.transformation * q.transformation
            q.entities.grep(Sketchup::Edge).each do |e|
              e.hidden = true if (e.start.position.transform(tr).to_a[ax] - plane).abs < tol && (e.end.position.transform(tr).to_a[ax] - plane).abs < tol
            end
          end
        end
      end
    rescue StandardError => e
      DabinFurniture.log("걸레받이 잇기 오류: #{e.class}: #{e.message}")
    end

    def self.join_eps(model, region)
      ae = model.active_entities
      tol = 0.5 * MM
      items = []
      ae.grep(Sketchup::Group).each do |g|
        next unless g.valid?
        kind = g.get_attribute('DabinFurniture', 'kind')
        if kind == 'pside'
          items << { bb: g.bounds, ent: g, own: nil, mat: g.material, ly: g.layer }
        elsif %w[lower set].include?(kind.to_s)
          g.entities.grep(Sketchup::Group).each do |c|
            next unless c.name.to_s =~ /\A(EP\((왼쪽|오른쪽)\)|코너 EP\((왼쪽|오른쪽)\)|백판)\z/      # 한 면으로 이어지는 EP · 코너 EP · 백판은 한 장으로 (이음선이 남지 않게)
            bb = Geom::BoundingBox.new
            (0..7).each { |i| bb.add(c.bounds.corner(i).transform(g.transformation)) }
            items << { bb: bb, ent: c, own: g, mat: c.material || g.material, ly: g.layer }
          end
        end
      end
      items.select! { |q| c = q[:bb].center; in_poly?(c.x.to_f, c.y.to_f, region) }
      items.each do |q|
        b = q[:bb]
        q[:ax] = b.width < b.height ? 0 : 1                       # 얇은 쪽 (0 = x, 1 = y)
        q[:t] = q[:ax] == 0 ? [b.min.x, b.max.x] : [b.min.y, b.max.y]
        q[:l] = q[:ax] == 0 ? [b.min.y, b.max.y] : [b.min.x, b.max.x]
        q[:z] = [b.min.z, b.max.z]
      end
      same = lambda { |a, b| (a[0] - b[0]).abs < tol && (a[1] - b[1]).abs < tol }
      left = items.dup
      until left.empty?
        grp = [left.shift]
        loop do
          add = left.select { |q| grp.any? { |m| m[:ax] == q[:ax] && same.call(m[:t], q[:t]) && same.call(m[:z], q[:z]) && q[:l][0] < m[:l][1] + tol && q[:l][1] > m[:l][0] - tol } }
          break if add.empty?
          grp.concat(add); left -= add
        end
        next if grp.size < 2 || grp.none? { |q| q[:own] }
        t = grp.first[:t]; z = grp.first[:z]; l0 = grp.map { |q| q[:l][0] }.min; l1 = grp.map { |q| q[:l][1] }.max
        mat = grp.map { |q| q[:mat] }.compact.find(&:valid?); ly = grp.first[:ly]
        grp.each { |q| q[:ent].erase! if q[:ent].valid? }
        ng = ae.add_group
        pts = grp.first[:ax] == 0 ? [[t[0], l0], [t[1], l0], [t[1], l1], [t[0], l1]] : [[l0, t[0]], [l1, t[0]], [l1, t[1]], [l0, t[1]]]
        f = ng.entities.add_face(pts.map { |x, y| Geom::Point3d.new(x, y, z[0]) })
        f.reverse! if f.normal.z < 0
        f.pushpull(z[1] - z[0])
        ng.name = 'EP (옆판)'
        ng.material = mat if mat
        ng.layer = ly if ly && ly.valid?
        ng.set_attribute('DabinFurniture', 'kind', 'pside')
      end
    rescue StandardError => e
      DabinFurniture.log("도안 옆판 잇기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
    end

    # 도안으로 만든 장을 클릭해서 고치면 그 장에 상판이 따로 다시 생긴다 → 그 상판을 한 장짜리 상판의 조각으로 바꿔 넣고 다시 한 장으로 만든다
    def self.retop(model)
      ae = model.active_entities
      ae.grep(Sketchup::Group).select { |g| g.valid? && g.get_attribute('DabinFurniture', 'kind') == 'ptop' }.each do |tg|
        info = (JSON.parse(tg.get_attribute('DabinFurniture', 'ptop').to_s) rescue nil)
        next unless info.is_a?(Hash) && info['region'].is_a?(Array)
        pieces = info['pieces'] || []; changed = false
        ae.grep(Sketchup::Group).each do |g|
          next unless g.valid? && g.get_attribute('DabinFurniture', 'kind') == 'lower'
          g.entities.grep(Sketchup::Group).select { |q| q.name == '상판' }.each do |tp|
            tr = g.transformation * tp.transformation
            f = tp.entities.grep(Sketchup::Face).select { |x| x.normal.z.abs > 0.99 }.first
            next unless f
            o = f.outer_loop.vertices.map { |v| q = v.position.transform(tr); [q.x.to_f, q.y.to_f] }
            zz = f.vertices.first.position.transform(tr).z.to_f
            next if (zz - info['tz'].to_f).abs > (info['tt'].to_f + 2.0) * MM
            xs = o.map(&:first); ys = o.map(&:last)
            next unless in_poly?((xs.min + xs.max) / 2.0, (ys.min + ys.max) / 2.0, info['region'])
            hs = f.loops.reject(&:outer?).map { |lp| lp.vertices.map { |v| q = v.position.transform(tr); [q.x.to_f, q.y.to_f] } }
            pieces = pieces.reject do |pc|            # 그 자리에 있던 예전 조각은 뺀다
              px = pc['o'].map(&:first); py = pc['o'].map(&:last); cx = (px.min + px.max) / 2.0; cy = (py.min + py.max) / 2.0
              (cx > xs.min && cx < xs.max && cy > ys.min && cy < ys.max) || in_poly?((xs.min + xs.max) / 2.0, (ys.min + ys.max) / 2.0, pc['o'])
            end
            pieces << { 'o' => o, 'h' => hs }
            tp.erase!
            changed = true
          end
        end
        next unless changed
        mat = tg.material; ly = tg.layer
        pbox = tg.get_attribute('DabinFurniture', 'pbox')
        tg.erase!
        ng = make_top(model, pieces, info['extras'] || [], info['tz'].to_f, info['tt'].to_f, info['region'], pbox)
        ng.material = mat if mat && mat.valid?
        ng.layer = ly if ly && ly.valid?
        join_eps(model, info['region'])            # 고친 장에 다시 생긴 EP 도 한 장짜리 옆판에 합친다
      end
    rescue StandardError => e
      DabinFurniture.log("도안 상판 다시 만들기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
    end

    class Tool
      def initialize(box)
        @box = box
        @zones = nil
        @cfgs = {}          # 구역마다 정해 둔 하부장 설정 (열쇠 = 구역 자리 + 문 방향)
        o = box[:plan][:origin]
        @sig = "#{[o.x, o.y, o.z].map { |v| (v / MM).round }.join(',')}|#{box[:poly2].flatten.map(&:round).join(',')}"
        old = Plan.memo[@sig]
        if old
          @zones = old[:zones]; @walls = old[:walls]; @cfgs = old[:cfgs] || {}; @all = old[:all]
        elsif (pb = box[:pedit]).is_a?(Hash)        # 만든 가구의 상판을 눌러 다시 열었다: 만들 때의 도안 그대로
          @zones = (pb['zones'] || []).map { |z| { x0: z['x0'].to_f, y0: z['y0'].to_f, x1: z['x1'].to_f, y1: z['y1'].to_f, kind: z['kind'].to_s, front: z['front'].to_s, panels: (z['panels'] || []) } }
          @walls = pb['walls'].map { |q| q ? true : false } if pb['walls'].is_a?(Array) && pb['walls'].size == box[:poly2].size
          @cfgs = pb['cfgs'].is_a?(Hash) ? pb['cfgs'] : {}
          @all = pb['all']
        end
      end

      def awake?; @awake ? true : false; end
      def done?; @done ? true : false; end
      def box_valid?; @box[:ents].all?(&:valid?); end

      # 설정창을 만졌는데 도구가 꺼져 있으면(스페이스로 나간 뒤) 같은 박스로 다시 켠다
      def wake
        return if @awake || @done || !box_valid?
        Sketchup.active_model.select_tool(self)
      end

      def plan; @box[:plan]; end
      def poly; @box[:poly2]; end

      def world(x, y, z)
        pl = plan
        q = pl[:origin]
        q = q.offset(pl[:right], x * MM) if x.abs > 1.0e-6
        q = q.offset(pl[:out], y * MM) if y.abs > 1.0e-6
        q = q.offset(Z_AXIS, z * MM) if z.abs > 1.0e-6
        q
      end

      # 변마다 벽에 닿아 있는가: 변의 1/4 · 가운데 · 3/4 자리(박스 중간 높이)에서 바깥으로 쏘아 60 안에 다른 것이 있으면 벽
      def sense_walls
        model = Sketchup.active_model
        own = @box[:ents]
        pl = plan
        n = poly.size
        (0...n).map do |i|
          a = poly[i]; b = poly[(i + 1) % n]
          dx = b[0] - a[0]; dy = b[1] - a[1]
          len = Math.hypot(dx, dy)
          next false if len < 1.0
          nx = dy / len; ny = -dx / len
          mx = (a[0] + b[0]) / 2.0; my = (a[1] + b[1]) / 2.0
          nx, ny = -nx, -ny if Plan.inside?(mx + nx * 5.0, my + ny * 5.0, poly)
          dir = Geom::Vector3d.new(pl[:right].x * nx + pl[:out].x * ny, pl[:right].y * nx + pl[:out].y * ny, 0)
          hits = [0.25, 0.5, 0.75].count do |t|
            p0 = world(a[0] + dx * t + nx * 3.0, a[1] + dy * t + ny * 3.0, @box[:h] / 2.0)
            r = model.raytest([p0, dir])
            r && p0.distance(r[0]).to_f < 60.0 * MM && !(r[1] || []).any? { |e| e.is_a?(Sketchup::Image) || own.include?(e) }
          end
          hits >= 2
        end
      rescue StandardError => e
        DabinFurniture.log("도안: 벽 읽기 오류: #{e.class}: #{e.message}")
        poly.map { false }
      end

      def state
        { poly: poly, walls: @walls, all: @all || [], w: plan[:w].round, d: @box[:d].round, h: @box[:h].round, round: Panel.round_state }
      end

      def store(json)
        v = JSON.parse(json.to_s)
        @walls = v['walls'].map { |q| q ? true : false } if v['walls'].is_a?(Array) && v['walls'].size == poly.size
        if v['zones'].is_a?(Array)
          @zones = v['zones'].select { |z| z.is_a?(Hash) }.map do |z|
            { x0: z['x0'].to_f, y0: z['y0'].to_f, x1: z['x1'].to_f, y1: z['y1'].to_f,
              kind: (%w[cab seat fill].include?(z['kind'].to_s) ? z['kind'].to_s : 'raw'), front: (%w[n e s w].include?(z['front'].to_s) ? z['front'].to_s : ''),
              panels: (z['panels'].is_a?(Array) ? z['panels'].map(&:to_s) & %w[n e s w] : []) }      # raw = 아직 네모로 안 나눈 곳 (만들지 않는다) · panels = 의자 자리의 옆판을 세울 변
          end
          @all = v['all'] if v['all'].is_a?(Array)          # 창에 다시 띄울 때 쓰는 그대로의 모양 (안 나눈 곳 포함)
          if @zkey && @zones.none? { |q| q[:kind] == 'cab' && zkey(q) == @zkey }      # 보고 있던 구역이 나뉘거나 바뀌었다
            @zkey = nil; @ztool = nil
          end
        end
        Plan.memo[@sig] = { zones: @zones, walls: @walls, cfgs: @cfgs, all: @all }
        Plan.memo.shift while Plan.memo.size > 20
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def activate
        @view = Sketchup.active_model.active_view
        again = @walls && Panel.mine?(self)        # 스페이스로 나갔다가 창을 만져 다시 켜진 것: 창은 그대로 둔다
        @walls ||= sense_walls
        @awake = true
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.show(self) unless again
        help
        @view.invalidate
        DabinFurniture.log("도안: 박스 #{plan[:w].round}×#{@box[:h].round}×#{@box[:d].round} · 꼭짓점 #{poly.size} · 벽 #{@walls.count(true)}변")
      rescue StandardError => e
        DabinFurniture.log("도안 도구 켜기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
      end

      def deactivate(view)
        @awake = false
        if @done || !box_valid? || DabinFurniture::Hub.mode != 'plan'
          @done = true
          Panel.drop(self)
          if DabinFurniture::Hub.mode == 'plan'
            Sketchup.write_default(DabinFurniture::DICT, 'hub_tab', DabinFurniture::Hub.plan_home)      # 도안이 끝나면 열어 준 탭(하부장·아일랜드)으로 돌아간다
            DabinFurniture::Hub.idle_page          # 창은 그대로 두고 기다리는 화면으로만 바꾼다 (닫았다 다시 띄우면 깜빡인다)
          else
            Panel.close
          end
        end
        # (만들기·취소가 아니라 스페이스 등으로 나간 것이면 도안 창과 나눠 둔 것을 그대로 둔다 — 창을 만지면 다시 켜진다)
        Panel.select_mode unless @done              # 스페이스: 나누기를 끄고 구역(번호)을 고르는 상태로
        DabinFurniture::Hub.leave(self)
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def help
        Sketchup.status_text = '도안: 설정창에서 구역을 나누고 쓰임을 고르세요. 박스 윗면에 나눈 모양이 같이 보입니다. | 스페이스 = 선택 도구'
      end

      def onSetCursor
        @@cursor ||= begin
          ic = File.join(File.dirname(__FILE__), 'cursor.png')
          File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
        end
        UI.set_cursor(@@cursor) if @@cursor
      end

      # Ctrl+Z: 모델 되돌리기 대신 도안에서 한 단계 뒤로 (선 긋기 · 쓰임 · 문 방향)
      def onKeyDown(key, _repeat, flags, _view)
        if key == 90 && (flags & COPY_MODIFIER_MASK) != 0
          Panel.undo
          return true
        end
        false
      end

      def onCancel(reason, _view)
        finish(true) if reason == 0          # Esc: 박스 고르기로 돌아간다 (나눠 둔 도안은 기억해 둔다). 되돌리기 신호 등은 무시한다
      end

      def closed
        finish(true, false) unless @done     # 창을 X 로 닫았다: 기다리는 화면을 다시 띄우지 않는다
      end

      def cancel
        finish
      end

      def zkey(q); [q[:x0], q[:y0], q[:x1], q[:y1]].map { |v| v.round(1) }.join(',') + ",#{q[:front]}"; end

      # 지금 보고 있는 구역의 설정을 적어 둔다 (하부장 설정값은 한 벌뿐이라, 다른 구역으로 넘어가기 전에 꼭 적어 둔다)
      def zkey_now; @zkey; end

      def keep_zone
        return unless @ztool && @zkey
        @cfgs[@zkey] = JSON.parse(DabinFurniture::Lower.cfg_of(@ztool.opts).to_json)
        Plan.memo[@sig] = { zones: @zones, walls: @walls, cfgs: @cfgs, all: @all }
      rescue StandardError => e
        DabinFurniture.log("도안: 구역 설정 적기 오류: #{e.class}: #{e.message}")
      end

      # 구역 번호를 눌렀다: 그 구역을 하부장 한 줄로 보고, 전과 같은 설정 화면(문 쪽 그림 · 칸 · 싱크볼 · 기기 · 마감)을 띄운다
      def pick_zone(i)
        if i.to_i < 0                           # 장이 아닌 구역을 눌렀다: 보던 장의 설정을 적어 두고 그 화면(미리보기)을 내린다
          keep_zone
          @ztool = nil; @zkey = nil
          (@view || Sketchup.active_model.active_view).invalidate
          return
        end
        q = (@zones || [])[i.to_i]
        return unless q && q[:kind] == 'cab' && %w[n s e w].include?(q[:front])
        lw = DabinFurniture::Lower
        keep_zone
        zp, zd, ls, rs = zone_plan(q)
        key = zkey(q)
        if @cfgs[key]
          lw.load_cfg(@cfgs[key])
        else                                   # 처음 여는 구역: 문장으로 자동 · 바깥으로 열린 끝에만 EP · 싱크볼 없음
          lw.save_mods(auto_mods_for(q))
          Sketchup.write_default(DICT, 'lower_ep_l', open_side?(q, ls) || seat_side?(q, ls) ? 1 : 0)
          Sketchup.write_default(DICT, 'lower_ep_r', open_side?(q, rs) || seat_side?(q, rs) ? 1 : 0)
          Sketchup.write_default(DICT, 'lower_sink', 'none')
        end
        rv = @cfgs[key].is_a?(Hash) && @cfgs[key]['rear'].is_a?(Hash) ? @cfgs[key]['rear'] : {}      # 모양(뒤 막음 · 의자 자리 · 수납장): 그 구역에 정해 둔 것, 처음이면 뒤 막음
        Sketchup.write_default(DICT, 'lower_rear', rv['seat'].to_s == 'back' ? 'back' : 'none')
        Sketchup.write_default(DICT, 'lower_cz', %w[door robo].include?(rv['cz'].to_s) ? rv['cz'].to_s : 'none')
        Sketchup.write_default(DICT, 'lower_rear_d', rv['sd'].to_f) if rv['sd'].to_f >= 150.0
        Sketchup.write_default(DICT, 'lower_rw', rv['rw'].to_f) if rv.key?('rw')
        @zkey = key
        @zsink = lw.mods.any? { |m| (m[:t] || m['t']).to_s == 'sink' }
        @ztool = lw::Tool.new({ ents: @box[:ents], plan: zp, h: @box[:h], d: zd })
        Panel.zone(@ztool)
        keep_zone
        (@view || Sketchup.active_model.active_view).invalidate
      rescue StandardError => e
        DabinFurniture.log("도안: 구역 열기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        Panel.note("이 구역의 설정을 열지 못했습니다: #{e.message}")
      end

      # 싱크볼장을 넣었는데 싱크볼이 '없음'이면, 그 칸 폭과 상판 깊이에 들어가는 싱크볼 가운데 가장 큰 것을 알아서 고른다 (상판도 그대로 뚫린다).
      #   싱크볼장을 처음 넣는 순간에만 한다 — 그 뒤에 '없음'으로 바꾸면 그대로 둔다
      def auto_sink
        lw = DabinFurniture::Lower
        res = @ztool.result
        m = (res[:mods] || []).find { |q| q[:t] == 'sink' }
        had = @zsink
        @zsink = m ? true : false
        return unless m && !had && lw.sink.nil?
        mw = m[:x1] - m[:x0]; dd = @ztool.instance_variable_get(:@box)[:d].to_f
        fit = lw.sink_list.map { |q| lw.sink_by(q[:id]) }.compact.select { |b| b[:w] + 36.0 <= mw + 0.5 && dd - 75.0 - b[:d] >= 40.0 }
        pick = fit.max_by { |b| b[:w] }
        Sketchup.write_default(DICT, lw.pk('lower_sink'), pick[:id]) if pick
      rescue StandardError => e
        DabinFurniture.log("도안: 싱크볼 알아서 고르기 오류: #{e.class}: #{e.message}")
      end

      # 코너 조각 합치기: ㄱ자 안쪽 코너에 따로 떨어진 네모 구역은 혼자 서는 장이 아니라 긴 쪽 장의 코너(멍장) 자리다.
      #   두 장의 문 쪽이 그 조각에서 직각으로 만나면, 조각을 긴 쪽 장에 붙인다 → 하부장 코너 규칙(멍장 + 맞닿는 쪽 휠라)이 그대로 적용된다
      # 번호를 눌러 문장이 아닌 구성(로봇청소기장 · 싱크볼장 · 서랍장 등)을 정해 둔 구역인가
      def own_cfg?(q)
        cfg = @cfgs[zkey(q)]
        cfg.is_a?(Hash) && (cfg['mods'] || []).any? { |m| m['t'].to_s != 'door' } ? true : false
      end

      # 안 연 구역의 칸 나누기. 같은 면에 나란히 붙은 구역들(문 방향이 같고 문 쪽 선이 한 줄 — 깊이만 다른 장)은
      #   한 줄로 보이므로, 구역마다 따로 나누지 않고 문짝 폭이 서로 같아지도록 문 수를 함께 정한다 (2짝 칸들 + 홀수면 1짝 칸 하나).
      def auto_mods_for(q, zs = @zones || [])
        lw = DabinFurniture::Lower
        hz = %w[n s].include?(q[:front])
        len = lambda { |z| hz ? z[:x1] - z[:x0] : z[:y1] - z[:y0] }
        a0 = lambda { |z| hz ? z[:x0] : z[:y0] }; a1 = lambda { |z| hz ? z[:x1] : z[:y1] }
        line = lambda { |z| { 's' => z[:y1], 'n' => z[:y0], 'e' => z[:x1], 'w' => z[:x0] }[z[:front]] }
        mates = zs.select { |z| z[:kind] == 'cab' && z[:front] == q[:front] && !z[:cz] && (line.call(z) - line.call(q)).abs < 0.6 }
        grp = [q]
        loop do
          add = mates.find { |z| grp.none? { |g| g.equal?(z) || (a0.call(g) - a0.call(z)).abs < 0.6 } && grp.any? { |g| (a1.call(g) - a0.call(z)).abs < 0.6 || (a1.call(z) - a0.call(g)).abs < 0.6 } }
          break unless add
          grp << add
        end
        return lw.auto_mods(len.call(q)) if grp.size < 2 || q[:cz]
        total = grp.sum { |z| len.call(z) }
        best = nil
        ((total / 520.0).ceil..[(total / 330.0).floor, 1].max).each do |nd|
          t = total / nd
          ks = grp.map { |z| [(len.call(z) / t).round, 1].max }
          ws = grp.each_with_index.map { |z, i| len.call(z) / ks[i] }
          sc = [(ws.max - ws.min), ((ws.sum / ws.size) - 430.0).abs * 0.05]
          best = [sc, ks] if best.nil? || (sc <=> best[0]) < 0
        end
        return lw.auto_mods(len.call(q)) unless best
        k = best[1][0]
        mods = Array.new(k / 2) { { t: 'door', w: 0.0, n: 3, dn: 2 } }
        mods << { t: 'door', w: 0.0, n: 3, dn: 1 } if k.odd?
        mods.first(12)
      end

      # 두 구역이 그 변에서 맞닿아 있는가 (b 가 a 의 side 쪽에 붙어 있고, 맞닿은 길이가 50 넘게)
      def touches?(a, b, side)
        case side
        when 'n' then (b[:y1] - a[:y0]).abs < 0.6 && [a[:x1], b[:x1]].min - [a[:x0], b[:x0]].max > 50.0
        when 's' then (b[:y0] - a[:y1]).abs < 0.6 && [a[:x1], b[:x1]].min - [a[:x0], b[:x0]].max > 50.0
        when 'w' then (b[:x1] - a[:x0]).abs < 0.6 && [a[:y1], b[:y1]].min - [a[:y0], b[:y0]].max > 50.0
        when 'e' then (b[:x0] - a[:x1]).abs < 0.6 && [a[:y1], b[:y1]].min - [a[:y0], b[:y0]].max > 50.0
        else false
        end
      end

      # 안쪽 모서리에서 끝나는 끝인가: 그 끝 옆이 따로 짜는 코너 조각(로봇청소기장 등)이고, 그 조각 앞으로 직각인 장이 이쪽 문 앞을 보고 서 있다.
      #   이런 끝은 옆에 코너를 받아 줄 장이 없어서 휠라가 서지 않는다 → 문 · 서랍 사이 틈과 걸레받이 자리로 통 속이 들여다보인다. 그 끝을 EP 로 막는다.
      def corner_end?(q, side, zs)
        opp = { 'n' => 's', 's' => 'n', 'e' => 'w', 'w' => 'e' }[side]
        zs.any? do |c|
          next false unless !c.equal?(q) && c[:kind] == 'cab' && touches?(q, c, side)
          zs.any? { |z| z[:kind] == 'cab' && !z.equal?(q) && !z.equal?(c) && z[:front] == opp && touches?(c, z, q[:front]) }
        end
      end

      def join_corners(zs)
        zs = zs.map(&:dup)
        eq = lambda { |a, b| (a - b).abs < 0.6 }
        dir = lambda do |c, o|                       # c 에서 볼 때 o 가 붙어 있는 쪽 (한 변을 통째로 맞대고 있을 때만)
          if eq.call(c[:x0], o[:x0]) && eq.call(c[:x1], o[:x1])
            next 'n' if eq.call(o[:y1], c[:y0])
            next 's' if eq.call(o[:y0], c[:y1])
          end
          if eq.call(c[:y0], o[:y0]) && eq.call(c[:y1], o[:y1])
            next 'w' if eq.call(o[:x1], c[:x0])
            next 'e' if eq.call(o[:x0], c[:x1])
          end
          nil
        end
        loop do
          hit = nil
          zs.each do |c|
            # 코너 조각이 '막음'일 때도 같다: 두 장의 문 쪽이 만나는 안쪽 코너면 긴 쪽 장에 붙여 멍장(막힌 코너)으로 만든다.
            #   그래야 안쪽 모서리가 보통의 ㄱ자 하부장처럼 휠라 두 장으로 마감된다 (덩어리로만 막으면 문과 문이 모서리에서 그냥 맞닿는다)
            next unless %w[cab fill].include?(c[:kind])
            next if own_cfg?(c)                      # 코너 조각에 직접 정해 둔 구성(로봇청소기장 등)이 있으면 옆 장에 붙이지 않고 그대로 따로 짠다
            nb = zs.select { |o| !o.equal?(c) && o[:kind] == 'cab' }.map { |o| [o, dir.call(c, o)] }.select { |_o, d| d }
            nb.combination(2).each do |(a, da), (b, db)|
              next unless %w[n s].include?(da) != %w[n s].include?(db)      # 서로 직각인 두 이웃
              next unless a[:front] == db && b[:front] == da                # 두 장의 문 쪽이 이 조각에서 만난다
              la = [a[:x1] - a[:x0], a[:y1] - a[:y0]].max; lb = [b[:x1] - b[:x0], b[:y1] - b[:y0]].max
              opp = { 'n' => 's', 's' => 'n', 'e' => 'w', 'w' => 'e' }[c[:front]]
              # 코너 조각의 문 방향(도안의 화살표)이 곧 코너장이 열리는 쪽이다: 그 반대쪽을 보는 장에 붙이고, 그 장의 코너 자리를 뒤에서 여는 문장으로 만든다
              tgt = a[:front] == opp ? a : (b[:front] == opp ? b : nil)
              hit = tgt ? [c, tgt, (tgt.equal?(a) ? da : db)] : [c, (la >= lb ? a : b), nil]
              break
            end
            break if hit
          end
          break unless hit
          c, a, cdir = hit
          a[:cz] = { 'n' => 's', 's' => 'n', 'e' => 'w', 'w' => 'e' }[cdir] if cdir      # 이 장에서 볼 때 코너 조각이 붙은 쪽
          if cdir && (cc = @cfgs[zkey(c)]).is_a?(Hash)      # 코너 조각을 열어 그 바깥 끝의 EP 를 직접 정해 두었으면 그대로 따른다 (벽으로 표시한 변이라도 EP 를 켰으면 세운다)
            zc = zone_plan(c)
            v = a[:cz] == zc[2] ? cc['ep_l'] : (a[:cz] == zc[3] ? cc['ep_r'] : nil)
            a[:czep] = (v.to_i == 1) unless v.nil?
          end
          key = zkey(a)
          a[:x0] = [a[:x0], c[:x0]].min; a[:y0] = [a[:y0], c[:y0]].min; a[:x1] = [a[:x1], c[:x1]].max; a[:y1] = [a[:y1], c[:y1]].max
          @cfgs[zkey(a)] = @cfgs[key] if @cfgs[key]            # 그 장에 정해 둔 구성은 그대로 가져간다
          zs.delete_if { |q| q.equal?(c) }
        end
        zs
      end

      # 끝 라운드 버튼 (왼쪽 · 오른쪽 · 반지름): 보고 있는 구역에 바로 적용한다
      def round_set(t)
        if t =~ /\Arnd:([lr])\z/
          Sketchup.write_default(DICT, "round_#{$1}", DabinFurniture.round?($1) ? 0 : 1)
        elsif t =~ /\Arad:(\d+)\z/
          Sketchup.write_default(DICT, 'round_rad', $1.to_f) if DabinFurniture::ROUND_RADS.include?($1.to_f)
        end
        keep_zone
        @ztool ? Panel.zone_state(@ztool) : nil
        (@view || Sketchup.active_model.active_view).invalidate
      rescue StandardError => e
        DabinFurniture.log("도안: 끝 라운드 바꾸기 오류: #{e.class}: #{e.message}")
      end

      # 구역 설정 화면에서 값이 바뀌었다
      def zone_changed(json)
        return unless @ztool
        DabinFurniture::Lower::Panel.store(json)
        auto_sink
        keep_zone
        Panel.zone_state(@ztool)
        (@view || Sketchup.active_model.active_view).invalidate
      rescue StandardError => e
        DabinFurniture.log("도안: 구역 설정 바꾸기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end

      # 구역의 한 변이 바깥으로 열려 있는가 (벽도 아니고 옆 구역도 아닌가): 그 변이 모양 테두리의 '열림' 변 위에 통째로 놓여 있으면 참
      def open_side?(q, side)
        g = { 'n' => [q[:x0], q[:y0], q[:x1], q[:y0]], 's' => [q[:x0], q[:y1], q[:x1], q[:y1]], 'w' => [q[:x0], q[:y0], q[:x0], q[:y1]], 'e' => [q[:x1], q[:y0], q[:x1], q[:y1]] }[side]
        hz = (g[1] - g[3]).abs < 0.5
        len = hz ? g[2] - g[0] : g[3] - g[1]
        open = 0.0
        n = poly.size
        n.times do |i|
          a = poly[i]; b = poly[(i + 1) % n]
          next if ((a[1] - b[1]).abs < 0.5) != hz || @walls[i]
          if hz
            next unless (a[1] - g[1]).abs < 0.5
            lo = [[a[0], b[0]].min, g[0]].max; hi = [[a[0], b[0]].max, g[2]].min
          else
            next unless (a[0] - g[0]).abs < 0.5
            lo = [[a[1], b[1]].min, g[1]].max; hi = [[a[1], b[1]].max, g[3]].min
          end
          open += hi - lo if hi - lo > 0.5
        end
        open >= len - 1.0
      end

      # 구역 하나를 하부장 한 줄로 볼 때의 자리: [plan(뒤 왼쪽 구석 · 가로 방향 · 앞 방향 · 가로), 깊이, 왼쪽 끝 변, 오른쪽 끝 변]
      def zone_plan(q)
        pl = plan
        w = q[:x1] - q[:x0]; d = q[:y1] - q[:y0]
        case q[:front]
        when 's' then [{ origin: world(q[:x0], q[:y0], 0), right: pl[:right], out: pl[:out], w: w }, d, 'w', 'e']
        when 'n' then [{ origin: world(q[:x1], q[:y1], 0), right: pl[:right].reverse, out: pl[:out].reverse, w: w }, d, 'e', 'w']
        when 'e' then [{ origin: world(q[:x0], q[:y1], 0), right: pl[:out].reverse, out: pl[:right], w: d }, w, 's', 'n']
        when 'w' then [{ origin: world(q[:x1], q[:y0], 0), right: pl[:out], out: pl[:right].reverse, w: d }, w, 'n', 's']
        end
      end

      # 그 변 너머가 의자 자리인가 (변의 절반 넘게 맞닿아 있을 때) — 의자 자리 쪽으로 드러나는 장 끝은 트인 끝처럼 EP 로 마감한다
      def seat_side?(q, side, zs = @zones || [])
        zs.any? do |s|
          next false unless s[:kind] == 'seat'
          case side
          when 'n' then (s[:y1] - q[:y0]).abs < 0.6 && [s[:x1], q[:x1]].min - [s[:x0], q[:x0]].max > (q[:x1] - q[:x0]) / 2.0
          when 's' then (s[:y0] - q[:y1]).abs < 0.6 && [s[:x1], q[:x1]].min - [s[:x0], q[:x0]].max > (q[:x1] - q[:x0]) / 2.0
          when 'w' then (s[:x1] - q[:x0]).abs < 0.6 && [s[:y1], q[:y1]].min - [s[:y0], q[:y0]].max > (q[:y1] - q[:y0]) / 2.0
          when 'e' then (s[:x0] - q[:x1]).abs < 0.6 && [s[:y1], q[:y1]].min - [s[:y0], q[:y0]].max > (q[:y1] - q[:y0]) / 2.0
          end
        end
      end

      # 의자 자리 마감: ① 의자 자리와 등을 맞댄 장의 등(통 뒷판이 보이는 곳)을 판으로 가린다 ② 고른 변에 옆판을 바닥까지 세운다. (판 두께 18 · 의자 자리 안쪽에 선다)
      def seat_panels(model, zs, zt, mat)
        et = 18.0
        mk = lambda do |x0, y0, x1, y1, name|
          next if x1 - x0 < 1.0 || y1 - y0 < 1.0
          g = slab(model, { x0: x0, y0: y0, x1: x1, y1: y1 }, 0.0, zt, name, mat)
          g.set_attribute('DabinFurniture', 'kind', 'pside')
        end
        zs.select { |s| s[:kind] == 'seat' }.each do |s|
          # 가림판(백판)은 옆판이 서는 변에서는 옆판 안쪽까지만 간다 — 끝까지 가면 옆판과 같은 자리에 겹쳐서, 옆에서 볼 때 가림판 마구리가 세로 띠로 드러난다
          pn = s[:panels] || []
          bx0 = s[:x0] + (pn.include?('w') ? et : 0.0); bx1 = s[:x1] - (pn.include?('e') ? et : 0.0)
          by0 = s[:y0] + (pn.include?('n') ? et : 0.0); by1 = s[:y1] - (pn.include?('s') ? et : 0.0)
          zs.select { |c| c[:kind] == 'cab' && !c[:backon] }.each do |c|
            case c[:front]                          # 장의 등 = 문 반대쪽
            when 'n' then mk.call([bx0, c[:x0]].max, s[:y0], [bx1, c[:x1]].min, s[:y0] + et, '백판 (의자 자리)') if (c[:y1] - s[:y0]).abs < 0.6
            when 's' then mk.call([bx0, c[:x0]].max, s[:y1] - et, [bx1, c[:x1]].min, s[:y1], '백판 (의자 자리)') if (c[:y0] - s[:y1]).abs < 0.6
            when 'w' then mk.call(s[:x0], [by0, c[:y0]].max, s[:x0] + et, [by1, c[:y1]].min, '백판 (의자 자리)') if (c[:x1] - s[:x0]).abs < 0.6
            when 'e' then mk.call(s[:x1] - et, [by0, c[:y0]].max, s[:x1], [by1, c[:y1]].min, '백판 (의자 자리)') if (c[:x0] - s[:x1]).abs < 0.6
            end
          end
          # 의자 자리와 맞닿은 막음도 그 면이 그대로 드러나면 안 된다 → 장의 등처럼 판으로 가린다
          zs.select { |c| c[:kind] == 'fill' }.each do |c|
            mk.call([bx0, c[:x0]].max, s[:y0], [bx1, c[:x1]].min, s[:y0] + et, '백판 (의자 자리)') if (c[:y1] - s[:y0]).abs < 0.6
            mk.call([bx0, c[:x0]].max, s[:y1] - et, [bx1, c[:x1]].min, s[:y1], '백판 (의자 자리)') if (c[:y0] - s[:y1]).abs < 0.6
            mk.call(s[:x0], [by0, c[:y0]].max, s[:x0] + et, [by1, c[:y1]].min, '백판 (의자 자리)') if (c[:x1] - s[:x0]).abs < 0.6
            mk.call(s[:x1] - et, [by0, c[:y0]].max, s[:x1], [by1, c[:y1]].min, '백판 (의자 자리)') if (c[:x0] - s[:x1]).abs < 0.6
          end
          (s[:panels] || []).each do |sd|
            case sd
            when 'n' then mk.call(s[:x0], s[:y0], s[:x1], s[:y0] + et, '옆판 (의자 자리)')
            when 's' then mk.call(s[:x0], s[:y1] - et, s[:x1], s[:y1], '옆판 (의자 자리)')
            when 'w' then mk.call(s[:x0], s[:y0], s[:x0] + et, s[:y1], '옆판 (의자 자리)')
            when 'e' then mk.call(s[:x1] - et, s[:y0], s[:x1], s[:y1], '옆판 (의자 자리)')
            end
          end
        end
      end

      # 막음: 속을 채운 덩어리. 바깥으로 열린 변은 덩어리가 그대로 드러나지 않게 옆판(두께 18)으로 마감하고, 덩어리는 그만큼 줄인다.
      #   옆판은 옆 장의 EP · 의자 자리 옆판과 같은 면에 서므로 '옆판 잇기'에서 한 장으로 합쳐진다
      def fill_blocks(model, zs, zt, mat)
        et = 18.0
        zs.select { |q| q[:kind] == 'fill' }.each do |q|
          r = { x0: q[:x0], y0: q[:y0], x1: q[:x1], y1: q[:y1] }
          pan = lambda do |x0, y0, x1, y1|
            next if x1 - x0 < 1.0 || y1 - y0 < 1.0
            g = slab(model, { x0: x0, y0: y0, x1: x1, y1: y1 }, 0.0, zt, 'EP (막음)', mat)
            g.set_attribute('DabinFurniture', 'kind', 'pside')
          end
          if q[:x1] - q[:x0] > 2 * et + 1.0
            (pan.call(r[:x0], q[:y0], r[:x0] + et, q[:y1]); r[:x0] += et) if open_side?(q, 'w')
            (pan.call(r[:x1] - et, q[:y0], r[:x1], q[:y1]); r[:x1] -= et) if open_side?(q, 'e')
          end
          if q[:y1] - q[:y0] > 2 * et + 1.0
            (pan.call(r[:x0], r[:y0], r[:x1], r[:y0] + et); r[:y0] += et) if open_side?(q, 'n')
            (pan.call(r[:x0], r[:y1] - et, r[:x1], r[:y1]); r[:y1] -= et) if open_side?(q, 's')
          end
          slab(model, r, 0.0, zt, '막음', nil)
        end
      end

      # 네모 판 하나 (위에서 본 구역 그대로, 높이 z0~z1)
      def slab(model, q, z0, z1, name, mat)
        g = model.active_entities.add_group
        f = g.entities.add_face([[q[:x0], q[:y0]], [q[:x1], q[:y0]], [q[:x1], q[:y1]], [q[:x0], q[:y1]]].map { |x, y| world(x, y, z0) })
        f.reverse! if f.normal.z < 0
        f.pushpull((z1 - z0) * MM)
        g.name = name
        g.material = mat if mat
        g
      end

      # 만들기 (1차): 장 구역마다 하부장 한 줄을 만들고(코너는 하부장끼리 만날 때처럼 알아서 맞춘다), 의자 자리·막음에는 상판을 덮는다.
      #   칸은 문장으로 자동 배치. 싱크볼·인덕션·식세기와 규격 폭은 아직 넣지 않는다
      def commit
        return if @done
        model = Sketchup.active_model
        keep_zone
        zs = join_corners(@zones || [])
        cabs = zs.select { |q| q[:kind] == 'cab' && %w[n s e w].include?(q[:front]) }
        if cabs.empty?
          Panel.note('장으로 고른 구역이 없습니다. 구역을 눌러 쓰임을 "장"으로 고르고 문 방향을 정해 주세요.')
          return
        end
        lw = DabinFurniture::Lower
        keep_zone
        h = @box[:h]
        made = 0
        had = {}
        holes = []
        tops = []
        model.active_entities.grep(Sketchup::Group).each { |g| had[g.entityID] = true }
        model.start_operation('도안대로 만들기', true)
        begin
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?      # 박스부터 지운다 (옆을 읽을 때 박스가 벽처럼 잡히지 않게)
          top_t = 12.0
          lw.with_scope(false) do
            top_t = lw.opts[:top_t]
            cabs.sort_by { |q| -[q[:x1] - q[:x0], q[:y1] - q[:y0]].max }.each do |q|
              zp, zd, ls, rs = zone_plan(q)
              o = lw.opts
              o[:ep_l] = open_side?(q, ls) || seat_side?(q, ls, zs); o[:ep_r] = open_side?(q, rs) || seat_side?(q, rs, zs)          # 바깥으로 열린 끝 · 의자 자리로 드러나는 끝에 EP
              cfg = @cfgs[zkey(q)]
              if cfg                                   # 번호를 눌러 정해 둔 구역: 그 설정 그대로
                o = lw.opts_from(cfg)
              else                                     # 안 연 구역: 문장으로 자동
                o[:mods] = auto_mods_for(q, zs)
                o[:sink] = nil; o[:cook] = nil; o[:dish] = nil; o[:robo] = nil; o[:robo_put] = false; o[:faucet] = 'none'; o[:rear] = nil
              end
              o[:ep_l] = true if corner_end?(q, ls, zs)          # 따로 짜는 코너 조각 옆의 안쪽 모서리 끝은 EP 로 막는다
              o[:ep_r] = true if corner_end?(q, rs, zs)
              o[:found] = []
              o[:cend] = [open_side?(q, ls), open_side?(q, rs)]          # 멍장 끝이 벽 없이 트여 있으면 그 끝을 EP 로 마감한다
              if cfg                                   # 번호를 눌러 그 끝의 EP 를 직접 켜 두었으면, 벽으로 표시한 변이라도 멍장 끝을 EP 로 마감한다
                on = lambda { |v| v == true || v == 1 }
                o[:cend][0] ||= on.call(o[:ep_l])
                o[:cend][1] ||= on.call(o[:ep_r])
              end
              o[:eopen] = o[:cend].dup
              o[:eopen][ls == q[:cz] ? 0 : 1] = q[:czep] if q[:cz] && !q[:czep].nil?          # 코너장 바깥 끝의 EP: 코너 조각에서 직접 정한 대로
              o[:rear] = lw.rear_opts.merge(seat: 'none', cz: 'none') unless cfg && o[:rear]   # 번호를 눌러 정한 모양(의자 자리 · 수납장)은 그대로, 안 연 구역은 뒤 막음
              o[:rear] = o[:rear].merge(cz: (cfg.is_a?(Hash) && cfg['czt'].to_s == 'robo' ? 'robo' : 'door')) if q[:cz]                                  # 코너 조각을 붙인 장: 코너 자리를 뒤(조각의 문 방향)에서 여는 문장으로
              o[:czsame] = true if q[:cz]
              o[:cend][ls == q[:cz] ? 0 : 1] = false if q[:cz]                                 # (그 끝의 EP 는 코너 문장이 스스로 세운다)
              q[:backon] = true if o[:back]          # 이 장은 스스로 백판을 세운다 (의자 자리 쪽 가림판을 또 세우지 않는다)
              lw.unwrap_sets(model, zp, h, zd)
              lw::Build.build(model, zp, h, zd, o, [])
              made += 1
            end
          end
          # 상판은 구역마다 따로 두지 않고, 박스 모양 그대로 한 장으로 덮는다 (장마다 생긴 상판은 뺀다)
          region = poly.map { |x, y| w = world(x, y, 0); [w.x.to_f, w.y.to_f] }
          model.active_entities.grep(Sketchup::Group).each do |g|      # 이번에 새로 생긴 하부장만 (코너를 맞추느라 다시 만들어진 것도 포함)
            next if had[g.entityID] || g.get_attribute('DabinFurniture', 'kind') != 'lower'
            # 이 도안 테두리 안의 장만. 옆에 있던 다른 도안의 장이 다시 만들어지며 생긴 상판까지 가져오면, 그 상판이 이 도안의 상판에 한 벌 더 겹쳐 생긴다
            gc = g.bounds.center
            next unless Plan.in_poly?(gc.x.to_f, gc.y.to_f, region)
            g.entities.grep(Sketchup::Group).select { |q| q.name == '상판' }.each do |tp|
              tr = g.transformation * tp.transformation          # 싱크볼·인덕션 자리로 뚫린 구멍은 한 장짜리 상판에 그대로 옮긴다
              tp.entities.grep(Sketchup::Face).select { |f| f.normal.z.abs > 0.99 }.first(1).each do |f|
                tops << f.outer_loop.vertices.map { |v| v.position.transform(tr) }          # 장 상판의 테두리 (끝 라운드면 둥근 모서리까지 그대로)
                holes << f.loops.reject(&:outer?).map { |lp| lp.vertices.map { |v| v.position.transform(tr) } }
              end
              tp.erase!
            end
          end
          tz = world(0, 0, h - top_t).z
          pieces = tops.each_with_index.map { |pts, i| { 'o' => pts.map { |q| [q.x.to_f, q.y.to_f] }, 'h' => (holes[i] || []).map { |hp| hp.map { |q| [q.x.to_f, q.y.to_f] } } } }
          extras = zs.select { |q| %w[seat fill].include?(q[:kind]) }.map do |q|      # 의자 자리 · 막음 구역도 같은 상판으로 덮는다
            [[q[:x0], q[:y0]], [q[:x1], q[:y0]], [q[:x1], q[:y1]], [q[:x0], q[:y1]]].map { |x, y| w = world(x, y, h - top_t); [w.x.to_f, w.y.to_f] }
          end
          pbox = { 'o' => plan[:origin].to_a.map(&:to_f), 'r' => plan[:right].to_a.map(&:to_f), 'u' => plan[:out].to_a.map(&:to_f), 'w' => plan[:w], 'h' => @box[:h], 'd' => @box[:d],
                   'poly' => poly, 'all' => @all, 'zones' => @zones, 'walls' => @walls, 'cfgs' => @cfgs }.to_json
          tg = Plan.make_top(model, pieces, extras, tz.to_f, top_t, region, pbox)
          tg.material = lw::Build.mat(model, :top)
          cabm = model.active_entities.grep(Sketchup::Group).find { |g| !had[g.entityID] && g.valid? && g.get_attribute('DabinFurniture', 'kind') == 'lower' }
          seat_panels(model, zs, h - top_t, cabm ? cabm.material : nil)      # 의자 자리: 맞닿은 장의 등을 가리고, 고른 변에 옆판을 세운다
          fill_blocks(model, zs, h - top_t, cabm ? cabm.material : nil)       # 막음: 열린 변은 옆판으로 마감
          Plan.retop(model)                        # 옆 도안의 장이 다시 만들어지며 상판이 따로 생겼으면, 그 도안의 한 장짜리 상판에 넣는다
          Plan.join_eps(model, region)             # 같은 끝에서 만난 EP 들은 한 장짜리 옆판으로
          Plan.join_kicks(model, region)           # 같은 면에 나란히 선 장들의 걸레받이는 이음선 없이 한 줄로 보이게
          model.commit_operation
          DabinFurniture.log("도안: 만들기 — 장 #{made}줄 · 의자 자리 #{zs.count { |q| q[:kind] == 'seat' }} · 막음 #{zs.count { |q| q[:kind] == 'fill' }}")
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("도안 만들기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(6).join(' | ')}")
          Panel.note("만들지 못했습니다: #{e.message}")
          return
        end
        finish
      end

      # 끝내기 (만들었거나 취소): 기억해 둔 도안을 지우고, 창은 기다리는 화면으로 돌린 뒤 박스 고르기로 간다
      def finish(keep = false, page = true)
        @done = true
        Plan.memo.delete(@sig) unless keep
        Panel.drop(self)
        DabinFurniture::Hub.box = nil
        was = DabinFurniture::Hub.mode == 'plan'
        Sketchup.write_default(DabinFurniture::DICT, 'hub_tab', DabinFurniture::Hub.plan_home) if was      # 도안이 끝나면 열어 준 탭(하부장·아일랜드)으로 돌아간다
        DabinFurniture::Hub.idle_page if page && was
        Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[0, 0], [plan[:w], 0], [plan[:w], @box[:d]], [0, @box[:d]]].each { |x, y| bb.add(world(x, y, 0)); bb.add(world(x, y, @box[:h] + 100.0)) }
        bb
      end

      # 박스 윗면에: 모양 테두리(주황) · 나눈 구역(쓰임별 색) · 문 방향(파란 굵은 선)
      def draw(view)
        z = @box[:h] + 2.0
        view.line_stipple = ''
        (@zones || []).each do |q|
          next if q[:kind] == 'raw'
          pts = [[q[:x0], q[:y0]], [q[:x1], q[:y0]], [q[:x1], q[:y1]], [q[:x0], q[:y1]]].map { |x, y| world(x, y, z) }
          col = q[:kind] == 'cab' ? [40, 110, 230, 70] : (q[:kind] == 'seat' ? [200, 150, 90, 90] : [120, 124, 130, 90])
          view.drawing_color = Sketchup::Color.new(*col)
          view.draw(GL_POLYGON, pts)
          view.line_width = 1
          view.drawing_color = Sketchup::Color.new(70, 80, 95)
          view.draw(GL_LINE_LOOP, pts)
          if q[:kind] == 'cab' && !q[:front].empty?
            a, b = { 'n' => [[q[:x0], q[:y0]], [q[:x1], q[:y0]]], 's' => [[q[:x0], q[:y1]], [q[:x1], q[:y1]]], 'w' => [[q[:x0], q[:y0]], [q[:x0], q[:y1]]], 'e' => [[q[:x1], q[:y0]], [q[:x1], q[:y1]]] }[q[:front]]
            view.line_width = 5
            view.drawing_color = Sketchup::Color.new(30, 90, 200)
            view.draw(GL_LINES, [world(a[0], a[1], z), world(b[0], b[1], z)])
          end
          sc = view.screen_coords(world((q[:x0] + q[:x1]) / 2.0, (q[:y0] + q[:y1]) / 2.0, z))
          name = { 'cab' => "문 #{{ 'n' => '↑', 's' => '↓', 'w' => '←', 'e' => '→' }[q[:front]]}", 'seat' => '의자 자리', 'fill' => '막음' }[q[:kind]]
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y - 8, 0), name, color: Sketchup::Color.new(10, 40, 120), size: 12, bold: true)
          rescue StandardError
            view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y - 8, 0), name)
          end
        end
        view.line_width = 3
        view.drawing_color = Sketchup::Color.new(224, 122, 16)
        view.draw(GL_LINE_LOOP, poly.map { |x, y| world(x, y, z) })
        @ztool.draw(view) if @ztool          # 고른 구역: 하부장 미리보기(문 · 서랍 · 걸레받이)를 박스 면에 겹쳐 보여 준다
      rescue StandardError => e
        DabinFurniture.log("도안 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    module Panel
      def self.key; 'DabinFurniturePlan'; end

      def self.close
        DabinFurniture::Hub.keep(@dlg) if defined?(DabinFurniture::Hub)
        DabinFurniture::Hub.shut(@dlg)
      rescue StandardError
        nil
      end

      def self.drop(tool); @tool = nil if @tool.equal?(tool); end
      def self.mine?(tool); @tool.equal?(tool) && @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key ? true : false; rescue StandardError; false; end
      # 도안 창이 떠 있는데 도구만 꺼져 있는가 (스페이스로 나간 상태)
      def self.resting?; @tool && !@tool.done? && !@tool.awake? && @tool.box_valid? ? true : false; rescue StandardError; false; end

      def self.undo
        return unless @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key
        @dlg.execute_script('planUndo()')
      rescue StandardError
        nil
      end

      def self.note(msg)
        return unless @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key
        @dlg.execute_script("document.getElementById('hint').textContent=#{msg.to_json}")
      rescue StandardError
        nil
      end

      # 고른 구역의 설정 화면: 하부장 설정창과 같은 화면(모양 · 그림 · 스크립트)을 도안 창 안에 그대로 심는다.
      #   그 화면의 버튼은 sketchup.change(...) 를 부르므로, 도안 창이 'change' 를 받아 구역 설정으로 넘긴다
      def self.zone(zt)
        return unless @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key
        html = DabinFurniture::Lower::Panel.html(zt)
        css = html.scan(/<style>(.*?)<\/style>/m).flatten.join("\n")
        body = (html[/<body>(.*)<\/body>/m, 1] || '').gsub(/<script>.*?<\/script>/m, '')
        js = html.scan(/<script>(.*?)<\/script>/m).flatten.reject { |t| t.include?('sketchup.space()') }.map { |t| t.sub(/\n?setState\(\{.*\}\);\s*\z/m, "\n") }
        st = DabinFurniture::Lower::Panel.state(zt)
        @dlg.execute_script("setZone(#{{ css: css, body: body, js: js }.to_json}, #{st.to_json}, #{round_state(zt, @tool && @tool.zkey_now).to_json})")
        DabinFurniture.log("도안: 구역 화면 보냄 (모양 #{css.size} · 화면 #{body.size} · 스크립트 #{js.map(&:size).inspect})")
      end

      def self.zone_state(zt)
        return unless @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key
        @dlg.execute_script("zState(#{DabinFurniture::Lower::Panel.state(zt).to_json}, #{round_state(zt, @tool && @tool.zkey_now).to_json})")
      end

      # 끝 라운드 값 (구역 디테일에 그리는 버튼용)
      def self.round_state(zt = nil, zk = nil)
        rv = DabinFurniture.round_r; rads = DabinFurniture::ROUND_RADS
        st = { l: DabinFurniture.round?(:l), r: DabinFurniture.round?(:r), rad: rv.round, nx: rads[(rads.index(rv).to_i + 1) % rads.size].round }
        st[:g] = { l: st[:l], r: st[:r], rad: st[:rad] }
        if zt && zk                                  # 보고 있는 구역: 실제로 둥글어지는 끝 (EP 가 있는 끝만) — 도안 그림에 그대로 그린다
          o = zt.opts
          st[:key] = zk; st[:zl] = st[:l] && o[:ep_l] && o[:cl].nil? ? true : false; st[:zr] = st[:r] && o[:ep_r] && o[:cr].nil? ? true : false
        end
        st
      rescue StandardError
        { l: false, r: false, rad: 100, nx: 150 }
      end

      # 스페이스로 도구에서 나갔다: 나누기 버튼을 끄고 구역을 고를 수 있게 한다
      def self.select_mode
        return unless @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key
        @dlg.execute_script('planSelect()')
      rescue StandardError
        nil
      end

      def self.html(tool)
        src = File.read(File.join(File.dirname(__FILE__), 'plan.html'), encoding: 'UTF-8')
        st = tool.state
        src.sub('<!--TABS-->') { DabinFurniture::Hub.tabs_html('plan') }
           .sub('/*STATE*/') { "setPlan(#{st.to_json});planChanged();document.getElementById('psize').textContent=' #{st[:w]} × #{st[:d]} × 높이 #{st[:h]} ';" }
      end

      def self.show(tool)
        @tool = tool
        close
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구 - 도안', preferences_key: key, width: 760, height: 860, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('plan') do |_ctx, json|
          begin
            if @tool
              @tool.store(json)
              @tool.wake
            end
          rescue StandardError => e
            DabinFurniture.log("도안 바꾸기 오류: #{e.class}: #{e.message}")
          end
        end
        dlg.add_action_callback('zone') do |_ctx, i|
          if @tool
            @tool.wake
            @tool.pick_zone(i)
          end
        end
        %w[zchange change].each do |nm|          # 구역 설정 화면에서 온 값 (틀 안의 화면이 직접 부를 때도 받는다)
          dlg.add_action_callback(nm) do |_ctx, json|
            if @tool
              @tool.wake
              @tool.zone_changed(json)
            end
          end
        end
        dlg.add_action_callback('jslog') { |_ctx, m| DabinFurniture.log("도안 창: #{m.to_s[0, 300]}") }
        dlg.add_action_callback('flip') { |_ctx| nil }
        dlg.add_action_callback('tab') do |_ctx, t|
          if t.to_s =~ /\A(rnd:[lr]|rad:\d+)\z/          # 끝 라운드 (구역 디테일 안의 버튼): 창을 다시 그리지 않고 값만 바꾼다
            @tool.round_set(t.to_s) if @tool
          else
            DabinFurniture::Hub.switch(t)
          end
        end
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }
        dlg.add_action_callback('apply') { |_ctx| @tool.commit if @tool && !@tool.done? }
        dlg.add_action_callback('cancel') { |_ctx| @tool.cancel if @tool }
        dlg.set_html(html(tool))
        dlg.set_on_closed { @tool.closed if @tool }
        DabinFurniture::Hub.present(dlg)
      rescue StandardError => e
        DabinFurniture.log("도안 설정창 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end
    end
  end
end
