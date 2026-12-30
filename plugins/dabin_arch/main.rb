# encoding: UTF-8
# 다빈 아치게이트: 위가 뚫린 개구부의 안쪽 옆면(벽 두께 면)에 마우스를 올리면 미리보기, 클릭하면
#   1) 아치 위 인방(벽)을 벽과 한 덩어리로 막고  2) 9mm 문선(앞뒤로 12mm 나옴)을 만든다.
#   모양: 반원 아치(폭의 절반이 R) / 코너 R 아치(위는 평평, 양쪽 모서리만 R)
require 'sketchup.rb'
require 'json'
load File.join(File.dirname(__FILE__), 'license.rb')

module DabinArch
  DICT = 'DabinArch'.freeze
  TRIM_DEFAULT = 9.0  # 문선 두께 기본값 (mm). 실제 두께는 설정창에서 바꾼 값(trim_t)을 쓴다
  OUT = 12.0          # 문선이 벽 앞뒤로 나오는 길이 (mm)
  SEG = 24            # 1/4 원을 나누는 수 (원 한 바퀴 96). 큰 아치도 각져 보이지 않게 촘촘히 나눈다

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.opts
    sh = Sketchup.read_default(DICT, 'shape', 'full').to_s
    h = Sketchup.read_default(DICT, 'h', 2100.0).to_f
    r = Sketchup.read_default(DICT, 'r', 300.0).to_f
    tw = Sketchup.read_default(DICT, 'trim', TRIM_DEFAULT).to_f
    { shape: %w[full corner].include?(sh) ? sh : 'full', h: [[h, 1000.0].max, 4000.0].min, r: [[r, 0.0].max, 3000.0].min,
      trim: [[tw, 3.0].max, 60.0].min }
  end

  # 문선 두께 (mm)
  def self.trim_t
    opts[:trim]
  end

  # 개구부 테두리 한 줄 (왼쪽 아래 → 위 → 오른쪽 아래). inset 만큼 안쪽으로 들인 선. 값은 모두 같은 단위
  def self.profile(lo, hi, floor, apex, r, inset = 0.0)
    a = lo + inset; b = hi - inset; top = apex - inset
    rr = [[r - inset, (b - a) / 2.0].min, 0.0].max
    pts = [[a, floor]]
    if rr < 0.02
      pts << [a, top] << [b, top]
    else
      (0..SEG).each { |i| an = Math::PI - Math::PI / 2.0 * i / SEG; pts << [a + rr + rr * Math.cos(an), top - rr + rr * Math.sin(an)] }
      (0..SEG).each { |i| an = Math::PI / 2.0 - Math::PI / 2.0 * i / SEG; pts << [b - rr + rr * Math.cos(an), top - rr + rr * Math.sin(an)] }
    end
    pts << [b, floor]
    out = []
    pts.each { |q| out << q if out.empty? || (out.last[0] - q[0]).abs > 1.0e-4 || (out.last[1] - q[1]).abs > 1.0e-4 }
    out
  end

  class Tool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @info = nil
      @hint = nil
      Panel.show(self)
      help
    end

    def deactivate(view)
      @info = nil
      @done = true
      # 설정창은 닫지 않는다 (스페이스로 선택 도구로 나가도 창은 그대로 — 창에서 값을 고르면 바로 다시 넣는 상태가 된다)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = @hint || '아치게이트: 위가 뚫린 개구부의 안쪽 옆면(벽 두께 면)에 마우스를 올리고 클릭하세요. 모양·높이는 설정창에서 정합니다.'
    end

    def changed
      @info = nil
      Sketchup.active_model.active_view.invalidate
    end

    def closed
      Sketchup.active_model.select_tool(nil) unless @done
    end

    def done?; @done ? true : false; end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 3, 3) : nil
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
      top_z = fvw.map { |q| q.z.to_f }.max
      face_min = fvw.map { |q| q.z.to_f }.min
      c = Geom.intersect_line_plane(view.pickray(x, y), [fvw[0], nw]) || view.inputpoint(x, y).position
      c = Geom::Point3d.new(c.x, c.y, top_z - 10.0.mm)
      hw = model.raytest([c.offset(n, 1.0.mm), n])
      return nil unless hw
      wn = hw[0].x * n.x + hw[0].y * n.y
      ft0 = t0; ft1 = t1
      if (t1 - t0) > 1200.0.mm          # 벽의 넓은 면을 가리킨 경우: 맞은편 좁은 면(벽 두께 면)의 폭만 쓴다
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
          @hint = '벽의 넓은 면입니다. 개구부 안쪽의 좁은 면(벽 두께 면)에 마우스를 올려 주세요.'
          return nil
        end
      end
      # 맞은편 벽까지의 거리는 꼭대기 한 곳만 보지 않고 높이·두께 방향 여러 곳에서 재서 가장 가까운 값을 쓴다
      # (맞은편 벽면에 턱이 있거나 위아래가 다르면 꼭대기에서 잰 폭이 더 넓게 나와 문선이 옆 벽을 파고든다)
      sgn = wn >= fn ? 1.0 : -1.0
      ds = []
      [0.0, 0.25, 0.5, 0.75].each do |hz|
        zz = top_z - 10.0.mm - (top_z - face_min - 20.0.mm) * hz
        [0.15, 0.5, 0.85].each do |ht|
          tt = t0 + (t1 - t0) * ht
          hh = model.raytest([Geom::Point3d.new(n.x * fn + t.x * tt, n.y * fn + t.y * tt, zz).offset(n, 1.0.mm), n])
          next unless hh
          d = ((hh[0].x * n.x + hh[0].y * n.y) - fn) * sgn
          ds << d if d > 300.0.mm
        end
      end
      @widths = ds.map { |d| (d * 25.4).round(1) }
      wn = fn + sgn * ds.min unless ds.empty?
      lo = [fn, wn].min; hi = [fn, wn].max
      w = hi - lo
      if w < 400.0.mm || w > 4000.0.mm
        @hint = "개구부 폭 #{(w * 25.4).round} 은 아치게이트를 만들 수 없는 크기입니다 (400 ~ 4000)."
        return nil
      end
      cx = (lo + hi) / 2.0; tm = (t0 + t1) / 2.0
      # 바닥: 개구부 한가운데를 위에서 내려다봐서 처음 닿는 높이 (바닥 슬래브·턱 윗면). 없으면 옆면의 아래 끝
      floor = face_min
      hit = model.raytest([Geom::Point3d.new(n.x * cx + t.x * tm, n.y * cx + t.y * tm, top_z - 1.0.mm), Geom::Vector3d.new(0, 0, -1)])
      if hit
        z = hit[0].z.to_f
        floor = z if z > face_min - 1.0.mm && z < top_z - 800.0.mm
      end
      o = DabinArch.opts
      apex = floor + (o[:h] + DabinArch.trim_t).mm
      note = nil
      if apex > top_z
        apex = top_z
        note = "벽이 낮아 꼭대기(#{((top_z - floor) * 25.4 - DabinArch.trim_t).round})까지만 만듭니다"
      end
      r = o[:shape] == 'full' ? w / 2.0 : [[o[:r].mm, w / 2.0].min, 0.0].max
      spring = apex - r
      if spring < floor + 100.0.mm
        @hint = "폭 #{(w * 25.4).round} 에 비해 높이가 낮아 아치가 안 들어갑니다. 설정창에서 높이를 올려 주세요."
        return nil
      end
      { face: face, htr: htr, host: face.parent.entities, n: n, t: t, fn: fn, wn: wn, lo: lo, hi: hi, t0: t0, t1: t1, ft0: ft0, ft1: ft1,
        top_z: top_z, floor: floor, apex: apex, r: r, spring: spring, shape: o[:shape], note: note, widths: @widths }
    end

    def onMouseMove(_flags, x, y, view)
      @info = probe(view, x, y)
      help
      Sketchup.status_text = "아치게이트: 폭 #{((@info[:hi] - @info[:lo]) * 25.4).round} · 통과 높이 #{((@info[:apex] - @info[:floor]) * 25.4 - DabinArch.trim_t).round}#{@info[:note] ? " (#{@info[:note]})" : ''} — 클릭하면 만듭니다." if @info
      view.invalidate
    end

    def pt(i, nn, tt, zz)
      Geom::Point3d.new(i[:n].x * nn + i[:t].x * tt, i[:n].y * nn + i[:t].y * tt, zz)
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @info
        i = @info
        [[i[:lo], i[:t0], i[:floor]], [i[:hi], i[:t1], i[:top_z]]].each { |q| bb.add(pt(i, *q)) }
      end
      bb
    end

    # 미리보기: 막힐 인방(파란 면) · 문선 바깥선과 안쪽선(앞·뒤) — 어느 쪽이 통로인지 보이게 안쪽선은 주황
    def draw(view)
      i = @info
      return unless i
      outer = DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r])
      inner = DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r], DabinArch.trim_t.mm)
      view.line_stipple = ''
      [i[:t0], i[:t1]].each do |tt|
        if i[:top_z] - i[:spring] > 1.0.mm
          up = outer[1..-2].map { |a, z| pt(i, a, tt, z) } + [pt(i, i[:hi], tt, i[:top_z]), pt(i, i[:lo], tt, i[:top_z])]
          view.drawing_color = Sketchup::Color.new(80, 140, 210, 90)
          mid = pt(i, (i[:lo] + i[:hi]) / 2.0, tt, i[:top_z])
          tri = []
          up.each_cons(2) { |a, b| tri << mid << a << b }       # 꼭대기 가운데에서 부채꼴로 칠한다 (오목한 모양이라 한 번에 못 칠함)
          view.draw(GL_TRIANGLES, tri)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(30, 90, 180)
          view.draw(GL_LINE_LOOP, up)
        end
        view.line_width = 3; view.drawing_color = Sketchup::Color.new(30, 90, 180)
        view.draw(GL_LINE_STRIP, outer.map { |a, z| pt(i, a, tt - (tt == i[:t0] ? OUT.mm : -OUT.mm), z) })
        view.line_width = 2; view.drawing_color = Sketchup::Color.new(230, 120, 20)
        view.draw(GL_LINE_STRIP, inner.map { |a, z| pt(i, a, tt - (tt == i[:t0] ? OUT.mm : -OUT.mm), z) })
      end
    rescue StandardError => e
      DabinArch.log("미리보기 오류: #{e.class}: #{e.message}")
    end

    def onLButtonDown(_flags, x, y, view)
      info = probe(view, x, y)
      unless info
        UI.messagebox(@hint || '위가 뚫린 개구부의 안쪽 옆면(세로로 선 면)을 클릭해 주세요.')
        return
      end
      how = Build.run(view.model, info)
      @info = nil
      Sketchup.status_text = how == :host ? '아치게이트를 만들었습니다 (인방은 벽과 한 덩어리).' : '아치게이트를 만들었습니다 (인방은 따로 된 덩어리로 넣었습니다).'
      view.invalidate
    rescue StandardError => e
      DabinArch.log("오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      UI.messagebox("아치게이트를 만들지 못했습니다.\n#{e.class}: #{e.message}")
    end

    def onCancel(_reason, view)
      @info = nil
      view.invalidate
      view.model.select_tool(nil)
    end
  end

  module Build
    def self.pt(i, nn, tt, zz)
      Geom::Point3d.new(i[:n].x * nn + i[:t].x * tt, i[:n].y * nn + i[:t].y * tt, zz)
    end

    def self.seam?(e)
      return false unless e.valid?
      fs = e.faces
      return false unless fs.size == 2
      n1 = fs[0].normal; n2 = fs[1].normal
      return false if (n1 % n2).abs < 0.999
      pl = fs[0].plane
      v = fs[1].vertices.first.position
      (pl[0] * v.x + pl[1] * v.y + pl[2] * v.z + pl[3]).abs <= 0.01
    rescue StandardError
      false
    end

    def self.merge(ents, keep)
      5.times do
        list = ents.grep(Sketchup::Edge).select { |e| e.valid? && !keep[e.entityID] && seam?(e) }
        break if list.empty?
        list.each { |e| e.erase! if e.valid? }
      end
    end

    def self.run(model, i)
      need = i[:top_z] - i[:spring] > 1.0.mm
      how = :host
      if need
        model.start_operation('아치게이트 인방', true)
        ok = begin
          fill_host(model, i)
        rescue StandardError => e
          DabinArch.log("벽과 합치기 오류: #{e.class}: #{e.message}")
          false
        end
        if ok
          model.commit_operation
        else
          model.abort_operation            # 벽과 한 덩어리로는 못 만들었다 → 같은 모양을 따로 된 덩어리로 넣는다
          how = :group
          model.start_operation('아치게이트 인방 (덩어리)', true)
          fill_group(model, i)
          model.commit_operation
        end
      end
      model.start_operation('아치게이트 문선', true)
      trim(model, i)
      model.commit_operation
      DabinArch.log("만듦: #{i[:shape]} 폭 #{((i[:hi] - i[:lo]) * 25.4).round} 벽두께 #{((i[:t1] - i[:t0]) * 25.4).round} 바닥 #{(i[:floor] * 25.4).round} 꼭대기 #{(i[:apex] * 25.4).round} R #{(i[:r] * 25.4).round} 벽위 #{(i[:top_z] * 25.4).round} | 인방 #{need ? how : '없음'} | 잰 폭들 #{(i[:widths] || []).uniq.inspect}")
      how
    end

    # 인방을 벽 자체에 만든다: (1) 아치가 시작하는 높이부터 꼭대기까지 옆면을 맞은편까지 당겨 네모로 막고
    # (2) 앞면에 아치 선을 그어 그 아래 조각을 벽 두께만큼 밀어 뚫는다. 끝나면 정말 그 모양이 됐는지 확인한다
    def self.fill_host(model, i)
      host = i[:host]; htr = i[:htr]; inv = htr.inverse
      n = i[:n]; t = i[:t]; fn = i[:fn]; wn = i[:wn]; t0 = i[:t0]; t1 = i[:t1]
      bot = i[:spring]; top = i[:top_z]
      # 개구부 위에 이미 인방이 있는지 (옆면 꼭대기 바로 위가 같은 벽으로 차 있는지). 있으면 막은 자리와 인방이 한 덩어리로 이어져 그 사이에 면이 남지 않는다
      pre = model.raytest([pt(i, (i[:lo] + i[:hi]) / 2.0, (t0 + t1) / 2.0, top - 5.0.mm), Geom::Vector3d.new(0, 0, 1)])
      lintel = !pre.nil? && (pre[0].z.to_f - top).abs < 2.0.mm && pre[1].last.respond_to?(:parent) && i[:face].valid? && pre[1].last.parent == i[:face].parent
      keep = {}
      had = {}
      host.grep(Sketchup::Edge).each do |e|
        had[e.entityID] = true
        keep[e.entityID] = true if seam?(e)
      end
      mkp = lambda { |tt, zz| pt(i, fn, tt, zz).transform(inv) }
      edge = host.add_line(mkp.call(t0, bot), mkp.call(t1, bot))
      host.add_line(mkp.call(t0, bot), mkp.call(t0, top)) if t0 > i[:ft0] + 1.0.mm
      host.add_line(mkp.call(t1, bot), mkp.call(t1, top)) if t1 < i[:ft1] - 1.0.mm
      faces = edge && edge.valid? ? edge.faces : []
      upper = faces.find do |f|
        next false unless f.valid?
        fnw = f.normal.transform(htr)
        next false unless fnw.z.abs < 0.1 && (fnw.x * n.x + fnw.y * n.y).abs > 0.95
        zs = f.vertices.map { |v| v.position.transform(htr).z.to_f }
        zs.min > bot - 1.0.mm && zs.max > bot + 1.0.mm
      end
      unless upper
        DabinArch.log("벽과 합치기 실패: 당길 면을 못 찾음 (선에 붙은 면 #{faces.size}개)")
        return false
      end
      width = (wn - fn).abs
      un = upper.normal.transform(htr)
      upper.edges.each { |e| keep.delete(e.entityID) }
      upper.pushpull((un.x * n.x + un.y * n.y) >= 0 ? width : -width)
      if upper.valid?                      # 당겨 간 끝 면이 맞은편 벽면에 겹치면 속에 묻힌 면이라 지운다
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
      merge(host, keep)
      cx = (i[:lo] + i[:hi]) / 2.0; tm = (t0 + t1) / 2.0
      up = Geom::Vector3d.new(0, 0, 1)
      if i[:r] > 1.0.mm                    # 아치 아래 조각을 뚫는다
        path = DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r])[1..-2]
        host.add_edges(path.map { |a, z| pt(i, a, t0, z).transform(inv) })
        probe = pt(i, cx, t0, (bot + i[:apex]) / 2.0).transform(inv)
        cand = host.grep(Sketchup::Face).select do |f|
          next false unless f.valid?
          fnw = f.normal.transform(htr)
          next false unless (fnw.x * t.x + fnw.y * t.y).abs > 0.99
          pl = f.plane
          next false if (pl[0] * probe.x + pl[1] * probe.y + pl[2] * probe.z + pl[3]).abs > 0.01
          f.classify_point(probe) == Sketchup::Face::PointInside
        end
        piece = cand.min_by(&:area)
        unless piece
          DabinArch.log("벽과 합치기 실패: 아치 아래 조각 면이 안 생김 (후보 #{cand.size})")
          return false
        end
        if piece.area > (i[:hi] - i[:lo]) * (i[:apex] - bot) * 1.02      # 아치 조각이 아니라 벽 전체 면이 잡혔다
          DabinArch.log('벽과 합치기 실패: 아치 선이 면을 나누지 못함')
          return false
        end
        pn = piece.normal.transform(htr)
        piece.pushpull((pn.x * t.x + pn.y * t.y) > 0 ? (t1 - t0) : -(t1 - t0))
        # 벽에 새로 생긴 아치 밑면: 둥근 면 위의 줄은 안 보이게 (가장자리 부드럽게)
        tl = t.transform(inv)
        host.grep(Sketchup::Edge).each do |e|
          next unless e.valid? && !had[e.entityID]
          fs = e.faces
          next unless fs.size == 2 && e.line[1].parallel?(tl)
          ang = fs[0].normal.angle_between(fs[1].normal)
          next if ang > 0.6 || ang < 1.0e-4
          e.soft = true; e.smooth = true
        end
      end
      # 확인: 개구부 한가운데에서 위로 쏴서 아치 꼭대기 높이에 닿아야 한다 (아래에 면이 남아 있으면 안 된다)
      # 한가운데는 아치 꼭대기의 모서리 선이라 광선이 빠져나갈 수 있다 → 가운데에서 조금 비킨 두 곳에서 쏜다
      z0 = [i[:floor] + 10.0.mm, bot - 10.0.mm].max
      prof = DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r])
      ok = true
      seen = []
      [-0.137, 0.211].each do |k|
        xx = cx + (i[:hi] - i[:lo]) * k
        want = nil
        prof.each_cons(2) { |a, b| want = a[1] + (b[1] - a[1]) * (xx - a[0]) / (b[0] - a[0]) if b[0] > a[0] && xx >= a[0] && xx <= b[0] }
        hit = model.raytest([pt(i, xx, tm, z0), up])
        seen << "#{hit ? (hit[0].z.to_f * 25.4).round(1) : '없음'}/#{want ? (want * 25.4).round(1) : '?'}"
        ok = false if hit.nil? || want.nil? || (hit[0].z.to_f - want).abs > 2.0.mm
      end
      DabinArch.log("벽과 합치기 확인: 아치 높이(잰 값/맞는 값) #{seen.join(' · ')} → #{ok ? '맞음' : '안 맞음'}")
      if ok && i[:apex] < top - 20.0.mm     # 그 위는 꼭대기까지 차 있어야 한다
        if lintel                           # 위에 인방이 이어져 있는 개구부: 아치 위에서 인방까지 사이에 남은 면이 없어야 한다
          hit2 = model.raytest([pt(i, cx, tm, i[:apex] + 5.0.mm), up])
          ok = hit2.nil? || hit2[0].z.to_f > top - 2.0.mm
        else
          hit2 = model.raytest([pt(i, cx, tm, top + 50.0.mm), Geom::Vector3d.new(0, 0, -1)])
          ok = !hit2.nil? && (hit2[0].z.to_f - top).abs < 2.0.mm
        end
        DabinArch.log("벽과 합치기 확인: 아치 위 #{lintel ? '(위에 인방 있음)' : '(위가 뚫린 개구부)'} → #{ok ? '차 있음' : '안 참'}")
      end
      par = host.respond_to?(:parent) ? host.parent : nil
      par.invalidate_bounds if ok && par && par.respond_to?(:invalidate_bounds)
      ok
    end

    def self.extrude(ents, i, pts2, tt, depth, einv)
      f = ents.add_face(pts2.map { |a, z| pt(i, a, tt, z).transform(einv) })
      nw = f.normal.transform(einv.inverse)
      f.pushpull((nw.x * i[:t].x + nw.y * i[:t].y) > 0 ? depth : -depth)
      f
    end

    # 벽과 합치지 못했을 때: 같은 모양의 인방을 따로 된 덩어리로
    def self.fill_group(model, i)
      einv = model.edit_transform.inverse
      g = model.active_entities.add_group
      path = i[:r] > 1.0.mm ? DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r])[1..-2] : [[i[:lo], i[:apex]], [i[:hi], i[:apex]]]
      pts = path + [[i[:hi], i[:top_z]], [i[:lo], i[:top_z]]]
      extrude(g.entities, i, pts, i[:t0], i[:t1] - i[:t0], einv)
      soften(g, i, einv)
      g.material = i[:face].material if i[:face].valid? && i[:face].material
      g.name = '아치게이트 인방'
      if DabinArch.wood?          # 목공으로 넣는 것은 목공 태그로
        g.set_attribute(DICT, 'kind', 'fill')
        g.layer = model.layers['목공'] || model.layers.add('목공')
      end
      g
    end

    # 둥근 면 위의 줄은 안 보이게 (가장자리 부드럽게)
    def self.soften(g, i, einv)
      tl = i[:t].transform(einv)
      g.entities.grep(Sketchup::Edge).each do |e|
        fs = e.faces
        next unless fs.size == 2 && e.line[1].parallel?(tl)
        next if fs[0].normal.angle_between(fs[1].normal) > 0.6
        e.soft = true; e.smooth = true
      end
    end

    # 문선: 두께는 설정값(기본 9), 벽 앞뒤로 12 씩 나온다. 옆 기둥 두 개와 아치가 한 덩어리
    def self.trim(model, i)
      einv = model.edit_transform.inverse
      g = model.active_entities.add_group
      outer = DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r])
      inner = DabinArch.profile(i[:lo], i[:hi], i[:floor], i[:apex], i[:r], DabinArch.trim_t.mm)
      extrude(g.entities, i, outer + inner.reverse, i[:t0] - OUT.mm, (i[:t1] - i[:t0]) + 2 * OUT.mm, einv)
      soften(g, i, einv)
      g.name = "아치게이트 문선 #{((i[:hi] - i[:lo]) * 25.4).round}×#{((i[:apex] - i[:floor]) * 25.4).round}"
      g.set_attribute(DICT, 'kind', 'trim')
      if DabinArch.wood?          # 목공으로 넣는 것은 표시를 남기고 목공 태그로
        g.set_attribute(DICT, 'wood', true)
        g.layer = model.layers['목공'] || model.layers.add('목공')
      end
      Wrap.attach(g)
      g
    end
  end

  # ---------------------------------------------------------------
  # 무늬 잇기: 문선에 무늬(질감) 있는 마감재를 칠하면, 둥근 면을 따라 무늬가 끊기지 않고 한 장처럼 이어지게 한다.
  # 문선 묶음이나 그 안의 면 색이 바뀔 때만 움직인다 (평소에는 아무 일도 하지 않는다).
  # ---------------------------------------------------------------
  module Wrap
    @obs ||= {}
    @q ||= {}
    @busy = false

    class GObs < Sketchup::EntityObserver
      def onChangeEntity(e)
        DabinArch::Wrap.queue(e)
      end
    end

    class EObs < Sketchup::EntitiesObserver
      def initialize(g)
        super()
        @g = g
      end

      def onElementModified(_ents, e)
        DabinArch::Wrap.queue(@g) if e.is_a?(Sketchup::Face)
      end
    end

    class AObs < Sketchup::AppObserver
      def onNewModel(model)
        DabinArch::Wrap.attach_all(model)
      end

      def onOpenModel(model)
        DabinArch::Wrap.attach_all(model)
      end
    end

    def self.trims(model)
      model.definitions.select(&:group?).flat_map(&:instances).select { |g| g.valid? && g.get_attribute(DICT, 'kind') == 'trim' }
    end

    def self.attach(g)
      return if @obs[g]
      go = GObs.new
      eo = EObs.new(g)
      g.add_observer(go)
      g.entities.add_observer(eo)
      @obs[g] = [go, eo]
    end

    def self.attach_all(model)
      return unless model
      @obs.delete_if { |g, _| !g.valid? }
      trims(model).each do |g|
        attach(g)
        queue(g, false)
      end
    rescue StandardError => e
      DabinArch.log("무늬 잇기 준비 오류: #{e.class}: #{e.message}")
    end

    def self.queue(g, merge = true)
      return if @busy
      return unless g.is_a?(Sketchup::Group) && g.valid?
      @q[g] = merge unless @q.key?(g)
      @timer ||= UI.start_timer(0.15, false) do
        @timer = nil
        flush
      end
    end

    def self.flush
      q = @q
      @q = {}
      q.each { |g, merge| apply(g, merge) if g.valid? }
    end

    # 옆면(둘레를 따라 도는 면)들을 이어진 순서대로: [면, 들어오는 쪽 점, 둘레 방향, 거기까지의 둘레 길이]
    def self.chain(side, tl)
      set = {}
      side.each { |f| set[f] = true }
      rungs = lambda { |f| f.edges.select { |e| e.line[1].parallel?(tl) } }
      cur = side.min_by { |f| f.bounds.center.z.to_f }
      rs = rungs.call(cur)
      return nil unless rs.size == 2
      r_in = rs[0]
      s = 0.0
      seen = {}
      out = []
      while cur && !seen[cur]
        rs = rungs.call(cur)
        return nil unless rs.size == 2
        r_out = rs.find { |e| e != r_in }
        return nil unless r_out
        pin = r_in.start.position
        v = r_out.start.position - pin
        k = v % tl
        v = Geom::Vector3d.new(v.x - tl.x * k, v.y - tl.y * k, v.z - tl.z * k)
        len = v.length.to_f
        return nil if len < 1.0e-4
        v.normalize!
        out << [cur, pin, v, s]
        seen[cur] = true
        s += len
        nxt = r_out.faces.find { |x| x != cur && set[x] }
        r_in = r_out
        cur = nxt
      end
      out
    end

    def self.plan(g)
      faces = g.entities.grep(Sketchup::Face)
      return [] if faces.size < 6
      gm = g.material
      wm = g.get_attribute(DICT, 'wm')
      tl = faces.max_by(&:area).normal
      side = faces.select { |f| (f.normal % tl).abs < 0.02 }
      ch = chain(side, tl)
      return [] unless ch
      out = []
      ch.each do |f, pin, d, s0|
        fm = f.material
        auto = fm.nil? || (wm && fm.name == wm)      # 비어 있거나 내가 넣어 둔 면 → 묶음에 칠한 것을 따른다
        target = auto ? gm : fm
        tex = target && target.texture
        if tex.nil?
          out << [f, nil, nil, nil] if fm && auto
          next
        end
        tw = tex.width.to_f
        th = tex.height.to_f
        next if tw <= 0.0 || th <= 0.0
        key = "#{target.name}|#{tw.round(3)}|#{th.round(3)}"
        next if fm == target && f.get_attribute(DICT, 'wk') == key
        vs = f.outer_loop.vertices.map(&:position)
        next if vs.size < 3
        pts = []
        vs.first(3).each do |p|
          w = p - pin
          tc = p.x * tl.x + p.y * tl.y + p.z * tl.z
          pts << p << Geom::Point3d.new(tc / tw, (s0 + (w % d)) / th, 0)
        end
        out << [f, target, pts, key]
      end
      out
    end

    def self.apply(g, merge)
      pl = plan(g)
      gm = g.material
      want = gm && gm.texture ? gm.name : nil
      return if pl.empty? && g.get_attribute(DICT, 'wm') == want
      model = g.model
      @busy = true
      model.start_operation('아치게이트 무늬 잇기', true, false, merge ? true : false)
      pl.each do |f, target, pts, key|
        next unless f.valid?
        if target
          f.position_material(target, pts, true)
          f.set_attribute(DICT, 'wk', key)
        else
          f.material = nil
          f.delete_attribute(DICT, 'wk')
        end
      end
      want ? g.set_attribute(DICT, 'wm', want) : g.delete_attribute(DICT, 'wm')
      model.commit_operation
    rescue StandardError => e
      begin
        model.abort_operation if model
      rescue StandardError
        nil
      end
      DabinArch.log("무늬 잇기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
    ensure
      @busy = false
    end

    def self.boot
      unless @app
        @app = AObs.new
        Sketchup.add_observer(@app)
      end
      UI.start_timer(1.0, false) { attach_all(Sketchup.active_model) }
    end
  end

  module Panel
    def self.close
      d = @dlg
      @dlg = nil
      d.close if d && d.visible?
    rescue StandardError
      nil
    end

    # 창에서 값을 바꿨을 때: 넣는 중이면 미리보기만 새로, 스페이스로 나가 있었으면 바로 다시 넣는 상태로
    def self.touch
      t = @tool
      if t && !t.done?
        t.changed
      else
        Sketchup.active_model.select_tool(Tool.new)
      end
    rescue StandardError
      nil
    end

    def self.show(tool)
      @tool = tool
      return if @dlg && @dlg.visible?          # 이미 떠 있으면 그대로 쓴다 (닫았다 다시 띄우면 깜빡인다)
      close
      @dlg = UI::HtmlDialog.new(dialog_title: '아치게이트', preferences_key: 'DabinArch1', width: 380, height: 520, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('change') do |_ctx, json|
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'shape', v['shape'].to_s) if %w[full corner].include?(v['shape'].to_s)
        Sketchup.write_default(DICT, 'h', v['h'].to_f) if v['h'].to_f >= 1000.0 && v['h'].to_f <= 4000.0
        Sketchup.write_default(DICT, 'r', v['r'].to_f) if v['r'].to_f >= 0.0 && v['r'].to_f <= 3000.0
        Sketchup.write_default(DICT, 'trim', v['trim'].to_f) if v['trim'].to_f >= 3.0 && v['trim'].to_f <= 60.0
        touch
      end
      dlg.set_html(html)
      dlg.set_on_closed do
        if @dlg == dlg
          @dlg = nil
          t = @tool
          t.closed if t
        end
      end
      dlg.show
    end

    def self.html
      o = DabinArch.opts
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{font-family:'Malgun Gothic',sans-serif;font-size:13px;margin:0;background:#f3f5f8;color:#222;user-select:none}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.box{margin:10px;padding:10px 12px;background:#fff;border:1px solid #dde2ea;border-radius:8px}
.line{display:flex;align-items:center;gap:8px;margin-bottom:10px}.line:last-child{margin-bottom:0}.line b{min-width:62px}
button{font-family:inherit;font-size:13px;padding:6px 12px;border:1px solid #c3cad6;border-radius:16px;background:#fff;cursor:pointer}
button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
input{width:80px;padding:5px 6px;font-size:14px;border:1px solid #c3cad6;border-radius:6px;text-align:right}
.tip{color:#6a7482;font-size:12px;line-height:1.6}
</style></head><body>
<div class="head">아치게이트</div>
<div class="box" style="text-align:center"><svg id="pic" width="330" height="170" viewBox="0 0 330 170"></svg></div>
<div class="box">
  <div class="line"><b>모양</b><button id="s_full" onclick="pick('full')">반원 아치</button><button id="s_corner" onclick="pick('corner')">코너 R 아치</button></div>
  <div class="line"><b>통과 높이</b><input type="number" id="h" step="50"> mm</div>
  <div class="line" id="rrow"><b>코너 R</b><input type="number" id="r" step="10"> mm</div>
  <div class="line"><b>문선 두께</b><input type="number" id="tw" step="1"> mm</div>
</div>
<div class="box tip">위가 뚫린 개구부의 <b>안쪽 옆면</b>에 마우스를 올리면 미리보기가 뜨고, 클릭하면 만들어집니다.<br>문선은 벽 앞뒤로 12 씩 나옴 · 위 인방은 자동으로 막힙니다. 폭은 개구부 폭 그대로입니다.</div>
<script>
var S=#{{ shape: o[:shape], h: o[:h], r: o[:r], trim: o[:trim] }.to_json};
function el(i){return document.getElementById(i);}
function send(){sketchup.change(JSON.stringify(S));}
function pick(s){S.shape=s;draw();send();}
function draw(){el('s_full').className=S.shape=='full'?'on':'';el('s_corner').className=S.shape=='corner'?'on':'';el('rrow').style.display=S.shape=='corner'?'flex':'none';
  var W=900,H=S.h+S.trim,k=Math.min(150/H,200/W),x0=165-W*k/2,by=160,r=S.shape=='full'?W/2:Math.min(S.r,W/2);
  function path(ins){var a=x0+ins*k,b=x0+(W-ins)*k,top=by-(H-ins)*k,rr=Math.max(r-ins,0)*k;
    return 'M'+a+' '+by+' L'+a+' '+(top+rr)+(rr>0.5?' A'+rr+' '+rr+' 0 0 1 '+(a+rr)+' '+top:'')+' L'+(b-rr)+' '+top+(rr>0.5?' A'+rr+' '+rr+' 0 0 1 '+b+' '+(top+rr):'')+' L'+b+' '+by;}
  var o='<rect x="20" y="6" width="290" height="'+(by-6)+'" fill="#e6e8ec" stroke="#9aa3b0"/>';
  o+='<path d="'+path(0)+' Z" fill="#fff" stroke="none"/>';
  o+='<path d="'+path(0)+'" fill="none" stroke="#8a6a3c" stroke-width="'+Math.max(S.trim*k*2,3)+'"/>';
  o+='<path d="'+path(0)+'" fill="none" stroke="#3a3f47" stroke-width="1"/>';
  o+='<line x1="20" y1="'+by+'" x2="310" y2="'+by+'" stroke="#3a3f47" stroke-width="1.5"/>';
  o+='<text x="165" y="'+(by-H*k/2)+'" font-size="12" font-weight="bold" fill="#1f64d6" text-anchor="middle">높이 '+Math.round(S.h)+'</text>';
  if(S.shape=='corner')o+='<text x="'+(x0+W*k+8)+'" y="'+(by-H*k+14)+'" font-size="11" fill="#b4541a">R '+Math.round(r)+'</text>';
  el('pic').innerHTML=o;}
el('h').value=S.h;el('r').value=S.r;el('tw').value=S.trim;
el('tw').onchange=function(){var v=parseFloat(el('tw').value);if(v>=3&&v<=60){S.trim=v;draw();send();}else el('tw').value=S.trim;};
el('h').onchange=function(){var v=parseFloat(el('h').value);if(v>=1000&&v<=4000){S.h=v;draw();send();}else el('h').value=S.h;};
el('r').onchange=function(){var v=parseFloat(el('r').value);if(v>=0&&v<=3000){S.r=v;draw();send();}else el('r').value=S.r;};
draw();
</script></body></html>
      HTML
    end
  end

  # 목공 루비의 [아치게이트] 버튼으로 연 것인가: 그렇게 넣은 아치게이트에는 표시를 해 둔다 → 제안서의 목공 쪽에 나온다.
  #   아치게이트 버튼으로 직접 넣은 것은 표시하지 않는다 (제안서에 예전처럼 나온다)
  def self.wood?
    @wood ? true : false
  end

  def self.start_wood
    @wood_next = true
    start
  end

  def self.start
    @wood = @wood_next ? true : false
    @wood_next = false
    return unless License.require_license
    Sketchup.active_model.select_tool(Tool.new)
  end

  Wrap.boot

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    dir = File.dirname(__FILE__)
    menu = UI.menu('Extensions').add_submenu('아치게이트')
    tb = UI::Toolbar.new('아치게이트')
    cmd = UI::Command.new('아치게이트') { DabinArch.start }
    icon = File.join(dir, 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '아치게이트'
    cmd.status_bar_text = '위가 뚫린 개구부의 안쪽 옆면을 클릭하면 아치게이트 문선을 만들고 위 인방을 막습니다.'
    menu.add_item(cmd)
    menu.add_item('라이선스 등록') { DabinArch::License.show_dialog }
    tb.add_item(cmd)
    # 처음 설치한 컴퓨터에서는 도구모음을 띄우고, 그다음부터는 지난번 상태를 되살린다
    tb.get_last_state == TB_NEVER_SHOWN ? tb.show : tb.restore
  end
end
