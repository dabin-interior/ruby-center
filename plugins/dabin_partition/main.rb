# encoding: UTF-8
# 다빈 유리파티션: 파티션이 설 자리에 사각형·선으로 면을 그려 두고, 그 면을 고른 뒤 버튼을 누르면
# 면 모양 그대로(젠다이 위 ㄱ자 같은 모양도) 유리파티션이 생긴다.
#   - 프레임(ㄷ자 테): 벽·천장·바닥·젠다이에 닿는 변에만 두른다. 허공에 뜬 변은 유리 모서리 그대로 둔다
#   - 하부 띄움: 켜면 바닥 변에는 프레임 대신 하부브라켓 두 개가 생기고, 유리가 그만큼 떠 있다
#   - 유리: 중문 루비와 같은 종류 (투명·브론즈·다크그레이·모루·미스트·한지)
require 'sketchup.rb'
require 'json'

module DabinPartition
  DICT = 'DabinPartition' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  GLASS = %w[투명 브론즈 다크그레이 모루 미스트 한지].freeze unless defined?(GLASS)
  COLORS = { '블랙' => [35, 35, 38], '화이트' => [245, 245, 243], '골드' => [196, 160, 98], '실버' => [190, 192, 196] }.freeze unless defined?(COLORS)
  # 치수는 시판 욕실 파티션 부속 기준: 8mm 강화유리용 알루미늄 ㄷ자 챗널(깊이 27), 바닥은 원형 하부브라켓(파티션발)
  GLASS_T = 8.0                                # 유리 두께
  WALL = 1.5                                   # 챗널 살 두께
  SEAT = 4.5                                   # 챗널 바깥 끝에서 유리 끝까지 (살 + 여유)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.opts
    g = Sketchup.read_default(DICT, 'glass', '투명').to_s
    c = Sketchup.read_default(DICT, 'color', '블랙').to_s
    w = Sketchup.read_default(DICT, 'cw', 27.0).to_f
    d = Sketchup.read_default(DICT, 'cd', 14.0).to_f
    br = Sketchup.read_default(DICT, 'bracket', '사각').to_s
    br = '사각' unless %w[사각 원형].include?(br)
    gap = Sketchup.read_default(DICT, br == '사각' ? 'gap_sq' : 'gap2', br == '사각' ? 10.0 : 45.0).to_f
    { glass: GLASS.include?(g) ? g : '투명', color: COLORS.key?(c) ? c : '블랙',
      fw: [[w, 10.0].max, 100.0].min, fd: [[d, 12.0].max, 100.0].min,
      frameless: Sketchup.read_default(DICT, 'frameless', false) == true,
      float: Sketchup.read_default(DICT, 'float', false) == true, bracket: br, gap: [[gap, br == '사각' ? 5.0 : 25.0].max, 300.0].min }
  end

  module Kit
    def self.mat(model, name, rgb, alpha = 1.0)
      m = model.materials[name]
      return m if m
      m = model.materials.add(name)
      m.color = Sketchup::Color.new(*rgb)
      m.alpha = alpha
      m
    end

    # 유리 재질 (중문 루비와 같은 이름·색이라, 한 모델에서 같은 재질을 같이 쓴다)
    def self.glass_mat(model, type)
      case type
      when '브론즈' then mat(model, 'DB 브론즈유리', [150, 115, 85], 0.35)
      when '다크그레이' then mat(model, 'DB 다크그레이유리', [70, 75, 80], 0.4)
      when '미스트' then mat(model, 'DB 미스트유리', [236, 241, 241], 0.78)
      when '모루' then mat(model, 'DB 모루유리 투명', [232, 242, 244], 0.24)
      when '한지'
        m = mat(model, 'DB 한지유리 화이트', [250, 250, 249], 0.72)
        tex = File.join(File.dirname(__FILE__), 'tex_hanji_white.jpg')
        if m.texture.nil? && File.exist?(tex)
          begin
            m.texture = tex
            m.texture.size = [600.0.mm, 600.0.mm]
            m.alpha = 0.72
          rescue StandardError
            nil
          end
        end
        m
      else mat(model, 'DB 투명유리', [225, 238, 242], 0.2)
      end
    end
  end

  # 평면 위 도형 계산 (모두 [x, y] 숫자 쌍, 단위는 인치)
  module Poly
    def self.area(p)
      s = 0.0
      p.each_with_index { |a, i| b = p[(i + 1) % p.size]; s += a[0] * b[1] - b[0] * a[1] }
      s / 2.0
    end

    # 한 줄로 이어지는 점(꺾이지 않는 점)과 겹친 점을 뺀다
    def self.clean(p)
      out = p.dup
      changed = true
      while changed && out.size > 3
        changed = false
        out.each_with_index do |b, i|
          a = out[i - 1]; c = out[(i + 1) % out.size]
          v1 = [b[0] - a[0], b[1] - a[1]]; v2 = [c[0] - b[0], c[1] - b[1]]
          l1 = Math.hypot(*v1); l2 = Math.hypot(*v2)
          if l1 < 0.01 * MM || l2 < 0.01 * MM || ((v1[0] * v2[1] - v1[1] * v2[0]).abs / (l1 * l2) < 1.0e-4 && (v1[0] * v2[0] + v1[1] * v2[1]) > 0)
            out.delete_at(i)
            changed = true
            break
          end
        end
      end
      out
    end

    # 변마다 다른 거리(off[i] = i번 변을 안쪽으로 들이는 거리)로 안쪽 테두리를 구한다. 도는 방향은 시계 반대
    def self.inset(p, off)
      n = p.size
      dirs = (0...n).map do |i|
        a = p[i]; b = p[(i + 1) % n]
        l = Math.hypot(b[0] - a[0], b[1] - a[1])
        [(b[0] - a[0]) / l, (b[1] - a[1]) / l]
      end
      (0...n).map do |i|
        dp = dirs[i - 1]; dc = dirs[i]
        np = [-dp[1], dp[0]]; nc = [-dc[1], dc[0]]
        a = [p[i][0] + np[0] * off[i - 1], p[i][1] + np[1] * off[i - 1]]
        b = [p[i][0] + nc[0] * off[i], p[i][1] + nc[1] * off[i]]
        den = dp[0] * dc[1] - dp[1] * dc[0]
        if den.abs < 1.0e-9
          b
        else
          t = ((b[0] - a[0]) * dc[1] - (b[1] - a[1]) * dc[0]) / den
          [a[0] + dp[0] * t, a[1] + dp[1] * t]
        end
      end
    end

    # 모든 변이 가로 아니면 세로인가
    def self.rect?(p)
      tol = 0.05 * MM
      p.each_with_index.all? { |a, i| b = p[(i + 1) % p.size]; (a[0] - b[0]).abs < tol || (a[1] - b[1]).abs < tol }
    end
  end

  module Build
    # 고른 면 하나로 파티션 하나를 만든다. 돌려주는 값: [그룹, 프레임 두른 변 수, 전체 변 수, 알림]
    # 고른 면을 읽어 무엇을 만들지 정한다 (모델은 안 바꿈). 만들기와 미리보기가 같이 쓴다
    def self.plan(model, face, o)
      n = face.normal
      xa = n.parallel?(Z_AXIS) ? Geom::Vector3d.new(1, 0, 0) : Z_AXIS.cross(n)
      xa.normalize!
      ya = n.cross(xa); ya.normalize!
      pts3 = face.outer_loop.vertices.map(&:position)
      org = pts3[0]
      tr = Geom::Transformation.axes(org, xa, ya, n)
      p = pts3.map { |q| v = q - org; [(v % xa).to_f, (v % ya).to_f] }
      p = Poly.clean(p)
      raise '면의 모양을 읽지 못했습니다.' if p.size < 3
      p.reverse! if Poly.area(p) < 0
      cnt = p.size
      fw = o[:fw] * MM; fd = o[:fd] * MM

      # 변마다 벽·천장·바닥에 닿아 있는지 본다 (변 안쪽 5 에서 바깥으로, 면 앞뒤로 4 씩 비켜서 쏜다)
      wtr = model.edit_transform * tr
      touch = (0...cnt).map do |i|
        a = p[i]; b = p[(i + 1) % cnt]
        l = Math.hypot(b[0] - a[0], b[1] - a[1])
        d = [(b[0] - a[0]) / l, (b[1] - a[1]) / l]
        inn = [-d[1], d[0]]
        hits = 0; tries = 0
        [0.2, 0.5, 0.8].each do |s|
          [-4.0, 4.0].each do |zz|
            st = Geom::Point3d.new(a[0] + d[0] * l * s + inn[0] * 5.0 * MM, a[1] + d[1] * l * s + inn[1] * 5.0 * MM, zz * MM).transform(wtr)
            dv = Geom::Vector3d.new(-inn[0], -inn[1], 0).transform(wtr)
            tries += 1
            hit = model.raytest([st, dv])
            hits += 1 if hit && hit[0].distance(st).to_f < 20.0 * MM
          end
        end
        hits * 2 >= tries
      end
      note = nil
      unless touch.any?
        touch = Array.new(cnt, true)       # 어디에도 안 닿아 있으면(허공에 그린 면) 둘레 전부에 프레임
        note = '닿은 벽을 못 찾아 둘레 전부에 프레임을 둘렀습니다'
      end

      # 하부 띄움: 맨 아래 변(바닥)은 프레임 대신 받침 두 개를 두고 유리를 띄운다
      gap = o[:gap] * MM
      upright = n.z.abs < 0.02
      ymin = p.map { |q| q[1] }.min
      bottom = (0...cnt).map do |i|
        next false unless o[:float] && upright && touch[i]
        a = p[i]; b = p[(i + 1) % cnt]
        l = Math.hypot(b[0] - a[0], b[1] - a[1])
        next false unless (b[1] - a[1]).abs / l < 0.01 && (b[0] - a[0]) / l > 0.9      # 가로 변이고 안쪽이 위
        (a[1] - ymin).abs < 1.0 * MM                                 # 맨 아래(바닥) 변만. 젠다이 윗면은 프레임 그대로
      end
      note = [note, '하부 띄움: 세워진 면의 바닥에 닿은 가로 변이 없어 띄우지 않았습니다'].compact.join(' / ') if o[:float] && !bottom.any?

      framed = (0...cnt).map { |i| !o[:frameless] && touch[i] && !bottom[i] }     # 무프레임이면 챗널 없이 유리만
      seat = [SEAT * MM, fw / 2.0].min
      gp = Poly.inset(p, (0...cnt).map { |i| bottom[i] ? gap : (framed[i] ? seat : 0.0) })
      feet = []                                # 하부브라켓 자리 [가운데 x, 바닥 y]
      (0...cnt).each do |i|
        next unless bottom[i]
        xa2, xb2 = [gp[i][0], gp[(i + 1) % cnt][0]].minmax
        len = xb2 - xa2
        ins = [100.0 * MM, len / 4.0].min
        (len < 200.0 * MM ? [(xa2 + xb2) / 2.0] : [xa2 + ins, xb2 - ins]).each { |cx| feet << [cx, p[i][1]] }
      end
      { tr: tr, p: p, cnt: cnt, touch: touch, bottom: bottom, framed: framed, gp: gp, feet: feet, note: note }
    end

    def self.one(model, face, o)
      ents = model.active_entities
      pl = plan(model, face, o)
      tr = pl[:tr]; p = pl[:p]; cnt = pl[:cnt]; bottom = pl[:bottom]; framed = pl[:framed]; gp = pl[:gp]; note = pl[:note]
      fw = o[:fw] * MM; fd = o[:fd] * MM

      g = ents.add_group
      g.transformation = tr
      g.name = "유리파티션 #{o[:glass]}"
      ge = g.entities

      # ---- 프레임: 닿은 변을 따라가는 ㄷ자 챗널 (벽에 붙는 등판 + 유리 양옆을 잡는 날개 두 장, 살 두께 1.5) ----
      fmat = Kit.mat(model, "DB 파티션 프레임 #{o[:color]}", COLORS[o[:color]])
      fg = nil
      wall = WALL * MM
      strip = lambda do |name, depth, z0, th|          # 바깥선에서 depth 만큼 들어온 띠를 z0 부터 th 두께로
        inner = Poly.inset(p, framed.map { |t| t ? depth : 0.0 })
        quads = []
        (0...cnt).each do |i|
          next unless framed[i]
          j = (i + 1) % cnt
          quad = [p[i], p[j], inner[j], inner[i]]
          quads << quad unless Poly.area(quad).abs < (0.2 * MM)**2
        end
        next if quads.empty?
        # 빈 덩어리를 만들었다가 지우면 그것을 담은 덩어리까지 같이 사라진다 → 넣을 것이 있을 때만 만든다
        sg = fg.entities.add_group
        sg.name = name
        se = sg.entities
        quads.each { |quad| se.add_face(quad.map { |x, y| Geom::Point3d.new(x, y, z0) }) }
        se.grep(Sketchup::Edge).select { |e| e.faces.size == 2 }.each { |e| e.erase! if e.valid? }   # 모서리 이음선 지우기
        se.grep(Sketchup::Face).to_a.each { |f| f.pushpull(f.normal.z > 0 ? th : -th) if f.valid? }
      end
      if framed.any?
        fg = ge.add_group
        fg.name = 'ㄷ자 챗널'
        strip.call('등판', wall, -fd / 2.0 + wall, fd - wall * 2.0)
        strip.call('날개', fw, -fd / 2.0, wall)
        strip.call('날개', fw, fd / 2.0 - wall, wall)
        fg.material = fmat if fg.valid?
      end

      # ---- 유리: 프레임 있는 변은 챗널 속 깊이 들어가고, 프레임 없는 변은 면 끝까지 ----
      gm = Kit.glass_mat(model, o[:glass])
      gg = ge.add_group
      gg.name = "유리 #{o[:glass]}"
      if o[:glass] == '모루' && Poly.rect?(gp)
        fluted(gg.entities, gp, gm)
      else
        note = [note, '면에 비스듬한 변이 있어 모루유리를 골 없이 평평하게 만들었습니다'].compact.join(' / ') if o[:glass] == '모루'
        f = gg.entities.add_face(gp.map { |x, y| Geom::Point3d.new(x, y, -GLASS_T * MM / 2.0) })
        f.pushpull(f.normal.z > 0 ? GLASS_T * MM : -GLASS_T * MM)
      end
      gg.material = gm

      # ---- 하부브라켓(파티션발): 띄운 아래 변마다 두 개, 유리 양 끝에서 100 안쪽 ----
      if bottom.any?
        sg = ge.add_group
        sg.name = '하부브라켓'
        pl[:feet].each { |cx, y0| o[:bracket] == '원형' ? foot(sg.entities, cx, y0, o[:gap]) : clamp(sg.entities, cx, y0, o[:gap]) }
        sg.material = fmat
      end
      [g, framed.count(true), cnt, note]
    end

    # 조임 나사 머리 하나: 따로 된 덩어리로 만든다.
    # (브라켓 면 위에 바로 원을 그려 면을 만들면 스케치업이 브라켓 덩어리를 통째로 지워 버린다)
    def self.screw(ents, c, r, h)
      sg = ents.add_group
      sg.name = '조임 나사'
      f = sg.entities.add_face(sg.entities.add_circle(c, Geom::Vector3d.new(0, 0, 1), r * MM, 12))
      f.pushpull(f.normal.z > 0 ? h * MM : -h * MM)
      sg.entities.grep(Sketchup::Edge).each do |e|
        next unless e.faces.size == 2 && (e.faces[0].normal % e.faces[1].normal) > 0.75
        e.soft = true
        e.smooth = true
      end
      sg
    end

    # 사각 하부브라켓 (ㄷ자브라켓, 시판 45×36×19 · 유리 홈 10): 바닥에 앉는 밑판과 유리 양옆을 잡는 볼 두 장.
    # 윗모서리는 둥글게, 한쪽 볼에 조임 나사 둘. 유리 아래 끝이 바닥에서 gap(mm) 높이에 온다
    def self.clamp(ents, cx, y0, gap)
      top = gap + 31.0
      half = 9.5; slot = 5.0; r = 2.5
      arc = lambda do |sgn|               # 바깥 윗모서리 둥글림 (바깥 → 안)
        (0..4).map { |k| a = Math::PI / 2.0 * k / 4.0; [sgn * (half - r + r * Math.cos(a)), top - r + r * Math.sin(a)] }
      end
      prof = [[-half, 0.0], [half, 0.0]] + arc.call(1.0) + [[slot, top], [slot, gap], [-slot, gap], [-slot, top]] + arc.call(-1.0).reverse
      g = ents.add_group
      g.name = '하부브라켓 사각'
      f = g.entities.add_face(prof.map { |z, y| Geom::Point3d.new(cx - 22.5 * MM, y0 + y * MM, z * MM) })
      f.pushpull(f.normal.x > 0 ? 45.0 * MM : -45.0 * MM)
      [-12.0, 12.0].each do |dx|          # 조임 나사 머리 둘 (한쪽 볼)
        c = Geom::Point3d.new(cx + dx * MM, y0 + (gap + 19.0) * MM, half * MM)
        screw(g.entities, c, 3.5, 1.0)
      end
      g.entities.grep(Sketchup::Edge).each do |e|      # 둥근 면 위의 줄은 숨긴다
        fs = e.faces
        next unless fs.size == 2 && (fs[0].normal % fs[1].normal) > 0.75 && (fs[0].normal % fs[1].normal) < 0.9999
        e.soft = true
        e.smooth = true
      end
      g
    end

    # 하부브라켓: 둥근 바닥판 + 목 + 유리를 무는 둥근 머리(윗면은 둥글게, 옆에 조임 나사 둘).
    # 유리 아래 끝이 바닥에서 gap(mm) 높이에 온다. (cx, y0) = 바닥의 중심 자리
    def self.foot(ents, cx, y0, gap)
      h1 = gap - 15.0                 # 머리 아래 끝 (유리 밑으로 15 는 머리 속살)
      h2 = gap + 25.0                 # 머리 꼭대기 (유리가 25 물린다)
      prof = [[0.0, 0.0], [22.5, 0.0], [22.5, 2.2], [21.7, 3.0], [15.0, 3.0], [15.0, 10.0]]
      prof += [[9.5, 10.0], [9.5, h1]] if h1 > 12.0
      hb = [h1, 10.0].max
      prof += [[14.0, hb], [14.0, h2 - 7.0], [13.4, h2 - 4.2], [11.8, h2 - 2.0], [9.0, h2 - 0.6], [5.0, h2], [0.0, h2]]
      seg = 24
      g = ents.add_group
      g.name = '하부브라켓'
      pm = Geom::PolygonMesh.new
      ring = lambda do |r, h|
        (0...seg).map { |k| a = 2.0 * Math::PI * k / seg; pm.add_point(Geom::Point3d.new(cx + r * MM * Math.cos(a), y0 + h * MM, r * MM * Math.sin(a))) }
      end
      rings = prof.map { |r, h| r < 0.01 ? [pm.add_point(Geom::Point3d.new(cx, y0 + h * MM, 0))] : ring.call(r, h) }
      rings.each_cons(2) do |a, b|
        seg.times do |k|
          k2 = (k + 1) % seg
          if a.size == 1
            pm.add_polygon(a[0], b[k2], b[k])
          elsif b.size == 1
            pm.add_polygon(a[k], a[k2], b[0])
          else
            pm.add_polygon(a[k], a[k2], b[k2], b[k])
          end
        end
      end
      g.entities.add_faces_from_mesh(pm, 12)
      # 조임 나사 머리 둘 (한쪽 면)
      [hb + 9.0, hb + 24.0].each do |hz|
        next if hz > h2 - 9.0
        c = Geom::Point3d.new(cx, y0 + hz * MM, 13.6 * MM)
        screw(g.entities, c, 3.2, 1.4)
      end
      # 둥근 면 위의 줄은 숨기고, 꺾이는 모서리 선만 남긴다
      g.entities.grep(Sketchup::Edge).each do |e|
        fs = e.faces
        next unless fs.size == 2
        keep = (fs[0].normal % fs[1].normal) < 0.75
        e.soft = !keep
        e.smooth = !keep
      end
      g
    end

    # 모루유리: 세로 물결 골(간격 약 10)이 앞뒤 양면에 있는 유리. 골 사이 선은 모두 숨긴다. ㄱ자 같은 모양도 된다
    def self.fluted(ents, gp, mat)
      tol = 0.05 * MM
      xs = []
      gp.each { |q| xs << q[0] unless xs.any? { |x| (x - q[0]).abs < tol } }
      xs.sort!
      x0 = xs.first; wd = xs.last - x0
      n = [(wd / (10.0 * MM)).round, 1].max
      pitch = wd / n
      half = 3.0 * MM; bul = 1.6 * MM
      hgt = lambda { |x| half + bul * (1.0 - Math.cos(2.0 * Math::PI * ((x - x0) / pitch))) / 2.0 }
      all = xs.dup
      (0..n * 6).each { |k| x = x0 + pitch * k / 6.0; all << x unless xs.any? { |v| (v - x).abs < 0.2 * MM } }
      all.sort!
      cnt = gp.size
      ysv = []
      gp.each { |q| ysv << q[1] unless ysv.any? { |y| (y - q[1]).abs < tol } }
      ysv.sort!
      spans = lambda do |xm|          # 그 자리에서 유리가 있는 높이 구간들
        ys = []
        gp.each_with_index do |a, i|
          b = gp[(i + 1) % cnt]
          next unless (a[1] - b[1]).abs < tol
          lo, hi = [a[0], b[0]].minmax
          ys << a[1] if xm > lo && xm < hi
        end
        out = []
        ys.sort.each_slice(2) do |pair|
          next unless pair.size == 2 && pair[1] - pair[0] > tol
          # 꺾이는 높이마다 끊어서, 옆 칸과 면의 모서리가 딱 맞물리게 한다 (안 그러면 그 자리에 세로선이 보인다)
          cuts = [pair[0]] + ysv.select { |y| y > pair[0] + tol && y < pair[1] - tol } + [pair[1]]
          cuts.each_cons(2) { |c0, c1| out << [c0, c1, c0 == pair[0], c1 == pair[1]] }
        end
        out
      end
      pm = Geom::PolygonMesh.new
      quad = lambda { |q| pm.add_polygon(q.map { |x, y, z| pm.add_point(Geom::Point3d.new(x, y, z)) }) }
      all.each_cons(2) do |a, b|
        next if b - a < tol
        ha = hgt.call(a); hb = hgt.call(b)
        spans.call((a + b) / 2.0).each do |y0, y1, bot, top|
          quad.call([[a, y0, ha], [b, y0, hb], [b, y1, hb], [a, y1, ha]])           # 앞면
          quad.call([[a, y1, -ha], [b, y1, -hb], [b, y0, -hb], [a, y0, -ha]])       # 뒷면
          quad.call([[a, y0, -ha], [b, y0, -hb], [b, y0, hb], [a, y0, ha]]) if bot  # 아래 마구리
          quad.call([[a, y1, ha], [b, y1, hb], [b, y1, -hb], [a, y1, -ha]]) if top  # 위 마구리
        end
      end
      gp.each_with_index do |a, i|                                                   # 옆 마구리 (세로 변)
        b = gp[(i + 1) % cnt]
        next unless (a[0] - b[0]).abs < tol
        h = hgt.call(a[0])
        lo, hi = [a[1], b[1]].minmax
        cuts = [lo] + ysv.select { |y| y > lo + tol && y < hi - tol } + [hi]
        cuts.each_cons(2) { |c0, c1| quad.call([[a[0], c0, -h], [a[0], c0, h], [a[0], c1, h], [a[0], c1, -h]]) }
      end
      ents.add_faces_from_mesh(pm, 12, mat, mat)
      # 골 사이 선은 숨긴 채로 두고, 유리 모서리(앞뒷면과 마구리가 만나는 선)만 다시 보이게 한다
      ents.grep(Sketchup::Edge).each do |e|
        fs = e.faces
        if fs.size == 2 && (fs[0].normal % fs[1].normal).abs <= 0.7
          e.soft = false
          e.smooth = false
        else
          e.soft = true
          e.smooth = true
        end
      end
    end

    def self.run
      model = Sketchup.active_model
      faces = model.selection.grep(Sketchup::Face)
      if faces.empty?
        Sketchup.status_text = '유리파티션: 고른 면이 없습니다. 파티션 자리에 그린 면을 클릭해서 고른 뒤 만들기를 누르세요.'
        UI.beep
        return
      end
      o = DabinPartition.opts
      made = 0; notes = []
      model.start_operation('유리파티션', true)
      faces.each do |f|
        next unless f.valid?
        g, fr, all, note = one(model, f, o)
        made += 1
        notes << note if note
        DabinPartition.log("만듦: 유리 #{o[:glass]} 프레임 #{o[:frameless] ? '없음(무프레임)' : "#{o[:color]} #{o[:fw].round}×#{o[:fd].round}"} 띄움 #{o[:float] ? "#{o[:bracket]} #{o[:gap].round}" : '없음'} | 변 #{all}개 중 프레임 #{fr}개#{note ? " | #{note}" : ''}")
        # 자리 잡으려고 그린 면은 지운다 (다른 면에 붙어 있는 선은 남긴다)
        edges = f.edges
        f.erase!
        edges.each { |e| e.erase! if e.valid? && e.faces.empty? }
        model.selection.add(g) if g.valid?
      end
      model.commit_operation
      Sketchup.status_text = "유리파티션 #{made}개를 만들었습니다.#{notes.empty? ? '' : " (#{notes.uniq.join(' / ')})"}"
    rescue StandardError => e
      model.abort_operation
      DabinPartition.log("오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      UI.messagebox("유리파티션을 만들지 못했습니다.\n#{e.class}: #{e.message}")
    end
  end

  # 유리파티션 도구: 켜면 커서 옆에 표시가 붙고 설정창이 열린다. 그려 둔 면을 클릭하면 그 면이 골라지고 미리보기가 나온다.
  # 스페이스(선택 도구)나 Esc 를 누르면 꺼지고 설정창도 닫힌다
  class Tool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @hover = nil
      @done = false
      Panel.show(self)
      help
    end

    def deactivate(view)
      @done = true
      @hover = nil
      # 설정창은 닫지 않는다 (스페이스로 선택 도구로 나가도 창은 그대로 — 면을 고르고 만들기 버튼은 계속 쓸 수 있다)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = '유리파티션: 파티션 자리에 그린 면을 클릭하면 미리보기가 나옵니다. 만들기 버튼이나 엔터로 만듭니다.'
    end

    def closed
      Sketchup.active_model.select_tool(nil) unless @done
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 3, 3) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    # 커서 아래의 면 (지금 작업 중인 곳에 그려진 면만)
    def face_at(view, x, y)
      ph = view.pick_helper
      ph.do_pick(x, y)
      f = ph.picked_face
      return nil unless f && f.valid?
      f.parent.entities == view.model.active_entities ? f : nil
    rescue StandardError
      nil
    end

    def onMouseMove(_flags, x, y, view)
      f = face_at(view, x, y)
      if f != @hover
        @hover = f
        view.invalidate
      end
    end

    def onLButtonDown(_flags, x, y, view)
      f = face_at(view, x, y)
      sel = view.model.selection
      sel.clear
      sel.add(f) if f
      Panel.later
      view.invalidate
    end

    def onReturn(view)
      Build.run
      Panel.refresh
      view.invalidate
    end

    def onCancel(_reason, view)
      view.model.select_tool(nil)
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @hover && @hover.valid?
        tr = Sketchup.active_model.edit_transform
        @hover.outer_loop.vertices.each { |v| bb.add(v.position.transform(tr)) }
      end
      bb
    end

    # 커서 아래 면의 테두리를 굵게 보여 준다
    def draw(view)
      return unless @hover && @hover.valid?
      tr = view.model.edit_transform
      pts = @hover.outer_loop.vertices.map { |v| v.position.transform(tr) }
      view.line_stipple = ''
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(31, 100, 214)
      view.draw(GL_LINE_LOOP, pts)
    rescue StandardError
      nil
    end
  end

  # 고른 것이 바뀌면 설정창의 미리보기를 새로 그린다
  class SelWatch < Sketchup::SelectionObserver
    def onSelectionBulkChange(_sel); Panel.later; end
    def onSelectionCleared(_sel); Panel.later; end
    def onSelectionAdded(_sel, _e); Panel.later; end
    def onSelectionRemoved(_sel, _e); Panel.later; end
  end

  module Panel
    def self.open?
      @dlg && @dlg.visible?
    end

    # 설정창 버튼을 누른 뒤에는 초점을 스케치업 화면으로 돌려준다
    # (안 그러면 스페이스가 방금 누른 버튼을 또 누르는 것으로 먹는다)
    def self.back
      Sketchup.focus if Sketchup.respond_to?(:focus)
    rescue StandardError
      nil
    end

    def self.close
      d = @dlg
      @dlg = nil
      unwatch
      d.close if d && d.visible?
    rescue StandardError
      nil
    end

    def self.show(tool = nil)
      @tool = tool
      return if open?          # 이미 떠 있으면 그대로 쓴다 (닫았다 다시 띄우면 깜빡인다)
      close
      @dlg = UI::HtmlDialog.new(dialog_title: '유리파티션', preferences_key: 'DabinPartition3', width: 660, height: 560, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('change') do |_ctx, json|
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'glass', v['glass'].to_s) if GLASS.include?(v['glass'].to_s)
        Sketchup.write_default(DICT, 'color', v['color'].to_s) if COLORS.key?(v['color'].to_s)
        Sketchup.write_default(DICT, 'cw', v['fw'].to_f) if v['fw'].to_f >= 10.0 && v['fw'].to_f <= 100.0
        Sketchup.write_default(DICT, 'cd', v['fd'].to_f) if v['fd'].to_f >= 12.0 && v['fd'].to_f <= 100.0
        Sketchup.write_default(DICT, 'frameless', v['frameless'] == true)
        Sketchup.write_default(DICT, 'float', v['float'] == true)
        bk = %w[사각 원형].include?(v['bracket'].to_s) ? v['bracket'].to_s : '사각'
        Sketchup.write_default(DICT, 'bracket', bk)
        Sketchup.write_default(DICT, bk == '사각' ? 'gap_sq' : 'gap2', v['gap'].to_f) if v['gap'].to_f >= (bk == '사각' ? 5.0 : 25.0) && v['gap'].to_f <= 300.0
        refresh
      end
      dlg.add_action_callback('make') do |_ctx|
        Build.run
        refresh
        back
      end
      dlg.add_action_callback('back') { |_ctx| back }
      dlg.add_action_callback('ready') { |_ctx| refresh }
      dlg.set_on_closed do
        if @dlg == dlg
          @dlg = nil
          unwatch
          t = @tool
          t.closed if t
        end
      end
      dlg.set_html(html)
      dlg.show
      watch
    end

    def self.watch
      unwatch
      @sel = Sketchup.active_model.selection
      @obs = SelWatch.new
      @sel.add_observer(@obs)
    rescue StandardError
      nil
    end

    def self.unwatch
      @sel.remove_observer(@obs) if @sel && @obs
    rescue StandardError
      nil
    ensure
      @sel = nil; @obs = nil
    end

    # 고르는 동안 여러 번 불려도 한 번만 그리게 조금 기다렸다 그린다
    def self.later
      return unless open?
      return if @wait
      @wait = true
      UI.start_timer(0.15, false) do
        @wait = false
        refresh
      end
    end

    # 지금 고른 면으로 만들면 어떻게 되는지 읽어서 설정창에 보낸다 (모델은 안 바꿈)
    def self.refresh
      return unless open?
      model = Sketchup.active_model
      watch if @sel != model.selection
      o = DabinPartition.opts
      faces = model.selection.grep(Sketchup::Face)
      data = { 'ok' => false, 'count' => faces.size }
      unless faces.empty?
        begin
          pl = Build.plan(model, faces[0], o)
          mm = lambda { |q| [(q[0] / MM).round(1), (q[1] / MM).round(1)] }
          data = { 'ok' => true, 'count' => faces.size, 'p' => pl[:p].map(&mm), 'gp' => pl[:gp].map(&mm),
                   'framed' => pl[:framed], 'bottom' => pl[:bottom], 'feet' => pl[:feet].map(&mm), 'note' => pl[:note].to_s }
        rescue StandardError => e
          data = { 'ok' => false, 'count' => faces.size, 'err' => e.message.to_s }
        end
      end
      data['o'] = { 'glass' => o[:glass], 'color' => o[:color], 'fw' => o[:fw], 'bracket' => o[:bracket], 'gap' => o[:gap] }
      @dlg.execute_script("preview(#{data.to_json})")
    rescue StandardError => e
      DabinPartition.log("미리보기 오류: #{e.class}: #{e.message}")
    end

    def self.html
      o = DabinPartition.opts
      gl = GLASS.map { |g| "<option#{g == o[:glass] ? ' selected' : ''}>#{g}</option>" }.join
      cl = COLORS.keys.map { |c| "<option#{c == o[:color] ? ' selected' : ''}>#{c}</option>" }.join
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{font-family:'Malgun Gothic',sans-serif;font-size:13px;margin:0;background:#f3f5f8;color:#222;user-select:none}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.wrap{display:flex;align-items:flex-start}.left{width:330px;flex:none}.right{flex:1;min-width:260px}
.box{margin:10px;padding:10px 12px;background:#fff;border:1px solid #dde2ea;border-radius:8px}
.right .box{margin-left:0}
.line{display:flex;align-items:center;gap:8px;margin-bottom:10px}.line:last-child{margin-bottom:0}.line b{min-width:76px}
select,input{padding:5px 6px;font-size:14px;border:1px solid #c3cad6;border-radius:6px;font-family:inherit}
input{width:70px;text-align:right}select{min-width:110px}
button{font-family:inherit;cursor:pointer}
.go{width:100%;font-size:14px;font-weight:bold;padding:9px;border:0;border-radius:8px;background:#1f64d6;color:#fff}
.seg{display:flex;flex:1}.seg button{flex:1;padding:6px 4px;font-size:13px;background:#fff;color:#222;border:1px solid #c3cad6}
.seg button:first-child{border-radius:8px 0 0 8px;border-right:0}.seg button:last-child{border-radius:0 8px 8px 0}
.seg button.on{background:#1f64d6;color:#fff;border-color:#1f64d6;font-weight:bold}
.tip{color:#6a7482;font-size:12px;line-height:1.6}
#pv{display:block;width:100%;height:330px}#pvt{font-size:12px;color:#444;line-height:1.6;margin-top:6px;min-height:38px}
</style></head><body>
<div class="head">유리파티션</div>
<div class="wrap"><div class="left">
<div class="box">
  <div class="line"><b>유리</b><select id="glass">#{gl}</select></div>
  <div class="line"><b>프레임</b><div class="seg"><button id="f_on" onclick="setfl(false)">프레임</button><button id="f_off" onclick="setfl(true)">무프레임</button></div></div>
  <div class="line"><b>부속 색</b><select id="color">#{cl}</select></div>
  <div class="line fr"><b>챗널 깊이</b><input type="number" id="fw" step="1" value="#{o[:fw].round}"> mm</div>
  <div class="line fr"><b>챗널 두께</b><input type="number" id="fd" step="1" value="#{o[:fd].round}"> mm</div>
  <div class="line"><b>하부 띄움</b><label><input type="checkbox" id="float" style="width:auto"#{o[:float] ? ' checked' : ''}> 띄우고 하부브라켓 2개</label></div>
  <div class="line" id="brrow"><b>하부브라켓</b><select id="bracket"><option value="사각"#{o[:bracket] == '사각' ? ' selected' : ''}>사각 (ㄷ자 45×36)</option><option value="원형"#{o[:bracket] == '원형' ? ' selected' : ''}>원형 발</option></select></div>
  <div class="line" id="gaprow"><b>유리 띄움</b><input type="number" id="gap" step="1" value="#{o[:gap].round}"> mm</div>
</div>
<div class="box"><button class="go" onclick="this.blur();sketchup.make()">고른 면으로 만들기</button></div>
<div class="box tip">파티션 자리에 사각형·선으로 <b>면</b>을 그리고 그 면을 클릭하면 옆에 미리보기가 나옵니다. 엔터를 눌러도 만들어지고, 스페이스를 누르면 꺼집니다. 프레임은 벽·천장·바닥에 <b>닿는 변</b>에만 생기고, 하부 띄움은 바닥 변에만 적용됩니다 (사각 5 이상, 원형 발 25 이상).</div>
</div><div class="right">
<div class="box"><svg id="pv" viewBox="0 0 300 330"></svg><div id="pvt"></div></div>
</div></div>
<script>
function el(i){return document.getElementById(i);}
var FL=#{o[:frameless] ? 'true' : 'false'};
function send(){sketchup.change(JSON.stringify({glass:el('glass').value,color:el('color').value,fw:parseFloat(el('fw').value),fd:parseFloat(el('fd').value),frameless:FL,float:el('float').checked,bracket:el('bracket').value,gap:parseFloat(el('gap').value)}));show();}
function setfl(v){FL=v;if(document.activeElement)document.activeElement.blur();send();sketchup.back();}
function show(){var d=el('float').checked?'flex':'none';el('gaprow').style.display=d;el('brrow').style.display=d;
  el('f_on').className=FL?'':'on';el('f_off').className=FL?'on':'';
  var r=document.querySelectorAll('.fr');for(var i=0;i<r.length;i++)r[i].style.display=FL?'none':'flex';}
['glass','color','fw','fd','float','gap'].forEach(function(i){el(i).onchange=function(){send();if(el(i).tagName!='INPUT'||el(i).type=='checkbox'){el(i).blur();sketchup.back();}};});
el('bracket').onchange=function(){el('gap').value=el('bracket').value=='사각'?10:45;send();el('bracket').blur();sketchup.back();};
var GC={'투명':['#cfe6ee',0.75],'브론즈':['#b9977a',0.8],'다크그레이':['#6e7479',0.8],'모루':['#dcebee',0.9],'미스트':['#e9eeee',0.95],'한지':['#f3f0e6',0.95]};
var FC={'블랙':'#26262a','화이트':'#f7f7f5','골드':'#c4a062','실버':'#b9bcc2'};
function preview(D){
  var W=300,H=330,o='';
  if(!D.ok){
    o='<rect x="1" y="1" width="298" height="328" rx="8" fill="#f6f7f9" stroke="#dde2ea"/><text x="150" y="160" font-size="13" fill="#8a93a0" text-anchor="middle">'+(D.err?'면을 읽지 못했습니다':'면을 고르면')+'</text><text x="150" y="182" font-size="13" fill="#8a93a0" text-anchor="middle">'+(D.err?'':'여기에 미리보기가 나옵니다')+'</text>';
    el('pv').innerHTML=o;el('pvt').textContent=D.err||'';return;}
  var xs=D.p.map(function(q){return q[0];}),ys=D.p.map(function(q){return q[1];});
  var x0=Math.min.apply(null,xs),x1=Math.max.apply(null,xs),y0=Math.min.apply(null,ys),y1=Math.max.apply(null,ys);
  var k=Math.min((W-50)/(x1-x0),(H-60)/(y1-y0)),ox=(W-(x1-x0)*k)/2,oy=H-28;
  function X(x){return ox+(x-x0)*k;}function Y(y){return oy-(y-y0)*k;}
  function pts(a){return a.map(function(q){return X(q[0]).toFixed(1)+','+Y(q[1]).toFixed(1);}).join(' ');}
  var g=GC[D.o.glass]||GC['투명'],fc=FC[D.o.color]||'#26262a',n=D.p.length,i;
  o+='<defs><pattern id="mo" width="4" height="4" patternUnits="userSpaceOnUse"><rect width="4" height="4" fill="'+g[0]+'"/><rect width="1.3" height="4" fill="#fff" opacity="0.75"/></pattern></defs>';
  o+='<polygon points="'+pts(D.gp)+'" fill="'+(D.o.glass=='모루'?'url(#mo)':g[0])+'" fill-opacity="'+g[1]+'" stroke="#7d98a3" stroke-width="0.8"/>';
  var fwp=Math.max(D.o.fw*k,3);
  for(i=0;i<n;i++){if(!D.framed[i])continue;var a=D.p[i],b=D.p[(i+1)%n];
    var dx=b[0]-a[0],dy=b[1]-a[1],l=Math.sqrt(dx*dx+dy*dy),nx=-dy/l,ny=dx/l,h=fwp/k;
    var q=[[a[0],a[1]],[b[0],b[1]],[b[0]+nx*h,b[1]+ny*h],[a[0]+nx*h,a[1]+ny*h]];
    o+='<polygon points="'+pts(q)+'" fill="'+fc+'" stroke="#3a3f47" stroke-width="0.6"/>';}
  for(i=0;i<D.feet.length;i++){var f=D.feet[i],bw=Math.max((D.o.bracket=='원형'?45:45)*k,7),bh=Math.max((D.o.gap+(D.o.bracket=='원형'?25:31))*k,7);
    o+='<rect x="'+(X(f[0])-bw/2)+'" y="'+(Y(f[1])-bh)+'" width="'+bw+'" height="'+bh+'" rx="'+(D.o.bracket=='원형'?bw/3:1.5)+'" fill="'+fc+'" stroke="#3a3f47" stroke-width="0.6"/>';}
  o+='<text x="'+W/2+'" y="'+(H-8)+'" font-size="12" font-weight="bold" fill="#1f64d6" text-anchor="middle">폭 '+Math.round(x1-x0)+' × 높이 '+Math.round(y1-y0)+'</text>';
  el('pv').innerHTML=o;
  var fr=D.framed.filter(function(v){return v;}).length;
  var t=D.o.glass+' 유리 · '+(fr?('프레임 '+fr+'변'):'무프레임')+(D.feet.length?(' · '+D.o.bracket+' 브라켓 '+D.feet.length+'개 (띄움 '+Math.round(D.o.gap)+')'):'');
  if(D.count>1)t+=' · 고른 면 '+D.count+'개 중 첫 번째';
  if(D.note)t+='<br><span style="color:#b4541a">'+D.note+'</span>';
  el('pvt').innerHTML=t;}
show();
preview({ok:false});
sketchup.ready();
</script></body></html>
      HTML
    end
  end

  # 버튼: 유리파티션 도구를 켠다 (커서가 바뀌고 설정창이 열린다)
  def self.start
    Sketchup.active_model.select_tool(Tool.new)
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('유리파티션')
    cmd = UI::Command.new('유리파티션') { DabinPartition.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '유리파티션'
    cmd.status_bar_text = '그려 둔 면을 클릭하면 미리보기가 나오고, 만들기를 누르면 그 모양대로 유리파티션이 생깁니다. 스페이스를 누르면 꺼집니다.'
    menu.add_item(cmd)
    tb = UI::Toolbar.new('유리파티션')
    tb.add_item(cmd)
    tb.get_last_state == TB_NEVER_SHOWN ? tb.show : tb.restore
  end
end
