# encoding: UTF-8
# 다빈 커튼: 벽에 마우스를 올리면 양옆 벽까지 폭을 인식해 물결(쉬폰) 커튼을 미리 보여 주고, 클릭하면 만든다.
#   블라인드: 창호에 마우스를 올리면 그 창 크기를 인식해 창 앞에 가로 살 블라인드(우드 50 / 알루미늄 25)를 단다.
#   열고 닫기 버튼: 커튼은 양옆으로 모였다 펴지고, 블라인드는 살이 눕거나 선다. (고른 것만, 고른 게 없으면 전부)
require 'sketchup.rb'
load File.join(File.dirname(__FILE__), 'shape.rb')

module DabinCurtain
  DICT = 'DabinCurtain' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  TAG = '커튼' unless defined?(TAG)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  FABRICS = { '쉬폰 화이트' => [[250, 249, 245], 0.78], '쉬폰 아이보리' => [[244, 236, 220], 0.8],
              '쉬폰 그레이' => [[206, 208, 212], 0.8], '암막 베이지' => [[214, 198, 176], 1.0],
              '암막 차콜' => [[78, 80, 86], 1.0] }.freeze unless defined?(FABRICS)
  BLIND_KINDS = { '우드 50' => 'wood', '알루미늄 25' => 'alu' }.freeze unless defined?(BLIND_KINDS)
  unless defined?(BLIND_COLORS2)
    BLIND_COLORS2 = true
    remove_const(:BLIND_COLORS) if const_defined?(:BLIND_COLORS)
    BLIND_COLORS = { '우드' => [176, 132, 92], '내추럴 오크' => [206, 172, 130], '월넛' => [104, 74, 52], '화이트' => [242, 242, 240],
                     '아이보리' => [236, 228, 210], '그레이' => [150, 152, 156], '다크 그레이' => [86, 88, 92], '블랙' => [40, 40, 42] }.freeze
  end

  def self.opt(key, default)
    Sketchup.read_default(DICT, key, default)
  end

  def self.num(key, default, lo, hi)
    v = opt(key, default).to_f
    v < lo ? lo : (v > hi ? hi : v)
  end

  def self.fabric
    v = opt('fabric', '쉬폰 화이트').to_s
    FABRICS.key?(v) ? v : '쉬폰 화이트'
  end

  def self.ask_curtain
    r = UI.inputbox(['천', '벽에서 띄움 (mm)', '바닥에서 띄움 (mm)'],
                    [fabric, num('off', 120.0, 20.0, 600.0).round.to_s, num('gap', 15.0, 0.0, 300.0).round.to_s],
                    [FABRICS.keys.join('|'), '', ''], '커튼')
    return false unless r
    Sketchup.write_default(DICT, 'fabric', r[0].to_s) if FABRICS.key?(r[0].to_s)
    Sketchup.write_default(DICT, 'off', r[1].to_f) if r[1].to_f >= 20
    Sketchup.write_default(DICT, 'gap', r[2].to_f) if r[2].to_f >= 0
    true
  end

  def self.blind_kind
    v = opt('bkind', '우드 50').to_s
    BLIND_KINDS.key?(v) ? v : '우드 50'
  end

  def self.blind_color
    v = opt('bcolor', '우드').to_s
    BLIND_COLORS.key?(v) ? v : '우드'
  end

  def self.ask_blind
    r = UI.inputbox(['종류', '색', '창 양옆 여유 (mm)'], [blind_kind, blind_color, num('bmargin', 0.0, -200.0, 500.0).round.to_s],
                    [BLIND_KINDS.keys.join('|'), BLIND_COLORS.keys.join('|'), ''], '블라인드')
    return false unless r
    Sketchup.write_default(DICT, 'bkind', r[0].to_s) if BLIND_KINDS.key?(r[0].to_s)
    Sketchup.write_default(DICT, 'bcolor', r[1].to_s) if BLIND_COLORS.key?(r[1].to_s)
    Sketchup.write_default(DICT, 'bmargin', r[2].to_f)
    true
  end

  # 쏘아 보기: 도면 그림과 이 루비로 만든 커튼·블라인드는 건너뛴다
  def self.ray(model, org, dir)
    o = org
    20.times do
      r = model.raytest([o, dir])
      return nil unless r
      path = r[1] || []
      bad = path.any? { |e| e.is_a?(Sketchup::Image) || (e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'kind')) }
      return r unless bad
      o = r[0].offset(dir, 0.5 * MM)
    end
    nil
  end

  # 숨겨 둔 천장 찾기: 위에서 내려다보며 작업하려고 천장을 숨겨 두면 쏘아 보기에 안 걸린다.
  # 숨겨진(또는 꺼 둔 태그의) 수평 면을 한 번만 모아 두고, 그 가운데 이 자리 바로 위에 있는 가장 낮은 면의 높이를 돌려준다.
  def self.hidden_flats(model)
    return @flats if @flats
    list = []; seen = 0
    walk = lambda do |ents, tr, hid, depth|
      # 보이는 묶음 안에서는 하위 묶음만 따라 들어간다 (면을 일일이 보지 않아 가볍다)
      (hid ? ents.to_a : ents.grep(Sketchup::Group) + ents.grep(Sketchup::ComponentInstance)).each do |e|
        break if seen > 30000
        h = hid || e.hidden? || (e.layer && !e.layer.visible?)
        if e.is_a?(Sketchup::Face)
          seen += 1
          nz = e.normal.transform(tr); next if nz.length < 1.0e-9 || (nz.z / nz.length).abs < 0.95
          list << [e, tr, e.vertices[0].position.transform(tr).z.to_f] if list.size < 400
        elsif (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && depth < 4
          next if e.get_attribute(DICT, 'kind')
          walk.call(e.definition.entities, tr * e.transformation, h, depth + 1)
        end
      end
    end
    walk.call(model.entities, Geom::Transformation.new, false, 0)
    @flats = list
  rescue StandardError => e
    log("숨긴 천장 찾기 오류: #{e.class}: #{e.message}")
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

  def self.world_tr(path)
    tr = Geom::Transformation.new
    path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
    tr
  end

  # ---------------------------------------------------------------
  # 만들기
  # ---------------------------------------------------------------
  module Builder
    def self.mat(model, name, rgb, alpha = 1.0)
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
        m.alpha = alpha if alpha < 1.0
      end
      m
    end

    def self.pt(q)
      Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM)
    end

    def self.box(ents, a, b, material)
      g = ents.add_group
      f = g.entities.add_face(pt([a[0], a[1], a[2]]), pt([b[0], a[1], a[2]]), pt([b[0], b[1], a[2]]), pt([a[0], b[1], a[2]]))
      f.reverse! if f.normal.z > 0
      f.pushpull(-(b[2] - a[2]) * MM)
      g.material = material
      g
    end

    def self.soften(ents)
      ents.grep(Sketchup::Edge).each do |e|
        next unless e.faces.size == 2
        e.soft = true
        e.smooth = true
      end
    end

    # 그룹 안을 비우고 커튼을 다시 그린다 (열림 정도 open 0~1)
    def self.fill_curtain(model, g, open)
      w = g.get_attribute(DICT, 'w').to_f; h = g.get_attribute(DICT, 'h').to_f
      name = g.get_attribute(DICT, 'fabric').to_s
      rgb, alpha = DabinCurtain::FABRICS[name] || DabinCurtain::FABRICS['쉬폰 화이트']
      cloth = mat(model, "다빈_커튼_#{name}", rgb, alpha)
      e = g.entities
      e.clear!
      panels, rail = Shape.curtain(w, h, open)
      panels.each do |cols|
        pg = e.add_group
        mesh = Geom::PolygonMesh.new
        pts = cols.map { |col| col.map { |q| pt(q) } }
        pts.each_cons(2) do |a, b|
          (0...a.size - 1).each do |k|
            mesh.add_polygon(a[k], b[k], b[k + 1])
            mesh.add_polygon(a[k], b[k + 1], a[k + 1])
          end
        end
        pg.entities.add_faces_from_mesh(mesh, 0, cloth, cloth)
        soften(pg.entities)
        pg.name = '커튼 천'
      end
      box(e, rail[0], rail[1], mat(model, '다빈_커튼레일', [235, 235, 235])).name = '레일'
      g.set_attribute(DICT, 'open', open)
    end

    def self.frame_tr(origin, tx, nx)
      Geom::Transformation.axes(origin, tx, nx, Z_AXIS)
    end

    def self.curtain(model, span)
      g = model.entities.add_group
      g.transformation = frame_tr(span[:origin], span[:t], span[:n])
      g.name = '커튼'
      g.layer = model.layers[TAG] || model.layers.add(TAG)
      g.set_attribute(DICT, 'kind', 'curtain')
      g.set_attribute(DICT, 'w', span[:w])
      g.set_attribute(DICT, 'h', span[:h])
      g.set_attribute(DICT, 'fabric', DabinCurtain.fabric)
      fill_curtain(model, g, 0.0)
      g
    end

    # 블라인드를 다시 그린다. open = 0(다 내리고 살을 비스듬히 닫음) ~ 1(위로 다 걷어 올림)
    def self.fill_blind(model, g, open)
      w = g.get_attribute(DICT, 'w').to_f; h = g.get_attribute(DICT, 'h').to_f
      kind = g.get_attribute(DICT, 'bkind').to_s
      cname = g.get_attribute(DICT, 'bcolor').to_s
      m = mat(model, "다빈_블라인드_#{cname}", DabinCurtain::BLIND_COLORS[cname] || [176, 132, 92])
      e = g.entities
      e.clear!
      b = Shape.blind(w, h, kind, open)
      tilt = 0.55 * (1.0 - open)          # 올라갈수록 살이 눕는다
      box(e, b[:head][0], b[:head][1], m).name = '상부 레일'
      box(e, b[:bottom][0], b[:bottom][1], m).name = '하부 바'
      sw, th = b[:slat]
      # 살 한 장을 컴포넌트로 만들어 높이마다 놓는다
      sd = model.definitions.add("다빈 블라인드 살 #{kind} #{w.round} #{cname}")
      f = sd.entities.add_face(pt([0, -sw / 2.0, -th / 2.0]), pt([w, -sw / 2.0, -th / 2.0]), pt([w, sw / 2.0, -th / 2.0]), pt([0, sw / 2.0, -th / 2.0]))
      f.reverse! if f.normal.z > 0
      f.pushpull(-th * MM)
      sd.entities.grep(Sketchup::Face).each { |ff| ff.material = m; ff.back_material = m }
      rot = Geom::Transformation.rotation(ORIGIN, X_AXIS, -tilt)
      b[:slats].each do |z|
        e.add_instance(sd, Geom::Transformation.translation(Geom::Vector3d.new(0, 0, z * MM)) * rot)
      end
      # 줄 (가는 선 두 가닥)
      cord = mat(model, '다빈_블라인드줄', [210, 210, 208])
      if h - 45.0 - b[:cord_bottom] > 5.0
        b[:cords].each { |x| box(e, [x - 1.5, -1.5, b[:cord_bottom]], [x + 1.5, 1.5, h - 45.0], cord).name = '줄' }
      end
      g.set_attribute(DICT, 'open', open)
    end

    def self.blind(model, win)
      g = model.entities.add_group
      g.transformation = frame_tr(win[:origin], win[:t], win[:n])
      g.name = '블라인드'
      g.layer = model.layers[TAG] || model.layers.add(TAG)
      g.set_attribute(DICT, 'kind', 'blind')
      g.set_attribute(DICT, 'w', win[:w])
      g.set_attribute(DICT, 'h', win[:h])
      g.set_attribute(DICT, 'bkind', DabinCurtain::BLIND_KINDS[DabinCurtain.blind_kind])
      g.set_attribute(DICT, 'bcolor', DabinCurtain.blind_color)
      fill_blind(model, g, 0.0)
      g
    end
  end

  # ---------------------------------------------------------------
  # 찾기
  # ---------------------------------------------------------------
  module Finder
    # 마우스가 가리키는 벽에서 커튼이 걸릴 자리: 양옆 벽까지의 폭, 천장에서 바닥까지의 높이
    def self.span(view, x, y)
      model = view.model
      pr = view.pickray(x, y)
      hit = DabinCurtain.ray(model, pr[0], pr[1])
      return { why: '커튼을 달 벽(창이 있는 벽)에 마우스를 올려 주세요.' } unless hit
      face = hit[1].last
      return { why: '커튼을 달 벽에 마우스를 올려 주세요.' } unless face.is_a?(Sketchup::Face)
      n = face.normal.transform(DabinCurtain.world_tr(hit[1]))
      return { why: '세워진 벽 면에 마우스를 올려 주세요.' } if n.length < 1.0e-9 || (n.z / n.length).abs > 0.3
      n = Geom::Vector3d.new(n.x, n.y, 0).normalize
      n.reverse! if n % pr[1] > 0                  # 방 쪽(보는 사람 쪽)을 향하게
      t = Z_AXIS * n                                # 벽을 따라 가는 방향
      t = Geom::Vector3d.new(t.x, t.y, 0).normalize
      off = DabinCurtain.num('off', 120.0, 20.0, 600.0) * MM
      q = hit[0].offset(n, off)
      up = DabinCurtain.ray(model, q, Z_AXIS)
      dn = DabinCurtain.ray(model, q, Z_AXIS.reverse)
      return { why: '바닥을 찾지 못했습니다. 바닥이 있는 방의 벽에서 해 주세요.' } unless dn
      zf = dn[0].z.to_f
      zc = up ? up[0].z.to_f : (DabinCurtain.hidden_ceiling(model, q, zf + 600.0 * MM) || zf + 2300.0 * MM)   # 천장을 숨겨 놓았어도 그 천장면에 붙인다
      return { why: '천장과 바닥 사이가 너무 낮습니다.' } if zc - zf < 600.0 * MM
      # 양옆 벽은 천장 바로 아래 높이에서 찾는다 (가구나 창틀에 걸리지 않게)
      eye = Geom::Point3d.new(q.x, q.y, zc - 80.0 * MM)
      l = DabinCurtain.ray(model, eye, t.reverse)
      r = DabinCurtain.ray(model, eye, t)
      return { why: '양옆 벽을 찾지 못했습니다. (한쪽이 뚫려 있으면 폭을 알 수 없습니다)' } unless l && r
      sl = eye.distance(l[0]).to_f; sr = eye.distance(r[0]).to_f
      w = (sl + sr) / MM - 10.0
      return { why: '폭이 너무 좁습니다.' } if w < 300.0
      gap = DabinCurtain.num('gap', 15.0, 0.0, 300.0)
      h = (zc - zf) / MM - gap - 16.0          # 레일(두께 16) 윗면이 천장면에 딱 붙는다
      origin = Geom::Point3d.new(q.x, q.y, zf + gap * MM).offset(t.reverse, sl - 5.0 * MM)
      { origin: origin, t: t, n: n, w: w, h: h }
    rescue StandardError => e
      DabinCurtain.log("커튼 자리 찾기 오류: #{e.class}: #{e.message}")
      { why: '자리를 찾는 중 오류가 났습니다.' }
    end

    # 마우스가 가리키는 창호: 그 창의 폭·높이와 방 쪽 앞면
    def self.window(view, x, y)
      model = view.model
      pr = view.pickray(x, y)
      hit = DabinCurtain.ray(model, pr[0], pr[1])
      return { why: '블라인드를 달 창호에 마우스를 올려 주세요.' } unless hit
      path = hit[1]
      face = path.last
      n = face.is_a?(Sketchup::Face) ? face.normal.transform(DabinCurtain.world_tr(path)) : pr[1].reverse
      n = Geom::Vector3d.new(n.x, n.y, 0)
      n = Geom::Vector3d.new(-pr[1].x, -pr[1].y, 0) if n.length < 1.0e-6
      n.normalize!
      n.reverse! if n % pr[1] > 0
      t = Z_AXIS * n
      t = Geom::Vector3d.new(t.x, t.y, 0).normalize
      # 경로에서 "창호처럼 생긴" 덩어리를 바깥쪽부터 찾는다: 얇고(두께 500 이하) 폭 6m·높이 3.2m 이하
      tr = Geom::Transformation.new
      found = nil
      path[0...-1].each do |e|
        next unless e.respond_to?(:transformation) && e.respond_to?(:definition)
        tr *= e.transformation
        bb = e.definition.bounds
        cs = (0..7).map { |i| bb.corner(i).transform(tr) }
        org = cs[0]
        us = cs.map { |c| (c - org) % t }; vs = cs.map { |c| c.z.to_f }; ds = cs.map { |c| (c - org) % n }
        w = (us.max - us.min).to_f / MM; h = (vs.max - vs.min) / MM; d = (ds.max - ds.min).to_f / MM
        next unless d <= 500.0 && w >= 250.0 && w <= 6000.0 && h >= 250.0 && h <= 3200.0
        found = { org: org, u0: us.min, u1: us.max, z0: vs.min, z1: vs.max, front: ds.max, w: w, h: h }
        break
      end
      return { why: '창호를 알아보지 못했습니다. 창호(그룹·컴포넌트로 된 샤시) 위에 마우스를 올려 주세요.' } unless found
      margin = DabinCurtain.num('bmargin', 0.0, -200.0, 500.0)
      base = found[:org].offset(t, found[:u0] - margin * MM).offset(n, found[:front] + 30.0 * MM)
      origin = Geom::Point3d.new(base.x, base.y, found[:z0])
      { origin: origin, t: t, n: n, w: found[:w] + margin * 2, h: found[:h] }
    rescue StandardError => e
      DabinCurtain.log("창호 찾기 오류: #{e.class}: #{e.message}")
      { why: '창호를 찾는 중 오류가 났습니다.' }
    end
  end

  # ---------------------------------------------------------------
  # 넣는 도구 (커튼 / 블라인드 공용)
  # ---------------------------------------------------------------
  class PlaceTool
    # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
    def cursor_file; 'cursor.png'; end
    def onSetCursor
      h = self.class.instance_variable_get(:@dabin_cur) || self.class.instance_variable_set(:@dabin_cur, {})
      f = cursor_file
      unless h.key?(f)
        ic = File.join(File.dirname(__FILE__), f)
        h[f] = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
      end
      UI.set_cursor(h[f]) if h[f]
    end
    def initialize(what)
      @what = what       # :curtain / :blind
    end

    def activate
      DabinCurtain.forget_flats
      @at = nil
      @timer = nil
      @paused = false
      show_help
    end

    def deactivate(view)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      view.invalidate
    end

    def suspend(_view)
      @paused = true
    end

    def resume(view)
      @paused = false
      show_help
      view.invalidate
    end

    def show_help
      Sketchup.status_text = if @what == :curtain
                               "커튼 넣기 (#{DabinCurtain.fabric}): 커튼을 달 벽에 마우스를 올리면 양옆 벽까지 폭을 잡습니다. 클릭하면 만듭니다."
                             else
                               "블라인드 넣기 (#{DabinCurtain.blind_kind} · #{DabinCurtain.blind_color}): 창호에 마우스를 올리고 클릭하세요."
                             end
    end

    def find(view, x, y)
      @what == :curtain ? Finder.span(view, x, y) : Finder.window(view, x, y)
    end

    def onMouseMove(flags, x, y, view)
      @mx = x; @my = y
      UI.stop_timer(@timer) if @timer
      @timer = nil
      return if @paused || (flags & (MK_MBUTTON | MK_RBUTTON | MK_LBUTTON)) != 0
      @timer = UI.start_timer(0.12, false) do
        @timer = nil
        @at = find(view, @mx, @my)
        view.invalidate
      end
    end

    def label
      "#{@what == :curtain ? '커튼' : '블라인드'} 폭 #{@at[:w].round} × 높이 #{@at[:h].round}"
    end

    def corners
      o = @at[:origin]; t = @at[:t]; w = @at[:w] * MM; h = @at[:h] * MM
      a = o; b = o.offset(t, w)
      [a, b, b.offset(Z_AXIS, h), a.offset(Z_AXIS, h)]
    end

    def getExtents
      bb = Geom::BoundingBox.new
      corners.each { |c| bb.add(c) } if @at && @at[:w]
      bb
    end

    def draw(view)
      return unless @at
      pos = Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0)
      unless @at[:w]
        view.draw_text(pos, @at[:why].to_s)
        return
      end
      cs = corners
      rgb = @what == :curtain ? [230, 120, 160] : [200, 140, 60]
      view.drawing_color = Sketchup::Color.new(rgb[0], rgb[1], rgb[2], 60)
      view.draw(GL_QUADS, cs)
      view.line_width = 3
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(*rgb)
      view.draw(GL_LINE_LOOP, cs)
      if @what == :curtain
        # 물결 모양을 위·아래에 그려 준다
        panels, = Shape.curtain(@at[:w], @at[:h], 0.0)
        tr = Builder.frame_tr(@at[:origin], @at[:t], @at[:n])
        view.line_width = 2
        [0, -1].each do |row|
          panels.each { |cols| view.draw(GL_LINE_STRIP, cols.map { |col| Builder.pt(col[row]).transform(tr) }) }
        end
      end
      view.draw_text(pos, label)
    end

    def onLButtonDown(flags, x, y, view)
      return if @paused || (flags & (MK_MBUTTON | MK_RBUTTON)) != 0
      UI.stop_timer(@timer) if @timer
      @timer = nil
      @at = find(view, x, y)
      unless @at[:w]
        UI.beep
        Sketchup.status_text = @at[:why].to_s
        view.invalidate
        return
      end
      model = view.model
      model.start_operation(@what == :curtain ? '커튼 넣기' : '블라인드 넣기', true)
      begin
        @what == :curtain ? Builder.curtain(model, @at) : Builder.blind(model, @at)
        model.commit_operation
        DabinCurtain.log("넣기: #{label}")
      rescue StandardError => e
        model.abort_operation
        DabinCurtain.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("만들지 못했습니다.\n#{e.message}")
      end
      @at = nil
      view.invalidate
    end
  end

  # ---------------------------------------------------------------
  # 열고 닫기: 고른 커튼·블라인드만, 고른 게 없으면 전부. 네 단계에 걸쳐 스르륵 움직인다
  # ---------------------------------------------------------------
  module Toggle
    STEPS = 4

    def self.targets(model)
      mine = lambda { |e| e.is_a?(Sketchup::Group) && e.valid? && e.get_attribute(DICT, 'kind') }
      sel = model.selection.to_a.select(&mine)
      sel.empty? ? model.entities.to_a.select(&mine) : sel
    end

    def self.run
      model = Sketchup.active_model
      return if @timer
      list = targets(model)
      if list.empty?
        UI.beep
        Sketchup.status_text = '열고 닫을 커튼·블라인드가 없습니다.'
        return
      end
      # 하나라도 닫혀 있으면 모두 연다. 모두 열려 있으면 닫는다
      any_closed = list.any? { |g| g.get_attribute(DICT, 'open', 0.0).to_f < 0.5 }
      plan = list.map { |g| [g, g.get_attribute(DICT, 'open', 0.0).to_f, any_closed ? 1.0 : 0.0] }
      i = 0
      @timer = UI.start_timer(0.07, true) do
        i += 1
        k = i.to_f / STEPS
        k = k * k * (3 - 2 * k)       # 부드럽게 시작하고 끝난다
        begin
          model.start_operation(any_closed ? '커튼 열기' : '커튼 닫기', true, false, i > 1)
          plan.each do |g, from, to|
            next unless g.valid?
            v = from + (to - from) * k
            g.get_attribute(DICT, 'kind') == 'curtain' ? Builder.fill_curtain(model, g, v) : Builder.fill_blind(model, g, v)
          end
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          DabinCurtain.log("열고 닫기 오류: #{e.class}: #{e.message}")
          i = STEPS
        end
        if i >= STEPS
          UI.stop_timer(@timer)
          @timer = nil
          # 쓰고 남은 블라인드 살 부품을 치운다
          model.definitions.to_a.each do |d|
            next unless d.valid? && d.name.to_s.start_with?('다빈 블라인드 살') && d.instances.empty?
            begin
              model.definitions.remove(d)
            rescue StandardError
              nil
            end
          end
          Sketchup.status_text = any_closed ? '열었습니다.' : '닫았습니다.'
        end
        model.active_view.invalidate
      end
    end
  end

  def self.start(what)
    return unless what == :curtain ? ask_curtain : ask_blind
    Sketchup.active_model.select_tool(PlaceTool.new(what))
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('커튼')
    tb = UI::Toolbar.new('커튼')
    [['커튼 넣기', 'icon_curtain.png', '벽에 마우스를 올리면 양옆 벽까지 폭을 인식해 물결 커튼을 만듭니다.', -> { DabinCurtain.start(:curtain) }],
     ['블라인드 넣기', 'icon_blind.png', '창호에 마우스를 올리면 창 크기에 맞춰 그 앞에 블라인드를 답니다.', -> { DabinCurtain.start(:blind) }],
     ['커튼·블라인드 열고 닫기', 'icon_toggle.png', '고른 커튼·블라인드(없으면 전부)를 열거나 닫습니다.', -> { DabinCurtain::Toggle.run }]].each do |title, icon_name, tip, act|
      cmd = UI::Command.new(title) { act.call }
      icon = File.join(File.dirname(__FILE__), icon_name)
      if File.exist?(icon)
        cmd.small_icon = icon
        cmd.large_icon = icon
      end
      cmd.tooltip = title
      cmd.status_bar_text = tip
      menu.add_item(cmd)
      tb.add_item(cmd)
    end
    tb.restore
  end
end
