require 'sketchup.rb'

module DabinLintel
  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 인방 막기: 뚫린 윗부분(인방)의 안쪽 면을 클릭하면 반대쪽까지 채워서 막는다
  class LintelTool
    @@hold = nil

    def activate
      Sketchup.status_text = '막을 인방(뚫린 윗부분)의 안쪽 옆면을 클릭하세요.'
      @quad = nil
      @hold = @@hold
      @@hold = nil
    end

    def deactivate(view)
      @quad = nil
      view.invalidate
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 4, 4) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    # 커서 아래의 인방 영역을 계산한다 (모델은 안 바꿈). 성공 시 정보 해시, 실패 시 nil
    def probe(view, x, y)
      model = view.model
      ph = view.pick_helper
      ph.do_pick(x, y)
      face = ph.picked_face
      return nil unless face
      htr = ph.transformation_at(0) || Geom::Transformation.new
      nw = face.normal.transform(htr)
      return nil if nw.z.abs > 0.5
      n = Geom::Vector3d.new(nw.x, nw.y, 0.0)
      return nil if n.length.to_f < 1.0e-6
      n.normalize!
      z = Geom::Vector3d.new(0, 0, 1)
      t = n.cross(z); t.normalize!
      fvw = face.outer_loop.vertices.map { |v| v.position.transform(htr) }
      fn = fvw.map { |q| q.x * n.x + q.y * n.y }.inject(:+) / fvw.size.to_f
      tvals = fvw.map { |q| q.x * t.x + q.y * t.y }
      t0 = tvals.min; t1 = tvals.max
      topZ = fvw.map { |q| q.z.to_f }.max
      @hint = nil
      # 마우스가 가리키는 면 위의 점 (다른 선·점에 달라붙지 않게 면과 직접 만나는 자리를 쓴다)
      c = Geom.intersect_line_plane(view.pickray(x, y), [fvw[0], nw]) || view.inputpoint(x, y).position
      # 맞은편 벽은 면의 꼭대기 근처 높이에서 찾는다. 아래쪽에는 문 같은 물건이 가로막고 있을 수 있어서다
      c = Geom::Point3d.new(c.x, c.y, topZ - 10.0.mm)
      hw = model.raytest([c.offset(n, 1.0.mm), n])
      return nil unless hw
      wn = hw[0].x * n.x + hw[0].y * n.y
      # 누른 면의 모양(가로 폭 전체)을 그대로 당긴다. 아래에 있는 물건 윗면부터 면 꼭대기까지
      ft0 = t0; ft1 = t1
      # 다만 누른 면이 벽의 넓은 면(가로 1200 초과)이면 전체를 당길 수는 없다.
      # 그때는 마주 보는 맞은편 좁은 면(벽 두께 면)의 폭만큼만 잘라서 당긴다
      if (t1 - t0) > 1200.0.mm
        ok = false
        opath = hw[1] || []
        oface = opath.last
        if oface.is_a?(Sketchup::Face)
          otr = Geom::Transformation.new
          opath[0...-1].each { |e| otr *= e.transformation if e.respond_to?(:transformation) }
          on = oface.normal.transform(otr)
          if on.z.abs < 0.1 && (on.x * n.x + on.y * n.y).abs > 0.95
            ots = oface.outer_loop.vertices.map { |v| q = v.position.transform(otr); q.x * t.x + q.y * t.y }
            a = [t0, ots.min].max; b = [t1, ots.max].min
            if b - a > 1.0.mm && b - a <= 1200.0.mm
              t0 = a; t1 = b
              ok = true
            end
          end
        end
        unless ok
          @hint = '벽의 넓은 면입니다. 맞은편 좁은 면(벽 두께 면)과 마주 보는 자리에 올리거나, 그 좁은 면을 직접 눌러 주세요.'
          return nil
        end
      end
      ocenter = (fn + wn) / 2.0
      best = nil; bestd = nil
      (model.entities.grep(Sketchup::Group) + model.entities.grep(Sketchup::ComponentInstance)).each do |g|
        next unless g.get_attribute('DabinDoorFit', 'door') || g.get_attribute('DabinJungmun', 'door')
        bb = g.bounds
        next if bb.min.z.to_f > topZ - 1.0.mm
        gx = (bb.min.x.to_f + bb.max.x.to_f) / 2.0
        gy = (bb.min.y.to_f + bb.max.y.to_f) / 2.0
        # 이 개구부 안에 있는 문만 본다 (다른 방의 문은 제외)
        gn = gx * n.x + gy * n.y
        next if gn < [fn, wn].min - 50.0.mm || gn > [fn, wn].max + 50.0.mm
        gts = (0..7).map { |i| q = bb.corner(i); q.x.to_f * t.x + q.y.to_f * t.y }
        next if gts.max < t0 - 300.0.mm || gts.min > t1 + 300.0.mm
        d = (gn - ocenter).abs
        if best.nil? || d < bestd
          best = g; bestd = d
        end
      end
      # 문 꼭대기 = 천장까지 올라간 앞 몰딩이 아니라 진짜 문틀 머리(구조부 윗면)
      faceMin = fvw.map { |q| q.z.to_f }.min
      # 넣은 문이 있으면: 벽두께 안쪽에서 내려다본 문틀 몸통 윗면이 기준 (벽 밖으로 나온 문선·몰딩은 무시)
      headz = best ? DabinLintel.scan_top(model, n, t, fn, wn, t0, t1, topZ, faceMin, true) : nil
      headz = DabinLintel.frame_head(best) if headz.nil? && best
      headz = best.bounds.max.z.to_f if headz.nil? && best
      # 표시된 문이 없으면(샤시·중문·남의 루비 문·방화문 등) 개구부 안을 위에서 아래로 훑어
      # 그 안에 서 있는 것의 맨 위를 찾는다. 그 위쪽만 막는다.
      headz = DabinLintel.scan_top(model, n, t, fn, wn, t0, t1, topZ, faceMin) if headz.nil?
      botZ = headz || faceMin
      @note = "폭 #{((wn - fn).abs * 25.4).round} 두께 #{((t1 - t0) * 25.4).round} 꼭대기 #{(topZ * 25.4).round} 면바닥 #{(faceMin * 25.4).round} " \
              "표시문 #{best ? '있음' : '없음'} 아래물건윗면 #{headz ? (headz * 25.4).round : '못찾음'}"
      return nil if (topZ - botZ) < 1.0.mm
      mk = lambda { |nn, tt, zz| Geom::Point3d.new(n.x * nn + t.x * tt, n.y * nn + t.y * tt, zz) }
      quad = [mk.call(fn, t0, botZ), mk.call(wn, t0, botZ), mk.call(wn, t0, topZ), mk.call(fn, t0, topZ)]
      quad2 = [mk.call(fn, t1, botZ), mk.call(wn, t1, botZ), mk.call(wn, t1, topZ), mk.call(fn, t1, topZ)]
      { face: face, htr: htr, n: n, t: t, fn: fn, wn: wn, t0: t0, t1: t1, ft0: ft0, ft1: ft1,
        botZ: botZ, topZ: topZ, host: face.parent.entities, quad: quad, quad2: quad2 }
    end

    def onMouseMove(flags, x, y, view)
      if @hold
        if (x - @hold[0]).abs < 12 && (y - @hold[1]).abs < 12
          @quad = nil
          view.invalidate
          return
        end
        @hold = nil
      end
      info = probe(view, x, y)
      @quad = info ? info[:quad] : nil
      @quad2 = info ? info[:quad2] : nil
      Sketchup.status_text = @hint || '막을 인방(뚫린 윗부분)의 안쪽 옆면을 클릭하세요.'
      view.invalidate
    end

    def draw(view)
      return unless @quad
      view.drawing_color = Sketchup::Color.new(80, 140, 210, 110)
      view.draw(GL_QUADS, @quad)
      view.line_width = 2
      view.drawing_color = Sketchup::Color.new(30, 90, 180)
      view.draw(GL_LINE_LOOP, @quad)
      # 막힐 덩어리의 반대쪽 면과 이어주는 선 (어디까지 막히는지 보이게)
      if @quad2
        view.drawing_color = Sketchup::Color.new(80, 140, 210, 110)
        view.draw(GL_QUADS, @quad2)
        view.drawing_color = Sketchup::Color.new(30, 90, 180)
        view.draw(GL_LINE_LOOP, @quad2)
        ls = []
        @quad.each_with_index { |q, i| ls << q << @quad2[i] }
        view.draw(GL_LINES, ls)
      end
    end

    def onLButtonDown(flags, x, y, view)
      model = view.model
      info = probe(view, x, y)
      unless info
        UI.messagebox(@hint || '뚫린 부분의 안쪽 옆면(세로로 선 면)을 클릭하세요.')
        return
      end
      n = info[:n]; t = info[:t]; fn = info[:fn]; wn = info[:wn]
      t0 = info[:t0]; t1 = info[:t1]; botZ = info[:botZ]
      htr = info[:htr]; inv = htr.inverse; host = info[:host]
      model.start_operation('인방 막기', false)
      begin
        topZ = info[:topZ]
        # before = 막기 전부터 평평한 면 위에 그어져 있던 선(벽을 일부러 나눠 둔 선). 이것만 남긴다.
        # 막기 전에는 모서리였다가 막고 나서 평평한 면 위의 이음선이 된 선(맞은편 벽 윗모서리 등)은 지운다
        before = {}
        had = {}
        host.grep(Sketchup::Edge).each do |e|
          had[e.entityID] = true
          before[e.entityID] = true if DabinLintel.seam?(e)
        end
        faces_before = host.grep(Sketchup::Face).size
        mkp = lambda { |tt, zz| Geom::Point3d.new(n.x * fn + t.x * tt, n.y * fn + t.y * tt, zz).transform(inv) }
        edge = host.add_line(mkp.call(t0, botZ), mkp.call(t1, botZ))
        # 면이 막을 폭보다 넓으면(긴 벽) 양옆도 세로선으로 잘라 그 부분만 당긴다
        host.add_line(mkp.call(t0, botZ), mkp.call(t0, topZ)) if t0 > info[:ft0] + 1.0.mm
        host.add_line(mkp.call(t1, botZ), mkp.call(t1, topZ)) if t1 < info[:ft1] - 1.0.mm
        faces = edge && edge.valid? ? edge.faces : []
        # 당길 면: 누른 면과 같은 방향(세로)이고, 잘라 낸 선 위쪽에 있는 면.
        # (같은 선에 붙은 가로 면을 잘못 집으면 벽이 위로 솟아 버린다)
        upper = faces.find do |f|
          next false unless f.valid?
          fnw = f.normal.transform(htr)
          next false unless fnw.z.abs < 0.1 && (fnw.x * n.x + fnw.y * n.y).abs > 0.95
          zs = f.vertices.map { |v| v.position.transform(htr).z.to_f }
          zs.min > botZ - 1.0.mm && zs.max > botZ + 1.0.mm
        end
        unless upper
          model.abort_operation
          DabinLintel.log("실패(당길 면 못 찾음): #{@note} | 선에 붙은 면 #{faces.size}개")
          UI.messagebox('윗면 분할에 실패했습니다. 다른 옆면을 클릭해 보세요.')
          return
        end
        width = (wn - fn).abs
        un = upper.normal.transform(htr)
        dir = (un.x * n.x + un.y * n.y) >= 0 ? width : -width
        up_z = upper.vertices.map { |v| v.position.transform(htr).z.to_f }
        # 당긴 면의 테두리 선은 당긴 뒤 평평한 면 위의 이음선이 되므로 정리 대상에 넣는다
        upper.edges.each { |e| before.delete(e.entityID) }
        upper.pushpull(dir)
        # 당겨 간 끝 면이 맞은편 벽면에 딱 겹치면(같은 객체 안) 속에 묻힌 면이므로 지운다
        if upper.valid?
          c = upper.bounds.center
          pl = upper.plane
          dup = host.grep(Sketchup::Face).find do |f|
            next false if f == upper || !f.valid?
            next false if (f.normal % upper.normal).abs < 0.999
            q = f.vertices.first.position
            next false if (pl[0] * q.x + pl[1] * q.y + pl[2] * q.z + pl[3]).abs > 0.01
            r = f.classify_point(c)
            r == Sketchup::Face::PointInside || r == Sketchup::Face::PointOnEdge || r == Sketchup::Face::PointOnVertex
          end
          upper.erase! if dup
        end
        # 이번에 새로 생긴 선 중에서만 이음선을 지운다. 원래 있던 선(벽을 나눠 둔 가로선 등)은 건드리지 않는다
        erased = DabinLintel.merge_coplanar(host, before)
        model.commit_operation
        # 정말 생겼는지 확인: 막힐 자리 한가운데를 위에서 내려다봐서 꼭대기 높이에 면이 있어야 한다
        mid = Geom::Point3d.new(n.x * (fn + wn) / 2.0 + t.x * (t0 + t1) / 2.0,
                                n.y * (fn + wn) / 2.0 + t.y * (t0 + t1) / 2.0, topZ + 50.0.mm)
        chk = model.raytest([mid, Geom::Vector3d.new(0, 0, -1)])
        made = !chk.nil? && (chk[0].z.to_f - topZ).abs < 2.0.mm
        unless made
          # 당기기로는 안 생겼다. 같은 자리에 인방 덩어리를 따로 만들어 넣는다
          model.start_operation('인방 막기 (덩어리)', true)
          einv = model.edit_transform.inverse
          g = model.active_entities.add_group
          g.name = '인방'
          bx = lambda { |nn, tt, zz| Geom::Point3d.new(n.x * nn + t.x * tt, n.y * nn + t.y * tt, zz).transform(einv) }
          base = [bx.call(fn, t0, botZ), bx.call(wn, t0, botZ), bx.call(wn, t1, botZ), bx.call(fn, t1, botZ)]
          bf = g.entities.add_face(base)
          bf.reverse! if bf.normal.z < 0
          bf.pushpull(topZ - botZ)
          g.material = info[:face].material if info[:face].valid? && info[:face].material
          model.commit_operation
        end
        new_edges = host.grep(Sketchup::Edge).count { |e| !had[e.entityID] }
        DabinLintel.log("막음: #{@note} | 당긴 면 높이 #{(up_z.min * 25.4).round}~#{(up_z.max * 25.4).round} 방향 #{dir >= 0 ? '+' : '-'} " \
                        "면 #{faces_before}→#{host.grep(Sketchup::Face).size} 새선 #{new_edges} 지운이음선 #{erased} | 확인 #{made ? '생김' : '안 생겨서 덩어리로 넣음'} (내려다본 높이 #{chk ? (chk[0].z.to_f * 25.4).round : '없음'}) 면방향·누른방향 #{(un.x * n.x + un.y * n.y).round(2)}")
        @quad = nil
        # 방금 누른 자리에서는 마우스를 조금 옮기기 전까지 미리보기를 다시 띄우지 않는다
        @hold = [x, y]
        # 그룹 안의 면을 밖에서 고쳤으므로 화면이 바로 따라오도록 범위와 화면을 새로 고친다
        par = host.respond_to?(:parent) ? host.parent : nil
        par.invalidate_bounds if par && par.respond_to?(:invalidate_bounds)
        view.invalidate
        view.refresh
        # 그래도 화면이 안 따라오는 경우가 있어서, 스페이스를 눌렀을 때처럼 도구를 한 번 바꿨다가 되돌린다
        @@hold = [x, y]
        UI.start_timer(0.05, false) do
          begin
            model.select_tool(nil)
            model.select_tool(DabinLintel::LintelTool.new)
            model.active_view.invalidate
          rescue StandardError
            nil
          end
        end
        Sketchup.status_text = '인방을 막았습니다. 계속 다른 면을 클릭할 수 있습니다.'
      rescue StandardError => e
        model.abort_operation
        DabinLintel.log("오류: #{e.class}: #{e.message} | #{@note}")
        UI.messagebox("막지 못했습니다.\n#{e.class}: #{e.message}")
      end
    end

    def onCancel(reason, view)
      @quad = nil
      view.invalidate
      view.model.select_tool(nil)
    end
  end

  # 개구부(벽두께 안쪽) 여러 곳에서 아래로 광선을 쏴, 처음 닿는 높이 중 가장 높은 값을 돌려준다.
  # 벽두께 안쪽만 훑으므로 벽 밖으로 나온 앞 몰딩·문선은 걸리지 않는다. 아무것도 없으면 nil
  def self.scan_top(model, n, t, fn, wn, t0, t1, topZ, faceMin, common = false, pad = nil)
    lo = [fn, wn].min; hi = [fn, wn].max
    w = hi - lo
    return nil if w < 10.0.mm || (t1 - t0) < 2.0.mm
    # 넣은 문이 있을 때는 먼저 벽 두께 안쪽만 훑는다. 벽 밖에 붙은 앞뒤 몰딩 판(천장 높이까지 올라간 것)을
    # 문 꼭대기로 잘못 잡으면, 벽이 그보다 높을 때 문틀 머리와 몰딩 꼭대기 사이가 비어 버린다
    if common && (t1 - t0) > 20.0.mm
      inner = scan_top(model, n, t, fn, wn, t0, t1, topZ, faceMin, false, -2.0.mm)
      return inner if inner && inner < topZ - 1.0.mm
    end
    # 문이 벽 두께 한쪽으로 치우쳐 있거나 벽보다 조금 튀어나와 있어도 찾도록, 벽 두께 앞뒤로 150씩 더 훑는다
    pad ||= 150.0.mm
    a0 = t0 - pad; a1 = t1 + pad
    mn = [20.0.mm, w * 0.1].min
    down = Geom::Vector3d.new(0, 0, -1)
    hits = []
    5.times do |a|
      nn = lo + mn + (w - mn * 2) * a / 4.0
      25.times do |b|
        tt = a0 + (a1 - a0) * b / 24.0
        pt = Geom::Point3d.new(n.x * nn + t.x * tt, n.y * nn + t.y * tt, topZ - 1.0.mm)
        hit = model.raytest([pt, down])
        next unless hit
        z = hit[0].z.to_f
        next if z <= faceMin + 1.0.mm
        hits << z
      end
    end
    return nil if hits.empty?
    # 꼭대기까지 올라간 것(천장까지 올린 앞 몰딩 등)은 막을 기준이 아니다
    real = hits.select { |z| z <= topZ - 20.0.mm }
    return topZ if real.empty?
    # 가장 높은 것 근처(30 이내)에서 가장 넓게 닿는 높이 = 문틀 몸통 윗면.
    # (문선처럼 몇 mm 더 솟은 얇은 부분은 무시, 낮은 턱·가구는 문보다 낮으므로 무시)
    zmax = real.max
    near = real.select { |z| z >= zmax - 30.0.mm }
    cnt = Hash.new(0)
    near.each { |z| cnt[(z * 25.4).round] += 1 }
    top = cnt.values.max
    key = cnt.select { |_k, v| v == top }.keys.min
    near.select { |z| (z * 25.4).round == key }.min
  rescue StandardError
    nil
  end

  # 문 그룹에서 문틀 머리(구조부 윗면)의 Z. 천장까지 올라간 얇은 앞 몰딩은 제외한다.
  def self.frame_head(g)
    ents = g.is_a?(Sketchup::ComponentInstance) ? g.definition.entities : g.entities
    cands = []
    gather = nil
    gather = lambda do |es, acc|
      es.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        bb = e.definition.bounds
        b = acc * e.transformation
        pts = (0..7).map { |i| bb.corner(i).transform(b) }
        zs = pts.map { |q| q.z.to_f }; ys = pts.map { |q| q.y.to_f }; xs = pts.map { |q| q.x.to_f }
        cands << { zmax: zs.max, zspan: zs.max - zs.min, yspan: ys.max - ys.min, xspan: xs.max - xs.min }
        gather.call((e.is_a?(Sketchup::ComponentInstance) ? e.definition.entities : e.entities), b)
      end
    end
    gather.call(ents, g.transformation)
    tall = cands.select { |h| h[:zspan] > 1500.0.mm && h[:xspan] > 300.0.mm }
    return nil if tall.empty?
    tall.max_by { |h| h[:yspan] }[:zmax]
  rescue StandardError
    nil
  end

  # 완전히 같은 위치에 겹친 면(채운 박스 옆면 = 기존 개구부 안쪽면)을 쌍으로 지워 두 덩어리를 합친다
  def self.remove_coincident(ents)
    return unless ents
    groups = {}
    ents.grep(Sketchup::Face).each do |f|
      next unless f.valid?
      key = f.vertices.map { |v| p = v.position; [(p.x * 1000).round, (p.y * 1000).round, (p.z * 1000).round] }.sort
      (groups[key] ||= []) << f
    end
    groups.each_value do |fs|
      next if fs.size < 2
      fs.each { |f| f.erase! if f.valid? }
    end
  end

  # 같은 평면끼리 맞닿아 생긴 경계선을 지워 한 면으로 합친다
  # 한 평면으로 이어진 면 사이의 이음선을 지운다. keep 에 든 선(원래 있던 선)은 지우지 않는다. 지운 개수를 돌려준다
  # 선 양쪽 면이 한 평면으로 이어져 있는지 (평평한 면 위에 그어진 선인지)
  def self.seam?(e)
    return false unless e.valid?
    fs = e.faces
    return false unless fs.size == 2
    n1 = fs[0].normal; n2 = fs[1].normal
    return false if n1.length.to_f < 1.0e-6 || n2.length.to_f < 1.0e-6
    return false if (n1 % n2).abs < 0.999
    pl = fs[0].plane
    v = fs[1].vertices.first.position
    (pl[0] * v.x + pl[1] * v.y + pl[2] * v.z + pl[3]).abs <= 0.01
  rescue StandardError
    false
  end

  def self.merge_coplanar(ents, keep = nil)
    return 0 unless ents
    total = 0
    5.times do
      to_erase = []
      ents.grep(Sketchup::Edge).each do |e|
        next unless e.valid?
        next if keep && keep[e.entityID]
        to_erase << e if seam?(e)
      end
      break if to_erase.empty?
      to_erase.each { |e| e.erase! if e.valid? }
      total += to_erase.size
    end
    total
  end

  # 하부벽 막기: 개구부 안쪽 옆면을 클릭하면 벽 아래 끝에서 입력한 높이까지를 맞은편 벽까지 당겨 막는다 (샤시 넣기 전 작업)
  # 상부벽 막기(top): 같은 방식으로, 벽 꼭대기에서 입력한 치수만큼 아래까지만 막는다
  class SillTool
    @@hold = nil

    def self.key(top = false)
      top ? 'top_h' : 'sill_h'
    end

    def self.height(top = false)
      base = top ? 300.0 : 900.0
      v = Sketchup.read_default('DabinLintel', key(top), base).to_f
      v >= 10.0 && v <= 5000.0 ? v : base
    end

    def initialize(top = false)
      @top = top
    end

    def hgt
      SillTool.height(@top)
    end

    def title
      @top ? '상부벽 막기' : '하부벽 막기'
    end

    def activate
      @quad = nil
      @hold = @@hold
      @@hold = nil
      show_vcb
    end

    def show_vcb
      Sketchup.vcb_label = '높이'
      Sketchup.vcb_value = hgt.round.to_s
      Sketchup.status_text = @hint || "#{title}: #{@top ? '벽 꼭대기에서 아래로' : '높이'} #{hgt.round} — 개구부 안쪽 옆면을 클릭하세요. 숫자를 치고 엔터를 누르면 높이가 바뀝니다."
    end

    def enableVCB?
      true
    end

    def onUserText(text, view)
      v = text.to_s.gsub(/[^0-9.]/, '').to_f
      if v >= 10.0 && v <= 5000.0
        Sketchup.write_default('DabinLintel', SillTool.key(@top), v)
      else
        UI.beep
      end
      @quad = nil
      show_vcb
      view.invalidate
    end

    def resume(view)
      show_vcb
      view.invalidate
    end

    def deactivate(view)
      @quad = nil
      view.invalidate
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 4, 4) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    # 커서 아래 개구부를 읽는다 (모델은 안 바꿈)
    def probe(view, x, y)
      model = view.model
      @hint = nil
      ph = view.pick_helper
      ph.do_pick(x, y)
      face = ph.picked_face
      return nil unless face
      htr = ph.transformation_at(0) || Geom::Transformation.new
      nw = face.normal.transform(htr)
      return nil if nw.z.abs > 0.5
      n = Geom::Vector3d.new(nw.x, nw.y, 0.0)
      return nil if n.length.to_f < 1.0e-6
      n.normalize!
      t = n.cross(Geom::Vector3d.new(0, 0, 1)); t.normalize!
      fvw = face.outer_loop.vertices.map { |v| v.position.transform(htr) }
      fn = fvw.map { |q| q.x * n.x + q.y * n.y }.inject(:+) / fvw.size.to_f
      tvals = fvw.map { |q| q.x * t.x + q.y * t.y }
      t0 = tvals.min; t1 = tvals.max
      ft0 = t0; ft1 = t1
      botZ = fvw.map { |q| q.z.to_f }.min          # 벽 아래 끝
      faceTop = fvw.map { |q| q.z.to_f }.max
      topZ = botZ + hgt.mm
      if topZ > faceTop - 1.0.mm
        @hint = "높이 #{hgt.round} 이 이 벽 면(#{((faceTop - botZ) * 25.4).round})보다 높습니다. 숫자를 치고 엔터로 높이를 낮춰 주세요."
        return nil
      end
      if @top
        # 상부벽: 벽 꼭대기에서 아래로 그 치수만큼
        topZ = faceTop
        botZ = faceTop - hgt.mm
      end
      # 맞은편 벽까지의 거리: 막을 높이 안의 여러 곳에서 재서 가장 가까운 값
      c = Geom.intersect_line_plane(view.pickray(x, y), [fvw[0], nw]) || view.inputpoint(x, y).position
      ct = c.x * t.x + c.y * t.y
      first = nil; ds = []
      [0.5, 0.15, 0.85].each do |k|
        zz = botZ + (topZ - botZ) * k
        [ct, (t0 + t1) / 2.0].each do |tt|
          tt = [[tt, t0 + 1.0.mm].max, t1 - 1.0.mm].min
          hh = model.raytest([Geom::Point3d.new(n.x * fn + t.x * tt, n.y * fn + t.y * tt, zz).offset(n, 1.0.mm), n])
          next unless hh
          first ||= hh
          d = (hh[0].x * n.x + hh[0].y * n.y) - fn
          ds << d if d > 10.0.mm
        end
      end
      if ds.empty?
        @hint = '맞은편에 벽이 없습니다. 맞은편 벽을 마주 보는 옆면에 올려 주세요.'
        return nil
      end
      wn = fn + ds.min
      # 벽의 넓은 면(가로 1200 초과)을 가리킨 경우: 맞은편 좁은 면(벽 두께 면)의 폭만큼만 당긴다
      if (t1 - t0) > 1200.0.mm
        ok = false
        opath = first[1] || []
        oface = opath.last
        if oface.is_a?(Sketchup::Face)
          otr = Geom::Transformation.new
          opath[0...-1].each { |e| otr *= e.transformation if e.respond_to?(:transformation) }
          on = oface.normal.transform(otr)
          if on.z.abs < 0.1 && (on.x * n.x + on.y * n.y).abs > 0.95
            ots = oface.outer_loop.vertices.map { |v| q = v.position.transform(otr); q.x * t.x + q.y * t.y }
            a = [t0, ots.min].max; b = [t1, ots.max].min
            if b - a > 1.0.mm && b - a <= 1200.0.mm
              t0 = a; t1 = b
              ok = true
            end
          end
        end
        unless ok
          @hint = '벽의 넓은 면입니다. 개구부 안쪽의 좁은 면(벽 두께 면)에 마우스를 올려 주세요.'
          return nil
        end
      end
      @note = "폭 #{((wn - fn).abs * 25.4).round} 두께 #{((t1 - t0) * 25.4).round} #{@top ? '벽위' : '벽아래'} #{((@top ? topZ : botZ) * 25.4).round} 높이 #{hgt.round}"
      mk = lambda { |nn, tt, zz| Geom::Point3d.new(n.x * nn + t.x * tt, n.y * nn + t.y * tt, zz) }
      quad = [mk.call(fn, t0, botZ), mk.call(wn, t0, botZ), mk.call(wn, t0, topZ), mk.call(fn, t0, topZ)]
      quad2 = [mk.call(fn, t1, botZ), mk.call(wn, t1, botZ), mk.call(wn, t1, topZ), mk.call(fn, t1, topZ)]
      { face: face, htr: htr, n: n, t: t, fn: fn, wn: wn, t0: t0, t1: t1, ft0: ft0, ft1: ft1,
        botZ: botZ, topZ: topZ, host: face.parent.entities, quad: quad, quad2: quad2 }
    end

    def onMouseMove(_flags, x, y, view)
      if @hold
        if (x - @hold[0]).abs < 12 && (y - @hold[1]).abs < 12
          @quad = nil
          view.invalidate
          return
        end
        @hold = nil
      end
      info = probe(view, x, y)
      @quad = info ? info[:quad] : nil
      @quad2 = info ? info[:quad2] : nil
      show_vcb
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      ((@quad || []) + (@quad2 || [])).each { |q| bb.add(q) }
      bb
    end

    def draw(view)
      return unless @quad && @quad2
      [@quad, @quad2].each do |q|
        view.drawing_color = Sketchup::Color.new(80, 140, 210, 110)
        view.draw(GL_QUADS, q)
        view.line_width = 2
        view.drawing_color = Sketchup::Color.new(30, 90, 180)
        view.draw(GL_LINE_LOOP, q)
      end
      ls = []
      @quad.each_with_index { |q, i| ls << q << @quad2[i] }
      view.draw(GL_LINES, ls)
    end

    def onLButtonDown(_flags, x, y, view)
      model = view.model
      info = probe(view, x, y)
      unless info
        UI.messagebox(@hint || '개구부의 안쪽 옆면(세로로 선 면)을 클릭하세요.')
        return
      end
      n = info[:n]; t = info[:t]; fn = info[:fn]; wn = info[:wn]
      t0 = info[:t0]; t1 = info[:t1]; botZ = info[:botZ]; topZ = info[:topZ]
      htr = info[:htr]; inv = htr.inverse; host = info[:host]
      top = @top
      cut = top ? botZ : topZ      # 면을 나누는 줄의 높이
      model.start_operation(title, true)
      begin
        # before = 막기 전부터 평평한 면 위에 그어져 있던 선. 이것만 남기고 새로 생긴 이음선은 지운다
        before = {}
        host.grep(Sketchup::Edge).each { |e| before[e.entityID] = true if DabinLintel.seam?(e) }
        mkp = lambda { |tt, zz| Geom::Point3d.new(n.x * fn + t.x * tt, n.y * fn + t.y * tt, zz).transform(inv) }
        edge = host.add_line(mkp.call(t0, cut), mkp.call(t1, cut))
        host.add_line(mkp.call(t0, botZ), mkp.call(t0, topZ)) if t0 > info[:ft0] + 1.0.mm
        host.add_line(mkp.call(t1, botZ), mkp.call(t1, topZ)) if t1 < info[:ft1] - 1.0.mm
        faces = edge && edge.valid? ? edge.faces : []
        # 당길 면: 누른 면과 같은 방향(세로)이고, 그은 선 아래쪽(상부벽이면 위쪽)에 있는 면
        lower = faces.find do |f|
          next false unless f.valid?
          fnw = f.normal.transform(htr)
          next false unless fnw.z.abs < 0.1 && (fnw.x * n.x + fnw.y * n.y).abs > 0.95
          zs = f.vertices.map { |v| v.position.transform(htr).z.to_f }
          top ? (zs.min > cut - 1.0.mm && zs.max > cut + 1.0.mm) : (zs.max < cut + 1.0.mm && zs.min < cut - 1.0.mm)
        end
        unless lower
          model.abort_operation
          DabinLintel.log("#{title} 실패(당길 면 못 찾음): #{@note} | 선에 붙은 면 #{faces.size}개")
          UI.messagebox('면을 나누지 못했습니다. 다른 옆면을 클릭해 보세요.')
          return
        end
        width = (wn - fn).abs
        un = lower.normal.transform(htr)
        lower.edges.each { |e| before.delete(e.entityID) }
        lower.pushpull((un.x * n.x + un.y * n.y) >= 0 ? width : -width)
        # 당겨 간 끝 면이 맞은편 벽면에 딱 겹치면(같은 객체 안) 속에 묻힌 면이므로 지운다
        if lower.valid?
          c = lower.bounds.center
          pl = lower.plane
          dup = host.grep(Sketchup::Face).find do |f|
            next false if f == lower || !f.valid?
            next false if (f.normal % lower.normal).abs < 0.999
            q = f.vertices.first.position
            next false if (pl[0] * q.x + pl[1] * q.y + pl[2] * q.z + pl[3]).abs > 0.01
            r = f.classify_point(c)
            r == Sketchup::Face::PointInside || r == Sketchup::Face::PointOnEdge || r == Sketchup::Face::PointOnVertex
          end
          lower.erase! if dup
        end
        erased = DabinLintel.merge_coplanar(host, before)
        model.commit_operation
        # 정말 생겼는지 확인: 막힌 자리 한가운데를 바로 위에서 내려다봐서(상부벽이면 아래에서 올려다봐서) 그 높이에 면이 있어야 한다
        mid = Geom::Point3d.new(n.x * (fn + wn) / 2.0 + t.x * (t0 + t1) / 2.0,
                                n.y * (fn + wn) / 2.0 + t.y * (t0 + t1) / 2.0, top ? cut - 5.0.mm : cut + 5.0.mm)
        chk = model.raytest([mid, Geom::Vector3d.new(0, 0, top ? 1 : -1)])
        made = !chk.nil? && (chk[0].z.to_f - cut).abs < 2.0.mm
        unless made
          model.start_operation("#{title} (덩어리)", true)
          einv = model.edit_transform.inverse
          g = model.active_entities.add_group
          g.name = top ? '상부벽' : '하부벽'
          bx = lambda { |nn, tt, zz| Geom::Point3d.new(n.x * nn + t.x * tt, n.y * nn + t.y * tt, zz).transform(einv) }
          bf = g.entities.add_face([bx.call(fn, t0, botZ), bx.call(wn, t0, botZ), bx.call(wn, t1, botZ), bx.call(fn, t1, botZ)])
          bf.reverse! if bf.normal.z < 0
          bf.pushpull(topZ - botZ)
          g.material = info[:face].material if info[:face].valid? && info[:face].material
          model.commit_operation
        end
        DabinLintel.log("#{title} 막음: #{@note} | 지운이음선 #{erased} | 확인 #{made ? '생김' : '안 생겨서 덩어리로 넣음'} (확인한 높이 #{chk ? (chk[0].z.to_f * 25.4).round : '없음'})")
        @quad = nil
        @hold = [x, y]
        par = host.respond_to?(:parent) ? host.parent : nil
        par.invalidate_bounds if par && par.respond_to?(:invalidate_bounds)
        view.invalidate
        view.refresh
        # 화면이 바로 안 따라오는 경우가 있어서 도구를 한 번 바꿨다가 되돌린다 (인방 막기와 같은 방식)
        @@hold = [x, y]
        UI.start_timer(0.05, false) do
          begin
            model.select_tool(nil)
            model.select_tool(DabinLintel::SillTool.new(top))
            model.active_view.invalidate
          rescue StandardError
            nil
          end
        end
      rescue StandardError => e
        model.abort_operation
        DabinLintel.log("#{title} 오류: #{e.class}: #{e.message} | #{@note}")
        UI.messagebox("막지 못했습니다.\n#{e.class}: #{e.message}")
      end
    end

    def onCancel(_reason, view)
      @quad = nil
      view.invalidate
      view.model.select_tool(nil)
    end
  end

  # 하부벽 막기 시작: 높이를 먼저 묻고(지난번 값이 들어 있음) 도구를 켠다
  def self.start_sill(top = false)
    r = UI.inputbox([top ? '치수 (벽 꼭대기에서 아래로, mm)' : '높이 (벽 아래 끝에서, mm)'], [SillTool.height(top).round],
                    top ? '상부벽 막기' : '하부벽 막기')
    return unless r
    v = r[0].to_f
    unless v >= 10.0 && v <= 5000.0
      UI.messagebox('치수는 10 ~ 5000 사이로 넣어 주세요.')
      return
    end
    Sketchup.write_default('DabinLintel', SillTool.key(top), v)
    Sketchup.active_model.select_tool(SillTool.new(top))
  end

  # 상부벽 막기 시작: 벽 꼭대기에서 얼마나 내려 막을지 묻고 도구를 켠다
  def self.start_top
    start_sill(true)
  end

  def self.start
    Sketchup.active_model.select_tool(LintelTool.new)
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('인방막기')
    menu.add_item('인방 막기') { DabinLintel.start }
    menu.add_item('상부벽 막기') { DabinLintel.start_top }
    menu.add_item('하부벽 막기') { DabinLintel.start_sill }
    menu.add_item('루비 다시 읽기') {
      begin
        load __FILE__
        UI.messagebox('인방막기: 다시 읽었습니다.')
      rescue Exception => e
        UI.messagebox("다시 읽기 오류: #{e.class}: #{e.message}")
      end
    }

    icon = File.join(File.dirname(__FILE__), 'icon.png')
    tb = UI::Toolbar.new('인방막기')
    cmd = UI::Command.new('인방 막기') { DabinLintel.start }
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '인방 막기'
    cmd.status_bar_text = '뚫린 인방(윗부분)의 안쪽 면을 클릭하면 반대쪽까지 채워 막습니다.'
    tb.add_item(cmd)
    icon3 = File.join(File.dirname(__FILE__), 'icon_top.png')
    cmd3 = UI::Command.new('상부벽 막기') { DabinLintel.start_top }
    if File.exist?(icon3)
      cmd3.small_icon = icon3
      cmd3.large_icon = icon3
    end
    cmd3.tooltip = '상부벽 막기'
    cmd3.status_bar_text = '치수를 넣고 개구부 안쪽 옆면을 클릭하면, 벽 꼭대기에서 그 치수만큼 아래까지만 맞은편 벽까지 막습니다.'
    tb.add_item(cmd3)
    icon2 = File.join(File.dirname(__FILE__), 'icon_sill.png')
    cmd2 = UI::Command.new('하부벽 막기') { DabinLintel.start_sill }
    if File.exist?(icon2)
      cmd2.small_icon = icon2
      cmd2.large_icon = icon2
    end
    cmd2.tooltip = '하부벽 막기'
    cmd2.status_bar_text = '높이를 넣고 개구부 안쪽 옆면을 클릭하면, 벽 아래 끝에서 그 높이까지 맞은편 벽까지 당겨 막습니다.'
    tb.add_item(cmd2)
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
