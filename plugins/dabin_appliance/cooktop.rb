# encoding: UTF-8
# 다빈 가전 - 인덕션: 품번을 고르고 상판을 클릭하면, 타공 치수대로 상판을 뚫고 인덕션을 넣는다
require 'sketchup.rb'
require 'json'

module DabinAppliance
  module Cook
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinAppliance' unless defined?(DICT)
    GT = 5.0 unless defined?(GT)          # 상판 위로 올라오는 유리 두께 (추정)
    SNAP = 5.0 unless defined?(SNAP)      # 앞·옆 거리를 이 단위로 맞춘다
    CENTER = 30.0 unless defined?(CENTER) # 좌우 차이가 이 안이면 가운데로

    # w·d·h = 제품 가로·세로·높이, cw·cd = 상판 타공 가로·세로 (제조사·판매처 표기 치수)
    # under = 상판 아래로 필요한 깊이 (LG 표기: 타공치수 560 x 65 x 480)
    LIST = [
      { id: 'ss_nz63', brand: '삼성', name: '비스포크 인덕션 3구 빌트인', codes: %w[NZ63], ex: 'NZ63D650BXH', w: 600.0, d: 522.0, h: 48.0, cw: 560.0, cd: 480.0, color: 'white', style: 'ss', band: 89.0 },
      { id: 'ss_nz63f', brand: '삼성', name: '비스포크 인덕션 3구 (프레임리스 슬림핏)', codes: %w[NZ63DB607], ex: 'NZ63DB607CFH', w: 600.0, d: 520.0, h: 48.0, cw: 560.0, cd: 480.0, color: 'black', style: 'ss', band: 89.0 },
      { id: 'ss_nz63b87', brand: '삼성', name: '비스포크 인덕션 3구 (높이 56)', codes: %w[NZ63B87], ex: 'NZ63B8708XH', w: 600.0, d: 522.0, h: 56.0, cw: 560.0, cd: 480.0, color: 'black', style: 'ss', band: 89.0 },
      { id: 'ss_nz63t87', brand: '삼성', name: '비스포크 인덕션 3구 (높이 60)', codes: %w[NZ63T87], ex: 'NZ63T8708XW', w: 600.0, d: 522.0, h: 60.0, cw: 560.0, cd: 480.0, color: 'white', style: 'ss', band: 89.0 },
      { id: 'lg_bei3', brand: 'LG', name: '디오스 인덕션 3구 빌트인', codes: %w[BEI3], ex: 'BEI3ASB4E', w: 575.0, d: 515.0, h: 59.0, cw: 560.0, cd: 480.0, under: 65.0, color: 'black', style: 'lgdot', band: 0.0 },
      { id: 'lg_bei3w', brand: 'LG', name: '디오스 오브제컬렉션 인덕션 3구 (화이트 상판)', codes: %w[BEI3AN BEI3W], ex: 'BEI3ANBL', w: 580.0, d: 520.0, h: 59.0, cw: 560.0, cd: 480.0, under: 65.0, color: 'white', style: 'lg', band: 58.0 }
    ].freeze

    COLORS = { 'black' => ['블랙', [22, 23, 26]], 'white' => ['화이트', [236, 236, 233]] }.freeze

    def self.find(id)
      LIST.find { |f| f[:id] == id.to_s }
    end

    # 품번 앞부분이 가장 길게 맞는 것
    def self.match(code)
      c = code.to_s.upcase.gsub(/[^A-Z0-9]/, '')
      best = nil; len = 0
      LIST.each { |f| f[:codes].each { |p| (best = f; len = p.size) if c.start_with?(p) && p.size > len } }
      best
    end

    def self.pick
      f = find(Sketchup.read_default(DICT, 'cook_fam', 'ss_nz63')) || LIST[0]
      col = Sketchup.read_default(DICT, 'cook_color', f[:color]).to_s
      { fam: f, code: Sketchup.read_default(DICT, 'cook_code', '').to_s, color: COLORS.key?(col) ? col : f[:color],
        cut: Sketchup.read_default(DICT, 'cook_cut', 'true').to_s != 'false' }
    end

    def self.rot
      Sketchup.read_default(DICT, 'cook_rot', 0).to_i % 4
    end

    # 화구 자리 [x, y, 반지름] (유리 가운데 기준, 앞이 -y): 왼쪽 뒤(소) · 왼쪽 앞(중) · 오른쪽(대)
    # 삼성은 제품 사진(NZ63D650)에서 잰 값, LG 는 사진 배치 + 권장 용기 크기(소 15 · 중 18 · 대 22cm)로 잡은 값
    def self.burners(f)
      k = f[:w] / 600.0; m = f[:d] / 522.0
      if f[:brand] == 'LG'
        [[-143.0 * k, 132.0 * m, 75.0], [-150.0 * k, -40.0 * m, 90.0], [143.0 * k, 40.0 * m, 108.0]]
      else
        [[-143.0 * k, 138.0 * m, 75.0], [-143.0 * k, -53.0 * m, 91.0], [143.0 * k, 35.0 * m, 105.0]]
      end
    end

    CORNER = 9.0 unless defined?(CORNER)          # 유리 귀퉁이 둥글기 (추정)
    CHAM = 1.4 unless defined?(CHAM)          # 유리 윗모서리 모따기 (추정)

    def self.seg(x0, y0, x1, y1, w)
      dx = x1 - x0; dy = y1 - y0; l = Math.hypot(dx, dy)
      nx = -dy / l * w / 2.0; ny = dx / l * w / 2.0
      [[x0 - nx, y0 - ny], [x1 - nx, y1 - ny], [x1 + nx, y1 + ny], [x0 + nx, y0 + ny]]
    end

    # 고리 조각들 (a0..a1 도, n 칸). dash = 한 칸 건너 하나씩
    def self.arc(cx, cy, r, w, a0, a1, n, dash = false)
      out = []
      n.times do |i|
        next if dash && i.odd?
        t0 = (a0 + (a1 - a0) * i / n.to_f) * Math::PI / 180.0; t1 = (a0 + (a1 - a0) * (i + 1) / n.to_f) * Math::PI / 180.0
        ro = r + w / 2.0; ri = r - w / 2.0
        out << [[cx + ro * Math.cos(t0), cy + ro * Math.sin(t0)], [cx + ro * Math.cos(t1), cy + ro * Math.sin(t1)],
                [cx + ri * Math.cos(t1), cy + ri * Math.sin(t1)], [cx + ri * Math.cos(t0), cy + ri * Math.sin(t0)]]
      end
      out
    end

    def self.frame(x0, x1, y0, y1, w)
      [seg(x0, y0, x1, y0, w), seg(x1, y0, x1, y1, w), seg(x1, y1, x0, y1, w), seg(x0, y1, x0, y0, w)]
    end

    def self.rect(x0, x1, y0, y1)
      [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
    end

    # 작은 글자 줄 흉내: 짧은 토막들
    def self.words(x, y, lens, h = 1.3, gap = 2.0)
      out = []
      lens.each { |l| out << rect(x, x + l, y - h / 2.0, y + h / 2.0); x += l + gap }
      out
    end

    # 세기 조절 줄: 왼쪽 끝 작은 고리 + 가는 선 + 오른쪽 끝 글자
    def self.slider(x0, x1, y)
      arc(x0 - 4.0, y, 1.9, 0.8, 0, 360, 14) + [seg(x0, y, x1, y, 0.8)] + words(x1 + 3.0, y, [7.0], 1.6)
    end

    # 유리 위에 보이는 것들 (볼록 다각형 [[x,y],...]). 제품 사진을 보고 맞춘 모양
    #   :band 앞쪽 조작부 띠 · :disp 숫자 표시창 · :mark 선과 표시
    def self.marks(f)
      hw = f[:w] / 2.0; hd = f[:d] / 2.0
      mk = []; disp = []; band = []
      bs = burners(f)
      bh = f[:band].to_f
      if bh > 0
        # 띠도 유리 귀퉁이를 따라 둥글게 (네모로 두면 귀퉁이 밖으로 삐져나온다)
        n = 12
        rr = round_rect(hw - CHAM - 0.6, hd - CHAM - 0.6, CORNER - CHAM - 0.6, n)
        low = rr[(2 * (n + 1))..-1]
        band << (low + [[hw - CHAM - 0.6, -hd + bh], [-hw + CHAM + 0.6, -hd + bh]])
      end
      case f[:style]
      when 'lgdot'
        # 패턴 글라스: 화구마다 점무늬 + 십자선
        bs.each do |cx, cy, r|
          mk << seg(cx - r, cy, cx + r, cy, 0.9) << seg(cx, cy - r, cx, cy + r, 0.9)
          n = (r / 13.0).floor
          (-n..n).each do |ix|
            (-n..n).each do |iy|
              x = ix * 13.0 + 6.5; y = iy * 13.0 + 6.5
              next if Math.hypot(x, y) > r - 4
              mk << rect(cx + x - 1.1, cx + x + 1.1, cy + y - 1.1, cy + y + 1.1)
            end
          end
        end
      else
        # 화구마다 가는 가로선 + 가운데 눈금 + 오른쪽 끝 작은 글자
        bs.each do |cx, cy, r|
          mk << seg(cx - r, cy, cx + r - 16.0, cy, 0.9) << seg(cx, cy - 4.5, cx, cy + 4.5, 0.9)
          mk.concat(words(cx + r - 13.0, cy, [5.0, 6.0], 1.2, 1.5))
        end
      end
      if f[:brand] == 'LG'
        yb = -hd + (bh > 0 ? bh / 2.0 : 30.0)
        # 숫자 줄 0~9 + 밑줄, 그 위 화구 선택 3개, 양옆 작은 글자와 아이콘
        10.times { |i| mk << rect(-112.0 + i * 16.0 - 1.4, -112.0 + i * 16.0 + 1.4, yb - 9.0, yb - 5.0) }
        mk << seg(-118.0, yb - 12.0, 40.0, yb - 12.0, 0.7)
        [-78.0, -52.0, -26.0].each { |x| mk.concat(frame(x - 4.0, x + 4.0, yb + 5.0, yb + 11.0, 0.9)) }
        mk.concat(words(4.0, yb + 8.0, [6.0, 6.0, 6.0], 1.3, 4.0)); mk << seg(2.0, yb + 12.0, 32.0, yb + 12.0, 0.7)
        mk.concat(words(-142.0, yb - 7.0, [9.0], 1.4)); mk.concat(words(-142.0, yb + 8.0, [5.0], 2.4))
        mk.concat(words(58.0, yb - 7.0, [10.0], 1.4))
        [[88.0, yb + 7.0], [88.0, yb - 7.0]].each { |x, y| mk.concat(frame(x - 3.2, x + 3.2, y - 3.2, y + 3.2, 0.9)); mk.concat(words(x + 8.0, y, [7.0, 5.0], 1.2, 1.5)) }
        mk.concat(words(hw - 62.0, hd - 16.0, [22.0, 14.0], 1.3, 2.0))
      else
        # 삼성: 왼쪽 세기 줄 2개 · 가운데 검은 표시창 · 오른쪽 세기 줄과 전원
        mk << seg(-hw + CHAM + 0.6, -hd + bh, hw - CHAM - 0.6, -hd + bh, 1.3)
        y1 = -hd + 74.0; y2 = -hd + 58.0
        mk.concat(slider(-150.0, -66.0, y1)); mk.concat(slider(-150.0, -66.0, y2))
        mk.concat(arc(-184.0, y2, 3.2, 0.8, 0, 360, 16))
        disp << rect(-32.0, 32.0, -hd + 51.0, -hd + 83.0)
        mk.concat(slider(48.0, 132.0, y2)); mk.concat(words(72.0, y1 + 1.0, [16.0, 9.0], 1.3, 2.0)); mk.concat(words(72.0, y1 - 3.0, [12.0], 1.0))
        mk.concat(arc(60.0, y1, 2.4, 0.8, 0, 360, 14))
        mk.concat(arc(146.0, y2, 3.4, 0.9, 125, 415, 16)); mk << seg(146.0, y2 + 0.6, 146.0, y2 + 4.6, 0.9)
        mk.concat(arc(164.0, y2, 3.4, 0.9, 0, 360, 16))
        mk.concat(words(hw - 46.0, -hd + 42.0, [9.0, 8.0], 1.1, 1.5))
        # 유리 위쪽 구석의 작은 안내 글자
        mk.concat(words(-hw + 30.0, hd - 25.0, [26.0, 18.0, 30.0], 1.1, 2.0))
        mk << [[-hw + 20.0, hd - 27.0], [-hw + 26.0, hd - 27.0], [-hw + 23.0, hd - 22.0]]
        mk.concat(words(hw - 50.0, hd - 22.0, [30.0], 1.1)); mk.concat(words(hw - 50.0, hd - 27.0, [22.0, 10.0], 1.0, 1.5))
      end
      { band: band, disp: disp, mark: mk }
    end

    # 표시창 안 숫자 (밝은 색)
    def self.digits(f)
      return [] unless f[:brand] == '삼성'
      hd = f[:d] / 2.0
      y0 = -hd + 58.0
      out = []
      [-22.0, -22.0].each_with_index do |x, i|
        yy = y0 + i * 12.0
        out.concat(frame(x - 2.2, x + 2.2, yy - 4.0, yy + 4.0, 1.1))
      end
      out.concat(words(4.0, y0, [5.0, 4.0, 5.0], 5.0, 1.6))
      out
    end

    # 둥근 귀퉁이 네모 테두리 (반시계)
    def self.round_rect(hw, hd, r, n = 12)
      pts = []
      [[hw - r, hd - r, 0], [-hw + r, hd - r, 90], [-hw + r, -hd + r, 180], [hw - r, -hd + r, 270]].each do |cx, cy, a0|
        (0..n).each { |i| a = (a0 + 90.0 * i / n) * Math::PI / 180.0; pts << [cx + r * Math.cos(a), cy + r * Math.sin(a)] }
      end
      pts
    end

    # 유리판 면들 [[x,y,z],...]: 둥근 귀퉁이 + 윗모서리 모따기
    def self.glass(f)
      hw = f[:w] / 2.0; hd = f[:d] / 2.0
      o = round_rect(hw, hd, CORNER); i = round_rect(hw - CHAM, hd - CHAM, CORNER - CHAM)
      n = o.size
      polys = [o.reverse.map { |x, y| [x, y, 0.0] }, i.map { |x, y| [x, y, GT] }]
      n.times do |k|
        k2 = (k + 1) % n
        polys << [[o[k][0], o[k][1], 0.0], [o[k2][0], o[k2][1], 0.0], [o[k2][0], o[k2][1], GT - CHAM], [o[k][0], o[k][1], GT - CHAM]]
        polys << [[o[k][0], o[k][1], GT - CHAM], [o[k2][0], o[k2][1], GT - CHAM], [i[k2][0], i[k2][1], GT], [i[k][0], i[k][1], GT]]
      end
      polys
    end

    # 상자 [이름, 재질, x0, x1, y0, y1, z0, z1] (mm). 원점 = 타공 가운데, 상판 윗면
    # 본체는 상판 아래로 가려지는 부분이라 단순한 통 하나만 둔다
    def self.boxes(f)
      bw = f[:cw] / 2.0 - 6.0; bd = f[:cd] / 2.0 - 6.0
      [['본체', :body, -bw, bw, -bd, bd, -(f[:h] - GT), 0.0]]
    end

    def self.vents(_f)
      []
    end

    # 한 점에서 한 방향으로 테두리까지 거리 (2D). 없으면 nil
    def self.ray(loop2d, sx, sy, dx, dy)
      best = nil
      loop2d.each_with_index do |a, i|
        b = loop2d[(i + 1) % loop2d.size]
        ex = b[0] - a[0]; ey = b[1] - a[1]
        den = dx * ey - dy * ex
        next if den.abs < 1e-9
        t = ((a[0] - sx) * ey - (a[1] - sy) * ex) / den
        s = ((a[0] - sx) * dy - (a[1] - sy) * dx) / den
        next if t < -1e-6 || s < -1e-6 || s > 1 + 1e-6
        best = t if best.nil? || t < best
      end
      best
    end

    # 타공선에서 상판 테두리까지 거리 { f: 앞, b: 뒤, l: 왼쪽, r: 오른쪽 } (mm)
    def self.dists(loop2d, fam)
      hw = fam[:cw] / 2.0; hd = fam[:cd] / 2.0
      { f: ray(loop2d, 0.0, -hd, 0.0, -1.0), b: ray(loop2d, 0.0, hd, 0.0, 1.0), l: ray(loop2d, -hw, 0.0, -1.0, 0.0), r: ray(loop2d, hw, 0.0, 1.0, 0.0) }
    end

    # 자석: 앞 거리와 왼쪽 거리를 5 단위로, 좌우가 비슷하면 가운데로. 돌려주는 값 = 옮길 양 [du, dv]
    def self.snap(ds)
      du = 0.0; dv = 0.0
      dv = -(ds[:f] - (ds[:f] / SNAP).round * SNAP) if ds[:f]
      if ds[:l] && ds[:r] && (ds[:l] - ds[:r]).abs <= CENTER
        du = (ds[:r] - ds[:l]) / 2.0
      elsif ds[:l]
        du = -(ds[:l] - (ds[:l] / SNAP).round * SNAP)
      end
      [du, dv]
    end

    def self.label(pk = pick)
      f = pk[:fam]
      "#{f[:brand]} 인덕션 #{pk[:code].empty? ? f[:name] : pk[:code]}"
    end

    module Build
      MATS = { glass: nil, body: ['다빈_인덕션_본체', [150, 153, 158]], body2: ['다빈_인덕션_본체 바닥', [118, 121, 126]], dark: ['다빈_인덕션_통풍구', [40, 42, 46]], mark_black: ['다빈_인덕션_표시 (밝은)', [150, 154, 160]], mark_white: ['다빈_인덕션_표시 (어두운)', [96, 100, 106]] }.freeze

      def self.mat(model, name, rgb)
        m = model.materials[name]
        unless m
          m = model.materials.add(name)
          m.color = Sketchup::Color.new(*rgb)
        end
        m
      end

      def self.definition(model, pk)
        f = pk[:fam]
        cn, rgb = COLORS[pk[:color]]
        name = "#{f[:brand]} #{pk[:code].empty? ? f[:name] : pk[:code]} #{cn}"
        d, fresh = DabinAppliance::Builder.take(model, name, 5)
        return d unless fresh
        glass = mat(model, "다빈_인덕션_유리 #{cn}", rgb)
        mark = mat(model, *MATS[pk[:color] == 'white' ? :mark_white : :mark_black])
        g = d.entities.add_group
        mesh = Geom::PolygonMesh.new
        Cook.glass(f).each { |poly| mesh.add_polygon(poly.map { |x, y, z| Geom::Point3d.new(x * MM, y * MM, z * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, glass, glass)
        g.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          next unless fs.size == 2 && (fs[0].normal % fs[1].normal) > 0.9
          ed.soft = true
          ed.smooth = true
        end
        g.name = '유리 상판'
        Cook.boxes(f).each do |nm, mk, x0, x1, y0, y1, z0, z1|
          next if z1 - z0 < 1.0
          g = d.entities.add_group
          fc = g.entities.add_face([[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map { |x, y| Geom::Point3d.new(x * MM, y * MM, z0 * MM) })
          fc.reverse! if fc.normal.z < 0
          fc.pushpull((z1 - z0) * MM)
          m = mat(model, *MATS[mk])
          g.entities.grep(Sketchup::Face).each { |q| q.material = m }
          g.name = nm
        end
        mk = Cook.marks(f)
        white = pk[:color] == 'white'
        bandrgb = if f[:brand] == 'LG' then white ? [216, 208, 196] : [30, 31, 35]
                  else white ? [228, 228, 225] : [30, 31, 35]
                  end
        layers = [[mk[:band], 0.2, mat(model, "다빈_인덕션_조작부 띠 #{cn} #{f[:brand]}", bandrgb), '조작부 띠'],
                  [mk[:mark], 0.4, mark, '화구·조작부 표시'],
                  [mk[:disp], 0.4, mat(model, '다빈_인덕션_표시창', [12, 12, 14]), '표시창'],
                  [Cook.digits(f), 0.6, mat(model, '다빈_인덕션_표시창 숫자', [235, 236, 238]), '표시창 숫자']]
        layers.each do |polys, dz, m, nm|
          next if polys.empty?
          g = d.entities.add_group
          mesh = Geom::PolygonMesh.new
          z = (GT + dz) * MM
          polys.each { |poly| mesh.add_polygon(poly.map { |x, y| Geom::Point3d.new(x * MM, y * MM, z) }) }
          g.entities.add_faces_from_mesh(mesh, 0, m, m)
          g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
          g.name = nm
        end
        vs = Cook.vents(f)
        unless vs.empty?
          g = d.entities.add_group
          mesh = Geom::PolygonMesh.new
          vs.each { |poly| mesh.add_polygon(poly.map { |x, y, z2| Geom::Point3d.new(x * MM, y * MM, z2 * MM) }) }
          dk = mat(model, *MATS[:dark])
          g.entities.add_faces_from_mesh(mesh, 0, dk, dk)
          g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
          g.name = '통풍구'
        end
        d.set_attribute(DICT, 'item', 'cooktop')
        d
      end

      # 상판 뚫기. 뚫었으면 true
      def self.cut(hit, fam)
        face = hit[:face]
        return false unless face && face.valid?
        inv = hit[:ftr].inverse
        owner = hit[:owner]
        if owner.is_a?(Sketchup::Group) && owner.valid? && owner.definition.count_used_instances > 1
          owner.make_unique
        end
        ents = owner && owner.valid? ? owner.definition.entities : face.model.entities
        pts = hit[:cutw].map { |p| p.transform(inv) }
        ctr = hit[:tr].origin.transform(inv)
        top = ents.grep(Sketchup::Face).find do |fc|
          fc.normal.parallel?(hit[:nl]) && fc.normal % hit[:nl] > 0 && ctr.distance_to_plane(fc.plane).abs < 0.01 * MM &&
            fc.classify_point(ctr) == Sketchup::Face::PointInside
        end
        return false unless top
        # 상판 두께: 바로 아래에서 반대쪽을 보는 면까지
        t = nil
        ents.grep(Sketchup::Face).each do |fc|
          next unless fc.normal.parallel?(hit[:nl]) && fc.normal % hit[:nl] < 0
          pr = ctr.project_to_plane(fc.plane)
          dz = (ctr - pr) % hit[:nl]
          next if dz < 0.5 * MM
          next unless [Sketchup::Face::PointInside, Sketchup::Face::PointOnEdge, Sketchup::Face::PointOnVertex].include?(fc.classify_point(pr))
          t = dz if t.nil? || dz < t
        end
        return false unless t
        hole = ents.add_face(pts)
        return false unless hole
        hole.reverse! if hole.normal % hit[:nl] < 0
        hole.pushpull(-t)
        true
      end
    end

    class Tool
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
      def activate
        @ip = Sketchup::InputPoint.new
        @hit = nil
        @pk = Cook.pick
        help
      end

      def help
        Sketchup.status_text = "#{Cook.label(@pk)}: 상판 위에 마우스를 올리고 클릭하세요. Tab = 90도씩 돌리기 (주황 선이 앞, 조작부 쪽). 숫자는 타공선에서 상판 끝까지 거리, 5mm 단위로 붙고 좌우가 비슷하면 가운데로 붙습니다. Esc = 끝내기"
      end

      def resume(view)
        help
        view.invalidate
      end

      def deactivate(view)
        view.invalidate
      end

      def onCancel(_reason, view)
        @hit = nil
        view.invalidate
      end

      def onKeyDown(key, _repeat, _flags, view)
        return unless key == 9
        Sketchup.write_default(DICT, 'cook_rot', (Cook.rot + 1) % 4)
        @hit = find(view)
        view.invalidate
        true
      end

      def find(view)
        f = @ip.face
        return nil unless f
        tr = @ip.transformation
        n = f.normal.transform(tr)
        return nil if n.length.to_f <= 0
        n.normalize!
        return nil if n.z < 0.8
        loopw = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
        pt = @ip.position.project_to_plane([loopw[0], Z_AXIS])
        # 가로 방향 = 상판에서 가장 긴 변. 앞은 카메라 쪽
        best = nil; len = 0.0
        loopw.each_with_index do |a, i|
          v = loopw[(i + 1) % loopw.size] - a
          v.z = 0
          (best = v; len = v.length.to_f) if v.length.to_f > len
        end
        return nil unless best && len > 0
        ex = best.normalize
        ey = Z_AXIS * ex
        cam = view.camera.eye - pt
        cam.z = 0
        cands = [ex, ey, ex.reverse, ey.reverse]          # 90도씩 돈 가로 방향
        base = (0..3).max_by { |i| cam.length.to_f > 0 ? (Z_AXIS * cands[i]).reverse % cam : 0 }
        ex = cands[(base + Cook.rot) % 4]
        ey = Z_AXIS * ex
        fam = @pk[:fam]
        loop2d = lambda { |o| loopw.map { |p| w = p - o; [(w % ex) / MM, (w % ey) / MM] } }
        ds = Cook.dists(loop2d.call(pt), fam)
        du, dv = Cook.snap(ds)
        pt = pt.offset(ex, du * MM) if du != 0
        pt = pt.offset(ey, dv * MM) if dv != 0
        ds = Cook.dists(loop2d.call(pt), fam)
        t = Geom::Transformation.axes(pt, ex, ey, Z_AXIS)
        hw = fam[:cw] / 2.0; hd = fam[:cd] / 2.0
        cutw = [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]].map { |x, y| Geom::Point3d.new(x * MM, y * MM, 0).transform(t) }
        inv = tr.inverse
        ok = cutw.all? { |p| f.classify_point(p.transform(inv)) == Sketchup::Face::PointInside }
        path = @ip.respond_to?(:instance_path) && @ip.instance_path ? @ip.instance_path.to_a : []
        owner = path.reverse.find { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
        { tr: t, face: f, ftr: tr, nl: f.normal, owner: owner, ds: ds, ok: ok, cutw: cutw }
      rescue StandardError => e
        DabinAppliance.log("인덕션 자리 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      def onMouseMove(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        view.invalidate
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[-1500, -1500, -100], [1500, 1500, 200]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit[:tr])) } if @hit
        bb
      end

      def text(view, pt, str, col)
        sc = view.screen_coords(pt)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 6, sc.y - 8, 0), str, color: col, size: 12, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x + 6, sc.y - 8, 0), str)
        end
      end

      # 미리보기: 유리(짙은 면) · 타공선(주황 점선) · 화구 고리 · 앞쪽 조작부(주황 굵은 선) · 상판 끝까지 거리
      def draw(view)
        @ip.draw(view) if @ip && @ip.display?
        return unless @hit
        fam = @pk[:fam]
        at = lambda { |px, py, pz = 1.0| Geom::Point3d.new(px * MM, py * MM, pz * MM).transform(@hit[:tr]) }
        rect = lambda { |hw, hd, z| [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]].map { |q| at.call(q[0], q[1], z) } }
        orange = Sketchup::Color.new(240, 120, 20)
        red = Sketchup::Color.new(215, 50, 40)
        glass = rect.call(fam[:w] / 2.0, fam[:d] / 2.0, GT + 1.0)
        view.line_stipple = ''
        view.drawing_color = @pk[:color] == 'white' ? Sketchup::Color.new(240, 240, 238, 150) : Sketchup::Color.new(30, 32, 38, 150)
        view.draw(GL_POLYGON, glass)
        view.line_width = 2
        view.drawing_color = Sketchup::Color.new(30, 90, 200)
        view.draw(GL_LINE_LOOP, glass)
        view.line_width = 1
        view.drawing_color = Sketchup::Color.new(170, 176, 186)
        Cook.burners(fam).each do |cx, cy, r|
          view.draw(GL_LINES, [at.call(cx - r, cy, GT + 1.5), at.call(cx + r, cy, GT + 1.5), at.call(cx, cy - 8.0, GT + 1.5), at.call(cx, cy + 8.0, GT + 1.5)])
        end
        # 앞 (조작부)
        y = -fam[:d] / 2.0 + (fam[:band].to_f > 0 ? fam[:band].to_f : 46.0)
        view.line_width = 5
        view.drawing_color = orange
        view.draw(GL_LINES, [at.call(-fam[:w] / 2.0 + 6.0, y, GT + 1.5), at.call(fam[:w] / 2.0 - 6.0, y, GT + 1.5)])
        text(view, at.call(0.0, -fam[:d] / 2.0, GT + 1.5), '앞 (조작부)', orange)
        # 타공선
        cut = rect.call(fam[:cw] / 2.0, fam[:cd] / 2.0, GT + 1.5)
        view.line_width = 2
        view.line_stipple = '-'
        view.drawing_color = @hit[:ok] ? orange : red
        view.draw(GL_LINE_LOOP, cut)
        view.line_stipple = ''
        text(view, at.call(-fam[:cw] / 2.0, fam[:cd] / 2.0, GT + 1.5),
             @hit[:ok] ? "타공 #{fam[:cw].round} × #{fam[:cd].round}" : '타공선이 상판 밖으로 나갑니다', @hit[:ok] ? orange : red)
        # 상판 끝까지 거리
        green = Sketchup::Color.new(20, 140, 70)
        hw = fam[:cw] / 2.0; hd = fam[:cd] / 2.0
        ds = @hit[:ds]
        [[:f, 0.0, -hd, 0.0, -1.0, '앞'], [:b, 0.0, hd, 0.0, 1.0, '뒤'], [:l, -hw, 0.0, -1.0, 0.0, '좌'], [:r, hw, 0.0, 1.0, 0.0, '우']].each do |k, sx, sy, dx, dy, nm|
          v = ds[k]
          next unless v && v > 0.5 && v < 5000
          view.line_width = 2
          view.drawing_color = green
          view.draw(GL_LINES, [at.call(sx, sy, 1.0), at.call(sx + dx * v, sy + dy * v, 1.0)])
          text(view, at.call(sx + dx * v / 2.0, sy + dy * v / 2.0, 1.0), "#{nm} #{v.round}", green)
        end
        if ds[:l] && ds[:r] && (ds[:l] - ds[:r]).abs < 0.6
          text(view, at.call(0.0, 0.0, GT + 1.5), '좌우 가운데', green)
        end
      rescue StandardError => e
        DabinAppliance.log("인덕션 미리보기 오류: #{e.class}: #{e.message}")
      end

      def onLButtonDown(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        return unless @hit
        model = Sketchup.active_model
        model.start_operation('인덕션 넣기', true)
        begin
          d = Build.definition(model, @pk)
          did = @pk[:cut] && @hit[:ok] ? Build.cut(@hit, @pk[:fam]) : false
          inst = model.active_entities.add_instance(d, model.edit_transform.inverse * @hit[:tr])
          inst.set_attribute(DICT, 'item', 'cooktop')
          model.commit_operation
          msg = if !@pk[:cut] then '타공 없이 넣었습니다.'
                elsif did then "상판을 #{@pk[:fam][:cw].round} × #{@pk[:fam][:cd].round} 로 뚫고 넣었습니다."
                else '상판은 뚫지 못하고 인덕션만 넣었습니다 (타공선이 상판 밖이거나, 상판 아랫면을 찾지 못함).'
                end
          Sketchup.status_text = "#{Cook.label(@pk)}: #{msg} 계속 클릭하면 더 넣습니다. Esc = 끝내기"
        rescue StandardError => e
          model.abort_operation
          DabinAppliance.log("인덕션 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          UI.messagebox("인덕션을 넣지 못했습니다.\n#{e.message}")
        end
        @hit = nil
        view.invalidate
      end
    end

    module Panel
      def self.icon_data
        pth = File.join(File.dirname(__FILE__), 'icon.png')
        return '' unless File.exist?(pth)
        'data:image/png;base64,' + [File.binread(pth)].pack('m0')
      end

      def self.html
        pk = Cook.pick
        rows = LIST.map { |f| { id: f[:id], brand: f[:brand], name: f[:name], codes: f[:codes], ex: f[:ex], w: f[:w], d: f[:d], h: f[:h], cw: f[:cw], cd: f[:cd], under: f[:under], color: f[:color], band: f[:band].to_f, style: f[:style], burners: Cook.burners(f) } }.to_json
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;display:flex;flex-direction:column}
.head{display:flex;align-items:center;gap:10px;padding:10px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:28px;height:28px}
.head b{font-size:15px}
.head span{font-size:12px;color:#7a8494;margin-left:auto}
.kind{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px;margin-left:8px}
.kind button{border:0;background:transparent;border-radius:7px;padding:6px 14px;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.kind button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.wrap{flex:1;display:flex;gap:14px;padding:12px 16px 0;min-height:0}
.left{width:300px;display:flex;flex-direction:column;min-height:0}
.right{flex:1;display:flex;flex-direction:column;min-height:0;overflow-y:auto}
label{display:block;font-size:12px;color:#5d6877;margin:0 0 5px;font-weight:bold}
input[type=text]{width:100%;border:1px solid #cfd6e0;border-radius:8px;padding:7px 10px;font-size:14px;font-family:inherit;background:#fff;color:#1f2733}
input:focus{outline:2px solid #8fb2f0;border-color:#8fb2f0}
.msg{font-size:12px;margin:5px 0 8px;min-height:17px;color:#7a8494}
.msg.ok{color:#1b7a3d}.msg.no{color:#b5531a}
.grid{flex:1;overflow-y:auto;display:grid;grid-template-columns:repeat(2,1fr);gap:8px;align-content:start;padding:2px 4px 8px 2px}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:8px 6px 7px;cursor:pointer;text-align:center}
.card:hover{border-color:#1f64d6}
.card.on{border:2px solid #1f64d6;background:#eef4ff}
.card svg{display:block;margin:0 auto}
.card b{display:block;font-size:12px;line-height:1.3;margin-top:5px;min-height:31px}
.card span{display:block;font-size:11px;color:#7a8494}
.card em{display:block;font-style:normal;font-size:11px;color:#1f64d6;font-weight:bold;margin-top:2px}
.view{background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:7px 0 0}
#guide{font-size:12.5px;color:#4a5564;line-height:1.65;padding:6px 14px 4px;text-align:left}
.edit{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px 4px;margin-top:9px}
.erow{display:flex;align-items:center;gap:8px;margin-bottom:8px;font-size:13px}
.erow>span{width:62px;flex:none;font-size:12px;color:#5d6877;font-weight:bold}
.seg{display:flex;background:#e3e7ee;border-radius:8px;padding:3px;gap:3px;flex:1}
.seg button{flex:1;border:0;background:transparent;border-radius:6px;padding:5px 0;font-size:12px;font-family:inherit;color:#4a5564;cursor:pointer}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 16px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>가전</b>#{DabinAppliance.kind_bar('cook')}<span>인덕션 고르기 → 확인 → 상판 클릭</span></div>
<div class="wrap">
  <div class="left">
    <label>품번으로 찾기</label>
    <input type="text" id="code" placeholder="예) NZ63D650BXH" value="#{pk[:code]}">
    <div class="msg" id="msg"></div>
    <div class="seg" id="brand" style="flex:none;margin-bottom:8px"></div>
    <div class="grid" id="grid"></div>
  </div>
  <div class="right">
    <div class="view">
      <div class="cap">설치 가이드 · 위에서 본 모양 (아래쪽이 앞, 주황 점선 = 상판 타공)</div>
      <svg id="top" width="470" height="340" viewBox="0 0 470 340"></svg>
      <div class="cap">옆에서 본 모양</div>
      <svg id="side" width="470" height="92" viewBox="0 0 470 92"></svg>
      <div id="guide"></div>
    </div>
    <div class="edit">
      <div class="erow"><span>유리 색</span><div class="seg" id="color"></div></div>
      <div class="erow"><span>상판 타공</span><label style="margin:0;font-weight:normal;font-size:13px;color:#1f2733"><input type="checkbox" id="cut"> 클릭한 상판을 타공 치수대로 같이 뚫기</label></div>
    </div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="ok()">확인</button></div>
<script>
var ROWS=#{rows},sel='#{pk[:fam][:id]}',color='#{pk[:color]}',brand='#{pk[:fam][:brand]}',GT=#{GT};
var COL={black:['블랙','#17181b','#969aa0'],white:['화이트','#ececea','#60646a']};
function el(i){return document.getElementById(i);}
function fam(){for(var i=0;i<ROWS.length;i++)if(ROWS[i].id==sel)return ROWS[i];return ROWS[0];}
function match(c){c=c.toUpperCase().replace(/[^A-Z0-9]/g,'');var b=null,n=0;ROWS.forEach(function(r){r.codes.forEach(function(p){if(c.indexOf(p)==0&&p.length>n){b=r;n=p.length;}});});return b;}
function mini(r,k,ox,oy,c){var s='<rect x="'+(ox-r.w/2*k)+'" y="'+(oy-r.d/2*k)+'" width="'+(r.w*k)+'" height="'+(r.d*k)+'" rx="'+(4*k+1)+'" fill="'+COL[c][1]+'" stroke="#8a93a1" stroke-width="0.8"/>';
  var bc=(c=='white')?(r.brand=='LG'?'#d8d0c4':'#e4e4e1'):'#1e1f23';
  if(r.band>0)s+='<rect x="'+(ox-r.w/2*k+1)+'" y="'+(oy+(r.d/2-r.band)*k)+'" width="'+(r.w*k-2)+'" height="'+(r.band*k-1)+'" fill="'+bc+'"/>';
  var by=oy+(r.d/2-(r.band>0?r.band:46))*k;
  if(r.brand!='LG')s+='<line x1="'+(ox-r.w/2*k)+'" y1="'+by+'" x2="'+(ox+r.w/2*k)+'" y2="'+by+'" stroke="'+COL[c][2]+'" stroke-width="'+Math.max(0.7,1.3*k)+'"/>';
  r.burners.forEach(function(b){var X=ox+b[0]*k,Y=oy-b[1]*k,R=b[2]*k,lw=Math.max(0.6,0.9*k);
    if(r.style=='lgdot'){s+='<circle cx="'+X+'" cy="'+Y+'" r="'+R+'" fill="none" stroke="'+COL[c][2]+'" stroke-width="'+lw+'" stroke-dasharray="1 3"/><line x1="'+X+'" y1="'+(Y-R)+'" x2="'+X+'" y2="'+(Y+R)+'" stroke="'+COL[c][2]+'" stroke-width="'+lw+'"/>';}
    s+='<line x1="'+(X-R)+'" y1="'+Y+'" x2="'+(X+R)+'" y2="'+Y+'" stroke="'+COL[c][2]+'" stroke-width="'+lw+'"/><line x1="'+X+'" y1="'+(Y-5*k-1)+'" x2="'+X+'" y2="'+(Y+5*k+1)+'" stroke="'+COL[c][2]+'" stroke-width="'+lw+'"/>';});
  var my=oy+(r.d/2-(r.band>0?r.band/2:30))*k;
  if(r.brand=='LG'){for(var i=0;i<10;i++)s+='<rect x="'+(ox+(-112+i*16)*k-0.7)+'" y="'+(my+3*k)+'" width="1.4" height="'+Math.max(1.2,4*k)+'" fill="'+COL[c][2]+'"/>';}
  else{s+='<rect x="'+(ox-32*k)+'" y="'+(my-16*k)+'" width="'+(64*k)+'" height="'+(32*k)+'" fill="#0c0c0e"/>';
    [[-150,-66],[48,132]].forEach(function(q){s+='<line x1="'+(ox+q[0]*k)+'" y1="'+(my+8*k)+'" x2="'+(ox+q[1]*k)+'" y2="'+(my+8*k)+'" stroke="'+COL[c][2]+'" stroke-width="0.7"/>';});}
  return s;}
function grid(){var h='';ROWS.filter(function(r){return r.brand==brand;}).forEach(function(r){
  h+='<div class="card'+(r.id==sel?' on':'')+'" data-id="'+r.id+'"><svg width="118" height="104" viewBox="0 0 118 104">'+mini(r,0.185,59,52,r.id==sel?color:r.color)+'</svg><b>'+r.name+'</b><span>'+r.w+' × '+r.d+' × '+r.h+'</span><em>'+r.codes.join(' · ')+'</em></div>';});
  el('grid').innerHTML=h;Array.prototype.forEach.call(el('grid').children,function(c){c.onclick=function(){sel=c.getAttribute('data-id');color=fam().color;render();};});
  var b='';['삼성','LG'].forEach(function(n){b+='<button class="'+(n==brand?'on':'')+'" data-k="'+n+'">'+n+'</button>';});el('brand').innerHTML=b;
  Array.prototype.forEach.call(el('brand').children,function(x){x.onclick=function(){brand=x.getAttribute('data-k');grid();};});}
function dim(x0,y0,x1,y1,t,c,tx,ty,anc){return '<line x1="'+x0+'" y1="'+y0+'" x2="'+x1+'" y2="'+y1+'" stroke="'+c+'" stroke-width="1.2"/><text x="'+tx+'" y="'+ty+'" font-size="12" font-weight="bold" fill="'+c+'" text-anchor="'+(anc||'middle')+'">'+t+'</text>';}
function render(){grid();var r=fam(),k=0.42,ox=235,oy=170,org='#e0761a',blu='#1f64d6',o='';
  o+='<rect x="0" y="0" width="470" height="340" fill="#f3f1ec"/>';
  o+=mini(r,k,ox,oy,color);
  o+='<rect x="'+(ox-r.cw/2*k)+'" y="'+(oy-r.cd/2*k)+'" width="'+(r.cw*k)+'" height="'+(r.cd*k)+'" fill="none" stroke="'+org+'" stroke-width="1.8" stroke-dasharray="7 4"/>';
  var gy=oy+r.d/2*k+20,cy=oy-r.d/2*k-12;
  o+=dim(ox-r.w/2*k,gy,ox+r.w/2*k,gy,'제품 가로 '+r.w,blu,ox,gy+15);
  o+=dim(ox-r.cw/2*k,cy,ox+r.cw/2*k,cy,'타공 가로 '+r.cw,org,ox,cy-6);
  var gx=ox+r.w/2*k+14,cx=ox-r.w/2*k-14;
  o+=dim(gx,oy-r.d/2*k,gx,oy+r.d/2*k,'제품 세로 '+r.d,blu,gx+6,oy+4,'start');
  o+=dim(cx,oy-r.cd/2*k,cx,oy+r.cd/2*k,'타공 세로 '+r.cd,org,cx-6,oy+4,'end');
  o+='<text x="'+ox+'" y="'+(oy+(r.d/2-(r.band>0?r.band:46))*k-5)+'" font-size="11" fill="'+COL[color][2]+'" text-anchor="middle">앞 (조작부)</text>';
  el('top').innerHTML=o;
  var s='',sk=0.62,sx=235,sy=30,T=30;
  s+='<rect x="0" y="0" width="470" height="92" fill="#f3f1ec"/>';
  s+='<rect x="20" y="'+sy+'" width="'+(sx-r.cd/2*sk-20)+'" height="'+(T*sk)+'" fill="#d9d4c8" stroke="#9a968c"/><rect x="'+(sx+r.cd/2*sk)+'" y="'+sy+'" width="'+(450-sx-r.cd/2*sk)+'" height="'+(T*sk)+'" fill="#d9d4c8" stroke="#9a968c"/>';
  s+='<rect x="'+(sx-(r.cd/2-6)*sk)+'" y="'+sy+'" width="'+((r.cd-12)*sk)+'" height="'+((r.h-GT)*sk)+'" fill="#46484c"/>';
  s+='<rect x="'+(sx-r.d/2*sk)+'" y="'+(sy-GT*sk)+'" width="'+(r.d*sk)+'" height="'+(GT*sk)+'" fill="'+COL[color][1]+'" stroke="#8a93a1" stroke-width="0.6"/>';
  s+='<text x="24" y="'+(sy-6)+'" font-size="11" fill="#7a8494">상판</text>';
  s+='<text x="'+sx+'" y="'+(sy+(r.h-GT)*sk+17)+'" font-size="12" font-weight="bold" fill="#4a5564" text-anchor="middle">상판 아래로 약 '+Math.round(r.h-GT)+(r.under?' · 설치장 깊이 최소 '+r.under:'')+'</text>';
  el('side').innerHTML=s;
  var g='<b style="color:'+blu+'">'+r.brand+' '+r.name+'</b> · 제품 '+r.w+' × '+r.d+' × 높이 '+r.h+'<br><b style="color:'+org+'">상판 타공 '+r.cw+' × '+r.cd+'</b> · 유리가 타공선보다 가로 '+((r.w-r.cw)/2)+'씩, 세로 '+((r.d-r.cd)/2)+'씩 걸칩니다<br>';
  g+=(r.brand=='LG'?'LG 표기: 싱크대 타공치수 560 × 65 × 480 (설치장 깊이 최소 65 확보)':'삼성 표기: 권장 타공 560 × 480')+'<br>';
  g+='넣을 때: 타공선에서 상판 끝까지 거리가 앞·뒤·좌·우로 나오고, 5mm 단위로 붙습니다. 좌우가 비슷하면 가운데로 붙습니다.<br><span style="color:#8a93a1">화구 표시와 조작부는 제품 사진을 보고 맞췄습니다 (로고 제외). 유리 두께(상판 위 '+GT+')는 추정값입니다.</span>';
  el('guide').innerHTML=g;
  var c='';['black','white'].forEach(function(n){c+='<button class="'+(n==color?'on':'')+'" data-k="'+n+'">'+COL[n][0]+'</button>';});el('color').innerHTML=c;
  Array.prototype.forEach.call(el('color').children,function(x){x.onclick=function(){color=x.getAttribute('data-k');render();};});}
el('code').oninput=function(){var v=el('code').value.trim(),m=el('msg');if(!v){m.className='msg';m.textContent='';return;}
  var r=match(v);if(r){sel=r.id;brand=r.brand;color=r.color;m.className='msg ok';m.textContent='찾음: '+r.brand+' '+r.name;render();}else{m.className='msg no';m.textContent='맞는 인덕션이 없습니다. 아래에서 직접 고르세요.';}};
function ok(){sketchup.apply(sel,el('code').value.trim(),color,el('cut').checked?'true':'false');}
el('cut').checked=#{pk[:cut] ? 'true' : 'false'};
render();
</script></body></html>
        HTML
      end

      def self.show
        @dlg.close if @dlg && @dlg.visible?
        @dlg = UI::HtmlDialog.new(dialog_title: '가전', preferences_key: 'DabinApplianceCook1',
                                  width: 860, height: 800, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('apply') do |_ctx, fam, code, color, cut|
          f = Cook.find(fam) || LIST[0]
          Sketchup.write_default(DICT, 'cook_fam', f[:id])
          Sketchup.write_default(DICT, 'cook_code', code.to_s.gsub(/[^A-Za-z0-9\-]/, '')[0, 24])
          Sketchup.write_default(DICT, 'cook_color', COLORS.key?(color.to_s) ? color.to_s : f[:color])
          Sketchup.write_default(DICT, 'cook_cut', cut.to_s == 'false' ? 'false' : 'true')
          Sketchup.focus if Sketchup.respond_to?(:focus)          # 확인을 눌러도 창은 닫지 않는다 (넣을 때마다 다시 열지 않게)
          Sketchup.active_model.select_tool(Tool.new)
        end
        dlg.add_action_callback('kind') { |_ctx, k| dlg.close; DabinAppliance.open_kind(k) }
        dlg.add_action_callback('cancel') { |_ctx| dlg.close }
        dlg.set_html(html)
        dlg.center
        dlg.show
      end
    end

    def self.start
      Panel.show
    rescue StandardError => e
      DabinAppliance.log("인덕션 설정창 오류: #{e.class}: #{e.message}")
      UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
    end
  end
end
