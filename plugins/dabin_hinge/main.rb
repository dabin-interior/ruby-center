# encoding: UTF-8
# 경첩자리: 도면을 따라 벽을 그린 뒤 문 자리의 경첩 쪽 벽을 조금(기본 30) 빼 주는 일을 클릭 한 번으로 한다.
#   벽 끝 면에 마우스를 올리면 그 면이 마주 보는 맞은편 벽을 찾아, 맞은편 벽에서 벽 끝 쪽으로 튀어나올 모양을 미리 보여 준다.
#   두 벽이 대각선으로 어긋나 있으면(어느 면을 고르든) 서로 마주 보며 겹치는 폭만큼만 튀어나온다.
#   클릭 = 만들기 · ↑↓←→ = 치수 ±5 · 숫자 입력 = 치수 · Tab = 나오는 쪽 바꾸기(맞은편 벽에서 / 이 벽 끝이 늘어남 / 양쪽 다)
#   튀어나온 부분은 그 벽에 붙은 한 덩어리로 만든다 (벽 면을 밀어낸다).
#   천장·바닥 루비로 만든 천장·바닥이 있으면, 튀어나온 자리만큼 같이 잘라 내어 벽 모양에 맞춘다.
require 'sketchup.rb'

module DabinHinge
  DICT = 'DabinHinge' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  MODES = %w[far near both].freeze unless defined?(MODES)
  MODE_NAME = { 'far' => '맞은편 벽에서 나옴', 'near' => '이 벽 끝이 늘어남', 'both' => '양쪽 다' }.freeze unless defined?(MODE_NAME)
  END_MAX = 450.0      # 벽 끝 면으로 보는 가로 폭 한계 (벽 두께)
  GAP_MAX = 3000.0     # 맞은편 벽까지 거리 한계

  def self.amount
    v = Sketchup.read_default(DICT, 'amount', 30.0).to_f
    v < 1.0 ? 1.0 : (v > 500.0 ? 500.0 : v)
  end

  def self.amount=(v)
    Sketchup.write_default(DICT, 'amount', v.to_f) if v.to_f >= 1.0 && v.to_f <= 500.0
  end

  def self.mode
    m = Sketchup.read_default(DICT, 'mode', 'far').to_s
    MODES.include?(m) ? m : 'far'
  end

  def self.mode=(m)
    Sketchup.write_default(DICT, 'mode', m) if MODES.include?(m)
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 면이 들어 있는 곳의 정보: [그 안의 entities, 모델 좌표로 가는 변환]
  def self.context(model, path)
    tr = Geom::Transformation.new
    path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
    cont = path[-2]
    ents = cont.nil? ? model.entities : (cont.respond_to?(:definition) ? cont.definition.entities : cont.entities)
    [ents, tr]
  end

  # 마우스 아래의 벽 면과 그 맞은편 벽을 찾는다.
  # 튀어나올 자리 = 두 면이 서로 마주 보며 겹치는 구간 (벽 끝끼리 마주 보면 벽 끝 전체, 대각선으로 어긋나 있으면 겹치는 폭만큼만)
  def self.find(model, ray)
    hit = model.raytest(ray)
    return nil unless hit
    face = hit[1].last
    return nil unless face.is_a?(Sketchup::Face)
    return nil if hit[1].any? { |e| e.is_a?(Sketchup::Image) }          # 도면 그림(이미지)은 벽이 아니다
    ents, tr = context(model, hit[1])
    nrm = face.normal.transform(tr)
    return nil if nrm.length < 1.0e-9 || (nrm.z / nrm.length).abs > 0.02
    n = Geom::Vector3d.new(nrm.x, nrm.y, 0); n.normalize!
    n.reverse! if (n % ray[1]) > 0                       # 보는 사람 쪽 = 이 면이 향하는 쪽
    verts = face.outer_loop.vertices.map { |v| v.position.transform(tr) }
    ax = Z_AXIS * n
    o = Geom::Point3d.new(verts[0].x, verts[0].y, 0)
    us = verts.map { |q| (Geom::Point3d.new(q.x, q.y, 0) - o) % ax }
    zs = verts.map { |q| q.z.to_f }
    u0 = us.min; u1 = us.max; z0 = zs.min; z1 = zs.max
    return nil if z1 - z0 < 100.0 * MM
    at = lambda { |u, z| q = o.offset(ax, u); Geom::Point3d.new(q.x, q.y, z) }
    rect = lambda { |a, b, c, d| [at.call(a, c), at.call(b, c), at.call(b, d), at.call(a, d)] }
    um = (Geom::Point3d.new(hit[0].x, hit[0].y, 0) - o) % ax
    # 맞은편 면: 마우스 자리부터, 그다음 면을 따라 옮겨 가며 찾는다 (마우스에서 가까운 것을 고른다)
    step = [[(u1 - u0) / 24.0, 20.0 * MM].max, 150.0 * MM].min
    list = [um]
    k = 1
    while k * step < (u1 - u0) + step
      list << um + k * step << um - k * step
      k += 1
    end
    list = list.select { |u| u > u0 + 1.0 * MM && u < u1 - 1.0 * MM }
    zm = (z0 + z1) / 2.0
    far = nil
    list.first(60).each do |u|
      [0.0, (z1 - z0) / 4.0, -(z1 - z0) / 4.0].each do |dz|
        h = model.raytest([at.call(u, zm + dz).offset(n, 1.0 * MM), n])
        next unless h && h[1].last.is_a?(Sketchup::Face)
        next if h[1].any? { |e| e.is_a?(Sketchup::Image) }          # 도면 그림(이미지)은 벽이 아니다
        e2, t2 = context(model, h[1])
        n2 = h[1].last.normal.transform(t2)
        next if n2.length < 1.0e-9 || (n2.normalize % n).abs < 0.99
        d = (h[0] - at.call(u, zm + dz)) % n
        next if d < 20.0 * MM || d > GAP_MAX * MM
        far = { face: h[1].last, ents: e2, tr: t2, dist: d }
        break
      end
      break if far
    end
    plan = { face: face, ents: ents, tr: tr, n: n, far: nil, poly: nil }
    if far
      v2 = far[:face].outer_loop.vertices.map { |v| v.position.transform(far[:tr]) }
      w = v2.map { |q| (Geom::Point3d.new(q.x, q.y, 0) - o) % ax }
      a = [u0, w.min].max; b = [u1, w.max].min
      c = [z0, v2.map { |q| q.z.to_f }.min].max; d = [z1, v2.map { |q| q.z.to_f }.max].min
      if b - a >= 5.0 * MM && b - a <= END_MAX * MM && d - c >= 100.0 * MM
        plan[:far] = far
        plan[:poly] = rect.call(a, b, c, d)
        plan[:width] = b - a
      end
    end
    unless plan[:poly]
      return nil if u1 - u0 > END_MAX * MM          # 넓은 벽면인데 겹치는 맞은편이 없으면 할 것이 없다
      plan[:poly] = rect.call(u0, u1, z0, z1)       # 벽 끝 면: 맞은편이 없어도 이 벽 끝은 늘릴 수 있다
      plan[:width] = u1 - u0
    end
    plan
  rescue StandardError => e
    log("찾기 오류: #{e.class}: #{e.message}")
    nil
  end

  # 면(ents 안, 평면 위 다각형 pts)을 dir 쪽으로 amt 만큼 밀어낸다. pts 로 면을 나눈 뒤 그 조각들을 민다
  def self.push_out(ents, tr, world_pts, world_dir, amt)
    inv = tr.inverse
    pts = world_pts.map { |q| q.transform(inv) }
    dir = world_dir.transform(inv); dir.normalize!
    up = Z_AXIS.transform(inv); up.normalize!
    ax = up * dir; ax.normalize!
    o = pts[0]
    us = pts.map { |q| (q - o) % ax }; vs = pts.map { |q| (q - o) % up }
    inside = lambda do |q|
      d = q - o
      (d % dir).abs < 0.05 * MM && d % ax > us.min - 0.1 * MM && d % ax < us.max + 0.1 * MM && d % up > vs.min - 0.1 * MM && d % up < vs.max + 0.1 * MM
    end
    pieces = lambda { ents.grep(Sketchup::Face).select { |f| (f.normal % dir).abs > 0.999 && f.vertices.all? { |v| inside.call(v.position) } } }
    ents.add_edges(pts + [pts[0]])
    list = pieces.call
    return 0 if list.empty?
    n = 0
    list.each do |f|
      next unless f.valid?
      f.reverse! if (f.normal % dir) < 0               # 겉면이 밀려 나갈 쪽을 보게 한 뒤 민다
      f.pushpull(amt)
      n += 1
    end
    pieces.call.each { |f| f.erase! if f.valid? }       # 밑자리에 남은 면이 있으면 지운다 (덩어리 속에 묻히는 면)
    tidy(ents, o, ax, up, dir, us, vs, amt)
    n
  end

  # 필요 없는 선 지우기: 새로 생긴 덩어리 둘레에서, 같은 평면의 두 면 사이에 낀 선을 지운다
  def self.tidy(ents, o, ax, up, dir, us, vs, amt)
    near = lambda do |q|
      d = q - o
      d % dir > -0.5 * MM && d % dir < amt + 0.5 * MM && d % ax > us.min - 0.5 * MM && d % ax < us.max + 0.5 * MM && d % up > vs.min - 0.5 * MM && d % up < vs.max + 0.5 * MM
    end
    ents.grep(Sketchup::Edge).each do |e|
      next unless e.valid? && near.call(e.start.position) && near.call(e.end.position)
      fs = e.faces
      next unless fs.size == 2 && fs[0].normal.samedirection?(fs[1].normal) && fs[0].material == fs[1].material
      e.erase!
    end
  rescue StandardError
    nil
  end

  # 천장·바닥 루비로 만든 천장·바닥 객체들: [[그룹, 모델 좌표로 가는 변환]]
  def self.slabs(model)
    out = []
    model.entities.grep(Sketchup::Group).each do |g|
      next unless g.valid?
      if g.get_attribute('DabinSlab', 'bundle')
        g.entities.grep(Sketchup::Group).each { |c| out << [c, g.transformation * c.transformation] if c.valid? && c.get_attribute('DabinSlab', 'slab') }
      elsif g.get_attribute('DabinSlab', 'slab')
        out << [g, g.transformation]
      end
    end
    out
  end

  # 벽이 튀어나온 자리만큼 바닥·천장을 잘라 낸다 (튀어나온 벽과 바닥·천장이 겹치지 않게)
  # pts = 밀어낸 면의 꼭짓점(모델 좌표), dir = 밀려 나간 방향, amt = 나온 길이
  def self.cut_slabs(model, pts, dir, amt)
    ax = Z_AXIS * dir; ax.normalize!
    us = pts.map { |q| (q - pts[0]) % ax }
    zs = pts.map { |q| q.z.to_f }
    a = pts[0].offset(ax, us.min); b = pts[0].offset(ax, us.max)
    cx = (a.x + b.x) / 2.0 + dir.x * amt / 2.0; cy = (a.y + b.y) / 2.0 + dir.y * amt / 2.0
    cut = 0
    slabs(model).each do |g, tr|
      next if g.locked?
      bb = Geom::BoundingBox.new
      8.times { |i| bb.add(g.definition.bounds.corner(i).transform(tr)) }
      z0 = bb.min.z.to_f; z1 = bb.max.z.to_f
      next if z1 < zs.min - 1.0 * MM || z0 > zs.max + 1.0 * MM || z1 - z0 < 1.0 * MM
      next if cx < bb.min.x - 1.0 * MM || cx > bb.max.x + 1.0 * MM || cy < bb.min.y - 1.0 * MM || cy > bb.max.y + 1.0 * MM
      rect = [a, b, b.offset(dir, amt), a.offset(dir, amt)].map { |q| Geom::Point3d.new(q.x, q.y, z1) }
      g.make_unique
      cut += 1 if notch(g.entities, tr, rect, z1 - z0) > 0
    end
    cut
  rescue StandardError => e
    log("바닥·천장 자르기 오류: #{e.class}: #{e.message}")
    0
  end

  # 객체 윗면의 네모(rect) 자리를 두께만큼 아래로 뚫어 낸다
  def self.notch(ents, tr, rect, thick)
    inv = tr.inverse
    pts = rect.map { |q| q.transform(inv) }
    up = Z_AXIS.transform(inv); up.normalize!
    e1 = pts[1] - pts[0]; e2 = pts[3] - pts[0]
    l1 = e1.length.to_f; l2 = e2.length.to_f
    e1.normalize!; e2.normalize!
    within = lambda do |level|
      ents.grep(Sketchup::Face).select do |f|
        (f.normal % up).abs > 0.999 && f.vertices.all? do |v|
          d = v.position - pts[0]
          (d % up - level).abs < 0.05 * MM && d % e1 > -0.1 * MM && d % e1 < l1 + 0.1 * MM && d % e2 > -0.1 * MM && d % e2 < l2 + 0.1 * MM
        end
      end
    end
    ents.add_edges(pts + [pts[0]])
    list = within.call(0.0)
    return 0 if list.empty?
    n = 0
    list.each do |f|
      next unless f.valid?
      f.reverse! if (f.normal % up) < 0
      f.pushpull(-thick)
      n += 1
    end
    (within.call(0.0) + within.call(-thick)).each { |f| f.erase! if f.valid? }     # 남은 뚜껑·바닥 면 지우기
    n
  end

  def self.apply(model, plan)
    amt = amount * MM
    mode = self.mode
    return '맞은편 벽을 찾지 못했습니다. Tab 으로 "이 벽 끝이 늘어남"을 고르면 이 벽 끝을 늘릴 수 있습니다.' if mode != 'near' && plan[:far].nil?
    if plan[:far] && mode != 'near'
      gap = plan[:far][:dist] / MM
      need = mode == 'both' ? amount * 2 : amount
      return "문 자리가 좁아서(#{gap.round}) #{need.round} 만큼 뺄 수 없습니다." if gap - need < 10.0
    end
    model.start_operation('경첩자리', true)
    done = []
    slab_cut = 0
    if mode != 'near'
      far = plan[:far]
      pts = plan[:poly].map { |q| q.offset(plan[:n], far[:dist]) }
      k = push_out(far[:ents], far[:tr], pts, plan[:n].reverse, amt)
      done << '맞은편 벽' if k > 0
      slab_cut += cut_slabs(model, pts, plan[:n].reverse, amt) if k > 0
    end
    if mode != 'far'
      k = push_out(plan[:ents], plan[:tr], plan[:poly], plan[:n], amt)
      done << '이 벽 끝' if k > 0
      slab_cut += cut_slabs(model, plan[:poly], plan[:n], amt) if k > 0
    end
    if done.empty?
      model.abort_operation
      return '만들지 못했습니다.'
    end
    model.commit_operation
    log("경첩자리 #{amount.round} · #{done.join(' + ')} · 바닥·천장 #{slab_cut}곳 맞춤 · 문 자리 #{plan[:far] ? (plan[:far][:dist] / MM).round : '-'}")
    nil
  rescue StandardError => e
    model.abort_operation
    log("만들기 오류: #{e.class}: #{e.message}")
    "만들지 못했습니다: #{e.message}"
  end

  class Tool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @model = Sketchup.active_model
      @plan = nil
      @xy = nil
      help
    end

    def deactivate(view); view.invalidate; end

    def resume(view)
      help
      view.invalidate
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 3, 3) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def help
      Sketchup.status_text = "경첩자리 #{DabinHinge.amount.round} (#{MODE_NAME[DabinHinge.mode]}): 벽 끝 면(또는 문 자리 옆 벽면)에 마우스를 올리고 클릭 | 방향키 = 치수 ±5 | 숫자 입력 = 치수 | Tab = 나오는 쪽 바꾸기 | Esc = 취소"
      Sketchup.vcb_label = '치수'
      Sketchup.vcb_value = DabinHinge.amount.round.to_s
    end

    def enableVCB?; true; end

    def onUserText(text, view)
      v = text.to_s.gsub(/[^0-9.]/, '').to_f
      if v >= 1.0 && v <= 500.0
        DabinHinge.amount = v
        help
        view.invalidate
      else
        UI.beep
      end
    end

    def onKeyDown(key, _repeat, _flags, view)
      if key == 9
        DabinHinge.mode = MODES[(MODES.index(DabinHinge.mode) + 1) % MODES.size]
      elsif key == VK_UP || key == VK_RIGHT
        DabinHinge.amount = [DabinHinge.amount + 5.0, 500.0].min
      elsif key == VK_DOWN || key == VK_LEFT
        DabinHinge.amount = [DabinHinge.amount - 5.0, 5.0].max
      else
        return false
      end
      help
      view.invalidate
      true
    end

    def onCancel(_reason, view)
      @plan = nil
      view.invalidate
    end

    def onMouseMove(_flags, x, y, view)
      @xy = [x, y]
      @plan = DabinHinge.find(@model, view.pickray(x, y))
      view.tooltip = @plan ? label : '문 자리 옆 벽의 끝 면이나, 맞은편 벽과 마주 보는 벽면에 마우스를 올려 주세요'
      view.invalidate
    end

    def label
      gap = @plan[:far] ? " · 문 자리 #{(@plan[:far][:dist] / MM).round}" : ' · 맞은편 벽 없음'
      "경첩자리 #{DabinHinge.amount.round} · 폭 #{(@plan[:width] / MM).round} · #{MODE_NAME[DabinHinge.mode]}#{gap}"
    end

    # 미리보기로 그릴 덩어리들: [[밑면 점들, 밀려 나가는 방향]]
    def boxes
      return [] unless @plan
      out = []
      mode = DabinHinge.mode
      out << [@plan[:poly].map { |q| q.offset(@plan[:n], @plan[:far][:dist]) }, @plan[:n].reverse] if mode != 'near' && @plan[:far]
      out << [@plan[:poly], @plan[:n]] if mode != 'far'
      out
    end

    def getExtents
      bb = Geom::BoundingBox.new
      amt = DabinHinge.amount * MM
      boxes.each { |pts, d| pts.each { |q| bb.add(q); bb.add(q.offset(d, amt)) } }
      bb
    end

    def draw(view)
      return unless @plan
      amt = DabinHinge.amount * MM
      view.line_stipple = ''
      # 클릭할 벽 끝 면 표시
      view.drawing_color = Sketchup::Color.new(255, 140, 60)
      view.line_width = 2
      view.draw(GL_LINE_LOOP, @plan[:poly])
      boxes.each do |pts, d|
        top = pts.map { |q| q.offset(d, amt) }
        begin
          view.drawing_color = Sketchup::Color.new(255, 140, 60, 110)
          view.draw(GL_TRIANGLES, Geom.tesselate([top]))
        rescue StandardError
          nil
        end
        view.drawing_color = Sketchup::Color.new(230, 100, 30)
        view.line_width = 3
        view.draw(GL_LINE_LOOP, top)
        view.line_width = 1
        view.draw(GL_LINES, pts.each_index.flat_map { |i| [pts[i], top[i]] })
      end
      if @xy
        view.drawing_color = Sketchup::Color.new(40, 40, 40)
        view.draw_text(Geom::Point3d.new(@xy[0] + 18, @xy[1] + 18, 0), label)
      end
    end

    def onLButtonDown(_flags, x, y, view)
      plan = DabinHinge.find(@model, view.pickray(x, y))
      return UI.beep unless plan
      msg = DabinHinge.apply(@model, plan)
      if msg
        UI.beep
        Sketchup.status_text = "경첩자리: #{msg}"
      else
        help
      end
      @plan = nil
      view.invalidate
    end
  end

  def self.start
    m = Sketchup.active_model
    m.select_tool(Tool.new)
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    dir = File.dirname(__FILE__)
    cmd = UI::Command.new('경첩자리') { DabinHinge.start }
    icon = File.join(dir, 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '경첩자리'
    cmd.status_bar_text = '벽 끝 면을 클릭하면 맞은편 벽에서 경첩자리가 튀어나옵니다 | 방향키: 치수 / Tab: 나오는 쪽'
    UI.menu('Extensions').add_item(cmd)
    tb = UI::Toolbar.new('경첩자리')
    tb.add_item(cmd)
    tb.restore
    UI.start_timer(0.5, false) { tb.show if tb.get_last_state == TB_NEVER_SHOWN }
  end
end
