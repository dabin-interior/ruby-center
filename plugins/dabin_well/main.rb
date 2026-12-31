# encoding: UTF-8
# 다빈 우물천장: 설정창에서 마감·종류·치수를 고른 뒤 천장에 마우스를 올리면
# 등박스 미리보기가 나오고, 클릭하면 그 자리의 천장을 위로 파서 등박스를 만든다.
#   마감  : 도배(테두리 몰딩 없음) / 필름(테두리 몰딩이 천장면에서 조금 내려옴)
#   종류  : 일반 / 간접등(턱 위로 간접등이 들어갈 자리가 옆으로 파임)
#   방향키: ↑ 세로 늘리기  ↓ 세로 줄이기  ← 가로 늘리기  → 가로 줄이기 (50mm씩)
require 'sketchup.rb'
require 'base64'

module DabinWell
  DICT = 'DabinWell' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 쏘아 보기: 도면 그림(이미지)은 건너뛰고, 그룹을 열어 둔 상태면 그 그룹 안의 것만 맞춘다
  # (열어 둔 그룹 밖의 것은 화면에서 숨겨져 있어도 맞기 때문에 걸러야 한다)
  def self.ray(model, org, dir)
    ap = model.active_path || []
    o = org
    40.times do
      r = model.raytest([o, dir])
      return nil unless r
      path = r[1] || []
      bad = path.any? { |e| e.is_a?(Sketchup::Image) }
      bad ||= !ap.empty? && path[0, ap.size] != ap
      return r unless bad
      o = r[0].offset(dir, 0.5 * MM)
    end
    nil
  end

  # 설정 항목: [이름, 기본값, 최소, 최대]
  def self.fields
    { 'w' => ['가로', 2000.0, 100.0, 20000.0], 'l' => ['세로', 2000.0, 100.0, 20000.0],
      'd' => ['깊이', 100.0, 10.0, 1000.0], 'r' => ['코너 R', 0.0, 0.0, 5000.0],
      'c' => ['간접등 자리 (옆으로)', 100.0, 10.0, 500.0], 'lh' => ['턱 높이', 30.0, 5.0, 500.0],
      'mw' => ['몰딩 폭', 12.0, 1.0, 200.0], 'md' => ['몰딩 내려옴', 5.0, 0.0, 100.0],
      'mh' => ['몰딩 높이', 25.0, 1.0, 300.0] }
  end

  def self.get(key)
    f = fields[key]
    v = Sketchup.read_default(DICT, key, f[1]).to_f
    v < f[2] ? f[2] : (v > f[3] ? f[3] : v)
  end

  def self.set(key, val)
    f = fields[key]
    v = val.to_f
    v = f[2] if v < f[2]
    v = f[3] if v > f[3]
    Sketchup.write_default(DICT, key, v)
    v
  end

  # 마감: 'paper'(도배) / 'film'(필름)
  def self.finish
    v = Sketchup.read_default(DICT, 'finish', 'paper').to_s
    %w[paper film].include?(v) ? v : 'paper'
  end

  # 종류: 'plain'(일반) / 'cove'(간접등)
  def self.kind
    v = Sketchup.read_default(DICT, 'kind', 'plain').to_s
    %w[plain cove].include?(v) ? v : 'plain'
  end

  def self.label
    "등박스 #{get('w').round}×#{get('l').round} 깊이 #{get('d').round}" \
      "#{get('r') > 0 ? " R#{get('r').round}" : ''} · #{kind == 'cove' ? '간접등' : '일반'} · #{finish == 'film' ? '필름' : '도배'}"
  end

  # 모서리를 둥글린 네모 테두리 (mm, 중심 0,0, 반시계). off 만큼 바깥(+)·안(-)으로 벌린다
  def self.outline(w, l, r, off = 0.0)
    hw = w / 2.0 + off; hl = l / 2.0 + off
    return nil if hw < 1.0 || hl < 1.0
    return [[-hw, -hl], [hw, -hl], [hw, hl], [-hw, hl]] if r <= 0.0
    # 둥근 모서리일 때는 안팎 테두리의 점 개수가 같아야 서로 이어 붙일 수 있다 (반지름이 0에 가까워져도 점은 유지)
    rr = [[r + off, 0.01].max, hw, hl].min
    pts = []
    # 원 48각 기준 (4분원 = 12칸)
    [[hw - rr, -hl + rr, -90], [hw - rr, hl - rr, 0], [-hw + rr, hl - rr, 90], [-hw + rr, -hl + rr, 180]].each do |cx, cy, a0|
      (0..12).each do |i|
        a = (a0 + i * 7.5) * Math::PI / 180.0
        pts << [cx + rr * Math.cos(a), cy + rr * Math.sin(a)]
      end
    end
    pts
  end

  # ---------------------------------------------------------------
  # 만들기
  # ---------------------------------------------------------------
  module Builder
    def self.p3(pt2, cx, cy, z)
      Geom::Point3d.new(cx + pt2[0] * MM, cy + pt2[1] * MM, z)
    end

    # 벽처럼 선 면들을 두 높이 사이에 세운다 (안쪽을 보도록)
    def self.walls(ents, loop, cx, cy, z0, z1, inv, mats, inward = true)
      loop.each_index do |i|
        j = (i + 1) % loop.size
        a = loop[i]; b = loop[j]
        pts = [p3(a, cx, cy, z0), p3(b, cx, cy, z0), p3(b, cx, cy, z1), p3(a, cx, cy, z1)].map { |q| q.transform(inv) }
        f = begin
          ents.add_face(pts)
        rescue StandardError
          nil
        end
        next unless f
        mid = [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0]
        want = inward ? [-mid[0], -mid[1]] : [mid[0], mid[1]]
        nw = f.normal.transform(inv.inverse)
        f.reverse! if nw.x * want[0] + nw.y * want[1] < 0
        paint(f, mats)
      end
    end

    # 두 테두리 사이를 띠처럼 메운다 (up = true 면 위를 보게)
    def self.ring(ents, inner, outer, cx, cy, z, inv, mats, up)
      inner.each_index do |i|
        j = (i + 1) % inner.size
        pts = [p3(inner[i], cx, cy, z), p3(inner[j], cx, cy, z), p3(outer[j], cx, cy, z), p3(outer[i], cx, cy, z)].map { |q| q.transform(inv) }
        f = begin
          ents.add_face(pts)
        rescue StandardError
          nil
        end
        next unless f
        nz = f.normal.transform(inv.inverse).z
        f.reverse! if (nz > 0) != up
        paint(f, mats)
      end
    end

    def self.cap(ents, loop, cx, cy, z, inv, mats, up)
      f = ents.add_face(loop.map { |q| p3(q, cx, cy, z).transform(inv) })
      return unless f
      nz = f.normal.transform(inv.inverse).z
      f.reverse! if (nz > 0) != up
      paint(f, mats)
    end

    def self.paint(face, mats)
      face.material = mats[0] if mats[0]
      face.back_material = mats[1] if mats[1]
    end

    # 새로 생긴 선 중 한 면으로 이어지거나 둥글게 이어지는 곳의 선을 숨긴다
    def self.soften(ents, before)
      ents.grep(Sketchup::Edge).each do |e|
        next if before[e.entityID] || !e.valid?
        fs = e.faces
        next unless fs.size == 2
        next unless (fs[0].normal % fs[1].normal) > 0.94
        e.soft = true
        e.smooth = true
      end
    end

    # 천장 면에 구멍을 내고, 그 위로 등박스 속(벽·턱·천장)을 만든다
    def self.build(model, hit)
      w = DabinWell.get('w'); l = DabinWell.get('l'); d = DabinWell.get('d') * MM
      r = DabinWell.get('r'); cove = DabinWell.kind == 'cove'
      c = DabinWell.get('c'); lh = [DabinWell.get('lh') * MM, d - 5.0 * MM].min
      face = hit[:face]; tr = hit[:tr]; inv = tr.inverse
      ents = face.parent.entities
      cx = hit[:pt].x.to_f; cy = hit[:pt].y.to_f; zc = hit[:pt].z.to_f
      mats = [face.material, face.back_material]
      open = DabinWell.outline(w, l, r)
      before = {}
      ents.grep(Sketchup::Edge).each { |e| before[e.entityID] = true }
      # 1) 천장 면에 등박스 테두리 모양의 면을 얹어 그 면을 떼어 낸다 (구멍)
      plane = face.plane
      ring_pts = open.map { |q| p3(q, cx, cy, zc).transform(inv).project_to_plane(plane) }
      center = Geom::Point3d.new(cx, cy, zc).transform(inv).project_to_plane(plane)
      exp = 0.0
      ring_pts.each_with_index do |a, i|
        b = ring_pts[(i + 1) % ring_pts.size]
        exp += (a - center).cross(b - center).length.to_f / 2.0
      end
      inner = begin
        ents.add_face(ring_pts)
      rescue StandardError
        nil
      end
      how = '면 얹기'
      unless inner && inner.valid? && (inner.area.to_f - exp).abs < exp * 0.03
        # 면 얹기가 안 되면 선으로 테두리를 그려 나뉜 면 중 크기가 맞는 것을 찾는다
        how = '선 긋기'
        edges = ents.add_edges(ring_pts + [ring_pts.first]) || []
        cands = edges.select(&:valid?).flat_map(&:faces).uniq
        if cands.size < 2 && edges.first && edges.first.valid?
          edges.first.find_faces
          cands = edges.select(&:valid?).flat_map(&:faces).uniq
        end
        inner = cands.min_by { |f| (f.area.to_f - exp).abs }
        inner = nil if inner && (inner.area.to_f - exp).abs > exp * 0.03
      end
      unless inner
        raise '천장 면을 등박스 모양대로 나누지 못했습니다. 등박스가 천장 면 밖으로 나가지 않는지 확인해 주세요.'
      end
      inner.erase!
      # 구멍이 실제로 났는지: 원래 천장 면이 가운데를 아직 덮고 있으면 안 난 것이다
      if face.valid?
        cls = face.classify_point(center)
        if cls == Sketchup::Face::PointInside
          raise "천장에 구멍을 내지 못했습니다. (#{how})"
        end
      end
      # 2) 등박스 속
      if cove
        big = DabinWell.outline(w, l, r, c)
        walls(ents, open, cx, cy, zc, zc + lh, inv, mats)             # 턱 (목)
        ring(ents, open, big, cx, cy, zc + lh, inv, mats, true)        # 간접등이 놓이는 바닥
        walls(ents, big, cx, cy, zc + lh, zc + d, inv, mats)           # 안쪽 벽
        cap(ents, big, cx, cy, zc + d, inv, mats, false)               # 올린 천장
        glow(model, w, l, r, cx, cy, zc, lh)                            # 간접등 빛: 입구 테두리 선을 따라 한 바퀴 번지는 빛
      else
        walls(ents, open, cx, cy, zc, zc + d, inv, mats)
        cap(ents, open, cx, cy, zc + d, inv, mats, false)
      end
      soften(ents, before)
      par = ents.respond_to?(:parent) ? ents.parent : nil
      par.invalidate_bounds if par && par.respond_to?(:invalidate_bounds)
      true
    end

    # 간접등 빛: 우물천장 입구 테두리 선(천장과 턱이 만나는 선)을 따라 한 바퀴 끊기지 않고 번지는 빛 — 다운라이트 둘레에 번지는 빛과 같은 모습.
    #   선이 가장 밝고, 선 양옆(천장 쪽 · 입구 안쪽)으로 갈수록 사라지는 납작한 빛. 아래로 드리우는 빛 면은 만들지 않는다
    #   간접등 루비로 넣은 것과 똑같은 묶음(이름 · 태그 · 길이 표시)으로, 변마다 하나씩 만든다 (둥근 모서리는 그 앞 변의 묶음에 같이 넣는다)
    #   → 간접등 켜기/끄기 버튼으로 같이 켜고 꺼지고, 제안서(조명 배치도 · 간접등 길이)에도 간접등으로 그대로 읽힌다. 간접등 루비가 없으면 넣지 않는다
    def self.halo; 260.0; end                                           # 선에서 양옆으로 번지는 폭 (mm)

    def self.glow(model, w, l, r, cx, cy, zc, lh)
      return [] unless defined?(::DabinCove::Builder)
      loop2 = DabinWell.outline(w, l, r)                               # 입구 테두리 (간접등 길이도 이 둘레로 센다)
      win = [halo, [w, l].min * 0.45].min
      win = [win, r * 0.9].min if r > 0.0                              # 둥근 모서리: 안쪽으로는 모서리 반지름보다 넓게 번질 수 없다
      big = DabinWell.outline(w, l, r, -win)                           # 입구 안쪽으로 빛이 사라지는 테두리
      inn = DabinWell.outline(w, l, r, halo)                          # 천장 쪽으로 빛이 사라지는 테두리
      return [] unless loop2 && big && inn && loop2.size == big.size && big.size == inn.size
      zc2 = zc - 1.5 * MM                                              # 천장 면 바로 아래
      zlow = zc + lh
      cname = ::DabinCove.color_name
      soft = ::DabinCove::Builder.respond_to?(:mat5)                   # 선을 따라 도는 부드러운 빛 무늬가 있으면 그것을 쓴다
      m = soft ? ::DabinCove::Builder.mat5(model, cname) : ::DabinCove::Builder.mat(model, cname)
      u0, u1 = soft ? [0.4, 0.6] : [0.2, 0.8]
      inv = model.edit_transform.inverse
      paint = lambda do |ents, pts, vs|
        pts = pts.map { |x| x.transform(inv) }
        uv = [[u0, vs[0]], [u1, vs[0]], [u1, vs[1]], [u0, vs[1]]].map { |x, y| Geom::Point3d.new(x, y, 0) }
        # 둥근 모서리 안쪽은 점이 한데 모여 세모가 된다 → 겹친 점은 하나로 (면이 빠지지 않게)
        keep = (0...pts.size).select { |i| pts[i].distance(pts[(i + 1) % pts.size]) > 0.05 * MM }
        next if keep.size < 3
        pts = keep.map { |i| pts[i] }; uv = keep.map { |i| uv[i] }
        f = begin
          ents.add_face(pts)
        rescue StandardError
          nil
        end
        next unless f
        map = []
        pts.each_with_index { |x, i| map << x << uv[i] }
        [true, false].each do |front|
          begin
            f.position_material(m, map, front)
          rescue StandardError
            begin
              f.position_material(m, map.first(6), front)
            rescue StandardError
              nil
            end
          end
        end
      end
      n = loop2.size
      per = r > 0.0 ? n / 4 : 1                                        # 변 하나에 딸린 조각 수 (둥근 모서리 12조각 + 곧은 변 1조각)
      tag = model.layers[::DabinCove::TAG] || model.layers.add(::DabinCove::TAG)
      made = []
      4.times do |side|
        g = model.active_entities.add_group
        len = 0.0
        per.times do |t|
          i = side * per + t; k = (i + 1) % n
          sl = Math.hypot(loop2[k][0] - loop2[i][0], loop2[k][1] - loop2[i][1])
          len += sl if sl >= 0.5
          a = loop2[i]; b = loop2[k]
          next if sl < 0.5
          # 천장 면: 선 쪽 두 점 = 밝은 쪽, 바깥 두 점 = 사라지는 쪽
          paint.call(g.entities, [p3(a, cx, cy, zc2), p3(b, cx, cy, zc2), p3(inn[k], cx, cy, zc2), p3(inn[i], cx, cy, zc2)], [0.02, 0.975])
          # 아래로도 옅게 내려온다
          paint.call(g.entities, [p3(a, cx, cy, zc2), p3(b, cx, cy, zc2), p3(b, cx, cy, zc2 - 300.0 * MM), p3(a, cx, cy, zc2 - 300.0 * MM)], [0.2, 0.975])
          # 입구 안쪽: 선 쪽 두 점 = 밝은 쪽, 안쪽 두 점 = 사라지는 쪽
          paint.call(g.entities, [p3(a, cx, cy, zc2), p3(b, cx, cy, zc2), p3(big[k], cx, cy, zc2), p3(big[i], cx, cy, zc2)], [0.02, 0.975])
        end
        if g.entities.grep(Sketchup::Face).empty?
          g.erase!
          next
        end
        g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
        g.casts_shadows = false
        g.receives_shadows = false
        g.name = "간접등 #{cname} #{len.round}"
        g.set_attribute('DabinCove', 'cove', true)
        g.set_attribute('DabinCove', 'len', len)
        g.set_attribute(DICT, 'well_glow', true)
        g.set_attribute('DabinCove', 'style', 6)             # 선을 따라 양옆으로 번지는 빛
        g.layer = tag
        made << g
      end
      tag.visible = true unless tag.visible?
      made
    rescue StandardError => e
      DabinWell.log("간접등 빛 넣기 오류: #{e.class}: #{e.message}")
      []
    end

    # 필름 마감: 등박스 테두리를 따라 도는 몰딩 (천장면에서 조금 내려온다). 따로 그룹으로 만든다
    def self.build_rim(model, hit)
      w = DabinWell.get('w'); l = DabinWell.get('l'); r = DabinWell.get('r')
      mw = DabinWell.get('mw'); md = DabinWell.get('md') * MM
      d = DabinWell.get('d') * MM
      up = [[DabinWell.get('mh') * MM - md, 0.0].max, d].min
      up = 1.0 * MM if up + md < 1.0 * MM
      outer = DabinWell.outline(w, l, r)
      inner = DabinWell.outline(w, l, r, -mw)
      return nil unless inner && inner.size == outer.size
      cx = hit[:pt].x.to_f; cy = hit[:pt].y.to_f; zc = hit[:pt].z.to_f
      # 몰딩은 천장 그룹 안이 아니라, 천장 그룹과 나란히(같은 자리에 따로) 놓는다
      chain = (hit[:path] || [])[0...-1].select { |x| x.respond_to?(:transformation) && x.respond_to?(:definition) }
      above = chain[0...-1] || []
      host = above.empty? ? model.entities : above.last.definition.entities
      trp = Geom::Transformation.new
      above.each { |x| trp *= x.transformation }
      inv = trp.inverse
      g = host.add_group
      e = g.entities
      none = [nil, nil]
      ring(e, inner, outer, cx, cy, zc - md, inv, none, false)   # 아랫면
      ring(e, inner, outer, cx, cy, zc + up, inv, none, true)    # 윗면
      walls(e, outer, cx, cy, zc - md, zc + up, inv, none, false) # 바깥면
      walls(e, inner, cx, cy, zc - md, zc + up, inv, none, true)  # 안쪽면
      soften(e, {})
      g.material = nil          # 색 없이 만든다 (한 번 칠하면 칠해진다)
      g.name = '등박스 몰딩'
      rtag = DabinWell.wood? ? '목공' : '몰딩'          # 목공으로 넣는 것은 목공 태그로
      g.layer = model.layers[rtag] || model.layers.add(rtag)
      settle_rim(model, g, cx, cy, zc - md, w, l, mw)
      g
    end

    # 몰딩이 제자리(등박스 테두리 아래)에 있는지 아래에서 올려다봐 센다 (네 변 가운데)
    def self.rim_score(model, g, cx, cy, zb, w, l, mw)
      n = 0
      [[w / 2.0 - mw / 2.0, 0.0], [-(w / 2.0 - mw / 2.0), 0.0], [0.0, l / 2.0 - mw / 2.0], [0.0, -(l / 2.0 - mw / 2.0)]].each do |q|
        org = Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, zb - 20.0 * MM)
        r = model.raytest([org, Geom::Vector3d.new(0, 0, 1)])
        next unless r
        n += 1 if (r[0].z.to_f - zb).abs < 1.0 * MM && (r[1] || []).include?(g)
      end
      n
    end

    # 그룹 안을 열어 둔 채로 만들면 몰딩 묶음이 엉뚱한 곳에 놓이는 경우가 있어, 자리를 확인하고 어긋났으면 바로잡는다
    def self.settle_rim(model, g, cx, cy, zb, w, l, mw)
      et = model.edit_transform
      base = g.transformation
      path = (model.active_path || []).map { |x| x.respond_to?(:name) ? x.name.to_s : x.class.to_s }.join('>')
      tries = [['그대로', base]]
      unless et.identity?
        tries << ['되돌림', et.inverse * base] << ['옮김', et * base]
      end
      won = nil
      tries.each do |name, t|
        g.transformation = t
        sc = rim_score(model, g, cx, cy, zb, w, l, mw)
        if sc >= 3
          won = "#{name}(#{sc}/4)"
          break
        end
      end
      g.transformation = base unless won
      o = g.transformation.origin
      DabinWell.log("몰딩 자리: #{won || '확인 실패'} | 놓인 곳: #{g.parent.is_a?(Sketchup::Model) ? '맨 바깥' : g.parent.name.to_s} | 열린 그룹: #{(model.active_path || []).size}겹 #{path} | 편집기준 #{et.identity? ? '기본' : et.origin.to_a.map { |v| (v * 25.4).round }.inspect} | 묶음 원점 #{o.to_a.map { |v| (v * 25.4).round }.inspect} | 클릭 #{[cx, cy, zb].map { |v| (v * 25.4).round }.inspect}")
      won
    rescue StandardError => e
      DabinWell.log("몰딩 자리 확인 오류: #{e.class}: #{e.message}")
      nil
    end
  end

  # ---------------------------------------------------------------
  # 도구
  # ---------------------------------------------------------------
  class WellTool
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
    @@hold = nil
    @@diag_at = nil

    def activate
      @hit = nil
      @hold = @@hold
      @@hold = nil
      show_help
      # 천장 태그가 꺼져 있으면 천장이 안 보여서 넣을 자리를 못 잡는다 → 태그는 건드리지 않고, 아래 상태줄에 알려만 준다
      begin
        off = Sketchup.active_model.layers.select { |ly| ly.name.to_s.include?('천장') && !ly.visible? }
        Sketchup.status_text = "우물천장: 천장 태그(#{off.map(&:name).join(', ')})가 꺼져 있습니다. 천장을 켜야 넣을 자리를 잡을 수 있습니다." unless off.empty?
      rescue StandardError
        nil
      end
    end

    def deactivate(view)
      stop_repeat
      view.invalidate
    end

    def resume(view)
      show_help
      view.invalidate
    end

    def show_help
      Sketchup.status_text = "#{DabinWell.label}: 천장에 마우스를 올리고 클릭하세요. 방향키 ↑↓ 세로, ←→ 가로 (50씩) · 가이드선 근처에서는 중심이 가이드선에 붙습니다"
    end

    def onCancel(_reason, view)
      @hit = nil
      view.invalidate
    end

    # 마우스 아래의 천장 면 (올려다보는 가로 면)
    def probe(view, x, y)
      model = view.model
      ray = view.pickray(x, y)
      return nil unless ray[1].z > 0.05
      r = DabinWell.ray(model, ray[0], ray[1])
      return nil unless r
      path = r[1] || []
      face = path.last
      return nil unless face.is_a?(Sketchup::Face)
      tr = Geom::Transformation.new
      path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      tr = read_tr(face, tr, r[0])
      nw = face.normal.transform(tr)
      len = nw.length.to_f
      return nil if len < 1.0e-9 || (nw.z.to_f / len).abs < 0.95
      # 가이드선(줄자 도구로 그은 선)·가이드점 근처면 등박스 중심을 거기에 딱 붙인다
      pt = r[0]
      sn = snap(view, pt)
      if sn && ceiling_at?(model, sn[0], sn[1], pt.z.to_f)
        pt = Geom::Point3d.new(sn[0], sn[1], pt.z)
      else
        sn = nil
      end
      rc = reach(model, pt)
      diag(model, pt, face, tr, path, rc)
      { pt: pt, face: face, tr: tr, path: path, reach: rc, snap: sn ? sn[2] : nil }
    rescue StandardError => e
      DabinWell.log("찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 모델에 그어 둔 가이드선·가이드점 (1초에 한 번만 다시 읽는다). 높이는 상관없이 위에서 본 자리로 쓴다
    def guides(model)
      now = Time.now.to_f
      return @guides if @guides && @guides_at && now - @guides_at < 1.0
      lines = []; pts = []
      list = [model.entities]
      list << model.active_entities unless model.active_entities == model.entities
      list.each do |ents|
        ents.grep(Sketchup::ConstructionLine).each do |c|
          next if c.hidden? || (c.layer && !c.layer.visible?)
          d = c.direction
          h = Math.hypot(d.x.to_f, d.y.to_f)
          next if h < 1.0e-6 || d.z.to_f.abs > h * 0.2          # 세로로 선 가이드선은 뺀다
          lines << [c.position.x.to_f, c.position.y.to_f, d.x.to_f / h, d.y.to_f / h]
        end
        ents.grep(Sketchup::ConstructionPoint).each do |c|
          next if c.hidden? || (c.layer && !c.layer.visible?)
          pts << [c.position.x.to_f, c.position.y.to_f]
        end
      end
      @guides_at = now
      @guides = [lines, pts]
    rescue StandardError
      @guides = [[], []]
    end

    # 마우스 자리(pt)가 가이드에 가까우면 붙을 자리를 돌려준다: [x, y, 붙은 가이드선들]. 아니면 nil
    # 가이드선 하나면 그 선 위로, 두 선이 만나는 곳 근처면 만나는 점으로 붙는다 (화면에서 14픽셀 안)
    def snap(view, pt)
      lines, pts = guides(view.model)
      return nil if lines.empty? && pts.empty?
      tol = view.pixels_to_model(14, pt).to_f
      px = pt.x.to_f; py = pt.y.to_f
      gp = pts.min_by { |q| Math.hypot(q[0] - px, q[1] - py) }
      return [gp[0], gp[1], []] if gp && Math.hypot(gp[0] - px, gp[1] - py) < tol
      near = lines.map { |l| [((px - l[0]) * -l[3] + (py - l[1]) * l[2]).abs, l] }.select { |d, _| d < tol }.sort_by { |d, _| d }
      return nil if near.empty?
      a = near[0][1]
      t = (px - a[0]) * a[2] + (py - a[1]) * a[3]
      q = [a[0] + a[2] * t, a[1] + a[3] * t]
      b = near[1..-1].map { |_, l| l }.find { |l| (a[2] * l[3] - a[3] * l[2]).abs > 0.3 }
      return [q[0], q[1], [a]] unless b
      den = a[2] * b[3] - a[3] * b[2]
      u = ((b[0] - a[0]) * b[3] - (b[1] - a[1]) * b[2]) / den
      [a[0] + a[2] * u, a[1] + a[3] * u, [a, b]]
    rescue StandardError
      nil
    end

    # 그룹을 열어 둔 상태에서는 스케치업이 그 안의 좌표를 바깥 기준으로 주고받는다.
    # 짚은 점이 실제로 그 면 위에 놓이는 기준을 골라, 만들 때 자리가 밀리지 않게 한다
    def read_tr(face, tr, pt)
      ok = [Sketchup::Face::PointInside, Sketchup::Face::PointOnEdge, Sketchup::Face::PointOnVertex]
      [tr, Geom::Transformation.new].each do |t|
        return t if ok.include?(face.classify_point(pt.transform(t.inverse)))
      end
      tr
    rescue StandardError
      tr
    end

    # 원인 찾기용 기록 (3초에 한 번)
    def diag(model, pt, face, tr, path, rc)
      now = Time.now.to_f
      return if @@diag_at && now - @@diag_at < 3.0
      @@diag_at = now
      mm = lambda { |v| (v.to_f * 25.4).round }
      nm = lambda { |pp| (pp || []).map { |e| "#{e.class.to_s.split('::').last}#{e.respond_to?(:name) ? '(' + e.name.to_s + ')' : ''}#{e.respond_to?(:hidden?) && e.hidden? ? '[숨김]' : ''}" }.join('>') }
      bb = face.bounds
      et = model.edit_transform
      info = ["짚은점 #{[pt.x, pt.y, pt.z].map(&mm).inspect}", "경로 #{nm.call(path)}",
              "면넓이 #{(face.area * 25.4 * 25.4 / 1.0e6).round(2)}㎡ 면범위 #{[bb.min.x, bb.min.y, bb.min.z].map(&mm).inspect}~#{[bb.max.x, bb.max.y, bb.max.z].map(&mm).inspect} 꼭짓점 #{face.vertices.size}",
              "tr원점 #{tr.origin.to_a.map(&mm).inspect} 배율 #{[tr.xscale, tr.yscale, tr.zscale].map { |v| v.round(3) }.inspect}",
              "열린겹 #{(model.active_path || []).size} #{nm.call(model.active_path)} 편집기준 #{et.origin.to_a.map(&mm).inspect} 배율 #{[et.xscale, et.yscale, et.zscale].map { |v| v.round(3) }.inspect}",
              "거리 #{rc.map { |v| v ? mm.call(v) : nil }.inspect}"]
      dirs = [[1, 0], [-1, 0], [0, 1], [0, -1]]
      4.times do |i|
        next unless rc[i]
        [0.5, 0.98].each do |k|
          q = Geom::Point3d.new(pt.x + dirs[i][0] * rc[i] * k, pt.y + dirs[i][1] * rc[i] * k, pt.z - 3.0 * MM)
          h = model.raytest([q, Geom::Vector3d.new(0, 0, 1)])
          info << "방향#{i} #{(k * 100).round}%: #{h ? "높이차 #{mm.call(h[0].z - pt.z)} #{nm.call(h[1])}#{h[1].last == face ? ' =같은면' : ''}" : '없음'}"
        end
      end
      DabinWell.log('진단 | ' + info.join(' | '))
    rescue StandardError => e
      DabinWell.log("진단 오류: #{e.class}: #{e.message}")
    end

    # 그 자리를 아래에서 올려다봤을 때 같은 높이의 천장이 있는가 (화면에 보이는 그대로 잰다)
    def ceiling_at?(model, x, y, zc)
      r = DabinWell.ray(model, Geom::Point3d.new(x, y, zc - 3.0 * MM), Geom::Vector3d.new(0, 0, 1))
      !r.nil? && (r[0].z.to_f - zc).abs < 1.0 * MM
    end

    # 마우스 자리에서 천장이 끝나는 곳(천장 테두리·다른 등박스·몰딩)까지의 거리. [오른쪽, 왼쪽, 뒤, 앞] (없으면 nil)
    # 면의 좌표를 읽지 않고 실제로 올려다보며 재므로, 그룹을 열어 두었든 아니든 같은 값이 나온다
    def reach(model, pt)
      cx = pt.x.to_f; cy = pt.y.to_f; zc = pt.z.to_f
      step = 150.0 * MM
      [[1, 0], [-1, 0], [0, 1], [0, -1]].map do |dx, dy|
        lo = 0.0
        hi = nil
        (1..200).each do |i|
          dd = i * step
          if ceiling_at?(model, cx + dx * dd, cy + dy * dd, zc)
            lo = dd
          else
            hi = dd
            break
          end
        end
        next nil unless hi
        9.times do
          mid = (lo + hi) / 2.0
          if ceiling_at?(model, cx + dx * mid, cy + dy * mid, zc)
            lo = mid
          else
            hi = mid
          end
        end
        (lo + hi) / 2.0
      end
    rescue StandardError => e
      DabinWell.log("치수 재기 오류: #{e.class}: #{e.message}")
      [nil, nil, nil, nil]
    end

    # 등박스 네 변에서 천장 끝까지 남는 치수를 선과 숫자로 보여 준다
    def draw_gaps(view, w, l, zc)
      rc = @hit[:reach]
      return unless rc
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      red = Sketchup::Color.new(215, 50, 40)
      half = [w / 2.0 * MM, w / 2.0 * MM, l / 2.0 * MM, l / 2.0 * MM]
      dirs = [[1, 0], [-1, 0], [0, 1], [0, -1]]
      labels = []
      lines = []
      4.times do |i|
        next unless rc[i]
        gap = rc[i] - half[i]
        a = Geom::Point3d.new(cx + dirs[i][0] * half[i], cy + dirs[i][1] * half[i], zc)
        b = Geom::Point3d.new(cx + dirs[i][0] * rc[i], cy + dirs[i][1] * rc[i], zc)
        mm = (gap * 25.4).round
        if mm > 0
          lines << a << b
          mid = Geom::Point3d.linear_combination(0.5, a, 0.5, b)
          labels << [mid, mm.to_s]
        else
          labels << [b, mm.zero? ? '0' : "#{-mm} 넘침"]
        end
      end
      unless lines.empty?
        view.line_stipple = ''
        view.line_width = 2
        view.drawing_color = red
        view.draw(GL_LINES, lines)
      end
      labels.each do |pt, txt|
        sc = view.screen_coords(pt)
        pos = Geom::Point3d.new(sc.x + 6, sc.y - 18, 0)
        begin
          view.draw_text(pos, txt, color: red, size: 13, bold: true)
        rescue StandardError
          view.draw_text(pos, txt)
        end
      end
    end

    def onMouseMove(_flags, x, y, view)
      @lx = x; @ly = y
      if @hold
        if (x - @hold[0]).abs < 12 && (y - @hold[1]).abs < 12
          @hit = nil
          view.invalidate
          return
        end
        @hold = nil
      end
      @hit = probe(view, x, y)
      view.tooltip = @hit ? DabinWell.label : ''
      view.invalidate
    end

    # 방향키로 크기 조절 (50mm씩). 누르고 있으면 계속 바뀐다
    def nudge(key, view)
      step = 50.0
      case key
      when VK_UP then DabinWell.set('l', DabinWell.get('l') + step)
      when VK_DOWN then DabinWell.set('l', DabinWell.get('l') - step)
      when VK_LEFT then DabinWell.set('w', DabinWell.get('w') + step)
      when VK_RIGHT then DabinWell.set('w', DabinWell.get('w') - step)
      else return false
      end
      show_help
      view.tooltip = @hit ? DabinWell.label : ''
      view.invalidate
      true
    end

    def stop_repeat
      UI.stop_timer(@rep_wait) if @rep_wait
      UI.stop_timer(@rep_timer) if @rep_timer
      @rep_wait = nil
      @rep_timer = nil
      @rep_key = nil
    end

    def onKeyDown(key, _repeat, _flags, view)
      return false unless [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT].include?(key)
      return true if @rep_key == key      # 이미 누르고 있는 키 (아래 타이머가 계속 바꾸는 중)
      stop_repeat
      nudge(key, view)
      @rep_key = key
      # 0.35초 넘게 누르고 있으면 그때부터 빠르게 계속 바꾼다
      @rep_wait = UI.start_timer(0.35, false) do
        @rep_wait = nil
        if @rep_key == key
          @rep_timer = UI.start_timer(0.07, true) do
            if @rep_key == key
              nudge(key, view)
            else
              stop_repeat
            end
          end
        end
      end
      true
    end

    def onKeyUp(key, _repeat, _flags, _view)
      stop_repeat if @rep_key == key
      true
    end

    def loop3(pts2, z)
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      pts2.map { |q| Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, z) }
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @hit
        zc = @hit[:pt].z.to_f
        o = DabinWell.outline(DabinWell.get('w'), DabinWell.get('l'), DabinWell.get('r'), DabinWell.kind == 'cove' ? DabinWell.get('c') : 0.0)
        (loop3(o, zc - 10.0 * MM) + loop3(o, zc + DabinWell.get('d') * MM)).each { |q| bb.add(q) }
      end
      bb
    end

    def draw(view)
      return unless @hit
      w = DabinWell.get('w'); l = DabinWell.get('l'); r = DabinWell.get('r')
      d = DabinWell.get('d') * MM
      zc = @hit[:pt].z.to_f
      open = DabinWell.outline(w, l, r)
      blue = Sketchup::Color.new(30, 90, 200)
      view.line_stipple = ''
      bot = loop3(open, zc)
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 80)
      view.draw(GL_POLYGON, bot)
      view.line_width = 3
      view.drawing_color = blue
      view.draw(GL_LINE_LOOP, bot)
      view.line_width = 1
      if DabinWell.kind == 'cove'
        lh = [DabinWell.get('lh') * MM, d - 5.0 * MM].min
        big = DabinWell.outline(w, l, r, DabinWell.get('c'))
        view.draw(GL_LINE_LOOP, loop3(open, zc + lh))
        view.line_stipple = '-'
        view.draw(GL_LINE_LOOP, loop3(big, zc + lh))
        view.draw(GL_LINE_LOOP, loop3(big, zc + d))
        view.line_stipple = ''
      else
        top = loop3(open, zc + d)
        view.draw(GL_LINE_LOOP, top)
        ls = []
        step = [open.size / 4, 1].max
        (0...open.size).step(step) { |i| ls << bot[i] << top[i] }
        view.draw(GL_LINES, ls)
      end
      if DabinWell.finish == 'film'
        inner = DabinWell.outline(w, l, r, -DabinWell.get('mw'))
        if inner
          view.drawing_color = Sketchup::Color.new(240, 120, 20)
          view.line_width = 2
          view.draw(GL_LINE_LOOP, loop3(inner, zc - DabinWell.get('md') * MM))
          view.draw(GL_LINE_LOOP, loop3(open, zc - DabinWell.get('md') * MM))
        end
      end
      draw_gaps(view, w, l, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 14, sc.y + 14, 0), DabinWell.label)
      if @hit[:snap]
        # 가이드에 붙었을 때: 붙은 가이드선을 분홍 선으로, 중심을 점으로 표시
        pink = Sketchup::Color.new(230, 30, 160)
        c = @hit[:pt]
        far = ([w, l].max * 0.5 + 400.0) * MM
        gl = []
        @hit[:snap].each do |g|
          gl << Geom::Point3d.new(c.x - g[2] * far, c.y - g[3] * far, zc) << Geom::Point3d.new(c.x + g[2] * far, c.y + g[3] * far, zc)
        end
        view.drawing_color = pink
        unless gl.empty?
          view.line_stipple = ''
          view.line_width = 3
          view.draw(GL_LINES, gl)
        end
        view.draw_points([Geom::Point3d.new(c.x, c.y, zc)], 12, 2, pink)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 14, sc.y + 32, 0), @hit[:snap].size >= 2 ? '가이드선 교차점에 맞춤' : (@hit[:snap].empty? ? '가이드점에 맞춤' : '가이드선에 맞춤'), color: pink, size: 12, bold: true)
        rescue StandardError
          nil
        end
      end
    end

    def onLButtonDown(_flags, x, y, view)
      hit = probe(view, x, y)
      unless hit
        UI.beep
        Sketchup.status_text = '천장 면(올려다본 면)에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      model.start_operation('우물천장 넣기', false)
      begin
        Builder.build(model, hit)
        Builder.build_rim(model, hit) if DabinWell.finish == 'film'
        DabinWell.record(model, hit) if DabinWell.wood?
        model.commit_operation
        # 정말 파였는지 확인: 가운데를 올려다봐서 깊이만큼 위에 면이 있어야 한다
        up = model.raytest([Geom::Point3d.new(hit[:pt].x, hit[:pt].y, hit[:pt].z.to_f - 30.0 * MM), Geom::Vector3d.new(0, 0, 1)])
        got = up ? ((up[0].z.to_f - hit[:pt].z.to_f) * 25.4).round : nil
        DabinWell.log("넣기: #{DabinWell.label} | 확인: 가운데 위쪽 면까지 #{got ? got : '없음'} (기대 #{DabinWell.get('d').round})")
      rescue StandardError => e
        model.abort_operation
        DabinWell.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        UI.messagebox("우물천장을 만들지 못했습니다.\n#{e.message}")
      end
      @hit = nil
      view.invalidate
      view.refresh
      # 그룹 안의 천장을 밖에서 고치면 화면이 늦게 따라오는 경우가 있어, 도구를 한 번 바꿨다가 되돌린다
      @@hold = [x, y]
      UI.start_timer(0.05, false) do
        begin
          model.select_tool(nil)
          model.select_tool(DabinWell::WellTool.new)
          model.active_view.invalidate
        rescue StandardError
          nil
        end
      end
    end
  end

  # ---------------------------------------------------------------
  # 설정창
  # ---------------------------------------------------------------
  module Panel
    def self.num(v)
      v.round(1).to_s.sub(/\.0$/, '')
    end

    def self.icon_data
      f = File.join(File.dirname(__FILE__), 'icon.png')
      File.exist?(f) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(f)) : ''
    rescue StandardError
      ''
    end

    def self.html
      vals = DabinWell.fields.keys.map { |k| "#{k}:#{num(DabinWell.get(k))}" }.join(',')
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none}
.head{display:flex;align-items:center;gap:10px;padding:12px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:30px;height:30px}
.head b{font-size:15px}
.head span{font-size:12px;color:#7a8494;margin-left:auto}
.wrap{display:flex;gap:14px;padding:14px 16px 0}
.form{width:270px}
.row{margin-bottom:12px}
label{display:block;font-size:12px;color:#5d6877;margin-bottom:5px;font-weight:bold}
.seg{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:7px;padding:7px 0;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.num{position:relative}
.num input{width:100%;font-size:15px;font-family:inherit;padding:7px 36px 7px 10px;border:1px solid #cfd5df;border-radius:9px;background:#fff;color:#1f2733;outline:none}
.num input:focus{border-color:#2f7be5;box-shadow:0 0 0 3px rgba(47,123,229,.18)}
.num i{position:absolute;right:10px;top:8px;font-style:normal;font-size:12px;color:#8a93a1}
.two{display:flex;gap:8px}
.tri .num input{padding:7px 30px 7px 8px}
.tri .num i{right:7px}
.two .row{flex:1}
.view{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:9px 0 0}
.tip{font-size:12px;color:#5d6877;line-height:1.7;padding:0 10px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:12px 16px 14px}
.foot button{min-width:92px;font-family:inherit;font-size:14px;padding:9px 0;border-radius:9px;border:1px solid #cfd5df;background:#fff;color:#3c4654;cursor:pointer}
.foot button.ok{background:#1f66d1;border-color:#1f66d1;color:#fff;font-weight:bold}
.foot button.ok:hover{background:#1857c2}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>우물천장</b><span>천장에 마우스를 올려 미리보기 → 클릭</span></div>
<div class="wrap">
  <div class="form">
    <div class="row"><label>마감</label><div class="seg" id="fin"></div></div>
    <div class="row"><label>종류</label><div class="seg" id="kind"></div></div>
    <div class="two">
      <div class="row"><label>가로</label><div class="num"><input id="w" type="number"><i>mm</i></div></div>
      <div class="row"><label>세로</label><div class="num"><input id="l" type="number"><i>mm</i></div></div>
    </div>
    <div class="two">
      <div class="row"><label>깊이</label><div class="num"><input id="d" type="number"><i>mm</i></div></div>
      <div class="row"><label>코너 R</label><div class="num"><input id="r" type="number"><i>mm</i></div></div>
    </div>
    <div class="two" id="rc">
      <div class="row"><label>간접등 자리</label><div class="num"><input id="c" type="number"><i>mm</i></div></div>
      <div class="row"><label>턱 높이</label><div class="num"><input id="lh" type="number"><i>mm</i></div></div>
    </div>
    <div class="two tri" id="rm">
      <div class="row"><label>몰딩 폭</label><div class="num"><input id="mw" type="number"><i>mm</i></div></div>
      <div class="row"><label>몰딩 높이</label><div class="num"><input id="mh" type="number"><i>mm</i></div></div>
      <div class="row"><label>내려옴</label><div class="num"><input id="md" type="number"><i>mm</i></div></div>
    </div>
  </div>
  <div class="view">
    <div class="cap">단면 확대 · 등박스 가장자리 (숫자를 바꾸면 바로 바뀝니다)</div>
    <svg id="sec" width="340" height="256" viewBox="0 0 340 256"></svg>
    <div class="cap">위에서 본 모양</div>
    <svg id="plan" width="340" height="84" viewBox="0 0 340 84"></svg>
    <div class="tip">방향키 ↑↓ 세로 · ←→ 가로 (50씩, 누르고 있으면 계속)</div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="ok()">확인</button></div>
<script>
var v={#{vals}},fin='#{DabinWell.finish}',kind='#{DabinWell.kind}';
var keys=#{DabinWell.fields.keys.inspect};
function el(id){return document.getElementById(id);}
function seg(id,items,sel,fn){
  var h='';items.forEach(function(it){h+='<button data-k="'+it[0]+'" class="'+(it[0]==sel?'on':'')+'">'+it[1]+'</button>';});
  var box=el(id);box.innerHTML=h;
  Array.prototype.forEach.call(box.children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});
}
function load(){
  seg('fin',[['paper','도배 (몰딩 없음)'],['film','필름 (몰딩)']],fin,function(k){fin=k;load();});
  seg('kind',[['plain','일반'],['cove','간접등']],kind,function(k){kind=k;load();});
  el('rc').style.display=kind=='cove'?'flex':'none';
  el('rm').style.display=fin=='film'?'flex':'none';
  draw();
}
function draw(){
  keys.forEach(function(k){var x=parseFloat(el(k).value);if(x>=0){v[k]=x;}});
  var cove=kind=='cove',film=fin=='film';
  var d=Math.max(v.d,10),c=cove?Math.max(v.c,10):0,lh=cove?Math.min(Math.max(v.lh,5),d-5):0;
  var mw=v.mw,md=film?v.md:0,up=0;
  if(film){up=Math.min(Math.max(v.mh-v.md,0),d);if(up+md<1){up=1;}}
  // 그릴 범위 (mm): x는 등박스 테두리가 0, 오른쪽이 등박스 안 / y는 천장면이 0, 위가 천장 속
  var W=340,H=256,padL=cove?70:96,padR=66,padT=22,padB=44;
  var inn=Math.max(d*0.3,(film?mw*2.2:0),30);
  var k=Math.min((W-padL-padR)/(c+inn),(H-padT-padB)/(d+md));
  var x0=padL+c*k,y0=padT+d*k+Math.max(((H-padT-padB)-(d+md)*k)/2,0);
  function X(x){return x0+x*k;}function Y(y){return y0-y*k;}
  var ceil='#dfe3e9',edge='#1f66d1',red='#e0563f',o='';
  function dim(x1,y1,x2,y2,txt,tx,ty,an){
    var vert=Math.abs(x1-x2)<0.5,t=3.5;
    o+='<line x1="'+x1+'" y1="'+y1+'" x2="'+x2+'" y2="'+y2+'" stroke="'+red+'" stroke-width="1.2"/>';
    if(vert){o+='<line x1="'+(x1-t)+'" y1="'+y1+'" x2="'+(x1+t)+'" y2="'+y1+'" stroke="'+red+'" stroke-width="1.2"/><line x1="'+(x2-t)+'" y1="'+y2+'" x2="'+(x2+t)+'" y2="'+y2+'" stroke="'+red+'" stroke-width="1.2"/>';}
    else{o+='<line x1="'+x1+'" y1="'+(y1-t)+'" x2="'+x1+'" y2="'+(y1+t)+'" stroke="'+red+'" stroke-width="1.2"/><line x1="'+x2+'" y1="'+(y2-t)+'" x2="'+x2+'" y2="'+(y2+t)+'" stroke="'+red+'" stroke-width="1.2"/>';}
    o+='<text x="'+tx+'" y="'+ty+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="'+an+'">'+txt+'</text>';
  }
  // 천장 속(회색) → 파인 자리(흰색)
  o+='<rect x="0" y="0" width="'+W+'" height="'+Y(0)+'" fill="'+ceil+'"/>';
  var pts;
  if(cove){
    o+='<rect x="'+X(0)+'" y="'+Y(lh)+'" width="'+(W-X(0))+'" height="'+(lh*k)+'" fill="#fff"/>';
    o+='<rect x="'+X(-c)+'" y="'+Y(d)+'" width="'+(W-X(-c))+'" height="'+((d-lh)*k)+'" fill="#fff"/>';
    pts=[[X(0),Y(0)],[X(0),Y(lh)],[X(-c),Y(lh)],[X(-c),Y(d)],[W,Y(d)]];
  }else{
    o+='<rect x="'+X(0)+'" y="'+Y(d)+'" width="'+(W-X(0))+'" height="'+(d*k)+'" fill="#fff"/>';
    pts=[[X(0),Y(0)],[X(0),Y(d)],[W,Y(d)]];
  }
  o+='<line x1="0" y1="'+Y(0)+'" x2="'+X(0)+'" y2="'+Y(0)+'" stroke="#8f98a6" stroke-width="1.5"/>';
  o+='<polyline fill="none" stroke="'+edge+'" stroke-width="2.4" stroke-linejoin="round" points="'+pts.map(function(q){return q[0].toFixed(1)+','+q[1].toFixed(1);}).join(' ')+'"/>';
  o+='<text x="8" y="15" font-size="11" fill="#7a8494">천장 속</text>';
  o+='<text x="'+(W-8)+'" y="'+(Y(0)+16)+'" font-size="11" fill="#7a8494" text-anchor="end">등박스 안 →</text>';
  o+='<text x="8" y="'+(H-8)+'" font-size="11" fill="#7a8494">방 (아래)</text>';
  if(cove){
    o+='<circle cx="'+X(-c/2)+'" cy="'+(Y(lh)-7)+'" r="5" fill="#f2b13b" stroke="#d9952a"/>';
    var yc=Math.min(Y(lh)-20,(Y(lh)+Y(d))/2+4);
    dim(X(-c),yc,X(0),yc,'간접등 자리 '+v.c,X(-c/2),yc-6,'middle');
    dim(X(-c)-12,Y(lh),X(-c)-12,Y(0),'턱 '+v.lh,X(-c)-19,(Y(lh)+Y(0))/2+4,'end');
  }
  dim(W-24,Y(d),W-24,Y(0),'깊이',W-31,(Y(d)+Y(0))/2-3,'end');
  o+='<text x="'+(W-31)+'" y="'+((Y(d)+Y(0))/2+11)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="end">'+v.d+'</text>';
  if(film){
    o+='<rect x="'+X(0)+'" y="'+Y(up)+'" width="'+(mw*k)+'" height="'+((up+md)*k)+'" fill="#ffd9b0" stroke="#e0761f" stroke-width="1.6"/>';
    dim(X(0),Y(-md)+11,X(mw),Y(-md)+11,'몰딩 폭 '+v.mw,X(mw/2),Y(-md)+27,'middle');
    dim(X(mw)+11,Y(up),X(mw)+11,Y(-md),'높이 '+Math.round((up+md)*10)/10,X(mw)+18,(Y(up)+Y(-md))/2+4,'start');
    dim(X(0)-11,Y(0),X(0)-11,Y(-md),'내려옴 '+v.md,X(0)-18,Y(-md/2)+ (md*k<10?10:4),'end');
  }
  el('sec').innerHTML=o;
  var p='',pk=Math.min(230/Math.max(v.w,1),60/Math.max(v.l,1)),pw=v.w*pk,pl=v.l*pk,rr=Math.min(v.r*pk,pw/2,pl/2);
  p+='<rect x="0" y="0" width="340" height="84" fill="'+ceil+'"/>';
  p+='<rect x="'+(170-pw/2)+'" y="'+(42-pl/2)+'" width="'+pw+'" height="'+pl+'" rx="'+rr+'" fill="#fff" stroke="'+edge+'" stroke-width="2.2"/>';
  if(film){var m=Math.max(v.mw*pk,3);p+='<rect x="'+(170-pw/2+m)+'" y="'+(42-pl/2+m)+'" width="'+Math.max(pw-2*m,1)+'" height="'+Math.max(pl-2*m,1)+'" rx="'+Math.max(rr-m,0)+'" fill="none" stroke="#e0761f" stroke-width="1.5"/>';}
  var side=pw<150;p+='<text x="'+(side?170+pw/2+10:170)+'" y="46" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="'+(side?'start':'middle')+'">'+v.w+' × '+v.l+(v.r>0?'  R'+v.r:'')+'</text>';
  el('plan').innerHTML=p;
}
function ok(){draw();sketchup.apply(fin,kind,keys.map(function(k){return v[k];}).join(','));}
keys.forEach(function(k){el(k).value=v[k];el(k).addEventListener('input',draw);el(k).addEventListener('change',draw);});
document.addEventListener('keydown',function(e){if(e.key=='Enter'){ok();}if(e.key=='Escape'){sketchup.cancel();}});
load();
</script></body></html>
      HTML
    end

    def self.show
      @dlg.close if @dlg && @dlg.visible?
      @dlg = UI::HtmlDialog.new(dialog_title: '우물천장', preferences_key: 'DabinWellPanel2',
                                width: 700, height: 610, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('apply') do |_ctx, fin, kind, csv|
        Sketchup.write_default(DICT, 'finish', fin.to_s) if %w[paper film].include?(fin.to_s)
        Sketchup.write_default(DICT, 'kind', kind.to_s) if %w[plain cove].include?(kind.to_s)
        nums = csv.to_s.split(',')
        DabinWell.fields.keys.each_with_index { |k, i| DabinWell.set(k, nums[i]) if nums[i] }
        Sketchup.focus if Sketchup.respond_to?(:focus)          # 확인을 눌러도 창은 닫지 않는다 (넣을 때마다 다시 열지 않게)
        Sketchup.active_model.select_tool(WellTool.new)
      end
      dlg.add_action_callback('cancel') { |_ctx| dlg.close }
      dlg.set_html(html)
      dlg.center
      dlg.show
    end
  end

  # 목공 루비의 [우물천장] 버튼으로 연 것인가: 그렇게 넣은 우물천장은 모델에 기록해 둔다 → 제안서의 목공 쪽에 나온다.
  #   우물천장 버튼으로 직접 넣은 것은 기록하지 않는다 (제안서에 예전처럼 나온다)
  def self.wood?
    @wood ? true : false
  end

  def self.start_wood
    @wood_next = true
    start
  end

  # 넣은 우물천장 기록 (자리 · 크기 · 종류 · 마감, mm). 넣기와 같은 되돌리기 묶음 안에서 적는다 → 되돌리면 기록도 같이 없어진다
  def self.record(model, hit)
    require 'json'
    list = begin
      JSON.parse(model.get_attribute(DICT, 'wells', '[]').to_s)
    rescue StandardError
      []
    end
    list = [] unless list.is_a?(Array)
    list << { 'x' => (hit[:pt].x.to_f / MM).round(1), 'y' => (hit[:pt].y.to_f / MM).round(1), 'z' => (hit[:pt].z.to_f / MM).round(1),
              'w' => get('w'), 'l' => get('l'), 'd' => get('d'), 'r' => get('r'), 'kind' => kind.to_s, 'finish' => finish.to_s, 'wood' => true }
    model.set_attribute(DICT, 'wells', list.to_json)
  rescue StandardError => e
    log("우물천장 기록 오류: #{e.class}: #{e.message}")
  end

  def self.start
    @wood = @wood_next ? true : false
    @wood_next = false
    set('w', 2000.0); set('l', 2000.0)          # 버튼으로 열 때는 늘 가로·세로 2000 에서 시작한다 (지난번 크기를 이어 쓰지 않는다)
    Panel.show
  rescue StandardError => e
    log("설정창 오류: #{e.class}: #{e.message}")
    UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('우물천장')
    cmd = UI::Command.new('우물천장 넣기') { DabinWell.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '우물천장 넣기'
    cmd.status_bar_text = '마감·종류·치수를 고른 뒤, 천장에 마우스를 올려 클릭하면 우물천장(등박스)이 생깁니다.'
    menu.add_item(cmd)
    menu.add_item('같은 설정으로 바로 넣기') { Sketchup.active_model.select_tool(DabinWell::WellTool.new) }
    tb = UI::Toolbar.new('우물천장')
    tb.add_item(cmd)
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
