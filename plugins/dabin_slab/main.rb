# encoding: UTF-8
# 다빈 천장·바닥: 천장(또는 바닥)을 고른 뒤 벽으로 둘러싸인 빈 방에 마우스를 올리면
# 방 테두리를 알아서 인식해 미리 보여 주고, 클릭하면 그 모양대로 천장(기본 300)·바닥(기본 200)을 만든다.
#   천장: 윗면이 벽 윗면 높이, 거기서 두께만큼 아래로
#   바닥: 아랫면이 벽 아랫면 높이, 거기서 두께만큼 위로
#   바닥 내리기: 타일이 깔리는 방(현관·욕실·베란다)의 바닥만 60 파낸다
# 테두리는 벽 윗부분(벽 윗면에서 40 아래) 높이에서 벽을 따라 한 바퀴 돌며 찾는다. 문·창 위 인방이 있는 높이라 방이 닫혀 있다.
require 'sketchup.rb'
load File.join(File.dirname(__FILE__), 'tracer.rb')

module DabinSlab
  DICT = 'DabinSlab' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.thick(mode)
    v = Sketchup.read_default(DICT, "thick_#{mode}", mode == :ceil ? 300.0 : 200.0).to_f
    v < 1.0 ? 1.0 : (v > 2000.0 ? 2000.0 : v)
  end

  def self.set_thick(mode, v)
    Sketchup.write_default(DICT, "thick_#{mode}", v.to_f) if v.to_f >= 1.0 && v.to_f <= 2000.0
  end

  def self.word(mode)
    mode == :ceil ? '천장' : '바닥'
  end

  # 바닥 내리기 깊이 (mm)
  def self.sink_depth
    v = Sketchup.read_default(DICT, 'sink_depth', 60.0).to_f
    v < 5.0 ? 5.0 : (v > 500.0 ? 500.0 : v)
  end

  def self.sink_depth=(v)
    Sketchup.write_default(DICT, 'sink_depth', v.to_f) if v.to_f >= 5.0 && v.to_f <= 500.0
  end

  # 화면 아래 가운데에 뜨는 값 막대: [이름  −  값  +]. 숫자를 치고 Enter 를 눌러도 값이 바뀐다
  # 화면 아래 막대가, 휠·Shift 로 화면을 돌리거나 옮기는 동안에도 사라지지 않게 한다 (그동안만 오버레이로 같은 막대를 그린다)
  module BarKeep
    ID = 'dabin.slab.bar' unless const_defined?(:ID)
    if defined?(Sketchup::Overlay)
      class Ov < Sketchup::Overlay
        attr_accessor :painter
        def initialize
          super(ID, '천장·바닥 — 화면 아래 막대', description: '화면을 돌리는 동안에도 화면 아래 설정 막대를 보여 줍니다.')
        end

        def draw(view)
          @painter.call(view) if @painter
        rescue StandardError
          nil
        end
      end
    end

    def self.hold(model, &blk)
      return unless defined?(Sketchup::Overlay) && model.respond_to?(:overlays)
      @ov ||= {}
      ov = @ov[model.object_id]
      unless ov
        ov = Ov.new
        model.overlays.add(ov)
        @ov[model.object_id] = ov
      end
      ov.painter = blk
      ov.enabled = true
    rescue StandardError
      nil
    end

    def self.release(model)
      ov = @ov && @ov[model.object_id]
      return unless ov
      ov.painter = nil
      ov.enabled = false
    rescue StandardError
      nil
    end
  end

  module Bar
    W = 330; H = 42; BTN = 44

    def self.box(view)
      x0 = (view.vpwidth - W) / 2.0
      y0 = view.vpheight - H - 46.0
      [x0, y0]
    end

    # 누른 자리가 − 면 :minus, + 면 :plus, 막대의 다른 곳이면 :bar, 밖이면 nil
    def self.hit(view, x, y)
      x0, y0 = box(view)
      return nil if x < x0 || x > x0 + W || y < y0 || y > y0 + H
      return :plus if x > x0 + W - BTN
      return :minus if x > x0 + W - BTN * 2 - 78 && x < x0 + W - BTN - 78
      :bar
    end

    def self.quad(x, y, w, h)
      [Geom::Point3d.new(x, y, 0), Geom::Point3d.new(x + w, y, 0), Geom::Point3d.new(x + w, y + h, 0), Geom::Point3d.new(x, y + h, 0)]
    end

    def self.draw(view, title, value)
      x0, y0 = box(view)
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(58, 60, 70, 235)
      view.draw2d(GL_QUADS, quad(x0, y0, W, H))
      bx_m = x0 + W - BTN * 2 - 78; bx_p = x0 + W - BTN
      view.drawing_color = Sketchup::Color.new(30, 130, 200, 255)
      view.draw2d(GL_QUADS, quad(bx_m + 4, y0 + 5, BTN - 8, H - 10))
      view.draw2d(GL_QUADS, quad(bx_p + 4, y0 + 5, BTN - 8, H - 10))
      view.drawing_color = Sketchup::Color.new(255, 255, 255, 255)
      view.draw2d(GL_QUADS, quad(bx_m + BTN, y0 + 6, 78, H - 12))
      white = Sketchup::Color.new(255, 255, 255)
      opt = { size: 12, bold: true, color: white }
      view.draw_text(Geom::Point3d.new(x0 + 14, y0 + 11, 0), title, opt)
      view.draw_text(Geom::Point3d.new(bx_m + BTN / 2.0, y0 + 7, 0), '−', { size: 15, bold: true, color: white, align: TextAlignCenter })
      view.draw_text(Geom::Point3d.new(bx_p + BTN / 2.0, y0 + 7, 0), '+', { size: 15, bold: true, color: white, align: TextAlignCenter })
      view.draw_text(Geom::Point3d.new(bx_m + BTN + 39, y0 + 10, 0), value.to_s, { size: 13, bold: true, color: Sketchup::Color.new(20, 20, 30), align: TextAlignCenter })
    rescue StandardError
      nil
    end
  end

  # 쏘아 보기: 도면 그림(이미지)과 이 루비로 만든 천장·바닥은 건너뛴다. [맞은 점, 경로, 면] 또는 nil
  def self.ray(model, org, dir)
    o = org
    40.times do
      r = model.raytest([o, dir])
      return nil unless r
      path = r[1] || []
      bad = path.any? { |e| e.is_a?(Sketchup::Image) || (e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab')) }
      return [r[0], path, path.last] unless bad
      o = r[0].offset(dir, 0.5 * MM)
    end
    nil
  end

  # 마우스로 가리킬 때 쓰는 쏘아 보기: 도면 그림만 건너뛰고, 이미 만든 천장·바닥은 그대로 맞는다
  def self.pick(model, org, dir)
    o = org
    20.times do
      r = model.raytest([o, dir])
      return nil unless r
      path = r[1] || []
      return [r[0], path, path.last] unless path.any? { |e| e.is_a?(Sketchup::Image) }
      o = r[0].offset(dir, 0.5 * MM)
    end
    nil
  end

  # 그 자리에 이 루비로 만든 같은 종류(천장/바닥)가 이미 있는가 (위에서 내려다봐 확인)
  def self.already?(model, room, mode, z1)
    org = Geom::Point3d.new(room[:at][0] * MM, room[:at][1] * MM, z1 + 100.0 * MM)
    r = model.raytest([org, Geom::Vector3d.new(0, 0, -1)])
    return false unless r && (r[0].z.to_f - z1).abs < 5.0 * MM
    (r[1] || []).any? { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab') == mode.to_s }
  rescue StandardError
    false
  end

  # 맞은 면이 바라보는 방향 (모델 기준)
  def self.normal_of(hit)
    face = hit[2]
    return nil unless face.is_a?(Sketchup::Face)
    tr = Geom::Transformation.new
    hit[1][0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
    n = face.normal.transform(tr)
    n.length < 1.0e-9 ? nil : n.normalize
  rescue StandardError
    nil
  end

  # ---------------------------------------------------------------
  # 방 찾기
  # ---------------------------------------------------------------
  # 바닥에 그어 둔 선들: [[ax, ay, bx, by] (mm)]. 맨 바깥에 따로 그은 선과, 바닥 객체 윗면에 그어 면을 나눈 선을 모은다
  def self.guide_lines(model, base, zbot)
    down = Geom::Vector3d.new(0, 0, -1)
    zs = []
    zs << zbot.to_f if zbot
    under = model.raytest([Geom::Point3d.new(base.x, base.y, base.z + 10.0 * MM), down])      # 바닥 객체도 그대로 잡는다
    zs << under[0].z.to_f if under
    return [] if zs.empty?
    segs = []
    add = lambda do |e, tr|
      a = e.start.position.transform(tr); b = e.end.position.transform(tr)
      next if (a.z - b.z).abs > 1.0 * MM || a.distance(b) < 50.0 * MM
      next unless zs.any? { |z| (a.z - z).abs < 30.0 * MM }
      segs << [a.x.to_f / MM, a.y.to_f / MM, b.x.to_f / MM, b.y.to_f / MM]
    end
    ident = Geom::Transformation.new
    model.entities.grep(Sketchup::Edge).each { |e| add.call(e, ident) if e.faces.empty? && e.visible? && e.layer.visible? }
    # 바닥 객체 안: 윗면 위에 그은 선 (양옆이 모두 수평면이거나, 면이 없는 선)
    if under && under[1].size > 1
      path = under[1][0...-1]
      tr = Geom::Transformation.new
      path.each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      cont = path.last
      ents = cont.respond_to?(:definition) ? cont.definition.entities : cont.entities
      up = Z_AXIS.transform(tr.inverse)
      if ents.length < 20_000
        ents.grep(Sketchup::Edge).each do |e|
          fs = e.faces
          add.call(e, tr) if fs.empty? || (fs.size == 2 && fs.all? { |f| f.normal.parallel?(up) })
        end
      end
    end
    segs.first(500)
  rescue StandardError
    []
  end

  # 쏜 선이 그어 둔 선에 먼저 맞으면 그 선을 벽으로 돌려준다 (h = 진짜 벽에 맞은 결과 또는 nil)
  # 바닥 내리기: 바닥 객체 윗면의 테두리 선들 [[x1,y1,x2,y2]..] (mm). 방 테두리를 딸 때 이 선들을 벽으로 본다 →
  #   바닥이 깔린 곳까지만 잡힌다 (창 밑의 낮은 창턱 · 바닥이 없는 창 자리로 넘어가지 않는다 · 이미 내린 옆방의 경계에서도 멈춘다).
  #   base 에서 8m 안의 선만 쓴다 (가볍게)
  def self.floor_edges(model, base, zp = nil)
    under = model.raytest([Geom::Point3d.new(base.x, base.y, base.z + 10.0 * MM), Geom::Vector3d.new(0, 0, -1)])
    return [] unless under && zp
    path = under[1] || []
    idx = path.index { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab') == 'floor' && !e.get_attribute(DICT, 'bundle') }
    return [] unless idx
    tr = Geom::Transformation.new
    path[0..idx].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
    g = path[idx]
    ents = g.respond_to?(:definition) ? g.definition.entities : g.entities
    return [] if ents.length > 20_000
    # 한 번 찾은 것은 잠깐(20초) 기억해 둔다 — 마우스를 옮길 때마다 다시 쏘지 않게 (가볍게)
    key = [g.entityID, ents.length, (zp / MM).round]
    if @fe_key != key || @fe_at.nil? || Time.now - @fe_at > 20.0
      zs = ents.grep(Sketchup::Edge).flat_map { |e| [e.start.position.transform(tr).z.to_f, e.end.position.transform(tr).z.to_f] }
      return [] if zs.empty?
      ztop = zs.max
      up = Z_AXIS.transform(tr.inverse)
      segs = []
      rays = 0
      ents.grep(Sketchup::Edge).each do |e|
        a = e.start.position.transform(tr); b = e.end.position.transform(tr)
        next if (a.z - ztop).abs > 1.0 * MM || (b.z - ztop).abs > 1.0 * MM
        fs = e.faces
        next if fs.size == 2 && fs.all? { |f| f.normal.parallel?(up) }      # 윗면 안에 그은 선은 guide_lines 가 따로 본다
        x1 = a.x.to_f / MM; y1 = a.y.to_f / MM; x2 = b.x.to_f / MM; y2 = b.y.to_f / MM
        len = Math.hypot(x2 - x1, y2 - y1)
        next if len < 100.0
        ux = (x2 - x1) / len; uy = (y2 - y1) / len
        nx = -uy; ny = ux
        # 선을 따라 100 마다 본다: 그 자리 양옆 10 에서 선 쪽으로 쏘아 25 안에 벽이 있으면 벽에 붙은 곳. 벽이 없는 구간만 모은다 (150 이상)
        n = [(len / 100.0).floor, 1].max
        open = (0...n).map do |k|
          t = (k + 0.5) * len / n
          px = x1 + ux * t; py = y1 + uy * t
          rays += 2
          [1.0, -1.0].none? do |sg|
            org = Geom::Point3d.new((px - nx * sg * 10.0) * MM, (py - ny * sg * 10.0) * MM, zp)
            h = DabinSlab.ray(model, org, Geom::Vector3d.new(nx * sg, ny * sg, 0))
            h && org.distance(h[0]).to_f / MM < 25.0
          end
        end
        k = 0
        while k < n
          if open[k]
            j = k
            j += 1 while j + 1 < n && open[j + 1]
            t0 = k * len / n; t1 = (j + 1) * len / n
            segs << [x1 + ux * t0, y1 + uy * t0, x1 + ux * t1, y1 + uy * t1] if t1 - t0 >= 150.0
            k = j + 1
          else
            k += 1
          end
        end
        break if rays > 6000
      end
      @fe_key = key; @fe_at = Time.now; @fe_segs = segs
    end
    bx = base.x.to_f / MM; by = base.y.to_f / MM
    @fe_segs.select { |x1, y1, x2, y2| [Math.hypot(x1 - bx, y1 - by), Math.hypot(x2 - bx, y2 - by)].min < 8000.0 }.first(300)
  rescue StandardError => e
    DabinSlab.log("바닥 테두리 읽기 오류: #{e.class}: #{e.message}")
    []
  end

  def self.line_hit(lines, h, ox, oy, dx, dy)
    lines.each do |ax, ay, ex2, ey2|
      ex = ex2 - ax; ey = ey2 - ay
      len = Math.hypot(ex, ey)
      next if len < 1.0e-6
      vnx = -ey / len; vny = ex / len
      den = dx * vnx + dy * vny
      next if den.abs < 1.0e-6
      dist = ((ax - ox) * vnx + (ay - oy) * vny) / den
      next if dist <= 0.01 || (h && h[0] <= dist)
      u = ((ox + dx * dist - ax) * ex + (oy + dy * dist - ay) * ey) / len
      next if u < -2.0 || u > len + 2.0
      h = den < 0 ? [dist, vnx, vny] : [dist, -vnx, -vny]
    end
    h
  end

  # 바닥 내리기: 옆에 붙은 막힌 작은 공간을 한 공간으로 볼지 (Tab 으로 바꾼다)
  def self.sink_merge?
    Sketchup.read_default(DICT, 'sink_merge', true) ? true : false
  end

  def self.sink_merge=(v)
    Sketchup.write_default(DICT, 'sink_merge', v ? true : false)
  end

  module Room
    class TooBig < StandardError; end
    # 마우스 아래의 방. { pts: [[x,y]..] (mm), ztop:, zbot:, at: [x,y] (mm) } 또는 { why: 이유 }
    # 방을 찾지 못한 까닭이 '벽이 끊겨…' 일 때는 어디서 끊겼는지 기록에 남긴다 (같은 자리는 한 번만) — 왜 안 잡히는지 바로 볼 수 있게
    def self.find(view, x, y, mode, known = [])
      was = $dabin_slab_dbg
      $dabin_slab_dbg = [] unless was.is_a?(Array)
      r = find0(view, x, y, mode, known)
      if r.is_a?(Hash) && r[:why].to_s.include?('끊겨')
        tail = ($dabin_slab_dbg || []).last(4)
        key = tail.last.to_s
        if key != @last_break
          @last_break = key
          DabinSlab.log("방 못 찾음 (#{mode}): #{r[:why]} | #{tail.join(' / ')}")
        end
      end
      r
    ensure
      $dabin_slab_dbg = was unless was.is_a?(Array)
    end

    def self.find0(view, x, y, mode, known = [])
      model = view.model
      pr = view.pickray(x, y)
      # 마우스가 가리키는 것은 "보이는 그대로" 잡는다. 이미 만든 천장·바닥을 뚫고 그 뒤의 다른 방을 잡으면 안 된다
      hit = DabinSlab.pick(model, pr[0], pr[1])
      return { why: '방 안의 바닥이나 벽 안쪽 면에 마우스를 올려 주세요.' } unless hit
      own = hit[1].map { |e| e.respond_to?(:get_attribute) ? e.get_attribute(DICT, 'slab') : nil }.compact.first
      return { why: "여기는 이미 #{DabinSlab.word(mode)}이 있습니다." } if own == mode.to_s
      n = DabinSlab.normal_of(hit)
      return { why: '방 안의 바닥이나 벽 안쪽 면에 마우스를 올려 주세요.' } unless n
      pt = hit[0]
      if n.z.abs < 0.3
        # 벽 면: 그 면에서 방 쪽으로 조금 나온 자리
        f = Geom::Vector3d.new(n.x, n.y, 0).normalize
        f.reverse! if f % pr[1] > 0
        base = pt.offset(f, 50.0 * MM)
        zq = pt.z.to_f
      else
        base = pt
        zq = pt.z.to_f + 300.0 * MM
      end
      bx = base.x.to_f / MM; by = base.y.to_f / MM
      # 같은 방 안이면 다시 계산하지 않는다
      old = known.find { |k| k[:pts] && k[:mode] == mode && Tracer.inside?(k[:pts], bx, by) && (k[:zq] - zq).abs < 3000.0 * MM }
      return old if old
      ztop, zbot = wall_heights(model, base, zq, mode == :floor)
      return { why: '둘레에서 벽을 찾지 못했습니다.' } unless ztop
      # 천장은 벽 맨 위쪽 테두리, 바닥은 벽 맨 아래쪽 테두리를 따라간다
      if mode == :sink
        # 바닥 내리기는 바닥 바로 위(30)에서 벽을 본다 → 창 밑의 낮은 벽(샤시 턱)도 벽으로 잡혀서 그 안쪽까지만 내려간다
        fl = model.raytest([Geom::Point3d.new(base.x, base.y, base.z + 5.0 * MM), Geom::Vector3d.new(0, 0, -1)])
        zf = fl ? fl[0].z.to_f : nil
        # 이미 내려간 방이면 내려간 면이 아니라 바닥 객체의 원래 윗면을 기준으로 한다.
        # (내려간 면 바로 위에서 보면 옆방 바닥의 옆면이 벽 끝면과 겹쳐 있어 벽 끝을 놓친다)
        if fl
          path = fl[1] || []
          idx = path.index { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab') == 'floor' && !e.get_attribute(DICT, 'bundle') }
          if idx
            tr = Geom::Transformation.new
            path[0...idx].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
            gtop = (0..7).map { |i| path[idx].bounds.corner(i).transform(tr).z.to_f }.max
            zf = gtop if gtop > zf
          end
        end
        zf = zbot.to_f if zbot && (zf.nil? || zf < zbot.to_f - 1.0 * MM)
        zp = zf ? zf + 30.0 * MM : ztop - 40.0 * MM
      elsif mode == :ceil
        zp = ztop - 40.0 * MM
      else
        return { why: '벽 아랫면 높이를 찾지 못해 바닥을 만들 수 없습니다.' } unless zbot
        zp = zbot + 20.0 * MM
      end
      rays = 0
      limit = mode == :sink ? 5_000 : 15_000
      cast = lambda do |ox, oy, dx, dy|
        org = Geom::Point3d.new(ox * MM, oy * MM, zp)
        d = Geom::Vector3d.new(dx, dy, 0)
        rays += 1
        raise TooBig if rays > limit      # 문이 뚫려 있으면 집 전체를 한 바퀴 돌기 때문에 넉넉히 잡는다 (바닥 내리기는 한 방만 보면 되니 적게)
        h = DabinSlab.ray(model, org, d)
        next nil unless h
        nn = DabinSlab.normal_of(h)
        nx = -dx; ny = -dy
        if nn && nn.z.abs < 0.7
          l = Math.hypot(nn.x, nn.y)
          nx = nn.x / l; ny = nn.y / l
          nx, ny = -nx, -ny if nx * dx + ny * dy > 0
        end
        [org.distance(h[0]).to_f / MM, nx, ny]
      end
      if mode == :sink
        # 바닥에 그어 둔 선은 벽으로 본다 → 선으로 막아 둔 모양 그대로 그 안쪽만 잡힌다 (현관·욕실을 원하는 모양으로 자를 수 있다)
        lines = DabinSlab.guide_lines(model, base, zbot)
        # 그어 둔 선 + 바닥 테두리 가운데 '벽에 붙지 않은' 선 (창 밑 하부턱 앞 · 바닥이 끝나는 창 자리).
        # 하부턱(200)은 바닥(200)과 윗면이 같아 바닥 위에서 보면 안 보인다 → 그 앞의 바닥 테두리를 그어 둔 선처럼 벽으로 본다 (베란다가 창 쪽으로 트인 것으로 읽히지 않게)
        stops = lines + DabinSlab.floor_edges(model, base, zp)
        unless stops.empty?
          wall_cast = cast
          cast = lambda do |ox, oy, dx, dy|
            h = wall_cast.call(ox, oy, dx, dy)
            DabinSlab.line_hit(stops, h, ox, oy, dx, dy)
          end
        end
        # 선을 그어 막아 둔 방이면: 벽 테두리와 그 선만 그대로 따라간다 (알아서 막는 일은 하지 않는다 → 선 안쪽의 벽 테두리를 전부 딴다)
        drawn = nil
        unless lines.empty?
          begin
            rays = 0
            p0, = Tracer.trace(cast, bx, by)
            if p0
              # 그어 둔 선 가운데 하나라도 이 테두리의 한 변 위에 놓여 있어야 한다 (선의 가운데 점으로 본다)
              on_line = lines.any? do |lx, ly, ex, ey|
                mx = (lx + ex) / 2.0; my = (ly + ey) / 2.0
                ll = Math.hypot(ex - lx, ey - ly)
                next false if ll < 1.0
                (0...p0.size).any? do |i|
                  a = p0[i]; b = p0[(i + 1) % p0.size]
                  len = Math.hypot(b[0] - a[0], b[1] - a[1])
                  next false if len < 1.0
                  u = ((mx - a[0]) * (b[0] - a[0]) + (my - a[1]) * (b[1] - a[1])) / len
                  dist = ((mx - a[0]) * (b[1] - a[1]) - (my - a[1]) * (b[0] - a[0])).abs / len
                  par = ((b[0] - a[0]) * (ey - ly) - (b[1] - a[1]) * (ex - lx)).abs / (len * ll)
                  dist < 3.0 && u > -3.0 && u < len + 3.0 && par < 0.02
                end
              end
              drawn = p0 if on_line
            end
          rescue TooBig
            drawn = nil
          end
        end
        # 바닥 내리기: 날개벽으로 반쯤 막힌 공간(현관·베란다 같은 곳)도 그 안쪽만 잡는다.
        # 벽을 따라 도는 방향에 따라 트인 곳을 지나쳐 버릴 수 있어서, 좌우를 뒤집어 한 번 더 돌아 보고 더 작은 쪽을 고른다
        why = nil
        cands = {}
        total = 0
        lost = {}
        run = lambda do |pk|
          found = []
          opened = false
          [false, true].each do |mir|
            rays = 0
            limit = lost[mir] ? 2_000 : 5_000      # 앞에서 끝까지 못 돈 방향은 다시 돌 때 일찍 그만둔다 (가볍게)
            c2 = mir ? lambda { |ox, oy, dx, dy| h = cast.call(-ox, oy, -dx, dy); h && [h[0], -h[1], h[2]] } : cast
            begin
              p2, w2 = Tracer.trace(c2, mir ? -bx : bx, by, true, pk)
              opened = true if p2 && Tracer.last && Tracer.last[:opened]
            rescue TooBig
              p2 = nil; w2 = '방이 너무 넓거나 트여 있어 테두리를 잡지 못했습니다.'
              lost[mir] = true
            end
            total += rays
            p2 = p2.map { |q| [-q[0], q[1]] }.reverse if p2 && mir
            found << p2 if p2
            why ||= w2
          end
          [found.min_by { |q| Tracer.area(q).abs }, opened]
        end
        # pk = 옆에 붙은 막힌 작은 공간(신발장 자리 같은 곳)을 한 공간으로 합칠지
        if drawn
          cands[true] = cands[false] = drawn
          total = rays
        else
          cands[true], opened = run.call(true)
          # 합친 곳이 하나도 없었으면 빼고 돌아도 같은 모양이므로 다시 돌지 않는다 (가볍게)
          cands[false] = (cands[true] && !opened) ? cands[true] : run.call(false)[0]
        end
        rays = total
        merge = DabinSlab.sink_merge?
        pts = cands[merge] || cands[!merge]
        other = cands[!merge]
        alt = !pts.nil? && !other.nil? && (Tracer.area(pts).abs - Tracer.area(other).abs).abs > 10_000.0
      else
        pts, why = Tracer.trace(cast, bx, by)
      end
      return { why: why } unless pts
      pts = trim_openings(model, pts, zp, (zf || zbot || 0.0).to_f + 1600.0 * MM) if mode == :sink && !drawn      # 창턱이 있는 창 자리(벽 두께 속)로 넘어간 곳은 벽 안쪽 선에서 끊는다 (바닥까지 뚫린 문 자리는 그대로 끝까지)
      { pts: pts, ztop: ztop, zbot: zbot, at: [bx, by], zq: zq, mode: mode, rays: rays, alt: (mode == :sink && alt) }
    rescue TooBig
      { why: '테두리가 너무 복잡해서 끝까지 돌지 못했습니다.' }
    rescue StandardError => e
      DabinSlab.log("방 찾기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      { why: '방을 찾는 중 오류가 났습니다.' }
    end

    # 바닥 내리기의 방 테두리 다듬기: 창이나 문이 뚫린 자리에서는 테두리가 벽 두께 속(창턱 · 문지방 자리)까지 넘어가 네모난 턱이 생긴다.
    #   벽 안쪽 선에서 곧게 이어지다가 바깥으로 벽 두께만큼(60~450) 나갔다 돌아오는 네모 턱 가운데, 그 자리의 사람 키 높이(바닥 위 1600)가 뚫려 있는 것은
    #   창·문 자리이므로 잘라 내고 벽 안쪽 선으로 곧게 잇는다. (높이까지 벽으로 막힌 턱은 진짜 움푹 들어간 자리이므로 그대로 둔다)
    #   → 고침: 아래(바닥 바로 위)는 턱으로 막혀 있고 키 높이는 뚫린 것 = 창턱이 있는 창 자리만 끊는다. 바닥까지 뚫린 문 자리는 타일이 문 밑 끝까지 가야 하므로 끊지 않는다
    def self.trim_openings(model, pts, zlo, zhi)
      pts = pts.map { |q| [q[0].to_f, q[1].to_f] }
      30.times do
        n = pts.size
        break if n < 8
        cut = nil
        n.times do |i|
          p0, p1, p2, p3, p4, p5 = (0..5).map { |k| pts[(i + k) % n] }
          ax = p2[0] - p1[0]; ay = p2[1] - p1[1]; d = Math.hypot(ax, ay)
          bx2 = p4[0] - p3[0]; by2 = p4[1] - p3[1]
          next unless d >= 60.0 && d <= 450.0 && (ax + bx2).abs < 5.0 && (ay + by2).abs < 5.0            # 나갔다가 같은 길이로 돌아온다
          wx = p4[0] - p1[0]; wy = p4[1] - p1[1]; wl = Math.hypot(wx, wy)
          next unless wl >= 400.0 && (wx * ax + wy * ay).abs / (wl * d) < 0.03                             # 턱의 폭 400 이상 · 직각
          ux = wx / wl; uy = wy / wl
          l0 = Math.hypot(p1[0] - p0[0], p1[1] - p0[1]); l5 = Math.hypot(p5[0] - p4[0], p5[1] - p4[1])
          next unless l0 > 1.0 && l5 > 1.0
          next unless ((p1[0] - p0[0]) * uy - (p1[1] - p0[1]) * ux).abs / l0 < 0.03 && ((p5[0] - p4[0]) * uy - (p5[1] - p4[1]) * ux).abs / l5 < 0.03      # 앞뒤가 벽 안쪽 선으로 곧게 이어진다
          next unless ((p1[0] - p0[0]) * ux + (p1[1] - p0[1]) * uy) > 0 && ((p5[0] - p4[0]) * ux + (p5[1] - p4[1]) * uy) > 0
          cx = (p1[0] + p2[0] + p3[0] + p4[0]) / 4.0; cy = (p1[1] + p2[1] + p3[1] + p4[1]) / 4.0
          next unless Tracer.inside?(pts, cx, cy)                                                          # 방 바깥쪽으로 나간 턱만 (안으로 들어온 기둥은 아님)
          blocked = lambda do |zz|
            org = Geom::Point3d.new((p1[0] + p4[0]) / 2.0 * MM, (p1[1] + p4[1]) / 2.0 * MM, zz)
            h = DabinSlab.ray(model, org, Geom::Vector3d.new(ax / d, ay / d, 0))
            h && org.distance(h[0]).to_f / MM < d + 40.0 ? h : nil
          end
          # 그 자리를 여러 높이에서 본다 (바닥 바로 위 · 바닥 위 300 ~ 1800):
          #   어디에도 막힌 것이 없다 → 문 자리: 타일이 문 밑 끝까지 가므로 그대로 둔다
          #   모든 높이가 '벽'으로 막혀 있다 → 진짜 움푹한 자리: 그대로 둔다
          #   그 밖 (창턱 · 떠 있는 창틀 · 샤시처럼 일부만 막혔거나, 막은 것이 벽이 아니다) → 창 자리: 벽 안쪽 선에서 끊는다
          hits = ([zlo] + [300.0, 600.0, 900.0, 1200.0, 1500.0, 1800.0].map { |hh| zhi - 1600.0 * MM + hh * MM }).map { |zz| blocked.call(zz) }
          if hits.none?
            # 옆으로는 아무것도 안 걸린다 → 그 자리를 위에서 내려다본다 (바닥 위 250 에서 아래로):
            #   바닥(바닥 객체)이 그대로 이어져 있으면 문 자리 — 타일이 문 밑 끝까지 가므로 그대로 둔다
            #   낮은 창턱(하부턱)이 놓여 있거나 바닥이 없으면 창 자리 — 벽 안쪽 선에서 끊는다
            dn = model.raytest([Geom::Point3d.new(cx * MM, cy * MM, zhi - 1600.0 * MM + 250.0 * MM), Geom::Vector3d.new(0, 0, -1)])
            floor_here = dn && (dn[1] || []).any? { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab') == 'floor' }
            next if floor_here
          elsif hits.all?
            org2 = Geom::Point3d.new(cx * MM, cy * MM, zhi)
            jamb = DabinSlab.ray(model, org2, Geom::Vector3d.new(ux, uy, 0))                               # 턱의 옆(벽 끝면)을 쏘아 '벽'이 어느 객체인지 본다
            next if jamb.nil? || org2.distance(jamb[0]).to_f / MM > wl / 2.0 + 60.0                        # 벽을 못 찾으면 건드리지 않는다
            wall = (jamb[1] || []).first
            next if hits.all? { |hh| (hh[1] || []).first.equal?(wall) }                                    # 막고 있는 것이 모두 벽: 진짜 움푹한 자리
          end
          cut = i
          break
        end
        break unless cut
        drop = (1..4).map { |k| (cut + k) % n }
        pts = pts.each_with_index.reject { |_q, k| drop.include?(k) }.map(&:first)
      end
      pts
    rescue StandardError => e
      DabinSlab.log("창·문 자리 다듬기 오류: #{e.class}: #{e.message}")
      pts
    end

    # 둘레 벽의 윗면·아랫면 높이. 여덟 방향으로 벽을 찾아, 가장 높은 벽을 기준으로 한다 (문짝 같은 낮은 것은 제외된다)
    def self.wall_heights(model, base, zq, need_bottom)
      best = nil
      org = Geom::Point3d.new(base.x, base.y, zq)
      8.times do |i|
        a = Math::PI / 4 * i
        d = Geom::Vector3d.new(Math.cos(a), Math.sin(a), 0)
        h = DabinSlab.ray(model, org, d)
        next unless h
        inside = h[0].offset(d, 20.0 * MM)       # 벽 속으로 20 들어간 자리
        up = DabinSlab.ray(model, inside, Geom::Vector3d.new(0, 0, 1))
        next unless up
        top = up[0].z.to_f
        next if best && top <= best[0] + 0.5 * MM
        dn = need_bottom ? DabinSlab.ray(model, inside, Geom::Vector3d.new(0, 0, -1)) : nil
        zb = dn ? dn[0].z.to_f : nil
        # 벽 아랫면이 바닥에 깐 도면(그림)과 같은 높이에 겹쳐 있으면, 아래로 쏜 선이 도면에 먼저 맞고 벽 아랫면은 지나쳐 버린다
        #   → 그럴 때는 그 벽(위로 쏘아 맞은 벽)의 맨 아래 높이를 쓴다
        zb = bottom_of(up[1]) if need_bottom && zb.nil?
        best = [top, zb]
      end
      best
    end

    # 쏘아 맞은 것(path)이 든 벽의 맨 아래 높이: 묶음이면 그 묶음, 그냥 그린 벽이면 이어진 면 전부에서
    def self.bottom_of(path)
      path = path || []
      top = path.first
      if top.is_a?(Sketchup::Group) || top.is_a?(Sketchup::ComponentInstance)
        b = top.bounds
        return (0..7).map { |i| b.corner(i).z.to_f }.min
      end
      f = path.last
      return nil unless f.respond_to?(:all_connected)
      zs = f.all_connected.grep(Sketchup::Edge).flat_map { |e| [e.start.position.z.to_f, e.end.position.z.to_f] }
      zs.empty? ? nil : zs.min
    rescue StandardError
      nil
    end
  end

  # ---------------------------------------------------------------
  # 만들기
  # ---------------------------------------------------------------
  module Builder
    def self.mat(model, name, rgb)
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
      end
      m
    end

    # [아랫면 높이, 윗면 높이]
    def self.levels(room, mode)
      t = DabinSlab.thick(mode) * MM
      mode == :ceil ? [room[:ztop] - t, room[:ztop]] : [room[:zbot], room[:zbot] + t]
    end

    # 태그(천장 / 바닥). 없으면 만든다
    def self.tag(model, mode)
      model.layers[DabinSlab.word(mode)] || model.layers.add(DabinSlab.word(mode))
    end

    # 천장은 천장끼리, 바닥은 바닥끼리 모아 두는 묶음 그룹 (맨 바깥에 하나씩). 없으면 nil
    def self.bundle(model, mode)
      model.entities.grep(Sketchup::Group).find { |g| g.valid? && g.get_attribute(DICT, 'bundle') == mode.to_s }
    end

    def self.build(model, room, mode, zlow = nil)
      z0, z1 = levels(room, mode)
      z0 = zlow if zlow          # 욕실 천장: 아랫면을 벽 타일 윗선에 맞춘다
      et = model.edit_transform
      lay = tag(model, mode)
      lay.visible = true unless lay.visible?     # 꺼 둔 태그면 만든 것이 안 보이므로 켠다
      box = bundle(model, mode)
      made = box.nil?
      box ||= model.entities.add_group
      inv = box.transformation.inverse
      g = box.entities.add_group
      if made
        box.name = "#{DabinSlab.word(mode)} 모음"
        box.layer = tag(model, mode)
        box.set_attribute(DICT, 'bundle', mode.to_s)
        box.set_attribute(DICT, 'slab', mode.to_s)
      end
      pts = room[:pts].map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z0).transform(inv) }
      face = g.entities.add_face(pts)
      raise '방 테두리로 면을 만들지 못했습니다.' unless face
      up = Geom::Vector3d.new(0, 0, 1).transform(inv)
      face.reverse! if face.normal % up < 0
      face.pushpull(z1 - z0)
      g.material = nil          # 색 없이 만든다 (마감은 현장에서 정하는 것 → 한 번 칠하면 칠해진다)
      g.name = DabinSlab.word(mode)
      g.layer = tag(model, mode)
      g.set_attribute(DICT, 'slab', mode.to_s)
      won = settle(model, g, room, z1, et)
      [g, won]
    end

    # 만든 것이 제자리에 있는지 위에서 내려다봐 확인하고, 그룹을 열어 둔 탓에 밀렸으면 바로잡는다
    def self.settle(model, g, room, z1, et)
      base = g.transformation
      tries = [['그대로', base]]
      tries << ['되돌림', et.inverse * base] << ['옮김', et * base] unless et.identity?
      org = Geom::Point3d.new(room[:at][0] * MM, room[:at][1] * MM, z1 + 100.0 * MM)
      tries.each do |name, t|
        g.transformation = t
        r = model.raytest([org, Geom::Vector3d.new(0, 0, -1)])
        return name if r && (r[0].z.to_f - z1).abs < 1.0 * MM && (r[1] || []).include?(g)
      end
      g.transformation = base
      r = model.raytest([org, Geom::Vector3d.new(0, 0, -1)])
      what = r ? "높이 #{(r[0].z.to_f * 25.4).round} #{(r[1] || []).map { |e| "#{e.class.to_s.split('::').last}#{e.respond_to?(:name) ? '(' + e.name.to_s + ')' : ''}" }.join('>')}" : '아무것도 없음'
      bb = g.bounds
      DabinSlab.log("자리 확인 실패: 확인한 점 #{[org.x, org.y].map { |v| (v.to_f * 25.4).round }.inspect} 기대 높이 #{(z1 * 25.4).round} | 맞은 것: #{what} | 만든 것 범위 #{[bb.min.x, bb.min.y, bb.min.z].map { |v| (v.to_f * 25.4).round }.inspect}~#{[bb.max.x, bb.max.y, bb.max.z].map { |v| (v.to_f * 25.4).round }.inspect}")
      nil
    rescue StandardError
      nil
    end
  end

  # ---------------------------------------------------------------
  # 도구
  # ---------------------------------------------------------------
  class SlabTool
    # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
    def cursor_file; @mode == :floor ? 'cursor_floor.png' : 'cursor_ceil.png'; end
    def onSetCursor
      h = self.class.instance_variable_get(:@dabin_cur) || self.class.instance_variable_set(:@dabin_cur, {})
      f = cursor_file
      unless h.key?(f)
        ic = File.join(File.dirname(__FILE__), f)
        h[f] = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
      end
      UI.set_cursor(h[f]) if h[f]
    end
    def initialize(mode)
      @mode = mode
    end

    def activate
      @room = nil
      @known = []
      @timer = nil
      @paused = false
      show_help
      Sketchup.active_model.active_view.invalidate      # 화면 아래 막대가 바로 보이게
    end

    # 휠을 눌러 화면을 돌리거나 옮기는 동안: 계산을 멈춘다
    def suspend(view)
      @paused = true
      UI.stop_timer(@timer) if @timer
      @timer = nil
      BarKeep.hold(view.model) { |v| Bar.draw(v, "#{DabinSlab.word(@mode)} 두께", DabinSlab.thick(@mode).round) }
      view.invalidate
    end

    def deactivate(view)
      BarKeep.release(view.model)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      view.invalidate
    end

    def resume(view)
      BarKeep.release(view.model)
      @paused = false
      @resumed_at = Time.now.to_f
      show_help
      view.invalidate
    end

    def show_help
      Sketchup.status_text = "#{DabinSlab.word(@mode)} 만들기 (두께 #{DabinSlab.thick(@mode).round}): 빈 방 안에 마우스를 올리고 클릭하세요. Tab = 천장/바닥 바꾸기, 숫자 입력 = 두께"
      Sketchup.vcb_label = '두께'
      Sketchup.vcb_value = DabinSlab.thick(@mode).round.to_s
    end

    def enableVCB?
      true
    end

    def onUserText(text, view)
      v = text.to_s.gsub(/[^0-9.]/, '').to_f
      if v >= 1.0 && v <= 2000.0
        DabinSlab.set_thick(@mode, v)
        show_help
        view.invalidate
      else
        UI.beep
      end
    end

    def onKeyDown(key, _repeat, _flags, view)
      return false unless key == 9   # Tab
      @mode = @mode == :ceil ? :floor : :ceil
      @room = nil
      show_help
      view.invalidate
      true
    end

    def onCancel(_reason, view)
      @room = nil
      @known = []      # Esc: 기억해 둔 방을 지우고 처음부터 다시 찾는다
      view.invalidate
    end

    # 마우스가 잠깐 멈추면 그 자리의 방을 찾는다 (움직이는 동안 계속 계산하지 않도록)
    def onMouseMove(flags, x, y, view)
      @mx = x; @my = y
      UI.stop_timer(@timer) if @timer
      @timer = nil
      return if @paused || (flags & (MK_MBUTTON | MK_RBUTTON | MK_LBUTTON)) != 0   # 화면을 돌리는 중
      return if Bar.hit(view, x, y)      # 두께 막대 위에서는 방을 찾지 않는다
      @timer = UI.start_timer(0.3, false) do
        @timer = nil
        next if @paused
        look(view, @mx, @my)
        view.tooltip = @room[:why] ? @room[:why] : label
        view.invalidate
      end
    end

    # 그 자리의 방을 찾는다. 한 번 찾은 방은 기억해 두고 다시 계산하지 않는다
    def look(view, x, y)
      @room = Room.find(view, x, y, @mode, @known)
      @known << @room if @room[:pts] && !@known.include?(@room)
      @known.shift while @known.size > 40
      @room
    end

    def area_m2
      (Tracer.area(@room[:pts]).abs / 1.0e6).round(2)
    end

    def label
      "#{DabinSlab.word(@mode)} 두께 #{DabinSlab.thick(@mode).round} · #{area_m2}㎡"
    end

    def ready?
      @room && @room[:pts] && (@mode == :ceil || @room[:zbot])
    end

    def loop3(z)
      @room[:pts].map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z) }
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @room && @room[:pts]
        (loop3(@room[:ztop]) + loop3(@room[:zbot] || @room[:ztop])).each { |q| bb.add(q) }
      end
      bb
    end

    def draw(view)
      Bar.draw(view, "#{DabinSlab.word(@mode)} 두께", DabinSlab.thick(@mode).round)
      return unless @room
      if @room[:why] || !ready?
        why = @room[:why] || '벽 아랫면 높이를 찾지 못해 바닥을 만들 수 없습니다.'
        view.draw_text(Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0), why)
        return
      end
      z0, z1 = Builder.levels(@room, @mode)
      lo = loop3(z0); hi = loop3(z1)
      # 투명한 상자로 미리 보여 준다: 천장은 파랑, 바닥은 초록
      rgb = @mode == :ceil ? [40, 110, 230] : [40, 170, 90]
      edge = @mode == :ceil ? Sketchup::Color.new(30, 90, 200) : Sketchup::Color.new(20, 130, 60)
      begin
        @room[:tris] ||= {}
        t_lo = (@room[:tris][z0] ||= Geom.tesselate([lo]))
        t_hi = (@room[:tris][z1] ||= Geom.tesselate([hi]))
        view.drawing_color = Sketchup::Color.new(rgb[0], rgb[1], rgb[2], 70)
        view.draw(GL_TRIANGLES, t_lo)
        view.draw(GL_TRIANGLES, t_hi)
      rescue StandardError
        nil
      end
      sides = []
      lo.each_index do |i|
        k = (i + 1) % lo.size
        sides << lo[i] << lo[k] << hi[k] << hi[i]
      end
      view.drawing_color = Sketchup::Color.new(rgb[0], rgb[1], rgb[2], 45)
      view.draw(GL_QUADS, sides)
      view.line_stipple = ''
      view.drawing_color = edge
      view.line_width = 3
      view.draw(GL_LINE_LOOP, @mode == :ceil ? lo : hi)     # 방에서 보이는 면의 테두리는 굵게
      view.line_width = 1
      view.draw(GL_LINE_LOOP, @mode == :ceil ? hi : lo)
      ls = []
      lo.each_index { |i| ls << lo[i] << hi[i] }
      view.draw(GL_LINES, ls)
      view.draw_text(Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0), label)
    end

    def onLButtonDoubleClick(_flags, _x, _y, _view)
      nil   # 두 번 누르기는 한 번으로만 친다
    end

    def onLButtonDown(flags, x, y, view)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      since = @resumed_at ? (Time.now.to_f - @resumed_at) : 99.0
      bar = Bar.hit(view, x, y)
      if bar          # 화면 아래 두께 막대: − / + 는 10 씩
        if bar != :bar
          DabinSlab.set_thick(@mode, DabinSlab.thick(@mode) + (bar == :plus ? 10.0 : -10.0))
          show_help
        end
        view.invalidate
        return
      end
      if @paused || since < 0.5 || (flags & (MK_MBUTTON | MK_RBUTTON)) != 0
        DabinSlab.log("클릭 무시(화면 돌리는 중·직후): 멈춤 #{@paused} 돌린 뒤 #{since.round(2)}초 flags #{flags}")
        return
      end
      shown = @room
      look(view, x, y)
      # 미리보기로 보여 준 그 방만 만든다. 미리보기가 아직 안 나왔거나 다른 방이면, 이번 클릭은 미리보기만 띄운다
      unless shown && shown[:pts] && shown.equal?(@room)
        DabinSlab.log("클릭: 미리보기와 다른 자리라 만들지 않음 (#{x},#{y}) #{@room[:why] || (@room[:pts] ? area_m2.to_s + '㎡' : '')}")
        Sketchup.status_text = '미리보기를 확인하고 한 번 더 클릭하세요. (미리보기로 보인 방만 만듭니다)'
        view.invalidate
        return
      end
      unless ready?
        UI.beep
        Sketchup.status_text = (@room && @room[:why]) || '벽 아랫면 높이를 찾지 못해 바닥을 만들 수 없습니다.'
        view.invalidate
        return
      end
      model = view.model
      room = @room
      if DabinSlab.already?(model, room, @mode, Builder.levels(room, @mode)[1])
        UI.beep
        Sketchup.status_text = "이 방에는 이미 #{DabinSlab.word(@mode)}이 있습니다. (겹쳐 만들지 않습니다)"
        return
      end
      model.start_operation("#{DabinSlab.word(@mode)} 만들기", true)
      begin
        _g, won = Builder.build(model, room, @mode)
        model.commit_operation
        z0, z1 = Builder.levels(room, @mode)
        DabinSlab.log("만들기: #{label} | 누른 곳 (#{x},#{y}) 방 안 기준점 #{room[:at].map(&:round).inspect} | 꼭짓점 #{room[:pts].size} | 높이 #{(z0 * 25.4).round}~#{(z1 * 25.4).round} | 자리 확인: #{won || '실패'} | 쏜 횟수 #{room[:rays]} | 열린 그룹 #{(model.active_path || []).size}겹")
      rescue StandardError => e
        model.abort_operation
        DabinSlab.log("만들기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("#{DabinSlab.word(@mode)}을 만들지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  # ---------------------------------------------------------------
  # 바닥 내리기 (타일 자리): 현관·욕실·베란다처럼 타일이 깔리는 방은 실제로 바닥이 한 단 낮다.
  # 방 안에 마우스를 올리면 방 테두리를 인식하고, 클릭하면 이미 만든 바닥에서 그 방 자리만 depth 만큼 파낸다.
  # 방 테두리는 천장 높이(문 위 인방이 있어 방이 닫히는 높이)에서 찾는다.
  # ---------------------------------------------------------------
  module Sink
    # 내리는 깊이 (mm): 화면 아래 막대나 숫자 입력으로 바꾼다 (기본 60)
    def self.depth
      DabinSlab.sink_depth
    end

    # 그 자리의 '바닥' 윗면: [높이, 바닥 그룹, 그 그룹까지의 변환] 또는 nil. 바닥 위에 놓인 다른 것들은 지나친다
    def self.floor_top(model, x, y, zfrom)
      o = Geom::Point3d.new(x * MM, y * MM, zfrom)
      dir = Geom::Vector3d.new(0, 0, -1)
      60.times do
        r = model.raytest([o, dir])
        return nil unless r
        path = r[1] || []
        idx = path.index { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab') == 'floor' && !e.get_attribute(DICT, 'bundle') }
        if idx
          tr = Geom::Transformation.new
          path[0..idx].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          return [r[0].z.to_f, path[idx], tr]
        end
        o = r[0].offset(dir, 0.5 * MM)
      end
      nil
    rescue StandardError
      nil
    end

    # 방 정보에 바닥 높이를 붙인다. 내릴 수 없으면 이유를 :sink_why 에
    def self.check(model, room)
      return room if room[:why] || room.key?(:fz) || room[:sink_why]
      top = floor_top(model, room[:at][0], room[:at][1], room[:ztop])
      unless top
        room[:sink_why] = '이 방에는 아직 바닥이 없습니다. 바닥을 먼저 만들어 주세요.'
        return room
      end
      z1, g, tr = top
      zs = (0..7).map { |i| g.bounds.corner(i).transform(tr * g.transformation.inverse).z.to_f }
      if z1 < zs.max - 1.0 * MM
        room[:sink_why] = '이 방 바닥은 이미 내려가 있습니다.'
      elsif z1 - depth * MM < zs.min + 5.0 * MM
        room[:sink_why] = "바닥 두께가 얇아서 #{depth.round} 을 내릴 수 없습니다."
      else
        room[:fz] = z1
      end
      room
    end

    # 면 안의 한 점 (모델 기준, mm)
    def self.inner_point(face, tr)
      mesh = face.mesh
      # 가장 넓은 세모를 쓴다 (납작한 세모의 가운데는 면 테두리 위에 놓인다)
      tri = (1..mesh.count_polygons).map { |k| mesh.polygon_points_at(k) }.select { |t| t.size >= 3 }.max_by { |t| ((t[1] - t[0]) * (t[2] - t[0])).length }
      c = Geom::Point3d.new(tri.sum { |q| q.x.to_f } / tri.size, tri.sum { |q| q.y.to_f } / tri.size, tri.sum { |q| q.z.to_f } / tri.size).transform(tr)
      [c.x.to_f / MM, c.y.to_f / MM]
    end

    # 덩어리 밖으로 삐져나온 낱면(한쪽 가장자리가 다른 면과 붙지 않은 면)과 낱선을 지운다. 지운 면 수를 돌려준다
    def self.tidy(ents)
      gone = 0
      6.times do
        fins = ents.grep(Sketchup::Face).select { |f| f.valid? && f.edges.any? { |e| e.faces.size == 1 } }
        break if fins.empty?
        gone += fins.size
        ents.erase_entities(fins)
      end
      alone = ents.grep(Sketchup::Edge).select { |e| e.valid? && e.faces.empty? }
      ents.erase_entities(alone) unless alone.empty?
      junk = ents.grep(Sketchup::Edge).select do |e|
        fs = e.faces
        e.valid? && fs.size == 2 && fs[0].normal.samedirection?(fs[1].normal) && fs[0].material == fs[1].material
      end
      ents.erase_entities(junk) unless junk.empty?
      gone
    end

    # 그 방 자리의 바닥을 depth 만큼 파낸다. 돌려주는 것: 내려간 뒤의 높이
    # dep = 내리는 깊이(mm). 주지 않으면 설정해 둔 깊이
    def self.apply(model, room, dep = nil)
      depth = dep ? dep.to_f : self.depth
      top = floor_top(model, room[:at][0], room[:at][1], room[:ztop])
      raise '이 방에는 바닥이 없습니다.' unless top
      z1, g, tr = top
      g.make_unique if g.respond_to?(:make_unique)
      inv = tr.inverse
      ents = g.entities
      pts = room[:pts].map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z1).transform(inv) }
      # 바닥 윗면에 방 테두리를 그려 넣어 그 방 자리만 따로 떼어 낸다
      up = Geom::Vector3d.new(0, 0, 1).transform(inv)
      # 방 모양의 기둥(바닥을 아래위로 30 씩 더 꿰뚫는)을 잠깐 세워 바닥과 만나는 선을 긋는다.
      # → 바닥 윗면이 방 자리와 그 밖으로 정확히 나뉜다. 바닥 테두리가 벽에서 조금 안쪽에 있어도(걸레받이 등) 괜찮다.
      # 기둥이 바닥 두께 전체를 지나가야 바닥 옆면에 가로선이 생기지 않는다 (가로선이 생기면 내린 뒤 옆면 조각이 남는다)
      # 먼저 방 테두리를 바닥 윗면에 '딱' 맞춘다: 윗면의 꼭짓점 가까이(2 안쪽)는 그 꼭짓점으로, 윗면의 선 한가운데에 놓이는 점은 그 선을 그 자리에서 끊고 그 점으로.
      # (자리가 0.05 만 어긋나도 새로 생기는 선이 기존 선과 이어지지 않아 면이 나뉘지 않는다 — 문 자리가 바닥 테두리에 걸치는 방에서 그랬다)
      topz = lambda { |q| (q.transform(tr).z.to_f - z1).abs < 0.5 * MM }
      top_vs = lambda { ents.grep(Sketchup::Edge).select { |e| e.valid? && topz.call(e.start.position) && topz.call(e.end.position) }.flat_map { |e| [e.start.position, e.end.position] } }
      vs0 = top_vs.call
      pts = pts.map { |q| vs0.find { |v| v.distance(q) < 2.0 * MM } || q }
      pts.each do |q|
        next if vs0.any? { |v| v.distance(q) < 0.001 * MM }
        ents.grep(Sketchup::Edge).each do |e|
          next unless e.valid? && topz.call(e.start.position) && topz.call(e.end.position)
          pa = e.start.position; pb = e.end.position
          d = pb - pa
          l2 = d % d
          next if l2 < 1.0e-12
          t = ((q - pa) % d) / l2
          next if t <= 0.0 || t >= 1.0
          pr = Geom::Point3d.new(pa.x + d.x * t, pa.y + d.y * t, pa.z + d.z * t)
          next if pr.distance(pa) < 0.05 * MM || pr.distance(pb) < 0.05 * MM || pr.distance(q) > 0.5 * MM
          (e.split(pr) rescue nil)
        end
      end
      vs1 = top_vs.call
      pts = pts.map { |q| vs1.find { |v| v.distance(q) < 0.6 * MM } || q }
      zlow = (0..7).map { |i| g.bounds.corner(i).transform(tr * g.transformation.inverse).z.to_f }.min - 30.0 * MM
      un = up.clone; un.normalize!
      low_pts = pts.map { |q| q.offset(un.reverse, z1 - zlow) }
      low_pts = low_pts.each_with_index.reject { |q, k| q.distance(low_pts[k - 1]) < 0.05 * MM }.map(&:first)
      raise '방 테두리가 너무 작습니다.' if low_pts.size < 3
      tmp = ents.add_group
      bf = tmp.entities.add_face(low_pts)
      raise '방 테두리로 면을 만들지 못했습니다.' unless bf
      bf.reverse! if (bf.normal % up) < 0
      bf.pushpull(z1 - zlow + 30.0 * MM)
      idt = Geom::Transformation.new
      ents.intersect_with(false, idt, ents, idt, false, [tmp])
      tmp.erase! if tmp.valid?
      at_top = ents.grep(Sketchup::Face).select do |f|
        f.valid? && (f.normal % up).abs > 0.99 && f.vertices.all? { |v| (v.position.transform(tr).z.to_f - z1).abs < 0.5 * MM }
      end
      # 면 전체가 방 안에 있는 것만 고른다 (면을 이루는 세모꼴의 가운데가 모두 방 안)
      part = lambda do |f|
        mesh = f.mesh
        ins = (1..mesh.count_polygons).map do |k|
          tri = mesh.polygon_points_at(k)
          # 넓이가 없는 납작한 세모(한 줄로 놓인 꼭짓점들 때문에 생긴다)는 방 테두리 선 위에 놓여 안팎을 잘못 가리므로 뺀다
          next nil if tri.size < 3 || ((tri[1] - tri[0]) * (tri[2] - tri[0])).length < 2.0 * MM * MM
          # 길고 가는 세모(높이 1 미만)도 뺀다: 방 테두리 좌표는 0.1 단위로 다듬어져 있어서, 테두리 선에 붙은 가는 세모의 가운데가 선 바로 밖으로 읽혀
          # 제대로 떼어 낸 방 면을 '걸친 면'으로 잘못 보고 실패했다 (문 자리처럼 한 줄 위에 꼭짓점이 셋 놓이는 방)
          longest = [tri[0].distance(tri[1]), tri[1].distance(tri[2]), tri[2].distance(tri[0])].max.to_f
          next nil if longest < 1.0e-9 || ((tri[1] - tri[0]) * (tri[2] - tri[0])).length / longest < 1.0 * MM
          c = Geom::Point3d.new(tri.sum { |q| q.x.to_f } / tri.size, tri.sum { |q| q.y.to_f } / tri.size, tri.sum { |q| q.z.to_f } / tri.size).transform(tr)
          Tracer.inside?(room[:pts], c.x.to_f / MM, c.y.to_f / MM)
        end.compact
        next :out if ins.empty?
        ins.all? ? :in : (ins.any? ? :mixed : :out)
      end
      top_faces = lambda do
        ents.grep(Sketchup::Face).select do |f|
          f.valid? && (f.normal % up).abs > 0.99 && f.vertices.all? { |v| (v.position.transform(tr).z.to_f - z1).abs < 0.5 * MM }
        end
      end
      kinds = at_top.map { |f| [f, part.call(f)] }
      tops = kinds.select { |_f, k| k == :in }.map(&:first)
      mixed = kinds.count { |_f, k| k == :mixed }
      if tops.empty? || mixed > 0
        # 기둥으로 나뉘지 않은 곳(방 테두리가 바닥 테두리와 딱 겹치는 문 자리 등)은 윗면에 방 테두리를 직접 그어 나눈다.
        # 바닥 윗면의 꼭짓점과 거의 같은 자리(2 안쪽)는 그 꼭짓점에 맞춘다 → 가는 조각이 생기지 않는다
        vs = at_top.flat_map(&:vertices).uniq.map(&:position)
        loop_pts = pts.map { |q| vs.find { |v| v.distance(q) < 2.0 * MM } || q }
        loop_pts = loop_pts.each_with_index.reject { |q, k| q.distance(loop_pts[k - 1]) < 0.05 * MM }.map(&:first)
        # 방 테두리의 꼭짓점이 바닥 윗면의 선 '한가운데'에 놓이는 곳(문 자리가 벽 두께만큼 들어간 곳 등)은 그 선을 그 자리에서 먼저 끊는다.
        # 끊지 않으면 새로 그은 선이 그 선에 닿기만 하고 이어지지 않아서 면이 나뉘지 않는다
        tol = 0.05 * MM
        on_seg = lambda do |q, pa, pb|
          d = pb - pa
          l2 = d % d
          next nil if l2 < 1.0e-12
          t = ((q - pa) % d) / l2
          next nil if t <= 0.0 || t >= 1.0
          pr = Geom::Point3d.new(pa.x + d.x * t, pa.y + d.y * t, pa.z + d.z * t)
          next nil if pr.distance(pa) < tol || pr.distance(pb) < tol || pr.distance(q) > tol
          [t, pr]
        end
        loop_pts.each do |q|
          ents.grep(Sketchup::Edge).each do |e|
            next unless e.valid?
            hit = on_seg.call(q, e.start.position, e.end.position)
            (e.split(hit[1]) rescue nil) if hit
          end
        end
        # 테두리 한 변이 이미 있는 선과 일부만 겹치거나 꼭짓점을 지나가면, 그 꼭짓점들에서 끊어 가며 긋는다 (한 번에 그으면 겹친 채로 남아 면이 나뉘지 않는다)
        added = []
        loop_pts.each_index do |k|
          a = loop_pts[k - 1]; b = loop_pts[k]
          vps = ents.grep(Sketchup::Edge).flat_map { |e| [e.start.position, e.end.position] }
          mids = vps.map { |q| (hs = on_seg.call(q, a, b)) ? [hs[0], q] : nil }.compact.sort_by(&:first)      # (꼭짓점의 자리 그대로 쓴다 — 조금이라도 어긋나면 이어지지 않는다)
          chain = [a]
          mids.each { |_t, pr| chain << pr if pr.distance(chain.last) > tol }
          chain << b
          chain.each_cons(2) do |pa, pb|
            begin
              added.concat(ents.add_edges(pa, pb) || [])
            rescue StandardError
              nil
            end
          end
        end
        stray = added.select { |e| e.valid? && e.faces.empty? }      # 바닥 밖으로 나간 테두리(바닥이 없는 문 자리 등)에 그어진 선은 지운다
        ents.erase_entities(stray) unless stray.empty?
        at_top = top_faces.call
        kinds = at_top.map { |f| [f, part.call(f)] }
        tops = kinds.select { |_f, k| k == :in }.map(&:first)
        mixed = kinds.count { |_f, k| k == :mixed }
      end
      if tops.empty?
        DabinSlab.log("바닥 내리기: 윗면이 나뉘지 않음 (윗면 #{at_top.size}개 · 걸친 면 #{mixed}개 · 방 꼭짓점 #{room[:pts].size}) 기준점 #{room[:at].map(&:round).inspect} 테두리 #{room[:pts].map { |q| "#{q[0].round(1)},#{q[1].round(1)}" }.join(' ')}")
        raise '바닥 윗면에서 이 방 자리를 떼어 내지 못했습니다.'
      end
      tops.each { |f| f.reverse! if f.valid? && (f.normal % up) < 0 }
      tops.each { |f| f.pushpull(-depth * MM) if f.valid? }
      # 필요 없는 선 지우기: 같은 평면의 두 면 사이에 남은 선
      junk = ents.grep(Sketchup::Edge).select do |e|
        fs = e.faces
        fs.size == 2 && fs[0].normal.samedirection?(fs[1].normal) && fs[0].material == fs[1].material
      end
      ents.erase_entities(junk) unless junk.empty?
      Sink.tidy(ents)
      # 내려갔는지는 만든 모양을 직접 보고 확인한다 (바꾼 직후에는 쏘아 보기가 예전 모양을 볼 때가 있다)
      zt = z1 - depth * MM
      low = ents.grep(Sketchup::Face).select do |f|
        next false unless f.valid? && (f.normal % up).abs > 0.99
        next false unless f.vertices.all? { |v| (v.position.transform(tr).z.to_f - zt).abs < 0.5 * MM }
        cx, cy = inner_point(f, tr)
        Tracer.inside?(room[:pts], cx, cy)
      end
      if low.empty?
        left = ents.grep(Sketchup::Face).count { |f| f.valid? && (f.normal % up).abs > 0.99 && f.vertices.all? { |v| (v.position.transform(tr).z.to_f - z1).abs < 0.5 * MM } }
        DabinSlab.log("바닥 내리기 확인 실패: 고른 윗면 #{tops.size}개 · 내려간 면 0개 · 윗면 높이에 남은 면 #{left}개 · 바닥 윗면 #{(z1 * 25.4).round(1)} · 방 꼭짓점 #{room[:pts].size}")
        raise '바닥이 내려가지 않았습니다.'
      end
      zt
    end
  end

  class SinkTool
    @@cursor = nil      # 파일을 다시 읽으면 커서 그림도 새로 읽는다

    def activate
      @room = nil
      @known = []
      @timer = nil
      @paused = false
      show_help
      Sketchup.active_model.active_view.invalidate      # 화면 아래 막대가 바로 보이게
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor_sink2.png')
        File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def suspend(view)
      @paused = true
      UI.stop_timer(@timer) if @timer
      @timer = nil
      BarKeep.hold(view.model) { |v| Bar.draw(v, '바닥 내리는 깊이', Sink.depth.round) }
      view.invalidate
    end

    def deactivate(view)
      BarKeep.release(view.model)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      view.invalidate
    end

    def resume(view)
      BarKeep.release(view.model)
      @paused = false
      @resumed_at = Time.now.to_f
      show_help
      view.invalidate
    end

    def show_help
      Sketchup.status_text = "바닥 내리기 (타일 자리 · #{Sink.depth.round} 내림): 현관·욕실·베란다처럼 타일이 깔리는 방 안에 마우스를 올리고 클릭하세요. 숫자 입력 = 내리는 깊이, Esc = 다시 찾기"
      Sketchup.vcb_label = '내리는 깊이'
      Sketchup.vcb_value = Sink.depth.round.to_s
    end

    def enableVCB?
      true
    end

    # 내리는 깊이를 바꾼다 (기억해 둔 방은 깊이에 따라 달라지는 판단이 있어 다시 찾는다)
    def set_depth(v, view)
      if v >= 5.0 && v <= 500.0
        DabinSlab.sink_depth = v
        @known = []
        @room = nil
        @fail_at = nil
        show_help
      else
        UI.beep
      end
      view.invalidate
    end

    def onUserText(text, view)
      set_depth(text.to_s.gsub(/[^0-9.]/, '').to_f, view)
    end

    def onCancel(_reason, view)
      @room = nil
      @known = []
      view.invalidate
    end

    def why
      return nil unless @room
      @room[:why] || @room[:sink_why]
    end

    def label
      "바닥 #{Sink.depth.round} 내리기 · #{(Tracer.area(@room[:pts]).abs / 1.0e6).round(2)}㎡#{@room[:alt] ? (DabinSlab.sink_merge? ? ' · 옆 공간 포함 (Tab: 빼기)' : ' · 옆 공간 뺌 (Tab: 포함)') : ''}"
    end

    def look(view, x, y)
      @room = Room.find(view, x, y, :sink, @known)
      @known << @room if @room[:pts] && !@known.include?(@room)
      @known.shift while @known.size > 40
      Sink.check(view.model, @room)
      @room
    end

    # Tab = 옆에 붙은 막힌 작은 공간(신발장 자리 같은 곳)을 포함할지 뺄지 바꾼다
    def onKeyDown(key, _repeat, _flags, view)
      return false unless key == 9
      DabinSlab.sink_merge = !DabinSlab.sink_merge?
      @known = []
      @fail_at = nil
      look(view, *@xy) if @xy
      view.invalidate
      true
    rescue StandardError
      false
    end

    def onMouseMove(flags, x, y, view)
      @xy = [x, y]
      @mx = x; @my = y
      UI.stop_timer(@timer) if @timer
      @timer = nil
      return if @paused || (flags & (MK_MBUTTON | MK_RBUTTON | MK_LBUTTON)) != 0
      return if Bar.hit(view, x, y)      # 깊이 막대 위에서는 방을 찾지 않는다
      @timer = UI.start_timer(0.3, false) do
        @timer = nil
        next if @paused
        # 못 잡은 자리에서 마우스가 거의 안 움직였으면 다시 계산하지 않는다 (가볍게)
        unless @room && @room[:why] && @fail_at && (@mx - @fail_at[0]).abs < 12 && (@my - @fail_at[1]).abs < 12
          look(view, @mx, @my)
          @fail_at = @room && @room[:why] ? [@mx, @my] : nil
        end
        view.tooltip = why || label
        view.invalidate
      end
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @room && @room[:pts] && @room[:fz]
        @room[:pts].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, @room[:fz])) }
      end
      bb
    end

    # 미리보기: 내려갈 자리를 주황 투명으로 (윗면 = 지금 바닥, 아랫면 = 내려간 바닥)
    def draw(view)
      Bar.draw(view, '바닥 내리는 깊이', Sink.depth.round)
      return unless @room
      if why
        view.draw_text(Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0), why)
        return
      end
      return unless @room[:pts] && @room[:fz]
      z1 = @room[:fz]; z0 = z1 - Sink.depth * MM
      hi = @room[:pts].map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z1) }
      lo = @room[:pts].map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z0) }
      begin
        @room[:sink_tris] ||= Geom.tesselate([hi])
        view.drawing_color = Sketchup::Color.new(240, 130, 30, 90)
        view.draw(GL_TRIANGLES, @room[:sink_tris])
      rescue StandardError
        nil
      end
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(220, 100, 10)
      view.line_width = 3
      view.draw(GL_LINE_LOOP, hi)
      view.line_width = 1
      view.draw(GL_LINE_LOOP, lo)
      view.draw_text(Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0), label)
    end

    def onLButtonDoubleClick(_flags, _x, _y, _view)
      nil
    end

    def onLButtonDown(flags, x, y, view)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      since = @resumed_at ? (Time.now.to_f - @resumed_at) : 99.0
      bar = Bar.hit(view, x, y)
      if bar          # 화면 아래 깊이 막대: − / + 는 10 씩
        set_depth(Sink.depth + (bar == :plus ? 10.0 : -10.0), view) if bar != :bar
        return
      end
      return if @paused || since < 0.5 || (flags & (MK_MBUTTON | MK_RBUTTON)) != 0
      shown = @room
      look(view, x, y)
      unless shown && shown[:pts] && shown.equal?(@room)
        Sketchup.status_text = '미리보기를 확인하고 한 번 더 클릭하세요. (미리보기로 보인 방만 내립니다)'
        view.invalidate
        return
      end
      if why || !@room[:fz]
        UI.beep
        Sketchup.status_text = why || '이 방은 내릴 수 없습니다.'
        view.invalidate
        return
      end
      model = view.model
      room = @room
      model.start_operation('바닥 내리기', true)
      begin
        z = Sink.apply(model, room)
        model.commit_operation
        DabinSlab.log("바닥 내리기: #{label} | 방 안 기준점 #{room[:at].map(&:round).inspect} | 꼭짓점 #{room[:pts].size} | 내려간 높이 #{(z * 25.4).round(1)}")
        room.delete(:fz)
        room[:sink_why] = '이 방 바닥은 이미 내려가 있습니다.'
      rescue StandardError => e
        model.abort_operation
        DabinSlab.log("바닥 내리기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("바닥을 내리지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  # ---------------------------------------------------------------
  # 욕실 천장: 벽 타일이 붙은 방(욕실)의 천장 아랫면을 벽 타일 윗선에 맞춘다.
  #   그 방에 천장이 이미 있으면 그 천장의 아랫면만 타일 윗선까지 내리고(올리고), 없으면 타일 윗선부터 벽 윗면까지 천장을 만든다.
  #   → 어느 순서로 해도 결과는 같다: 그 방 천장 한 그룹, 아랫면 = 벽 타일 윗선. 조명은 천장 아랫면에 붙으므로 그 높이에 달린다
  # ---------------------------------------------------------------
  module Bath
    TILE = 'DABIN_TileFinish_v1' unless const_defined?(:TILE)

    # 방 테두리(mm)에서 점(mm)까지 가장 가까운 거리
    def self.edge_dist(pts, x, y)
      best = nil
      pts.each_index do |i|
        ax, ay = pts[i]; bx, by = pts[(i + 1) % pts.size]
        vx = bx - ax; vy = by - ay
        l2 = vx * vx + vy * vy
        t = l2 < 1.0e-9 ? 0.0 : (((x - ax) * vx + (y - ay) * vy) / l2)
        t = 0.0 if t < 0.0
        t = 1.0 if t > 1.0
        d = Math.hypot(x - (ax + vx * t), y - (ay + vy * t))
        best = d if best.nil? || d < best
      end
      best
    end

    # 이 방 안쪽 벽에 붙은 벽 타일의 맨 윗높이 (모델 길이). 벽 타일이 없으면 nil
    def self.tile_top(model, room)
      pts = room[:pts]
      xs = pts.map { |q| q[0] }; ys = pts.map { |q| q[1] }
      x0 = xs.min - 20.0; x1 = xs.max + 20.0; y0 = ys.min - 20.0; y1 = ys.max + 20.0
      top = nil
      walk = lambda do |ents, tr, depth|
        ents.grep(Sketchup::Group).each do |g|
          next unless g.valid?
          next if g.get_attribute(DICT, 'slab') || g.name == '벽' || g.name == '도면'
          t = tr * g.transformation
          if g.name == '벽 타일' && g.get_attribute(TILE, 'generated', false)
            seen = {}
            g.entities.grep(Sketchup::Edge).each do |e|
              e.vertices.each do |v|
                next if seen[v]
                seen[v] = true
                q = v.position.transform(t)
                x = q.x.to_f / MM; y = q.y.to_f / MM
                next if x < x0 || x > x1 || y < y0 || y > y1
                next unless Tracer.inside?(pts, x, y) || edge_dist(pts, x, y) < 15.0
                z = q.z.to_f
                top = z if top.nil? || z > top
              end
            end
          elsif depth < 3 && (g.get_attribute(TILE, 'generated', false) || g.entities.length < 400)
            walk.call(g.entities, t, depth + 1)
          end
        end
      end
      walk.call(model.entities, Geom::Transformation.new, 0)
      top
    end

    # 이 방 위에 이 루비로 만든 천장 그룹: [그룹, 모델 기준 변환] 또는 nil (천장 태그가 꺼져 있어도 찾는다)
    def self.ceil_group(model, room)
      org = Geom::Point3d.new(room[:at][0] * MM, room[:at][1] * MM, room[:ztop] + 100.0 * MM)
      o = org
      6.times do
        r = model.raytest([o, Geom::Vector3d.new(0, 0, -1)], false)
        return nil unless r && r[0].z.to_f > room[:ztop] - 5.0 * MM
        path = r[1] || []
        i = path.index { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'slab') == 'ceil' && !e.get_attribute(DICT, 'bundle') }
        if i
          tr = Geom::Transformation.new
          path[0..i].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          return [path[i], tr]
        end
        o = r[0].offset(Geom::Vector3d.new(0, 0, -1), 0.5 * MM)
      end
      nil
    rescue StandardError
      nil
    end

    # 천장 그룹 아랫면의 지금 높이 (모델 길이)
    def self.bottom(found)
      g, tr = found
      g.entities.grep(Sketchup::Edge).flat_map(&:vertices).map { |v| v.position.transform(tr).z.to_f }.min
    end

    # 마우스를 올린 방을 살핀다 → room[:bath] = { z: 타일 윗선, now: 지금 천장 아랫면(없으면 nil) } 또는 { why: }
    def self.check(model, room)
      return room unless room && room[:pts]
      return room if room[:bath]
      z = tile_top(model, room)
      if z.nil?
        room[:bath] = { why: '이 방에는 벽 타일이 없습니다. (타일 루비로 벽 타일을 먼저 붙여 주세요)' }
      elsif z > room[:ztop] - 20.0 * MM
        room[:bath] = { why: '벽 타일이 벽 맨 위까지 올라가 있어 천장을 넣을 자리가 없습니다.' }
      else
        found = ceil_group(model, room)
        now = found ? bottom(found) : nil
        room[:bath] = now && (now - z).abs < 0.5 * MM ? { why: '이 방 천장은 이미 벽 타일 윗선에 맞춰져 있습니다.' } : { z: z, now: now }
      end
      room
    rescue StandardError => e
      DabinSlab.log("욕실 천장 살피기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      room[:bath] = { why: '이 방을 살피지 못했습니다.' }
      room
    end

    # 만들기 / 맞추기. 돌려주는 것: :moved (있던 천장의 아랫면을 옮김) 또는 :made (새로 만듦)
    def self.apply(model, room)
      z = room[:bath][:z]
      found = ceil_group(model, room)
      if found
        g, tr = found
        verts = g.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq
        zs = verts.map { |v| v.position.transform(tr).z.to_f }
        zmin = zs.min
        low = verts.each_index.select { |i| (zs[i] - zmin).abs < 0.5 * MM }.map { |i| verts[i] }
        vec = Geom::Vector3d.new(0, 0, z - zmin).transform(tr.inverse)
        g.entities.transform_by_vectors(low, low.map { vec })
        g.set_attribute(DICT, 'bath', true)
        :moved
      else
        g, _won = Builder.build(model, room, :ceil, z)
        g.set_attribute(DICT, 'bath', true)
        :made
      end
    end
  end

  # 욕실 천장 도구: 벽 타일이 있는 방에 마우스를 올리면 타일 윗선에 맞춘 천장을 미리 보여 주고, 클릭하면 만든다
  class BathTool < SlabTool
    @@cursor = nil      # 파일을 다시 읽으면 커서 그림도 새로 읽는다

    def initialize
      super(:ceil)
    end

    def activate
      @room = nil
      @known = []
      @timer = nil
      @paused = false
      show_help
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor_bath.png')
        File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def suspend(view)
      @paused = true
      UI.stop_timer(@timer) if @timer
      @timer = nil
      view.invalidate
    end

    def deactivate(view)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      view.invalidate
    end

    def resume(view)
      @paused = false
      @resumed_at = Time.now.to_f
      show_help
      view.invalidate
    end

    def show_help
      Sketchup.status_text = '욕실 천장: 벽 타일이 붙은 방 안에 마우스를 올리면 벽 타일 윗선에 맞춘 천장이 미리 보입니다. 클릭 = 만들기 (천장이 이미 있으면 그 천장을 타일 윗선까지 내립니다)'
    end

    def enableVCB?
      false
    end

    def onUserText(_text, _view)
      nil
    end

    def onKeyDown(_key, _repeat, _flags, _view)
      false
    end

    def look(view, x, y)
      super
      Bath.check(view.model, @room)
      @room
    end

    def why
      return nil unless @room
      @room[:why] || (@room[:bath] && @room[:bath][:why])
    end

    def label
      b = @room[:bath]
      h = @room[:zbot] ? " · 바닥에서 #{((b[:z] - @room[:zbot]) / MM).round}" : ''
      "욕실 천장 · 벽 타일 윗선#{h} · #{area_m2}㎡#{b[:now] ? ' (있는 천장을 맞춤)' : ''}"
    end

    def ready?
      @room && @room[:pts] && @room[:bath] && @room[:bath][:z]
    end

    def onMouseMove(flags, x, y, view)
      @mx = x; @my = y
      UI.stop_timer(@timer) if @timer
      @timer = nil
      return if @paused || (flags & (MK_MBUTTON | MK_RBUTTON | MK_LBUTTON)) != 0
      @timer = UI.start_timer(0.3, false) do
        @timer = nil
        next if @paused
        look(view, @mx, @my)
        view.tooltip = why || label
        view.invalidate
      end
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if ready?
        (loop3(@room[:ztop]) + loop3(@room[:bath][:z])).each { |q| bb.add(q) }
      end
      bb
    end

    # 미리보기: 벽 타일 윗선(굵은 선)부터 벽 윗면까지 파란 투명 상자
    def draw(view)
      return unless @room
      unless ready?
        view.draw_text(Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0), why || '이 방은 만들 수 없습니다.')
        return
      end
      z0 = @room[:bath][:z]; z1 = @room[:ztop]
      lo = loop3(z0); hi = loop3(z1)
      begin
        @room[:tris] ||= {}
        t_lo = (@room[:tris][z0] ||= Geom.tesselate([lo]))
        view.drawing_color = Sketchup::Color.new(40, 110, 230, 80)
        view.draw(GL_TRIANGLES, t_lo)
      rescue StandardError
        nil
      end
      sides = []
      lo.each_index do |i|
        k = (i + 1) % lo.size
        sides << lo[i] << lo[k] << hi[k] << hi[i]
      end
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 40)
      view.draw(GL_QUADS, sides)
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      view.line_width = 3
      view.draw(GL_LINE_LOOP, lo)
      view.line_width = 1
      view.draw(GL_LINE_LOOP, hi)
      view.draw_text(Geom::Point3d.new((@mx || 0) + 16, (@my || 0) + 16, 0), label)
    end

    def onLButtonDown(flags, x, y, view)
      UI.stop_timer(@timer) if @timer
      @timer = nil
      since = @resumed_at ? (Time.now.to_f - @resumed_at) : 99.0
      return if @paused || since < 0.5 || (flags & (MK_MBUTTON | MK_RBUTTON)) != 0
      shown = @room
      look(view, x, y)
      unless shown && shown[:pts] && shown.equal?(@room)
        Sketchup.status_text = '미리보기를 확인하고 한 번 더 클릭하세요. (미리보기로 보인 방만 만듭니다)'
        view.invalidate
        return
      end
      unless ready?
        UI.beep
        Sketchup.status_text = why || '이 방은 만들 수 없습니다.'
        view.invalidate
        return
      end
      model = view.model
      room = @room
      text = label
      model.start_operation('욕실 천장', true)
      begin
        how = Bath.apply(model, room)
        model.commit_operation
        DabinSlab.log("욕실 천장: #{text} | #{how == :moved ? '있던 천장 아랫면을 옮김' : '새로 만듦'} | 방 안 기준점 #{room[:at].map(&:round).inspect} | 타일 윗선 #{(room[:bath][:z] * 25.4).round(1)} 벽 윗면 #{(room[:ztop] * 25.4).round(1)}")
        room[:bath] = { why: '이 방 천장은 이미 벽 타일 윗선에 맞춰져 있습니다.' }
        Sketchup.status_text = how == :moved ? '있던 천장을 벽 타일 윗선까지 맞췄습니다.' : '벽 타일 윗선에 욕실 천장을 만들었습니다.'
      rescue StandardError => e
        model.abort_operation
        DabinSlab.log("욕실 천장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("욕실 천장을 만들지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  def self.bath_command
    cmd = UI::Command.new('욕실 천장 (벽 타일 윗선)') { Sketchup.active_model.select_tool(DabinSlab::BathTool.new) }
    icon = File.join(File.dirname(__FILE__), 'icon_bath.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '욕실 천장 (벽 타일 윗선)'
    cmd.status_bar_text = '벽 타일이 붙은 방(욕실) 안에 마우스를 올리면 벽 타일 윗선에 맞춘 천장을 미리 보여 주고, 클릭하면 만듭니다. 천장이 이미 있으면 그 천장을 타일 윗선까지 내립니다.'
    cmd
  end

  def self.sink_command
    cmd = UI::Command.new('바닥 내리기 (타일 자리)') { Sketchup.active_model.select_tool(DabinSlab::SinkTool.new) }
    icon = File.join(File.dirname(__FILE__), 'icon_sink.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '바닥 내리기 (타일 자리)'
    cmd.status_bar_text = "현관·욕실·베란다처럼 타일이 깔리는 방 안에 마우스를 올리면 방을 인식하고, 클릭하면 그 방 바닥만 내립니다. 깊이는 화면 아래 막대에서 바꿉니다."
    cmd
  end

  # 태그 켜기/끄기 (천장 / 바닥)
  # 조명의 '천장 보기'(뒤집기)가 숨겨 둔 바닥·타일을 다시 보이게 한다 → 다시 보이게 한 개수
  def self.unhide_ceil_view(model)
    n = 0
    fix = lambda do |ents|
      ents.each do |e|
        next unless (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute('DabinLight', 'ceil_hid')
        e.hidden = false
        e.delete_attribute('DabinLight', 'ceil_hid')
        n += 1
      end
    end
    fix.call(model.entities)
    model.definitions.each { |d| fix.call(d.entities) }
    n
  end

  def self.toggle_tag(mode)
    model = Sketchup.active_model
    # 천장 보기(뒤집기) 중에는 바닥·타일이 태그가 아니라 '숨김'으로 꺼져 있다 → 바닥 켜기를 누르면 그것부터 다시 보이게 한다
    if mode == :floor && model.get_attribute('DabinLight', 'ceil_view') == true
      model.start_operation('바닥 켜기', true)
      n = unhide_ceil_view(model)
      fl = model.layers[word(mode)]
      was_off = fl && !fl.visible?
      fl.visible = true if was_off
      model.commit_operation
      if n > 0 || was_off
        Sketchup.status_text = "바닥 켬 (천장 보기로 숨겨 둔 바닥·타일 #{n}개를 다시 보이게 했습니다)"
        model.active_view.invalidate
        return
      end
    end
    layer = model.layers[word(mode)]
    unless layer
      UI.beep
      Sketchup.status_text = "아직 #{word(mode)} 태그가 없습니다. #{word(mode)}을 먼저 만들어 주세요."
      return
    end
    if model.active_layer == layer
      UI.beep
      Sketchup.status_text = "#{word(mode)} 태그가 지금 그리는 태그로 잡혀 있어 끌 수 없습니다."
      return
    end
    model.start_operation("#{word(mode)} #{layer.visible? ? '끄기' : '켜기'}", true)
    layer.visible = !layer.visible?
    model.commit_operation
    Sketchup.status_text = "#{word(mode)} #{layer.visible? ? '켬' : '끔'}"
  rescue StandardError => e
    log("태그 켜기/끄기 오류: #{e.class}: #{e.message}")
  end

  def self.tag_on?(mode)
    l = Sketchup.active_model.layers[word(mode)]
    l && l.visible?
  end

  def self.ask_thick
    r = UI.inputbox(['천장 두께 (mm)', '바닥 두께 (mm)'], [thick(:ceil).round.to_s, thick(:floor).round.to_s], '천장·바닥 두께')
    return unless r
    set_thick(:ceil, r[0].to_f)
    set_thick(:floor, r[1].to_f)
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('천장·바닥')
    tb = UI::Toolbar.new('천장·바닥')
    [[:ceil, '천장 만들기', 'icon_ceil.png'], [:floor, '바닥 만들기', 'icon_floor.png']].each do |mode, title, icon_name|
      cmd = UI::Command.new(title) { Sketchup.active_model.select_tool(DabinSlab::SlabTool.new(mode)) }
      icon = File.join(File.dirname(__FILE__), icon_name)
      if File.exist?(icon)
        cmd.small_icon = icon
        cmd.large_icon = icon
      end
      cmd.tooltip = title
      cmd.status_bar_text = "빈 방 안에 마우스를 올리면 테두리를 인식해 #{mode == :ceil ? '천장' : '바닥'}을 미리 보여 주고, 클릭하면 만듭니다."
      menu.add_item(cmd)
      tb.add_item(cmd)
    end
    sink = DabinSlab.sink_command          # 바닥 내리기 (타일 자리): 바닥 만들기 바로 옆
    menu.add_item(sink)
    tb.add_item(sink)
    bath = DabinSlab.bath_command          # 욕실 천장 (벽 타일 윗선)
    menu.add_item(bath)
    tb.add_item(bath)
    $dabin_slab_sink_menu = true
    [[:ceil, '천장 켜기/끄기', 'icon_ceil_eye.png'], [:floor, '바닥 켜기/끄기', 'icon_floor_eye.png']].each do |mode, title, icon_name|
      cmd = UI::Command.new(title) { DabinSlab.toggle_tag(mode) }
      icon = File.join(File.dirname(__FILE__), icon_name)
      if File.exist?(icon)
        cmd.small_icon = icon
        cmd.large_icon = icon
      end
      cmd.tooltip = title
      cmd.status_bar_text = "#{mode == :ceil ? '천장' : '바닥'} 태그를 켜거나 끕니다. 켜져 있으면 버튼이 눌린 모양입니다."
      # 켜져 있으면 뜬 눈, 꺼져 있으면 감은 눈으로 아이콘을 바꾼다 (태그가 아직 없으면 켜진 것으로 본다)
      eye_state = nil
      off_icon = File.join(File.dirname(__FILE__), icon_name.sub('.png', '_off.png'))
      cmd.set_validation_proc do
        lay = Sketchup.active_model.layers[DabinSlab.word(mode)]
        on = lay.nil? || lay.visible?
        if on != eye_state && File.exist?(off_icon)
          eye_state = on
          cmd.small_icon = on ? icon : off_icon
          cmd.large_icon = on ? icon : off_icon
        end
        on ? MF_CHECKED : MF_UNCHECKED
      end
      menu.add_item(cmd)
      tb.add_item(cmd)
    end
    menu.add_item('두께 설정') { DabinSlab.ask_thick }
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
