# encoding: UTF-8
# 다빈 중문: 개구부 치수에 맞춰 중문을 직접 그린다 (3연동 / 스윙 / 슬라이딩)
module DabinJungmun
  remove_const(:GLASS_TYPES) if const_defined?(:GLASS_TYPES)
  GLASS_TYPES = %w[투명 브론즈 다크그레이 모루 미스트 한지].freeze

  module Kit
    def self.mat(model, name, rgb, alpha = 1.0)
      m = model.materials[name]
      return m if m
      m = model.materials.add(name)
      m.color = Sketchup::Color.new(*rgb)
      m.alpha = alpha
      m
    end

    # 무늬 그림을 입힌 반투명 재질 (size_mm: 그림 한 장이 차지하는 실제 크기)
    def self.textured(model, name, rgb, alpha, file, size_mm)
      m = mat(model, name, rgb, alpha)
      tex = File.join(File.dirname(__FILE__), file)
      if m.texture.nil? && File.exist?(tex)
        begin
          m.texture = tex
          m.texture.size = [size_mm.mm, size_mm.mm]
          m.alpha = alpha
        rescue StandardError
          nil
        end
      end
      m
    end

    # 유리 종류에 맞는 재질. '패널'(불투명 통판)은 재질 없음
    def self.glass_mat(model, type)
      case type
      when '브론즈' then mat(model, 'DB 브론즈유리', [150, 115, 85], 0.35)
      when '다크그레이' then mat(model, 'DB 다크그레이유리', [70, 75, 80], 0.4)
      when '미스트' then mat(model, 'DB 미스트유리', [236, 241, 241], 0.78)
      when '모루' then mat(model, 'DB 모루유리 투명', [232, 242, 244], 0.24)
      when '한지'
        # 한지접합유리: 흰 한지 섬유 무늬가 비치고 빛이 통과하는 반투명 유리
        textured(model, 'DB 한지유리 화이트', [250, 250, 249], 0.72, 'tex_hanji_white.jpg', 600.0)
      when '패널' then nil
      else mat(model, 'DB 투명유리', [225, 238, 242], 0.2)
      end
    end

    # 단면(pts)을 dir 방향으로 len 만큼 밀어서 덩어리 그룹 하나를 만든다
    def self.prism(ents, pts, dir, len, mat, name = nil)
      g = ents.add_group
      face = g.entities.add_face(pts)
      face.pushpull((face.normal % dir) > 0 ? len : -len)
      g.material = mat if mat
      g.name = name if name
      g
    end

    # 덩어리의 한 면에 테두리(pts)를 그리고 안쪽으로 depth 만큼 파낸다
    def self.pocket(ents, pts, inward, depth, mat)
      before = ents.grep(Sketchup::Face)
      face = ents.add_face(pts)
      face.pushpull((face.normal % inward) > 0 ? depth : -depth)
      (ents.grep(Sketchup::Face) - before).each do |f|
        f.material = mat
        f.back_material = mat
      end
    end

    # 바깥 테두리와 안쪽 테두리 사이의 링을 outward 방향으로 돋운다
    def self.ring(ents, outer, inner, outward, thick, mat, name = nil)
      g = ents.add_group
      g.entities.add_face(outer)
      inf = g.entities.add_face(inner)
      inf.erase! if inf && inf.valid?
      of = g.entities.grep(Sketchup::Face).first
      of.pushpull((of.normal % outward) > 0 ? thick : -thick)
      g.material = mat if mat
      g.name = name if name
      g
    end

    # 둥근 봉: pts 를 따라가는 원형 단면 (꺾이는 곳은 pts 에 호를 넣어 둥글게)
    def self.tube(ents, pts, radius, mat, name = nil)
      g = ents.add_group
      ge = g.entities
      path = ge.add_curve(pts)
      circle = ge.add_circle(pts[0], pts[0].vector_to(pts[1]), radius, 16)
      face = ge.add_face(circle)
      face.followme(path)
      ge.grep(Sketchup::Edge).each { |e| e.erase! if e.valid? && e.faces.empty? }
      # 봉의 옆면끼리 만나는 선은 부드럽게 (양 끝 마구리 둘레선은 그대로 둔다)
      ge.grep(Sketchup::Edge).each do |e|
        next unless e.valid? && e.faces.size == 2
        next unless e.faces.all? { |f| f.vertices.size <= 4 }
        e.soft = true
        e.smooth = true
      end
      g.material = mat if mat
      g.name = name if name
      g
    end

    def self.cyl(ents, center, dir, radius, len, mat, name = nil)
      g = ents.add_group
      edges = g.entities.add_circle(center, dir, radius, 20)
      face = g.entities.add_face(edges)
      face.pushpull((face.normal % dir) > 0 ? len : -len)
      g.material = mat if mat
      g.name = name if name
      g
    end
  end

  # ---------------------------------------------------------------
  # 모든 종류가 같이 쓰는 준비 작업과 부품
  # ---------------------------------------------------------------
  module Common
    # 좌표계와 재질, 상자 그리기 도구를 준비한다.
    # x: 클릭한 옆면에서 맞은편으로, f: 클릭한 벽면에서 벽 안쪽으로(앞쪽은 음수), z: 위로 (mm)
    # inset: 개구부 안쪽 테두리 몰딩 두께. 중문은 그만큼 양옆과 위가 줄어든 자리 안에 그려진다
    def self.setup(model, fit, opt, inset = 0.0)
      u = fit[:u]; n = fit[:n]; o = fit[:o]
      yv = Z_AXIS * u
      s = (yv % n) >= 0 ? 1.0 : -1.0
      pm0 = lambda { |x, f, z| Geom::Point3d.new(x.mm, (-s * f).mm, z.mm) }
      pm = lambda { |x, f, z| pm0.call(x + inset, f, z) }
      mk = lambda do |pp|
        lambda do |e, x0, x1, f0, f1, z0, z1, m, name = nil|
          Kit.prism(e, [pp.call(x0, f0, z0), pp.call(x1, f0, z0), pp.call(x1, f1, z0), pp.call(x0, f1, z0)],
                    Z_AXIS, (z1 - z0).mm, m, name)
        end
      end
      bx = mk.call(pm)
      bx0 = mk.call(pm0)
      sw = opt['sw'].to_f
      sw = 25.0 if sw < 15.0 || sw > 60.0
      {
        model: model, fit: fit, opt: opt, u: u, n: n, o: o, yv: yv, s: s, pm: pm, bx: bx,
        xdir: Geom::Vector3d.new(1, 0, 0), fdir: Geom::Vector3d.new(0, -s, 0),
        w: fit[:w].to_f * 25.4 - 2 * inset, h: fit[:h].to_f * 25.4 - inset, t: fit[:t].to_f * 25.4,
        w0: fit[:w].to_f * 25.4, h0: fit[:h].to_f * 25.4, inset: inset, pm0: pm0, bx0: bx0,
        sw: sw, trh: sw, brh: [sw + 20.0, 45.0].max,
        rb: Kit.mat(model, 'DB 고무 가스켓', [8, 8, 8]),
        st: Kit.mat(model, 'DB 헤어라인 스틸 Steel', [172, 172, 176]),
        wh: Kit.mat(model, 'DB 호차', [60, 60, 64])
      }
    end

    # 벽면(fface 위치)에 평평한 벽이 실제로 있는지: side -1 = 앞면, +1 = 뒷면
    def self.wall_at?(c, x, z, fface, side)
      start = Geo.add(c[:o], Geo.vs(c[:u], x.mm.to_f), Geo.vs(c[:n], -(fface + side * 50.0).mm.to_f), Geo.vs(Z_AXIS, z.mm.to_f))
      hp = Detector.ray(c[:model], start, Geo.vs(c[:n], side))
      hp ? (hp.distance(start).to_f - 50.0.mm.to_f).abs <= 3.0.mm.to_f : false
    end

    # 몰딩을 붙일 벽면이 있는 쪽 (왼쪽/오른쪽/위)
    def self.walls(c, back_f)
      res = {}
      [[-1.0, 0.0], [1.0, back_f]].each do |side, fface|
        res[side] = {
          left: wall_at?(c, -12.5, c[:h] / 2.0, fface, side),
          right: wall_at?(c, c[:w] + 12.5, c[:h] / 2.0, fface, side),
          top: wall_at?(c, c[:w] / 2.0, c[:h] + 12.5, fface, side)
        }
      end
      res
    end

    # 옵션에서 정한 안쪽 몰딩 두께 (몰딩을 끄면 0)
    def self.inset_of(opt)
      return 0.0 unless opt['mold']
      v = opt['mold_t'].to_f
      v < 10.0 || v > 120.0 ? 40.0 : v
    end

    # 안쪽 테두리 몰딩: 개구부 안에서 양옆과 위를 두르고, 그 안에 중문이 들어간다
    def self.inner_mould(c, ents, depth)
      m = c[:inset]
      return if m <= 0.0
      w0 = c[:w0]; h0 = c[:h0]; bx0 = c[:bx0]
      g = ents.add_group
      g.name = '테두리 몰딩'
      ge = g.entities
      # 벽과 프레임 사이를 메우는 속 채움 (프레임 깊이만큼)
      bx0.call(ge, 0, m, 0, depth, 0, h0, nil, '몰딩 속채움')
      bx0.call(ge, w0 - m, w0, 0, depth, 0, h0, nil, '몰딩 속채움')
      bx0.call(ge, m, w0 - m, 0, depth, h0 - m, h0, nil, '몰딩 속채움')
      # 앞뒤로 덧대는 몰딩 판: 9mm 돌출, 속채움을 덮고 프레임을 6mm 물고 들어간다 (개구부 안에서만)
      mt = 9.0; lap = 6.0
      [[-mt, 0.0], [depth, depth + mt]].each do |f0, f1|
        bx0.call(ge, 0, m + lap, f0, f1, 0, h0, nil, '몰딩 세로')
        bx0.call(ge, w0 - m - lap, w0, f0, f1, 0, h0, nil, '몰딩 세로')
        bx0.call(ge, m + lap, w0 - m - lap, f0, f1, h0 - m - lap, h0, nil, '몰딩 가로')
      end
    end

    # (예전 방식) 벽면 몰딩: 벽면에서 9mm 나오고 벽을 25mm 덮는다. 벽면이 없는 쪽은 생략
    def self.moulding(c, ents, walls, back_f, sides = [-1.0, 1.0])
      return unless c[:opt]['mold']
      w = c[:w]; h = c[:h]; bx = c[:bx]
      mold = ents.add_group
      mold.name = '테두리 몰딩'
      me = mold.entities
      cv = 25.0; lap = 6.0; mt = 9.0
      sides.each do |side|
        f0, f1 = side < 0 ? [-mt, 0.0] : [back_f, back_f + mt]
        ok = walls[side]
        ztop = ok[:top] ? h + cv : h
        bx.call(me, -cv, lap, f0, f1, 0, ztop, nil, '몰딩 세로') if ok[:left]
        bx.call(me, w - lap, w + cv, f0, f1, 0, ztop, nil, '몰딩 세로') if ok[:right]
        bx.call(me, ok[:left] ? lap : 0.0, ok[:right] ? w - lap : w, f0, f1, h - lap, h + cv, nil, '몰딩 가로') if ok[:top]
      end
      mold.erase! if me.length == 0
    end

    # 모루유리: 세로 물결 골이 있는 투명 유리 (골 간격 약 10mm, 앞뒤 양면).
    # 골 사이 선은 모두 숨기고 면을 부드럽게 이어서, 선 없이 빛의 굴곡으로만 골이 보이게 한다
    def self.fluted(ents, pm, xa, xb, tc, z0, z1, mat)
      n = [((xb - xa) / 10.0).round, 1].max
      pitch = (xb - xa) / n.to_f
      seg = 6
      front = []; back = []
      n.times do |k|
        seg.times do |j|
          tt = j / seg.to_f
          x = xa + (k + tt) * pitch
          bulge = 1.6 * (1.0 - Math.cos(2.0 * Math::PI * tt)) / 2.0
          front << pm.call(x, tc - 1.5 - bulge, z0)
          back << pm.call(x, tc + 1.5 + bulge, z0)
        end
      end
      front << pm.call(xb, tc - 1.5, z0)
      back << pm.call(xb, tc + 1.5, z0)
      g = Kit.prism(ents, front + back.reverse, Z_AXIS, (z1 - z0).mm, mat, '모루유리')
      vert = g.entities.grep(Sketchup::Edge).select { |e| e.line[1].parallel?(Z_AXIS) }
      xs = vert.map { |e| e.start.position.x.to_f }
      lo = xs.min; hi = xs.max
      tol = 0.2.mm.to_f
      vert.each do |e|
        x = e.start.position.x.to_f
        next if (x - lo).abs < tol || (x - hi).abs < tol   # 유리 양 끝 모서리만 남긴다
        e.soft = true
        e.smooth = true
      end
      g
    end

    # 유리 칸 하나: 유리(또는 통판), 둘레 가스켓, 간살
    def self.zone(c, pe, xa, xb, za, zc, tc, gtype, with_muntin)
      bx = c[:bx]; opt = c[:opt]; rb = c[:rb]
      gm = Kit.glass_mat(c[:model], gtype)
      if gtype == '패널'
        bx.call(pe, xa - 8, xb + 8, tc - 4, tc + 4, za - 8, zc + 8, nil, '통판')
      elsif gtype == '모루'
        fluted(pe, c[:pm], xa - 8, xb + 8, tc, za - 8, zc + 8, gm)
      else
        bx.call(pe, xa - 8, xb + 8, tc - 2.5, tc + 2.5, za - 8, zc + 8, gm, '유리')
      end
      unless gtype == '패널'
        [[tc - 5.5, tc - 2.5], [tc + 2.5, tc + 5.5]].each do |g0, g1|
          bx.call(pe, xa, xa + 3, g0, g1, za, zc, rb, '가스켓')
          bx.call(pe, xb - 3, xb, g0, g1, za, zc, rb, '가스켓')
          bx.call(pe, xa + 3, xb - 3, g0, g1, zc - 3, zc, rb, '가스켓')
          bx.call(pe, xa + 3, xb - 3, g0, g1, za, za + 3, rb, '가스켓')
        end
      end
      return unless with_muntin
      mode = opt['muntin'].to_s
      nv = [[opt['muntin_v'].to_i, 1].max, 60].min
      nh = [[opt['muntin_h'].to_i, 1].max, 60].min
      if %w[v grid].include?(mode)
        (1..nv).each do |k|
          x = xa + (xb - xa) * k / (nv + 1.0)
          bx.call(pe, x - 7.5, x + 7.5, tc - 7.0, tc + 7.0, za, zc, nil, '간살 세로')
        end
      end
      if %w[h grid].include?(mode)
        (1..nh).each do |k|
          z = za + (zc - za) * k / (nh + 1.0)
          bx.call(pe, xa, xb, tc - 6.5, tc + 6.5, z - 7.5, z + 7.5, nil, '간살 가로')
        end
      end
    end

    # 문짝 하나: 틀 + 가로바 + 유리 + 간살. 반환: [왼쪽 세로틀 그룹, 오른쪽 세로틀 그룹]
    def self.leaf(c, pe, x0, x1, zb, zt, tc, pt)
      bx = c[:bx]; opt = c[:opt]; sw = c[:sw]; trh = c[:trh]; brh = c[:brh]
      fa = tc - pt / 2.0; fb = tc + pt / 2.0
      left = bx.call(pe, x0, x0 + sw, fa, fb, zb, zt, nil, '세로틀')
      right = bx.call(pe, x1 - sw, x1, fa, fb, zb, zt, nil, '세로틀')
      bx.call(pe, x0 + sw, x1 - sw, fa, fb, zt - trh, zt, nil, '윗틀')
      bx.call(pe, x0 + sw, x1 - sw, fa, fb, zb, zb + brh, nil, '아랫틀')
      xa = x0 + sw; xb = x1 - sw
      gz0 = zb + brh; gz1 = zt - trh
      if opt['bar']
        bar_h = [[opt['bar_h'].to_f, gz0 + 150.0].max, gz1 - 150.0].min
        half = sw / 2.0
        bx.call(pe, xa, xb, fa, fb, bar_h - half, bar_h + half, nil, '하부 가로바')
        zone(c, pe, xa, xb, gz0, bar_h - half, tc, opt['glass_bottom'].to_s, opt['muntin_zone'].to_s == 'all')
        zone(c, pe, xa, xb, bar_h + half, gz1, tc, opt['glass_top'].to_s, true)
      else
        zone(c, pe, xa, xb, gz0, gz1, tc, opt['glass_top'].to_s, true)
      end
      [left, right]
    end

    # 손잡이. stile: 손잡이를 달 세로틀 그룹, hx: 손잡이 중심 x, both: 세로 바를 앞뒤 모두 달지
    def self.handle(c, pe, stile, hx, tc, pt, both)
      pm = c[:pm]; bx = c[:bx]; st = c[:st]; fdir = c[:fdir]; sw = c[:sw]
      fa = tc - pt / 2.0; fb = tc + pt / 2.0
      hz = 1000.0
      back = Geom::Vector3d.new(-fdir.x, -fdir.y, -fdir.z)
      case c[:opt]['handle'].to_s
      when 'pocket'
        hr = [[sw / 2.0 - 4.5, 5.0].max, 8.0].min
        shape = lambda do |f, r, l|
          pts = []
          (0..12).each { |k| a = Math::PI * k / 12.0; pts << pm.call(hx + r * Math.cos(a), f, hz + l + r * Math.sin(a)) }
          (0..12).each { |k| a = Math::PI + Math::PI * k / 12.0; pts << pm.call(hx + r * Math.cos(a), f, hz - l + r * Math.sin(a)) }
          pts
        end
        [[fa, fdir, back], [fb, back, fdir]].each do |f, inward, outward|
          Kit.pocket(stile.entities, shape.call(f, hr, 82.0), inward, 8.mm, st)
          Kit.ring(pe, shape.call(f, hr + 2.0, 82.0), shape.call(f, hr, 82.0), outward, 1.2.mm, st, '손잡이 테두리')
        end
      when 'lbar'
        # ㄱ자 손잡이: 문에서 수평으로 나온 뒤 둥글게 꺾여 아래로 내려오는 둥근 봉
        out = 45.0; rr = 14.0; grip = 210.0; top = 1110.0
        faces = both ? [[fa, -1.0], [fb, 1.0]] : [[fa, -1.0]]
        faces.each do |f, sgn|
          pts = [pm.call(hx, f, top), pm.call(hx, f + sgn * (out - rr), top)]
          (1..8).each do |k|
            a = (Math::PI / 2.0) * k / 8.0
            pts << pm.call(hx, f + sgn * (out - rr + rr * Math.sin(a)), top - rr + rr * Math.cos(a))
          end
          pts << pm.call(hx, f + sgn * out, top - rr - grip)
          Kit.tube(pe, pts, 7.mm, st, '손잡이')
          Kit.cyl(pe, pm.call(hx, f, top), sgn < 0 ? back : fdir, 15.mm, 3.mm, st, '손잡이 받침')
          Kit.cyl(pe, pm.call(hx, f + sgn * out, top - rr - grip), Z_AXIS, 7.mm, 2.mm, st, '손잡이 끝마개')
        end
      when 'bar'
        faces = both ? [[fa, -1.0], [fb, 1.0]] : [[fa, -1.0]]
        faces.each do |f, sgn|
          [850.0, 1150.0].each do |bz|
            Kit.cyl(pe, pm.call(hx, f, bz), sgn < 0 ? back : fdir, 5.mm, 6.mm, st, '손잡이 다리')
          end
          f0, f1 = sgn < 0 ? [f - 14, f - 6] : [f + 6, f + 14]
          bx.call(pe, hx - 6, hx + 6, f0, f1, 800, 1200, st, '손잡이')
        end
      end
    end

    # 그룹을 제자리에 놓고 이름·속성을 붙인다
    def self.finish(c, door, name, type)
      u = c[:u]; yv = c[:yv]; o = c[:o]
      door.transformation = Geom::Transformation.new([u.x.to_f, u.y.to_f, u.z.to_f, 0.0,
                                                      yv.x.to_f, yv.y.to_f, yv.z.to_f, 0.0,
                                                      0.0, 0.0, 1.0, 0.0,
                                                      o.x.to_f, o.y.to_f, o.z.to_f, 1.0])
      door.name = name
      door.set_attribute(DICT, 'door', type)
      door.set_attribute(DICT, 'open', false)
    end

    def self.fail(model, what, e)
      model.abort_operation
      DabinJungmun.log("#{what} 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(6).join(' | ')}")
      UI.messagebox("중문을 넣지 못했습니다.\n#{e.class}: #{e.message}")
      false
    end
  end

  # ---------------------------------------------------------------
  # 3연동 슬라이딩
  # ---------------------------------------------------------------
  module Slide3
    JT = 30.0      # 세로 프레임 폭
    D = 110.0      # 프레임 깊이
    HH = 45.0      # 상부 프레임 높이
    CH_D = 25.0    # 상부 레일 홈 깊이
    PT = 22.0      # 문짝 두께
    TRACKS = [25.0, 55.0, 85.0]  # 레일 중심 (앞면에서의 깊이)
    MIN_W = 600.0

    def self.build(model, fit, opt)
      c = Common.setup(model, fit, opt, Common.inset_of(opt))
      w = c[:w]; h = c[:h]; t = c[:t]; bx = c[:bx]; pm = c[:pm]; sw = c[:sw]; st = c[:st]
      if w < MIN_W
        UI.messagebox("3연동 중문은 몰딩을 뺀 안쪽 폭이 #{MIN_W.to_i} 이상이어야 합니다. (지금 #{w.round})")
        return false
      end
      model.start_operation('중문 넣기', true)
      door = model.entities.add_group
      ents = door.entities
      Common.inner_mould(c, ents, D)

      frame = ents.add_group
      frame.name = '프레임'
      fe = frame.entities
      zh = h - HH
      bx.call(fe, 0, JT, 0, D, 0, zh, nil, '세로 프레임')
      bx.call(fe, w - JT, w, 0, D, 0, zh, nil, '세로 프레임')
      cw = PT + 4.0
      prof = [[0, zh], [0, h], [D, h], [D, zh]]
      TRACKS.sort.reverse.each do |tc|
        prof << [tc + cw / 2, zh] << [tc + cw / 2, zh + CH_D] << [tc - cw / 2, zh + CH_D] << [tc - cw / 2, zh]
      end
      Kit.prism(fe, prof.map { |f, z| pm.call(0, f, z) }, c[:xdir], w.mm, nil, '상부 레일 프레임')
      prof = [[0, 0], [D, 0], [D, 4]]
      TRACKS.sort.reverse.each do |tc|
        prof << [tc + 3, 4] << [tc + 3, 9] << [tc - 3, 9] << [tc - 3, 4]
      end
      prof << [0, 4]
      Kit.prism(fe, prof.map { |f, z| pm.call(JT, f, z) }, c[:xdir], (w - 2 * JT).mm, st, '하부 레일')
      TRACKS.each do |tc|
        bx.call(fe, JT, w - JT, tc - 4, tc + 4, zh + CH_D - 3, zh + CH_D, st, '상부 레일')
      end
      [[w - JT - 4, w - JT, TRACKS[0]], [JT, JT + 4, TRACKS[2]]].each do |xa, xb, tc|
        bx.call(fe, xa, xb, tc - PT / 2 - 5, tc - PT / 2 - 2, 9, zh, nil, '받이 날개')
        bx.call(fe, xa, xb, tc + PT / 2 + 2, tc + PT / 2 + 5, 9, zh, nil, '받이 날개')
      end

      pw = (w - 2 * JT + 2 * sw) / 3.0
      zb = 14.0
      zt = zh + 18.0
      3.times do |i|
        tc = TRACKS[2 - i]          # 손잡이 달린 문짝(i=2)이 맨 앞 레일
        fa = tc - PT / 2; fb = tc + PT / 2
        x0 = JT + i * (pw - sw); x1 = x0 + pw
        pg = ents.add_group
        pg.name = "문짝 #{i + 1}"
        pe = pg.entities
        _left, right = Common.leaf(c, pe, x0, x1, zb, zt, tc, PT)
        [x0 + 90, x1 - 90].each do |xr|
          Kit.cyl(pe, pm.call(xr, tc - 3, 16), c[:fdir], 7.mm, 6.mm, c[:wh], '호차')
        end
        bx.call(pe, x1 - 10, x1 - 2, fa - 6, fa, zb + 20, zt - 20, nil, '연동 걸쇠') if i < 2
        bx.call(pe, x0 + 2, x0 + 10, fb, fb + 6, zb + 20, zt - 20, nil, '연동 걸쇠') if i > 0
        if i == 2
          hr = [[sw / 2.0 - 4.5, 5.0].max, 8.0].min
          hx = c[:opt]['handle'].to_s == 'pocket' ? x1 - sw + hr + 2.5 : x1 - sw / 2.0
          Common.handle(c, pe, right, hx, tc, PT, false)
        end
        pg.set_attribute(DICT, 'slide_dx', (-(i * (pw - sw))).mm.to_f) if i > 0
      end

      Common.finish(c, door, '3연동 중문', 'slide3')
      model.commit_operation
      DabinJungmun.log("3연동 넣기 완료: 폭 #{w.round} 높이 #{h.round} 벽 #{t.round}")
      true
    rescue StandardError => e
      Common.fail(model, '3연동', e)
    end
  end

  # ---------------------------------------------------------------
  # 스윙(여닫이) 중문: 외짝 / 양개 대칭 / 양개 비대칭
  # ---------------------------------------------------------------
  module Swing
    JT = 30.0      # 세로 프레임 폭
    FD = 55.0      # 프레임 깊이 (벽두께와 무관하게 고정)
    HH = 40.0      # 상부 프레임 높이
    PT = 36.0      # 문짝 두께
    DF = 4.0       # 프레임 앞면에서 문짝 앞면까지
    GAP = 3.0      # 문짝 둘레 틈
    HGAP = 8.0     # 피벗 힌지 쪽 틈 (문짝이 돌 때 프레임에 닿지 않게)
    PIV = 18.0     # 문짝 끝에서 피벗 축까지 (문짝 두께의 절반)
    MIN_W = 500.0
    ANGLE = 80.0

    # 문짝 배치: [{x0:, x1:, hinge: :left/:right}] (프레임 안쪽 기준, mm)
    def self.layout(w, kind)
      a = JT + HGAP
      case kind.to_s
      when 'double'
        b = w - JT - HGAP
        mid = (a + b) / 2.0
        [{ x0: a, x1: mid - GAP / 2, hinge: :left }, { x0: mid + GAP / 2, x1: b, hinge: :right }]
      when 'asym'
        b = w - JT - HGAP
        cut = a + (b - a) * 0.68
        [{ x0: a, x1: cut - GAP / 2, hinge: :left }, { x0: cut + GAP / 2, x1: b, hinge: :right }]
      else
        [{ x0: a, x1: w - JT - GAP, hinge: :left }]
      end
    end

    def self.build(model, fit, opt)
      c = Common.setup(model, fit, opt, Common.inset_of(opt))
      w = c[:w]; h = c[:h]; t = c[:t]; bx = c[:bx]; pm = c[:pm]; sw = c[:sw]; st = c[:st]; s = c[:s]
      if w < MIN_W
        UI.messagebox("스윙 중문은 몰딩을 뺀 안쪽 폭이 #{MIN_W.to_i} 이상이어야 합니다. (지금 #{w.round})")
        return false
      end
      model.start_operation('중문 넣기', true)
      door = model.entities.add_group
      ents = door.entities
      Common.inner_mould(c, ents, FD)

      frame = ents.add_group
      frame.name = '프레임'
      fe = frame.entities
      zh = h - HH
      bx.call(fe, 0, JT, 0, FD, 0, zh, nil, '세로 프레임')
      bx.call(fe, w - JT, w, 0, FD, 0, zh, nil, '세로 프레임')
      bx.call(fe, 0, w, 0, FD, zh, h, nil, '상부 프레임')

      zb = 8.0
      zt = zh - GAP
      tc = DF + PT / 2.0
      leaves = layout(w, opt['swing_layout'])
      leaves.each_with_index do |lf, i|
        x0 = lf[:x0]; x1 = lf[:x1]
        left_hinge = lf[:hinge] == :left
        # 피벗 힌지 (위·아래): 문짝 틀 속에 심긴 축만 보이고, 바닥과 상부에는 낮고 둥근 받침만 둔다
        xp = left_hinge ? x0 + PIV : x1 - PIV
        Kit.cyl(fe, pm.call(xp, tc, 0), Z_AXIS, 16.mm, 2.mm, st, '플로어 힌지 받침')
        Kit.cyl(fe, pm.call(xp, tc, 2), Z_AXIS, 7.mm, (zb - 2).mm, st, '플로어 힌지 축')
        Kit.cyl(fe, pm.call(xp, tc, zh - 2), Z_AXIS, 16.mm, 2.mm, st, '상부 힌지 받침')
        Kit.cyl(fe, pm.call(xp, tc, zt), Z_AXIS, 7.mm, (zh - 2 - zt).mm, st, '상부 힌지 축') if zh - 2 - zt > 0.2
        pg = ents.add_group
        pg.name = "문짝 #{i + 1}"
        pe = pg.entities
        left, right = Common.leaf(c, pe, x0, x1, zb, zt, tc, PT)
        # 손잡이는 경첩 반대쪽 세로틀에. 비대칭의 작은 문짝에는 달지 않는다
        if !(opt['swing_layout'].to_s == 'asym' && i == 1)
          stile = left_hinge ? right : left
          hx = left_hinge ? x1 - sw / 2.0 : x0 + sw / 2.0
          Common.handle(c, pe, stile, hx, tc, PT, true)
        end
        # 회전축: 힌지 쪽 끝에서 안으로 들어온 피벗 축. 앞쪽(클릭한 벽면 쪽)으로 열린다
        axis = pm.call(xp, tc, 0)
        sign = (left_hinge ? 1.0 : -1.0) * s
        pg.set_attribute(DICT, 'rot', [axis.x.to_f, axis.y.to_f, axis.z.to_f, sign * ANGLE])
      end

      Common.finish(c, door, '스윙 중문', 'swing')
      model.commit_operation
      DabinJungmun.log("스윙 넣기 완료: 폭 #{w.round} 높이 #{h.round} 벽 #{t.round} 형태 #{opt['swing_layout']}")
      true
    rescue StandardError => e
      Common.fail(model, '스윙', e)
    end
  end

  # ---------------------------------------------------------------
  # 슬라이딩 중문: 벽면에 레일을 달아 벽 앞으로 밀어 여는 방식 (1짝 / 2짝)
  # ---------------------------------------------------------------
  module Slide
    PT = 36.0      # 문짝 두께
    GW = 8.0       # 벽면과 문짝 사이 틈
    OVL = 30.0     # 문짝이 개구부 옆을 덮는 폭
    TOP = 20.0     # 문짝이 개구부 위를 덮는 높이
    TRK_H = 54.0   # 상부 레일 높이
    TRK_D = 50.0   # 상부 레일 깊이
    MIN_W = 500.0

    # 문짝 배치: [{x0:, x1:, dx:(열릴 때 이동), handle: :left/:right}] (mm)
    def self.layout(w, count)
      if count.to_i == 2
        mid = w / 2.0
        [{ x0: -OVL, x1: mid - 1.0, dx: -mid, handle: :right },
         { x0: mid + 1.0, x1: w + OVL, dx: mid, handle: :left }]
      else
        [{ x0: -OVL, x1: w + OVL, dx: -w, handle: :right }]
      end
    end

    # 레일(=문이 움직이는 범위)의 x 범위
    def self.track_range(w, count)
      lv = layout(w, count)
      xs = lv.flat_map { |l| [l[:x0], l[:x1], l[:x0] + l[:dx], l[:x1] + l[:dx]] }
      [xs.min - 20.0, xs.max + 20.0]
    end

    # 문 앞쪽 천장 높이(mm, 바닥 기준). 천장이 없으면 nil
    def self.ceiling_mm(model, fit)
      start = Geo.add(fit[:o], Geo.vs(fit[:u], fit[:w].to_f / 2.0), Geo.vs(fit[:n], 26.0.mm.to_f), Geo.vs(Z_AXIS, 100.0.mm.to_f))
      hp = Detector.ray(model, start, Z_AXIS)
      hp ? (hp.z.to_f - fit[:o].z.to_f) * 25.4 : nil
    rescue StandardError
      nil
    end

    # 천장을 숨겨 놓았을 때(숨김 또는 꺼 둔 태그)의 천장 높이
    def self.hidden_ceiling_mm(model, fit)
      q = Geo.add(fit[:o], Geo.vs(fit[:u], fit[:w].to_f / 2.0), Geo.vs(fit[:n], 26.0.mm.to_f))
      z = Detector.hidden_ceiling(model, q, fit[:o].z.to_f + 1000.0.mm.to_f)
      z ? (z - fit[:o].z.to_f) * 25.4 : nil
    rescue StandardError
      nil
    end

    # 문짝 윗선과 레일 위치: [문짝 위 끝(mm), :ceiling 또는 :wall]
    # 천장 부착이면 레일 윗면이 천장에 닿고 문짝은 그 바로 아래까지 올라간다
    def self.door_top(model, fit, opt)
      h = fit[:h].to_f * 25.4
      # 높이를 꼭지점으로 찍어서 정했으면(천장 자동이 아니면) 레일 윗면을 그 찍은 높이에서 끝낸다
      # 천장 매립: 레일 아랫면이 천장면과 같고(레일은 천장 속), 문짝은 천장 바로 아래까지 올라간다
      if opt['slide_mount'].to_s == 'recess'
        return [h - 4.0, :recess] if fit[:free]
        ch = ceiling_mm(model, fit) || hidden_ceiling_mm(model, fit)
        return [ch - 4.0, :recess] if ch && ch >= h - 1.0 && ch <= 4000.0
        return [h + TOP, :wall]
      end
      return [h - TRK_H - 4.0, :ceiling] if fit[:free] && opt['slide_mount'].to_s != 'wall'
      if opt['slide_mount'].to_s != 'wall'
        ch = ceiling_mm(model, fit)
        return [ch - TRK_H - 4.0, :ceiling] if ch && ch >= h - 1.0 && ch <= 4000.0
      end
      [h + TOP, :wall]
    end

    # 문이 열려 들어갈 옆 벽이 있는지: {left: true/false, right: true/false}
    def self.space(model, fit, opt)
      # 미리보기 중에 불리므로 모델을 건드리지 않게 필요한 값만 쓴다
      c = { model: model, o: fit[:o], u: fit[:u], n: fit[:n] }
      w = fit[:w].to_f * 25.4; h = fit[:h].to_f * 25.4
      xa, xb = track_range(w, opt['slide_count'])
      res = { left: true, right: true }
      res[:left] = Common.wall_at?(c, xa + 40.0, h / 2.0, 0.0, -1.0) && Common.wall_at?(c, (xa - OVL) / 2.0, h / 2.0, 0.0, -1.0)
      if opt['slide_count'].to_i == 2
        res[:right] = Common.wall_at?(c, xb - 40.0, h / 2.0, 0.0, -1.0) && Common.wall_at?(c, (xb + w + OVL) / 2.0, h / 2.0, 0.0, -1.0)
      end
      res
    rescue StandardError
      { left: true, right: true }
    end

    # 중문 그룹 안 좌표를 모델 좌표로 옮기는 변환 (Common.finish 와 같다)
    def self.world(c)
      u = c[:u]; yv = c[:yv]; o = c[:o]
      Geom::Transformation.new([u.x.to_f, u.y.to_f, u.z.to_f, 0.0, yv.x.to_f, yv.y.to_f, yv.z.to_f, 0.0,
                                0.0, 0.0, 1.0, 0.0, o.x.to_f, o.y.to_f, o.z.to_f, 1.0])
    end

    # 천장 매립: 레일 자리 바로 위의 천장(아랫면이 레일 아랫면 높이 r0 와 같은 면)이 들어 있는 객체를 찾는다
    def self.ceiling_slot(model, c, xa, xb, r0)
      wt = world(c)
      probe = c[:pm].call((xa + xb) / 2.0, -TRK_D / 2.0, r0).transform(wt)
      pt = Geom::Point3d.new(probe.x, probe.y, probe.z - 30.0.mm)
      20.times do
        hit = model.raytest([pt, Z_AXIS])
        break unless hit
        path = hit[1] || []
        if path.any? { |e| Detector.door_part?(e) }
          pt = Geom::Point3d.new(hit[0].x, hit[0].y, hit[0].z + 0.1.mm)
          next
        end
        break unless path.last.is_a?(Sketchup::Face) && (hit[0].z - probe.z).abs < 3.0.mm
        return { path: path[0...-1], probe: Geom::Point3d.new(probe.x, probe.y, hit[0].z) }
      end
      # 천장이 안 보여도(숨김 또는 꺼 둔 태그) 그 자리에 천장 면이 있으면 찾는다
      Detector.forget_flats
      Detector.hidden_flats(model).each do |f, tr, z|
        next unless f.valid? && (z - probe.z.to_f).abs < 3.0.mm
        q = Geom::Point3d.new(probe.x, probe.y, z)
        next unless f.classify_point(tr.inverse * q) == Sketchup::Face::PointInside
        return { face: f, tr: tr, probe: q, hidden: true }
      end
      nil
    rescue StandardError
      nil
    end

    # 천장 매립: 찾아 둔 천장 객체의 아랫면에 레일 크기만큼 홈을 판다. 결과를 글로 돌려준다
    def self.carve(model, c, slot, xa, xb, r0)
      return '그 높이에 천장이 없어 홈을 파지 못했습니다' unless slot
      if slot[:face]
        # 안 보이는 천장: 찾아 둔 면이 들어 있는 객체에 바로 판다
        par = slot[:face].parent
        return '천장이 잠겨 있어 홈을 파지 못했습니다' if par.respond_to?(:instances) && par.instances.any? { |e| e.locked? }
        tr = slot[:tr]
        ents = par.entities
      else
        path = slot[:path]
        cont = path.last
        return '천장이 잠겨 있어 홈을 파지 못했습니다' if path.any? { |e| e.respond_to?(:locked?) && e.locked? }
        cont.make_unique if cont.is_a?(Sketchup::Group)
        tr = Geom::Transformation.new
        path.each { |e| tr *= e.transformation }
        ents = cont.nil? ? model.entities : (cont.respond_to?(:definition) ? cont.definition.entities : cont.entities)
      end
      inv = tr.inverse
      up = Z_AXIS.transform(inv); up.normalize!
      probe = slot[:probe].transform(inv)
      inside = [Sketchup::Face::PointInside, Sketchup::Face::PointOnEdge, Sketchup::Face::PointOnVertex]
      flat = ents.grep(Sketchup::Face).select { |f| (f.normal % up).abs > 0.999 }
      face = flat.find { |f| f.classify_point(probe) == Sketchup::Face::PointInside }
      return '천장 면을 찾지 못해 홈을 파지 못했습니다' unless face
      wt = world(c)
      z = slot[:probe].z
      pts = [[xa - 5.0, 0.0], [xb + 5.0, 0.0], [xb + 5.0, -TRK_D - 1.5], [xa - 5.0, -TRK_D - 1.5]].map do |x, f|
        q = c[:pm].call(x, f, r0).transform(wt)
        Geom::Point3d.new(q.x, q.y, z).transform(inv)
      end
      return '레일 자리가 천장 밖으로 나가서 홈을 파지 못했습니다' unless pts.all? { |q| inside.include?(face.classify_point(q)) }
      # 천장 두께: 바로 위에 있는 윗면까지의 거리 (없으면 면 한 장짜리 천장)
      depth = (TRK_H + 1.5).mm.to_f
      above = flat.select { |f| ((f.vertices[0].position - probe) % up) > 0.5.mm && inside.include?(f.classify_point(probe.offset(up, (f.vertices[0].position - probe) % up))) }
                  .map { |f| (f.vertices[0].position - probe) % up }.min
      want = pts[0].distance(pts[1]) * pts[1].distance(pts[2])
      ax = pts[1] - pts[0]; ay = pts[3] - pts[0]; lx = ax.length.to_f; ly = ay.length.to_f; ax.normalize!; ay.normalize!
      # 레일 자리 안에 온전히 들어 있는, 천장 아랫면 높이의 면들
      within = lambda do
        ents.grep(Sketchup::Face).select do |f|
          (f.normal % up).abs > 0.999 && ((f.vertices[0].position - probe) % up).abs < 0.1.mm &&
            f.vertices.all? do |v|
              d = v.position - pts[0]
              a = d % ax; b = d % ay
              a > -0.1.mm && a < lx + 0.1.mm && b > -0.1.mm && b < ly + 0.1.mm
            end
        end
      end
      # 레일 자리 테두리를 선으로 그어 천장 면을 나눈다 (선으로 그어야 겹친 면이 생기지 않고 제대로 나뉜다)
      ents.add_edges(pts + [pts[0]])
      pieces = within.call
      if pieces.empty?
        ents.add_face(pts)
        pieces = within.call
      end
      return '천장에 홈 자리를 그리지 못했습니다' if pieces.empty?
      through = above.nil? || above <= depth + 0.1.mm
      done = 0.0
      pieces.sort_by { |f| -f.area }.each do |pc|
        next unless pc.valid?
        break if done >= want * 0.98                  # 자리만큼 다 팠으면 나머지(겹친 면)는 아래에서 지운다
        done += pc.area
        if above.nil?
          pc.erase!                                   # 면 한 장짜리 천장: 레일 자리를 뚫는다
        else
          pc.reverse! if (pc.normal % up) > 0        # 아랫면은 아래를 봐야 안쪽으로 파인다 (뒤집혀 있으면 상자만 생긴다)
          pc.pushpull(-(through ? above : depth))
        end
      end
      # 그래도 레일 자리에 면이 남아 있으면(겹친 면·전에 남은 면) 지운다
      within.call.each { |f| f.erase! if f.valid? }
      if through && above
        # 얇은 천장을 뚫었을 때 위쪽에 남은 뚜껑 면도 지운다
        ents.grep(Sketchup::Face).each do |f|
          next unless f.valid? && (f.normal % up).abs > 0.999 && (((f.vertices[0].position - probe) % up) - above).abs < 0.1.mm
          next unless f.vertices.all? { |v| d = v.position - pts[0]; a = d % ax; b = d % ay; a > -0.1.mm && a < lx + 0.1.mm && b > -0.1.mm && b < ly + 0.1.mm }
          f.erase!
        end
      end
      still = ents.grep(Sketchup::Face).any? { |f| (f.normal % up).abs > 0.999 && f.classify_point(probe) == Sketchup::Face::PointInside }
      return '레일 자리가 다른 면에 덮여 있어 다 뚫지 못했습니다' if still
      head = slot[:hidden] ? '숨겨 둔 천장' : '천장'
      above.nil? || through ? "#{head}을 레일 자리만큼 뚫었습니다" : "#{head}에 홈을 팠습니다"
    rescue StandardError => e
      "천장 홈 파기 오류: #{e.message}"
    end

    def self.build(model, fit, opt)
      c = Common.setup(model, fit, opt)
      w = c[:w]; h = c[:h]; t = c[:t]; bx = c[:bx]; sw = c[:sw]; st = c[:st]
      if w < MIN_W
        UI.messagebox("슬라이딩 중문은 개구부 폭이 #{MIN_W.to_i} 이상이어야 합니다. (지금 #{w.round})")
        return false
      end
      count = opt['slide_count'].to_i == 2 ? 2 : 1
      model.start_operation('중문 넣기', true)
      door = model.entities.add_group
      ents = door.entities
      xa, xb = track_range(w, count)
      tc = -(GW + PT / 2.0)          # 문짝 중심 (벽면 앞쪽이라 음수)
      zb = 10.0
      zt, mount = door_top(model, fit, opt)
      # 천장 매립: 레일이 들어갈 자리의 천장을 먼저 찾아 둔다 (중문을 그리기 전에 찾아야 정확하다)
      slot = mount == :recess ? ceiling_slot(model, c, xa, xb, zt + 4.0) : nil

      rail = ents.add_group
      rail.name = '레일'
      re = rail.entities
      al = Kit.mat(model, 'DB 알루미늄 실버 Steel', [196, 197, 201])
      cap = Kit.mat(model, 'DB 마감캡', [46, 46, 50])
      pm = c[:pm]
      # 상부 레일: 아래가 트인 ㄷ자 알루미늄 압출 단면 (벽 쪽 등판 + 윗판 + 앞 커버 + 아래 턱 2개)
      r0 = zt + 4.0               # 레일 아래 끝 (문짝 위 4mm)
      r1 = r0 + TRK_H             # 레일 위 끝
      prof = [[0, r0], [0, r1], [-TRK_D, r1], [-TRK_D, r0], [-38, r0], [-38, r0 + 4], [-46, r0 + 4],
              [-46, r1 - 4], [-4, r1 - 4], [-4, r0 + 4], [-12, r0 + 4], [-12, r0]]
      Kit.prism(re, prof.map { |f, z| pm.call(xa, f, z) }, c[:xdir], (xb - xa).mm, al, '상부 레일')
      # 레일 안쪽 주행 턱 (호차가 올라타는 자리)
      bx.call(re, xa, xb, -46, -40, r0 + 4, r0 + 8, al, '주행 턱')
      bx.call(re, xa, xb, -12, -4, r0 + 4, r0 + 8, al, '주행 턱')
      # 앞 커버의 가로 홈 줄 (얇게 들어간 포인트 선)
      bx.call(re, xa, xb, -TRK_D - 0.6, -TRK_D, r0 + 10, r0 + 12, cap, '커버 홈')
      # 양 끝 마감캡: 레일 단면보다 1.5mm 크게, 5mm 두께
      [[xa - 5, xa], [xb, xb + 5]].each do |ca, cb|
        bx.call(re, ca, cb, -TRK_D - 1.5, 0, r0 - 1.5, r1 + 1.5, cap, '상부 마감캡')
      end
      # 레일 안 양 끝 스토퍼 (문이 끝에서 멈추는 고무 블록)
      [[xa + 6, xa + 26], [xb - 26, xb - 6]].each do |sa, sb|
        bx.call(re, sa, sb, -36, -14, r0 + 8, r0 + 30, cap, '스토퍼')
      end
      # 하부 레일: 얇은 받침판 위에 가운데 가이드 날, 양 끝 마감캡
      prof = [[tc - 15, 0], [tc + 15, 0], [tc + 15, 2], [tc + 4, 2], [tc + 4, 7], [tc - 4, 7], [tc - 4, 2], [tc - 15, 2]]
      Kit.prism(re, prof.map { |f, z| pm.call(xa, f, z) }, c[:xdir], (xb - xa).mm, al, '하부 레일')
      [[xa - 4, xa], [xb, xb + 4]].each do |ca, cb|
        bx.call(re, ca, cb, tc - 16, tc + 16, 0, 8, cap, '하부 마감캡')
      end

      # 개구부 테두리 몰딩: 개구부 안쪽 옆·위를 벽두께만큼 감싼다.
      # 문짝이 지나가는 앞면은 벽면과 같은 면으로 두고, 뒷면에만 9mm 몰딩 판을 덧댄다
      m = Common.inset_of(opt)
      if m > 0.0
        mg = ents.add_group
        mg.name = '테두리 몰딩'
        me = mg.entities
        bx.call(me, 0, m, 0, t, 0, h, nil, '몰딩 세로')
        bx.call(me, w - m, w, 0, t, 0, h, nil, '몰딩 세로')
        bx.call(me, m, w - m, 0, t, h - m, h, nil, '몰딩 가로')
        bx.call(me, 0, m, t, t + 9, 0, h, nil, '몰딩 판')
        bx.call(me, w - m, w, t, t + 9, 0, h, nil, '몰딩 판')
        bx.call(me, m, w - m, t, t + 9, h - m, h, nil, '몰딩 판')
      end

      layout(w, count).each_with_index do |lf, i|
        pg = ents.add_group
        pg.name = "문짝 #{i + 1}"
        pe = pg.entities
        left, right = Common.leaf(c, pe, lf[:x0], lf[:x1], zb, zt, tc, PT)
        stile = lf[:handle] == :right ? right : left
        hx = lf[:handle] == :right ? lf[:x1] - sw / 2.0 : lf[:x0] + sw / 2.0
        Common.handle(c, pe, stile, hx, tc, PT, false)
        # 상부 행거 2개: 문짝 위에서 레일 속으로 올라가는 판 + 호차 2개씩
        [lf[:x0] + 80.0, lf[:x1] - 80.0].each do |xr|
          bx.call(pe, xr - 28, xr + 28, tc - 5, tc + 5, zt, zt + 34, c[:wh], '행거')
          [xr - 15, xr + 15].each do |wx|
            Kit.cyl(pe, c[:pm].call(wx, tc - 19, zt + 21), c[:fdir], 9.mm, 38.mm, c[:wh], '호차')
          end
        end
        pg.set_attribute(DICT, 'slide_dx', lf[:dx].mm.to_f)
      end

      Common.finish(c, door, '슬라이딩 중문', 'slide')
      carved = mount == :recess ? carve(model, c, slot, xa, xb, zt + 4.0) : nil
      model.commit_operation
      DabinJungmun.log("슬라이딩 넣기 완료: 폭 #{w.round} 높이 #{h.round} 벽 #{t.round} #{count}짝 레일 #{mount}#{carved ? " (천장 홈: #{carved})" : ''} 문짝높이 #{(zt - zb).round}")
      Sketchup.status_text = "천장 매립: #{carved}" if carved
      true
    rescue StandardError => e
      Common.fail(model, '슬라이딩', e)
    end
  end

  def self.build(model, fit, opt)
    case opt['type'].to_s
    when 'slide3' then Slide3.build(model, fit, opt)
    when 'swing' then Swing.build(model, fit, opt)
    when 'slide' then Slide.build(model, fit, opt)
    else
      UI.messagebox('지원하지 않는 종류입니다.')
      false
    end
  end
end
