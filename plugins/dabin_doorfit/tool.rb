# encoding: UTF-8
# 다빈 문 넣기: 벽 개구부의 경첩 쪽 옆면(모서리)을 클릭하면
# 등록된 문·문틀 소스를 개구부 크기와 벽두께에 맞춰 넣는다.
module DabinDoorFit
  # 소스 기준 치수(mm). 좌표는 소스 그룹의 최소 모서리 기준.
  #   anchor : 경첩 쪽 문틀 하단, 문선 날개와 문틀 몸통이 만나는 안쪽 꼭지점 (= 벽 개구부 모서리)
  #   open_w / open_h : 소스가 맞춰져 있는 벽 개구부 폭/높이
  #   y_back : 문틀 뒤쪽 끝
  #   xc / yc / zc : 늘릴 때 기준이 되는 절단 위치
  def self.styles
    [
      { id: '9mm', name: '9mm 문선', file: '9mm_munseon.skp', group_name: '9mm 문선',
        anchor: [5.0, 146.6, 0.0], open_w: 900.0, open_h: 2100.0, y_back: 0.0,
        xc: 364.0, yc: 36.0, zc: 100000.0,
        hinge_axis: [10.85, 165.28],
        size: [910.0, 221.6, 2105.0] },
      { id: 'bangmun', name: '방문 1', file: 'bangmun.skp', group_name: '방문 1',
        anchor: [29.8, 158.6, 0.0], open_w: 900.0, open_h: 2050.0, y_back: 0.0,
        xc: 388.8, yc: 48.0, zc: 100000.0, molding_top: true, top_stopper: true,
        hinge_axis: [35.65, 177.28] },
      { id: 'meji', name: '옆 메지문', file: 'meji.skp', group_name: '옆 메지문',
        anchor: [20.8, 158.6, 0.0], open_w: 900.0, open_h: 2045.0, y_back: 0.0,
        xc: 379.8, yc: 48.0, zc: 100000.0, molding_top: true, top_stopper: true,
        hinge_axis: [26.65, 177.28] },
      { id: 'hyeongwan', name: '현관문', file: 'genggwan.skp', group_name: '현관문',
        anchor: [0.0, 180.0, 0.0], open_w: 999.1, open_h: 2100.0, y_back: 0.0,
        xc: 500.0, yc: -1000.0, zc: 100000.0, no_swing: true,
        hinge_axis: [30.0, 95.0] },
      { id: 'turning', name: '터닝도어', file: 'turning.skp', group_name: '터닝도어',
        anchor: [0.0, 180.0, 0.0], open_w: 800.0, open_h: 2100.0, y_back: 0.0,
        xc: 400.0, yc: -1000.0, zc: 100000.0, mirror_src: true,
        hinge_axis: [22.0, 169.0] },
      { id: 'banghwa', name: '방화문', file: 'banghwa.skp', group_name: '방화문',
        anchor: [0.0, 100.0, 0.0], open_w: 999.0, open_h: 2100.0, y_back: 0.0,
        xc: 500.0, yc: -1000.0, zc: 100000.0, no_swing: true,
        hinge_axis: [30.0, 53.0] },
      # 아래 둘은 소스 파일 없이 루비가 직접 그리는 문 (영림 카탈로그 구조도 기준)
      { id: 'step', name: '스텝도어', kind: :draw },
      { id: 'hidden', name: '히든도어', kind: :draw }
    ]
  end

  def self.style_dir
    File.join(File.dirname(__FILE__), 'styles')
  end

  def self.style_path(style)
    return nil unless style[:file]
    File.join(style_dir, style[:file])
  end

  def self.style_ready?(style)
    return true if style[:kind] == :gen || style[:kind] == :draw
    pth = style_path(style)
    !pth.nil? && File.exist?(pth)
  end

  def self.back_proj_mm
    Sketchup.read_default('DabinDoorFit', 'back_proj_mm', 12.0).to_f
  end

  # 문선(몰딩) 높이 방식: auto = 실제 천장·벽 꼭대기까지 자동, manual = 입력한 치수(바닥에서 mm)
  def self.mold_mode
    Sketchup.read_default('DabinDoorFit', 'mold_mode', 'auto').to_s == 'manual' ? 'manual' : 'auto'
  end

  def self.ceiling_mm
    Sketchup.read_default('DabinDoorFit', 'ceiling_mm', 2400.0).to_f
  end

  # 문 높이(mm): 적어 두면 소스 문의 문틀·문짝 높이를 이 치수로 바꿔 넣는다 (문 위는 막지 않는다). 비워 두면(0) 소스 원래 높이 그대로
  def self.door_mm
    v = Sketchup.read_default('DabinDoorFit', 'door_mm', 0.0).to_f
    v >= 1800.0 && v <= 3000.0 ? v : 0.0
  end

  # 실제로 들어갈 문 높이 (스케치업 길이). 소스로 넣는 문이고 문 높이를 적어 두었으면 그 높이(개구부가 더 낮으면 개구부 높이), 아니면 개구부 높이
  def self.shown_h(style, fit)
    h = fit[:h].to_f
    return h if style.nil? || style[:kind] == :draw || style[:kind] == :gen
    cap = door_mm.mm.to_f
    cap > 0.0 && cap < h ? cap : h
  end

  GLASS_TYPES = %w[투명 브론즈 다크그레이 모루 미스트] unless defined?(GLASS_TYPES)

  def self.glass_type
    v = Sketchup.read_default('DabinDoorFit', 'glass', '투명').to_s
    GLASS_TYPES.include?(v) ? v : '투명'
  end

  def self.to_mm(len)
    (len.to_f * 25.4).round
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

  # ---------------------------------------------------------------
  # 소스 등록
  # ---------------------------------------------------------------
  module Register
    def self.tops(model)
      model.entities.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
    end

    def self.source_model?(model, style)
      t = tops(model)
      t.size == 1 && t[0].name.to_s == style[:group_name]
    end

    def self.try_auto(model)
      return unless model
      DabinDoorFit.styles.each do |st|
        next unless st[:file]
        path = DabinDoorFit.style_path(st)
        next if File.exist?(path)
        next if model.path.to_s.empty?
        next unless source_model?(model, st)
        Dir.mkdir(DabinDoorFit.style_dir) unless File.directory?(DabinDoorFit.style_dir)
        ok = model.save_copy(path)
        DabinDoorFit.log("소스 자동 등록 #{st[:id]}: #{ok}") if DabinDoorFit.respond_to?(:log)
      end
    rescue StandardError => e
      DabinDoorFit.log("소스 자동 등록 오류: #{e.message}") if DabinDoorFit.respond_to?(:log)
      nil
    end

    def self.manual(style)
      model = Sketchup.active_model
      if model.path.to_s.empty?
        UI.messagebox('파일을 먼저 저장한 뒤 눌러 주세요.')
        return
      end
      if style[:multi] && !tops(model).any? { |e| e.name.to_s == style[:group_name] }
        UI.messagebox("이 파일에 '#{style[:group_name]}' 이름의 그룹이 없습니다.\n문 소스 파일을 연 상태에서 눌러 주세요.")
        return
      end
      Dir.mkdir(DabinDoorFit.style_dir) unless File.directory?(DabinDoorFit.style_dir)
      ok = model.save_copy(DabinDoorFit.style_path(style))
      UI.messagebox(ok ? "'#{style[:name]}' 소스를 등록했습니다." : '등록하지 못했습니다.')
    end

    class AppObs < Sketchup::AppObserver
      def onOpenModel(model)
        UI.start_timer(2.0, false) { DabinDoorFit::Register.try_auto(model) }
      end
    end
  end

  # ---------------------------------------------------------------
  # 클릭한 곳에서 개구부 읽기
  # ---------------------------------------------------------------
  module Detector
    MIN_W = 300.0; MAX_W = 3000.0     # 개구부 폭 범위(mm)
    MIN_T = 30.0;  MAX_T = 2000.0      # 벽두께 범위(mm)
    MIN_H = 500.0

    def self.door_part?(e)
      e.respond_to?(:get_attribute) && (e.get_attribute('DabinDoorFit', 'door') || e.get_attribute('DabinJungmun', 'door'))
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

    # ray 와 같지만 닿은 점과 함께 닿은 것의 경로도 돌려준다. [점, 경로]
    def self.ray_path(model, start, dir)
      pt = start
      60.times do
        hit = model.raytest([pt, dir])
        return nil unless hit
        path = hit[1] || []
        return [hit[0], path] unless path.any? { |e| door_part?(e) }
        pt = Geo.add(hit[0], Geo.vs(dir, 0.1.mm))
      end
      nil
    end

    # 개구부 한쪽 옆(경첩 쪽 / 손잡이 쪽)에서, 문선·몰딩 날개가 얹힐 벽면이 옆으로 얼마나 있는지 잰다.
    # 옆 벽과 한 면으로 이어진 민자 모서리면 0 이 나온다. 넉넉하면 아주 큰 값.
    # 같은 벽(옆면과 같은 그룹)에 닿았을 때만 믿는다. 가구 같은 다른 물건은 무시한다.
    def self.side_info(model, o, u, n, w, h, t, hinge, jface, jtr)
      inward = hinge ? Geo.vs(u, 1.0) : Geo.vs(u, -1.0)
      outward = Geo.vs(inward, -1.0)
      j = hinge ? o : Geo.add(o, Geo.vs(u, w))
      ten = 10.0.mm.to_f
      if hinge
        face = jface; tr = jtr
      else
        m = Geo.add(j, Geo.vs(inward, ten), Geo.vs(n, -t / 2.0), Geo.vs(Z_AXIS, h * 0.5))
        r = ray_path(model, m, outward)
        return nil unless r && (r[0].distance(m).to_f - ten).abs < 1.0.mm.to_f
        face = r[1].last
        return nil unless face.is_a?(Sketchup::Face)
        tr = Geom::Transformation.new
        r[1][0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      end
      return nil unless face && face.valid?
      parent = face.parent
      big = 1.0e9
      avail = nil
      [3.0.mm.to_f, -(t + 3.0.mm.to_f)].each do |dn|     # 문 쪽 벽면 앞, 반대쪽 벽면 앞
        best = 0.0
        [0.3, 0.5, 0.7].each do |fz|
          st = Geo.add(j, Geo.vs(inward, ten), Geo.vs(n, dn), Geo.vs(Z_AXIS, h * fz))
          r = ray_path(model, st, outward)
          a = big
          if r
            leaf = r[1].last
            a = [r[0].distance(st).to_f - ten, 0.0].max if leaf.is_a?(Sketchup::Face) && leaf.parent == parent
          end
          best = a if a > best
        end
        avail = best if avail.nil? || best < avail
      end
      { hinge: hinge, j: j, inward: inward, face: face, tr: tr, avail: avail }
    rescue StandardError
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

    # 경첩 쪽 옆면 바로 앞의 바닥 높이를 찾는다 (바닥과 벽이 만나는 꼭지점의 높이).
    # 벽이 바닥보다 아래까지 내려가 있어도, 문은 바닥 높이에서 시작해야 한다.
    # 문이 열리는 쪽 모서리에 가까운 자리부터 아래로 재서, 옆면 밑선보다 높은 바닥이 있으면 그 높이를 쓴다.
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

    # 문 위 몰딩이 올라가 닿을 높이: 천장이 있으면 천장 밑, 없으면 벽 꼭대기. 못 찾으면 nil
    def self.top_z(model, o, u, n, w, h, t, face_top)
      z0 = o.z.to_f
      least = z0 + 1800.0.mm.to_f
      zs = z0 + [h.to_f, 1500.0.mm.to_f].min * 0.9
      # 1) 벽 바로 앞(뒤쪽 먼저, 그다음 문 쪽)에서 위로 올려다봐서 닿는 천장
      [-(t + 6.0.mm.to_f), 6.0.mm.to_f].each do |dn|
        q = Geo.add(o, Geo.vs(u, w / 2.0), Geo.vs(n, dn))
        hp = ray(model, Geom::Point3d.new(q.x, q.y, zs), Z_AXIS)
        return hp.z.to_f if hp && hp.z.to_f > least
      end
      # 2) 천장이 없으면 경첩 쪽 벽 몸통을 위에서 내려다본 벽 꼭대기
      q = Geo.add(o, Geo.vs(u, -20.0.mm.to_f), Geo.vs(n, -t / 2.0))
      hp = ray(model, Geom::Point3d.new(q.x, q.y, z0 + 100000.0.mm.to_f), Geom::Vector3d.new(0, 0, -1))
      return hp.z.to_f if hp && hp.z.to_f > least
      face_top > least ? face_top : nil
    rescue StandardError
      nil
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
          cands << { thick: thick, pri: pri, u: u, tv: tv, ts: ts2, zmin: zmin, height: height, w: w, face: f }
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
      # 문 밑선 = 경첩 쪽 바닥과 벽이 만나는 꼭지점 높이 (옆면이 바닥 아래로 더 내려가 있어도 바닥에 맞춘다)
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
      sides = [side_info(model, o, u, n, w, h, t, true, c[:face], tr),
               side_info(model, o, u, n, w, h, t, false, nil, nil)].compact
      { o: o, u: u, n: n, w: w, h: h, t: t, sides: sides,
        top: top_z(model, o, u, n, w, h, t, c[:zmin].to_f + c[:height].to_f) }
    rescue StandardError
      nil
    end
  end

  # ---------------------------------------------------------------
  # 민자 모서리 처리: 문선·몰딩 날개가 얹힐 벽면이 없으면(옆 벽과 한 면으로 이어진 곳)
  # 그 날개 폭만큼 벽 자체를 개구부 안쪽으로 튀어나오게 하고, 문은 그만큼 좁혀서 넣는다.
  # 턱은 바닥 높이에서 인방(개구부 위)까지, 벽 두께 전체로 만든다. 바닥은 건드리지 않는다.
  # ---------------------------------------------------------------
  module Nib
    NIB_MM = 30.0 unless defined?(NIB_MM)

    # [경첩 쪽 날개 폭, 손잡이 쪽 날개 폭] (인치). defn 이 없으면 손잡이 쪽은 경첩 쪽과 같다고 본다(미리보기용)
    def self.wings(style, defn = nil)
      return [0.0, 0.0] if style[:kind] == :gen || style[:mirror_src] || !style[:anchor]
      l = style[:anchor][0].to_f
      return [0.0, 0.0] if l < 1.0
      r = l
      if defn
        bb = defn.bounds
        r = (bb.max.x.to_f - bb.min.x.to_f) * 25.4 - l - style[:open_w].to_f
        r = 0.0 if r < 1.0
        r = 60.0 if r > 60.0
      end
      [l.mm.to_f, r.mm.to_f]
    end

    # 턱이 필요한 쪽들: [[옆면 정보, 튀어나올 길이], ...]
    def self.needs(style, fit, defn = nil)
      wl, wr = wings(style, defn)
      out = []
      (fit[:sides] || []).each do |sd|
        wing = sd[:hinge] ? wl : wr
        next unless wing - sd[:avail].to_f > 1.0.mm.to_f
        # 날개가 얹힐 벽면이 모자라면, 벽 턱이 모두 30mm 가 되게 튀어나오게 한다 (30 고정)
        d = NIB_MM.mm.to_f - sd[:avail].to_f
        out << [sd, d] if d > 1.0.mm.to_f
      end
      out
    end

    # 처음으로 바닥이 시작되는 자리: lo 바로 안쪽에 바닥이 있으면 lo, 없으면 꼭지점 자리(vals) 중 바닥이 시작되는 곳
    def self.bound(vals, lo, hi, dir, probe)
      eps = 0.5.mm.to_f
      return lo if probe.call(lo + dir * eps)
      cand = vals.select { |v| (v - lo) * dir > eps && (hi - v) * dir > eps }.sort_by { |v| (v - lo) * dir }
      cand.find { |v| probe.call(v + dir * eps) }
    end

    # 턱이 들어설 자리의 바닥을 턱 모양만큼 줄인다 (바닥이 벽과 다른 객체일 때).
    # 줄였으면 nil, 못 줄였으면 까닭 글
    def self.cut_floor(model, sd, d, fit)
      n = fit[:n]; t = fit[:t].to_f; j = sd[:j]; inw = sd[:inward]
      z0 = j.z.to_f
      down = Geom::Vector3d.new(0, 0, -1)
      at = lambda { |a, b, z| Geo.add(Geom::Point3d.new(j.x, j.y, z), Geo.vs(inw, a), Geo.vs(n, -b)) }
      top = nil
      [0.5, 0.25, 0.75].each do |fb|
        r = Detector.ray_path(model, at.call(d * 0.5, t * fb, z0 + 20.0.mm.to_f), down)
        next unless r && (r[0].z.to_f - z0).abs < 1.0.mm.to_f && r[1].last.is_a?(Sketchup::Face)
        top = [r, fb]
        break
      end
      return '턱 자리에 바닥이 없음' unless top
      r, fb0 = top
      ff = r[1].last
      fpar = ff.parent
      return '바닥이 벽과 같은 객체' if fpar == sd[:face].parent
      return '같은 바닥이 여러 개 복사돼 있음' if fpar.respond_to?(:instances) && fpar.instances.size > 1
      ftr = Geom::Transformation.new
      r[1][0...-1].each { |e| ftr *= e.transformation if e.respond_to?(:transformation) }
      probe = lambda do |a, b|
        q = Detector.ray_path(model, at.call(a, b, z0 + 20.0.mm.to_f), down)
        !q.nil? && (q[0].z.to_f - z0).abs < 1.0.mm.to_f && q[1].last.is_a?(Sketchup::Face) && q[1].last.parent == fpar
      end
      as = []; bs = []
      fpar.entities.grep(Sketchup::Face).each do |f|
        next unless f.normal.transform(ftr).z.abs > 0.9
        f.vertices.each do |v|
          wp = v.position.transform(ftr)
          next if (wp.z.to_f - z0).abs > 1.0.mm.to_f
          rel = Geom::Vector3d.new(wp.x - j.x, wp.y - j.y, 0)
          a = rel % inw; b = -(rel % n)
          as << a if b > -1.0.mm.to_f && b < t + 1.0.mm.to_f
          bs << b if a > -50.0.mm.to_f && a < d + 50.0.mm.to_f
        end
      end
      bm = t * fb0
      a0 = bound(as, 0.0, d, 1.0, lambda { |a| probe.call(a, bm) })
      return '턱 자리에 바닥이 없음' unless a0
      am = (a0 + d) / 2.0
      b0 = bound(bs, 0.0, t, 1.0, lambda { |b| probe.call(am, b) })
      b1 = bound(bs, t, 0.0, -1.0, lambda { |b| probe.call(am, b) })
      return '바닥 범위를 읽지 못함' unless b0 && b1 && b1 - b0 > 1.0.mm.to_f && d - a0 > 1.0.mm.to_f
      inv = ftr.inverse
      pts = [[a0, b0], [d, b0], [d, b1], [a0, b1]].map { |a, b| at.call(a, b, z0).transform(inv) }
      # 바닥 두께: 윗면 바로 아래에서 내려가 같은 바닥의 아랫면까지
      thick = 0.0
      q = Detector.ray_path(model, at.call(am, (b0 + b1) / 2.0, z0 - 0.2.mm.to_f), down)
      thick = z0 - q[0].z.to_f if q && q[1].last.is_a?(Sketchup::Face) && q[1].last.parent == fpar
      nf = fpar.entities.add_face(pts)
      return '바닥에 면을 만들지 못함' unless nf
      if thick > 0.3.mm.to_f
        nw = nf.normal.transform(ftr)
        len = nw.length.to_f
        nf.pushpull((nw.z >= 0 ? -1.0 : 1.0) * thick / len)
      else
        eds = nf.edges
        nf.erase!
        eds.each { |e| e.erase! if e.valid? && e.faces.empty? }
      end
      nil
    end

    def self.add(model, sd, d, fit)
      face = sd[:face]
      return '옆면 없음' unless face && face.valid?
      par = face.parent
      return '같은 벽이 여러 개 복사돼 있음' if par.respond_to?(:instances) && par.instances.size > 1
      ents = par.entities
      tr = sd[:tr]; inv = tr.inverse
      n = fit[:n]; t = fit[:t].to_f; h = fit[:h].to_f; j = sd[:j]
      # 벽이 바닥보다 아래로 내려가 있으면: 바닥을 턱만큼 줄이고, 턱은 벽 밑에서부터 올린다
      zb = face.vertices.map { |v| v.position.transform(tr).z.to_f }.min
      drop = j.z.to_f - zb
      if drop > 1.0.mm.to_f
        ferr = begin
          cut_floor(model, sd, d, fit)
        rescue StandardError => e
          "#{e.class}: #{e.message}"
        end
        if ferr
          DabinDoorFit.log("바닥 줄이기: 하지 않음 (#{ferr}) - 턱은 바닥 위에서부터 만듦") if DabinDoorFit.respond_to?(:log)
          drop = 0.0
        else
          DabinDoorFit.log('바닥 줄이기: 턱 자리만큼 줄임') if DabinDoorFit.respond_to?(:log)
        end
      else
        drop = 0.0
      end
      jb = Geo.add(j, Geo.vs(Z_AXIS, -drop))
      wpts = [jb, Geo.add(jb, Geo.vs(n, -t)), Geo.add(j, Geo.vs(n, -t), Geo.vs(Z_AXIS, h)), Geo.add(j, Geo.vs(Z_AXIS, h))]
      nf = ents.add_face(wpts.map { |q| q.transform(inv) })
      return '면을 만들지 못함' unless nf
      nw = nf.normal.transform(tr)
      len = nw.length.to_f
      return '면 방향 오류' if len < 1.0e-9
      sign = (nw % sd[:inward]) >= 0 ? 1.0 : -1.0
      nf.pushpull(sign * d / len)
      nil
    end

    # 필요한 쪽에 턱을 만들고, 그만큼 좁힌 개구부 정보를 돌려준다
    def self.apply(model, style, fit, defn)
      out = fit.dup
      needs(style, fit, defn).each do |sd, d|
        side = sd[:hinge] ? '경첩 쪽' : '손잡이 쪽'
        if out[:w].to_f - d < Detector::MIN_W.mm.to_f
          DabinDoorFit.log("벽 턱 #{side}: 개구부가 너무 좁아져 건너뜀") if DabinDoorFit.respond_to?(:log)
          next
        end
        err = begin
          add(model, sd, d, out)
        rescue StandardError => e
          "#{e.class}: #{e.message}"
        end
        if err
          DabinDoorFit.log("벽 턱 #{side}: 만들지 못함 (#{err})") if DabinDoorFit.respond_to?(:log)
          next
        end
        out[:o] = Geo.add(out[:o], Geo.vs(out[:u], d)) if sd[:hinge]
        out[:w] = out[:w].to_f - d
        DabinDoorFit.log("벽 턱 #{side}: #{(d * 25.4).round(1)}mm 튀어나오게 함 (얹힐 벽면 #{(sd[:avail].to_f * 25.4).round(1)}mm)") if DabinDoorFit.respond_to?(:log)
      end
      out
    end
  end

  # ---------------------------------------------------------------
  # 소스를 넣고 크기 맞추기
  # ---------------------------------------------------------------
  module Builder
    def self.shift(p, c)
      Geom::Vector3d.new(p.x > c[:xc] ? c[:dx] : 0.0,
                         p.y < c[:yc] ? c[:dy] : 0.0,
                         p.z > c[:zc] ? c[:dz] : 0.0)
    end

    # a : 이 entities 좌표 -> 소스 좌표 변환
    def self.stretch(ents, a, c)
      inv = a.inverse
      # 호(곡선)로 묶인 선은 점을 옮길 때 따로 한 번 더 움직여 형상이 찢어지므로 먼저 낱개 선으로 푼다
      ents.grep(Sketchup::Edge).each do |e|
        e.explode_curve if e.valid? && e.curve
      end
      verts = {}
      ents.grep(Sketchup::Edge).each { |e| e.vertices.each { |v| verts[v] = true } }
      vlist = []; vecs = []; want = {}
      verts.each_key do |v|
        s = shift(v.position.transform(a), c)
        next if s.length.to_f < 1.0e-6
        lv = s.transform(inv)
        vlist << v
        vecs << lv
        q = v.position
        want[v] = Geom::Point3d.new(q.x.to_f + lv.x.to_f, q.y.to_f + lv.y.to_f, q.z.to_f + lv.z.to_f)
      end
      ents.transform_by_vectors(vlist, vecs) unless vlist.empty?
      # 옮긴 뒤 각 점이 목표 위치에 있는지 확인하고, 어긋난 점은 바로잡는다
      3.times do
        fix_v = []; fix_vec = []
        want.each do |v, target|
          next unless v.valid?
          d = v.position.vector_to(target)
          next if d.length.to_f < 0.01.mm
          fix_v << v
          fix_vec << d
        end
        break if fix_v.empty?
        DabinDoorFit.log("점 보정 #{fix_v.size}개") if DabinDoorFit.respond_to?(:log)
        ents.transform_by_vectors(fix_v, fix_vec)
      end

      subs = ents.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
      tol = 0.5.mm
      subs.each do |g|
        bb = g.definition.bounds
        next if bb.empty?
        b = a * g.transformation
        pts = (0..7).map { |i| bb.corner(i).transform(b) }
        xs = pts.map { |q| q.x.to_f }; ys = pts.map { |q| q.y.to_f }; zs = pts.map { |q| q.z.to_f }
        spans = (xs.min < c[:xc] - tol && xs.max > c[:xc] + tol) ||
                (ys.min < c[:yc] - tol && ys.max > c[:yc] + tol) ||
                (zs.min < c[:zc] - tol && zs.max > c[:zc] + tol)
        xspan = xs.max - xs.min; zspan = zs.max - zs.min
        hardware = xspan < 600.0.mm && zspan < 700.0.mm
        if spans && !hardware
          # 문틀·문짝처럼 절단 위치에 걸친 것: 점만 옮겨서 길이를 바꾼다
          # 다른 곳과 정의를 같이 쓰고 있으면 복사본으로 분리한 뒤 고친다
          g.make_unique if g.definition.instances.size > 1
          stretch(g.definition.entities, a * g.transformation, c)
        else
          # 경첩·손잡이 같은 부속: 크기는 그대로, 위치만 이동
          ctr = Geom::Point3d.new((xs.min + xs.max) / 2.0, (ys.min + ys.max) / 2.0, (zs.min + zs.max) / 2.0)
          s = shift(ctr, c)
          next if s.length.to_f < 1.0e-6
          g.transform!(Geom::Transformation.translation(s.transform(inv)))
        end
      end
    end

    # 몰딩문: 문에서 제일 높은 부분(앞 몰딩 윗선)을 찾아, 그 윗부분을 설정 천장높이(ceil_z)까지 끌어올린다.
    def self.molding_maxz(ents, acc)
      mz = nil
      ents.grep(Sketchup::Edge).each do |e|
        e.vertices.each do |v|
          z = v.position.transform(acc).z.to_f
          mz = z if mz.nil? || z > mz
        end
      end
      ents.each do |g|
        next unless g.is_a?(Sketchup::Group) || g.is_a?(Sketchup::ComponentInstance)
        z = molding_maxz(g.definition.entities, acc * g.transformation)
        mz = z if z && (mz.nil? || z > mz)
      end
      mz
    end

    def self.move_top(ents, acc, ceil_z, band)
      inv = acc.inverse
      vlist = []; vecs = []; seen = {}
      ents.grep(Sketchup::Edge).each do |e|
        e.vertices.each do |v|
          next if seen[v]
          seen[v] = true
          wp = v.position.transform(acc)
          next unless wp.z.to_f > band
          tgt = Geom::Point3d.new(wp.x.to_f, wp.y.to_f, ceil_z).transform(inv)
          d = v.position.vector_to(tgt)
          next if d.length.to_f < 1.0e-6
          vlist << v; vecs << d
        end
      end
      ents.transform_by_vectors(vlist, vecs) unless vlist.empty?
      ents.each do |g|
        next unless g.is_a?(Sketchup::Group) || g.is_a?(Sketchup::ComponentInstance)
        g.make_unique if g.definition.instances.size > 1
        move_top(g.definition.entities, acc * g.transformation, ceil_z, band)
      end
    end

    def self.raise_molding(ents, ceil_z)
      maxz = molding_maxz(ents, Geom::Transformation.new)
      return if maxz.nil?
      band = maxz - 150.0.mm
      move_top(ents, Geom::Transformation.new, ceil_z, band)
    rescue StandardError => e
      DabinDoorFit.log("몰딩 천장 올리기 오류: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    def self.find_stopper(ents, acc)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        bb = e.definition.bounds; b = acc * e.transformation
        pts = (0..7).map { |i| bb.corner(i).transform(b) }
        xs = pts.map { |q| q.x.to_f }; zs = pts.map { |q| q.z.to_f }
        w = xs.max - xs.min; xc = (xs.min + xs.max) / 2.0; zc = (zs.min + zs.max) / 2.0
        if w > 10.0.mm && w < 40.0.mm && zc > 1800.0.mm && xc < 500.0.mm
          return [e.definition, b]
        end
        r = find_stopper(e.definition.entities, b)
        return r if r
      end
      nil
    end

    def self.grp?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    # 다른 문의 문짝(leaf) 안에 9mm 도어스토퍼를 같은 위치로 복사해 넣는다
    # (문짝 안에 넣어야 문을 열 때 같이 회전한다. 늘리기 전에 넣어 함께 늘어난다)
    def self.add_stopper(ents, style, mn)
      path = File.join(DabinDoorFit.style_dir, '9mm_munseon.skp')
      return unless File.exist?(path)
      src = Sketchup.active_model.definitions.load(path)
      return unless src
      g9 = src.entities.find { |e| grp?(e) && e.name.to_s == '9mm 문선' }
      base = g9 ? g9.definition.entities : src.entities
      st = find_stopper(base, Geom::Transformation.new)
      return unless st
      defn, tr = st
      tops = ents.select { |e| grp?(e) }
      top = tops.find { |e| e.name.to_s == style[:group_name] } || tops.first
      return ents.add_instance(defn, tr) unless top
      top.make_unique if top.definition.instances.size > 1
      kids = top.definition.entities.select { |e| grp?(e) }
      if kids.size >= 2
        a = top.transformation
        info = kids.map do |k|
          bb = k.definition.bounds; b = a * k.transformation
          pts = (0..7).map { |i| bb.corner(i).transform(b) }
          xs = pts.map { |q| q.x.to_f }; ys = pts.map { |q| q.y.to_f }; zs = pts.map { |q| q.z.to_f }
          { k: k, w: xs.max - xs.min, vol: (xs.max - xs.min) * (ys.max - ys.min) * (zs.max - zs.min) }
        end
        full = info.map { |h| h[:w] }.max
        cand = info.select { |h| h[:w] < full - 1.0.mm }
        unless cand.empty?
          leaf = cand.max_by { |h| h[:vol] }[:k]
          leaf.make_unique if leaf.definition.instances.size > 1
          local = leaf.transformation.inverse * tr
          leaf.definition.entities.add_instance(defn, local)
          return
        end
      end
      top.definition.entities.add_instance(defn, tr)
    rescue StandardError => e
      DabinDoorFit.log("도어스토퍼 추가 오류: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    # ---------------------------------------------------------------
    # 소스에 입혀 둔 색을 벗겨 기본(색 없는) 상태로 만든다.
    #   문짝·문틀·문선·몰딩처럼 큰 부품만 벗기고, 경첩·손잡이 같은 철물은 그대로 둔다.
    #   철물로 보는 기준: 이름에 철물 낱말이 있거나, 크기가 작은 부품(가장 긴 변 400 미만,
    #   또는 700 미만의 가는 막대). 유리처럼 비치는 재질도 그대로 둔다
    # ---------------------------------------------------------------
    HARDWARE_WORDS = /경첩|힌지|손잡이|핸들|레버|도어락|도어록|락|스토퍼|클로저|실린더|유리|hinge|handle|lever|lock|knob|closer|stopper|glass/i unless defined?(HARDWARE_WORDS)

    def self.clear_mat?(m)
      m && m.respond_to?(:alpha) && m.alpha.to_f < 0.99
    end

    # 금속·고무처럼 원래 제 색이 있어야 하는 재질(스텐 문턱, 손잡이 받침 등): 벗기지 않는다 → 문에 색을 칠해도 같이 칠해지지 않는다
    KEEP_MAT_WORDS = /metal|금속|스텐|스테인|sus|steel|chrome|크롬|니켈|nickel|알루미늄|alumi|고무|rubber/i unless defined?(KEEP_MAT_WORDS)

    def self.keep_mat?(m)
      clear_mat?(m) || (m && m.display_name.to_s =~ KEEP_MAT_WORDS ? true : false)
    end

    # 색이 없는 철물(도어클로저·경첩 등)에는 철물 색을 입혀 둔다 → 문 묶음에 색을 칠해도 철물은 그대로
    def self.lock_hardware(e)
      return if e.material
      m = e.model.materials['다빈 문 철물 Steel']
      unless m
        m = e.model.materials.add('다빈 문 철물 Steel')
        m.color = Sketchup::Color.new(206, 208, 211)
      end
      e.material = m
    rescue StandardError
      nil
    end

    def self.hardware?(e, acc)
      return true if "#{e.name} #{e.definition.name}" =~ HARDWARE_WORDS
      bb = e.definition.bounds
      tr = acc * e.transformation
      pts = (0..7).map { |i| bb.corner(i).transform(tr) }
      d = [:x, :y, :z].map { |k| v = pts.map { |q| q.send(k).to_f }; (v.max - v.min) * 25.4 }.sort.reverse
      d[0] < 400.0 || (d[0] < 700.0 && d[1] < 100.0)
    end

    def self.strip_walk(ents, acc, seen, st, depth)
      ents.grep(Sketchup::Face).each do |f|
        [[f.material, :material=], [f.back_material, :back_material=]].each do |m, setter|
          next unless m
          next if keep_mat?(m)
          st[:mats][m.display_name] = true
          f.send(setter, nil)
          st[:faces] += 1
        end
      end
      ents.each do |e|
        next unless grp?(e)
        if hardware?(e, acc)
          st[:kept] << (e.name.to_s.empty? ? e.definition.name.to_s : e.name.to_s)
          lock_hardware(e)
          next
        end
        if e.material && !keep_mat?(e.material)
          st[:mats][e.material.display_name] = true
          e.material = nil
          st[:parts] += 1
        end
        d = e.definition
        next if seen[d]
        seen[d] = true
        strip_walk(d.entities, acc * e.transformation, seen, st, depth + 1)
      end
    end

    # 방화문 하단 턱: 현관문 하단 턱과 같은 금속 재질을 기본으로 입혀 둔다 (문에 색을 칠해도 턱은 그대로)
    #   문틀(가장 넓은 키 큰 부품) 안에서, 바닥에서 80 안쪽에만 있는 면이 하단 턱이다
    def self.sill_metal(model, defn)
      frame = defn.entities.select { |e| grp?(e) }.select { |e| (e.bounds.max.z - e.bounds.min.z).to_f > 1500.0.mm }
                  .max_by { |e| (e.bounds.max.x - e.bounds.min.x).to_f }
      return unless frame
      m = model.materials['metal_무광']
      unless m
        m = model.materials.add('metal_무광')
        m.color = Sketchup::Color.new(186, 188, 190)
      end
      ents = frame.definition.entities
      z0 = frame.definition.bounds.min.z.to_f
      n = 0
      ents.grep(Sketchup::Face).each do |f|
        next unless f.bounds.max.z.to_f - z0 < 80.0.mm
        f.material = m
        n += 1
      end
      DabinDoorFit.log("방화문 하단 턱: 면 #{n}개에 금속 재질") if DabinDoorFit.respond_to?(:log)
    rescue StandardError => e
      DabinDoorFit.log("방화문 하단 턱 오류: #{e.class}: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    # 현관문 도어락: 소스에는 번호판(바깥쪽 것)이 집 안쪽(도어클로저가 달린 쪽)에, 잠금 손잡이가 있는 안쪽 것이 바깥쪽에 달려 있다 → 두 쪽을 서로 바꾼다.
    #   판과 잠금 손잡이는 반 바퀴 돌려 건너편으로 옮기고(글자가 거울처럼 뒤집히지 않게), 레버와 축은 방향 그대로 건너편으로 옮긴다
    def self.lock_sides(defn)
      lock = nil; acc = nil
      find = lambda do |ents, a|
        ents.each do |e|
          next unless grp?(e)
          b = a * e.transformation
          halves = e.definition.entities.select { |x| grp?(x) }
          if e.definition.name.to_s =~ /smartlock/i && halves.size == 2 && halves.all? { |h| h.definition.entities.count { |x| grp?(x) } >= 3 }
            lock = e; acc = b
            return
          end
          find.call(e.definition.entities, b)
          return if lock
        end
      end
      find.call(defn.entities, Geom::Transformation.new)
      return unless lock
      ld = lock.definition
      done = ld.get_attribute('DabinDoorFit', 'sides').to_i
      return if done >= 2                                                    # 이미 바꾼 소스
      parts = []
      ld.entities.select { |x| grp?(x) }.each do |h|
        h.make_unique if h.definition.instances.size > 1
        ah = acc * h.transformation
        cnt = h.definition.entities.count { |x| grp?(x) }
        h.definition.entities.select { |x| grp?(x) }.each do |q|
          bb = q.definition.bounds; t = ah * q.transformation
          pts = (0..7).map { |i| bb.corner(i).transform(t) }
          xs = pts.map { |v| v.x.to_f }; ys = pts.map { |v| v.y.to_f }; zs = pts.map { |v| v.z.to_f }
          parts << [q, ah, xs.min, xs.max, ys.min, ys.max, zs.max - zs.min, cnt]
        end
      end
      return if parts.empty?
      ymid = (parts.map { |q| q[4] }.min + parts.map { |q| q[5] }.max) / 2.0
      plate = parts.max_by { |q| q[6] }
      xc = (plate[2] + plate[3]) / 2.0
      # 안쪽 것(잠금 손잡이가 있어 부품이 하나 더 많은 쪽)의 판: 소스에는 사진이 좌우로 뒤집혀 입혀져 있어 사진 속 레버가 실제 레버 반대쪽에 보인다 → 이 판은 돌리지 않고 그대로 건너편으로 옮겨 사진을 바로잡는다
      inner = parts.select { |q| q[7] == parts.map { |r| r[7] }.max }.max_by { |q| q[6] }
      rot = Geom::Transformation.rotation(Geom::Point3d.new(xc, ymid, 0), Geom::Vector3d.new(0, 0, 1), Math::PI)
      ref = Geom::Transformation.scaling(Geom::Point3d.new(0, ymid, 0), 1.0, -1.0, 1.0)
      flipx = Geom::Transformation.scaling(Geom::Point3d.new(xc, 0, 0), -1.0, 1.0, 1.0)
      parts.each do |q, ah, x0, x1, _y0, _y1, _zs, _c|
        w = if done == 1                                                     # 앞 버전으로 이미 안팎을 바꾼 소스: 안쪽 판의 사진만 바로잡는다
              q.equal?(inner[0]) ? flipx : nil
            elsif q.equal?(inner[0]) then ref
            else ((x0 + x1) / 2.0 - xc).abs < 1.0.mm ? rot : ref
            end
        q.transformation = ah.inverse * w * ah * q.transformation if w
      end
      ld.set_attribute('DabinDoorFit', 'sides', 2)
      DabinDoorFit.log("현관문 도어락: 번호판을 바깥쪽으로, 잠금 손잡이를 안쪽으로 바꿈 (부품 #{parts.size}개)") if DabinDoorFit.respond_to?(:log)
    rescue StandardError => e
      DabinDoorFit.log("현관문 도어락 바꾸기 오류: #{e.class}: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    def self.strip_colors(defn)
      st = { faces: 0, parts: 0, kept: [], mats: {} }
      strip_walk(defn.entities, Geom::Transformation.new, { defn => true }, st, 0)
      if DabinDoorFit.respond_to?(:log) && (st[:faces] + st[:parts]) > 0
        DabinDoorFit.log("색 벗김: 면 #{st[:faces]} 부품 #{st[:parts]} | 벗긴 재질 #{st[:mats].keys.first(12).join(', ')} | 그대로 둔 철물 #{st[:kept].uniq.first(20).join(', ')}")
      end
      st
    rescue StandardError => e
      DabinDoorFit.log("색 벗기기 오류: #{e.class}: #{e.message}") if DabinDoorFit.respond_to?(:log)
      nil
    end

    # ---------------------------------------------------------------
    # 문 뒤 상단 도어스토퍼: 9mm 문선 소스에 달린 것을 같은 자리(문짝 손잡이 쪽 위 모서리 기준)에 달아 준다.
    # 문짝 그룹 안에 넣어서 문을 열 때 같이 돈다
    # ---------------------------------------------------------------
    def self.gbox(g, acc)
      bb = g.definition.bounds
      pts = (0..7).map { |i| bb.corner(i).transform(acc) }
      [:x, :y, :z].map { |k| v = pts.map { |q| q.send(k).to_f }; [v.min, v.max] }
    end

    # 문짝 판: 낱선으로 된 범위가 문 크기이고 두께 25~70 인 그룹. [맨 위에서부터의 그룹들, 범위]
    def self.find_panel(ents, acc, chain, depth)
      ents.each do |g|
        next unless grp?(g)
        a = acc * g.transformation
        b = MejiFix.box(g.definition.entities, a)
        if b
          lo, hi, = b
          dx = hi[0] - lo[0]; dy = hi[1] - lo[1]; dz = hi[2] - lo[2]
          return [chain + [g], [lo, hi]] if dx > 500.0.mm && dz > 1500.0.mm && dy > 25.0.mm && dy < 70.0.mm
        end
        next if depth >= 4
        r = find_panel(g.definition.entities, a, chain + [g], depth + 1)
        return r if r
      end
      nil
    end

    # 위쪽에 달린 작은 막대(굵기 10~40, 길이 30~120)를 찾는다. [정의, 놓인 자리, 범위]
    def self.find_top_stopper(ents, acc, ztop, depth)
      ents.each do |g|
        next unless grp?(g)
        a = acc * g.transformation
        r = gbox(g, a)
        dx = r[0][1] - r[0][0]; dy = r[1][1] - r[1][0]; dz = r[2][1] - r[2][0]
        if dx > 10.0.mm && dx < 40.0.mm && dz > 10.0.mm && dz < 40.0.mm && dy > 30.0.mm && dy < 120.0.mm &&
           (r[2][0] + r[2][1]) / 2.0 > ztop - 300.0.mm
          return [g.definition, a, r]
        end
        next if depth >= 5
        f = find_top_stopper(g.definition.entities, a, ztop, depth + 1)
        return f if f
      end
      nil
    end

    def self.add_top_stopper(model, tmp, style)
      path = File.join(DabinDoorFit.style_dir, '9mm_munseon.skp')
      return unless File.exist?(path)
      src = model.definitions.load(path)
      return unless src
      ident = Geom::Transformation.new
      st = find_top_stopper(src.entities, ident, src.bounds.max.z.to_f, 0)
      p9 = find_panel(src.entities, ident, [], 0)
      top = tmp.entities.find { |e| grp?(e) && e.name.to_s == style[:group_name] } || tmp.entities.find { |e| grp?(e) }
      unless st && p9 && top
        DabinDoorFit.log("도어스토퍼: 달지 못함 (스토퍼 #{st ? 'O' : 'X'} 9mm문짝 #{p9 ? 'O' : 'X'})") if DabinDoorFit.respond_to?(:log)
        return
      end
      top.make_unique if top.definition.instances.size > 1
      pt = find_panel(top.definition.entities, top.transformation, [], 0)
      unless pt
        DabinDoorFit.log('도어스토퍼: 문짝을 찾지 못함') if DabinDoorFit.respond_to?(:log)
        return
      end
      sdef, sacc, sr = st
      lo9, hi9 = p9[1]
      lot, hit = pt[1]
      # 9mm 문짝 기준: 손잡이 쪽 끝에서의 거리, 문짝 위에서의 거리, 문짝 앞면에서의 거리를 그대로 옮긴다
      d = Geom::Vector3d.new(hit[0] - hi9[0], hit[1] - hi9[1], hit[2] - hi9[2])
      leaf = pt[0][0]
      leaf.make_unique if leaf.definition.instances.size > 1
      world = Geom::Transformation.translation(d) * sacc
      local = (top.transformation * leaf.transformation).inverse * world
      leaf.definition.entities.add_instance(sdef, local)
      DabinDoorFit.log("도어스토퍼: 달았음 (손잡이 쪽 끝에서 #{DabinDoorFit.to_mm(hi9[0] - (sr[0][0] + sr[0][1]) / 2.0)}, 위에서 #{DabinDoorFit.to_mm(hi9[2] - (sr[2][0] + sr[2][1]) / 2.0)})") if DabinDoorFit.respond_to?(:log)
    rescue StandardError => e
      DabinDoorFit.log("도어스토퍼 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}") if DabinDoorFit.respond_to?(:log)
    end

    def self.build(model, style, fit)
      return DabinDoorFit::Gen.build(model, style, fit) if style[:kind] == :gen
      return DabinDoorFit::Draw.build(model, style, fit) if style[:kind] == :draw
      dm = DabinDoorFit.door_mm
      dh = dm > 0.0 ? [dm.mm.to_f, fit[:h].to_f].min : nil          # 개구부가 더 낮으면 개구부 높이까지만
      build_src(model, style, dh ? fit.merge(door_h: dh) : fit)
    end

    # 문 높이를 바꿀 때 자르는 높이 (소스 좌표). 문 높이의 55~90% 사이에서 꼭짓점이 하나도 없는 가장 넓은 띠의 한가운데
    #   — 그 위쪽(위 경첩 · 윗틀 · 몰딩)은 통째로 오르내리고, 손잡이와 아래쪽은 그대로 있다
    def self.zcut(ents, z0, z1)
      zs = []
      walk = lambda do |es, acc|
        es.grep(Sketchup::Edge).each { |e| e.vertices.each { |v| zs << v.position.transform(acc).z.to_f } }
        es.each do |g|
          next unless g.is_a?(Sketchup::Group) || g.is_a?(Sketchup::ComponentInstance)
          walk.call(g.definition.entities, acc * g.transformation)
        end
      end
      walk.call(ents, Geom::Transformation.new)
      lo = z0 + (z1 - z0) * 0.55; hi = z0 + (z1 - z0) * 0.9
      ks = ([lo, hi] + zs.select { |z| z > lo && z < hi }).sort
      best = nil
      ks.each_cons(2) { |a, b| best = [a, b] if best.nil? || b - a > best[1] - best[0] }
      best ||= [lo, hi]
      (best[0] + best[1]) / 2.0
    end

    def self.build_src(model, style, fit)
      path = DabinDoorFit.style_path(style)
      unless File.exist?(path)
        UI.messagebox("'#{style[:name]}' 소스가 아직 등록되지 않았습니다.\n문 소스 파일을 연 뒤\n확장 프로그램 > 다빈 문 넣기 > 현재 파일을 소스로 등록\n을 눌러 주세요.")
        return false
      end
      model.start_operation('문 넣기', true)
      defn = model.definitions.load(path)
      raise '소스를 불러오지 못했습니다.' unless defn
      if style[:multi] && style[:group_name]
        g = defn.entities.find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.name.to_s == style[:group_name] }
        raise "'#{style[:group_name]}' 문을 소스에서 찾지 못했습니다." unless g
        defn = g.definition
      end
      strip_colors(defn)
      sill_metal(model, defn) if style[:id] == 'banghwa'
      lock_sides(defn) if style[:id] == 'hyeongwan'
      mn = defn.bounds.min
      # 불러온 소스가 원본 크기 그대로인지 확인 (이 파일 안에서 이미 변형된 소스가 대신 잡히는 경우를 막음)
      if style[:size]
        bb = defn.bounds
        got = [bb.max.x - bb.min.x, bb.max.y - bb.min.y, bb.max.z - bb.min.z].map { |v| v.to_f }
        bad = (0..2).any? { |i| (got[i] - style[:size][i].mm).abs > 1.0.mm }
        if bad
          model.abort_operation
          DabinDoorFit.log("소스 변형 감지: #{got.map { |v| DabinDoorFit.to_mm(v) }.inspect}") if DabinDoorFit.respond_to?(:log)
          UI.messagebox("이 파일 안에 예전 버전으로 넣은 문이 남아 있어서 소스 크기가 틀어져 있습니다.\n\n1) 이 파일에 넣어 둔 문을 모두 지우고\n2) 창 > 모델 정보 > 통계 > '사용하지 않는 항목 삭제'를 누른 뒤\n3) 다시 넣어 주세요.\n\n(새 파일에서는 이 문제가 생기지 않습니다.)")
          return false
        end
      end
      # 민자 모서리: 문선·몰딩이 벽 속으로 들어가지 않게 벽 턱을 먼저 만들고, 그만큼 좁힌 자리에 넣는다
      fit = Nib.apply(model, style, fit, defn)
      ax = mn.x.to_f + style[:anchor][0].mm
      ay = mn.y.to_f + style[:anchor][1].mm
      az = mn.z.to_f + style[:anchor][2].mm
      back = DabinDoorFit.back_proj_mm.mm
      # 높이: 문 높이를 적어 두었을 때만 바꾼다 (비워 두면 소스 높이 그대로)
      dz = fit[:door_h] ? fit[:door_h].to_f - style[:open_h].mm : 0.0
      tall = dz.abs > 0.5.mm
      c = {
        xc: mn.x.to_f + style[:xc].mm,
        yc: mn.y.to_f + style[:yc].mm,
        zc: tall ? zcut(defn.entities, mn.z.to_f, mn.z.to_f + style[:open_h].mm) : mn.z.to_f + style[:zc].mm,
        dx: fit[:w].to_f - style[:open_w].mm,
        dz: dz,
        dy: (style[:anchor][1].mm - fit[:t].to_f - back) - style[:y_back].mm
      }
      u = fit[:u]; n = fit[:n]; o = fit[:o]
      base = Geom::Transformation.new([u.x.to_f, u.y.to_f, u.z.to_f, 0.0,
                                       n.x.to_f, n.y.to_f, n.z.to_f, 0.0,
                                       0.0, 0.0, 1.0, 0.0,
                                       o.x.to_f, o.y.to_f, o.z.to_f, 1.0])
      tr = base * Geom::Transformation.translation(Geom::Vector3d.new(-ax, -ay, -az))
      # 원본 소스는 건드리지 않고 항상 복사본을 만들어 그 복사본만 늘린다
      inst = model.entities.add_instance(defn, tr)
      keeper = model.entities.add_instance(defn, tr)
      inst.make_unique
      keeper.erase!
      tmp = inst.definition
      raise '소스 복사본을 만들지 못했습니다.' if tmp == defn
      if style[:mirror_src]
        cx = (defn.bounds.min.x.to_f + defn.bounds.max.x.to_f) / 2.0
        refl = Geom::Transformation.scaling(Geom::Point3d.new(cx, 0.0, 0.0), -1.0, 1.0, 1.0)
        tmp.entities.to_a.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          e.transformation = refl * e.transformation
        end
      end
      add_stopper(tmp.entities, style, mn) if style[:add_stopper]
      stretch(tmp.entities, Geom::Transformation.new, c)
      if style[:molding_top]
        # 몰딩 윗부분은 실제 천장(없으면 벽 꼭대기)까지 올린다. 못 찾았을 때만 설정의 천장 높이를 쓴다
        rise = fit[:top] && DabinDoorFit.mold_mode == 'auto' ? fit[:top].to_f - fit[:o].z.to_f : nil
        rise = nil if rise && rise <= 0
        ceil_z = mn.z.to_f + (rise || DabinDoorFit.ceiling_mm.mm.to_f)
        DabinDoorFit.log("몰딩 높이: #{rise ? "바닥에서 #{DabinDoorFit.to_mm(rise)} (자동)" : "입력 치수 #{DabinDoorFit.ceiling_mm.round}"}") if DabinDoorFit.respond_to?(:log)
        raise_molding(tmp.entities, ceil_z)
      end
      MejiFix.apply(tmp, style) if style[:id] == 'meji'
      add_top_stopper(model, tmp, style) if style[:top_stopper]
      Handle.apply(model, tmp, style)
      Swing.tag(tmp, style, mn)
      inst.explode
      begin
        model.definitions.remove(tmp) if tmp != defn && tmp.valid? && tmp.instances.empty? && model.definitions.respond_to?(:remove)
      rescue StandardError
        nil
      end
      model.commit_operation
      DabinDoorFit.log("넣기 완료: 폭 #{DabinDoorFit.to_mm(fit[:w])} 높이 #{tall ? "#{DabinDoorFit.to_mm(fit[:door_h])} (자른 높이 #{DabinDoorFit.to_mm(c[:zc] - mn.z.to_f)})" : "소스 그대로 #{style[:open_h].round}"} 벽 #{DabinDoorFit.to_mm(fit[:t])}") if DabinDoorFit.respond_to?(:log)
      true
    rescue StandardError => e
      model.abort_operation
      DabinDoorFit.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(6).join(' | ')}") if DabinDoorFit.respond_to?(:log)
      UI.messagebox("문을 넣지 못했습니다.\n#{e.class}: #{e.message}\n#{(e.backtrace || []).first(3).join("\n")}")
      false
    end

  end

  # ---------------------------------------------------------------
  # 옆 메지문 문틀 보정 (넣을 때마다 복사본에만 적용, 소스 파일은 그대로)
  #   1) 손잡이 쪽 세로 문틀에 빠져 있는 문턱(스토퍼 턱 5mm)을 위쪽 턱에서 바닥까지 내려, 경첩 쪽과 같은 모양으로 맞춘다
  #   2) 메지 바닥면(문틀 뒤 9mm 홈)이 두께 없는 면이라 벽면과 겹쳐 보이므로, 손잡이 쪽·위쪽도 경첩 쪽처럼 1mm 두께를 준다
  # ---------------------------------------------------------------
  module MejiFix
    M = 1.0 / 25.4 unless defined?(M)
    TAB_MM = 1.0 unless defined?(TAB_MM)      # 메지 바닥면 두께
    GROOVE_MM = 9.0 unless defined?(GROOVE_MM) # 메지 홈 깊이

    def self.grp?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    def self.box(ents, acc)
      lo = nil; hi = nil; n = 0
      ents.grep(Sketchup::Edge).each do |e|
        n += 1
        e.vertices.each do |v|
          q = v.position.transform(acc)
          c = [q.x.to_f, q.y.to_f, q.z.to_f]
          lo = lo ? (0..2).map { |i| [lo[i], c[i]].min } : c
          hi = hi ? (0..2).map { |i| [hi[i], c[i]].max } : c
        end
      end
      lo ? [lo, hi, n] : nil
    end

    # 문틀 덩어리: 폭·높이가 문 크기이고 깊이도 있는 것 중 선이 제일 많은 그룹. [entities, 좌표 변환, 범위]
    def self.find_frame(ents, acc, depth, best)
      ents.each do |g|
        next unless grp?(g)
        a = acc * g.transformation
        b = box(g.definition.entities, a)
        if b
          lo, hi, n = b
          if hi[0] - lo[0] > 600 * M && hi[2] - lo[2] > 1500 * M && hi[1] - lo[1] > 100 * M &&
             g.definition.instances.size == 1 && (best[0].nil? || n > best[0][3])
            best[0] = [g.definition.entities, a, [lo, hi], n]
          end
        end
        find_frame(g.definition.entities, a, depth + 1, best) if depth < 3 && g.definition.instances.size == 1
      end
      best[0]
    end

    def self.fpts(f, acc)
      f.vertices.map { |v| q = v.position.transform(acc); [q.x.to_f, q.y.to_f, q.z.to_f] }
    end

    # 면을 want(문 좌표 기준 방향) 쪽으로 dist 만큼 민다
    def self.push(f, acc, want, dist, copy)
      nw = f.normal.transform(acc)
      len = nw.length.to_f
      return false if len < 1.0e-9
      sign = (nw % want) >= 0 ? 1.0 : -1.0
      f.pushpull(sign * dist / len, copy)
      true
    end

    def self.apply(tmp, style)
      top = tmp.entities.find { |e| grp?(e) && e.name.to_s == style[:group_name] } || tmp.entities.find { |e| grp?(e) }
      unless top
        DabinDoorFit.log('메지문 보정: 문 그룹을 찾지 못함') if DabinDoorFit.respond_to?(:log)
        return
      end
      top.make_unique if top.definition.instances.size > 1
      fr = find_frame(top.definition.entities, Geom::Transformation.new, 0, [nil])
      unless fr
        DabinDoorFit.log('메지문 보정: 문틀을 찾지 못함') if DabinDoorFit.respond_to?(:log)
        return
      end
      ents, acc, bb = fr
      lo, hi = bb
      xc = (lo[0] + hi[0]) / 2.0
      done = []
      # 1) 손잡이 쪽 문턱: 위쪽 턱 밑면에서, 세로 턱이 빠져 있는 끝(폭 5쯤)을 잘라 바닥까지 내린다
      big = ents.grep(Sketchup::Face).find do |f|
        next false unless f.normal.transform(acc).z.abs > 0.99
        ps = fpts(f, acc)
        xs = ps.map { |q| q[0] }; ys = ps.map { |q| q[1] }; z = ps[0][2]
        xs.max - xs.min > 300 * M && ys.max - ys.min > 100 * M && z < hi[2] - 5 * M && z > hi[2] - 30 * M
      end
      if big
        ps = fpts(big, acc)
        z = ps[0][2]
        ys = ps.map { |q| q[1] }
        xs = ps.map { |q| q[0] }.sort
        ends = nil
        [[xs.first, 1.0], [xs.last, -1.0]].each do |xe, dir|
          xi = xs.find { |x| ((x - xe) * dir).between?(3 * M, 8 * M) }
          ends = [xe, xi] if xi
        end
        if ends
          xe, xi = ends
          inv = acc.inverse
          ents.add_line(Geom::Point3d.new(xi, ys.min, z).transform(inv), Geom::Point3d.new(xi, ys.max, z).transform(inv))
          rg = [[[xe, xi].min, [xe, xi].max], [ys.min, ys.max]]
          tol = 0.1 * M
          small = ents.grep(Sketchup::Face).find do |f|
            next false unless f.normal.transform(acc).z.abs > 0.99
            fpts(f, acc).all? do |q|
              (q[2] - z).abs < tol && q[0] >= rg[0][0] - tol && q[0] <= rg[0][1] + tol &&
                q[1] >= rg[1][0] - tol && q[1] <= rg[1][1] + tol
            end
          end
          if small && push(small, acc, Geom::Vector3d.new(0, 0, -1), z - lo[2], false)
            done << '손잡이 쪽 문턱'
            # 새로 생긴 턱 둘레에 남는, 한 면 위의 쓸데없는 선을 지운다
            ents.grep(Sketchup::Edge).each do |e|
              next unless e.valid? && e.faces.size == 2
              next unless (e.faces[0].normal % e.faces[1].normal) > 0.9999
              inside = e.vertices.all? do |v|
                q = v.position.transform(acc)
                q.x.to_f >= rg[0][0] - tol && q.x.to_f <= rg[0][1] + tol &&
                  q.y.to_f >= rg[1][0] - tol && q.y.to_f <= rg[1][1] + tol
              end
              e.erase! if inside
            end
          end
        end
      end
      # 2) 메지 바닥면: 두께 없는 쪽(손잡이 쪽·위쪽)에 1mm 두께를 준다
      ylim = lo[1] + (GROOVE_MM + 0.5) * M
      side = { lo: [], hi: [] }
      outer = []     # 문틀 몸통 바깥면(벽에 닿는 면)의 x 자리
      ents.grep(Sketchup::Face).each do |f|
        next unless f.normal.transform(acc).x.abs > 0.99
        ps = fpts(f, acc)
        zs = ps.map { |q| q[2] }
        next unless zs.max - zs.min > 1000 * M
        if ps.all? { |q| q[1] <= ylim }
          side[ps[0][0] < xc ? :lo : :hi] << [f, ps[0][0]]
        elsif ps.any? { |q| q[1] <= ylim + 1 * M }
          outer << ps[0][0]
        end
      end
      side.each do |k, arr|
        next if arr.empty?
        next unless arr.map { |_, x| (x / (0.1 * M)).round }.uniq.size == 1
        # 메지 바닥면이 문틀 바깥면과 한 면(두께 없음)일 때만 두께를 준다. 이미 안쪽으로 나와 있으면 그대로 둔다.
        # 메지 자리(문틀 뒤 홈)에 있는 점들 중 가장 바깥쪽 자리와 같은 면이어야 두께가 없는 것이다
        txs = []
        ents.grep(Sketchup::Edge).each do |e|
          e.vertices.each do |v|
            q = v.position.transform(acc)
            next unless q.y.to_f <= ylim
            next unless (k == :lo) == (q.x.to_f < xc)
            txs << q.x.to_f
          end
        end
        xo = k == :lo ? txs.min : txs.max
        next unless xo && (xo - arr[0][1]).abs < 0.05 * M
        want = Geom::Vector3d.new(k == :lo ? 1 : -1, 0, 0)
        arr.each { |f, _| push(f, acc, want, TAB_MM * M, true) if f.valid? }
        done << '세로 메지 두께'
      end
      heads = []
      ents.grep(Sketchup::Face).each do |f|
        next unless f.normal.transform(acc).z.abs > 0.99
        ps = fpts(f, acc)
        next unless ps.all? { |q| q[1] <= ylim && q[2] > hi[2] - 10 * M }
        xs = ps.map { |q| q[0] }
        next unless xs.max - xs.min > 300 * M
        heads << [f, ps[0][2]]
      end
      if !heads.empty? && heads.map { |_, z| (z / (0.1 * M)).round }.uniq.size == 1
        heads.each { |f, _| push(f, acc, Geom::Vector3d.new(0, 0, -1), TAB_MM * M, true) if f.valid? }
        done << '위쪽 메지 두께'
      end
      DabinDoorFit.log("메지문 보정: #{done.empty? ? '바꿀 곳 없음' : done.join(', ')}") if DabinDoorFit.respond_to?(:log)
    rescue StandardError => e
      DabinDoorFit.log("메지문 보정 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}") if DabinDoorFit.respond_to?(:log)
    end
  end

  # ---------------------------------------------------------------
  # 루비가 직접 그리는 문: 스텝도어 · 히든도어 (영림 카탈로그 구조도 기준)
  #   문 좌표: x = 경첩 쪽에서 손잡이 쪽, y = 문 여는 쪽(벽 앞)이 +, 벽 두께는 y 0 ~ -t, z = 위
  #
  #   스텝도어: 양옆에만 문틀(30T, 벽 두께만큼), 위 문틀 없음. 문짝 35T, 문 위는 같은 면의 인방 판으로 막고
  #             문과 인방 사이에 스텝 이음선. 문 뒤에 18T 문틀 마감재(문이 닿는 턱)
  #   히든도어: 문짝 45T, 앞면이 벽면과 같은 면, 둘레 5mm 틈. 가장자리 15x12 턱이 알루미늄 문틀을 덮는다
  # ---------------------------------------------------------------
  module Draw
    STEP_H = 2100.0                        # 스텝도어 문 높이 (고정)

    def self.box(ents, x0, x1, y0, y1, z0, z1)
      return nil if x1 - x0 < 0.1 || y1 - y0 < 0.1 || z1 - z0 < 0.1
      pts = [[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0]].map { |x, y, z| Geom::Point3d.new(x.mm, y.mm, z.mm) }
      f = ents.add_face(pts)
      f.reverse! if f.normal.z < 0
      f.pushpull((z1 - z0).mm)
      f
    end

    def self.part(ents, name)
      g = ents.add_group
      g.name = name
      yield g.entities
      g
    end

    # 문짝 앞뒤에 손잡이(도무스 909SS)를 단다. cx = 받침 중심, yf / yb = 문짝 앞면 / 뒷면
    # 스텝도어·히든도어에 달 손잡이: 선택창에서 고른 것. '기본'이면 도무스 782NI(히든 도어 손잡이)
    def self.handle_key
      k = Handle.current
      k == 'default' ? 'domus782' : k
    end

    def self.handles(model, ents, cx, yf, yb, zc)
      d = Handle.definition(model, handle_key)
      [[yf, 1.0], [yb, -1.0]].each do |y, out|
        t = Geom::Transformation.axes(Geom::Point3d.new(cx.mm, y.mm, zc.mm), Geom::Vector3d.new(-1, 0, 0),
                                      Geom::Vector3d.new(0, 0, 1), Geom::Vector3d.new(0, out, 0))
        ents.add_instance(d, t)
      end
    rescue StandardError => e
      DabinDoorFit.log("그리는 문 손잡이 오류: #{e.class}: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    # 도무스 숨은경첩 208 한쪽: x 평면에 묻히는 판(70x16, 양 끝 둥글게) + 양 끝 접시머리 나사 + 가운데 홈과 겹판(관절).
    # dir = 판이 보이는 방향(+1 / -1). 닫으면 문과 문틀 사이 틈 속에 숨는다
    def self.hinge_half(ents, x, dir, yc, zc, mat, dark, mid)
      hw = 8.0; hh = 35.0; pt = 0.5
      pts = []
      (0..12).each { |i| a = Math::PI * i / 12.0; pts << [yc + hw * Math.cos(a), zc + (hh - hw) + hw * Math.sin(a)] }
      (0..12).each { |i| a = Math::PI + Math::PI * i / 12.0; pts << [yc + hw * Math.cos(a), zc - (hh - hw) + hw * Math.sin(a)] }
      f = ents.add_face(pts.map { |y, z| Geom::Point3d.new(x.mm, y.mm, z.mm) })
      f.pushpull(((f.normal.x * dir) >= 0 ? 1.0 : -1.0) * pt.mm)
      ents.grep(Sketchup::Face).each { |q| q.material = mat; q.back_material = mat }
      top = x + dir * pt
      # 판 테두리 선(앞·뒤 한 바퀴)만 보이게 남기고, 뒤에 만드는 나사·홈·겹판의 잔선은 모두 숨긴다
      outline = {}
      ents.grep(Sketchup::Edge).each { |e| outline[e.entityID] = true if (e.start.position.x - e.end.position.x).abs < 1.0e-6 }
      sink = lambda do |poly, depth, m|
        c = ents.add_face(poly.map { |y, z| Geom::Point3d.new(top.mm, y.mm, z.mm) })
        next nil unless c
        c.material = m; c.back_material = m
        c.pushpull(((c.normal.x * dir) >= 0 ? -1.0 : 1.0) * depth.mm) if depth > 0
        c
      end
      # 접시머리 나사: 둥근 자리(조금 들어감) 안에 나사 머리
      [26.5, -26.5].each do |dz|
        sink.call((0...16).map { |i| a = Math::PI * i / 8.0; [yc + 3.4 * Math.cos(a), zc + dz + 3.4 * Math.sin(a)] }, 0.2, mid)
      end
      # 가운데 홈
      sink.call([[yc - 5.5, zc - 14.5], [yc + 5.5, zc - 14.5], [yc + 5.5, zc + 14.5], [yc - 5.5, zc + 14.5]], 0.35, dark)
      # 홈 안의 겹판(관절) 8장: 위아래로 쌓인 얇은 판이 옆에서 보이는 모습
      n = 8; bh = 29.0 / n
      n.times do |i|
        z0 = zc - 14.5 + i * bh + 0.3; z1 = z0 + bh - 0.6
        bx = [top - dir * 0.34, top - dir * 0.08].sort
        before = ents.grep(Sketchup::Face)
        box(ents, bx[0], bx[1], yc - 5.0, yc + 5.0, z0, z1)
        (ents.grep(Sketchup::Face) - before).each { |q| m = i.even? ? mat : mid; q.material = m; q.back_material = m }
      end
      # 필요 없는 선 지우기: 둥근 곳의 줄은 부드럽게, 나머지 자잘한 선은 숨김 (색 차이로만 보이게)
      ents.grep(Sketchup::Edge).each do |e|
        next if outline[e.entityID]
        if e.faces.size == 2
          dt = (e.faces[0].normal % e.faces[1].normal).abs
          if dt > 0.9
            e.soft = true
            e.smooth = true
            next
          end
        end
        e.hidden = true
      end
    end

    # 숨은 경첩 3개: 문짝 옆면(문짝과 같이 돈다)과 문틀 면에 한 쌍씩
    def self.hinges(model, top_ents, leaf_ents, x_door, x_frame, yc, zs)
      mat = Handle.mat(model, '도무스 경첩 스텐', [206, 208, 211])
      mid = Handle.mat(model, '도무스 경첩 스텐 어두운 쪽', [160, 162, 166])
      dark = Handle.mat(model, '도무스 경첩 홈', [52, 52, 56])
      zs.each do |z|
        part(leaf_ents, '도무스 숨은경첩 208') { |e| hinge_half(e, x_door, -1.0, yc, z, mat, dark, mid) }
        part(top_ents, '도무스 숨은경첩 208') { |e| hinge_half(e, x_frame, 1.0, yc, z, mat, dark, mid) }
      end
    rescue StandardError => e
      DabinDoorFit.log("그리는 문 경첩 오류: #{e.class}: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    # 문 뒤 상단 도어스토퍼: 9mm 문선 소스에 달린 것을 같은 자리(손잡이 쪽 끝·문 위 기준)에 단다.
    # back = true 면 문짝 뒷면(방 안쪽으로 열리는 문)에 뒤집어 단다
    def self.stopper(model, leaf_ents, x_end, y_face, z_top, back)
      path = File.join(DabinDoorFit.style_dir, '9mm_munseon.skp')
      return unless File.exist?(path)
      src = model.definitions.load(path)
      return unless src
      ident = Geom::Transformation.new
      st = Builder.find_top_stopper(src.entities, ident, src.bounds.max.z.to_f, 0)
      p9 = Builder.find_panel(src.entities, ident, [], 0)
      return unless st && p9
      sdef, sacc, = st
      hi9 = p9[1][1]
      tr = Geom::Transformation.translation(Geom::Vector3d.new(x_end.mm.to_f - hi9[0], y_face.mm.to_f - hi9[1], z_top.mm.to_f - hi9[2]))
      tr *= Geom::Transformation.scaling(Geom::Point3d.new(0, hi9[1], 0), 1, -1, 1) if back
      leaf_ents.add_instance(sdef, tr * sacc)
    rescue StandardError => e
      DabinDoorFit.log("그리는 문 도어스토퍼 오류: #{e.class}: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    # ---- 벽 자체를 고치는 도구 (벽 그룹 안에서 옆면 일부를 당겨 벽을 늘린다) ----
    def self.seam?(e)
      return false unless e.valid?
      fs = e.faces
      return false unless fs.size == 2
      return false if (fs[0].normal % fs[1].normal).abs < 0.999
      pl = fs[0].plane
      v = fs[1].vertices.first.position
      (pl[0] * v.x + pl[1] * v.y + pl[2] * v.z + pl[3]).abs <= 0.01
    rescue StandardError
      false
    end

    # 옆면(sd)에서 깊이 ya~yb(벽 앞면에서 뒤로, mm), 높이 za~zb(바닥에서, mm) 네모를 d(mm)만큼 개구부 안으로 당긴다.
    # 됐으면 nil, 안 됐으면 까닭 글
    def self.wall_push(sd, fit, ya, yb, za, zb, d)
      return '옆면 정보 없음' unless sd && sd[:host]
      return '크기 없음' if yb - ya < 0.5 || zb - za < 0.5 || d < 0.5
      ents = sd[:host]; tr = sd[:tr]; inv = tr.inverse
      n = fit[:n]; j = sd[:j]
      pt = lambda { |y, z| Geo.add(j, Geo.vs(n, -y.mm.to_f), Geo.vs(Z_AXIS, z.mm.to_f)).transform(inv) }
      nf = ents.add_face([pt.call(ya, za), pt.call(yb, za), pt.call(yb, zb), pt.call(ya, zb)])
      return '면을 만들지 못함' unless nf
      nw = nf.normal.transform(tr)
      len = nw.length.to_f
      return '면 방향 오류' if len < 1.0e-9
      nf.pushpull(((nw % sd[:inward]) >= 0 ? 1.0 : -1.0) * d.mm.to_f / len)
      # 당겨 간 끝 면이 맞은편 벽면에 딱 겹치면 속에 묻힌 면이므로 지운다
      if nf.valid?
        c = nf.bounds.center; pl = nf.plane
        dup = ents.grep(Sketchup::Face).find do |f|
          next false if f == nf || !f.valid?
          next false if (f.normal % nf.normal).abs < 0.999
          q = f.vertices.first.position
          next false if (pl[0] * q.x + pl[1] * q.y + pl[2] * q.z + pl[3]).abs > 0.01
          r = f.classify_point(c)
          r == Sketchup::Face::PointInside || r == Sketchup::Face::PointOnEdge || r == Sketchup::Face::PointOnVertex
        end
        nf.erase! if dup
      end
      nil
    rescue StandardError => e
      "#{e.class}: #{e.message}"
    end

    # 벽을 고치기 전에: 벽 그룹(들)과, 원래부터 평평한 면 위에 그어져 있던 선(일부러 나눠 둔 선)을 적어 둔다
    def self.wall_begin(fit)
      keep = {}
      hosts = []
      (fit[:sides] || []).each do |sd|
        f = sd[:face]
        next unless f && f.valid?
        par = f.parent
        next if par.respond_to?(:instances) && par.instances.size > 1
        sd[:host] = par.entities
        hosts << [sd[:host], sd[:tr]] unless hosts.any? { |es, _| es == sd[:host] }
      end
      hosts.each { |es, _| es.grep(Sketchup::Edge).each { |e| keep[e.entityID] = true if seam?(e) } }
      [hosts, keep]
    end

    def self.flat_pair?(a, b)
      return false if (a.normal % b.normal).abs < 0.999
      pl = a.plane
      v = b.vertices.first.position
      (pl[0] * v.x + pl[1] * v.y + pl[2] * v.z + pl[3]).abs <= 0.01
    end

    # 벽을 고친 뒤: 문 자리 안에서, 벽 속에 묻힌 면(겹쳐 생긴 칸막이 면)을 지우고
    # 한 면으로 이어진 곳에 남은 이음선을 지워 벽이 한 덩어리로 보이게 한다. [지운 속면, 지운 이음선]
    def self.wall_end(hosts, keep, fit)
      o = fit[:o]; u = fit[:u]; n = fit[:n]
      w = fit[:w].to_f; t = fit[:t].to_f; h = fit[:h].to_f
      m = 1.0.mm.to_f
      n_in = 0; n_seam = 0
      hosts.each do |es, tr|
        inside = lambda do |e|
          e.vertices.all? do |v|
            q = v.position.transform(tr)
            d = Geom::Vector3d.new(q.x - o.x, q.y - o.y, 0)
            x = d % u; y = d % n; z = q.z.to_f - o.z.to_f
            x > -m && x < w + m && y > -t - m && y < m && z > -m && z < h + m
          end
        end
        4.times do
          hit = false
          es.grep(Sketchup::Edge).each do |e|
            next unless e.valid? && !keep[e.entityID]
            fs = e.faces
            next unless fs.size >= 3 && inside.call(e)
            pair = nil
            fs.combination(2) { |a, b| pair ||= [a, b] if flat_pair?(a, b) }
            next unless pair
            (fs - pair).each do |f|
              next unless f.valid?
              f.erase!
              n_in += 1
              hit = true
            end
          end
          dead = es.grep(Sketchup::Edge).select { |e| e.valid? && !keep[e.entityID] && (seam?(e) || (e.faces.empty? && inside.call(e))) }
          dead.each { |e| e.erase! if e.valid? }
          n_seam += dead.size
          break if !hit && dead.empty?
        end
      end
      [n_in, n_seam]
    end

    HIDDEN_DOOR_H = 2100.0 unless defined?(HIDDEN_DOOR_H)

    def self.build(model, style, fit)
      w = fit[:w].to_f * 25.4; h = fit[:h].to_f * 25.4; t = fit[:t].to_f * 25.4
      model.start_operation('문 넣기', true)
      sides = fit[:sides] || []
      hs = sides.find { |sd| sd[:hinge] }
      ls = sides.find { |sd| !sd[:hinge] }
      hosts, keep = wall_begin(fit)
      notes = []
      top = model.entities.add_group
      top.name = style[:name]
      ents = top.entities
      leaf = nil
      axis = nil
      avec = [0.0, 0.0, 1.0]
      if style[:id] == 'step'
        fr = 30.0; gap = 3.0; dt = 35.0; inset = 5.0
        # 문 높이는 2100 고정. 그 위는 문과 같은 면의 인방 판(스텝도어 모양). 개구부가 2100보다 낮을 때만 문이 개구부에 맞춰 줄어든다
        dh = [STEP_H, h - gap].min
        yf = -inset; yb = -inset - dt
        # 문틀(양옆 30)은 벽 자체를 튀어나오게 해서 만든다. 벽을 못 고치는 쪽만 따로 덩어리로 넣는다
        made = [hs, ls].map do |sd|
          next false unless sd && sd[:host]
          err = begin
            Nib.add(model, sd, fr.mm.to_f, fit)
          rescue StandardError => e
            "#{e.class}: #{e.message}"
          end
          notes << "문틀 #{sd[:hinge] ? '경첩 쪽' : '손잡이 쪽'} 벽으로 못 만듦(#{err})" if err
          err.nil?
        end
        unless made[0] && made[1]
          part(ents, '스텝 문틀') do |e|
            box(e, 0.0, fr, -t, 0.0, 0.0, h) unless made[0]
            box(e, w - fr, w, -t, 0.0, 0.0, h) unless made[1]
          end
        end
        if t > inset + dt + gap + 5.0
          part(ents, '18T 문틀 마감재') do |e|
            box(e, fr, fr + 18.0, -t, yb - gap, 0.0, h)
            box(e, w - fr - 18.0, w - fr, -t, yb - gap, 0.0, h)
          end
        end
        if h - dh > 50.0
          part(ents, '스텝 인방') { |e| box(e, fr, w - fr, yb, yf, dh + gap, h) }
        end
        x0 = fr + gap; x1 = w - fr - gap
        leaf = part(ents, '스텝 도어') { |e| box(e, x0, x1, yb, yf, 5.0, dh) }
        handles(model, leaf.entities, x1 - 60.0, yf, yb, 1000.0)
        hinges(model, ents, leaf.entities, x0, fr, (yf + yb) / 2.0, [250.0, dh / 2.0, dh - 250.0])
        stopper(model, leaf.entities, x1, yf, dh, false)
        axis = [x0, yf]
      else
        # 히든도어: 문 높이 2100. 문 위(인방)와 문 둘레 앞면은 벽 자체를 늘려서 막아, 앞에서 보면 벽과 한 면으로 이어진다.
        # 앞에는 손잡이가 없고 밀고 들어가는 방식(문은 방 안쪽으로 열린다)
        gap = 5.0; dt = 45.0; lap = 12.0; step = 15.0; fw = 20.0
        lipw = fw + step                       # 앞면 벽 살(문틀을 가리는 부분) 폭
        zl = [HIDDEN_DOOR_H + gap, h - lipw].min   # 문 위 틈 윗선
        full = zl + lipw                        # 벽 두께 전체로 막히는 높이
        if hs && hs[:host]
          e1 = h - full > 1.0 ? wall_push(hs, fit, 0.0, t, full, h, w) : nil          # 문 위 인방(벽 두께 전체)
          e2 = wall_push(hs, fit, 0.0, lap, zl, full, w)                               # 문 위 앞면 살
          e3 = wall_push(hs, fit, 0.0, lap, 0.0, zl, lipw)                             # 경첩 쪽 앞면 살
          e4 = ls && ls[:host] ? wall_push(ls, fit, 0.0, lap, 0.0, zl, lipw) : '손잡이 쪽 옆면을 못 찾음'
          [['인방', e1], ['위 앞면', e2], ['경첩 쪽 앞면', e3], ['손잡이 쪽 앞면', e4]].each { |nm, er| notes << "#{nm} 못 만듦(#{er})" if er }
        else
          notes << '벽을 고치지 못함(옆면 정보 없음)'
        end
        part(ents, '히든 알루미늄 문틀') do |e|
          box(e, 0.0, fw, -lap - 45.0, -lap, 0.0, full)
          box(e, w - fw, w, -lap - 45.0, -lap, 0.0, full)
          box(e, fw, w - fw, -lap - 45.0, -lap, full - fw, full)
        end
        leaf = part(ents, '히든 도어') do |e|
          # 앞판(벽면과 같은 면) + 뒤쪽 몸통(가장자리가 15 더 넓어 문틀 턱에 닿는다)
          box(e, lipw + gap, w - lipw - gap, -lap, 0.0, 5.0, zl - gap)
          box(e, fw + 3.0, w - fw - 3.0, -dt, -lap, 5.0, full - fw - 3.0)
        end
        # 방 안쪽에만 손잡이
        begin
          d = Handle.definition(model, handle_key)
          tt = Geom::Transformation.axes(Geom::Point3d.new((w - fw - 3.0 - 60.0).mm, (-dt).mm, 1000.0.mm), Geom::Vector3d.new(-1, 0, 0),
                                         Geom::Vector3d.new(0, 0, 1), Geom::Vector3d.new(0, -1, 0))
          leaf.entities.add_instance(d, tt)
        rescue StandardError => e
          notes << "손잡이 오류(#{e.message})"
        end
        btop = full - fw - 3.0
        hinges(model, ents, leaf.entities, fw + 3.0, fw, (-dt - lap) / 2.0, [250.0, btop / 2.0, btop - 250.0])
        stopper(model, leaf.entities, w - fw - 3.0, -dt, btop, true)
        axis = [fw + 3.0, -dt]
        avec = [0.0, 0.0, -1.0]
      end
      erased = wall_end(hosts, keep, fit)
      leaf.set_attribute('DabinDoorFit', 'leaf', true)
      top.set_attribute('DabinDoorFit', 'v', 2)
      top.set_attribute('DabinDoorFit', 'door', style[:id])
      top.set_attribute('DabinDoorFit', 'axis_pt', [axis[0].mm.to_f, axis[1].mm.to_f, 0.0])
      top.set_attribute('DabinDoorFit', 'axis_vec', avec)
      top.set_attribute('DabinDoorFit', 'angle', 0.0)
      u = fit[:u]; n = fit[:n]; o = fit[:o]
      top.transformation = Geom::Transformation.new([u.x.to_f, u.y.to_f, u.z.to_f, 0.0,
                                                     n.x.to_f, n.y.to_f, n.z.to_f, 0.0,
                                                     0.0, 0.0, 1.0, 0.0,
                                                     o.x.to_f, o.y.to_f, o.z.to_f, 1.0])
      model.commit_operation
      DabinDoorFit.log("넣기 완료(그린 문 #{style[:name]}): 폭 #{w.round} 높이 #{h.round} 벽 #{t.round} | 지운 속면 #{erased[0]} 이음선 #{erased[1]} | #{notes.empty? ? '벽 고치기 모두 됨' : notes.join(', ')}") if DabinDoorFit.respond_to?(:log)
      true
    rescue StandardError => e
      model.abort_operation
      DabinDoorFit.log("그린 문 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}") if DabinDoorFit.respond_to?(:log)
      UI.messagebox("문을 넣지 못했습니다.\n#{e.class}: #{e.message}")
      false
    end
  end

  # ---------------------------------------------------------------
  # 손잡이 고르기: 기본(소스에 달린 것) / 도무스 909SS
  #   도무스 909SS 모양은 handles/domus_909ss.json 에 들어 있어서, 루비만 설치하면 어디서든 만들어진다.
  #   처음 만들 때 handles/도무스 909SS.skp 소스 파일로도 저장해 둔다
  # ---------------------------------------------------------------
  module Handle
    LIST = [%w[default 기본], ['domus782', '도무스 782NI'], ['domus909', '도무스 909SS'], ['dnd_q02', 'dnd 콰트로 02']]
    STYLES = %w[9mm bangmun meji] unless defined?(STYLES)
    # 제품별: 이름, 모양 자료 파일, 색 이름·색, 모든 줄 숨김 여부(전부 둥근 모양이면 true), 모양 버전
    SPEC = {
      'domus909' => { name: '도무스 909SS', file: 'domus_909ss.json', mat: ['도무스 스텐 헤어라인', [198, 200, 202]], all_soft: true, ver: 3 },
      'domus782' => { name: '도무스 782NI', file: 'domus_782ni.json', mat: ['도무스 니켈 무광', [188, 189, 186]], all_soft: true, ver: 1 },
      'dnd_q02' => { name: 'dnd 콰트로 02', file: 'dnd_quattro02.json', mat: ['dnd 사틴 크롬', [192, 194, 197]], all_soft: false, ver: 1 }
    }

    def self.current
      v = Sketchup.read_default('DabinDoorFit', 'handle', 'default').to_s
      LIST.any? { |a| a[0] == v } ? v : 'default'
    end

    def self.dir
      File.join(File.dirname(__FILE__), 'handles')
    end

    def self.mat(model, name, rgb)
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
      end
      m
    end

    # 손잡이 한 개(받침 뒷면 중심이 원점, x = 레버 방향, z = 문 밖)
    def self.definition(model, key = 'domus909')
      sp = SPEC[key] || SPEC['domus909']
      d = model.definitions[sp[:name]]
      return d if d && d.valid? && d.entities.count > 0 && d.get_attribute('DabinDoorFit', 'handle_ver').to_i == sp[:ver]
      require 'json'
      data = JSON.parse(File.read(File.join(dir, sp[:file]), encoding: 'UTF-8'))
      # 예전 모양으로 만들어 둔 것이 있으면 그 자리에서 새로 만든다 (이미 달린 손잡이도 같이 바뀐다)
      if d && d.valid?
        d.entities.clear!
      else
        d = model.definitions.add(sp[:name])
      end
      d.set_attribute('DabinDoorFit', 'handle_ver', sp[:ver])
      ss = mat(model, sp[:mat][0], sp[:mat][1])
      pin = mat(model, '도무스 핀구멍', [35, 35, 38])
      k = 1.0 / 25.4
      data.each do |name, part|
        pm = Geom::PolygonMesh.new(part['v'].size, part['f'].size)
        idx = part['v'].map { |x, y, z| pm.add_point(Geom::Point3d.new(x * k, y * k, z * k)) }
        part['f'].each do |f|
          ids = f.map { |i| idx[i] }
          if name == 'pinhole' || ids.size == 3
            pm.add_polygon(ids) if ids.uniq.size >= 3
          else
            # 휜 네모는 세모 둘로 나눠 넣는다 (나뉜 선은 아래에서 숨긴다)
            (1...ids.size - 1).each do |j|
              tri = [ids[0], ids[j], ids[j + 1]]
              pm.add_polygon(tri) if tri.uniq.size == 3
            end
          end
        end
        m = name == 'pinhole' ? pin : ss
        d.entities.add_faces_from_mesh(pm, 0, m, m)
      end
      # 면과 면 사이의 줄을 숨겨 매끈하게 한다. 전부 둥근 모양(도무스)은 모든 줄을,
      # 각이 있는 모양(dnd)은 완만하게 이어지는 줄만 숨기고 각진 모서리 선은 남긴다
      d.entities.grep(Sketchup::Edge).each do |e|
        next unless e.faces.size == 2
        next unless sp[:all_soft] || (e.faces[0].normal % e.faces[1].normal).abs > 0.80
        e.soft = true
        e.smooth = true
      end
      begin
        d.save_as(File.join(dir, sp[:name] + '.skp'))
      rescue StandardError
        nil
      end
      d
    end

    # 문짝에 달린 기본 손잡이를 떼고 같은 자리(받침 중심)에 고른 손잡이를 앞뒤로 단다
    def self.apply(model, tmp, style)
      return unless current != 'default' && STYLES.include?(style[:id])
      b = Builder
      top = tmp.entities.find { |e| b.grp?(e) && e.name.to_s == style[:group_name] } || tmp.entities.find { |e| b.grp?(e) }
      return unless top
      top.make_unique if top.definition.instances.size > 1
      pt = b.find_panel(top.definition.entities, top.transformation, [], 0)
      unless pt
        DabinDoorFit.log('손잡이: 문짝을 찾지 못함') if DabinDoorFit.respond_to?(:log)
        return
      end
      leaf = pt[0][0]
      leaf.make_unique if leaf.definition.instances.size > 1
      lw = top.transformation * leaf.transformation
      lo, hi = pt[1]
      old = nil; r = nil
      leaf.definition.entities.each do |g|
        next unless b.grp?(g)
        q = b.gbox(g, lw * g.transformation)
        dx = q[0][1] - q[0][0]; dy = q[1][1] - q[1][0]; dz = q[2][1] - q[2][0]
        next unless dx > 90.0.mm && dx < 220.0.mm && dz > 40.0.mm && dz < 100.0.mm && dy > 90.0.mm && dy < 200.0.mm
        old = g; r = q
        break
      end
      unless old
        DabinDoorFit.log('손잡이: 기본 손잡이를 찾지 못해 그대로 둠') if DabinDoorFit.respond_to?(:log)
        return
      end
      dia = r[2][1] - r[2][0]
      zc = (r[2][0] + r[2][1]) / 2.0
      if (r[0][0] + r[0][1]) / 2.0 > (lo[0] + hi[0]) / 2.0
        cx = r[0][1] - dia / 2.0; dir = -1.0
      else
        cx = r[0][0] + dia / 2.0; dir = 1.0
      end
      d = definition(model, current)
      inv = lw.inverse
      old.erase!
      [[hi[1], 1.0], [lo[1], -1.0]].each do |y, out|
        t = Geom::Transformation.axes(Geom::Point3d.new(cx, y, zc), Geom::Vector3d.new(dir, 0, 0),
                                      Geom::Vector3d.new(0, 0, 1), Geom::Vector3d.new(0, out, 0))
        leaf.definition.entities.add_instance(d, inv * t)
      end
      DabinDoorFit.log("손잡이: #{SPEC[current][:name]} 으로 바꿈") if DabinDoorFit.respond_to?(:log)
    rescue StandardError => e
      DabinDoorFit.log("손잡이 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}") if DabinDoorFit.respond_to?(:log)
    end
  end

  # ---------------------------------------------------------------
  # 도구
  # ---------------------------------------------------------------
  class FitTool
    HELP = '경첩이 달릴 쪽 개구부 옆면을, 문이 열리는 쪽 모서리 가까이에서 클릭하세요.'

    def initialize(style)
      @style = style
    end

    def onSetCursor
      @@cursor ||= UI.create_cursor(File.join(File.dirname(__FILE__), 'cursor_fit.png'), 2, 2)
      UI.set_cursor(@@cursor)
    end

    def activate
      @ip = Sketchup::InputPoint.new
      @fit = nil
      Sketchup.status_text = help_text
    end

    def deactivate(view)
      view.invalidate
    end

    def resume(view)
      Sketchup.status_text = help_text
      view.invalidate
    end

    def onCancel(_reason, view)
      @fit = nil
      view.invalidate
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      @fit = Detector.detect(@ip, view.model)
      if @fit
        view.tooltip = "폭 #{DabinDoorFit.to_mm(@fit[:w])} × 높이 #{DabinDoorFit.to_mm(DabinDoorFit.shown_h(@style, @fit))} / 벽 #{DabinDoorFit.to_mm(@fit[:t])}"
      else
        view.tooltip = '개구부 옆면(벽 두께면)에 올려 주세요'
      end
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      @fit = Detector.detect(@ip, view.model)
      if @fit
        Builder.build(view.model, @style, @fit)
        @fit = nil
      else
        UI.beep
      end
      view.invalidate
    end

    def slide?
      @style[:kind] == :gen
    end

    def help_text
      slide? ? '문짝이 모일 쪽 개구부 옆면을, 프레임을 붙일 벽면 모서리 가까이에서 클릭하세요.' : HELP
    end

    def preview_points
      f = @fit
      return nil unless f
      o = f[:o]; u = f[:u]; n = f[:n]; w = f[:w].to_f; h = DabinDoorFit.shown_h(@style, f); t = f[:t].to_f
      p0 = o
      p1 = Geo.add(o, Geo.vs(u, w))
      p2 = Geo.add(p1, Geo.vs(Z_AXIS, h))
      p3 = Geo.add(o, Geo.vs(Z_AXIS, h))
      front = [p0, p1, p2, p3]
      back = front.map { |q| Geo.add(q, Geo.vs(n, -t)) }
      res = { front: front, back: back, arc: [], panels: [], arrow: [], nibs: [] }
      # 민자 모서리라서 벽 턱이 자동으로 생길 자리 (바닥에서 본 네모와 세로선)
      Nib.needs(@style, f).each do |sd, d|
        a0 = sd[:j]
        a1 = Geo.add(a0, Geo.vs(sd[:inward], d))
        b1 = Geo.add(a1, Geo.vs(n, -t))
        b0 = Geo.add(a0, Geo.vs(n, -t))
        res[:nibs] << a0 << a1 << a1 << b1 << b1 << b0 << b0 << a0
        res[:nibs] << a1 << Geo.add(a1, Geo.vs(Z_AXIS, h)) << b1 << Geo.add(b1, Geo.vs(Z_AXIS, h))
      end
      if slide?
        # 바닥에 문짝 3장(어긋난 세 줄)과, 문이 모이는 방향 화살표
        jt = 30.0.mm.to_f; sw = 25.0.mm.to_f
        pw = (w - 2 * jt + 2 * sw) / 3.0
        3.times do |i|
          fd = [85.0, 55.0, 25.0][i].mm.to_f
          x0 = jt + i * (pw - sw)
          a = Geo.add(o, Geo.vs(u, x0), Geo.vs(n, -fd))
          res[:panels] << a << Geo.add(a, Geo.vs(u, pw))
        end
        az = [h * 0.5, 1000.0.mm.to_f].min
        tail = Geo.add(o, Geo.vs(u, w * 0.85), Geo.vs(Z_AXIS, az))
        tip = Geo.add(o, Geo.vs(u, w * 0.15), Geo.vs(Z_AXIS, az))
        hl = [w * 0.08, 80.0.mm.to_f].max
        res[:arrow] = [tail, tip,
                       tip, Geo.add(tip, Geo.vs(u, hl), Geo.vs(Z_AXIS, hl * 0.5)),
                       tip, Geo.add(tip, Geo.vs(u, hl), Geo.vs(Z_AXIS, -hl * 0.5))]
      else
        res[:arc] = (0..12).map do |i|
          ang = i * Math::PI / 24.0
          Geo.add(o, Geo.vs(u, w * Math.cos(ang)), Geo.vs(n, (@style[:id] == 'hidden' ? -1.0 : 1.0) * w * Math.sin(ang)))
        end
      end
      res
    end

    def getExtents
      bb = Geom::BoundingBox.new
      pp = preview_points
      if pp
        (pp[:front] + pp[:back] + pp[:arc] + pp[:panels] + pp[:arrow] + pp[:nibs]).each { |q| bb.add(q) }
      end
      bb
    end

    def draw(view)
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
      pp = preview_points
      return unless pp
      view.line_stipple = ''
      view.line_width = 1
      view.drawing_color = Sketchup::Color.new(120, 120, 120)
      view.draw(GL_LINE_LOOP, pp[:back])
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(230, 60, 40)
      view.draw(GL_LINE_LOOP, pp[:front])
      blue = Sketchup::Color.new(40, 110, 230)
      view.drawing_color = blue
      if slide?
        # 문짝 3장 위치
        view.line_width = 4
        view.draw(GL_LINES, pp[:panels])
        # 문이 밀려서 모이는 방향
        view.line_width = 5
        view.draw(GL_LINES, pp[:arrow])
        # 문이 모이는 쪽
        view.line_width = 7
        view.draw(GL_LINES, [pp[:front][0], pp[:front][3]])
        note = '화살표 쪽으로 열림 (굵은 선 쪽에 문짝이 모임)'
        over = 110 - DabinDoorFit.to_mm(@fit[:t])
        note += "  ※ 벽이 프레임 깊이(110)보다 얇아 반대쪽으로 #{over}mm 나옵니다" if over > 0
      else
        # 문이 열리는 방향
        view.line_width = 2
        view.draw(GL_LINE_STRIP, pp[:arc])
        view.draw(GL_LINES, [pp[:front][0], pp[:arc].last])
        # 경첩 쪽
        view.line_width = 7
        view.draw(GL_LINES, [pp[:front][0], pp[:front][3]])
        note = nil
      end
      unless pp[:nibs].empty?
        view.line_width = 3
        view.drawing_color = Sketchup::Color.new(240, 120, 20)
        view.draw(GL_LINES, pp[:nibs])
        note = '주황색: 민자 모서리 - 벽 턱(30mm)이 자동으로 생기고 바닥이 그만큼 줄어듭니다'
      end
      sc = view.screen_coords(pp[:front][2])
      txt = "#{@style[:name]}  폭 #{DabinDoorFit.to_mm(@fit[:w])} × 높이 #{DabinDoorFit.to_mm(DabinDoorFit.shown_h(@style, @fit))} / 벽 #{DabinDoorFit.to_mm(@fit[:t])}"
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 20, 0), txt)
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 2, 0), note) if note
    end
  end

  # ---------------------------------------------------------------
  # 문 열기/닫기: 넣은 문을 클릭하면 경첩 축을 중심으로 문짝이 돈다
  # ---------------------------------------------------------------
  module Swing
    DICT = 'DabinDoorFit'

    def self.subs(ents)
      ents.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
    end

    # 넣을 때 문 그룹에 경첩 축과 문짝 표시를 남긴다 (tmp: 소스 좌표의 임시 정의)
    def self.tag(tmp, style, mn)
      if style[:no_swing]
        # 열리지는 않지만 '넣은 문'이라는 표시는 남긴다 (인방막기·개구부 인식용)
        nt = subs(tmp.entities).find { |e| e.name.to_s == style[:group_name] } || subs(tmp.entities).first
        if nt
          nt.set_attribute(DICT, 'door', style[:id])
          nt.set_attribute(DICT, 'no_swing', true)
        end
        return
      end
      return unless style[:hinge_axis]
      top = subs(tmp.entities).find { |e| e.name.to_s == style[:group_name] } || subs(tmp.entities).first
      return unless top
      kids = subs(top.definition.entities)
      return if kids.size < 2
      a = top.transformation
      info = kids.map do |k|
        bb = k.definition.bounds
        b = a * k.transformation
        pts = (0..7).map { |i| bb.corner(i).transform(b) }
        xs = pts.map { |q| q.x.to_f }; ys = pts.map { |q| q.y.to_f }; zs = pts.map { |q| q.z.to_f }
        { k: k, w: xs.max - xs.min, h: zs.max - zs.min, vol: (xs.max - xs.min) * (ys.max - ys.min) * (zs.max - zs.min) }
      end
      full = info.map { |h| h[:w] }.max
      full_h = info.map { |h| h[:h] }.max
      if style[:swing_all_but_frame]
        # 문틀(제일 넓은 키 큰 것)만 남기고 나머지(문짝·도어락·손잡이·클로저)를 한 그룹으로 묶어 함께 회전
        frame = info.select { |h| h[:h] > full_h * 0.8 }.max_by { |h| h[:w] }[:k]
        parts = kids.reject { |k| k == frame }
        return if parts.empty?
        leaf = parts.size == 1 ? parts[0] : top.definition.entities.add_group(parts)
      else
        # 문짝 = 키가 큰(=문높이에 가까운) 것 중, 문틀보다 좁은 것 중 제일 좁은 것
        cand = info.select { |h| h[:w] < full - 1.0.mm && h[:h] > full_h * 0.8 }
        cand = info.select { |h| h[:w] < full - 1.0.mm } if cand.empty?
        return if cand.empty?
        leaf = cand.min_by { |h| h[:w] }[:k]
      end
      leaf.set_attribute(DICT, 'leaf', true)
      inv = a.inverse
      pt = Geom::Point3d.new(mn.x.to_f + style[:hinge_axis][0].mm, mn.y.to_f + style[:hinge_axis][1].mm, mn.z.to_f).transform(inv)
      ax = Geom::Vector3d.new(0, 0, 1).transform(inv)
      # 소스 그룹이 좌우 반전된 좌표를 쓰면 회전 방향이 뒤집히므로 축을 반대로 잡는다
      det = (a.xaxis * a.yaxis) % a.zaxis
      ax.reverse! if det < 0
      top.set_attribute(DICT, 'v', 2)
      top.set_attribute(DICT, 'door', style[:id])
      top.set_attribute(DICT, 'axis_pt', [pt.x.to_f, pt.y.to_f, pt.z.to_f])
      top.set_attribute(DICT, 'axis_vec', [ax.x.to_f, ax.y.to_f, ax.z.to_f])
      top.set_attribute(DICT, 'angle', 0.0)
    rescue StandardError => e
      DabinDoorFit.log("문짝 표시 오류: #{e.message}") if DabinDoorFit.respond_to?(:log)
    end

    def self.find_door(view, x, y)
      ph = view.pick_helper
      ph.do_pick(x, y)
      (0...ph.count).each do |i|
        path = ph.path_at(i)
        next unless path
        g = path.find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute(DICT, 'door') }
        return g if g
      end
      nil
    end

    # 슬라이딩 문: 문짝들을 모이는 쪽으로 밀거나 제자리로 돌린다
    def self.toggle_slide(model, door)
      open = door.get_attribute(DICT, 'open') ? true : false
      model.start_operation('문 열기/닫기', true)
      door.make_unique if door.definition.instances.size > 1
      subs(door.definition.entities).each do |pg|
        dx = pg.get_attribute(DICT, 'slide_dx')
        next unless dx
        v = Geom::Vector3d.new(open ? -dx.to_f : dx.to_f, 0, 0)
        pg.transform!(Geom::Transformation.translation(v))
      end
      door.set_attribute(DICT, 'open', !open)
      model.commit_operation
    rescue StandardError => e
      model.abort_operation
      UI.messagebox("문을 움직이지 못했습니다.\n#{e.message}")
    end

    def self.set_angle(model, door, target)
      cur = door.get_attribute(DICT, 'angle', 0.0).to_f
      model.start_operation('문 열기/닫기', true)
      door.make_unique if door.definition.instances.size > 1
      leaf = subs(door.definition.entities).find { |e| e.get_attribute(DICT, 'leaf') }
      raise '문짝을 찾지 못했습니다.' unless leaf
      pt = Geom::Point3d.new(*door.get_attribute(DICT, 'axis_pt'))
      ax = Geom::Vector3d.new(*door.get_attribute(DICT, 'axis_vec'))
      # 이전 버전으로 넣은 문은 회전 방향이 반대로 기록돼 있어 바로잡는다
      if door.get_attribute(DICT, 'v').to_i < 2
        if cur.abs > 0.01
          leaf.transform!(Geom::Transformation.rotation(pt, ax, -cur * Math::PI / 180.0))
          cur = 0.0
        end
        ax.reverse!
        door.set_attribute(DICT, 'axis_vec', [ax.x.to_f, ax.y.to_f, ax.z.to_f])
        door.set_attribute(DICT, 'v', 2)
      end
      if (target - cur).abs > 0.01
        leaf.transform!(Geom::Transformation.rotation(pt, ax, (target - cur) * Math::PI / 180.0))
      end
      door.set_attribute(DICT, 'angle', target)
      model.commit_operation
    rescue StandardError => e
      model.abort_operation
      UI.messagebox("문을 돌리지 못했습니다.\n#{e.message}")
    end
  end

  class SwingTool
    def onSetCursor
      @@cursor ||= UI.create_cursor(File.join(File.dirname(__FILE__), 'cursor_open.png'), 2, 2)
      UI.set_cursor(@@cursor)
    end

    def activate
      @angle = Sketchup.read_default('DabinDoorFit', 'open_angle', 80.0).to_f
      show_help
    end

    def show_help
      Sketchup.status_text = '넣은 문을 클릭하면 열리고, 다시 클릭하면 닫힙니다. 각도를 바꾸려면 숫자를 치고 엔터.'
      Sketchup.vcb_label = '열림 각도'
      Sketchup.vcb_value = @angle.round(1).to_s
    end

    def resume(_view)
      show_help
    end

    def enableVCB?
      true
    end

    def onUserText(text, _view)
      v = text.to_f
      if v > 0 && v <= 180
        @angle = v
        Sketchup.write_default('DabinDoorFit', 'open_angle', v)
      else
        UI.beep
      end
      show_help
    end

    def onLButtonDown(_flags, x, y, view)
      door = Swing.find_door(view, x, y)
      unless door
        UI.beep
        return
      end
      if door.get_attribute(Swing::DICT, 'no_swing')
        UI.beep
        return
      end
      if door.get_attribute(Swing::DICT, 'kind') == 'slide'
        Swing.toggle_slide(view.model, door)
      else
        cur = door.get_attribute(Swing::DICT, 'angle', 0.0).to_f
        Swing.set_angle(view.model, door, cur.abs < 0.01 ? @angle : 0.0)
      end
      view.invalidate
    end
  end

  # 스타일 고르기 창. 고르지 않고 닫으면 nil
  def self.pick_style
    list = styles
    names = list.map { |s| s[:name] }
    last = Sketchup.read_default('DabinDoorFit', 'last_style', names.first).to_s
    last = names.first unless names.include?(last)
    r = UI.inputbox(['문 스타일'], [last], [names.join('|')], '문 넣기')
    return nil unless r
    Sketchup.write_default('DabinDoorFit', 'last_style', r[0].to_s)
    list.find { |s| s[:name] == r[0].to_s }
  end

  # ---------------------------------------------------------------
  # 문 그림이 보이는 스타일 선택창
  # ---------------------------------------------------------------
  module Picker
    def self.esc(t)
      t.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;').gsub('"', '&quot;')
    end

    def self.thumb_data(style)
      png = File.join(DabinDoorFit.style_dir, style[:id] + '.png')
      skp = DabinDoorFit.style_path(style)
      if !File.exist?(png) && skp && File.exist?(skp)
        begin
          Sketchup.save_thumbnail(skp, png)
        rescue StandardError
          nil
        end
      end
      return nil unless File.exist?(png)
      require 'base64'
      'data:image/png;base64,' + Base64.strict_encode64(File.binread(png))
    end

    def self.html(current_id)
      cards = DabinDoorFit.styles.map do |st|
        ready = DabinDoorFit.style_ready?(st)
        img = ready ? thumb_data(st) : nil
        pic = img ? "<img src=\"#{img}\">" : '<div class="noimg">그림 없음</div>'
        cls = 'card' + (st[:id] == current_id ? ' on' : '') + (ready ? '' : ' off')
        note = ready ? '' : '<div class="note">소스 미등록</div>'
        "<div class=\"#{cls}\" id=\"c_#{esc(st[:id])}\" onclick=\"pick('#{esc(st[:id])}')\">#{pic}<div class=\"name\">#{esc(st[:name])}</div>#{note}</div>"
      end.join
      cur_h = DabinDoorFit::Handle.current
      handle_opts = DabinDoorFit::Handle::LIST.map { |id, nm| "<option value=\"#{id}\"#{id == cur_h ? ' selected' : ''}>#{esc(nm)}</option>" }.join
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{margin:0;padding:10px;font-family:'Malgun Gothic',sans-serif;background:#f4f4f4;color:#222;user-select:none}
.tip{font-size:12px;color:#555;margin:0 2px 8px}
.grid{display:flex;flex-wrap:wrap;gap:8px}
.card{width:168px;background:#fff;border:2px solid #d0d0d0;border-radius:8px;padding:6px;cursor:pointer;text-align:center}
.card:hover{border-color:#8ab4f8}
.card.on{border-color:#1a73e8;box-shadow:0 0 0 2px rgba(26,115,232,.25)}
.card.off{opacity:.5}
.card img,.noimg{width:150px;height:150px;object-fit:contain;display:block;margin:0 auto}
.noimg{line-height:150px;font-size:12px;color:#999;background:#eee;border-radius:4px}
.name{font-size:13px;font-weight:bold;margin-top:4px}
.note{font-size:11px;color:#c0392b}
.opt{margin:10px 2px 0;font-size:13px}
.opt select{font-size:13px;padding:2px 6px;margin-left:6px}
</style></head><body>
<div class="tip">문 스타일을 고른 뒤, 개구부의 경첩 쪽 옆면을 클릭하세요.</div>
<div class="grid">#{cards}</div>
<div class="opt">손잡이 <select onchange="sketchup.handle(this.value)">#{handle_opts}</select> <span style="font-size:12px;color:#777">9mm 문선 · 방문 1 · 옆 메지문에 적용</span></div>
<div class="opt">문 높이 <input id="dh" type="number" min="1800" max="3000" placeholder="원래" value="#{DabinDoorFit.door_mm > 0 ? DabinDoorFit.door_mm.round : ''}" style="width:80px;font-size:13px;padding:2px 4px" oninput="sketchup.doorh(this.value)" onchange="sketchup.doorh(this.value)"> mm <span style="font-size:12px;color:#777">적으면 문틀이 이 높이로 들어갑니다 (문 위는 막지 않음) · 비우면 문 원래 높이</span></div>
<div class="opt">천장 높이 <select id="mm" onchange="mold()"><option value="auto"#{DabinDoorFit.mold_mode == 'auto' ? ' selected' : ''}>자동 (천장·벽 꼭대기까지)</option><option value="manual"#{DabinDoorFit.mold_mode == 'manual' ? ' selected' : ''}>치수 입력</option></select>
 <input id="mh" type="number" min="1800" max="6000" value="#{DabinDoorFit.ceiling_mm.round}" style="width:80px;font-size:13px;padding:2px 4px" oninput="mold()" onchange="mold()"> mm <span style="font-size:12px;color:#777">문선(몰딩) 꼭대기가 닿는 높이 · 9mm 문선 · 방문 1 · 옆 메지문</span></div>
<script>
function mold(){ var m=document.getElementById('mm').value, h=document.getElementById('mh'); h.disabled=(m!='manual'); sketchup.mold(m, h.value); }
document.getElementById('mh').disabled=(document.getElementById('mm').value!='manual');
function pick(id){ mark(id); sketchup.pick(id); }
function mark(id){
  var c=document.querySelectorAll('.card'); for(var i=0;i<c.length;i++){c[i].classList.remove('on');}
  var e=document.getElementById('c_'+id); if(e){e.classList.add('on');}
}
</script></body></html>
      HTML
    end

    def self.show(current_id)
      if @dlg && @dlg.visible?
        @dlg.bring_to_front
        return
      end
      @dlg = UI::HtmlDialog.new(dialog_title: '문 스타일 선택', preferences_key: 'DabinDoorFitPicker',
                                width: 460, height: 340, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      @dlg.add_action_callback('pick') { |_ctx, id| DabinDoorFit.use_style(id.to_s) }
      @dlg.add_action_callback('mold') do |_ctx, m, v|
        Sketchup.write_default('DabinDoorFit', 'mold_mode', m.to_s == 'manual' ? 'manual' : 'auto')
        hv = v.to_f
        Sketchup.write_default('DabinDoorFit', 'ceiling_mm', hv) if hv >= 1800 && hv <= 6000
      end
      @dlg.add_action_callback('doorh') do |_ctx, v|
        hv = v.to_f
        if v.to_s.strip.empty?
          Sketchup.write_default('DabinDoorFit', 'door_mm', 0.0)          # 비움 = 개구부 높이대로
        elsif hv >= 1800 && hv <= 3000
          Sketchup.write_default('DabinDoorFit', 'door_mm', hv)
        end
      end
      @dlg.add_action_callback('handle') { |_ctx, v| Sketchup.write_default('DabinDoorFit', 'handle', v.to_s) if DabinDoorFit::Handle::LIST.any? { |a| a[0] == v.to_s } }
      @dlg.add_action_callback('glass') { |_ctx, v| Sketchup.write_default('DabinDoorFit', 'glass', v.to_s) if DabinDoorFit::GLASS_TYPES.include?(v.to_s) }
      @dlg.set_html(html(current_id))
      @dlg.show
    end
  end

  def self.last_style
    id = Sketchup.read_default('DabinDoorFit', 'last_style_id', '').to_s
    styles.find { |s| s[:id] == id } || styles.first
  end

  # 선택창에서 스타일을 골랐을 때
  def self.use_style(id)
    style = styles.find { |s| s[:id] == id }
    return unless style
    Sketchup.write_default('DabinDoorFit', 'last_style_id', style[:id])
    Sketchup.active_model.select_tool(FitTool.new(style))
  end

  # 버튼을 누르면: 스타일 선택창을 띄우고, 마지막에 쓴 스타일로 바로 클릭 도구 시작
  def self.start_tool(_style = nil)
    style = last_style
    begin
      Picker.show(style[:id])
    rescue StandardError => e
      log("선택창 오류: #{e.class}: #{e.message}") if respond_to?(:log)
      style = pick_style
      return unless style
    end
    Sketchup.active_model.select_tool(FitTool.new(style))
  end

  def self.regen_thumbnails
    model = Sketchup.active_model
    view = model.active_view
    cam = view.camera
    se = cam.eye; stg = cam.target; su = cam.up; sp = cam.perspective?
    off = Geom::Transformation.translation(Geom::Vector3d.new(100000.mm, 100000.mm, 0))
    styles.each do |sty|
      next unless sty[:file]
      skp = style_path(sty)
      next unless skp && File.exist?(skp)
      defn = model.definitions.load(skp)
      next unless defn
      inst = model.entities.add_instance(defn, off)
      bb = inst.bounds; ctr = bb.center; diag = bb.diagonal
      dir = Geom::Vector3d.new(-1, -1.3, 0.5); dir.normalize!
      view.camera.perspective = false
      view.camera.set(ctr.offset(dir, diag * 1.3), ctr, Geom::Vector3d.new(0, 0, 1))
      view.zoom(inst)
      png = File.join(style_dir, sty[:id] + '.png')
      File.delete(png) if File.exist?(png)
      view.write_image(filename: png, width: 400, height: 400, antialias: true)
      inst.erase!
    end
    view.camera.perspective = sp
    view.camera.set(se, stg, su)
    view.invalidate
    model.definitions.purge_unused if model.definitions.respond_to?(:purge_unused)
    UI.messagebox("미리보기를 다시 만들었습니다.\n문 넣기 창을 닫았다 다시 열면 보입니다.")
  rescue StandardError => e
    UI.messagebox("미리보기 생성 오류: #{e.message}")
  end

  def self.ask_settings
    r = UI.inputbox(['문 반대쪽 문틀 돌출 (mm)', '천장 높이 (mm) — 몰딩문 윗부분이 닿는 높이'], [back_proj_mm, ceiling_mm], '문 넣기 설정')
    return unless r
    Sketchup.write_default('DabinDoorFit', 'back_proj_mm', r[0].to_f)
    Sketchup.write_default('DabinDoorFit', 'ceiling_mm', r[1].to_f)
  end

  # ---------------------------------------------------------------
  # 관리 기능 (작업용)
  # ---------------------------------------------------------------
  module Admin
    def self.reload
      load File.join(File.dirname(__FILE__), 'tool.rb')
      DabinDoorFit.log('다시 읽기 완료') if DabinDoorFit.respond_to?(:log)
      UI.messagebox('문 넣기: 다시 읽었습니다.')
    rescue Exception => e
      DabinDoorFit.log("다시 읽기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}") if DabinDoorFit.respond_to?(:log)
      UI.messagebox("다시 읽기 오류: #{e.class}: #{e.message}")
    end

    # 지금 열린 파일을 고른 스타일의 소스로 등록
    def self.register_source
      list = DabinDoorFit.styles.select { |s| s[:file] }
      names = list.map { |s| s[:name] }
      r = UI.inputbox(['등록할 문 스타일'], [names.first], [names.join('|')], '문 소스 등록')
      return unless r
      st = list.find { |s| s[:name] == r[0].to_s }
      return unless st
      path = DabinDoorFit.style_path(st)
      if File.exist?(path)
        return unless UI.messagebox("'#{st[:name]}' 소스가 이미 있습니다. 지금 열린 파일로 바꿀까요?", MB_YESNO) == IDYES
      end
      DabinDoorFit::Register.manual(st)
    end

    def self.mm3(pt)
      [pt.x, pt.y, pt.z].map { |v| (v.to_f * 25.4).round(1) }.join(', ')
    end

    def self.walk(ents, depth, out)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        d = e.definition
        bb = e.bounds
        faces = d.entities.grep(Sketchup::Face).size
        edges = d.entities.grep(Sketchup::Edge).size
        kind = e.is_a?(Sketchup::Group) ? '그룹' : '컴포넌트'
        mat = e.material ? e.material.display_name : '-'
        out << "#{'  ' * depth}[#{kind}] 이름='#{e.name}' 정의='#{d.name}' 최소(#{mm3(bb.min)}) 최대(#{mm3(bb.max)}) 면#{faces} 선#{edges} 재질=#{mat}"
        walk(d.entities, depth + 1, out) if depth < 5
      end
    end

    # 열린 파일의 그룹 구조를 _info/structure.txt 로 저장
    def self.dump_structure
      model = Sketchup.active_model
      out = ["파일: #{model.path}", "시각: #{Time.now}", '단위: mm (각 줄의 좌표는 바로 위 그룹 안 기준)', '']
      walk(model.entities, 0, out)
      dir = File.join(File.dirname(__FILE__), '_info')
      Dir.mkdir(dir) unless File.directory?(dir)
      File.open(File.join(dir, 'structure.txt'), 'w:UTF-8') { |f| f.puts(out.join("\n")) }
      DabinDoorFit.log("구조 읽기: #{out.size - 4}줄") if DabinDoorFit.respond_to?(:log)
      UI.messagebox("문 소스 구조를 읽었습니다. (#{out.size - 4}개)\nClaude에게 '구조 읽었어'라고 알려 주세요.")
    rescue StandardError => e
      UI.messagebox("구조 읽기 오류: #{e.message}")
    end

    def self.open_info
      dir = File.join(File.dirname(__FILE__), '_info')
      Dir.mkdir(dir) unless File.directory?(dir)
      UI.openURL('file:///' + dir.tr('\\', '/'))
    end
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)

    m = respond_to?(:menu) ? menu : UI.menu('Extensions').add_submenu('문 넣기')
    tb = UI::Toolbar.new('문 넣기')
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    cmd = UI::Command.new('문 넣기') { DabinDoorFit.start_tool if DabinDoorFit::License.require_license }
    cmd.small_icon = icon
    cmd.large_icon = icon
    cmd.tooltip = '문 넣기 (스타일 선택)'
    cmd.status_bar_text = '문 스타일을 고른 뒤 ' + FitTool::HELP
    tb.add_item(cmd)
    m.add_item(cmd)
    cmd2 = UI::Command.new('문 열기/닫기') { Sketchup.active_model.select_tool(DabinDoorFit::SwingTool.new) if DabinDoorFit::License.require_license }
    icon2 = File.join(File.dirname(__FILE__), 'icon_open.png')
    cmd2.small_icon = icon2
    cmd2.large_icon = icon2
    cmd2.tooltip = '문 열기/닫기'
    cmd2.status_bar_text = '넣은 문을 클릭하면 경첩을 중심으로 열리고 닫힙니다.'
    tb.add_item(cmd2)
    m.add_item(cmd2)
    m.add_item('설정') { DabinDoorFit.ask_settings }
    m.add_item('라이선스 등록') { DabinDoorFit::License.show_dialog }
    m.add_separator
    m.add_item('루비 다시 읽기') { DabinDoorFit::Admin.reload }
    m.add_item('문 소스 등록 (열린 파일)') { DabinDoorFit::Admin.register_source }
    m.add_item('미리보기 재생성') { DabinDoorFit.regen_thumbnails }
    m.add_item('문 소스 구조 읽기') { DabinDoorFit::Admin.dump_structure }
    m.add_item('기록 폴더 열기') { DabinDoorFit::Admin.open_info }
    # 도구모음은 "지난번 상태 되살리기"만 한다 (자리가 잘 유지되는 다빈 벽라인과 같은 방식).
    # show 로 띄우면 스케치업 2025에서는 붙여 둔 자리를 무시하고 화면 가운데에 떠 버린다
    begin
      File.open(File.join(File.dirname(File.dirname(__FILE__)), 'dabin_toolbar_log.txt'), 'a:UTF-8') do |f|
        f.puts("#{Time.now} #{File.basename(File.dirname(__FILE__))} 지난 상태 #{tb.get_last_state}")
      end
    rescue StandardError
      nil
    end
    tb.restore
  end
end
