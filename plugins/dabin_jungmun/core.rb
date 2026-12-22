# encoding: UTF-8
# 다빈 중문: 공통 계산 (좌표 계산, 개구부 읽기, 기록)
module DabinJungmun
  DICT = 'DabinJungmun' unless defined?(DICT)

  def self.to_mm(len)
    (len.to_f * 25.4).round
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  module Geo
    def self.vs(v, s)
      Geom::Vector3d.new(v.x.to_f * s, v.y.to_f * s, v.z.to_f * s)
    end

    def self.add(p, *vecs)
      x = p.x.to_f; y = p.y.to_f; z = p.z.to_f
      vecs.each { |v| x += v.x.to_f; y += v.y.to_f; z += v.z.to_f }
      Geom::Point3d.new(x, y, z)
    end
  end


  module Detector
    MIN_W = 300.0; MAX_W = 3000.0     # 개구부 폭 범위(mm)
    MIN_T = 30.0;  MAX_T = 700.0      # 벽두께 범위(mm)
    MIN_H = 500.0
    CORNER_T = 130.0                  # 벽 모서리(꼭지점)에서 넣을 때의 틀 깊이(mm)
    CORNER_NEAR = 120.0               # 모서리에서 이 거리 안에 마우스가 있어야 모서리로 본다(mm)

    def self.door_part?(e)
      e.respond_to?(:get_attribute) && (e.get_attribute('DabinJungmun', 'door') || e.get_attribute('DabinDoorFit', 'door'))
    end

    # 이미 넣은 문은 통과해서, 벽에 처음 닿는 점을 찾는다
    def self.ray(model, start, dir)
      pt = start
      60.times do
        hit = model.raytest([pt, dir])
        return nil unless hit
        path = hit[1] || []
        return hit[0] unless path.any? { |e| door_part?(e) }
        pt = Geo.add(hit[0], Geo.vs(dir, 0.1.mm))
      end
      nil
    end

    # 여러 높이·깊이에서 재서 가장 많이 나온 값을 쓴다 (걸리는 물건 때문에 짧게 재지는 일을 막음)
    def self.measure_width(model, p, tv, u, ts, zmin, height)
      thick = ts.max - ts.min
      vals = []
      [0.25, 0.5, 0.75].each do |ft|
        [0.2, 0.5, 0.8].each do |fz|
          m0 = Geo.add(p, Geo.vs(tv, ts.min + thick * ft))
          m = Geom::Point3d.new(m0.x, m0.y, zmin + height * fz)
          hp = ray(model, Geo.add(m, Geo.vs(u, 1.0.mm)), u)
          next unless hp
          w = hp.distance(m).to_f
          vals << w if w >= MIN_W.mm && w <= MAX_W.mm
        end
      end
      return nil if vals.empty?
      groups = vals.group_by { |w| (w / 1.0.mm).round }
      best = groups.max_by { |k, arr| [arr.size, k] }
      best[1].max
    end

    # 옆면 가장자리 너머로 같은 면에 붙어 있는 마감재(타일·석고 등, 다른 그룹이어도 됨)가
    # 어디까지 이어지는지 잰다. 반환값: 더 이어진 길이
    def self.extend_side(model, p, tv, u, edge_t, dir, z)
      back = Geo.vs(u, -1.0)
      probe = lambda do |len|
        q0 = Geo.add(p, Geo.vs(tv, edge_t + dir * len))
        start = Geo.add(Geom::Point3d.new(q0.x, q0.y, z), Geo.vs(u, 50.0.mm))
        hp = ray(model, start, back)
        hp && (hp.distance(start).to_f - 50.0.mm).abs <= 2.0.mm
      end
      return 0.0 unless probe.call(0.5.mm.to_f)
      # 5mm -> 1mm -> 0.1mm 순서로 좁혀 가며 끝을 찾는다
      ext = 0.0
      [5.0, 1.0, 0.1].each do |step|
        loop do
          len = ext + step.mm.to_f
          break if len > MAX_T.mm.to_f
          break unless probe.call(len)
          ext = len
        end
      end
      ext
    end

    # 문이 놓일 쪽 옆면 바로 앞의 바닥 높이를 찾는다 (바닥과 벽이 만나는 꼭지점의 높이).
    # 벽이 바닥보다 아래까지 내려가 있어도, 중문은 바닥 높이에서 시작해야 한다.
    # 클릭한 쪽 모서리에 가까운 자리부터 아래로 재서, 옆면 밑선보다 높은 바닥이 있으면 그 높이를 쓴다.
    def self.floor_z(model, o0, u, n, t, zmin, zp)
      down = Geom::Vector3d.new(0, 0, -1)
      top = zp.to_f + 100.0.mm.to_f
      depths = [5.0.mm.to_f, 30.0.mm.to_f, t * 0.25, t * 0.5, t * 0.75, t - 5.0.mm.to_f]
      depths.each do |d|
        next unless d > 0 && d < t
        s = Geo.add(Geom::Point3d.new(o0.x, o0.y, top), Geo.vs(u, 10.0.mm.to_f), Geo.vs(n, -d))
        hp = ray(model, s, down)
        next unless hp
        z = hp.z.to_f
        return z if z > zmin + 1.0.mm.to_f && z < top - 1.0.mm.to_f
      end
      zmin
    rescue StandardError
      zmin
    end

    # alt = 탭을 누른 횟수: 홀수면 좌우(문이 열리는 방향)를 뒤집는다
    # near = 마우스 둘레에서 집힌 면들 [[면, 변환], …]: 입력점이 바닥 쪽 꼭지점에 붙어서 벽면을 못 물었을 때 쓴다
    # hint = 마우스가 가리키는 바닥 위의 점 (벽 한가운데의 꼭지점에서, 틀을 어느 쪽에 놓을지 가릴 때 쓴다)
    def self.detect(ip, model, alt = 0, near = [], hint = nil)
      @why = []
      return nil unless ip && ip.valid?
      if ip.respond_to?(:instance_path) && ip.instance_path
        return nil if ip.instance_path.to_a.any? { |e| door_part?(e) }
      end
      tr = ip.transformation
      faces = []
      faces.concat(ip.vertex.faces) if ip.vertex
      faces.concat(ip.edge.faces) if ip.edge
      faces << ip.face if ip.face
      faces.uniq!
      p = ip.position
      list = faces.map { |f| [f, tr, false] }
      near.each { |f, ftr| list << [f, ftr, true] unless faces.include?(f) }
      @why << '면 없음' if list.empty?
      return nil if list.empty?
      cands = []
      list.each do |f, tr, loose|
        next unless f.valid?
        nrm = f.normal.transform(tr)
        next unless nrm.valid?
        nrm.normalize!
        next if nrm.z.abs > 0.05
        base = Geom::Vector3d.new(nrm.x, nrm.y, 0)
        next unless base.valid?
        base.normalize!
        pts = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
        if loose
          # 둘레에서 집힌 면은, 입력점이 그 면(을 늘인 평면) 위에 있고 면의 끝(모서리) 가까이일 때만 쓴다
          d0 = Geom::Vector3d.new(p.x - pts[0].x, p.y - pts[0].y, p.z - pts[0].z) % base
          next if d0.abs > 25.0.mm
          tv0 = Z_AXIS * base
          t0 = pts.map { |q| Geom::Vector3d.new(q.x - p.x, q.y - p.y, q.z - p.z) % tv0 }
          next if t0.min > CORNER_NEAR.mm || t0.max < -CORNER_NEAR.mm
          z0s = pts.map { |q| q.z.to_f }
          next if p.z < z0s.min - 150.0.mm || p.z > z0s.max + 150.0.mm
        end
        tv = Z_AXIS * base
        ts = pts.map { |q| Geom::Vector3d.new(q.x - p.x, q.y - p.y, q.z - p.z) % tv }
        zs = pts.map { |q| q.z.to_f }
        zmin = zs.min
        height = zs.max - zmin
        (@why << "낮은 면 #{(height * 25.4).round}"; next) if height < MIN_H.mm
        zmid = zmin + height * 0.5
        [1.0, -1.0].each_with_index do |sgn, pri|
          u = Geo.vs(base, sgn)
          # 벽 본체 옆에 붙은 마감 두께까지 합쳐서 벽두께로 본다
          lo = ts.min - extend_side(model, p, tv, u, ts.min, -1.0, zmid)
          hi = ts.max + extend_side(model, p, tv, u, ts.max, 1.0, zmid)
          ts2 = [lo, hi]
          thick = hi - lo
          (@why << "얇음 #{(thick * 25.4).round}"; next) if thick < MIN_T.mm
          corner = false
          if thick > MAX_T.mm
            # 벽두께면이 아니라 긴 벽면의 끝(벽이 꺾이는 모서리·꼭지점)인 경우:
            # 마우스에서 가까운 모서리 선에 맞춰, 그 벽면 앞에 틀 깊이만큼만 자리를 잡는다
            near_hi = hi.abs <= lo.abs
            en = nil
            if (near_hi ? hi.abs : lo.abs) <= CORNER_NEAR.mm
              ts2 = near_hi ? [hi - CORNER_T.mm, hi] : [lo, lo + CORNER_T.mm]
              en = near_hi ? [1.0, hi] : [-1.0, lo]
              rank = 0
            elsif ip.vertex && lo < 0 && hi > 0
              # 긴 벽 한가운데의 꼭지점(바닥 턱·바닥재가 바뀌는 선이 벽과 만나는 점): 그 점에서 맞은편 벽까지
              # 틀은 바닥이 높은 쪽(방 쪽)에 놓고, 높이가 같으면 마우스가 있는 쪽에 놓는다
              zz = [1.0, -1.0].map do |sg|
                q = Geo.add(p, Geo.vs(u, 30.0.mm), Geo.vs(tv, sg * 40.0.mm), Geo.vs(Z_AXIS, 200.0.mm))
                hp = ray(model, q, Geom::Vector3d.new(0, 0, -1))
                hp ? hp.z.to_f : nil
              end
              sg = 1.0
              if zz[0] && zz[1] && (zz[0] - zz[1]).abs > 3.0.mm
                sg = zz[0] > zz[1] ? 1.0 : -1.0
              elsif hint
                sg = (Geom::Vector3d.new(hint.x - p.x, hint.y - p.y, 0) % tv) < 0 ? -1.0 : 1.0
              end
              ts2 = sg > 0 ? [0.0, CORNER_T.mm.to_f] : [-CORNER_T.mm.to_f, 0.0]
              en = [-sg, 0.0]
              rank = 2
            else
              @why << "면폭 #{(thick * 25.4).round} 모서리까지 #{((near_hi ? hi.abs : lo.abs) * 25.4).round}"
              next
            end
            thick = CORNER_T.mm.to_f
            corner = true
          end
          w = measure_width(model, p, tv, u, ts2, zmin, height)
          (@why << "맞은편 벽 없음(#{corner ? '모서리' : "벽 #{(thick * 25.4).round}"}, 방향 #{u.to_a.map { |v| v.round(1) }.first(2).join(',')})"; next) unless w
          cands << { thick: thick, pri: pri, u: u, tv: tv, ts: ts2, zmin: zmin, height: height, w: w, corner: corner, mine: (f == ip.face), flip: (corner ? rank : 0), en: (corner ? en : nil) }
        end
      end
      return nil if cands.empty?
      # 벽두께면(개구부 옆면)이 먼저, 모서리는 그다음 (모서리끼리는 마우스가 올라간 면 → 좁은 폭 순)
      cands = cands.sort_by { |h| h[:corner] ? [1, h[:flip], h[:mine] ? 0 : 1, h[:w].to_f.round(2), h[:pri]] : [0, 0, h[:thick].to_f.round(3), h[:pri]] }
      # 같은 방향·같은 자리로 나온 것은 하나로 친다
      cands = cands.uniq { |h| [h[:u].to_a.map { |v| v.round(3) }, h[:tv].to_a.map { |v| v.round(3) }, h[:ts].map { |v| v.to_f.round(2) }] }
      c = cands[0]
      u = c[:u]; tv = c[:tv]
      tmax = c[:ts].max; tmin = c[:ts].min
      if c[:en]
        n = Geo.vs(tv, c[:en][0]); e = c[:en][1]       # 모서리: 기준선은 늘 그 모서리 선
      elsif tmax.abs <= tmin.abs
        n = Geo.vs(tv, 1.0); e = tmax
      else
        n = Geo.vs(tv, -1.0); e = tmin
      end
      o0 = Geo.add(p, Geo.vs(tv, e))
      w = c[:w]; t = c[:thick]
      # 밑선 = 바닥과 벽이 만나는 꼭지점 높이 (옆면이 바닥 아래로 더 내려가 있어도 바닥에 맞춘다)
      z0 = floor_z(model, o0, u, n, t, c[:zmin].to_f, p.z)
      o = Geom::Point3d.new(o0.x, o0.y, z0)
      h = c[:zmin].to_f + c[:height].to_f - z0
      if z0 > c[:zmin].to_f + 1.0.mm.to_f
        # 바닥 위 높이에서 폭을 다시 잰다
        w2 = measure_width(model, p, tv, u, c[:ts], z0, [h, 2000.0.mm.to_f].min)
        w = w2 if w2
      end
      up_start = Geo.add(o, Geo.vs(u, w / 2.0), Geo.vs(n, -t / 2.0), Geo.vs(Z_AXIS, 10.0.mm))
      hit = ray(model, up_start, Z_AXIS)
      if hit
        hr = hit.z.to_f - z0
        h = hr if hr > 1000.0.mm && hr < 3500.0.mm
      end
      { o: o, u: u, n: n, w: w, h: h, t: t, corner: c[:corner] }.tap do |r|
        if alt.to_i.odd?        # 탭: 좌우를 뒤집는다 (자리는 그대로, 문이 모이는·열리는 쪽만 반대로)
          r[:o] = Geo.add(r[:o], Geo.vs(r[:u], r[:w].to_f))
          r[:u] = Geo.vs(r[:u], -1.0)
        end
      end
    rescue StandardError => e
      @why = ["오류 #{e.class}: #{e.message}"]
      nil
    end

    # 숨겨 둔 천장 찾기: 위에서 내려다보려고 천장을 숨겨 두면 쏘아 보기에 안 걸린다.
    # 숨겨진(또는 꺼 둔 태그의) 수평 면을 한 번만 모아 두고, 그 가운데 이 자리 바로 위의 가장 낮은 면 높이를 돌려준다.
    def self.hidden_flats(model)
      return @flats if @flats
      list = []; seen = 0
      walk = lambda do |ents, tr, hid, depth|
        (hid ? ents.to_a : ents.grep(Sketchup::Group) + ents.grep(Sketchup::ComponentInstance)).each do |e|
          break if seen > 30000
          h = hid || e.hidden? || (e.layer && !e.layer.visible?)
          if e.is_a?(Sketchup::Face)
            seen += 1
            nz = e.normal.transform(tr); next if nz.length < 1.0e-9 || (nz.z / nz.length).abs < 0.95
            list << [e, tr, e.vertices[0].position.transform(tr).z.to_f] if list.size < 400
          elsif (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && depth < 4
            next if door_part?(e)
            walk.call(e.definition.entities, tr * e.transformation, h, depth + 1)
          end
        end
      end
      walk.call(model.entities, Geom::Transformation.new, false, 0)
      @flats = list
    rescue StandardError
      @flats = []
    end

    def self.forget_flats
      @flats = nil
    end

    def self.hidden_ceiling(model, q, zmin)
      best = nil
      hidden_flats(model).each do |f, tr, z|
        next if z < zmin || (best && z >= best) || !f.valid?
        c = f.classify_point(tr.inverse * Geom::Point3d.new(q.x, q.y, z))
        next if c == Sketchup::Face::PointOutside || c == Sketchup::Face::PointNotOnPlane || c == Sketchup::Face::PointUnknown
        best = z
      end
      best
    end

    # 두 번 클릭으로 넣기 (샤시와 같은 방식).
    #   p1 = 첫 클릭: 문이 모이는 쪽(스윙은 힌지 쪽) 벽 아래 꼭지점,  p2 = 둘째 클릭: 맞은편 벽(꼭지점이 아니어도 됨)
    #   normals = 첫 클릭 자리 둘레의 벽면이 향하는 방향들 (그 방향으로 축을 고정한다)
    # 폭 = 두 점 사이, 좌우 = 클릭한 순서, 높이 = 천장까지.
    # 틀 깊이: 첫 점이 개구부 옆면(벽두께면)에 있으면 벽두께, 아니면(긴 벽·모서리) CORNER_T.
    def self.two_point(model, p1, p2, normals = [])
      @why = []
      d = Geom::Vector3d.new(p2.x - p1.x, p2.y - p1.y, 0)
      (@why << '두 점이 너무 가깝습니다'; return nil) if d.length < MIN_W.mm
      u = d.clone; u.normalize!
      dirs = normals.map { |nv| v = Geom::Vector3d.new(nv.x, nv.y, 0); v.valid? ? (v.normalize!; v) : nil }.compact
      # 벽에 직각인 방향뿐 아니라 벽을 따라가는 방향도 후보에 넣는다 (모서리에서는 둘러싼 벽면이 한 방향만 집힐 수 있다)
      dirs += dirs.map { |v| Z_AXIS * v }.flat_map { |v| [v, v.reverse] }
      best = dirs.max_by { |v| v % u }
      # 축 고정: 첫 점의 벽에 직각인 방향(벽을 못 읽으면 모델의 X·Y축) 가운데 마우스 쪽에 가장 가까운 방향으로만 뻗는다.
      # 둘째 점은 그 축 위로 옮겨서 재므로, 꼭지점이 없는 곳(맞은편 벽면 아무 데나)을 찍어도 된다
      if best.nil?
        best = [X_AXIS, X_AXIS.reverse, Y_AXIS, Y_AXIS.reverse].max_by { |v| v % u }
      end
      u = best
      w = d % u
      (@why << "폭 #{(w * 25.4).round}"; return nil) if w < MIN_W.mm || w > 6000.0.mm
      tv = Z_AXIS * u
      # 높이: 두 점의 높이 차이가 있으면(아래 꼭지점 ↔ 위 꼭지점) 찍은 그대로. 둘 다 바닥이면 천장까지 자동
      free = (p2.z.to_f - p1.z.to_f).abs >= MIN_H.mm
      z0 = free ? [p1.z.to_f, p2.z.to_f].min : p1.z.to_f
      base = Geom::Point3d.new(p1.x, p1.y, z0)
      zmid = z0 + 1000.0.mm
      long = MAX_T.mm.to_f - 6.0.mm.to_f
      # 한쪽 끝(벽)에서 벽면이 선의 +쪽·-쪽으로 얼마나 이어지는지 재서 그 끝의 모양을 가린다
      #   :jamb   = 개구부 옆면(벽두께면): 벽두께만큼 채운다
      #   :corner = 벽이 한쪽에서 끝나는 모서리: 그 모서리 선에 맞춘다 (벽면 밖으로 튀어나오지 않게)
      #   nil     = 긴 벽 한가운데이거나 벽이 없다
      kind = lambda do |pt, dir|
        a = extend_side(model, pt, tv, dir, 0.0, 1.0, zmid)
        b = extend_side(model, pt, tv, dir, 0.0, -1.0, zmid)
        if a < long && b < long && a + b >= MIN_T.mm
          [:jamb, a <= b ? 1.0 : -1.0, a <= b ? a : -b, a + b]
        elsif a >= long && b < long
          [:corner, -1.0, -b, nil]
        elsif b >= long && a < long
          [:corner, 1.0, a, nil]
        end
      end
      k1 = kind.call(base, u)
      k2 = kind.call(Geo.add(base, Geo.vs(u, w)), Geo.vs(u, -1.0))
      pick = [k1, k2].compact.find { |k| k[0] == :jamb } || [k1, k2].compact.find { |k| k[0] == :corner }
      corner = true
      if pick && pick[0] == :jamb
        _, sg, e, t = pick
        corner = false
      elsif pick
        _, sg, e, = pick
        t = CORNER_T.mm.to_f
      else
        t = CORNER_T.mm.to_f
        # 양쪽 다 긴 벽 한가운데(또는 벽 없음): 바닥이 높은 쪽(방 쪽)에 놓고, 높이가 같으면 선 가운데에 놓는다
        zz = [1.0, -1.0].map do |k|
          q = Geo.add(base, Geo.vs(u, w / 2.0), Geo.vs(tv, k * 40.0.mm), Geo.vs(Z_AXIS, 200.0.mm))
          hp = ray(model, q, Geom::Vector3d.new(0, 0, -1))
          hp ? hp.z.to_f : nil
        end
        if zz[0] && zz[1] && (zz[0] - zz[1]).abs > 3.0.mm
          sg, e = zz[0] > zz[1] ? [1.0, t] : [-1.0, -t]
        else
          sg, e = 1.0, t / 2.0
        end
      end
      n = Geo.vs(tv, sg)
      o0 = Geo.add(base, Geo.vs(tv, e))
      zf = free ? z0 : floor_z(model, o0, u, n, t, z0 - 5.0.mm.to_f, z0)
      zf = z0 if (zf - z0).abs > 300.0.mm
      o = Geom::Point3d.new(o0.x, o0.y, zf)
      h = 2300.0.mm.to_f
      auto = false                                   # 천장을 찾아서 높이를 맞췄는지
      mid = Geo.add(o, Geo.vs(u, w / 2.0), Geo.vs(n, -t / 2.0), Geo.vs(Z_AXIS, 10.0.mm))
      hit = ray(model, mid, Z_AXIS)
      zc = hit ? hit.z.to_f : hidden_ceiling(model, mid, zf + 1000.0.mm)      # 천장을 숨겨 놓았으면 숨긴 천장면에 맞춘다
      if free
        h = (p2.z.to_f - p1.z.to_f).abs
        auto = true
      elsif zc
        hr = zc - zf
        (h = hr; auto = true) if hr > 1000.0.mm && hr < 3500.0.mm
      end
      { o: o, u: u, n: n, w: w, h: h, t: t, corner: corner, auto_h: auto, free: free }
    rescue StandardError => e
      @why = ["오류 #{e.class}: #{e.message}"]
      nil
    end

    def self.why
      (@why || []).uniq.first(8).join(' / ')
    end
  end

end
