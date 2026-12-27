# encoding: UTF-8
# 다빈 목공: 벽에 그려 둔 네모(세로 면)를 클릭하면 그 크기대로 TV 반매립 벽을 만든다.
#   디자인 : 기본 / 선반(구멍 아래 둥근 선반) / 하부단(아래 400 이 들어가고 그 앞에 낮은 단)
#   벽 끝  : 왼쪽·오른쪽 끝을 둥글게 (R70) 할지 고른다
#   마감   : 필름(메지 라인 있음 — 5mm / 9mm) / 도장(메지 없음)
#   만들어지는 것은 색이 없는 한 묶음이다 (마감은 현장에서 정해 칠한다)
require 'sketchup.rb'
require 'base64'
require 'json'

module DabinWoodwork
  DICT = 'DabinWoodwork' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)

  # 자비스님이 그려 준 세 가지 디자인의 치수 (mm)
  T      = 130.0 unless defined?(T)        # 벽 두께 (원래 벽에서 앞으로 나오는 깊이)
  BACK   = 30.0  unless defined?(BACK)     # 반매립 구멍 뒤에 남는 두께
  NW     = 1000.0 unless defined?(NW)      # 구멍 가로
  NH     = 800.0  unless defined?(NH)      # 구멍 세로
  NZ     = 800.0  unless defined?(NZ)      # 바닥에서 구멍 아래까지
  ENDR   = 70.0  unless defined?(ENDR)     # 벽 끝 라운드 반지름
  SHELF  = { z: 300.0, t: 50.0, d: 150.0, side: 345.0, r: 50.0 }.freeze unless defined?(SHELF)   # 선반: 높이·두께·나옴·구멍보다 양옆으로 더 긴 길이·앞 모서리 라운드
  LOW    = { h: 400.0, pd: 150.0, ph: 150.0 }.freeze unless defined?(LOW)                          # 하부단: 들어가는 높이·단 깊이·단 높이
  DESIGNS = { 'basic' => '기본', 'shelf' => '선반', 'base' => '하부단' }.freeze unless defined?(DESIGNS)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.opt
    d = Sketchup.read_default(DICT, 'design', 'basic').to_s
    f = Sketchup.read_default(DICT, 'finish', 'film').to_s
    m = Sketchup.read_default(DICT, 'meji', 9).to_i
    { design: DESIGNS.key?(d) ? d : 'basic',
      rl: Sketchup.read_default(DICT, 'round_l', 0).to_i == 1,
      rr: Sketchup.read_default(DICT, 'round_r', 0).to_i == 1,
      finish: %w[film paint].include?(f) ? f : 'film',
      meji: [5, 9].include?(m) ? m : 9 }
  end

  def self.label(o = opt)
    ends = [o[:rl] ? '왼쪽' : nil, o[:rr] ? '오른쪽' : nil].compact
    "TV 반매립 · #{DESIGNS[o[:design]]} · #{o[:finish] == 'film' ? "필름(메지 #{o[:meji]})" : '도장'}#{ends.empty? ? '' : " · #{ends.join('·')} 끝 라운드"}"
  end

  # 벽 크기(가로 w, 세로 h)와 옵션 → 만들 치수 한 벌 (mm). 벽이 작으면 구멍을 줄여서 가운데에 넣는다
  def self.plan(w, h, o = opt)
    nw = [NW, w - 400.0].min
    nh = [NH, h - 400.0].min
    nz = NZ
    nz = (h - nh) / 2.0 if nz + nh > h - 150.0
    low = o[:design] == 'base' ? [LOW[:h], nz - 100.0].min : 0.0
    low = 0.0 if low < 100.0
    nl = (w - nw) / 2.0
    nr = nl + nw
    g = o[:finish] == 'film' ? o[:meji].to_f : 0.0
    grooves = []          # [시작, 구멍 옆인가]: 메지 라인은 [시작, 시작 + g]
    if g > 0
      n = [(nl / 1000.0).ceil, 1].max          # 구멍 옆 벽면은 1000 이 넘지 않게 나눈다
      (1...n).each { |i| grooves << [nl * i / n, false] << [nr + nl * i / n, false] }
      grooves << [nl, true] << [nr - g, true]  # 구멍 양옆 (구멍 위아래로만 지나간다)
    end
    sw = [nw + SHELF[:side] * 2.0, w - 200.0].min
    { w: w, h: h, nw: nw, nh: nh, nz: nz, nl: nl, nr: nr, g: g, grooves: grooves.sort_by { |a| a[0] }, low: low,
      rl: o[:rl] && w > ENDR * 4, rr: o[:rr] && w > ENDR * 4,
      shelf: (o[:design] == 'shelf' && nz > SHELF[:z] + SHELF[:t] + 50.0) ? { u0: (w - sw) / 2.0, u1: (w + sw) / 2.0 } : nil,
      design: o[:design] }
  end

  module Builder
    ARC = 16

    # 벽을 위에서 본 테두리 (u = 가로, d = 벽에서 나온 깊이), 시계 반대 방향. kind: :full(메지 다 있음) / :niche(구멍 높이) / :low(하부단의 들어간 아랫부분)
    # 돌려주는 값: [점들, 둥근 끝에 든 점들의 번호]
    def self.profile(pl, kind)
      w = pl[:w]
      return [[[0.0, 0.0], [w, 0.0], [w, BACK], [0.0, BACK]], []] if kind == :low
      pts = [[0.0, 0.0], [w, 0.0]]
      arc = []
      if pl[:rr]
        (0..ARC).each do |i|
          a = Math::PI / 2.0 * i / ARC
          arc << pts.size
          pts << [w - ENDR + ENDR * Math.cos(a), T - ENDR + ENDR * Math.sin(a)]
        end
      else
        pts << [w, T]
      end
      g = pl[:g]
      cuts = pl[:grooves].reverse          # 앞면은 오른쪽에서 왼쪽으로 지나간다
      niche_done = false
      add_niche = lambda do
        pts << [pl[:nr], T] << [pl[:nr], BACK] << [pl[:nl], BACK] << [pl[:nl], T]
        niche_done = true
      end
      cuts.each do |pos, at_niche|
        if kind == :niche
          add_niche.call if !niche_done && pos < pl[:nr]
          next if at_niche || (pos >= pl[:nl] && pos < pl[:nr])
        end
        pts << [pos + g, T] << [pos + g, T - g] << [pos, T - g] << [pos, T]
      end
      add_niche.call if kind == :niche && !niche_done
      if pl[:rl]
        (0..ARC).each do |i|
          a = Math::PI / 2.0 + Math::PI / 2.0 * i / ARC
          arc << pts.size
          pts << [ENDR + ENDR * Math.cos(a), T - ENDR + ENDR * Math.sin(a)]
        end
      else
        pts << [0.0, T]
      end
      [pts, arc]
    end

    # 선반을 위에서 본 테두리 (뒤쪽 변이 첫 변)
    def self.shelf_profile(pl)
      u0 = pl[:shelf][:u0]; u1 = pl[:shelf][:u1]; r = ENDR; f = T + SHELF[:d]          # 선반 앞 모서리는 벽 끝 라운드와 같은 반지름
      pts = [[u0, T], [u1, T]]
      arc = []
      (0..ARC).each { |i| a = Math::PI / 2.0 * i / ARC; arc << pts.size; pts << [u1 - r + r * Math.cos(a), f - r + r * Math.sin(a)] }
      (0..ARC).each { |i| a = Math::PI / 2.0 + Math::PI / 2.0 * i / ARC; arc << pts.size; pts << [u0 + r + r * Math.cos(a), f - r + r * Math.sin(a)] }
      [pts, arc]
    end

    # 만들기. fr = { o: 왼쪽 아래 구석(월드), right: 가로 방향, out: 벽에서 나오는 방향 }
    def self.build(model, fr, pl)
      up = Geom::Vector3d.new(0, 0, 1)
      inv = model.edit_transform.inverse
      pt = lambda do |u, d, z|
        q = fr[:o].offset(fr[:right], u * MM) unless u.abs < 1.0e-9
        q ||= fr[:o]
        q = q.offset(fr[:out], d * MM) unless d.abs < 1.0e-9
        q = q.offset(up, z * MM) unless z.abs < 1.0e-9
        q.transform(inv)
      end
      wdir = lambda { |du, dd, dz| v = Geom::Vector3d.new(fr[:right].x * du + fr[:out].x * dd, fr[:right].y * du + fr[:out].y * dd, dz); v.transform(inv) }
      grp = model.active_entities.add_group
      ents = grp.entities
      soft = []          # 둥근 면의 세로 선이 지나가는 자리 [u, d]
      face = lambda do |pts3, want|
        f = begin
          ents.add_face(pts3)
        rescue StandardError
          nil
        end
        f.reverse! if f && f.normal % want < 0
        f
      end
      sides = lambda do |prof, arc, z0, z1, skip_first|
        n = prof.size
        n.times do |i|
          next if skip_first && i.zero?
          a = prof[i]; b = prof[(i + 1) % n]
          next if (a[0] - b[0]).abs < 1.0e-6 && (a[1] - b[1]).abs < 1.0e-6
          face.call([pt.call(a[0], a[1], z0), pt.call(b[0], b[1], z0), pt.call(b[0], b[1], z1), pt.call(a[0], a[1], z1)], wdir.call(b[1] - a[1], -(b[0] - a[0]), 0))
        end
        arc.each { |i| soft << prof[i] }
      end
      cap = lambda do |prof, z, upward|
        face.call(prof.map { |q| pt.call(q[0], q[1], z) }, wdir.call(0, 0, upward ? 1 : -1))
      end

      full, farc = profile(pl, :full)
      niche, narc = profile(pl, :niche)
      h = pl[:h]; z0 = pl[:nz]; z1 = pl[:nz] + pl[:nh]; low = pl[:low]
      if low > 0
        lp, = profile(pl, :low)
        sides.call(lp, [], 0.0, low, false)
        cap.call(lp, 0.0, false)
        cap.call(full.map { |q| [q[0], q[1] < 1.0e-6 ? BACK : q[1]] }, low, false)          # 들어간 아랫부분 위로 드러나는 밑면
        sides.call(full, farc, low, z0, false)
      else
        sides.call(full, farc, 0.0, z0, false)
        cap.call(full, 0.0, false)
      end
      sides.call(niche, narc, z0, z1, false)
      sides.call(full, farc, z1, h, false)
      cap.call(full, h, true)
      g = pl[:g]
      shelf_floor = if g > 0
                      [[pl[:nl], BACK], [pl[:nr], BACK], [pl[:nr], T - g], [pl[:nr] - g, T - g], [pl[:nr] - g, T], [pl[:nl] + g, T], [pl[:nl] + g, T - g], [pl[:nl], T - g]]
                    else
                      [[pl[:nl], BACK], [pl[:nr], BACK], [pl[:nr], T], [pl[:nl], T]]
                    end
      cap.call(shelf_floor, z0, true)          # 구멍 바닥
      cap.call(shelf_floor, z1, false)         # 구멍 천장

      if pl[:shelf]          # 선반: 벽 앞면에 붙는 뒷면은 만들지 않는다
        sp, sarc = shelf_profile(pl)
        sides.call(sp, sarc, SHELF[:z], SHELF[:z] + SHELF[:t], true)
        cap.call(sp, SHELF[:z], false)
        cap.call(sp, SHELF[:z] + SHELF[:t], true)
      end
      if low > 0             # 하부단 앞의 낮은 단
        d0 = BACK; d1 = BACK + LOW[:pd]; w = pl[:w]; ph = [LOW[:ph], low - 50.0].min
        box = [[0.0, d0], [w, d0]]
        barc = []
        if pl[:rr]          # 벽 끝을 둥글게 했으면 낮은 단의 그쪽 모서리도 같은 반지름으로 둥글게 돈다
          (0..ARC).each { |i| a = Math::PI / 2.0 * i / ARC; barc << box.size; box << [w - ENDR + ENDR * Math.cos(a), d1 - ENDR + ENDR * Math.sin(a)] }
        else
          box << [w, d1]
        end
        if pl[:rl]
          (0..ARC).each { |i| a = Math::PI / 2.0 + Math::PI / 2.0 * i / ARC; barc << box.size; box << [ENDR + ENDR * Math.cos(a), d1 - ENDR + ENDR * Math.sin(a)] }
        else
          box << [0.0, d1]
        end
        sides.call(box, barc, 0.0, ph, true)
        cap.call(box, 0.0, false)
        cap.call(box, ph, true)
      end
      tidy(ents, soft, fr, inv)
      grp.name = "TV 반매립 벽 (#{DESIGNS[pl[:design]]})"
      grp.set_attribute(DICT, 'kind', 'tv_wall')
      grp.layer = model.layers['목공'] || model.layers.add('목공')          # 목공에서 만드는 것은 모두 목공 태그로
      grp.set_attribute(DICT, 'plan', JSON.generate(pl.reject { |k, _| k == :grooves }))
      grp
    end

    # 쓸데없는 선 지우기(같은 평면의 두 면 사이 선)와 둥근 면의 세로 선 부드럽게
    def self.tidy(ents, soft, fr, inv)
      6.times do
        dead = ents.grep(Sketchup::Edge).select do |e|
          fs = e.faces
          fs.size == 2 && fs[0].normal.parallel?(fs[1].normal) && fs[0].normal % fs[1].normal > 0.9999
        end
        break if dead.empty?
        ents.erase_entities(dead)
      end
      return if soft.empty?
      o = fr[:o].transform(inv)
      r = fr[:right].transform(inv); out = fr[:out].transform(inv)
      keys = soft.map { |u, d| [(u * 10).round, (d * 10).round] }.uniq
      ents.grep(Sketchup::Edge).each do |e|
        a = e.start.position; b = e.end.position
        v = b - a
        next unless v.length.to_f > 1.0e-6 && (v.z.to_f / v.length.to_f).abs > 0.999          # 세로 선만
        va = a - o
        key = [((va % r) / MM * 10).round, ((va % out) / MM * 10).round]
        next unless keys.include?(key)
        next unless e.faces.size == 2
        e.soft = true
        e.smooth = true
      end
    end
  end

  class Tool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @ip = Sketchup::InputPoint.new
      @fr = nil
      @pl = nil
      @msg = nil
      Bar.turn_on(Sketchup.active_model)
      help
    end

    def deactivate(view)
      Bar.leave(view.model)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = "#{DabinWoodwork.label}: 벽에 그려 둔 네모(세로 면)에 마우스를 올리고 클릭하면 그 크기대로 만들어집니다."
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def onCancel(_reason, view)
      @fr = nil
      view.invalidate
    end

    # 마우스 아래의 세로 면 → 그 면을 감싸는 네모 (왼쪽 아래 구석·가로 방향·나오는 방향·가로·세로)
    def locate(view, x, y)
      @fr = nil; @pl = nil; @msg = nil; @face = nil
      @ip.pick(view, x, y)
      return unless @ip.valid?
      f = @ip.face
      return unless f
      tr = @ip.transformation
      n = f.normal.transform(tr)
      return if n.length.to_f < 1.0e-9
      n.normalize!
      if n.z.abs > 0.05
        @msg = '세로로 선 면(벽에 그린 네모)에 올려 주세요.'
        return
      end
      # 벽(그룹) 위에 렉탱글로 따로 그려 둔 네모는 벽 면과 같은 자리에 겹쳐 있어서, 마우스가 벽 면을 먼저 잡는 일이 있다.
      # → 마우스 아래에 겹쳐 있는 면(같은 평면)을 모두 보고, 그 가운데 가장 작은 면(그려 둔 네모)을 쓴다
      begin
        p0 = @ip.position
        ph = view.pick_helper
        ph.do_pick(x, y)
        best = [f, tr, f.area(tr)]
        ph.count.times do |i|
          e = ph.leaf_at(i)
          next unless e.is_a?(Sketchup::Face) && e.valid?
          t = ph.transformation_at(i)
          nn = e.normal.transform(t)
          next if nn.length.to_f < 1.0e-9 || !nn.parallel?(n)
          next if ((e.vertices[0].position.transform(t) - p0) % n).abs > 3.0 * MM          # 같은 평면(3mm 안)에 있는 면만
          a = e.area(t)
          next if a < (800.0 * MM)**2 * 0.98          # 800 × 800 보다 작은 면(콘센트 자리 등)은 네모로 보지 않는다
          best = [e, t, a] if a < best[2] - 1.0e-6
        end
        f = best[0]; tr = best[1]
      rescue StandardError => e
        DabinWoodwork.log("겹친 면 찾기 오류: #{e.class}: #{e.message}")
      end
      n = Geom::Vector3d.new(n.x, n.y, 0); n.normalize!
      n.reverse! if n % view.camera.direction > 0                     # 보는 사람 쪽으로 나온다
      right = Geom::Vector3d.new(0, 0, 1).cross(n)
      ps = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
      us = ps.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % right }
      zs = ps.map { |q| q.z.to_f }
      w = (us.max - us.min) / MM; h = (zs.max - zs.min) / MM
      if w < 800.0 || h < 800.0
        @msg = "네모가 너무 작습니다 (#{w.round} × #{h.round}). 가로·세로 800 이상이어야 합니다."
        return
      end
      base = ps[0]
      bu = Geom::Vector3d.new(base.x, base.y, base.z) % right
      o = base.offset(right, us.min - bu)
      o = Geom::Point3d.new(o.x, o.y, zs.min)
      @fr = { o: o, right: right, out: n }
      @pl = DabinWoodwork.plan(w, h)
      @face = f
    end

    def onMouseMove(_flags, x, y, view)
      @lx = x; @ly = y
      k = Bar.hit(view, x, y)
      Bar.hover = k
      if k          # 위쪽 버튼 위에서는 벽을 잡지 않는다
        @fr = nil; @pl = nil; @msg = nil; @face = nil
      else
        locate(view, x, y)
      end
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @fr && @pl
        up = Geom::Vector3d.new(0, 0, 1)
        [[0, 0, 0], [@pl[:w], T + 200, @pl[:h]]].each { |u, d, z| bb.add(@fr[:o].offset(@fr[:right], u * MM + 0.001).offset(@fr[:out], d * MM + 0.001).offset(up, z * MM + 0.001)) }
      end
      bb
    end

    def draw(view)
      if @fr && @pl
        up = Geom::Vector3d.new(0, 0, 1)
        p3 = lambda { |u, d, z| @fr[:o].offset(@fr[:right], u * MM + 1.0e-7).offset(@fr[:out], d * MM + 1.0e-7).offset(up, z * MM + 1.0e-7) }
        pl = @pl
        blue = Sketchup::Color.new(30, 90, 200)
        z0 = pl[:nz]; z1 = pl[:nz] + pl[:nh]; lo = pl[:low]
        view.line_stipple = ''
        view.line_width = 3
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, [p3.call(0, T, lo), p3.call(pl[:w], T, lo), p3.call(pl[:w], T, pl[:h]), p3.call(0, T, pl[:h])])          # 앞면
        view.draw(GL_LINE_LOOP, [p3.call(pl[:nl], T, z0), p3.call(pl[:nr], T, z0), p3.call(pl[:nr], T, z1), p3.call(pl[:nl], T, z1)])    # 구멍
        view.line_width = 1
        view.draw(GL_LINE_LOOP, [p3.call(pl[:nl], BACK, z0), p3.call(pl[:nr], BACK, z0), p3.call(pl[:nr], BACK, z1), p3.call(pl[:nl], BACK, z1)])
        view.draw(GL_LINES, [[0, 0], [pl[:w], 0], [0, pl[:h]], [pl[:w], pl[:h]]].flat_map { |u, z| [p3.call(u, 0, z), p3.call(u, T, z)] })
        unless pl[:grooves].empty?          # 메지 라인
          view.drawing_color = Sketchup::Color.new(240, 120, 20)
          ls = []
          pl[:grooves].each do |pos, at_niche|
            c = pos + pl[:g] / 2.0
            if at_niche
              ls << p3.call(c, T, lo) << p3.call(c, T, z0) << p3.call(c, T, z1) << p3.call(c, T, pl[:h])
            else
              ls << p3.call(c, T, lo) << p3.call(c, T, pl[:h])
            end
          end
          view.draw(GL_LINES, ls)
        end
        view.drawing_color = blue
        view.line_width = 2
        if pl[:shelf]
          s = pl[:shelf]; f = T + SHELF[:d]; zt = SHELF[:z] + SHELF[:t]
          view.draw(GL_LINE_LOOP, [p3.call(s[:u0], T, zt), p3.call(s[:u1], T, zt), p3.call(s[:u1], f, zt), p3.call(s[:u0], f, zt)])
          view.draw(GL_LINE_LOOP, [p3.call(s[:u0], f, SHELF[:z]), p3.call(s[:u1], f, SHELF[:z]), p3.call(s[:u1], f, zt), p3.call(s[:u0], f, zt)])
        end
        if lo > 0
          d1 = BACK + LOW[:pd]; ph = [LOW[:ph], lo - 50.0].min
          view.draw(GL_LINE_LOOP, [p3.call(0, d1, 0), p3.call(pl[:w], d1, 0), p3.call(pl[:w], d1, ph), p3.call(0, d1, ph)])
          [[pl[:rl], 0.0], [pl[:rr], pl[:w]]].each { |on, u| view.draw(GL_LINES, [p3.call(u, d1, 0), p3.call(u, d1, ph)]) if on }
          view.draw(GL_LINE_LOOP, [p3.call(0, BACK, ph), p3.call(pl[:w], BACK, ph), p3.call(pl[:w], d1, ph), p3.call(0, d1, ph)])
        end
        [[pl[:rl], 0.0], [pl[:rr], pl[:w]]].each do |on, u|          # 둥근 끝 표시
          next unless on
          view.drawing_color = Sketchup::Color.new(20, 160, 90)
          view.line_width = 4
          view.draw(GL_LINES, [p3.call(u, T, lo), p3.call(u, T, pl[:h])])
        end
      end
      Bar.draw(view) unless Bar.overlay?
      return unless @lx
      return if Bar.hover
      txt = if @pl then "#{DabinWoodwork.label} · #{@pl[:w].round} × #{@pl[:h].round} · 클릭 = 만들기"
            elsif @msg then @msg
            else 'TV 반매립: 벽에 그린 네모에 마우스를 올리세요'
            end
      view.draw_text(Geom::Point3d.new(@lx + 44, @ly + 40, 0), txt)          # 커서와 떨어뜨려 쓴다 (커서·치수를 가리지 않게)
    rescue StandardError => e
      DabinWoodwork.log("미리보기 오류: #{e.class}: #{e.message}")
    end

    # 클릭한 면이 따로 그려 둔 네모(다른 것과 이어지지 않은 면)면 만든 뒤 지운다
    def loose_rect?(f)
      return false unless f && f.valid? && f.loops.size == 1
      f.edges.all? { |e| e.faces.size == 1 } && f.vertices.all? { |v| v.edges.all? { |e| f.edges.include?(e) } }
    rescue StandardError
      false
    end

    def onLButtonDown(_flags, x, y, view)
      if (k = Bar.hit(view, x, y))
        Bar.pick(k, view.model)          # 다른 버튼이면 그쪽으로, 켜진 반매립을 다시 누르면 끈다
        return
      end
      locate(view, x, y)
      unless @fr && @pl
        UI.beep
        Sketchup.status_text = @msg || 'TV 반매립: 벽에 그려 둔 네모(세로 면)에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      fr = @fr; pl = @pl; f = @face
      in_active = f && f.valid? && f.parent == model.active_entities.parent
      model.start_operation('TV 반매립 벽', true)
      begin
        grp = Builder.build(model, fr, pl)
        erased = false
        if in_active && loose_rect?(f)
          model.active_entities.erase_entities(f.edges)
          erased = true
        end
        model.commit_operation
        DabinWoodwork.log("넣기: #{DabinWoodwork.label} | #{pl[:w].round} × #{pl[:h].round} | 구멍 #{pl[:nw].round} × #{pl[:nh].round} 바닥에서 #{pl[:nz].round} | 메지 #{pl[:grooves].size}줄 | 면 #{grp.entities.grep(Sketchup::Face).size} | 네모 #{erased ? '지움' : '그대로'}")
      rescue StandardError => e
        model.abort_operation
        DabinWoodwork.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.beep
        Sketchup.status_text = "TV 반매립: 만들지 못했습니다 — #{e.message}"
      end
      @fr = nil; @pl = nil
      view.invalidate
    end
  end

  module Panel
    def self.icon_data
      f = File.join(File.dirname(__FILE__), 'icon.png')
      File.exist?(f) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(f)) : ''
    rescue StandardError
      ''
    end

    def self.html
      o = DabinWoodwork.opt
      <<~HTML
        <!DOCTYPE html><html><head><meta charset="utf-8"><style>
        *{box-sizing:border-box}
        body{margin:0;font-family:'Malgun Gothic','맑은 고딕',sans-serif;background:#f3f5f8;color:#27303b;font-size:13px;user-select:none}
        .wrap{padding:14px 16px 12px}
        h1{font-size:15px;margin:0 0 10px;display:flex;align-items:center;gap:8px}
        h1 img{width:22px;height:22px}
        .row{margin-bottom:10px}
        .row>span{display:block;font-size:12px;color:#6a7482;margin-bottom:4px}
        .seg{display:flex;background:#e4e8ee;border-radius:9px;padding:3px;gap:3px}
        .seg button{flex:1;border:0;background:transparent;border-radius:7px;padding:8px 0;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
        .seg button.on{background:#fff;color:#1d5fd0;font-weight:bold;box-shadow:0 1px 2px rgba(0,0,0,.14)}
        .pv{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:8px;margin-top:4px;cursor:pointer}
        .pv:hover{border-color:#1d5fd0}
        .cap{font-size:11px;color:#7a8492;margin:2px 0 4px}
        .hint{font-size:12px;color:#5c6674;margin-top:9px;line-height:1.5}
        </style></head><body><div class="wrap">
        <h1><img src="#{icon_data}">목공 · 반매립</h1>
        <div class="row"><span>디자인</span><div class="seg" id="design"></div></div>
        <div class="row"><span>벽 끝 라운드 (누르면 켜지고 다시 누르면 꺼집니다)</span><div class="seg" id="ends"></div></div>
        <div class="row"><span>마감</span><div class="seg" id="finish"></div></div>
        <div class="row" id="rmeji"><span>메지 라인 폭</span><div class="seg" id="meji"></div></div>
        <div class="pv" id="pv" title="그림을 누르면 넣기를 시작합니다">
          <div class="cap">앞에서 본 모양 (가로 3778 × 세로 2400 일 때) · 그림을 누르면 넣기 시작</div>
          <svg id="front" width="330" height="214" viewBox="0 0 330 214"></svg>
          <div class="cap">위에서 본 모양</div>
          <svg id="top" width="330" height="58" viewBox="0 0 330 58"></svg>
        </div>
        <div class="hint">벽에 네모를 그려 두고 → 여기서 고르면 바로 시작 → 그 네모를 클릭하면 네모 크기대로 만들어집니다. 구멍은 가로 1000 × 세로 800, 바닥에서 800 입니다. 색은 넣지 않습니다.</div>
        </div><script>
        var st={design:'#{o[:design]}',rl:#{o[:rl] ? 1 : 0},rr:#{o[:rr] ? 1 : 0},finish:'#{o[:finish]}',meji:#{o[:meji]}};
        var booted=false;
        function el(i){return document.getElementById(i);}
        function seg(id,items,cur,fn){var h='';items.forEach(function(it){var on=(typeof cur=='function')?cur(it[0]):(it[0]==cur);h+='<button data-k="'+it[0]+'"'+(on?' class="on"':'')+'>'+it[1]+'</button>';});
          var e=el(id);e.innerHTML=h;Array.prototype.forEach.call(e.children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});}
        function send(){if(booted)sketchup.set(JSON.stringify(st));}
        function draw(){
          var W=3778,H=2400,T=130,B=30,k=310/W,ox=10,oy=8,g=(st.finish=='film')?st.meji:0;
          var nl=(W-1000)/2,nr=nl+1000,z0=800,z1=1600,lo=(st.design=='base')?400:0;
          function X(u){return ox+u*k;}function Y(z){return oy+(H-z)*k;}
          var o='<rect x="0" y="0" width="330" height="214" fill="#eef1f5"/>';
          var rl=st.rl?70*k*2.2:0,rr=st.rr?70*k*2.2:0;
          o+='<rect x="'+X(0)+'" y="'+Y(H)+'" width="'+(W*k)+'" height="'+((H-lo)*k)+'" fill="#fbfbfc" stroke="#4a5564" stroke-width="1.4"/>';
          if(lo>0){o+='<rect x="'+X(0)+'" y="'+Y(lo)+'" width="'+(W*k)+'" height="'+(lo*k)+'" fill="#d9dee6" stroke="#4a5564" stroke-width="1"/>';
            o+='<rect x="'+X(0)+'" y="'+Y(150)+'" width="'+(W*k)+'" height="'+(150*k)+'" fill="#fbfbfc" stroke="#4a5564" stroke-width="1.4"/>';}
          if(st.rl)o+='<rect x="'+X(0)+'" y="'+Y(H)+'" width="'+rl+'" height="'+((H-lo)*k)+'" fill="url(#gl)" stroke="none"/>';
          if(st.rr)o+='<rect x="'+(X(W)-rr)+'" y="'+Y(H)+'" width="'+rr+'" height="'+((H-lo)*k)+'" fill="url(#gr)" stroke="none"/>';
          o+='<rect x="'+X(nl)+'" y="'+Y(z1)+'" width="'+(1000*k)+'" height="'+(800*k)+'" fill="#c9cfd8" stroke="#4a5564" stroke-width="1.4"/>';
          o+='<rect x="'+(X(nl)+5)+'" y="'+(Y(z1)+5)+'" width="'+(1000*k-5)+'" height="'+(800*k-5)+'" fill="#dfe3e9" stroke="none"/>';
          if(g>0){var ln='#e27a1c',sw=Math.max(g*k*1.6,1.1);
            [nl/2,nr+nl/2].forEach(function(u){o+='<line x1="'+X(u+g/2)+'" y1="'+Y(H)+'" x2="'+X(u+g/2)+'" y2="'+Y(lo)+'" stroke="'+ln+'" stroke-width="'+sw+'"/>';});
            [nl+g/2,nr-g/2].forEach(function(u){o+='<line x1="'+X(u)+'" y1="'+Y(H)+'" x2="'+X(u)+'" y2="'+Y(z1)+'" stroke="'+ln+'" stroke-width="'+sw+'"/><line x1="'+X(u)+'" y1="'+Y(z0)+'" x2="'+X(u)+'" y2="'+Y(lo)+'" stroke="'+ln+'" stroke-width="'+sw+'"/>';});}
          if(st.design=='shelf'){var u0=(W-1690)/2;o+='<rect x="'+X(u0)+'" y="'+Y(350)+'" width="'+(1690*k)+'" height="'+Math.max(50*k,4)+'" rx="2" fill="#ffffff" stroke="#1d5fd0" stroke-width="1.5"/>';}
          o+='<defs><linearGradient id="gl" x1="0" x2="1"><stop offset="0" stop-color="#b9c0cb"/><stop offset="1" stop-color="#fbfbfc" stop-opacity="0"/></linearGradient><linearGradient id="gr" x1="1" x2="0"><stop offset="0" stop-color="#b9c0cb"/><stop offset="1" stop-color="#fbfbfc" stop-opacity="0"/></linearGradient></defs>';
          o+='<text x="'+X(W/2)+'" y="'+(Y(z0)+13)+'" font-size="10" fill="#6a7482" text-anchor="middle">구멍 1000 × 800</text>';
          el('front').innerHTML=o;
          // 위에서 본 모양: 깊이를 3배로 키워 그린다 (둥근 끝과 선반·하부단이 보이게)
          var kd=k*3,ty=6,p='<rect x="0" y="0" width="330" height="58" fill="#eef1f5"/>',r=70;
          function TX(u){return ox+u*k;}function TY(d){return ty+d*kd;}
          var d='M'+TX(0)+' '+TY(0)+' L'+TX(W)+' '+TY(0);
          if(st.rr){d+=' L'+TX(W)+' '+TY(T-r)+' Q'+TX(W)+' '+TY(T)+' '+TX(W-r*1.6)+' '+TY(T);}else{d+=' L'+TX(W)+' '+TY(T);}
          d+=' L'+TX(nr)+' '+TY(T)+' L'+TX(nr)+' '+TY(B)+' L'+TX(nl)+' '+TY(B)+' L'+TX(nl)+' '+TY(T);
          if(st.rl){d+=' L'+TX(r*1.6)+' '+TY(T)+' Q'+TX(0)+' '+TY(T)+' '+TX(0)+' '+TY(T-r);}else{d+=' L'+TX(0)+' '+TY(T);}
          d+=' Z';
          p+='<path d="'+d+'" fill="#fbfbfc" stroke="#4a5564" stroke-width="1.3"/>';
          if(st.design=='shelf'){var s0=(W-1690)/2;p+='<rect x="'+TX(s0)+'" y="'+TY(T)+'" width="'+(1690*k)+'" height="'+(150*kd)+'" rx="5" fill="#ffffff" stroke="#1d5fd0" stroke-width="1.3"/>';}
          if(st.design=='base'){var f=B+150,bd='M'+TX(0)+' '+TY(B)+' L'+TX(W)+' '+TY(B);
            if(st.rr){bd+=' L'+TX(W)+' '+TY(f-r)+' Q'+TX(W)+' '+TY(f)+' '+TX(W-r*1.6)+' '+TY(f);}else{bd+=' L'+TX(W)+' '+TY(f);}
            if(st.rl){bd+=' L'+TX(r*1.6)+' '+TY(f)+' Q'+TX(0)+' '+TY(f)+' '+TX(0)+' '+TY(f-r);}else{bd+=' L'+TX(0)+' '+TY(f);}
            p+='<path d="'+bd+' Z" fill="none" stroke="#1d5fd0" stroke-width="1.3" stroke-dasharray="4 3"/>';}
          el('top').innerHTML=p;
        }
        function load(){
          seg('design',[['basic','기본'],['shelf','선반'],['base','하부단']],st.design,function(k){st.design=k;load();send();});
          seg('ends',[['l','왼쪽 끝'],['r','오른쪽 끝']],function(k){return k=='l'?st.rl==1:st.rr==1;},function(k){if(k=='l')st.rl=st.rl?0:1;else st.rr=st.rr?0:1;load();send();});
          seg('finish',[['film','필름 (메지 있음)'],['paint','도장 (메지 없음)']],st.finish,function(k){st.finish=k;load();send();});
          seg('meji',[['5','5 mm'],['9','9 mm']],String(st.meji),function(k){st.meji=parseInt(k,10);load();send();});
          el('rmeji').style.display=(st.finish=='film')?'':'none';
          draw();
        }
        load();booted=true;
        el('pv').onclick=function(){send();};          // 그림을 누르면 지금 고른 그대로 넣기를 시작한다
        </script></body></html>
      HTML
    end

    def self.close
      d = @dlg
      @dlg = nil
      d.close if d && d.visible?
    rescue StandardError
      nil
    end

    def self.show
      if @dlg && @dlg.visible?
        @dlg.bring_to_front
      else
        @dlg = UI::HtmlDialog.new(dialog_title: '목공 · 반매립', preferences_key: 'DabinWoodworkPanel',
                                  width: 390, height: 660, resizable: true,
                                  style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('set') do |_ctx, json|
          begin
            h = JSON.parse(json.to_s)
            Sketchup.write_default(DICT, 'design', h['design'].to_s) if DESIGNS.key?(h['design'].to_s)
            Sketchup.write_default(DICT, 'round_l', h['rl'].to_i == 1 ? 1 : 0)
            Sketchup.write_default(DICT, 'round_r', h['rr'].to_i == 1 ? 1 : 0)
            Sketchup.write_default(DICT, 'finish', h['finish'].to_s) if %w[film paint].include?(h['finish'].to_s)
            Sketchup.write_default(DICT, 'meji', h['meji'].to_i) if [5, 9].include?(h['meji'].to_i)
          rescue StandardError => e
            DabinWoodwork.log("설정 오류: #{e.class}: #{e.message}")
          end
          Sketchup.focus if Sketchup.respond_to?(:focus)          # 고르면 바로 넣기 도구가 켜진다. 창은 닫지 않는다
          Sketchup.active_model.select_tool(Tool.new)
        end
        dlg.set_html(html)
        dlg.center
        dlg.show
      end
    end
  end

  # 목공 종류 막대: 목공 버튼을 누르면 화면 위쪽 가운데에 파란 버튼(반매립 · 가벽 · 단열)이 뜬다. 창이 아니라 화면에 그려서 늘 같은 자리에 고정된다.
  #   화면을 돌리거나 옮기는 동안에도 보이게 오버레이(스케치업 2023 이상)로 그리고, 오버레이가 없으면 도구가 직접 그린다
  # ------------------------------------------------------------------
  # 가벽: 버튼을 켜 둔 동안 스케치업으로 그리는 것(선 · 면 · 그룹)은 모두 [목공] 태그로 들어간다 → 제안서의 목공 쪽에 나온다
  #   그리는 도중에는 건드리지 않고, 그리기 한 번이 끝난 뒤(되돌리기 한 묶음이 닫힌 뒤)에 태그만 바꾼다. 되돌리기는 그리기와 한 번에 된다
  # ------------------------------------------------------------------
  module Wall
    TAG = '목공' unless defined?(TAG)
    @on = false
    @q ||= []

    def self.on?
      @on ? true : false
    end

    class Ents < Sketchup::EntitiesObserver
      def onElementAdded(_ents, e)
        Wall.queue(e)
      end
    end

    class Model < Sketchup::ModelObserver
      def onActivePathChanged(model)
        Wall.watch(model)
      end

      def onTransactionCommit(_model)
        Wall.flush_soon
      end
    end

    def self.start(model)
      stop(model)
      @on = true
      @q = []
      @watched = []
      @eo = Ents.new
      @mo = Model.new
      model.add_observer(@mo)
      watch(model)
      DabinWoodwork.log('가벽 켬')
    rescue StandardError => e
      DabinWoodwork.log("가벽 켜기 오류: #{e.class}: #{e.message}")
    end

    # 지금 그리고 있는 곳(모델 맨 바깥, 또는 열어 둔 그룹 안)을 지켜본다
    def self.watch(model)
      return unless @on
      ents = model.active_entities
      return if @watched.any? { |x| x.equal?(ents) }
      ents.add_observer(@eo)
      @watched << ents
    rescue StandardError => e
      DabinWoodwork.log("가벽 지켜보기 오류: #{e.class}: #{e.message}")
    end

    def self.stop(model)
      return unless @on
      flush
      @on = false
      (@watched || []).each do |ents|
        begin
          ents.remove_observer(@eo)
        rescue StandardError
          nil
        end
      end
      @watched = []
      begin
        model.remove_observer(@mo) if @mo
      rescue StandardError
        nil
      end
      DabinWoodwork.log('가벽 끔')
    end

    def self.queue(e)
      @q << e if @on && !@busy
    end

    def self.flush_soon
      return if !@on || @busy || @q.empty? || @soon
      @soon = true
      UI.start_timer(0, false) do
        @soon = false
        flush
      end
    end

    # 다빈 루비가 만든 것(조명 · 가구 · 문 …)은 건드리지 않는다
    def self.dabin?(e)
      ds = e.attribute_dictionaries
      ds ? ds.any? { |d| d.name.to_s.start_with?('Dabin') } : false
    end

    def self.flush
      return if @busy || @q.nil? || @q.empty?
      model = Sketchup.active_model
      list = @q.select { |e| e.respond_to?(:valid?) && e.valid? }.uniq
      @q = []
      tag = model.layers[TAG] || nil
      todo = list.select do |e|
        (e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge) || e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && (tag.nil? || e.layer != tag) && !dabin?(e)
      end
      return if todo.empty?
      @busy = true
      model.start_operation('목공 태그', true, false, true)          # 방금 그린 것과 한 묶음으로 (되돌리기 한 번)
      tag ||= model.layers.add(TAG)
      todo.each do |e|
        next unless e.valid?
        e.layer = tag
        e.set_attribute(DICT, 'kind', 'wall') if e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      end
      model.commit_operation
      DabinWoodwork.log("가벽: #{todo.size}개를 목공 태그로")
    rescue StandardError => e
      DabinWoodwork.log("가벽 태그 오류: #{e.class}: #{e.message}")
    ensure
      @busy = false
    end
  end

  module Bar
    remove_const(:KINDS) if const_defined?(:KINDS)
    KINDS = [%w[tv 반매립], %w[wall 가벽], %w[insul 단열], %w[well 우물천장], %w[arch 아치게이트], %w[mould 몰딩], %w[base 걸레받이]].freeze
    READY = %w[tv wall insul well arch mould base].freeze          # 지금 작동하는 종류
    # 버튼은 한 번에 하나만 켜진다 (@cur = 켜진 종류). 켜진 버튼을 다시 누르면 꺼진다. × 는 전부 끄고 막대를 없앤다
    def self.cur
      @cur
    end
    @hover = nil
    @on = false
    @tex = nil; @tex_err = false          # 파일을 다시 읽으면 버튼 그림도 새로 읽는다
    @ov ||= nil          # 파일을 다시 읽어도 이미 달아 둔 오버레이는 그대로 쓴다

    def self.scale
      s = UI.respond_to?(:scale_factor) ? UI.scale_factor.to_f : 1.0
      s > 0 ? s : 1.0
    rescue StandardError
      1.0
    end

    # 버튼 자리들 [[종류, 이름, x0, y0, x1, y1], …] (화면 픽셀)
    def self.rects(view)
      s = scale
      bw = 124 * s; bh = 44 * s; gap = 10 * s
      total = bw * KINDS.size + gap * (KINDS.size - 1)
      x = (view.vpwidth - total) / 2.0
      y = 12 * s
      KINDS.each_with_index.map { |(k, n), i| [k, n, x + i * (bw + gap), y, x + i * (bw + gap) + bw, y + bh] }
    end

    # 끄기 버튼(작은 × 동그라미): 버튼 줄 오른쪽 끝 옆
    def self.close_rect(view)
      s = scale
      last = rects(view).last
      sz = 26 * s
      x0 = last[4] + 12 * s; y0 = (last[3] + last[5]) / 2.0 - sz / 2.0
      [x0, y0, x0 + sz, y0 + sz]
    end

    def self.hit(view, x, y)
      return nil unless @on
      r = rects(view).find { |_k, _n, x0, y0, x1, y1| x >= x0 && x <= x1 && y >= y0 && y <= y1 }
      return r[0] if r
      cx0, cy0, cx1, cy1 = close_rect(view)
      x >= cx0 && x <= cx1 && y >= cy0 && y <= cy1 ? 'close' : nil
    end

    # 목공 도구가 꺼져 있을 때(스페이스로 선택 도구가 된 뒤)도 버튼이 눌리게: 마우스가 버튼 위로 오면 목공 도구를 잠깐 켜고, 벗어나면 선택 도구로 돌려놓는다
    def self.ours?(t)
      t.is_a?(KindTool) || t.is_a?(Tool) || t.is_a?(InsulTool)
    end

    def self.overlay_move(x, y, view)
      return unless @on
      model = view.model
      t = model.tools.respond_to?(:active_tool) ? model.tools.active_tool : nil
      return if ours?(t)                                   # 목공 도구가 켜져 있으면 그 도구가 직접 처리한다
      # (켜진 버튼은 스페이스로 선택 도구가 돼도 눌린 채로 남는다 — 끄는 것은 그 버튼을 다시 누르거나, 다른 버튼 · × 를 누를 때)
      if Sketchup.version.to_f >= 25.0                     # 2025 부터 오버레이의 마우스 좌표는 논리 픽셀
        sc = scale; x *= sc; y *= sc
      end
      k = hit(view, x, y)
      return unless k
      @hover = k
      # 어떤 도구를 쓰는 중이든(다른 루비의 넣기 도구 포함) 버튼이 눌리게: 쓰던 도구 위에 잠깐 얹었다가, 버튼에서 벗어나면 내려서 쓰던 도구로 돌아간다
      model.tools.push_tool(KindTool.new(true))
    rescue StandardError => e
      DabinWoodwork.log("막대 마우스 오류: #{e.class}: #{e.message}")
    end

    # 끄기: 막대를 없애고 선택 도구로 돌아간다
    # 그 종류의 설정창 (떠 있을 때만)
    def self.dialog_of(kind)
      pm = case kind.to_s
           when 'tv' then Panel
           when 'arch' then defined?(::DabinArch::Panel) ? ::DabinArch::Panel : nil
           when 'well' then defined?(::DabinWell::Panel) ? ::DabinWell::Panel : nil
           when 'mould', 'base' then defined?(::DabinBaseboard::Panel) ? ::DabinBaseboard::Panel : nil
           end
      d = pm ? pm.instance_variable_get(:@dlg) : nil
      d && d.respond_to?(:visible?) && d.visible? ? d : nil
    rescue StandardError
      nil
    end

    # 그 종류의 설정창을 닫는다 (다른 버튼으로 넘어가거나 끌 때)
    def self.shut(kind)
      case kind.to_s
      when 'tv' then Panel.close
      when 'arch' then ::DabinArch::Panel.close if defined?(::DabinArch::Panel) && ::DabinArch::Panel.respond_to?(:close)
      when 'well', 'mould', 'base'
        pm = kind.to_s == 'well' ? (defined?(::DabinWell::Panel) ? ::DabinWell::Panel : nil) : (defined?(::DabinBaseboard::Panel) ? ::DabinBaseboard::Panel : nil)
        d = pm ? pm.instance_variable_get(:@dlg) : nil
        d.close if d && d.respond_to?(:visible?) && d.visible?
      end
    rescue StandardError => e
      DabinWoodwork.log("설정창 닫기 오류(#{kind}): #{e.class}: #{e.message}")
    end

    def self.close(model)
      Wall.stop(model)
      shut(@cur)
      @cur = nil
      @on = false; @hover = nil; @picked = false
      @ov.enabled = false if @ov && @ov.valid?
      t = model.tools.respond_to?(:active_tool) ? model.tools.active_tool : nil
      model.select_tool(nil) if ours?(t)
      model.active_view.invalidate
    rescue StandardError => e
      DabinWoodwork.log("막대 끄기 오류: #{e.class}: #{e.message}")
    end

    def self.hover=(k)
      @hover = k
    end

    def self.hover
      @hover
    end

    def self.on?
      @on
    end

    def self.overlay?
      @ov && @ov.valid? && @ov.enabled?
    rescue StandardError
      false
    end

    def self.round_rect(x0, y0, x1, y1, r)
      pts = []
      [[x1 - r, y0 + r, -90], [x1 - r, y1 - r, 0], [x0 + r, y1 - r, 90], [x0 + r, y0 + r, 180]].each do |cx, cy, a0|
        (0..5).each { |i| a = (a0 + 90.0 * i / 5) * Math::PI / 180.0; pts << Geom::Point3d.new(cx + r * Math.cos(a), cy + r * Math.sin(a), 0) }
      end
      pts
    end

    # 버튼 그림(btn_종류_상태.png — n 보통 / h 마우스 올림 / a 지금 고른 것 / d 준비 중)을 화면에 붙인다. 그림을 못 쓰면 false
    def self.draw_images(view, cur)
      return false unless view.respond_to?(:load_texture) && defined?(Sketchup::ImageRep)
      @tex ||= {}
      pad = 8 * scale
      rects(view).each do |k, _n, x0, y0, x1, y1|
        st = if !READY.include?(k) then 'd'
             elsif @hover == k then 'h'
             elsif @cur == k then 'a'
             else 'n'
             end
        key = "#{k}_#{st}"
        unless @tex.key?(key)
          f = File.join(File.dirname(__FILE__), "btn_#{key}.png")
          return false unless File.exist?(f)
          @tex[key] = view.load_texture(Sketchup::ImageRep.new(f))
        end
        pts = [[x0 - pad, y0 - pad], [x1 + pad, y0 - pad], [x1 + pad, y1 + pad], [x0 - pad, y1 + pad]].map { |px, py| Geom::Point3d.new(px, py, 0) }
        uvs = [[0, 1], [1, 1], [1, 0], [0, 0]].map { |a, b| Geom::Point3d.new(a, b, 0) }
        view.drawing_color = Sketchup::Color.new(255, 255, 255)
        view.draw2d(GL_QUADS, pts, texture: @tex[key], uvs: uvs)
      end
      ck = "close_#{@hover == 'close' ? 'h' : 'n'}"
      unless @tex.key?(ck)
        f = File.join(File.dirname(__FILE__), "btn_#{ck}.png")
        return false unless File.exist?(f)
        @tex[ck] = view.load_texture(Sketchup::ImageRep.new(f))
      end
      x0, y0, x1, y1 = close_rect(view)
      pts = [[x0 - pad, y0 - pad], [x1 + pad, y0 - pad], [x1 + pad, y1 + pad], [x0 - pad, y1 + pad]].map { |px, py| Geom::Point3d.new(px, py, 0) }
      uvs = [[0, 1], [1, 1], [1, 0], [0, 0]].map { |a, b| Geom::Point3d.new(a, b, 0) }
      view.drawing_color = Sketchup::Color.new(255, 255, 255)
      view.draw2d(GL_QUADS, pts, texture: @tex[ck], uvs: uvs)
      true
    rescue StandardError => e
      DabinWoodwork.log("버튼 그림 오류: #{e.class}: #{e.message}") unless @tex_err
      @tex_err = true
      false
    end

    def self.draw(view)
      return unless @on
      s = scale
      cur = Sketchup.read_default(DICT, 'kind', 'tv').to_s
      return if !@tex_err && draw_images(view, cur)
      rects(view).each do |k, n, x0, y0, x1, y1|
        ready = READY.include?(k)
        fill = if !ready then Sketchup::Color.new(150, 178, 226)
               elsif @hover == k then Sketchup::Color.new(52, 120, 235)
               else Sketchup::Color.new(29, 95, 208)
               end
        pts = round_rect(x0, y0, x1, y1, 8 * s)
        view.drawing_color = fill
        view.draw2d(GL_POLYGON, pts)
        view.line_stipple = ''
        view.line_width = (ready && @cur == k && @hover != k) ? 2 : 1
        view.drawing_color = Sketchup::Color.new(18, 64, 150)
        view.draw2d(GL_LINE_LOOP, pts)
        cx = (x0 + x1) / 2.0
        white = Sketchup::Color.new(255, 255, 255)
        begin
          if ready
            view.draw_text(Geom::Point3d.new(cx, y0 + 9 * s, 0), n, size: 12, bold: true, color: white, align: TextAlignCenter)
          else
            view.draw_text(Geom::Point3d.new(cx, y0 + 3 * s, 0), n, size: 11, bold: true, color: white, align: TextAlignCenter)
            view.draw_text(Geom::Point3d.new(cx, y0 + 21 * s, 0), '준비 중', size: 8, color: white, align: TextAlignCenter)
          end
        rescue StandardError
          view.draw_text(Geom::Point3d.new(x0 + 30 * s, y0 + 10 * s, 0), n)
        end
      end
      x0, y0, x1, y1 = close_rect(view)
      view.drawing_color = @hover == 'close' ? Sketchup::Color.new(239, 68, 68) : Sketchup::Color.new(255, 255, 255)
      view.draw2d(GL_POLYGON, round_rect(x0, y0, x1, y1, (x1 - x0) / 2.0 - 0.5))
      view.line_width = 2
      view.drawing_color = @hover == 'close' ? Sketchup::Color.new(255, 255, 255) : Sketchup::Color.new(88, 104, 134)
      a = (x1 - x0) * 0.3; cx = (x0 + x1) / 2.0; cy = (y0 + y1) / 2.0
      view.draw2d(GL_LINES, [Geom::Point3d.new(cx - a, cy - a, 0), Geom::Point3d.new(cx + a, cy + a, 0), Geom::Point3d.new(cx - a, cy + a, 0), Geom::Point3d.new(cx + a, cy - a, 0)])
    rescue StandardError => e
      DabinWoodwork.log("막대 그리기 오류: #{e.class}: #{e.message}")
    end

    # 단열 버튼이 켜져 있는 동안에는 스페이스 등으로 선택 도구가 돼도 단열 표시 도구로 되돌린다 (끄는 것은 단열 버튼을 다시 누르거나 다른 버튼 · ×)
    class Keep < Sketchup::ToolsObserver
      def onActiveToolChanged(tools, _name, id)
        return unless id == 21022 && Bar.cur == 'insul' && Bar.on?
        model = tools.model
        UI.start_timer(0.0, false) do
          begin
            t = model.tools.respond_to?(:active_tool) ? model.tools.active_tool : nil
            model.select_tool(InsulTool.new) if Bar.cur == 'insul' && Bar.on? && model.tools.active_tool_id == 21022 && !Bar.ours?(t)
          rescue StandardError => e
            DabinWoodwork.log("단열 도구 되돌리기 오류: #{e.class}: #{e.message}")
          end
        end
      end
    end
    @keep ||= {}

    # 켜져 있던 버튼을 모두 끈다 (막대는 그대로)
    def self.reset(model)
      Wall.stop(model) if @cur == 'wall'
      shut(@cur) if @cur
      @cur = nil
      @hover = nil
    rescue StandardError => e
      @cur = nil
      DabinWoodwork.log("버튼 끄기 오류: #{e.class}: #{e.message}")
    end

    def self.keep(model)
      return if @keep[model.object_id]          # 모델마다 한 번만 단다
      @keep[model.object_id] = Keep.new
      model.tools.add_observer(@keep[model.object_id])
    end

    def self.turn_on(model)
      @on = true
      keep(model)
      if defined?(Sketchup::Overlay) && model.respond_to?(:overlays)
        begin
          @ov = nil unless @ov && @ov.valid? && model.overlays.to_a.include?(@ov)
          @ov ||= model.overlays.to_a.find { |o| o.respond_to?(:overlay_id) && o.overlay_id == 'dabin.woodwork.bar' }          # 이 모델에 이미 달려 있으면 그것을 쓴다
          if @ov && @ov.instance_variable_get(:@ver) != Layer::VER      # 예전 판의 오버레이(마우스를 못 받는다)는 떼고 새로 단다
            begin
              model.overlays.remove(@ov)
              @ov = nil
            rescue StandardError => e
              DabinWoodwork.log("예전 오버레이 떼기 오류: #{e.class}: #{e.message}")          # 못 떼면 그대로 쓴다 (스케치업을 다시 켜면 새로 달린다)
            end
          end
          unless @ov
            @ov = Layer.new
            model.overlays.add(@ov)
          end
          @ov.enabled = true
        rescue StandardError => e
          DabinWoodwork.log("오버레이 오류: #{e.class}: #{e.message}")
          @ov = nil
        end
      end
      model.active_view.invalidate
    end

    def self.turn_off(model)
      @on = false
      @hover = nil
      @picked = false
      model.active_view.invalidate
    rescue StandardError
      nil
    end

    # 목공 도구에서 다른 도구로 넘어갔으면(스페이스 등) 막대를 내린다. 화면을 돌리거나 옮기는 동안에는 그대로 둔다
    # 목공 도구에서 나갈 때(스페이스 등): 막대는 그대로 둔다 — 끄는 것은 × 버튼으로만. (오버레이를 못 쓰는 옛 스케치업에서만 예전처럼 같이 꺼진다)
    def self.leave(model)
      @hover = nil
      UI.start_timer(0.05, false) do
        begin
          next if overlay?
          t = model.tools.respond_to?(:active_tool) ? model.tools.active_tool : nil
          turn_off(model) unless ours?(t)
        rescue StandardError
          turn_off(model)
        end
      end
    end

    def self.pick(k, model)
      return close(model) if k.to_s == 'close'
      k = k.to_s
      return unless READY.include?(k)
      was = @cur
      Wall.stop(model) if was == 'wall'                     # 다른 버튼을 누르면 앞의 것은 꺼진다
      old = was ? dialog_of(was) : nil                      # 앞의 것의 설정창: 새 창을 같은 자리에 먼저 띄운 뒤에 닫는다 (깜빡이지 않게)
      pos = begin
        old ? old.get_position : nil
      rescue StandardError
        nil
      end
      if was == k                                           # 켜진 버튼을 다시 눌렀다: 끈다
        shut(was)
        @cur = nil
        model.select_tool(nil)
        model.active_view.invalidate
        return
      end
      @cur = k
      Sketchup.write_default(DICT, 'kind', k)
      # 다른 버튼을 누르면 앞의 도구(단열 표시 · 반매립 넣기)는 바로 꺼진다 — 새로 누른 것이 자기 도구를 늦게 켜거나 안 켜도 앞의 것이 남지 않게
      t0 = model.tools.respond_to?(:active_tool) ? model.tools.active_tool : nil
      model.select_tool(nil) if (t0.is_a?(InsulTool) || t0.is_a?(Tool)) && !%w[tv insul].include?(k)
      case k
      when 'tv'
        Panel.show
        Sketchup.focus if Sketchup.respond_to?(:focus)
        model.select_tool(Tool.new)          # 창이 열리면 지난번 고른 그대로 바로 넣을 수 있다
      when 'insul'
        Sketchup.focus if Sketchup.respond_to?(:focus)
        model.select_tool(InsulTool.new)
      when 'wall'                            # 가벽: 켜 둔 동안 그리는 것은 모두 목공 태그로 가고, 제안서의 목공 쪽에 나온다
        model.select_tool(nil)
        Wall.start(model)
        Sketchup.status_text = '목공 · 가벽: 켜 둔 동안 그리는 것은 모두 [목공] 태그로 들어가고 제안서의 목공 쪽에 나옵니다. 끄려면 가벽 버튼을 다시 누르세요.'
      when 'well' then other(model, '우물천장', defined?(::DabinWell) && ::DabinWell.respond_to?(:start_wood)) { ::DabinWell.start_wood }
      when 'arch' then other(model, '아치게이트', defined?(::DabinArch) && ::DabinArch.respond_to?(:start_wood)) { ::DabinArch.start_wood }
      when 'mould', 'base' then other(model, '걸레받이·몰딩', defined?(::DabinBaseboard) && ::DabinBaseboard.respond_to?(:start_wood)) { ::DabinBaseboard.start_wood(k) }
      end
      @cur = k                               # (도구를 바꾸는 사이에 꺼짐으로 바뀌었을 수 있다)
      if old
        nd = dialog_of(k)
        if nd && nd.equal?(old)              # 같은 창(몰딩 ↔ 걸레받이): 닫지 않고 종류만 바꾼다
          begin
            nd.execute_script("try{cat='#{k == 'base' ? 'base' : 'mould'}';load();}catch(e){}")
            model.select_tool(::DabinBaseboard::BaseTool.new) if defined?(::DabinBaseboard::BaseTool)
          rescue StandardError => e
            DabinWoodwork.log("창 종류 바꾸기 오류: #{e.class}: #{e.message}")
          end
        else
          begin
            nd.set_position(pos[0].to_i, pos[1].to_i) if nd && pos
          rescue StandardError
            nil
          end
          shut(was)
        end
      end
      model.active_view.invalidate
    end

    # 다른 루비를 목공으로 연다: 그렇게 넣은 것은 제안서의 목공 쪽에 나온다
    def self.other(model, name, ok)
      if ok
        yield
      else
        @cur = nil
        UI.messagebox("#{name} 루비가 설치되어 있지 않거나 예전 판입니다. 설치센터에서 #{name}을(를) 설치(업데이트)해 주세요.")
      end
    rescue StandardError => e
      @cur = nil
      DabinWoodwork.log("#{name} 열기 오류: #{e.class}: #{e.message}")
    end

    if defined?(Sketchup::Overlay)
      class Layer < Sketchup::Overlay
        remove_const(:VER) if const_defined?(:VER)
        VER = 2

        def initialize
          @ver = VER
          super('dabin.woodwork.bar', '목공 종류 막대', description: '목공 종류(반매립 · 가벽 · 단열) 버튼을 화면 위쪽에 그립니다.')
        end

        def draw(view)
          Bar.draw(view)
        end

        def onMouseMove(_flags, x, y, view)
          Bar.overlay_move(x, y, view)
        end
      end
    end
  end

  # 종류를 고르기 전의 도구: 위쪽 버튼만 받는다
  class KindTool
    @@cursor = nil unless defined?(@@cursor)

    # armed = 선택 도구를 쓰다가 마우스가 버튼 위로 와서 잠깐 켜진 것 → 버튼에서 벗어나면 선택 도구로 돌아간다
    def initialize(armed = false)
      @armed = armed
    end

    def activate
      Bar.turn_on(Sketchup.active_model)
      Sketchup.status_text = '목공: 화면 위쪽의 버튼에서 종류를 고르세요. (반매립 · 가벽 · 단열 · × 끄기)'
    end

    def deactivate(view)
      Bar.leave(view.model)
      view.invalidate
    end

    def resume(view)
      view.invalidate
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def onMouseMove(_flags, x, y, view)
      k = Bar.hit(view, x, y)
      if k.nil? && @armed                 # 버튼에서 벗어났다: 쓰던 도구로 돌아간다
        Bar.hover = nil
        view.model.tools.pop_tool
        return
      end
      return if k == Bar.hover
      Bar.hover = k
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      k = Bar.hit(view, x, y)
      Bar.pick(k, view.model) if k
    end

    def draw(view)
      Bar.draw(view) unless Bar.overlay?
    end
  end

  # 단열 표시: 면 위에 네모를 그리면(스케치업 사각형 도구처럼) 단열 표시(건축 도면의 꽈배기 무늬, 핑크)를 깐다.
  #   벽 면에서 그리면 그 벽의 위(위에서 본 벽 두께 안)에 끈 가로 길이만큼 폭 100 띠로, 천장·벽 윗면에서 그리면 그 네모 그대로.
  #   실제 두께가 있는 판이 아니라 표시다 — 방 크기는 바뀌지 않는다.
  module Insul
    remove_const(:THICK) if const_defined?(:THICK, false)
    THICK = 100.0          # 무늬 한 줄의 폭 (단열 두께 100)
    HATCH = 'insul_pink.png' unless defined?(HATCH)
    remove_const(:TAG) if const_defined?(:TAG)
    TAG = '목공'          # 목공에서 만드는 것은 모두 목공 태그로 (예전에는 '단열' 태그)
    MAT = '단열 표시' unless defined?(MAT)

    def self.material(model)
      m = model.materials[MAT]
      return m if m && m.texture && File.basename(m.texture.filename.to_s) == HATCH          # 예전 무늬(노랑)면 핑크로 바꾼다
      m ||= model.materials.add(MAT)
      m.color = Sketchup::Color.new(255, 196, 214)
      f = File.join(File.dirname(__FILE__), HATCH)
      if File.exist?(f)
        m.texture = f
        m.texture.size = [THICK * MM, THICK * MM] if m.texture
      end
      m
    end

    # pl = { o: 첫 구석(월드), ax: 가로 방향, ay: 세로 방향, n: 보는 쪽 방향 }, du·dv = 첫 구석에서 반대쪽 구석까지 (인치, 음수일 수 있음)
    # spans = 가로(ax) 방향으로 실제로 표시할 구간들 [[a, b]…] (첫 구석 기준, 인치). 창·문 자리를 건너뛸 때 여러 개가 된다 — 한 묶음 안에 조각으로 들어간다
    def self.build(model, pl, du, dv, spans = nil)
      inv = model.edit_transform.inverse
      o = pl[:o].offset(pl[:n], 1.0 * MM)          # 면과 겹쳐 깜빡이지 않게 보는 쪽으로 1mm 띄운다
      o = o.offset(pl[:ay], dv) if dv < 0
      h = dv.abs
      spans ||= [[[0.0, du].min, [0.0, du].max]]
      w = spans.sum { |a, b| b - a }
      grp = model.active_entities.add_group
      mat = material(model)
      o0 = o.offset(pl[:ax], spans.first[0])
      spans.each do |a, b|
        oa = o.offset(pl[:ax], a)
        ob = o.offset(pl[:ax], b)
        face = grp.entities.add_face([oa, ob, ob.offset(pl[:ay], h), oa.offset(pl[:ay], h)].map { |q| q.transform(inv) })
        face.reverse! if face.normal % pl[:n].transform(inv) < 0
        face.material = mat
        face.back_material = mat
        paint(face, mat, pl, o0, w, h, inv)
      end
      wm = (w / MM).round; hm = (h / MM).round
      where = pl[:n].z < -0.95 ? 'ceil' : (pl[:n].z > 0.95 ? 'top' : 'wall')
      grp.name = "단열 표시#{where == 'ceil' ? ' (천장)' : ''} · #{wm} × #{hm}"
      grp.layer = model.layers[TAG] || model.layers.add(TAG)
      grp.set_attribute(DICT, 'kind', 'insul')
      grp.set_attribute(DICT, 'where', where)
      grp.set_attribute(DICT, 'w', wm)
      grp.set_attribute(DICT, 'h', hm)
      [grp, wm, hm, where]
    end

    def self.paint(face, mat, pl, o, w, h, inv)
      if mat.texture
        # 무늬는 긴 쪽을 따라 이어진다. 좁은 띠(300 이하)면 한 줄이 띠 폭에 꼭 맞게, 넓으면 100 폭 줄이 반복된다
        long, short, ll, sl = w >= h ? [pl[:ax], pl[:ay], w, h] : [pl[:ay], pl[:ax], h, w]
        tile = sl <= 300.0 * MM ? sl : THICK * MM
        begin
          l0 = o.transform(inv)
          l1 = o.offset(long, tile).transform(inv)
          l2 = o.offset(short, tile).transform(inv)
          face.position_material(mat, [l0, Geom::Point3d.new(0, 0, 0), l1, Geom::Point3d.new(1, 0, 0), l2, Geom::Point3d.new(0, 1, 0)], true)
        rescue StandardError => e
          DabinWoodwork.log("단열 무늬 놓기 오류: #{e.class}: #{e.message}")
        end
      end
    end
  end

  # 단열 표시 도구: 스케치업의 사각형 도구처럼 움직인다 — 눌러서 끌다가 놓아도 되고, 한 번 클릭한 뒤 옮겨 다시 클릭해도 된다. 끝점·선·중간점에 붙는다
  class InsulTool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @ip = Sketchup::InputPoint.new
      @ip2 = Sketchup::InputPoint.new
      @pl = nil          # 첫 구석을 찍은 면
      @du = 0.0; @dv = 0.0
      @sticky = false
      Bar.turn_on(Sketchup.active_model)
      help
    end

    def deactivate(view)
      Bar.leave(view.model)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = '단열 표시: 벽이나 천장 면 위에서 드래그해 네모를 그리세요. (클릭 → 옮기기 → 클릭도 됩니다 · 끝점과 선에 붙습니다 · Esc = 취소)'
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor_drag.png')
        File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def onCancel(_reason, view)
      @pl = nil
      @sticky = false
      help
      view.invalidate
    end

    # 첫 구석: 마우스 아래의 면과 그 면 위의 가로·세로 방향
    def start_at(view, x, y)
      @ip.pick(view, x, y)
      return nil unless @ip.valid?
      f = @ip.face
      return nil unless f
      n = f.normal.transform(@ip.transformation)
      return nil if n.length.to_f < 1.0e-9
      n.normalize!
      n.reverse! if n % view.camera.direction > 0          # 보는 쪽을 향하게
      up = Geom::Vector3d.new(0, 0, 1)
      if n.z.abs > 0.95
        ax = Geom::Vector3d.new(1, 0, 0); ay = Geom::Vector3d.new(0, 1, 0)
      else
        ax = up.cross(n); ax.normalize!
        ay = n.cross(ax); ay.normalize!
      end
      tr = @ip.transformation
      # 같은 벽면을 이루는 면들 (창 아래 턱처럼 선으로 나뉘어 있어도 한 벽면으로 본다) → 띠는 늘 그 벽의 맨 위 높이에 놓는다 (창 아래 높이에 놓여 샤시에 가려지지 않게)
      cof = [f]
      if n.z.abs < 0.05 && f.parent.respond_to?(:entities)
        pln = f.plane
        cof = f.parent.entities.grep(Sketchup::Face).select { |g| g.normal.parallel?(f.normal) && g.vertices.first.position.distance_to_plane(pln) < 0.5 * MM }
        cof = [f] if cof.empty?
      end
      zs = cof.flat_map { |g| g.outer_loop.vertices.map { |v| v.position.transform(tr).z.to_f } }
      { o: @ip.position, ax: ax, ay: ay, n: n, ztop: zs.max, zbot: zs.min, f: f, tr: tr, cof: cof }
    end

    # 벽 면에 그린 네모 → 그 벽의 윗면(위에서 보면 벽 두께 안)에 놓일 띠. 벽 면에는 남기지 않고, 끈 가로 구간만큼 벽 위에 폭 100 으로 표시한다
    def top_band(pl)
      return nil unless pl && pl[:n].z.abs < 0.05
      o = Geom::Point3d.new(pl[:o].x, pl[:o].y, pl[:ztop])
      { o: o, ax: pl[:ax], ay: pl[:n].reverse, n: Geom::Vector3d.new(0, 0, 1) }
    end

    # 반대쪽 구석: 끝점·선에 붙은 자리를 그 면 위로 옮긴 점
    def corner(view, x, y)
      return unless @pl
      @ip2.pick(view, x, y, @ip)
      q = nil
      if @ip2.valid?
        q = @ip2.position
        d = (q - @pl[:o]) % @pl[:n]
        q = q.offset(@pl[:n], -d) if d.abs > 1.0e-9
      end
      q ||= Geom.intersect_line_plane(view.pickray(x, y), [@pl[:o], @pl[:n]])
      return unless q
      v = q - @pl[:o]
      @du = v % @pl[:ax]
      @dv = v % @pl[:ay]
    rescue StandardError
      nil
    end

    def onMouseMove(_flags, x, y, view)
      @lx = x; @ly = y
      k = Bar.hit(view, x, y)
      Bar.hover = k
      if @pl
        corner(view, x, y)
      elsif !k
        @ip.pick(view, x, y)
      end
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      if @sticky          # 첫 클릭 뒤 옮겨 온 자리에서 두 번째 클릭 = 만들기
        corner(view, x, y)
        finish(view)
        return
      end
      if (k = Bar.hit(view, x, y))
        Bar.pick(k, view.model)
        return
      end
      @pl = start_at(view, x, y)
      @du = 0.0; @dv = 0.0
      unless @pl
        UI.beep
        Sketchup.status_text = '단열 표시: 벽이나 천장 면 위에서 시작하세요.'
      end
      view.invalidate
    end

    def onLButtonUp(_flags, x, y, view)
      return if @sticky || !@pl
      corner(view, x, y)
      unless enough?(@pl, @du, @dv)          # 끌지 않고 놓았으면 클릭 → 옮기기 → 클릭 방식으로 이어 간다
        @sticky = true
        Sketchup.status_text = '단열 표시: 마우스를 옮겨 반대쪽 구석에서 한 번 더 클릭하세요. (Esc = 취소)'
      else
        finish(view)
      end
      view.invalidate
    end

    # 위를 보는 면(벽 윗면 등)에서 한쪽으로만 길게 끌었으면(폭이 100 이 안 되면) 벽 면에서 끌 때와 같은 폭 100 띠로 만든다 → [du, dv]
    #   폭을 주는 쪽은 끈 쪽, 거의 곧게 끌었으면 그 면이 있는 쪽
    def strip(pl, du, dv)
      return [du, dv] unless pl && pl[:n].z > 0.95
      t = Insul::THICK * MM
      return [du, dv] if du.abs >= t && dv.abs >= t
      return [du, dv] if [du.abs, dv.abs].max < 5.0 * MM
      long_u = du.abs >= dv.abs
      minor = long_u ? dv : du
      sgn = minor.abs >= 2.0 * MM ? (minor <=> 0) : inside_sign(pl, long_u ? pl[:ay] : pl[:ax], long_u ? pl[:ax] : pl[:ay], long_u ? du : dv)
      long_u ? [du, sgn * t] : [sgn * t, dv]
    end

    # 끈 선의 가운데에서 옆으로 50 떨어진 자리가 그 면 안에 있는 쪽 (+1 / -1)
    def inside_sign(pl, side, along, len)
      f = pl[:f]
      return 1 unless f && f.valid?
      inv = pl[:tr].inverse
      mid = pl[:o].offset(along, len / 2.0)
      [1, -1].each do |sg|
        c = f.classify_point(mid.offset(side, sg * 50.0 * MM).transform(inv))
        return sg if c == Sketchup::Face::PointInside || c == Sketchup::Face::PointOnEdge || c == Sketchup::Face::PointOnVertex
      end
      1
    rescue StandardError
      1
    end

    # 만들 만큼 끌었는가: 벽 면에서는 가로로만 끌어도 된다 (벽 위의 띠는 가로 길이만 쓴다). 위를 보는 면에서도 한쪽으로만 끌어도 된다
    def enough?(pl, du, dv)
      return false unless pl
      return du.abs >= 5.0 * MM if top_band(pl)
      return [du.abs, dv.abs].max >= 5.0 * MM if pl[:n].z > 0.95
      du.abs >= 5.0 * MM && dv.abs >= 5.0 * MM
    end

    def finish(view)
      pl = @pl; du = @du; dv = @dv
      @pl = nil
      @sticky = false
      if pl && enough?(pl, du, dv)
        model = view.model
        model.start_operation('단열 표시', true)
        begin
          if (band = top_band(pl))          # 벽 면에서 끌었으면 벽 위에 표시한다 (가운데에 창·문이 있어도 끊지 않고 끈 길이 그대로)
            _g, w, h, where = Insul.build(model, band, du, Insul::THICK * MM)
          else
            du, dv = strip(pl, du, dv)
            _g, w, h, where = Insul.build(model, pl, du, dv)
          end
          model.commit_operation
          DabinWoodwork.log("단열 표시: #{w} × #{h} | #{{ 'ceil' => '천장', 'top' => '윗면', 'wall' => '벽' }[where]}")
        rescue StandardError => e
          model.abort_operation
          DabinWoodwork.log("단열 표시 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          UI.beep
          Sketchup.status_text = "단열 표시: 만들지 못했습니다 — #{e.message}"
        end
      end
      help
      view.invalidate
    end

    def rect
      return nil unless @pl
      o = @pl[:o].offset(@pl[:n], 2.0 * MM)
      du, dv = strip(@pl, @du, @dv)          # 위를 보는 면에서 한쪽으로만 끌면 폭 100 띠 (만들어질 모양 그대로)
      a = o.offset(@pl[:ax], du + 1.0e-7)
      [o, a, a.offset(@pl[:ay], dv + 1.0e-7), o.offset(@pl[:ay], dv + 1.0e-7)]
    end

    def getExtents
      bb = Geom::BoundingBox.new
      (rect || []).each { |q| bb.add(q) }
      if (band = top_band(@pl))
        bb.add(band[:o])
        bb.add(band[:o].offset(band[:ax], @du + 0.001).offset(band[:ay], Insul::THICK * MM))
      end
      bb
    end

    def draw(view)
      pink = Sketchup::Color.new(222, 70, 122)
      if (r4 = rect)          # 끄는 만큼 네모가 늘어난다
        if r4[0].distance(r4[1]) > 0.5 * MM && r4[0].distance(r4[3]) > 0.5 * MM
          view.drawing_color = Sketchup::Color.new(255, 150, 185, 170)
          view.draw(GL_QUADS, r4)
        end
        view.line_stipple = ''
        view.line_width = 3
        view.drawing_color = pink
        view.draw(GL_LINE_LOOP, r4)
        if (band = top_band(@pl)) && @du.abs > 0.5 * MM          # 벽 면에서 끄는 중: 실제로 표시될 벽 위의 띠를 같이 보여 준다
          bo = band[:o].offset(band[:n], 2.0 * MM)
          [[[0.0, @du].min, [0.0, @du].max]].each do |a, b|          # 만들어질 모양 그대로 (끊지 않는다)
            pa = bo.offset(band[:ax], a)
            pb = bo.offset(band[:ax], b + 1.0e-7)
            b4 = [pa, pb, pb.offset(band[:ay], Insul::THICK * MM), pa.offset(band[:ay], Insul::THICK * MM)]
            view.drawing_color = Sketchup::Color.new(240, 90, 140, 230)
            view.draw(GL_QUADS, b4)
            view.line_width = 3
            view.drawing_color = pink
            view.draw(GL_LINE_LOOP, b4)
          end
        end
        @ip2.draw(view) if @ip2.valid? && @ip2.display?          # 붙은 자리(끝점·선) 표시
      elsif @ip.valid? && !Bar.hover
        @ip.draw(view) if @ip.display?
      end
      Bar.draw(view) unless Bar.overlay?
      return unless @lx
      return if Bar.hover
      txt = if @pl && top_band(@pl) then "단열 표시 · 길이 #{(@du.abs / MM).round} · 벽 위에 표시됩니다 · #{@sticky ? '클릭하면' : '놓으면'} 만들기"
            elsif @pl then "단열 표시 · #{(@du.abs / MM).round} × #{(@dv.abs / MM).round} · #{@sticky ? '클릭하면' : '놓으면'} 만들기"
            else '단열 표시 · 드래그해서 네모 그리기'
            end
      view.draw_text(Geom::Point3d.new(@lx + 44, @ly + 40, 0), txt)
    rescue StandardError => e
      DabinWoodwork.log("단열 미리보기 오류: #{e.class}: #{e.message}")
    end
  end

  def self.start
    model = Sketchup.active_model
    Bar.reset(model)          # 목공을 (다시) 켜면 아무 버튼도 눌려 있지 않은 상태에서 시작한다
    model.select_tool(KindTool.new)
  rescue StandardError => e
    log("설정창 오류: #{e.class}: #{e.message}")
    UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('목공')
    cmd = UI::Command.new('목공') { DabinWoodwork.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '목공 (반매립 · 가벽 · 단열)'
    cmd.status_bar_text = '목공 종류(반매립 · 가벽 · 단열)를 고르는 막대를 엽니다.'
    menu.add_item(cmd)
    tb = UI::Toolbar.new('목공')
    tb.add_item(cmd)
    begin
      File.open(File.join(File.dirname(File.dirname(__FILE__)), 'dabin_toolbar_log.txt'), 'a:UTF-8') do |f|
        f.puts("#{Time.now} #{File.basename(File.dirname(__FILE__))} 지난 상태 #{tb.get_last_state}")
      end
    rescue StandardError
      nil
    end
    # 처음 설치한 때에만 띄운다. 그 뒤로는 지난번 상태를 되살리기만 한다 (붙여 둔 자리가 유지되게)
    if tb.get_last_state == TB_NEVER_SHOWN
      tb.show
    else
      tb.restore
    end
  end
end
