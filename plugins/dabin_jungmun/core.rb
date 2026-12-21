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

    def self.detect(ip, model)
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
      return nil if faces.empty?
      p = ip.position
      cands = []
      faces.each do |f|
        next unless f.valid?
        nrm = f.normal.transform(tr)
        next unless nrm.valid?
        nrm.normalize!
        next if nrm.z.abs > 0.05
        base = Geom::Vector3d.new(nrm.x, nrm.y, 0)
        next unless base.valid?
        base.normalize!
        pts = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
        tv = Z_AXIS * base
        ts = pts.map { |q| Geom::Vector3d.new(q.x - p.x, q.y - p.y, q.z - p.z) % tv }
        zs = pts.map { |q| q.z.to_f }
        zmin = zs.min
        height = zs.max - zmin
        next if height < MIN_H.mm
        zmid = zmin + height * 0.5
        [1.0, -1.0].each_with_index do |sgn, pri|
          u = Geo.vs(base, sgn)
          # 벽 본체 옆에 붙은 마감 두께까지 합쳐서 벽두께로 본다
          lo = ts.min - extend_side(model, p, tv, u, ts.min, -1.0, zmid)
          hi = ts.max + extend_side(model, p, tv, u, ts.max, 1.0, zmid)
          ts2 = [lo, hi]
          thick = hi - lo
          next if thick < MIN_T.mm || thick > MAX_T.mm
          w = measure_width(model, p, tv, u, ts2, zmin, height)
          next unless w
          cands << { thick: thick, pri: pri, u: u, tv: tv, ts: ts2, zmin: zmin, height: height, w: w }
        end
      end
      return nil if cands.empty?
      c = cands.min_by { |h| [h[:thick].to_f.round(3), h[:pri]] }
      u = c[:u]; tv = c[:tv]
      tmax = c[:ts].max; tmin = c[:ts].min
      if tmax.abs <= tmin.abs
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
      { o: o, u: u, n: n, w: w, h: h, t: t }
    rescue StandardError
      nil
    end
  end

end
