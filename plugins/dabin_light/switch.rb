# encoding: UTF-8
# 조명 켜기/끄기: 넣어 둔 조명이 켜진 것처럼 빛을 얹는다.
#   · 빛은 등기구와 한 묶음이다 — 켜면 등기구 소스가 "켜진 소스(등기구 + 빛)"로 바뀌고, 끄면 원래 소스로 돌아온다.
#     같은 등기구는 켜진 소스 하나를 같이 쓰므로 무겁지 않고, 등기구를 옮기면 빛도 그대로 같이 움직인다.
#     (라인조명 · 마그네틱처럼 묶음으로 된 등기구는 그 묶음 안에 빛을 넣는다)
#   · 빛의 모습: 등기구 둘레에 번지는 빛 + 등기구가 비추는 쪽(아래)으로 내려오다 사라지는 빛. 네모난 등기구도 빛은 둥글다.
#   · 화면 밝기 등 스케치업 설정은 건드리지 않는다. 간접등은 '간접등' 태그를 보였다 숨겼다 한다.
module DabinLight
  module Switch
    GLOW = '조명 빛'.freeze unless defined?(GLOW)
    LAMP = { 'warm' => [255, 214, 140], 'soft' => [255, 226, 165], 'neutral' => [255, 240, 205], 'cool' => [236, 244, 255] }.freeze unless defined?(LAMP)
    CONE = { 'wide' => 36.0, 'spot' => 17.0 }.freeze unless defined?(CONE)
    def self.spread_of(beam); beam == 'spot' ? 15.0 : 28.0; end      # 다운라이트 빛이 바닥 · 벽에 퍼지는 각도의 절반 (도)
    def self.shaft_of(beam); beam == 'spot' ? 9.0 : 18.0; end        # 눈에 보이는 빛 기둥이 벌어지는 각도의 절반 (도) — 퍼지는 각도보다 좁게
    COVE_TAG = '간접등' unless defined?(COVE_TAG)
    STEPS = 9 unless defined?(STEPS)                                              # 서서히 켜지는 단계 수
    LIB_KIND = { '멀티 매입등' => 'multi', '엣지등' => 'edge', '식탁등' => 'pend' }.freeze unless defined?(LIB_KIND)
    OTHER = %w[multi edge line rail pend].freeze unless defined?(OTHER)
    # 종류별: [둘레에 번지는 폭(mm), 아래로 내려오는 빛이 벌어지는 각도의 절반(도)]
    SPEC2 = { 'multi' => [110.0, 17.0], 'edge' => [260.0, 36.0], 'line' => [110.0, 34.0], 'rail' => [110.0, 34.0], 'pend' => [90.0, 32.0] }.freeze unless defined?(SPEC2)
    EMIT = /확산|렌즈(?!링)|조명빛|COB|LED|발광|불빛|glow|emit/i unless defined?(EMIT)     # 빛 나오는 면의 재질 이름
    def self.reach0; 2300.0 * MM; end                     # 바닥을 못 찾았을 때 쓰는 높이

    def self.on?
      m = Sketchup.active_model
      m.get_attribute(DICT, 'lit_on') == true || !legacy(m).empty?
    end

    # 예전 방식으로 모델 맨 바깥에 따로 만들어 둔 빛 묶음
    def self.legacy(model)
      model.entities.grep(Sketchup::Group).select { |g| g.valid? && g.get_attribute(DICT, 'glow') }
    end

    # 모델 안의 조명 → [[등기구, 종류]…]. 조명 넣기로 넣은 것은 표시(light)로, 소스 보관함에서 바로 넣은 것은 탭 이름으로 알아본다
    def self.lights(ents, tr, out)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        next if e.hidden? || (e.layer && !e.layer.visible?)
        next if e.get_attribute(DICT, 'glow')
        t = tr * e.transformation
        kind = e.get_attribute(DICT, 'light').to_s
        kind = e.definition.get_attribute(DICT, 'light').to_s if kind.empty?
        if kind.empty?
          src = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
          kind = LIB_KIND[src.split('/').first.to_s].to_s
        end
        if kind == 'down' || OTHER.include?(kind)
          out << [e, kind, t]
        elsif kind.empty? && !e.get_attribute(DICT, 'wall') && !e.definition.get_attribute(DICT, 'lit')
          lights(e.definition.entities, t, out)
        end
      end
      out
    end

    # 켜진 소스로 바뀌어 있는 등기구의 원래 소스
    def self.orig_def(model, e)
      d = e.definition
      nm = d.get_attribute(DICT, 'lit')
      return d unless nm
      model.definitions[nm.to_s] || (i = d.entities.grep(Sketchup::ComponentInstance).first) && i.definition || d
    end

    def self.setup(model, gg)
      gg.name = GLOW
      gg.set_attribute(DICT, 'glow', true)
      gg.set_attribute('DabinCove', 'glow', true)          # 제안서가 이 묶음을 마감재 · 물건으로 읽지 않게
      gg.layer = model.layers[GLOW] || model.layers.add(GLOW)
      gg.casts_shadows = false
      gg.receives_shadows = false
      gg
    end

    # 등기구(원래 소스 od)의 빛을 ents 에 그린다. 자리는 모두 등기구 소스 안의 자리 (원점 = 등기구 원점)
    def self.draw(model, ents, kind, od, temp, beam, hc, walls)
      b = od.bounds
      case kind
      when 'down'
        down(model, ents, [b.width, b.height].max / 2.0, beam, temp, hc, walls)
      when 'line', 'rail'
        chs = chains(runs(od.entities, Geom::Transformation.new))
        if chs.empty?
          other(model, ents, box(b, kind, temp).merge(hc: hc))
        else
          chs.each { |ch| path_glow(model, ents, { kind: kind, path: ch[:pts], closed: ch[:closed], hw: ch[:hw], zb: b.min.z.to_f, temp: temp, hc: hc }) }
        end
      else
        cl = emitters(od)
        if kind == 'pend'
          pend(model, ents, cl, b, temp, hc)
        else
          flats = cl.select { |c| c[:flat] }
          if flats.empty?
            other(model, ents, box(b, kind, temp).merge(hc: hc))
          else
            flats.each do |c|
              f = box_of(c[:min], c[:max], kind, temp).merge(hc: hc)
              f[:zb] = [f[:zb], b.min.z.to_f].min                 # 속으로 들어간 렌즈(매입등)는 등기구 아랫면 높이에서 빛이 번진다
              other(model, ents, f)
            end
          end
        end
      end
    end

    # 네모 상자(작은 쪽 · 큰 쪽 자리) → 위에서 본 가운데, 긴 쪽 · 짧은 쪽 방향과 반 길이, 아랫면 높이
    def self.box_of(mn, mx, kind, temp)
      hx = (mx[0] - mn[0]) / 2.0; hy = (mx[1] - mn[1]) / 2.0
      long_x = hx >= hy
      { kind: kind, temp: temp, c: [(mn[0] + mx[0]) / 2.0, (mn[1] + mx[1]) / 2.0], zb: mn[2], zt: mx[2],
        hl: [hx, hy].max, hs: [[hx, hy].min, 1.0 * MM].max, l: (long_x ? [1.0, 0.0] : [0.0, 1.0]), s: (long_x ? [0.0, 1.0] : [-1.0, 0.0]) }
    end

    def self.box(b, kind, temp)
      box_of([b.min.x.to_f, b.min.y.to_f, b.min.z.to_f], [b.max.x.to_f, b.max.y.to_f, b.max.z.to_f], kind, temp)
    end

    # 등기구 소스 안에서 빛 나오는 면(재질 이름으로 알아본다)을 서로 붙어 있는 것끼리 묶는다 → [{ min:, max:, flat: 아래를 보는 판인가 }…]. 소스마다 한 번만 센다
    def self.emitters(od)
      @emit ||= {}
      return @emit[od] if @emit[od]
      cl = []
      scan = lambda do |es, t, depth, inherit|
        faces = es.grep(Sketchup::Face).select { |f| m = f.material || f.back_material || inherit; m && m.display_name.to_s =~ EMIT }
        seen = {}
        faces.each do |f0|
          next if seen[f0]
          seen[f0] = true
          stack = [f0]
          mn = [1.0e9] * 3; mx = [-1.0e9] * 3; nz = 0.0; area = 0.0
          until stack.empty?
            f = stack.pop
            f.vertices.each do |v|
              q = v.position.transform(t)
              [q.x.to_f, q.y.to_f, q.z.to_f].each_with_index { |val, i| mn[i] = val if val < mn[i]; mx[i] = val if val > mx[i] }
            end
            a = f.area.to_f
            area += a; nz += f.normal.transform(t).z.to_f * a
            f.edges.each do |ed|
              ed.faces.each do |g|
                next if seen[g]
                m = g.material || g.back_material || inherit
                next unless m && m.display_name.to_s =~ EMIT
                seen[g] = true
                stack << g
              end
            end
          end
          cl << { min: mn, max: mx, flat: area > 0 && (nz / area).abs > 0.5 }
        end
        es.each do |x|
          next unless depth < 5 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && !x.get_attribute(DICT, 'glow')
          scan.call(x.definition.entities, t * x.transformation, depth + 1, x.material || inherit)
        end
      end
      scan.call(od.entities, Geom::Transformation.new, 0, nil)
      # 가까이 붙은 판끼리 하나로 (렌즈 10개 → 한 줄)
      near = lambda do |a, b, gap|
        (0..2).all? { |i| a[:min][i] - gap <= b[:max][i] && b[:min][i] - gap <= a[:max][i] }
      end
      loop do
        hit = nil
        cl.each_with_index do |a, i|
          cl.each_with_index do |b, j|
            next if j <= i || !a[:flat] || !b[:flat]          # 아래를 보는 판끼리만 합친다 (링은 링마다 따로 빛난다)
            ok = (a[:min][2] - b[:min][2]).abs < 30.0 * MM && near.call(a, b, 80.0 * MM)
            if ok
              hit = [i, j]
              break
            end
          end
          break if hit
        end
        break unless hit
        a = cl[hit[0]]; b = cl.delete_at(hit[1])
        (0..2).each { |i| a[:min][i] = [a[:min][i], b[:min][i]].min; a[:max][i] = [a[:max][i], b[:max][i]].max }
      end
      if DabinLight.respond_to?(:log) && od.respond_to?(:name)
        DabinLight.log("빛 나오는 면 묶음: #{od.name} → #{cl.size}개: " + cl.map { |c| "#{(0..2).map { |i| ((c[:max][i] - c[:min][i]) / MM).round }.join('x')} z#{(c[:min][2] / MM).round}~#{(c[:max][2] / MM).round} #{c[:flat] ? '판' : '둘레'}" }.first(20).join(' ; '))
      end
      @emit[od] = cl
    rescue StandardError => e
      DabinLight.log("빛 나오는 면 찾기 오류: #{e.class}: #{e.message}") if DabinLight.respond_to?(:log)
      []
    end

    # 둥근 빛 한 장: 가운데 c 에서 긴 쪽(l) · 짧은 쪽(s) 방향으로 놓인 캡슐 모양(정사각이면 원). l · s 는 길이 1 인 방향(공간 속 어느 쪽이든)
    def self.sprite(model, ents, c, l, s, hl, hs, margin, temp, tex = 'dot')
      at = lambda { |a, b| Geom::Point3d.new(c[0] + l[0] * a + s[0] * b, c[1] + l[1] * a + s[1] * b, c[2] + l[2] * a + s[2] * b) }
      r = hs + margin
      seg = hl - hs
      dm = mat(model, temp, tex)
      if seg < 1.0 * MM
        quad(ents, [at.call(-r, -r), at.call(r, -r), at.call(r, r), at.call(-r, r)], dm)
      else
        quad(ents, [at.call(-seg - r, -r), at.call(-seg, -r), at.call(-seg, r), at.call(-seg - r, r)], dm, [[0, 0], [0.5, 0], [0.5, 1], [0, 1]])
        quad(ents, [at.call(-seg, -r), at.call(seg, -r), at.call(seg, r), at.call(-seg, r)], dm, [[0.497, 0], [0.503, 0], [0.503, 1], [0.497, 1]])
        quad(ents, [at.call(seg, -r), at.call(seg + r, -r), at.call(seg + r, r), at.call(seg, r)], dm, [[0.5, 0], [1, 0], [1, 1], [0.5, 1]])
      end
    end

    # 위에서 본 캡슐 테두리 (긴 쪽으로 곧고 양 끝은 반원 · 정사각이면 원)
    def self.capsule(f, r, z, seg)
      c = f[:c]; l = f[:l]; s = f[:s]
      pt = lambda { |along, a| Geom::Point3d.new(c[0] + l[0] * (along + r * Math.cos(a)) + s[0] * r * Math.sin(a), c[1] + l[1] * (along + r * Math.cos(a)) + s[1] * r * Math.sin(a), z) }
      return (0...24).map { |i| pt.call(0.0, i * Math::PI / 12.0) } if seg < 1.0 * MM
      (0..12).map { |i| pt.call(seg, -Math::PI / 2.0 + i * Math::PI / 12.0) } + (0..12).map { |i| pt.call(-seg, Math::PI / 2.0 + i * Math::PI / 12.0) }
    end

    # 아래로 내려오며 벌어지다 사라지는 빛 (위 테두리 → 아래 테두리)
    def self.shaft(model, ents, top, bot, temp)
      cm = beam_mat(model, temp)
      n = top.size
      n.times do |i|
        j = (i + 1) % n
        [quad(ents, [bot[i], bot[j], top[j]], cm, [[0, 0.02], [1, 0.02], [1, 0.99]]),
         quad(ents, [bot[i], top[j], top[i]], cm, [[0, 0.02], [1, 0.99], [0, 0.99]])].compact.each do |fc|
          fc.edges.each { |e| e.soft = true; e.smooth = true }
        end
      end
    end

    # 등기구 아랫면에서 바닥(가구 윗면)까지 내려오며 벌어지는 빛 + 빛이 닿는 자리에 번지는 빛
    def self.beam_down(model, ents, f, ang)
      seg = f[:hl] - f[:hs]
      hc = f[:hc] || reach0
      rt = [f[:hs] * 0.6, 8.0 * MM].max
      rb = rt + hc * Math.tan(ang * Math::PI / 180.0)
      shaft(model, ents, capsule(f, rt, f[:zb] - 0.5 * MM, seg), capsule(f, rb, f[:zb] - hc + 2.0 * MM, seg), f[:temp])
      pr = (hc * Math.tan(ang * Math::PI / 180.0) * 0.8).clamp([60.0 * MM, hc * 0.3].max, 1300.0 * MM)      # 가까운 면에 닿으면 작게, 멀면 크게 번진다
      sprite(model, ents, [f[:c][0], f[:c][1], f[:zb] - hc + 1.5 * MM], [f[:l][0], f[:l][1], 0.0], [f[:s][0], f[:s][1], 0.0], f[:hl], f[:hs], pr, f[:temp], 'floor')
    end

    # 다운라이트: 등 둘레 천장에 번지는 둥근 빛 + 빛 나오는 자리의 밝은 면 + 바닥까지 내려오는 원뿔 빛
    #   + 빛이 닿는 바닥(가구 윗면)에 번지는 둥근 빛 + 가까운 벽에 닿아 번지는 빛. (원점 = 천장 면의 등 중심)
    #   walls = 가까운 벽들 [[벽이 방을 보는 방향 x, y, 등에서 벽까지 거리]…] (등기구 소스 안의 방향)
    def self.down(model, ents, fr, beam, temp, hc, walls)
      r0 = [fr * (beam == 'spot' ? 2.6 : 4.2), 110.0 * MM].max
      z0 = -1.0 * MM
      quad(ents, [[-r0, -r0], [r0, -r0], [r0, r0], [-r0, r0]].map { |x, y| Geom::Point3d.new(x, y, z0) }, mat(model, temp, 'dot'))
      rl = fr * (beam == 'spot' ? 0.45 : 0.72)
      zl = -2.5 * MM
      disc = ents.add_face((0...24).map { |i| a = i * Math::PI / 12.0; Geom::Point3d.new(rl * Math.cos(a), rl * Math.sin(a), zl) })
      if disc
        lm = lamp(model, temp)
        disc.material = lm
        disc.back_material = lm
        disc.edges.each { |e| e.hidden = true }
      end
      tan = Math.tan(spread_of(beam) * Math::PI / 180.0)
      rr = [hc * tan, (beam == 'spot' ? 700.0 : 1300.0) * MM].min      # 바닥에서 빛이 퍼진 반지름
      ring = lambda { |r, z| (0...48).map { |i| a = i * Math::PI / 24.0; Geom::Point3d.new(r * Math.cos(a), r * Math.sin(a), z) } }
      shaft(model, ents, ring.call(rl, zl - 0.5 * MM), ring.call(rl + hc * Math.tan(shaft_of(beam) * Math::PI / 180.0), -hc + 2.0 * MM), temp)
      # 바닥에 번지는 빛: 둥글게, 벽을 넘어가는 쪽은 벽에서 잘린다
      zf = -hc + 1.5 * MM
      rp = rr
      poly = (0...36).map { |i| a = i * Math::PI / 18.0; [rp * Math.cos(a), rp * Math.sin(a)] }
      walls.each { |nx, ny, d| poly = clip(poly, nx, ny, d - 1.5 * MM) }
      fm = mat(model, temp, 'floor')
      patch(ents, poly.map { |x, y| Geom::Point3d.new(x, y, zf) }, fm) { |q| [(q.x + rp) / (2.0 * rp), (q.y + rp) / (2.0 * rp)] } if poly.size >= 3
      # 가까운 벽에 닿아 번지는 빛 (벽마다 한 장 · 방 모서리를 넘어가지 않게 좌우를 자른다)
      return                                              # 벽에 번지는 빛은 뺐다 (어색해 보여서). 바닥 빛이 벽에서 잘리는 것만 남긴다
      walls.each_with_index do |(nx, ny, d), wi|
        next if d >= rr * 0.97 || d < 20.0 * MM
        ztop = -d / tan                                     # 빛이 벽에 처음 닿는 높이
        next if ztop - zf < 200.0 * MM
        wb = Math.sqrt(rr * rr - d * d) * 1.1               # 바닥에서의 반 폭
        tx = -ny; ty = nx
        cx = -nx * (d - 1.5 * MM); cy = -ny * (d - 1.5 * MM)
        sa = -wb; sb = wb
        walls.each_with_index do |(mx, my, md), wj|
          next if wj == wi
          k = tx * mx + ty * my
          next if k.abs < 1.0e-6
          q = (-md - (cx * mx + cy * my)) / k                # 이 벽을 따라가다 다른 벽과 만나는 자리
          k > 0 ? (sa = [sa, q].max) : (sb = [sb, q].min)
        end
        next if sb - sa < 20.0 * MM
        ua = (sa + wb) / (2.0 * wb); ub = (sb + wb) / (2.0 * wb)
        quad(ents, [Geom::Point3d.new(cx + tx * sa, cy + ty * sa, zf), Geom::Point3d.new(cx + tx * sb, cy + ty * sb, zf),
                    Geom::Point3d.new(cx + tx * sb, cy + ty * sb, ztop), Geom::Point3d.new(cx + tx * sa, cy + ty * sa, ztop)],
             mat(model, temp, "wall_#{beam}"), [[ua, 0], [ub, 0], [ub, 1], [ua, 1]])
      end
    end

    # 여러 각으로 된 면을 벽(방을 보는 방향 nx, ny · 거리 d) 안쪽만 남기고 자른다
    def self.clip(poly, nx, ny, d)
      out = []
      n = poly.size
      n.times do |i|
        a = poly[i]; b = poly[(i + 1) % n]
        da = a[0] * nx + a[1] * ny + d; db = b[0] * nx + b[1] * ny + d      # 0 이상이면 방 안
        out << a if da >= 0
        if (da >= 0) != (db >= 0)
          t = da / (da - db)
          out << [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
        end
      end
      out
    end

    # 여러 각으로 된 면 한 장에 무늬를 입힌다 (무늬 자리는 블록이 점마다 돌려준다)
    def self.patch(ents, pts, m)
      f = ents.add_face(pts)
      return unless f
      n = pts.size
      map = []
      [0, n / 3, 2 * n / 3].each { |i| uv = yield(pts[i]); map << pts[i] << Geom::Point3d.new(uv[0], uv[1], 0) }
      f.position_material(m, map, true)
      f.position_material(m, map, false)
      f.edges.each { |e| e.hidden = true }
      f
    rescue StandardError
      nil
    end

    # 천장에 붙은 등기구(멀티 매입등 · 엣지등 · 곧은 라인조명): 등기구 아랫면에 딱 붙어 둘레로 번지는 빛 + 아래로 내려오는 빛
    def self.other(model, ents, f)
      spread, ang = SPEC2[f[:kind]]
      w = f[:kind] == 'edge' ? (f[:hs] / MM * 0.9).clamp(150.0, 400.0) : spread          # 엣지등(면 조명)은 등기구가 클수록 넓게 번진다
      sprite(model, ents, [f[:c][0], f[:c][1], f[:zb] - 1.0 * MM], [f[:l][0], f[:l][1], 0.0], [f[:s][0], f[:s][1], 0.0], f[:hl], f[:hs], w * MM, f[:temp])
      beam_down(model, ents, f, ang)
    end

    # 펜던트(식탁등): 빛 나오는 부품(바 · 링)마다 그 부품에 딱 붙어 둘레로 번지는 빛 (시계 벽등의 불빛처럼) + 아래를 보는 부품은 아래로 내려오는 빛
    def self.pend(model, ents, cl, b, temp, hc)
      spread, ang = SPEC2['pend']
      if cl.empty?                                         # 빛 나오는 면을 못 찾은 소스: 등기구 아랫면에서 아래로 내려오는 빛만
        beam_down(model, ents, box(b, 'pend', temp).merge(hc: hc), ang)
        return
      end
      ax = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
      cl.each do |c|
        size = (0..2).map { |i| (c[:max][i] - c[:min][i]) / 2.0 }
        mid = (0..2).map { |i| (c[:min][i] + c[:max][i]) / 2.0 }
        if c[:flat]
          f = box_of(c[:min], c[:max], 'pend', temp).merge(hc: hc - (c[:min][2] - b.min.z.to_f))
          li = f[:l][0].abs > 0.5 ? 0 : 1                   # 바: 길이 방향과 위아래 방향으로 선 빛 (옆에서 보면 바 둘레가 환하다)
          sprite(model, ents, mid, ax[li], ax[2], size[li], [size[2], 10.0 * MM].max, spread * MM, temp)
          beam_down(model, ents, f, ang)
        else
          i0, i1 = (0..2).sort_by { |i| -size[i] }.first(2)
          if size[i1] > size[i0] * 0.8
            # 링: 링이 놓인 면 그대로, 링을 따라 빛나고 안팎으로 번지는 고리 모양 빛 (시계 벽등의 불빛처럼)
            h = (size[i0] + size[i1]) / 2.0 / 0.7             # 무늬에서 고리가 반지름의 70% 자리에 있다
            pt = lambda { |a, b2| Geom::Point3d.new(mid[0] + ax[i0][0] * a + ax[i1][0] * b2, mid[1] + ax[i0][1] * a + ax[i1][1] * b2, mid[2] + ax[i0][2] * a + ax[i1][2] * b2) }
            quad(ents, [pt.call(-h, -h), pt.call(h, -h), pt.call(h, h), pt.call(-h, h)], mat(model, temp, 'ring'))
          else
            sprite(model, ents, mid, ax[i0], ax[i1], size[i0], size[i1], (size[i1] * 0.45).clamp(60.0 * MM, 160.0 * MM), temp)
          end
        end
      end
    end

    def self.long_edges(ents, tr, depth, out)
      ents.each do |x|
        if x.is_a?(Sketchup::Edge)
          a = x.start.position.transform(tr); b = x.end.position.transform(tr)
          next if (a.z.to_f - b.z.to_f).abs > 0.5 * MM
          out << [a, b] if Math.hypot(b.x - a.x, b.y - a.y) > 100.0 * MM
        elsif depth < 4 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && !x.hidden?
          long_edges(x.definition.entities, tr * x.transformation, depth + 1, out)
        end
      end
      out
    end

    def self.runs(ents, tr)
      groups = []                                         # [각도, [[옆 자리, 시작, 끝]…]]
      long_edges(ents, tr, 0, []).each do |a, b|
        ang = Math.atan2(b.y - a.y, b.x - a.x) % Math::PI
        ang = 0.0 if ang > Math::PI - 0.02
        g = groups.find { |q| (q[0] - ang).abs < 0.035 }
        groups << (g = [ang, []]) unless g
        d = [Math.cos(g[0]), Math.sin(g[0])]
        t0 = a.x * d[0] + a.y * d[1]; t1 = b.x * d[0] + b.y * d[1]
        g[1] << [(-a.x * d[1] + a.y * d[0] - b.x * d[1] + b.y * d[0]) / 2.0, [t0, t1].min, [t0, t1].max]
      end
      out = []
      groups.each do |ang, items|
        d = Geom::Vector3d.new(Math.cos(ang), Math.sin(ang), 0); n = Geom::Vector3d.new(-Math.sin(ang), Math.cos(ang), 0)
        rows = [[]]
        items.sort_by { |q| q[0] }.each do |q|
          rows << [] if !rows.last.empty? && q[0] - rows.last.last[0] > 90.0 * MM          # 옆으로 90 넘게 떨어지면 다른 줄
          rows.last << q
        end
        rows.each do |row|
          next if row.empty?
          ps = row.map { |q| q[0] }
          pc = (ps.min + ps.max) / 2.0; hw = [(ps.max - ps.min) / 2.0, 10.0 * MM].max
          spans = []
          row.sort_by { |q| q[1] }.each do |_, t0, t1|
            if spans.empty? || t0 - spans.last[1] > 60.0 * MM
              spans << [t0, t1]
            else
              spans.last[1] = [spans.last[1], t1].max
            end
          end
          spans.each do |t0, t1|
            next if t1 - t0 < 150.0 * MM
            out << [Geom::Point3d.new(d.x * t0 + n.x * pc, d.y * t0 + n.y * pc, 0), Geom::Point3d.new(d.x * t1 + n.x * pc, d.y * t1 + n.y * pc, 0), d, n, hw]
          end
        end
      end
      out
    end

    def self.chains(rs)
      rs = rs.map { |a, b, d, _n, hw| [a, b, d, hw] }
      link = {}
      (0...rs.size).each do |i|
        (i + 1...rs.size).each do |j|
          di = rs[i][2]; dj = rs[j][2]
          next if (di.x * dj.x + di.y * dj.y).abs > 0.98            # 나란한 구간끼리는 잇지 않는다
          [0, 1].each do |e|
            [0, 1].each do |g|
              next if link[[i, e]] || link[[j, g]]
              p1 = rs[i][e]; p2 = rs[j][g]
              next if Math.hypot(p1.x - p2.x, p1.y - p2.y) > 150.0 * MM + rs[i][3] + rs[j][3]
              den = di.x * dj.y - di.y * dj.x
              t = ((p2.x - p1.x) * dj.y - (p2.y - p1.y) * dj.x) / den
              x = Geom::Point3d.new(p1.x + di.x * t, p1.y + di.y * t, 0)          # 두 구간의 가운데 선이 만나는 꼭짓점
              rs[i][e] = x; rs[j][g] = x
              link[[i, e]] = [j, g]; link[[j, g]] = [i, e]
            end
          end
        end
      end
      out = []
      seen = {}
      (0...rs.size).each do |i|
        next if seen[i]
        si = i; se = 0
        rs.size.times do                                   # 줄의 맨 처음 구간까지 거슬러 간다
          l = link[[si, se]]
          break unless l && l[0] != i
          si = l[0]; se = 1 - l[1]
        end
        pts = [rs[si][se]]; cur = si; ce = se; closed = false; hw = 0.0
        loop do
          seen[cur] = true
          hw = [hw, rs[cur][3]].max
          pts << rs[cur][1 - ce]
          l = link[[cur, 1 - ce]]
          break unless l
          if seen[l[0]]
            closed = true
            break
          end
          cur = l[0]; ce = l[1]
        end
        pts.pop if closed && pts.size > 3
        out << { pts: pts, closed: closed && pts.size >= 3, hw: hw }
      end
      out
    end

    def self.path_glow(model, ents, f)
      pts = f[:path]; n = pts.size; closed = f[:closed]
      segn = closed ? n : n - 1
      return if segn < 1
      spread, ang = SPEC2[f[:kind]]
      dirs = (0...segn).map { |i| a = pts[i]; b = pts[(i + 1) % n]; l = Math.hypot(b.x - a.x, b.y - a.y); [(b.x - a.x) / l, (b.y - a.y) / l, l] }
      minlen = dirs.map { |d| d[2] }.min
      before = lambda { |k| closed ? dirs[(k - 1) % segn] : (k.zero? ? nil : dirs[k - 1]) }
      after = lambda { |k| closed ? dirs[k % segn] : (k == n - 1 ? nil : dirs[k]) }
      # 꼭짓점 k 에서 구간 i 의 옆(side: 1 = 왼쪽 · -1 = 오른쪽)으로 dist 만큼 떨어진 자리. 꺾이는 곳 안쪽은 두 구간이 맞물리는 자리
      off = lambda do |k, side, dist, i, z|
        v = pts[k % n]; dp = before.call(k % n); dn = after.call(k % n); d = dirs[i]
        nx = -d[1] * side; ny = d[0] * side
        if dp && dn
          cr = dp[0] * dn[1] - dp[1] * dn[0]
          if cr * side > 1.0e-3 && dist < [dp[2], dn[2]].min * 0.9      # 안쪽: 맞물리는 자리 (번지는 폭이 구간 길이보다 크면 맞물리지 않고 그대로 겹친다)
            n1 = [-dp[1] * side, dp[0] * side]; n2 = [-dn[1] * side, dn[0] * side]
            kk = 1.0 + n1[0] * n2[0] + n1[1] * n2[1]
            if kk > 0.2
              nx = (n1[0] + n2[0]) / kk; ny = (n1[1] + n2[1]) / kk
            end
          end
        end
        Geom::Point3d.new(v.x + nx * dist, v.y + ny * dist, z)
      end
      # 꼭짓점을 중심으로 a0 에서 sweep 만큼 도는 부채꼴 자리들
      arc = lambda do |k, a0, sweep, r, z|
        st = [(sweep.abs / (Math::PI / 12.0)).ceil, 1].max
        v = pts[k]
        (0..st).map { |j| a = a0 + sweep * j / st; [Geom::Point3d.new(v.x + r * Math.cos(a), v.y + r * Math.sin(a), z), a] }
      end
      # 둥글게 돌아야 하는 자리: [꼭짓점, 시작 각, 도는 각]
      turns = []
      (0...n).each do |k|
        dp = before.call(k); dn = after.call(k)
        if dp && dn
          cr = dp[0] * dn[1] - dp[1] * dn[0]
          next if cr.abs < 1.0e-3
          side = cr > 0 ? -1 : 1                           # 바깥쪽
          a0 = Math.atan2(dp[0] * side, -dp[1] * side); a1 = Math.atan2(dn[0] * side, -dn[1] * side)
          sw = a1 - a0
          sw -= 2 * Math::PI while sw > Math::PI
          sw += 2 * Math::PI while sw < -Math::PI
          turns << [k, a0, sw]
        elsif dn                                           # 길의 시작 끝: 왼쪽에서 뒤를 돌아 오른쪽으로
          turns << [k, Math.atan2(dn[0], -dn[1]), Math::PI]
        elsif dp                                           # 길의 마지막 끝: 오른쪽에서 앞을 돌아 왼쪽으로
          turns << [k, Math.atan2(-dp[0], dp[1]), Math::PI]
        end
      end
      temp = f[:temp]
      # 길을 따라 양옆으로 번지는 빛 띠 (r = 번지는 폭 · zh = 높이 · dm = 무늬)
      band = lambda do |r, zh, dm|
        segn.times do |i|
          [1, -1].each do |side|
            quad(ents, [off.call(i, side, 0.0, i, zh), off.call(i + 1, side, 0.0, i, zh), off.call(i + 1, side, r, i, zh), off.call(i, side, r, i, zh)], dm,
                 [[0.497, 0.5], [0.503, 0.5], [0.503, 0.99], [0.497, 0.99]])
          end
        end
        turns.each do |k, a0, sw|
          ring = arc.call(k, a0, sw, r, zh)
          c = Geom::Point3d.new(pts[k].x, pts[k].y, zh)
          (0...ring.size - 1).each do |j|
            p1, a1 = ring[j]; p2, a2 = ring[j + 1]
            quad(ents, [c, p1, p2], dm, [[0.5, 0.5], [0.5 + 0.49 * Math.cos(a1), 0.5 + 0.49 * Math.sin(a1)], [0.5 + 0.49 * Math.cos(a2), 0.5 + 0.49 * Math.sin(a2)]])
          end
        end
      end
      # 1) 등기구 둘레에 번지는 빛
      band.call(f[:hw] + spread * MM, f[:zb] - 1.0 * MM, mat(model, temp, 'dot'))
      # 2) 아래로 내려오는 빛
      half = f[:hc] || reach0                              # 바닥(가구 윗면)까지
      rt = [f[:hw] * 0.6, 8.0 * MM].max
      rb = rt + half * Math.tan(ang * Math::PI / 180.0)
      zt = f[:zb] - 0.5 * MM; z2 = f[:zb] - half + 2.0 * MM
      cm = beam_mat(model, temp)
      sheet = lambda do |t0, t1, b1, b0|
        [quad(ents, [b0, b1, t1], cm, [[0, 0.02], [1, 0.02], [1, 0.99]]),
         quad(ents, [b0, t1, t0], cm, [[0, 0.02], [1, 0.99], [0, 0.99]])].compact.each do |fc|
          fc.edges.each { |e| e.soft = true; e.smooth = true }
        end
      end
      segn.times do |i|
        [1, -1].each do |side|
          sheet.call(off.call(i, side, rt, i, zt), off.call(i + 1, side, rt, i, zt), off.call(i + 1, side, rb, i, z2), off.call(i, side, rb, i, z2))
        end
      end
      turns.each do |k, a0, sw|
        top = arc.call(k, a0, sw, rt, zt); bot = arc.call(k, a0, sw, rb, z2)
        (0...top.size - 1).each { |j| sheet.call(top[j][0], top[j + 1][0], bot[j + 1][0], bot[j][0]) }
      end
      # 3) 빛이 닿는 바닥에 번지는 빛
      band.call((rb * 0.9).clamp(60.0 * MM, 1200.0 * MM), f[:zb] - half + 1.5 * MM, mat(model, temp, 'floor'))
    end

    def self.pend_note(e)
      @noted ||= {}
      d = e.definition
      return if @noted[d]
      @noted[d] = true
      rows = d.entities.select { |x| x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance) }.first(40).map do |x|
        b = x.bounds
        "#{x.definition.name.to_s[0, 24]}|#{x.name.to_s[0, 16]} #{(b.width / MM).round}x#{(b.height / MM).round}x#{(b.depth / MM).round} @#{(b.center.x / MM).round},#{(b.center.y / MM).round},#{(b.center.z / MM).round}"
      end
      bb = d.bounds
      loose = d.entities.grep(Sketchup::Face).size
      # 재질마다: 면 수 · 넓이 · 차지하는 자리 (어느 면이 빛 나오는 면인지 알아보려고)
      mats = Hash.new { |h, k| h[k] = [0, 0.0, Geom::BoundingBox.new, 0.0] }
      scan = lambda do |es, t, depth, inherit|
        es.each do |x|
          if x.is_a?(Sketchup::Face)
            nm = (x.material || x.back_material || inherit)
            r = mats[nm ? nm.display_name.to_s : '(없음)']
            r[0] += 1; r[1] += x.area.to_f
            x.vertices.each { |v| r[2].add(v.position.transform(t)) }
            r[3] += x.normal.transform(t).z.to_f * x.area.to_f
          elsif depth < 5 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance))
            scan.call(x.definition.entities, t * x.transformation, depth + 1, x.material || inherit)
          end
        end
      end
      scan.call(d.entities, Geom::Transformation.new, 0, e.material)
      ml = mats.sort_by { |_, r| -r[1] }.first(14).map do |nm, r|
        b = r[2]
        "#{nm[0, 22]} 면#{r[0]} #{(r[1] * 645.16 / 100.0).round}㎠ #{(b.width / MM).round}x#{(b.height / MM).round}x#{(b.depth / MM).round} z#{(b.min.z / MM).round}~#{(b.max.z / MM).round} 아래향#{r[1] > 0 ? (-r[3] / r[1]).round(2) : 0}"
      end
      DabinLight.log("조명 구성: #{d.name} [#{e.get_attribute(DICT, 'light') || d.get_attribute(DICT, 'light') || '보관함'}] 전체 #{(bb.width / MM).round}x#{(bb.height / MM).round}x#{(bb.depth / MM).round} (z #{(bb.min.z / MM).round}~#{(bb.max.z / MM).round}) · 낱면 #{loose} · 부품 #{rows.size}: #{rows.join(' ; ')} || 재질: #{ml.join(' ; ')}") if DabinLight.respond_to?(:log)
    rescue StandardError
      nil
    end

    def self.mat(model, temp, kind)
      nm = "빛_#{temp}_#{kind}"
      m = model.materials[nm] || model.materials.add(nm)
      f = File.join(File.dirname(__FILE__), 'glow', "#{temp}_#{kind == 'floor' ? 'dot' : kind}.png")
      m.texture = f if File.exist?(f)                     # 켤 때마다 다시 입힌다 (무늬 그림이 바뀌었으면 새 그림으로)
      m.color = [255, 214, 150] unless m.texture
      (@mats ||= {})[nm] = m
      m
    end

    def self.lamp(model, temp)
      nm = "빛_#{temp}_lamp"
      m = model.materials[nm] || model.materials.add(nm)
      m.color = LAMP[temp] || LAMP['warm']
      (@mats ||= {})[nm] = m
      m
    end

    def self.beam_mat(model, temp)
      mat(model, temp, 'beam')
    end

    def self.full(m)
      nm = m.name.to_s
      return 1.0 if nm.end_with?('_lamp')                 # 등의 빛 나오는 면은 그대로 밝게
      nm.end_with?('_floor') ? 0.27 : 0.84                # 전체적으로 조금 옅게 · 바닥에 번지는 빛은 더 옅게
    end

    def self.quad(ents, pts, m, uv = [[0, 0], [1, 0], [1, 1], [0, 1]])
      f = ents.add_face(pts)
      return unless f
      map = []
      pts.each_with_index { |p, i| map << p << Geom::Point3d.new(uv[i][0], uv[i][1], 0) }
      f.position_material(m, map, true)
      f.position_material(m, map, false)
      f.edges.each { |e| e.hidden = true }
      f
    rescue StandardError
      nil
    end

    def self.fade(model, from, to, step = 1, &done)
      a = from + (to - from) * step / STEPS.to_f
      model.start_operation('조명 밝기', true, false, true)
      (@mats || {}).each_value { |m| m.alpha = [[a * full(m), 0.01].max, 1.0].min if m.valid? }
      model.commit_operation
      model.active_view.invalidate
      if step >= STEPS
        done.call if done
      else
        UI.start_timer(0.035, false) { fade(model, from, to, step + 1, &done) }
      end
    end

    def self.cove(model, on)
      ly = model.layers[COVE_TAG]
      # 스위치로 하나씩 꺼 둔 간접등이 있으면 숨김을 푼다 (전체 켜기 · 끄기는 전부를 켜고 끈다)
      SwLink.coves(model).each { |g| g.hidden = false if g.hidden? } if defined?(SwLink) && SwLink.respond_to?(:coves)
      ly.visible = on if ly && ly.visible? != on
    end

    def self.own?(path)
      path.any? { |x| x.respond_to?(:get_attribute) && (x.get_attribute(DICT, 'light') || x.get_attribute(DICT, 'glow')) }
    end

    def self.shoot(model, from, dir)
      p = from
      6.times do
        hit = model.raytest([p, dir], true)
        return nil unless hit
        return hit unless own?(hit[1])
        p = hit[0].offset(dir, 2.0 * MM)
      end
      nil
    end

    def self.normal_of(path)
      f = path.last
      return nil unless f.is_a?(Sketchup::Face)
      tr = Geom::Transformation.new
      path[0...-1].each { |x| tr *= x.transformation if x.respond_to?(:transformation) }
      n = f.normal.transform(tr)
      n.length > 0 ? n.normalize : nil
    end

    # 이 등기구가 놓인 자리를 잰다 → [바닥(가구 윗면)까지 높이, 가까운 벽들]. 벽은 다운라이트만 잰다
    def self.probe(model, kind, od, t)
      b = od.bounds
      inv = t.inverse
      base = Geom::Point3d.new(b.center.x, b.center.y, kind == 'down' ? 0.0 : b.min.z).transform(t)
      hit = shoot(model, Geom::Point3d.new(base.x, base.y, base.z - 60.0 * MM), Z_AXIS.reverse)
      hc = hit ? base.z.to_f - hit[0].z.to_f : reach0
      hc = reach0 if hc < 150.0 * MM
      hc = (hc / (10.0 * MM)).round * 10.0 * MM
      walls = []
      if kind == 'down'
        eye = Geom::Point3d.new(base.x, base.y, base.z - 250.0 * MM)
        (0...12).each do |i|
          a = i * Math::PI / 6.0
          dir = Geom::Vector3d.new(Math.cos(a), Math.sin(a), 0)
          wh = shoot(model, eye, dir)
          next unless wh
          n = normal_of(wh[1])
          next unless n && n.z.abs < 0.2
          n = n.reverse if n.dot(dir) > 0
          next if n.dot(dir) > -0.5
          d = ((wh[0].x - eye.x) * n.x + (wh[0].y - eye.y) * n.y + (wh[0].z - eye.z) * n.z).abs      # 벽까지 곧은 거리
          next if d > 2000.0 * MM
          pl = wh[0].transform(inv); ql = wh[0].offset(n, 10.0 * MM).transform(inv)
          nx = ql.x - pl.x; ny = ql.y - pl.y; ln = Math.hypot(nx, ny)
          next if ln < 1.0e-9
          nx /= ln; ny /= ln
          next if walls.any? { |w| w[0] * nx + w[1] * ny > 0.95 && (w[2] - d).abs < 30.0 * MM }
          walls << [nx.round(3), ny.round(3), (d / (10.0 * MM)).round * 10.0 * MM]
        end
      end
      [hc, walls]
    rescue StandardError => e
      DabinLight.log("자리 재기 오류: #{e.class}: #{e.message}") if DabinLight.respond_to?(:log)
      [reach0, []]
    end

    # 켜진 소스: 원래 소스 하나 + 그 등기구의 빛. 원래 소스의 표시(조명 종류 · 타공 치수 등)는 그대로 옮겨 적는다
    def self.variant(model, od, kind, temp, beam, hc, walls)
      v = model.definitions.add("#{od.name} (켜짐 #{TEMPS[temp].to_s.split.first}#{kind == 'down' ? " #{BEAMS[beam]}" : ''})")
      v.entities.add_instance(od, Geom::Transformation.new)
      gg = setup(model, v.entities.add_group)
      begin
        draw(model, gg.entities, kind, od, temp, beam, hc, walls)
      rescue StandardError => e
        DabinLight.log("조명 켜기 오류(#{kind} · #{od.name}): #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}") if DabinLight.respond_to?(:log)
      end
      (od.attribute_dictionaries || []).each { |dd| dd.each_pair { |k, val| v.set_attribute(dd.name, k, val) } }
      v.set_attribute(DICT, 'lit', od.name)
      v.description = od.description.to_s
      v
    end

    # 모델 안의 조명을 모두 켠다 → 켠 개수
    def self.light_up(model)
      legacy(model).each(&:erase!)
      kindle(model, lights(model.entities, Geom::Transformation.new, []))
    end

    # 주어진 조명들([[등기구, 종류, 자리]…])만 켠다 → 켠 개수 (스위치의 구를 눌렀을 때도 이것을 쓴다)
    def self.kindle(model, list)
      vars = {}
      n = 0
      spots = list.map { |e, kind, t| e.is_a?(Sketchup::Group) ? probe(model, kind, e.definition, t) : probe(model, kind, orig_def(model, e), t) }      # 빛을 넣기 전에 자리부터 모두 잰다
      list.each_with_index do |(e, kind, _t), li|
        hc, walls = spots[li]
        temp = (e.get_attribute(DICT, 'temp') || e.definition.get_attribute(DICT, 'temp') || 'warm').to_s
        temp = 'warm' unless TEMPS.key?(temp)
        beam = e.get_attribute(DICT, 'beam', 'wide').to_s
        beam = 'wide' unless CONE.key?(beam)
        pend_note(e)
        if e.is_a?(Sketchup::Group)                        # 묶음으로 된 등기구(라인조명 · 마그네틱): 그 묶음 안에 빛을 넣는다
          unless e.entities.grep(Sketchup::Group).any? { |x| x.get_attribute(DICT, 'glow') }
            od = e.definition
            b = od.bounds
            gg = setup(model, e.entities.add_group)
            begin
              draw(model, gg.entities, kind, Struct.new(:bounds, :entities).new(b, od.entities), temp, beam, hc, walls)
            rescue StandardError => er
              DabinLight.log("조명 켜기 오류(#{kind}): #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}") if DabinLight.respond_to?(:log)
            end
          end
        else
          od = orig_def(model, e)
          key = [od, kind, temp, beam, hc.round(3), walls]
          vars[key] ||= variant(model, od, kind, temp, beam, hc, walls)
          e.definition = vars[key] unless e.definition == vars[key]
        end
        n += 1
      end
      n
    end

    # 그 등기구가 지금 켜져 있는가
    def self.lit?(e)
      if e.is_a?(Sketchup::Group)
        e.entities.grep(Sketchup::Group).any? { |x| x.valid? && x.get_attribute(DICT, 'glow') }
      else
        e.definition.get_attribute(DICT, 'lit') ? true : false
      end
    end

    # 주어진 조명들만 끈다: 등기구를 원래 소스로 되돌리고, 아무도 안 쓰게 된 켜진 소스는 지운다
    def self.douse(model, list)
      list.each do |e, _kind, _t|
        next unless e.valid?
        if e.is_a?(Sketchup::Group)
          e.entities.grep(Sketchup::Group).each { |g| g.erase! if g.valid? && g.get_attribute(DICT, 'glow') }
        else
          v = e.definition
          next unless v.get_attribute(DICT, 'lit')
          e.definition = orig_def(model, e)
          begin
            model.definitions.remove(v) if v.valid? && v.instances.empty?
          rescue StandardError
            nil
          end
        end
      end
    end

    # 빛 재질을 제 밝기로 (천천히 밝아지는 효과 없이 바로 켤 때)
    def self.solid
      (@mats || {}).each_value { |m| m.alpha = full(m) if m.valid? }
    end

    def self.busy?; @busy ? true : false; end

    # 켜 둔 빛을 모두 거둔다: 등기구를 원래 소스로 되돌리고, 켜진 소스는 지운다. 묶음 안에 넣은 빛도 지운다
    def self.lights_off(model)
      legacy(model).each(&:erase!)
      dead = []
      model.definitions.to_a.each do |v|
        nm = v.get_attribute(DICT, 'lit')
        next unless nm
        od = model.definitions[nm.to_s] || ((i = v.entities.grep(Sketchup::ComponentInstance).first) && i.definition)
        next unless od
        v.instances.each { |i| i.definition = od }
        dead << v
      end
      strip = lambda do |ents, depth|
        ents.grep(Sketchup::Group).each do |g|
          next unless g.valid?
          if g.get_attribute(DICT, 'glow')
            g.erase!
          elsif depth < 4
            strip.call(g.entities, depth + 1) if g.get_attribute(DICT, 'light') || depth < 2
          end
        end
      end
      strip.call(model.entities, 0)
      dead.each do |v|
        begin
          model.definitions.remove(v) if v.valid? && v.instances.empty?
        rescue StandardError
          nil
        end
      end
    end

    # (예전 방식의 지켜보기가 이 세션에 남아 있어도 오류가 나지 않게 남겨 둔 빈 자리)
    def self.changed(_model = nil); end
    def self.settle; end
    def self.resume(_model = nil); end

    # 넣어 둔 등기구(소스 보관함 것 포함)의 빛 나오는 판 재질 이름 끝에 Emissive 를 붙인다 → 엔스케이프가 스스로 빛나는 재질로 읽는다
    def self.emissive(model)
      seen = {}
      mats = {}
      walk = lambda do |es, depth|
        es.each do |x|
          if x.is_a?(Sketchup::Face)
            [x.material, x.back_material].each { |m| mats[m] = true if m }
          elsif (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && depth < 5 && !x.get_attribute(DICT, 'glow')
            mats[x.material] = true if x.material
            d = x.definition
            next if seen[d]
            seen[d] = true
            walk.call(d.entities, depth + 1)
          end
        end
      end
      lights(model.entities, Geom::Transformation.new, []).each do |e, _k, _t|
        mats[e.material] = true if e.material
        od = orig_def(model, e)
        next if seen[od]
        seen[od] = true
        walk.call(od.entities, 0)
      end
      mats.each_key do |m|
        nm = m.name.to_s
        next if nm.start_with?('빛_') || nm =~ /emissive/i || nm !~ /확산|렌즈(?!링)|조명빛|COB|LED|발광|전구/i
        begin
          m.name = "#{nm} Emissive" if model.materials["#{nm} Emissive"].nil?
        rescue StandardError
          nil
        end
      end
    rescue StandardError => e
      DabinLight.log("발광 재질 이름 오류: #{e.class}: #{e.message}") if DabinLight.respond_to?(:log)
    end

    def self.toggle
      model = Sketchup.active_model
      return if @busy
      emissive(model)
      if on?
        @busy = true
        @mats = {}
        model.materials.each { |m| @mats[m.name] = m if m.name.to_s.start_with?('빛_') }
        fade(model, 1.0, 0.0) do
          model.start_operation('조명 끄기', true, false, true)
          lights_off(model)
          @mats.each_value { |m| m.alpha = full(m) if m.valid? }
          cove(model, false)
          model.set_attribute(DICT, 'lit_on', false)
          model.commit_operation
          @busy = false
          Sketchup.status_text = '조명을 껐습니다.'
        end
      else
        # 예전 모양으로 넣어 둔 간접등(우물천장 것 포함)이 있으면 켜기 전에 지금 모양으로 맞춘다
        begin
          ::DabinCove::Upgrade.run(model) if defined?(::DabinCove::Upgrade)
        rescue StandardError
          nil
        end
        @mats = {}
        model.start_operation('조명 켜기', true)
        n = begin
          light_up(model)
        rescue StandardError => e
          model.abort_operation
          DabinLight.log("조명 켜기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}") if DabinLight.respond_to?(:log)
          UI.messagebox("조명을 켜지 못했습니다: #{e.message}")
          return
        end
        if n.zero?
          model.abort_operation
          cv = model.layers[COVE_TAG]
          if cv                                              # 조명은 없고 간접등만 있는 집: 간접등만 켜고 끈다
            model.start_operation('조명 켜기/끄기', true)
            cv.visible = !cv.visible?
            model.commit_operation
            Sketchup.status_text = cv.visible? ? '간접등을 켰습니다. 한 번 더 누르면 꺼집니다.' : '간접등을 껐습니다.'
          else
            Sketchup.status_text = '켤 조명이 없습니다. 조명 넣기로 조명을 먼저 넣어 주세요.'
          end
          return
        end
        @mats.each_value { |m| m.alpha = 0.01 }
        cove(model, true)
        model.set_attribute(DICT, 'lit_on', true)
        model.commit_operation
        @busy = true
        fade(model, 0.0, 1.0) { @busy = false; Sketchup.status_text = "조명 #{n}개를 켰습니다. 한 번 더 누르면 꺼집니다." }
      end
    end
  end
end
