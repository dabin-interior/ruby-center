# encoding: UTF-8
# 다빈 둘러보기 (DabinTour)
#   바닥에 지나갈 곳을 순서대로 클릭해 두면, 사람 눈높이에서 그 길을 따라 부드럽게 걸으며 집 안을 둘러본다.
#   다빈 문 넣기로 넣은 여닫이문은 다가가면 부드럽게 열리고, 지나가면 닫힌다. 끝에서는 화면이 서서히 어두워진다.
#   스케치업 화면에서 바로 재생하거나, 영상 파일(AVI)로 저장한다.
require 'sketchup.rb'
require 'json'

module DabinTour
  MM = 1.0 / 25.4 unless defined?(MM)
  DICT = 'DabinTour' unless defined?(DICT)
  DD = 'DabinDoorFit' unless defined?(DD)
  JM = 'DabinJungmun' unless defined?(JM)
  DIR = File.dirname(__FILE__) unless defined?(DIR)
  FPS = 30.0 unless defined?(FPS)
  # 창밖 배경 그림 (루비 폴더 안에 있다): 둘러보는 동안만 집 둘레에 병풍처럼 세운다
  BGS = { 'apt' => 'bg_apt.jpg', 'city' => 'bg_city.jpg', 'night' => 'bg_night.jpg' }.freeze unless defined?(BGS)
  # 배경마다 [땅 색, 하늘 색]: 병풍 아래·위를 막는 판의 색 (그림의 맨 아래·맨 위 색과 이어진다)
  BG_CAPS = { 'apt' => [[92, 117, 85], [150, 182, 222]], 'city' => [[85, 108, 82], [140, 172, 216]], 'night' => [[18, 28, 27], [13, 18, 39]] }.freeze unless defined?(BG_CAPS)
  FADE = 1.8 unless defined?(FADE)             # 끝에서 어두워지는 시간(초)

  def self.log(msg)
    d = File.join(DIR, '_info')
    Dir.mkdir(d) unless File.directory?(d)
    File.open(File.join(d, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.num(key, default, lo, hi)
    v = Sketchup.read_default(DICT, key, default).to_f
    v >= lo && v <= hi ? v : default
  end

  def self.opts
    { speed: num('speed', 0.8, 0.2, 3.0), eye: num('eye', 1500.0, 800.0, 2000.0), fov: num('fov', 70.0, 35.0, 100.0),
      size: (Sketchup.read_default(DICT, 'size', '720').to_s == '1080' ? 1080 : 720), keep: num('keep', 600.0, 300.0, 1200.0),
      bright: Sketchup.read_default(DICT, 'bright', 1).to_i == 1,
      bg: (BGS.key?(b = Sketchup.read_default(DICT, 'bg', 'apt').to_s) || b == 'none' ? b : 'apt') }
  end

  FONTS = ['맑은 고딕', '나눔스퀘어', '나눔고딕', '나눔명조', '바탕', '굴림'].freeze unless defined?(FONTS)

  # 기본 정보: 업체명(컴퓨터에 기억) · 고객명 · 현장명(모델에 적어 둔다) · 글씨체
  def self.info(model = Sketchup.active_model)
    f = Sketchup.read_default(DICT, 'font', FONTS[0]).to_s
    { company: Sketchup.read_default(DICT, 'company', '').to_s, client: model.get_attribute(DICT, 'client', '').to_s, site: model.get_attribute(DICT, 'site', '').to_s,
      font: (FONTS.include?(f) ? f : FONTS[0]) }
  end

  # ---------------------------------------------------------------
  # 길: 찍어 둔 점들 (모델에 적어 둔다 - 파일을 다시 열어도 그대로)
  # ---------------------------------------------------------------
  def self.points(model = Sketchup.active_model)
    raw = model.get_attribute(DICT, 'pts')
    return [] unless raw.is_a?(Array)
    raw.each_slice(3).map { |x, y, z| Geom::Point3d.new(x.to_f, y.to_f, z.to_f) }
  rescue StandardError
    []
  end

  def self.save_points(pts, model = Sketchup.active_model)
    model.set_attribute(DICT, 'pts', pts.flat_map { |p| [p.x.to_f, p.y.to_f, p.z.to_f] })
    Panel.push
    model.active_view.invalidate
  end

  # 점들을 부드러운 곡선으로 잇는다 (Catmull-Rom). 약 50mm 마다 한 점. [점들, 누적 거리(인치)]
  def self.spline(pts)
    return [pts.dup, pts.empty? ? [] : [0.0]] if pts.size < 2
    out = []
    (0...pts.size - 1).each do |i|
      p0 = pts[[i - 1, 0].max]; p1 = pts[i]; p2 = pts[i + 1]; p3 = pts[[i + 2, pts.size - 1].min]
      n = [(p1.distance(p2).to_f / (50.0 * MM)).ceil, 1].max
      (0...n).each do |k|
        t = k.to_f / n; t2 = t * t; t3 = t2 * t
        c = lambda { |a, b, cc, d| 0.5 * ((2 * b) + (-a + cc) * t + (2 * a - 5 * b + 4 * cc - d) * t2 + (-a + 3 * b - 3 * cc + d) * t3) }
        out << Geom::Point3d.new(c.call(p0.x, p1.x, p2.x, p3.x), c.call(p0.y, p1.y, p2.y, p3.y), c.call(p0.z, p1.z, p2.z, p3.z))
      end
    end
    out << pts.last
    acc = [0.0]
    (1...out.size).each { |i| acc << acc.last + out[i - 1].distance(out[i]).to_f }
    [out, acc]
  end

  # 점들을 곧은 선으로 잇는다 (약 50mm 마다 한 점). 곡선으로 다듬다가 모서리를 스치는 곳이 있을 때 쓴다
  def self.polyline(pts)
    return [pts.dup, pts.empty? ? [] : [0.0]] if pts.size < 2
    out = []
    (0...pts.size - 1).each do |i|
      a = pts[i]; b = pts[i + 1]
      n = [(a.distance(b).to_f / (50.0 * MM)).ceil, 1].max
      (0...n).each { |k| t = k.to_f / n; out << Geom::Point3d.new(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t) }
    end
    out << pts.last
    acc = [0.0]
    (1...out.size).each { |i| acc << acc.last + out[i - 1].distance(out[i]).to_f }
    [out, acc]
  end

  # ---------------------------------------------------------------
  # 벽을 뚫고 지나가지 않게: 길의 모든 구간을 살펴, 벽·가구가 가로막는 구간은 돌아가는 길로 바꾸고, 돌아갈 길이 없으면 거기서 길을 끊는다
  #   (다가가면 열리는 다빈 여닫이문 · 다빈 중문은 막힌 것으로 보지 않는다)
  # ---------------------------------------------------------------
  # a 에서 b 로 곧게 갈 때 사이에 벽·가구가 있는가
  def self.blocked?(model, a, b)
    v = Geom::Vector3d.new(b.x - a.x, b.y - a.y, 0)
    len = v.length.to_f / MM
    return false if len < 1.0
    ang = Math.atan2(v.y, v.x)
    n = (len / 2500.0).ceil
    seg = len / n
    (0...n).any? do |k|
      p = Geom::Point3d.new(a.x + v.x * k / n, a.y + v.y * k / n, a.z)
      Auto.dist(model, p, ang) < seg - 1.0
    end
  end

  # a 에서 b 까지 벽을 돌아가는 길 (눈금 100mm · 가까운 쪽부터 찾는다). 못 찾으면 nil
  def self.route(model, a, b)
    cell = Auto::CELL * MM
    cache = {}
    goal = [((b.x - a.x) / cell).round, ((b.y - a.y) / cell).round]
    near = lambda { |c, q| (c[0] - q[0]).abs + (c[1] - q[1]).abs <= 6 }
    free = lambda do |c|
      next true if c == [0, 0] || c == goal
      m = Auto.clear(model, a, c[0], c[1], cache)[0]
      m >= (near.call(c, [0, 0]) || near.call(c, goal) ? 120.0 : Auto::NEAR)      # 찍은 점 바로 둘레는 벽에 조금 가까워도 지나간다
    end
    h = lambda { |c| (c[0] - goal[0]).abs + (c[1] - goal[1]).abs }
    open = [[h.call([0, 0]), 0, [0, 0]]]
    from = { [0, 0] => nil }
    cost = { [0, 0] => 0 }
    found = false
    6000.times do
      cur = open.shift
      break unless cur
      c = cur[2]
      next if cur[1] > cost[c]
      if c == goal
        found = true
        break
      end
      [[1, 0], [0, 1], [-1, 0], [0, -1]].each do |dx, dy|
        nx = [c[0] + dx, c[1] + dy]
        g = cur[1] + 1
        next if cost[nx] && cost[nx] <= g
        next unless free.call(nx)
        cost[nx] = g
        from[nx] = c
        item = [g + h.call(nx), g, nx]
        i = open.bsearch_index { |q| q[0] > item[0] } || open.size
        open.insert(i, item)
      end
    end
    return nil unless found
    cells = []
    c = goal
    while c
      cells << c
      c = from[c]
    end
    cells.reverse!
    pt = lambda { |q| Geom::Point3d.new(a.x + q[0] * cell, a.y + q[1] * cell, a.z) }
    mid = cells[1...-1] || []
    thin = mid.each_with_index.select { |_, i| (i % 3) == 2 }.map { |q, _| pt.call(q) }
    out = thin + [b]
    prev = a
    ok = out.all? { |q| r = !blocked?(model, prev, q); prev = q; r }
    ok ? out : mid.map { |q| pt.call(q) } + [b]
  rescue StandardError => e
    log("돌아가는 길 찾기 오류: #{e.class}: #{e.message}")
    nil
  end

  # 찍어 둔 점들 → 벽을 뚫지 않는 점들 [점들, 알릴 말(없으면 nil)]
  def self.safe_points(model, pts)
    return [pts, nil] if pts.size < 2
    out = [pts[0]]
    note = nil
    (1...pts.size).each do |i|
      a = out.last; b = pts[i]
      unless blocked?(model, a, b)
        out << b
        next
      end
      r = route(model, a, b)
      if r
        out.concat(r)
        note ||= '벽이 가로막는 곳은 돌아가는 길로 바꿨습니다.'
      else
        note = '벽에 막혀 더 갈 수 없는 곳에서 길을 끊었습니다. 지나갈 문이 열려 있는지 확인해 주세요.'
        break
      end
    end
    [out, note]
  rescue StandardError => e
    log("길 살피기 오류: #{e.class}: #{e.message}")
    [pts, nil]
  end

  # ---------------------------------------------------------------
  # 자동 길: 미로에서 왼쪽 벽만 짚고 가듯이, 왼쪽 벽을 따라 한 바퀴 돌아 출발한 곳으로 돌아온다
  #   벽·가구에서 일정 거리를 두고 걷고, 좁은 곳은 가운데로 지나간다. 다빈 여닫이문은 열리는 문이므로 막힌 것으로 보지 않는다
  # ---------------------------------------------------------------
  module Auto
    HEIGHTS = [350.0, 900.0, 1450.0].freeze       # 이 높이들에서 앞·옆을 살핀다 (낮은 가구 · 허리 · 눈높이)
    FAR = 6000.0

    def self.swing_door?(path)
      d = (path || []).find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute(DD, 'door') }
      return true if d && !d.get_attribute(DD, 'no_swing') && d.get_attribute(DD, 'kind') != 'slide'
      # 다빈 중문도 지나갈 수 있다 (다가가면 열린다)
      (path || []).any? { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute('DabinJungmun', 'door') }
    end

    # pos 에서 ang(라디안) 쪽으로 가장 가까운 것까지의 거리(mm)
    def self.dist(model, pos, ang)
      dir = Geom::Vector3d.new(Math.cos(ang), Math.sin(ang), 0)
      best = FAR
      HEIGHTS.each do |h|
        p0 = pos.offset(Z_AXIS, h * MM)
        gone = 0.0
        8.times do                               # (중문은 문짝이 여러 겹이라 넉넉히 이어서 본다)
          hit = model.raytest([p0, dir], true)
          break unless hit
          d = p0.distance(hit[0]).to_f / MM
          if swing_door?(hit[1])                 # 여닫이문은 지나갈 수 있다: 그 뒤를 이어서 본다
            gone += d + 15.0
            p0 = hit[0].offset(dir, 15.0 * MM)
            next
          end
          best = gone + d if gone + d < best
          break
        end
      end
      best
    end

    # 미시공 구역의 테두리들: 이름에 "미시공"이 들어간 재질을 입힌 수평면(천장·바닥) → [[x0, y0, x1, y1], [[x, y] …]]
    #   그런 재질이 모델에 없으면 아무것도 훑지 않는다
    def self.skip_zones(model)
      sk = lambda { |m| m && m.valid? && m.display_name.to_s.include?('미시공') }
      return [] unless model.materials.any? { |m| sk.call(m) }
      out = []
      take = lambda do |ents, tr, inh, depth|
        ents.each do |x|
          if x.is_a?(Sketchup::Face)
            next unless sk.call(x.material) || sk.call(x.back_material) || (x.material.nil? && sk.call(inh))
            n = x.normal.transform(tr)
            next if n.length.to_f < 1.0e-9 || (n.z.to_f / n.length.to_f).abs < 0.5
            pts = x.outer_loop.vertices.map { |v| q = tr * v.position; [q.x.to_f, q.y.to_f] }
            xs = pts.map { |q| q[0] }; ys = pts.map { |q| q[1] }
            out << [[xs.min, ys.min, xs.max, ys.max], pts]
          elsif (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && depth < 4 && !x.hidden?
            take.call(x.definition.entities, tr * x.transformation, x.material || inh, depth + 1)
          end
        end
      end
      take.call(model.entities, Geom::Transformation.new, nil, 0)
      out
    rescue StandardError => e
      DabinTour.log("미시공 구역 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # (x, y) 가 미시공 구역 안인가 (위에서 내려다본 자리로 본다)
    def self.in_zone?(zones, x, y)
      zones.any? do |bb, pts|
        next false if x < bb[0] || x > bb[2] || y < bb[1] || y > bb[3]
        inside = false
        j = pts.size - 1
        pts.each_with_index do |(xi, yi), i|
          xj, yj = pts[j]
          inside = !inside if ((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)
          j = i
        end
        inside
      end
    end

    CELL = 100.0                 # 길을 찾는 눈금(mm)
    NEAR = 330.0                 # 이보다 벽·가구에 가까운 곳은 못 가는 곳으로 본다 (800 문도 지나갈 수 있는 값)
    RAYS = 12

    # 눈금 칸 (cx, cy) 에서 둘레 12방향으로 가장 가까운 것까지의 거리들 [가장 가까운 거리, 그 방향 번호, 거리들]
    def self.clear(model, origin, cx, cy, cache)
      cache[[cx, cy]] ||= begin
        p = Geom::Point3d.new(origin.x + cx * CELL * MM, origin.y + cy * CELL * MM, origin.z)
        ds = (0...RAYS).map { |k| dist(model, p, 2.0 * Math::PI * k / RAYS) }
        m = ds.min
        [m, ds.index(m), ds]
      end
    end

    # start 에서 ang(라디안) 쪽을 보고 출발해, 왼쪽 벽을 짚고 한 바퀴 돈 길. [점들, 돌아왔는가, 길이(mm)]
    #   갈 수 있는 곳(벽·가구에서 NEAR 이상 떨어진 곳)의 테두리를 왼손 법칙으로 따라간 뒤, 길을 벽에서 keep 만큼 띄운다
    def self.path(model, start, ang, keep = 600.0)
      cache = {}
      zones = skip_zones(model)                  # 미시공 구역: 그 안으로는 들어가지 않는다
      DabinTour.log("자동 길: 미시공 구역 #{zones.size}곳은 들어가지 않음") unless zones.empty?
      free = lambda do |c|
        next false if !zones.empty? && in_zone?(zones, start.x.to_f + c[0] * CELL * MM, start.y.to_f + c[1] * CELL * MM)
        clear(model, start, c[0], c[1], cache)[0] >= NEAR
      end
      dirs = [[1, 0], [0, 1], [-1, 0], [0, -1]]
      d = ((ang / (Math::PI / 2)).round % 4 + 4) % 4
      c = [0, 0]
      cells = [c]
      unless free.call(c)                        # 클릭한 곳이 벽·가구에 가까우면: 가까운 빈 곳(1.5m 안)으로 옮겨서 출발한다
        best = nil
        (1..15).each do |r|
          (-r..r).each do |ix|
            (-r..r).each do |iy|
              next unless [ix.abs, iy.abs].max == r && free.call([ix, iy])
              dd = ix * ix + iy * iy
              best = [dd, [ix, iy]] if best.nil? || dd < best[0]
            end
          end
          break if best
        end
        DabinTour.log("자동 길: 출발점 둘레 거리 #{clear(model, start, 0, 0, cache)[2].map(&:round).inspect} → 옮긴 칸 #{best ? best[1].inspect : '없음'}")
        raise '출발하는 곳 둘레 1.5m 안에 지나갈 만한 빈 곳이 없습니다. 현관 가운데쯤을 클릭해 주세요.' unless best
        c = best[1]
        cells << c
      end
      # 1) 왼쪽 벽을 찾을 때까지 왼쪽으로 간다
      l = dirs[(d + 1) % 4]
      300.times do
        nx = [c[0] + l[0], c[1] + l[1]]
        break unless free.call(nx)
        c = nx; cells << c
      end
      # 2) 왼손 법칙: 왼쪽이 비면 왼쪽으로, 아니면 앞으로, 앞도 막히면 오른쪽으로 돈다
      c0 = c; d0 = d; back = false; lead = cells.size
      30_000.times do |i|
        lf = dirs[(d + 1) % 4]; fw = dirs[d]
        if free.call([c[0] + lf[0], c[1] + lf[1]])
          d = (d + 1) % 4
          c = [c[0] + lf[0], c[1] + lf[1]]; cells << c
        elsif free.call([c[0] + fw[0], c[1] + fw[1]])
          c = [c[0] + fw[0], c[1] + fw[1]]; cells << c
        else
          d = (d + 3) % 4
        end
        if i > 8 && c == c0 && d == d0
          back = true
          break
        end
        break if cells.size > 4000              # 400m 넘게 돌았다: 밖으로 나갔거나 길을 잃었다
      end
      cells.concat(cells[0, lead].reverse) if back      # 처음 벽을 찾으러 간 길을 되짚어 출발한 곳으로
      # 3) 눈금 계단을 펴고 → 벽에서 띄우고(가장 가까운 것의 반대쪽으로 keep 까지, 좁은 곳은 가운데까지만) → 한 번 더 다듬는다
      raw = cells.map { |cx, cy| Geom::Point3d.new(start.x + cx * CELL * MM, start.y + cy * CELL * MM, start.z) }
      pts = average(raw, 2)
      pts = pts.map do |p|
        ds = (0...RAYS).map { |q| dist(model, p, 2.0 * Math::PI * q / RAYS) }
        m = ds.min; kk = ds.index(m)
        opp = ds[(kk + RAYS / 2) % RAYS]
        sh = [[keep - m, (opp - m) / 2.0].min, 0.0].max
        a = 2.0 * Math::PI * kk / RAYS + Math::PI
        Geom::Point3d.new(p.x + Math.cos(a) * sh * MM, p.y + Math.sin(a) * sh * MM, p.z)
      end
      pts = average(pts, 2)
      # 다듬다가 벽 쪽으로 붙어 버린 점은 원래 자리(벽에서 NEAR 이상)로 되돌린다
      pts = pts.each_with_index.map { |p, i| (0...RAYS).map { |q| dist(model, p, 2.0 * Math::PI * q / RAYS) }.min < 270.0 ? raw[i] : p }
      pts[0] = Geom::Point3d.new(start.x, start.y, start.z)
      pts[-1] = Geom::Point3d.new(start.x, start.y, start.z) if back
      out = [pts.first]
      pts.each_with_index { |p, i| out << p if i > 0 && (i == pts.size - 1 || p.distance(out.last).to_f / MM >= 350.0) }
      [out, back, cells.size * CELL]
    end

    # 앞뒤 n 점씩의 평균으로 잔떨림을 없앤다 (양 끝은 그대로)
    def self.average(pts, n)
      return pts if pts.size < 2 * n + 1
      out = pts.each_index.map do |i|
        a = [i - n, 0].max; b = [i + n, pts.size - 1].min
        c = (b - a + 1).to_f
        Geom::Point3d.new(pts[a..b].sum { |p| p.x.to_f } / c, pts[a..b].sum { |p| p.y.to_f } / c, pts[i].z.to_f)
      end
      out[0] = pts.first; out[-1] = pts.last
      out
    end
  end

  # 도구: 자동 길 - 현관에서 출발할 곳을 클릭하고, 걸어갈 방향을 한 번 더 클릭한다
  class AutoTool
    def activate
      @ip = Sketchup::InputPoint.new; @ip1 = Sketchup::InputPoint.new
      @p0 = nil
      help
    end

    def deactivate(view); view.invalidate; end
    def resume(view); help; view.invalidate; end

    def help
      Sketchup.status_text = @p0 ? '둘러보기(자동): 걸어갈 방향을 클릭하세요 (방향키로 축을 고정할 수 있습니다).' : '둘러보기(자동): 현관에서 출발할 곳을 바닥에 클릭하세요.'
    end

    def onSetCursor
      PathTool.new.onSetCursor
    end

    def onMouseMove(_flags, x, y, view)
      @p0 ? @ip.pick(view, x, y, @ip1) : @ip.pick(view, x, y)
      view.tooltip = @ip.tooltip
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      @p0 ? @ip.pick(view, x, y, @ip1) : @ip.pick(view, x, y)
      return unless @ip.valid?
      if @p0.nil?
        @p0 = @ip.position
        @ip1.copy!(@ip)
        help
        return
      end
      v = @ip.position - @p0
      v = Geom::Vector3d.new(v.x, v.y, 0)
      return UI.beep if v.length.to_f < 20.0 * MM
      Sketchup.status_text = '둘러보기(자동): 길을 찾는 중…'
      pts, back, gone = Auto.path(view.model, @p0, Math.atan2(v.y, v.x), DabinTour.num('keep', 600.0, 300.0, 1200.0))
      DabinTour.save_points(pts, view.model)
      DabinTour.log("자동 길: 점 #{pts.size}개 · #{(gone / 1000.0).round(1)}m · 돌아옴=#{back}")
      Panel.status(back ? "자동으로 길을 만들었습니다 (#{(gone / 1000.0).round}m). 파란 선을 확인하고 미리보기를 눌러 보세요." :
                          "출발한 곳으로 돌아오지 못했습니다 (#{(gone / 1000.0).round}m 까지 감). 파란 선을 확인하고, 이상하면 '직접 점 찍기'로 고쳐 주세요.")
      view.model.select_tool(PathTool.new)
    rescue StandardError => e
      DabinTour.log("자동 길 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      Panel.status("자동으로 길을 만들지 못했습니다: #{e.message}")
    end

    def onCancel(_reason, view)
      @p0 = nil
      help
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      bb.add(@p0) if @p0
      DabinTour.points.each { |p| bb.add(p) }
      bb
    end

    def draw(view)
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
      if @p0 && @ip.valid?
        view.line_width = 3
        view.drawing_color = Sketchup::Color.new(217, 115, 13)
        view.draw(GL_LINES, [@p0, @ip.position])
        view.draw_points([@p0], 12, 2, Sketchup::Color.new(217, 115, 13))
      end
      DabinTour.draw_path(view)
    end
  end

  # ---------------------------------------------------------------
  # 걷기: 한 번의 둘러보기 (재생이든 영상 저장이든 같은 것을 쓴다)
  # ---------------------------------------------------------------
  class Walk
    attr_reader :done, :note

    # 영상 내보내기: 찍는 동안만 그림자를 끈다 (한 장 찍는 시간이 줄어든다). 끝나면 finish 가 되돌린다
    def no_shadow
      si = @model.shadow_info
      @shadow = si['DisplayShadows'] ? true : false
      si['DisplayShadows'] = false if @shadow
    rescue StandardError
      @shadow = nil
    end

    def initialize(model)
      @model = model
      @o = DabinTour.opts
      raw = DabinTour.points(model)
      pts, @note = DabinTour.safe_points(model, raw)          # 어떤 경우에도 벽을 뚫고 지나가지 않게
      if @note
        DabinTour.log("길 살피기: #{@note} (점 #{raw.size} → #{pts.size})")
        DabinTour.save_points(pts, model)                     # 파란 선도 실제로 걷는 길로 바꿔 보여 준다
      end
      @path, @acc = DabinTour.spline(pts)
      # 곡선으로 다듬은 길이 모서리를 스쳐 벽에 닿는 곳이 있으면, 다듬지 않은 곧은 길로 걷는다
      if (1...@path.size).any? { |i| DabinTour.blocked?(model, @path[i - 1], @path[i]) }
        DabinTour.log('길 살피기: 곡선이 벽에 닿아 곧은 길로 걷는다')
        @path, @acc = DabinTour.polyline(pts)
      end
      @total = @acc.last.to_f
      @s = 0.0
      @yaw = nil
      @fade = 0.0
      @doors = {}                 # 문 => { p: 0..1 열린 정도, dir: 1 / -1, target: 각도, c: 문 가운데 }
      @done = false
      cam = model.active_view.camera
      @keep = { eye: cam.eye, target: cam.target, up: cam.up, fov: (cam.perspective? ? cam.fov : nil), persp: cam.perspective? }
      @spin = 0.0                 # 끝(현관)에 와서 한 바퀴 둘러본 시간
      brighten if @o[:bright]
      backdrop
    end

    # 창밖 배경: 길을 가운데 두고 35m 밖에 둥근 병풍을 세워 풍경 그림을 두르고, 아래(땅)·위(하늘)도 판으로 막는다 (그림의 지평선 = 눈높이). 끝나면 지운다
    #   스케치업의 축 선(빨강·초록·파랑)도 걷는 동안에는 꺼 둔다 — 창밖으로 보이지 않게
    def backdrop
      file = BGS[@o[:bg].to_s]
      return unless file && ok?
      f = File.join(DIR, file)
      return DabinTour.log("배경 그림이 없습니다: #{file}") unless File.exist?(f)
      bb = Geom::BoundingBox.new
      @path.each { |p| bb.add(p) }
      c = bb.center
      r = bb.diagonal.to_f / 2.0 + 35_000.0 * MM
      h = 2.0 * Math::PI * r * 1408.0 / 8192.0
      z0 = @path.first.z.to_f + @o[:eye] * MM - h * 0.34
      @model.start_operation('둘러보기 배경', true)
      @bgmat = @model.materials.add('다빈_둘러보기_배경')
      @bgmat.texture = f
      @bg = @model.entities.add_group
      n = 72
      n.times do |i|
        a0 = 2.0 * Math::PI * i / n; a1 = 2.0 * Math::PI * (i + 1) / n
        p0 = Geom::Point3d.new(c.x + r * Math.cos(a0), c.y + r * Math.sin(a0), z0)
        p1 = Geom::Point3d.new(c.x + r * Math.cos(a1), c.y + r * Math.sin(a1), z0)
        p2 = Geom::Point3d.new(p1.x, p1.y, z0 + h); p3 = Geom::Point3d.new(p0.x, p0.y, z0 + h)
        face = @bg.entities.add_face(p0, p1, p2, p3)
        u0 = 1.0 - i.to_f / n; u1 = 1.0 - (i + 1).to_f / n
        uv = [p0, Geom::Point3d.new(u0, 0, 0), p1, Geom::Point3d.new(u1, 0, 0), p2, Geom::Point3d.new(u1, 1, 0), p3, Geom::Point3d.new(u0, 1, 0)]
        face.position_material(@bgmat, uv, true)
        face.position_material(@bgmat, uv, false)
      end
      # 아래(땅)와 위(하늘)를 막는다: 창에 다가가 내려다보거나 올려다봐도 스케치업 바닥·하늘이 보이지 않게
      caps = BG_CAPS[@o[:bg].to_s]
      if caps
        @bgcaps = []
        [[z0, caps[0], '땅'], [z0 + h, caps[1], '하늘']].each do |z, rgb, nm|
          m = @model.materials.add("다빈_둘러보기_배경_#{nm}")
          m.color = Sketchup::Color.new(*rgb)
          @bgcaps << m
          ring = (0...n).map { |i| a = 2.0 * Math::PI * i / n; Geom::Point3d.new(c.x + r * Math.cos(a), c.y + r * Math.sin(a), z) }
          cap = @bg.entities.add_face(ring)
          cap.material = m
          cap.back_material = m
        end
      end
      @bg.entities.grep(Sketchup::Edge).each { |e| e.soft = true; e.smooth = true; e.hidden = true }      # 이음선이 보이지 않게
      @bg.casts_shadows = false
      @bg.receives_shadows = false
      @model.commit_operation
      ro = @model.rendering_options
      @axes = ro['DisplaySketchAxes']
      ro['DisplaySketchAxes'] = false
    rescue StandardError => e
      @model.abort_operation
      DabinTour.log("배경 세우기 오류: #{e.class}: #{e.message}")
    end

    SPIN = 8.0                    # 끝에서 한 바퀴 둘러보는 시간(초)
    LD = 120.0                    # 글자를 카메라 앞 이만큼(mm)에 띄운다 (가까울수록 벽에 가려 사라지는 일이 없다)

    attr_writer :aspect           # 화면 가로/세로 비 (미리보기 = 지금 화면 · 영상 = 16:9)

    # 화면 글자: 현장명(왼쪽 위, 그 아래 작게 고객명) · 업체명(가운데 아래). 카메라 바로 앞에 입체 글자를 띄워 따라다니게 한다 (영상에도 그대로 찍힌다)
    def make_labels(view)
      @labels = []
      inf = DabinTour.info(@model)
      asp = @aspect || (view.vpwidth.to_f / [view.vpheight.to_f, 1.0].max)
      half = @o[:fov] * Math::PI / 360.0
      fh = !view.camera.respond_to?(:fov_is_height?) || view.camera.fov_is_height?
      hh = LD * Math.tan(half); hw = hh * asp
      unless fh
        hw = LD * Math.tan(half); hh = hw / asp
      end
      ink = mat('다빈_둘러보기_글자', [24, 26, 30])      # 글자는 한 겹만 (두 겹을 겹치면 서로 비쳐서 깜빡인다)
      m = hh * 0.07
      rows = []
      rows << [inf[:site], hh * 0.062, :tl, 0.0] unless inf[:site].strip.empty?
      rows << [inf[:company], hh * 0.045, :bc, 0.0] unless inf[:company].strip.empty?
      rows.each do |txt, th, where, down|
        [[ink, 0.0, 0.0]].each do |mt, off, back|
          g = @model.entities.add_group
          okk = g.entities.add_3d_text(txt.strip, TextAlignLeft, inf[:font], true, false, th * MM, 0.0, 0.0, true, 0.0)
          unless okk && g.entities.size > 0
            g.erase! if g.valid?
            next
          end
          g.entities.grep(Sketchup::Edge).each { |e| e.hidden = true }
          g.material = mt
          g.casts_shadows = false if g.respond_to?(:casts_shadows=)
          bb = g.bounds
          tw = bb.width.to_f / MM; tt = bb.height.to_f / MM
          bx = bb.min.x.to_f / MM; by = bb.min.y.to_f / MM          # 글자 덩어리가 원점에서 시작하지 않을 수 있다: 그만큼 바로잡는다
          x = (where == :tl ? -hw + m : -tw / 2.0) - bx
          y = (where == :tl ? hh - m - tt - down : -hh + m) - by
          @labels << { g: g, x: x + off, y: y - off, back: back, box: [x + bx - th * 0.3, y + by - th * 0.3, x + bx + tw + th * 0.3, y + by + tt + th * 0.3] }
        end
      end
    rescue StandardError => e
      DabinTour.log("글자 만들기 오류: #{e.class}: #{e.message}")
    end

    def mat(name, rgb)
      m = @model.materials[name] || @model.materials.add(name)
      m.color = Sketchup::Color.new(*rgb)
      (@mats ||= []) << m
      m
    end

    def place_labels(view, eye, dir)
      make_labels(view) if @labels.nil?
      return if @labels.empty?
      rt = dir * Z_AXIS
      return if rt.length.to_f < 1.0e-6
      rt.normalize!
      up = rt * dir
      up.normalize!
      # 글자가 벽·문에 가려지지 않게: 글자 둘레로 쏴 봐서 가까운 것이 있으면, 글자를 그보다 앞으로 당긴다.
      #   카메라를 중심으로 같은 비율로 줄여서 당기므로 화면에서 보이는 크기와 자리는 그대로다
      @labels.each do |l|
        next unless l[:g].valid?
        k = 1.0
        if @fade <= 0.0
          x0, y0, x1, y1 = l[:box]
          [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [(x0 + x1) / 2.0, y1], [(x0 + x1) / 2.0, y0]].each do |x, y|
            v = Geom::Vector3d.linear_combination(LD, dir, x, rt, y, up)
            len = Math.sqrt(LD * LD + x * x + y * y)
            hit = @model.raytest([eye, v], true)
            next unless hit
            dep = eye.distance(hit[0]).to_f / MM * LD / len      # 보는 방향으로 잰 깊이
            k = [k, dep * 0.6 / LD].min if dep * 0.6 < LD
          end
          k = [k, 0.3].max                       # 너무 가까이 당기면 화면 앞쪽에서 잘린다
        end
        o = eye.offset(dir, (LD + l[:back]) * MM).offset(rt, l[:x] * MM).offset(up, l[:y] * MM)
        tr = Geom::Transformation.axes(o, rt, up, dir.reverse)
        tr = Geom::Transformation.scaling(eye, k) * tr if k < 0.999
        l[:g].transformation = tr
      end
    rescue StandardError => e
      DabinTour.log("글자 놓기 오류: #{e.class}: #{e.message}")
    end

    # 실내가 어둡지 않게: 그림자를 끄고, 해 방향이 아니라 보는 쪽에서 비추는 밝기로 바꾼다 (끝나면 되돌린다)
    def brighten
      si = @model.shadow_info
      @light = {}
      { 'DisplayShadows' => false, 'UseSunForAllShading' => false, 'Light' => 85, 'Dark' => 70 }.each do |k, v|
        @light[k] = si[k]
        si[k] = v
      end
    rescue StandardError => e
      DabinTour.log("밝게 오류: #{e.class}: #{e.message}")
    end

    def ok?
      @path.size >= 2 && @total > 100.0 * MM
    end

    # 길 위의 거리 s 인 곳
    def at(s)
      s = [[s, 0.0].max, @total].min
      lo = 0; hi = @acc.size - 1
      while hi - lo > 1
        mid = (lo + hi) / 2
        @acc[mid] <= s ? lo = mid : hi = mid
      end
      seg = @acc[hi] - @acc[lo]
      t = seg > 1.0e-9 ? (s - @acc[lo]) / seg : 0.0
      Geom::Point3d.linear_combination(1.0 - t, @path[lo], t, @path[hi])
    end

    def ease(p)
      p = [[p, 0.0].max, 1.0].min
      p * p * (3.0 - 2.0 * p)
    end

    def swing?
      defined?(DabinDoorFit::Swing) && DabinDoorFit::Swing.respond_to?(:set_angle)
    end

    def door_in(path)
      d = (path || []).find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute(DD, 'door') }
      return nil unless d
      return nil if d.get_attribute(DD, 'no_swing') || d.get_attribute(DD, 'kind') == 'slide'
      return nil unless d.get_attribute(DD, 'axis_pt') && d.get_attribute(DD, 'axis_vec')
      d
    end

    # 길이 지나가는 다빈 중문 (닫혀 있는 것만) → 중문 묶음
    def jm_in(path)
      d = (path || []).find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute(JM, 'door') }
      d && !d.get_attribute(JM, 'open') ? d : nil
    end

    # 중문의 움직이는 문짝들: [문짝, 닫힌 자리, 미는 거리, 도는 축·각도]
    def jm_parts(door)
      door.definition.entities.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }.map do |pg|
        dx = pg.get_attribute(JM, 'slide_dx'); rot = pg.get_attribute(JM, 'rot')
        dx || rot ? [pg, pg.transformation, dx, rot] : nil
      end.compact
    end

    # 중문을 v(0 닫힘 ~ 1 다 열림) 만큼 연다. 닫힌 자리에서 다시 계산하므로 0 이면 처음 자리 그대로 돌아온다
    def jm_set(c, v)
      @model.start_operation('중문 열기/닫기', true, false, true)
      c[:jm].each do |pg, base, dx, rot|
        next unless pg.valid?
        t = base
        t = Geom::Transformation.translation(Geom::Vector3d.new(dx.to_f * v, 0, 0)) * t if dx
        t = Geom::Transformation.rotation(Geom::Point3d.new(rot[0].to_f, rot[1].to_f, rot[2].to_f), Z_AXIS, rot[3].to_f * v * Math::PI / 180.0) * t if rot
        pg.transformation = t
      end
      @model.commit_operation
    end

    # 길이 실제로 지나가는 다빈 여닫이문 · 다빈 중문만 찾는다 (앞을 스쳐 지나가는 문은 열지 않는다).
    #   같은 문을 들어갔다 나오면 그 사이에는 열어 둔다 → [{ d: 문, at: [지나가는 거리들], from:, to:, p: 열린 정도, target: 각도 }]
    def find_doors
      @cross = []
      return unless @path.size >= 2
      found = {}
      stepn = 3
      (0...@path.size - stepn).step(stepn) do |i|
        a = @path[i]; b = @path[i + stepn]
        v = b - a
        len = v.length.to_f
        next if len < 1.0e-6
        v = Geom::Vector3d.new(v.x, v.y, 0)
        next if v.length.to_f < 1.0e-6
        [900.0, 1500.0].each do |h|
          hit = @model.raytest([a.offset(Z_AXIS, h * MM), v], true)
          next unless hit && a.offset(Z_AXIS, h * MM).distance(hit[0]).to_f <= len + 30.0 * MM
          d = (swing? ? door_in(hit[1]) : nil) || jm_in(hit[1])
          next unless d
          next if !d.get_attribute(JM, 'door') && d.get_attribute(DD, 'angle', 0.0).to_f.abs > 5.0      # 열어 둔 문은 그대로 지나간다
          (found[d] ||= []) << @acc[i]
          break
        end
      end
      ang = Sketchup.read_default(DD, 'open_angle', 80.0).to_f
      ang = 80.0 unless ang > 10.0 && ang <= 180.0
      found.each do |d, list|
        at = []
        list.sort.each { |sv| at << sv if at.empty? || sv - at.last > 600.0 * MM }
        @cross << { d: d, at: at, from: at.first - 1400.0 * MM, to: at.last + 1000.0 * MM, p: 0.0, shown: -1.0, target: ang, jm: (d.get_attribute(JM, 'door') ? jm_parts(d) : nil) }
      end
      DabinTour.log("문: 길이 지나가는 문 #{@cross.size}개 #{@cross.map { |c| c[:at].map { |v| (v / MM / 1000.0).round(1) } }.inspect}")
    rescue StandardError => e
      DabinTour.log("문 찾기 오류: #{e.class}: #{e.message}")
      @cross = []
    end

    # 문 열고 닫기 (dt 초). 바로 앞의 문이 아직 덜 열렸으면 true (잠깐 멈춰 기다린다)
    def doors_update(dt, close_all = false)
      find_doors if @cross.nil?
      wait = false
      @cross.each do |c|
        next unless c[:d].valid?
        open = !close_all && @s >= c[:from] && @s <= c[:to]
        c[:p] = [[c[:p] + (open ? 1.0 : -1.0) * dt / 1.0, 0.0].max, 1.0].min
        wait = true if open && c[:p] < 0.9 && c[:at].any? { |sv| @s >= sv - 650.0 * MM && @s <= sv }
        v = ease(c[:p])
        next if (v - c[:shown]).abs < 0.003
        c[:shown] = v
        c[:jm] ? jm_set(c, v) : DabinDoorFit::Swing.set_angle(@model, c[:d], c[:target] * v)
      end
      wait
    rescue StandardError => e
      DabinTour.log("문 움직이기 오류: #{e.class}: #{e.message}")
      false
    end

    def doors_closed?
      (@cross || []).all? { |c| c[:p] <= 0.0 }
    end

    # 끝에서 화면을 어둡게: 카메라 바로 앞에 검은 판을 두고 점점 불투명하게 한다 (영상에도 그대로 찍힌다)
    def fade_to(view, eye, dir, a)
      if @veil.nil? || !@veil.valid?
        @vmat = @model.materials['다빈_둘러보기_어둡게'] || @model.materials.add('다빈_둘러보기_어둡게')
        @vmat.color = Sketchup::Color.new(0, 0, 0)
        @veil = @model.entities.add_group
        r = 4000.0 * MM
        f = @veil.entities.add_face([-r, -r, 0], [r, -r, 0], [r, r, 0], [-r, r, 0])
        f.material = @vmat; f.back_material = @vmat
        @veil.entities.grep(Sketchup::Edge).each { |e| e.hidden = true }
        @veil.casts_shadows = false if @veil.respond_to?(:casts_shadows=)
      end
      @vmat.alpha = [[a, 0.0].max, 1.0].min
      c = eye.offset(dir, 160.0 * MM)
      x = dir * Z_AXIS
      x = X_AXIS if x.length.to_f < 1.0e-6
      x.normalize!
      @veil.transformation = Geom::Transformation.axes(c, x, x * dir, dir)
    rescue StandardError => e
      DabinTour.log("어둡게 오류: #{e.class}: #{e.message}")
    end

    # 한 걸음 (dt 초). 카메라를 옮기고, 끝났으면 false
    def step(view, dt)
      return false if @done
      pos = at(@s)
      fwd = at(@s + 150.0 * MM) - at([@s - 50.0 * MM, 0.0].max)
      fwd = Geom::Vector3d.new(fwd.x, fwd.y, 0)
      fwd = @last_fwd || X_AXIS if fwd.length.to_f < 1.0e-6
      fwd.normalize!
      @last_fwd = fwd
      ending = @s >= @total - 1.0e-6
      wait = doors_update(dt, ending)
      @s = [@s + @o[:speed] * 1000.0 * MM * dt, @total].min unless wait || ending
      # 바라보는 방향: 길의 조금 앞을 보되, 부드럽게 따라 돈다
      look = at(@s + 1100.0 * MM) - at(@s)
      want = look.length.to_f > 30.0 * MM ? Math.atan2(look.y, look.x) : (@yaw || Math.atan2(fwd.y, fwd.x))
      @yaw ||= want
      diff = Math.atan2(Math.sin(want - @yaw), Math.cos(want - @yaw))
      @yaw += diff * [dt * 2.6, 1.0].min
      pos = at(@s)
      eye = pos.offset(Z_AXIS, @o[:eye] * MM)
      dir = Geom::Vector3d.new(Math.cos(@yaw), Math.sin(@yaw), -0.045)
      dir.normalize!
      cam = view.camera
      cam.perspective = true unless cam.perspective?
      cam.set(eye, eye.offset(dir, 1000.0 * MM), Z_AXIS)
      cam.fov = @o[:fov]
      place_labels(view, eye, dir)
      if ending && @spin < SPIN                  # 현관에 돌아와서: 제자리에서 천천히 한 바퀴 둘러본다
        @spin0 ||= @yaw
        @spin += dt
        @yaw = @spin0 + 2.0 * Math::PI * ease(@spin / SPIN)
        dir = Geom::Vector3d.new(Math.cos(@yaw), Math.sin(@yaw), -0.045)
        dir.normalize!
        cam.set(eye, eye.offset(dir, 1000.0 * MM), Z_AXIS)
        place_labels(view, eye, dir)
      elsif ending
        @fade += dt
        fade_to(view, eye, dir, ease(@fade / FADE))
        @done = true if @fade >= FADE + 0.4 && doors_closed?
        @done = true if @fade >= FADE + 3.0
      end
      !@done
    rescue StandardError => e
      DabinTour.log("걷기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      @done = true
      false
    end

    # 끝내기: 문을 닫고, 어둡게 한 판을 지우고, 카메라를 처음으로 돌린다
    def finish(view)
      @done = true
      if swing?
        (@cross || []).each { |c| (c[:jm] ? jm_set(c, 0.0) : DabinDoorFit::Swing.set_angle(@model, c[:d], 0.0)) if c[:d].valid? && c[:shown] > 0.0 rescue nil }
      end
      @cross = []
      @bg.erase! if @bg && @bg.valid?
      @model.materials.remove(@bgmat) if @bgmat && @bgmat.valid? && @model.materials.respond_to?(:remove)
      (@bgcaps || []).each { |m| @model.materials.remove(m) if m.valid? && @model.materials.respond_to?(:remove) }
      @model.rendering_options['DisplaySketchAxes'] = @axes unless @axes.nil?
      @model.shadow_info['DisplayShadows'] = true if @shadow          # 영상 찍는 동안 꺼 둔 그림자를 되돌린다
      @shadow = nil
      @bg = nil; @bgmat = nil; @bgcaps = nil; @axes = nil
      @veil.erase! if @veil && @veil.valid?
      @model.materials.remove(@vmat) if @vmat && @vmat.valid? && @model.materials.respond_to?(:remove)
      @veil = nil
      (@labels || []).each { |l| l[:g].erase! if l[:g].valid? }
      @labels = nil
      (@mats || []).uniq.each { |m| @model.materials.remove(m) if m.valid? && @model.materials.respond_to?(:remove) }
      @mats = nil
      (@light || {}).each { |k, v| @model.shadow_info[k] = v unless v.nil? }
      @light = nil
      cam = view.camera
      cam.perspective = @keep[:persp]
      cam.set(@keep[:eye], @keep[:target], @keep[:up])
      cam.fov = @keep[:fov] if @keep[:fov]
      view.invalidate
    rescue StandardError => e
      DabinTour.log("끝내기 오류: #{e.class}: #{e.message}")
    end
  end

  # 스케치업 화면에서 재생
  class Player
    def initialize(walk)
      @walk = walk
      @t = Time.now.to_f
    end

    def nextFrame(view)
      now = Time.now.to_f
      dt = [[now - @t, 1.0 / 120.0].max, 0.1].min
      @t = now
      go = @walk.step(view, dt)
      view.show_frame
      unless go
        @walk.finish(view)
        DabinTour.ended('둘러보기가 끝났습니다.')
      end
      go
    end

    def stop
      return if @walk.done
      @walk.finish(Sketchup.active_model.active_view)
      DabinTour.ended('둘러보기를 멈췄습니다.')
    end
  end

  # ---------------------------------------------------------------
  # 영상 파일 (AVI · MJPEG): 프레임마다 JPG 로 찍어 한 파일에 이어 붙인다. 다른 프로그램이 필요 없다
  # ---------------------------------------------------------------
  class Avi
    def initialize(path, w, h, fps)
      @f = File.open(path, 'wb')
      @w = w; @h = h; @fps = fps.round
      @idx = []
      @f.write("\0" * 224)                      # 머리말 자리 (끝날 때 채운다)
      @f.write('LIST'); @f.write([0].pack('V')); @f.write('movi')
      @movi = @f.pos - 4
      @max = 0
    end

    def add(jpg)
      off = @f.pos - @movi
      @f.write('00dc'); @f.write([jpg.bytesize].pack('V')); @f.write(jpg)
      @f.write("\0") if jpg.bytesize.odd?
      @idx << [off, jpg.bytesize]
      @max = jpg.bytesize if jpg.bytesize > @max
    end

    def close
      movi_end = @f.pos
      @f.write('idx1'); @f.write([@idx.size * 16].pack('V'))
      @idx.each { |off, sz| @f.write('00dc'); @f.write([0x10, off, sz].pack('VVV')) }
      total = @f.pos
      n = @idx.size
      avih = [1_000_000 / @fps, @max * @fps, 0, 0x10, n, 0, 1, @max, @w, @h, 0, 0, 0, 0].pack('V14')
      strh = 'vids' + 'MJPG' + [0, 0, 0, 0, 1, @fps, 0, n, @max, 0xFFFFFFFF, 0].pack('VvvVVVVVVVV') + [0, 0, @w, @h].pack('v4')
      strf = [40, @w, @h, 1, 24].pack('VVVvv') + 'MJPG' + [@w * @h * 3, 0, 0, 0, 0].pack('V5')
      strl = 'strl' + 'strh' + [strh.bytesize].pack('V') + strh + 'strf' + [strf.bytesize].pack('V') + strf
      hdrl = 'hdrl' + 'avih' + [avih.bytesize].pack('V') + avih + 'LIST' + [strl.bytesize].pack('V') + strl
      head = 'RIFF' + [total - 8].pack('V') + 'AVI ' + 'LIST' + [hdrl.bytesize].pack('V') + hdrl
      pad = 224 - head.bytesize - 8
      raise "머리말 크기 오류 #{head.bytesize}" if pad < 0
      head << 'JUNK' + [pad].pack('V') + ("\0" * pad)
      @f.seek(0); @f.write(head)
      @f.seek(@movi - 4); @f.write([movi_end - @movi].pack('V'))
      @f.close
      n
    end

    def abort
      @f.close unless @f.closed?
    rescue StandardError
      nil
    end
  end

  # AVI 를 MP4(H.264)로 바꾼다: 윈도우에 들어 있는 변환 기능을 쓴다 (다른 프로그램을 깔지 않는다). 안 되면 AVI 를 그대로 둔다
  PS1 = <<-'PS'
param([string]$src, [string]$dst, [string]$q)
$ErrorActionPreference = 'Stop'
try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $ext = [System.WindowsRuntimeSystemExtensions].GetMethods()
  $asOp = ($ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  $asAct = ($ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress`1' })[0]
  function Await($op, $type) { $t = $asOp.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(-1) | Out-Null; $t.Result }
  [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
  [Windows.Storage.StorageFolder, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
  [Windows.Media.Transcoding.MediaTranscoder, Windows.Media, ContentType = WindowsRuntime] | Out-Null
  [Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media, ContentType = WindowsRuntime] | Out-Null
  $in = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($src)) ([Windows.Storage.StorageFile])
  $folder = Await ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync((Split-Path $dst))) ([Windows.Storage.StorageFolder])
  $out = Await ($folder.CreateFileAsync((Split-Path $dst -Leaf), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])
  $quality = [Windows.Media.MediaProperties.VideoEncodingQuality]::HD720p
  if ($q -eq '1080') { $quality = [Windows.Media.MediaProperties.VideoEncodingQuality]::HD1080p }
  $profile = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp4($quality)
  $profile.Audio = $null
  $tr = New-Object Windows.Media.Transcoding.MediaTranscoder
  $prep = Await ($tr.PrepareFileTranscodeAsync($in, $out, $profile)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
  if (-not $prep.CanTranscode) { Set-Content -Path ($dst + '.err.txt') -Value ('CanTranscode=false ' + $prep.FailureReason); exit 2 }
  $t = $asAct.MakeGenericMethod([double]).Invoke($null, @($prep.TranscodeAsync()))
  $t.Wait(-1) | Out-Null
  exit 0
} catch {
  Set-Content -Path ($dst + '.err.txt') -Value $_.Exception.ToString()
  exit 1
}
PS

  # MP4 로 못 바꿨을 때만: 임시 AVI 를 고른 자리로 옮기고 그 이름을 돌려준다
  def self.keep_avi(avi, mp4)
    dst = mp4.sub(/\.mp4\z/i, '') + '.avi'
    require 'fileutils'
    FileUtils.mv(avi, dst, force: true)
    File.basename(dst)
  rescue StandardError => e
    log("AVI 옮기기 오류: #{e.class}: #{e.message}")
    avi
  end

  def self.to_mp4(avi, mp4, size, secs)
    ps = File.join(DIR, '_info', 'to_mp4.ps1')
    File.write(ps, "\uFEFF" + PS1)
    File.delete(mp4) if File.exist?(mp4)
    pid = Process.spawn('powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ps, avi.tr('/', '\\'), mp4.tr('/', '\\'), size.to_s)
    t0 = Time.now
    Panel.status('MP4 로 바꾸는 중…')
    @conv = UI.start_timer(1.0, true) do
      begin
        done = Process.wait(pid, Process::WNOHANG)
        if done
          UI.stop_timer(@conv); @conv = nil
          err = "#{mp4}.err.txt"
          log("MP4 변환 끝: 있음=#{File.exist?(mp4)} 크기=#{File.exist?(mp4) ? File.size(mp4) : 0}")
          if File.exist?(mp4) && File.size(mp4) > 10_000 && !File.exist?(err)
            File.delete(avi) if File.exist?(avi)
            ended("영상을 저장했습니다: #{File.basename(mp4)} (#{secs}초 · #{(File.size(mp4) / 1_048_576.0).round(1)}MB)")
          else
            log("MP4 변환 실패: #{File.exist?(err) ? File.read(err)[0, 400] : '파일이 만들어지지 않음'}")
            File.delete(err) if File.exist?(err)
            File.delete(mp4) if File.exist?(mp4) && File.size(mp4) <= 10_000
            ended("MP4 로 바꾸지 못해 AVI 로 저장했습니다: #{keep_avi(avi, mp4)} (#{secs}초)")
          end
        elsif Time.now - t0 > 900
          UI.stop_timer(@conv); @conv = nil
          ended("MP4 로 바꾸는 데 너무 오래 걸려 AVI 로 두었습니다: #{keep_avi(avi, mp4)}")
        else
          Panel.status("MP4 로 바꾸는 중… #{(Time.now - t0).round}초")
        end
      rescue StandardError => e
        UI.stop_timer(@conv) if @conv
        @conv = nil
        log("MP4 변환 확인 오류: #{e.class}: #{e.message}")
        ended("MP4 로 바꾸지 못해 AVI 로 저장했습니다: #{keep_avi(avi, mp4)}")
      end
    end
  rescue StandardError => e
    log("MP4 변환 시작 오류: #{e.class}: #{e.message}")
    ended("MP4 로 바꾸지 못해 AVI 로 저장했습니다: #{keep_avi(avi, mp4)}")
  end

  def self.busy?; !@timer.nil? || (@player && !@walk.done) ? true : false; end

  def self.play
    stop
    model = Sketchup.active_model
    walk = Walk.new(model)
    return UI.messagebox('먼저 지나갈 곳을 두 군데 이상 찍어 주세요. (점 찍기)') unless walk.ok?
    model.select_tool(nil)
    @walk = walk
    @player = Player.new(walk)
    Panel.status("둘러보는 중… (멈춤을 누르면 멈춥니다)#{walk.note ? ' · ' + walk.note : ''}")
    model.active_view.animation = @player
  rescue StandardError => e
    log("재생 오류: #{e.class}: #{e.message}")
  end

  def self.record
    stop
    model = Sketchup.active_model
    walk = Walk.new(model)
    return UI.messagebox('먼저 지나갈 곳을 두 군데 이상 찍어 주세요. (점 찍기)') unless walk.ok?
    base = model.path.to_s.empty? ? Dir.home : File.dirname(model.path)
    inf = info(model)
    nm = [inf[:site], inf[:client]].map { |t| t.to_s.strip }.reject(&:empty?).join(' ').gsub(/[\\\/:*?"<>|]/, ' ').strip
    nm = '둘러보기' if nm.empty?
    mp4 = UI.savepanel('둘러보기 영상 저장', base, "#{nm}.mp4")
    return unless mp4
    mp4 = mp4.sub(/\.(avi|mp4)\z/i, '') + '.mp4'
    path = File.join(DIR, '_info', 'rec.avi')     # 찍는 동안의 임시 파일 (고른 자리에는 MP4 만 생긴다)
    Dir.mkdir(File.dirname(path)) unless File.directory?(File.dirname(path))
    @rec = path
    h = opts[:size]; w = h == 1080 ? 1920 : 1280
    model.select_tool(nil)
    view = model.active_view
    tmp = File.join(DIR, '_info', 'frame.jpg')
    Dir.mkdir(File.dirname(tmp)) unless File.directory?(File.dirname(tmp))
    avi = Avi.new(path, w, h, FPS)
    walk.aspect = w.to_f / h
    @walk = walk
    walk.no_shadow
    n = 0
    t0 = Time.now
    est = (walk.instance_variable_get(:@total) / MM / 1000.0 / opts[:speed] + Walk::SPIN + FADE + 1.0)
    @timer = UI.start_timer(0.001, true) do
      begin
        go = walk.step(view, 1.0 / FPS)
        view.write_image({ filename: tmp, width: w, height: h, antialias: true, compression: 0.9 })
        avi.add(File.binread(tmp))
        n += 1
        Panel.status("영상 만드는 중… #{n}장 (약 #{[(n / FPS / est * 100).round, 99].min}%)") if (n % 15).zero?
        unless go
          UI.stop_timer(@timer); @timer = nil
          avi.close
          walk.finish(view)
          File.delete(tmp) if File.exist?(tmp)
          log("영상 찍기 끝: #{n}장 · #{(Time.now - t0).round}초 (한 장 #{((Time.now - t0) / [n, 1].max).round(2)}초)")
          to_mp4(path, mp4, h, (n / FPS).round)
        end
      rescue StandardError => e
        UI.stop_timer(@timer) if @timer
        @timer = nil
        avi.abort
        File.delete(path) if File.exist?(path) rescue nil
        walk.finish(view)
        log("영상 저장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        ended("영상을 저장하지 못했습니다: #{e.message}")
      end
    end
    @avi = avi
  rescue StandardError => e
    log("영상 시작 오류: #{e.class}: #{e.message}")
    Panel.status("영상을 시작하지 못했습니다: #{e.message}")
  end

  def self.stop
    view = Sketchup.active_model.active_view
    if @timer
      UI.stop_timer(@timer); @timer = nil
      @avi.abort if @avi
      (File.delete(@rec) if @rec && File.exist?(@rec)) rescue nil
      @walk.finish(view) if @walk
      ended('영상 만들기를 멈췄습니다 (파일은 다 만들어지지 않았습니다).')
    end
    if @player && @walk && !@walk.done
      view.animation = nil
      @walk.finish(view) unless @walk.done
      ended('둘러보기를 멈췄습니다.')
    end
    @player = nil
  rescue StandardError => e
    log("멈춤 오류: #{e.class}: #{e.message}")
  end

  def self.ended(msg)
    @player = nil
    Panel.status(msg)
    Sketchup.status_text = "둘러보기: #{msg}"
  end

  # ---------------------------------------------------------------
  # 도구: 지나갈 곳 찍기
  # ---------------------------------------------------------------
  class PathTool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @ip = Sketchup::InputPoint.new
      help
      Sketchup.active_model.active_view.invalidate
    end

    def deactivate(view); view.invalidate; end
    def resume(view); help; view.invalidate; end

    def help
      Sketchup.status_text = '둘러보기: 지나갈 곳을 바닥에 순서대로 클릭하세요 (현관부터). Backspace = 마지막 점 지우기 · Enter = 재생 · 스페이스 = 끝내기'
    end

    def onSetCursor
      @@cursor ||= begin
        f = File.join(DIR, 'cursor.png')
        File.exist?(f) ? UI.create_cursor(f, 2, 2) : 0
      end
      UI.set_cursor(@@cursor) if @@cursor && @@cursor != 0
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      view.tooltip = @ip.tooltip
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      return unless @ip.valid?
      pts = DabinTour.points(view.model)
      pts << @ip.position
      DabinTour.save_points(pts, view.model)
    end

    def onKeyDown(key, _repeat, _flags, view)
      if key == 8 || key == VK_DELETE
        pts = DabinTour.points(view.model)
        pts.pop
        DabinTour.save_points(pts, view.model)
      end
    end

    def onReturn(_view)
      DabinTour.play
    end

    def getExtents
      bb = Geom::BoundingBox.new
      DabinTour.points.each { |p| bb.add(p) }
      bb
    end

    def draw(view)
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
      DabinTour.draw_path(view)
    end
  end

  def self.draw_path(view)
    pts = points(view.model)
    return if pts.empty?
    line, = spline(pts)
    lift = Geom::Vector3d.new(0, 0, 8.0 * MM)
    if line.size >= 2
      view.line_stipple = ''
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(31, 100, 214)
      view.draw(GL_LINE_STRIP, line.map { |p| p.offset(lift) })
    end
    view.draw_points(pts.map { |p| p.offset(lift) }, 12, 2, Sketchup::Color.new(217, 115, 13))
    pts.each_with_index do |p, i|
      sc = view.screen_coords(p)
      txt = i.zero? ? '1 (출발)' : (i + 1).to_s
      begin
        view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 22, 0), txt, color: Sketchup::Color.new(160, 78, 0), size: 12, bold: true)
      rescue StandardError
        view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 22, 0), txt)
      end
    end
  rescue StandardError => e
    log("길 그리기 오류: #{e.class}: #{e.message}")
  end

  # ---------------------------------------------------------------
  # 설정창
  # ---------------------------------------------------------------
  module Panel
    def self.state
      o = DabinTour.opts
      pts = DabinTour.points
      line, acc = DabinTour.spline(pts)
      len = acc.empty? ? 0.0 : acc.last.to_f / MM / 1000.0
      { n: pts.size, len: len.round(1), secs: (len / o[:speed] + Walk::SPIN + FADE).round, speed: o[:speed], eye: o[:eye].round, fov: o[:fov].round, size: o[:size], keep: o[:keep].round, bright: o[:bright], bg: o[:bg], info: DabinTour.info, fonts: FONTS,
        doors: (defined?(DabinDoorFit::Swing) ? true : false) }
    end

    def self.push
      return unless @dlg && @dlg.visible?
      @dlg.execute_script("setState(#{state.to_json})")
    rescue StandardError
      nil
    end

    def self.status(msg)
      return unless @dlg && @dlg.visible?
      @dlg.execute_script("setMsg(#{msg.to_s.to_json})")
    rescue StandardError
      nil
    end

    def self.html
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.box{background:#fff;border:1px solid #dde2ea;border-radius:10px;margin:10px 12px;padding:12px}
.row{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 16px;font-family:inherit;font-size:14px;cursor:pointer}
button:hover{background:#eef4ff;border-color:#1f64d6}
button.go{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
button.del{border-color:#e0b4b0;color:#c0392b}
label{display:flex;align-items:center;gap:6px}
input[type=text]{padding:6px;border:1px solid #cfd6e0;border-radius:7px;font-family:inherit;font-size:13px}
input[type=number]{width:70px;padding:6px;border:1px solid #cfd6e0;border-radius:7px;font-family:inherit;font-size:13px}
select{padding:6px;border:1px solid #cfd6e0;border-radius:7px;font-family:inherit;font-size:13px}
#info{font-size:14px;font-weight:bold;color:#1857c2}#msg{margin:0 14px 10px;color:#b5531a;font-size:12.5px;min-height:18px}
.tip{color:#7a8494;font-size:12px;line-height:1.6;margin-top:8px}
</style></head><body>
<div class="box">
  <div class="row">
    <label>업체명 <input type="text" id="company" style="width:150px"></label>
    <label>고객명 <input type="text" id="client" style="width:110px"></label>
  </div>
  <div class="row" style="margin-top:8px">
    <label>현장명 <input type="text" id="site" style="width:220px"></label>
    <label>글씨체 <select id="font"></select></label>
  </div>
  <div class="tip">현장명은 화면 왼쪽 위, 업체명은 화면 가운데 아래에 나옵니다. 고객명은 화면에는 안 나오고, 내보내는 영상 파일 이름(현장명 고객명)에 들어갑니다. 비워 두면 나오지 않습니다.</div>
</div>
<div class="box">
  <div class="row"><button class="go" onclick="sketchup.auto()">자동으로 길 만들기</button><button onclick="sketchup.pick()">직접 점 찍기</button><button onclick="sketchup.undo()">마지막 점 지우기</button><button class="del" onclick="sketchup.clear()">길 초기화</button></div>
  <div class="tip"><b>자동</b>: 현관에서 출발할 곳을 클릭하고, 걸어갈 방향을 한 번 더 클릭하면 왼쪽 벽을 따라 한 바퀴 도는 길이 파란 선으로 그려집니다. 현관문은 닫아 두세요.<br><b>직접</b>: 지나갈 곳을 순서대로 클릭합니다. 자동으로 만든 길 뒤에 점을 더 찍을 수도 있습니다.</div>
  <div id="info" style="margin-top:10px"></div>
</div>
<div class="box">
  <div class="row"><button class="go" onclick="sketchup.play()">▶ 미리보기</button><button onclick="sketchup.halt()">■ 멈춤</button><button class="go" onclick="sketchup.record()">영상 내보내기</button></div>
  <div class="row" style="margin-top:12px">
    <label>걷는 속도 <input type="number" id="speed" step="0.1" min="0.2" max="3"> m/초</label>
    <label>눈높이(키) <input type="number" id="eye" step="50" min="800" max="2000"></label>
    <label>벽에서 띄우기 <input type="number" id="keep" step="50" min="300" max="1200"></label>
    <label><input type="checkbox" id="bright"> 실내 밝게</label>
    <label>시야각 <input type="number" id="fov" step="5" min="35" max="100"></label>
    <label>창밖 배경 <select id="bg"><option value="apt">아파트 단지</option><option value="city">도심</option><option value="night">야경</option><option value="none">없음</option></select></label>
    <label>영상 크기 <select id="size"><option value="720">1280×720 (빠름)</option><option value="1080">1920×1080 (선명)</option></select></label>
  </div>
  <div class="tip" id="doortip"></div>
</div>
<div id="msg"></div>
<script>
function el(i){return document.getElementById(i);}
function send(){sketchup.change(JSON.stringify({speed:parseFloat(el('speed').value)||0.8,eye:parseFloat(el('eye').value)||1500,fov:parseFloat(el('fov').value)||70,keep:parseFloat(el('keep').value)||600,bright:el('bright').checked?1:0,bg:el('bg').value,size:el('size').value,company:el('company').value,client:el('client').value,site:el('site').value,font:el('font').value}));}
function setMsg(t){el('msg').textContent=t;}
function setState(s){el('info').textContent=s.n<2?('찍은 점 '+s.n+'개 — 두 군데 이상 찍어 주세요'):('찍은 점 '+s.n+'개 · 길이 '+s.len+'m · 약 '+s.secs+'초');
  ['speed','eye','fov','keep'].forEach(function(k){if(document.activeElement!==el(k))el(k).value=s[k];});el('bright').checked=!!s.bright;['company','client','site'].forEach(function(k){if(document.activeElement!==el(k))el(k).value=s.info[k]||'';});
  el('font').innerHTML=s.fonts.map(function(f){return '<option'+(f==s.info.font?' selected':'')+'>'+f+'</option>';}).join('');el('size').value=String(s.size);el('bg').value=s.bg;
  el('doortip').textContent=s.doors?'다빈 문 넣기로 넣은 여닫이문과 다빈 중문은 다가가면 열리고 지나가면 닫힙니다. 다른 문은 미리 열어 두세요.':'문 루비(다빈 문 넣기)가 꺼져 있어 문은 자동으로 열리지 않습니다. 문을 미리 열어 두세요.';}
['speed','eye','fov','keep','bright','bg','size','company','client','site','font'].forEach(function(k){el(k).onchange=send;});
document.addEventListener('keydown',function(e){if(e.key==' '&&!/^(INPUT|SELECT|TEXTAREA)$/.test(e.target.tagName)){e.preventDefault();sketchup.space();}});
setState(#{state.to_json});
</script></body></html>
      HTML
    end

    def self.store(json)
      v = begin
        JSON.parse(json.to_s)
      rescue StandardError
        {}
      end
      Sketchup.write_default(DICT, 'speed', v['speed'].to_f) if v['speed'].to_f >= 0.2 && v['speed'].to_f <= 3.0
      Sketchup.write_default(DICT, 'eye', v['eye'].to_f) if v['eye'].to_f >= 800.0 && v['eye'].to_f <= 2000.0
      Sketchup.write_default(DICT, 'fov', v['fov'].to_f) if v['fov'].to_f >= 35.0 && v['fov'].to_f <= 100.0
      Sketchup.write_default(DICT, 'size', v['size'].to_s == '1080' ? '1080' : '720')
      Sketchup.write_default(DICT, 'company', v['company'].to_s[0, 60]) if v.key?('company')
      Sketchup.write_default(DICT, 'font', v['font'].to_s) if FONTS.include?(v['font'].to_s)
      m = Sketchup.active_model
      m.set_attribute(DICT, 'client', v['client'].to_s[0, 40]) if v.key?('client') && m.get_attribute(DICT, 'client', '').to_s != v['client'].to_s[0, 40]
      m.set_attribute(DICT, 'site', v['site'].to_s[0, 60]) if v.key?('site') && m.get_attribute(DICT, 'site', '').to_s != v['site'].to_s[0, 60]
      Sketchup.write_default(DICT, 'keep', v['keep'].to_f) if v['keep'].to_f >= 300.0 && v['keep'].to_f <= 1200.0
      Sketchup.write_default(DICT, 'bright', [1, '1', true].include?(v['bright']) ? 1 : 0) if v.key?('bright')
      Sketchup.write_default(DICT, 'bg', v['bg'].to_s) if BGS.key?(v['bg'].to_s) || v['bg'].to_s == 'none'
    end

    def self.show
      if @dlg && @dlg.visible?
        @dlg.bring_to_front if @dlg.respond_to?(:bring_to_front)
        push
        return
      end
      @dlg = UI::HtmlDialog.new(dialog_title: '둘러보기', preferences_key: 'DabinTourPanel', width: 540, height: 660, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      d = @dlg
      # 버튼 동작은 창을 띄우기 전에 모두 달아 둔다
      d.add_action_callback('auto') { |_c| Sketchup.focus if Sketchup.respond_to?(:focus); Sketchup.active_model.select_tool(DabinTour::AutoTool.new) }
      d.add_action_callback('pick') { |_c| Sketchup.focus if Sketchup.respond_to?(:focus); Sketchup.active_model.select_tool(DabinTour::PathTool.new) }
      d.add_action_callback('undo') { |_c| pts = DabinTour.points; pts.pop; DabinTour.save_points(pts) }
      d.add_action_callback('clear') { |_c| DabinTour.save_points([]) }
      d.add_action_callback('play') { |_c| DabinTour.play }
      d.add_action_callback('halt') { |_c| DabinTour.stop }
      d.add_action_callback('record') { |_c| DabinTour.record }
      d.add_action_callback('space') { |_c| Sketchup.focus if Sketchup.respond_to?(:focus); Sketchup.active_model.select_tool(nil) }
      d.add_action_callback('change') do |_c, json|
        begin
          store(json)
          push
        rescue StandardError => e
          DabinTour.log("설정 바꾸기 오류: #{e.class}: #{e.message}")
        end
      end
      d.set_on_closed { DabinTour.stop }      # 창을 닫으면 미리보기·영상 만들기도 멈춘다
      d.set_html(html)
      d.show
    rescue StandardError => e
      DabinTour.log("설정창 오류: #{e.class}: #{e.message}")
    end
  end

  def self.start
    Panel.show
    Sketchup.active_model.select_tool(points.size >= 2 ? PathTool.new : AutoTool.new)
  rescue StandardError => e
    log("시작 오류: #{e.class}: #{e.message}")
  end

  unless defined?(@menu_done) && @menu_done
    @menu_done = true
    cmd = UI::Command.new('둘러보기') { DabinTour.start }
    icon = File.join(DIR, 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '둘러보기 (집 안을 걸어서 둘러보는 영상)'
    cmd.status_bar_text = '지나갈 곳을 바닥에 순서대로 클릭해 두면, 사람 눈높이에서 그 길을 따라 걸으며 둘러봅니다.'
    UI.menu('Extensions').add_item(cmd)
    tb = UI::Toolbar.new('둘러보기')
    tb.add_item(cmd)
    tb.restore
    tb.show if tb.get_last_state == TB_NEVER_SHOWN
  end
end
