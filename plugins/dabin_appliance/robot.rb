# encoding: UTF-8
# 다빈 가전 - 로봇청소기: 삼성·LG·로보락의 일반형 / 직배수형 스테이션과 로봇을 바닥에 놓는다.
# 스테이션과 로봇은 따로 된 소스라서, 로봇만 클릭하면 돌아다니게 할 수 있다.
require 'sketchup.rb'
require 'json'

module DabinAppliance
  module Robo
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinAppliance' unless defined?(DICT)

    # sw·sh·sd = 스테이션 가로·높이·깊이, rw·rh·rd = 로봇 가로·높이·깊이 (제조사·판매처 표기)
    # body = 스테이션 몸통 깊이(나머지는 앞으로 나온 받침판·문), cav = 로봇이 들어가는 아래 칸 높이  ← 이 둘은 사진 비율로 잡은 값
    # dock = 로봇 중심이 스테이션 뒤에서 떨어진 거리 (사진 비율)
    LIST = [
      { id: 'ss_fs', brand: '삼성', kind: 'fs', name: '비스포크 AI 스팀 울트라', code: 'VR90F01AAG', look: 'ss',
        sw: 444.0, sh: 520.0, sd: 510.0, rw: 359.0, rh: 100.0, rd: 364.0, body: 400.0, cav: 150.0, dock: 320.0,
        guide: ['프리스탠딩 · 물통을 직접 채우고 비우는 형', '스테이션 444 × 520 × 510 · 로봇 359 × 100 × 364', '주변 여유 치수는 제조사 자료에서 찾지 못했습니다'] },
      { id: 'ss_dd', brand: '삼성', kind: 'dd', name: '비스포크 AI 스팀 울트라 직배수', code: 'VR90F01SAG', look: 'ss',
        sw: 410.0, sh: 320.0, sd: 513.0, rw: 359.0, rh: 100.0, rd: 364.0, body: 410.0, cav: 150.0, dock: 325.0,
        space: [[420.0, 335.0, 600.0, '옆 5 · 위 15 띄움'], [440.0, 330.0, 600.0, '옆 15 · 위 10 띄움']], clear: { front: 800.0 },
        guide: ['자동 급배수 · 가구장 안 설치', '설치 공간: 폭 420 · 높이 335 이상 (옆 5 · 위 15 띄움) 또는 폭 440 · 높이 330 이상 (옆 15 · 위 10 띄움)', '가구장 깊이 600 이상 · 로봇 출입구 높이 135 이상',
                '걸레받이 기준 보조판 돌출은 최대 40 · 보조판 앞 0.8m 안에 장애물 없어야 함'] },
      { id: 'lg_fs', brand: 'LG', kind: 'fs', name: '로니 오브제스테이션', code: 'N95THO', look: 'lgo',
        sw: 415.0, sh: 570.0, sd: 450.0, rw: 349.0, rh: 103.0, rd: 349.0, body: 450.0, cav: 150.0, dock: 235.0,
        guide: ['프리스탠딩 · 로봇이 안으로 완전히 들어가고 문이 닫히는 형 (모형은 문이 열린 모습)', '스테이션 415 × 570 × 450 · 로봇 349 × 103 × 349', '주변 여유 치수는 제조사 자료에서 찾지 못했습니다'] },
      { id: 'lg_dd', brand: 'LG', kind: 'dd', name: '로니 히든스테이션', code: 'N95TWU', look: 'lgh',
        sw: 600.0, sh: 147.0, sd: 500.0, rw: 349.0, rh: 103.0, rd: 349.0, body: 500.0, cav: 120.0, dock: 250.0,
        space: [[600.0, 150.0, 500.0, '싱크대 걸레받이 공간']], clear: { front: 1000.0 },
        guide: ['자동 급배수 · 싱크대 걸레받이 공간에 매립', '설치 공간: 싱크대 폭 600 이상 · 걸레받이 높이 150 이상 · 깊이 500 이상', '스테이션 앞 1m 이상 비울 것 · 수전에서 6m 이내 권장'] },
      { id: 'rr_fs', brand: '로보락', kind: 'fs', name: 'S10 MaxV Ultra', code: 'S10 MaxV Ultra', look: 'rr',
        sw: 409.0, sh: 470.0, sd: 440.0, rw: 350.0, rh: 79.8, rd: 353.0, body: 330.0, cav: 135.0, dock: 262.0, clear: { front: 1500.0, side: 500.0, top: 1000.0 },
        guide: ['일반형 · 물통을 직접 채우고 비우는 형', '도크 409 × 470 × 440 · 로봇 350 × 79.8 × 353', '권장 여유: 양옆 약 0.5m · 앞 약 1.5m · 위 약 1m', '단단하고 평평한 바닥에 벽을 등지고 설치'] },
      { id: 'rr_dd', brand: '로보락', kind: 'dd', name: 'S10 MaxV Ultra 직배수', code: 'S10 MaxV Ultra 직배수', look: 'rr',
        sw: 409.0, sh: 300.0, sd: 440.0, rw: 350.0, rh: 79.8, rd: 353.0, body: 330.0, cav: 135.0, dock: 262.0,
        space: [[420.0, 305.0, 1000.0, '제조사가 안내한 최소 공간']],
        guide: ['자동 급배수 (직배수)', '설치 공간: 높이 30.5cm · 너비 42cm · 깊이 100cm 이상', '도크 409 × 300 × 440 · 로봇 350 × 79.8 × 353'] }
    ].freeze

    COL = { ss: [226, 224, 218], ss_dark: [58, 59, 62], ss_panel: [212, 210, 204], ss_glass: [64, 66, 72],
            lg_white: [240, 239, 235], lg_beige: [231, 224, 210], lg_graphite: [66, 67, 72], lg_graphite2: [54, 55, 60], lg_dark: [42, 43, 47], lg_metal: [158, 160, 164], lg_cap: [128, 130, 134],
            rr_white: [236, 236, 233], rr_silver: [186, 189, 194], dark: [42, 43, 47], inner: [30, 31, 34], window: [18, 19, 22], pad: [206, 206, 204],
            seam: [160, 160, 156], rib: [70, 72, 76], lens: [12, 13, 16], lens_g: [70, 122, 102], lens_l: [190, 192, 196], brush: [112, 114, 118] }.freeze

    def self.find(id)
      LIST.find { |f| f[:id] == id.to_s } || LIST[0]
    end

    def self.pick
      find(Sketchup.read_default(DICT, 'robo_fam', 'ss_fs'))
    end

    def self.rot
      Sketchup.read_default(DICT, 'robo_rot', 0).to_i % 4
    end

    # ================= 도형 도우미 (모두 [재질, [[x,y,z],...]] 면을 o 에 넣는다) =================
    def self.box(o, m, x0, x1, y0, y1, z0, z1)
      p = [[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0], [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]]
      [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]].each { |f| o << [m, f.map { |i| p[i] }] }
    end

    # 모서리가 둥근 네모 (평면 점 목록)
    def self.rrect(x0, x1, y0, y1, c, n = 6)
      pts = []
      [[x1 - c, y1 - c, 0.0], [x0 + c, y1 - c, 90.0], [x0 + c, y0 + c, 180.0], [x1 - c, y0 + c, 270.0]].each do |cx, cy, a0|
        (0..n).each { |i| a = (a0 + 90.0 * i / n) * Math::PI / 180; pts << [cx + c * Math.cos(a), cy + c * Math.sin(a)] }
      end
      pts
    end

    # 평면 도형(pts = [[x,y],...])을 z0~z1 로 세운 기둥
    def self.prism(o, side, pts, z0, z1, top = nil, bot = nil)
      n = pts.size
      n.times { |i| a = pts[i]; b = pts[(i + 1) % n]; o << [side, [[a[0], a[1], z0], [b[0], b[1], z0], [b[0], b[1], z1], [a[0], a[1], z1]]] }
      o << [top, pts.map { |x, y| [x, y, z1] }] if top
      o << [bot, pts.map { |x, y| [x, y, z0] }] if bot
    end

    # 정면 도형(pts = [[x,z],...])을 y0~y1 두께로
    def self.xzprism(o, m, pts, y0, y1)
      n = pts.size
      n.times { |i| a = pts[i]; b = pts[(i + 1) % n]; o << [m, [[a[0], y0, a[1]], [b[0], y0, b[1]], [b[0], y1, b[1]], [a[0], y1, a[1]]]] }
      o << [m, pts.map { |x, z| [x, y0, z] }] << [m, pts.map { |x, z| [x, y1, z] }]
    end

    # 옆면 도형(pts = [[y,z],...])을 x0~x1 폭으로
    def self.yzprism(o, m, pts, x0, x1)
      n = pts.size
      n.times { |i| a = pts[i]; b = pts[(i + 1) % n]; o << [m, [[x0, a[0], a[1]], [x0, b[0], b[1]], [x1, b[0], b[1]], [x1, a[0], a[1]]]] }
      o << [m, pts.map { |y, z| [x0, y, z] }] << [m, pts.map { |y, z| [x1, y, z] }]
    end

    def self.ring(r, z, n = 48, cx = 0.0, cy = 0.0)
      (0...n).map { |i| a = 2 * Math::PI * i / n; [cx + r * Math.cos(a), cy + r * Math.sin(a), z] }
    end

    def self.disc(o, m, cx, cy, z, r, n = 32)
      o << [m, ring(r, z, n, cx, cy)]
    end

    def self.lathe(o, m, prof, n = 48, cx = 0.0, cy = 0.0)
      rs = prof.map { |r, z| ring(r, z, n, cx, cy) }
      rs.each_cons(2) { |a, b| n.times { |i| j = (i + 1) % n; o << [m, [a[i], a[j], b[j], b[i]]] } }
    end

    # 윗면에 얹는 가는 선
    def self.line(o, m, x0, y0, x1, y1, z, w = 0.8)
      dx = x1 - x0; dy = y1 - y0; l = Math.sqrt(dx * dx + dy * dy); return if l < 0.01
      nx = -dy / l * w / 2; ny = dx / l * w / 2
      o << [m, [[x0 + nx, y0 + ny, z], [x1 + nx, y1 + ny, z], [x1 - nx, y1 - ny, z], [x0 - nx, y0 - ny, z]]]
    end

    def self.flat(o, m, pts, z)
      o << [m, pts.map { |x, y| [x, y, z] }]
    end

    # 둥근 몸통 옆면을 따라 휜 판. ac = 가운데 각도(앞 = -90도), w = 둘레 길이, zc·h = 높이 중심·크기, c = 모서리 둥글기(h/2 면 알약 모양)
    def self.patch(o, m, r, ac, w, zc, h, c = 0.0, s0 = 0.0, n = nil)
      n ||= c > 0 ? [(w / 3.5).ceil, 10].max : [(w / 9.0).ceil, 2].max
      hh = lambda { |s|
        d = s.abs - (w / 2.0 - c)
        d <= 0 || c <= 0 ? h / 2.0 : h / 2.0 - c + Math.sqrt([c * c - d * d, 0.0].max)
      }
      n.times do |i|
        a = -w / 2.0 + w * i / n; b = -w / 2.0 + w * (i + 1) / n
        ha = hh.call(a); hb = hh.call(b)
        aa = ac + (s0 + a) / r; ab = ac + (s0 + b) / r
        pa = [r * Math.cos(aa), r * Math.sin(aa)]; pb = [r * Math.cos(ab), r * Math.sin(ab)]
        q = [[pa[0], pa[1], zc - ha], [pb[0], pb[1], zc - hb], [pb[0], pb[1], zc + hb], [pa[0], pa[1], zc + ha]]
        q = q.each_with_index.reject { |v, k| k > 0 && (v[2] - q[k - 1][2]).abs < 0.01 && (v[0] - q[k - 1][0]).abs < 0.01 }.map(&:first)
        o << [m, q] if q.size >= 3
      end
    end

    # 옆면에 붙는 작은 동그라미 (렌즈)
    def self.sdisc(o, m, r, ac, s, zc, rho, n = 16)
      a = ac + s / r; px = r * Math.cos(a); py = r * Math.sin(a); tx = -Math.sin(a); ty = Math.cos(a)
      o << [m, (0...n).map { |i| t = 2 * Math::PI * i / n; [px + tx * rho * Math.cos(t), py + ty * rho * Math.cos(t), zc + rho * Math.sin(t)] }]
    end

    # 사이드 브러시 (허브 + 세 가닥)
    def self.brush(o, m, cx, cy, len)
      lathe(o, :dark, [[11.0, 2.0], [11.0, 9.0]], 16, cx, cy); disc(o, :dark, cx, cy, 9.0, 11.0, 16)
      [205.0, 262.0, 325.0].each do |deg|
        a = deg * Math::PI / 180; x0 = cx + 9 * Math.cos(a); y0 = cy + 9 * Math.sin(a); x1 = cx + len * Math.cos(a); y1 = cy + len * Math.sin(a)
        nx = -Math.sin(a) * 3.2; ny = Math.cos(a) * 3.2
        o << [m, [[x0 + nx, y0 + ny, 5.0], [x1 + nx * 0.5, y1 + ny * 0.5, 2.0], [x1 - nx * 0.5, y1 - ny * 0.5, 2.0], [x0 - nx, y0 - ny, 5.0]]]
      end
    end

    # 앞으로 경사진 받침판 (+ 가로 골 무늬)
    def self.tray(o, x, y0, y1, z0, ribs, strips = nil)
      z1 = 3.0
      a = [[-x, y0, z0], [x, y0, z0], [x, y1, z1], [-x, y1, z1]]; g = [[-x, y0, 0.0], [x, y0, 0.0], [x, y1, 0.0], [-x, y1, 0.0]]
      o << [:dark, a] << [:dark, [g[0], a[0], a[3], g[3]]] << [:dark, [g[1], g[2], a[2], a[1]]] << [:dark, [g[3], a[3], a[2], g[2]]]
      zat = lambda { |y| z0 + (z1 - z0) * (y - y0) / (y1 - y0) + 0.3 }
      ribs.times do |i|
        y = y0 + (y1 - y0) * (i + 1.0) / (ribs + 1)
        o << [:rib, [[-x + 14, y - 1.2, zat.call(y - 1.2)], [x - 14, y - 1.2, zat.call(y - 1.2)], [x - 14, y + 1.2, zat.call(y + 1.2)], [-x + 14, y + 1.2, zat.call(y + 1.2)]]]
      end
      (strips || []).each do |sx, sw|
        o << [:rib, [[sx - sw / 2, y0 - 2, zat.call(y0 - 2)], [sx + sw / 2, y0 - 2, zat.call(y0 - 2)], [sx + sw / 2, y1 + 6, zat.call(y1 + 6)], [sx - sw / 2, y1 + 6, zat.call(y1 + 6)]]]
      end
    end

    # ================= 스테이션: 원점 = 뒤 가운데 바닥, 앞 = -y =================
    def self.station(f, closed = false)
      hw = f[:sw] / 2.0; h = f[:sh]; b = f[:body]; d = f[:sd]; cv = f[:cav]
      o = []
      case f[:look]
      when 'ss'      # 모서리가 둥근 밝은 통 + 짙은 윗덮개. 아래 칸은 위 모서리가 둥근 아치
        c = 16.0; lid = f[:kind] == 'fs' ? 9.0 : 14.0
        out = rrect(-hw, hw, -b, 0.0, c)
        prism(o, :ss, out, cv, h - lid, nil, :inner)
        prism(o, :ss_dark, rrect(-hw + 1.0, hw - 1.0, -b + 1.0, -1.0, c), h - lid, h, :ss_dark)
        [-1, 1].each do |s|      # 아래 칸 옆 다리 (바깥 모서리는 둥글게)
          leg = [[hw - 18.0, -b]] + (0..6).map { |i| a = (270.0 + 90.0 * i / 6) * Math::PI / 180; [hw - c + c * Math.cos(a), -b + c + c * Math.sin(a)] } +
                (0..6).map { |i| a = (90.0 * i / 6) * Math::PI / 180; [hw - c + c * Math.cos(a), -c + c * Math.sin(a)] } + [[hw - 18.0, 0.0]]
          prism(o, :ss, leg.map { |x, y| [s * x, y] }, 0.0, cv)
          box(o, :inner, s > 0 ? hw - 19.0 : -hw + 18.0, s > 0 ? hw - 18.0 : -hw + 19.0, -b + 2.0, 0.0, 0.0, cv)
          # 아치 모서리 채움
          r = 26.0; cx = s * (hw - 18.0); fil = [[cx, -b, cv]] + (0..6).map { |i| a = (90.0 * i / 6) * Math::PI / 180; [s * (hw - 18.0 - r + r * Math.cos(a)), -b, cv - r + r * Math.sin(a)] }
          (1...fil.size - 1).each { |i| o << [:ss, [fil[0], fil[i], fil[i + 1]]] }
          o << [:seam, [[s * (hw + 0.2), -b * 0.60 - 0.7, 0.0], [s * (hw + 0.2), -b * 0.60 + 0.7, 0.0], [s * (hw + 0.2), -b * 0.60 + 0.7, h - lid], [s * (hw + 0.2), -b * 0.60 - 0.7, h - lid]]]
        end
        o << [:window, [[hw + 0.3, -b * 0.60 + 12.0, 62.0], [hw + 0.3, -b * 0.60 + 30.0, 62.0], [hw + 0.3, -b * 0.60 + 30.0, 96.0], [hw + 0.3, -b * 0.60 + 12.0, 96.0]]]
        box(o, :inner, -hw + 18.0, hw - 18.0, -60.0, 0.0, 0.0, cv)
        box(o, :dark, -hw + 18.0, hw - 18.0, -b, -60.0, 0.0, 14.0)
        tray(o, hw - 10.0, -b, -d, 14.0, 7)
      when 'lgo'     # 흰 협탁 모양. 앞판 3단 (위 서랍·가운데 서랍·아래 문). 아래 문이 앞으로 열려 받침판이 된다
        t = 18.0; m1 = cv + 165.0
        box(o, :lg_white, -hw, hw, -b + t, 0.0, cv, h - 6.0)
        box(o, :lg_white, -hw, hw, -b, -b + t, cv + 1.5, m1 - 1.0)
        box(o, :lg_white, -hw, hw, -b, -b + t, m1 + 1.0, h)
        box(o, :inner, -hw + 1.0, hw - 1.0, -b + 8.0, -b + t, m1 - 1.0, m1 + 1.0)
        [[-hw, -hw + 7.0, -b + t, 0.0], [hw - 7.0, hw, -b + t, 0.0], [-hw + 7.0, hw - 7.0, -7.0, 0.0]].each { |x0, x1, y0, y1| box(o, :lg_white, x0, x1, y0, y1, h - 6.0, h) }   # 윗면 테두리 턱
        [-1, 1].each do |s|
          box(o, :lg_white, s > 0 ? hw - 16.0 : -hw, s > 0 ? hw : -hw + 16.0, -b + t, 0.0, 0.0, cv)
          box(o, :lg_dark, s > 0 ? hw - 26.0 : -hw + 2.0, s > 0 ? hw - 2.0 : -hw + 26.0, -b + 2.0, -b + t, 0.0, cv) unless closed     # 안쪽 짙은 틀
        end
        box(o, :lg_dark, -hw + 2.0, hw - 2.0, -b + 2.0, -b + t, cv - 12.0, cv) unless closed
        box(o, :inner, -hw + 16.0, hw - 16.0, -40.0, 0.0, 0.0, cv)
        box(o, :inner, -hw + 16.0, hw - 16.0, -b + t, -40.0, cv - 4.0, cv)
        box(o, :dark, -hw + 16.0, hw - 16.0, -b + 2.0, -40.0, 0.0, 12.0)
        if closed      # 아래 문이 닫힌 모습: 앞판 3단이 다 보이고 바닥에 짙은 굽
          box(o, :lg_white, -hw, hw, -b, -b + t, 8.0, cv - 1.0)
          box(o, :lg_dark, -hw + 6.0, hw - 6.0, -b + 8.0, -b + t, 0.0, 8.0)
        else
          tray(o, hw - 3.0, -b + 2.0, -b - (cv - 10.0), 12.0, 0, [[-95.0, 62.0], [95.0, 62.0], [0.0, 44.0]])
          box(o, :lg_dark, hw - 24.0, hw - 19.0, -b - 30.0, -b + 6.0, 12.0, 20.0)                                         # 문 받침 팔
        end
      when 'lgh'     # 걸레받이 칸에 들어가는 납작한 통. 위 짙은 판, 옆 금속판, 뒤 모서리 금속 받침
        box(o, :dark, -hw + 14.0, hw - 14.0, -b + 4.0, -50.0, h - 14.0, h - 4.0)
        box(o, :dark, -hw, hw, -b, -b + 10.0, h - 22.0, h - 10.0)                                                        # 앞 윗띠
        [-1, 1].each do |s|
          box(o, :lg_metal, s > 0 ? hw - 14.0 : -hw, s > 0 ? hw : -hw + 14.0, -b + 10.0, 0.0, 0.0, h - 14.0)
          box(o, :lg_metal, s > 0 ? hw - 46.0 : -hw, s > 0 ? hw : -hw + 46.0, -50.0, 0.0, h - 14.0, h)                   # 뒤 모서리 받침
          x0 = s > 0 ? hw - 112.0 : -hw + 14.0; x1 = s > 0 ? hw - 14.0 : -hw + 112.0
          box(o, :lg_dark, x0, x1, -b + 12.0, -40.0, 0.0, h - 14.0)                                                      # 옆 모듈
          o << [:rib, [[x0 + 22.0, -b + 11.7, 30.0], [x1 - 22.0, -b + 11.7, 30.0], [x1 - 22.0, -b + 11.7, 78.0], [x0 + 22.0, -b + 11.7, 78.0]]]
        end
        box(o, :inner, -hw + 112.0, hw - 112.0, -40.0, 0.0, 0.0, h - 14.0)
        box(o, :dark, -hw + 112.0, hw - 112.0, -b, -40.0, 0.0, 10.0)
        if closed      # 앞 문이 닫힌 모습: 베이지 앞판이 걸레받이처럼 막는다
          box(o, :lg_beige, -hw, hw, -b - 3.0, -b, 0.0, h - 22.0)
        else
          tray(o, hw - 2.0, -b, -b - (h - 26.0), 10.0, 0, [[-95.0, 60.0], [95.0, 60.0], [0.0, 44.0]])
        end
      else           # 로보락: 흰 몸통(뒤 윗모서리 둥글게) + 위 모서리가 둥근 은색 앞판, 아래 칸은 짙은 틀
        pt = 14.0; gap = 16.0; y1 = -b + pt + gap; rc = 34.0
        shell = [[y1, cv], [0.0, cv]] + (0..6).map { |i| a = (90.0 * i / 6) * Math::PI / 180; [-rc + rc * Math.cos(a), h - rc + rc * Math.sin(a)] } + [[y1, h]]
        yzprism(o, :rr_white, shell, -hw, hw)
        box(o, :dark, -hw + 3.0, hw - 3.0, -b + pt, y1, cv + 2.0, h - 4.0)
        z0 = cv + 6.0; px = hw - 2.0; pr = 30.0
        panel = lambda { |za, zb, round|
          pts = [[-px, za], [px, za]]
          if round
            pts += (0..6).map { |i| a = (90.0 * i / 6) * Math::PI / 180; [px - pr + pr * Math.cos(a), zb - pr + pr * Math.sin(a)] }
            pts += (0..6).map { |i| a = (90.0 + 90.0 * i / 6) * Math::PI / 180; [-px + pr + pr * Math.cos(a), zb - pr + pr * Math.sin(a)] }
          else
            pts += [[px, zb], [-px, zb]]
          end
          xzprism(o, :rr_silver, pts, -b, -b + pt)
        }
        if f[:kind] == 'fs'
          sm = h - 185.0
          panel.call(z0, sm - 0.8, false); panel.call(sm + 0.8, h, true)
          box(o, :inner, -px + 1.0, px - 1.0, -b + 6.0, -b + pt, sm - 0.8, sm + 0.8)
          o << [:dark, [[-9.0, -b - 0.2, sm + 0.8], [9.0, -b - 0.2, sm + 0.8], [9.0, -b - 0.2, sm + 3.2], [-9.0, -b - 0.2, sm + 3.2]]]
        else
          panel.call(z0, h, true)
          o << [:dark, [[-9.0, -b - 0.2, h - 16.0], [9.0, -b - 0.2, h - 16.0], [9.0, -b - 0.2, h - 13.6], [-9.0, -b - 0.2, h - 13.6]]]
        end
        [-1, 1].each do |s|
          box(o, :rr_white, s > 0 ? hw - 18.0 : -hw, s > 0 ? hw : -hw + 18.0, y1, 0.0, 0.0, cv)
          box(o, :dark, s > 0 ? hw - 22.0 : -hw + 3.0, s > 0 ? hw - 3.0 : -hw + 22.0, -b + pt, y1, 0.0, cv + 2.0)          # 앞 짙은 기둥
        end
        box(o, :inner, -hw + 18.0, hw - 18.0, -70.0, 0.0, 0.0, cv)
        box(o, :inner, -hw + 18.0, hw - 18.0, y1, -70.0, cv - 4.0, cv)
        box(o, :dark, -hw + 18.0, hw - 18.0, y1, -70.0, 0.0, 14.0)
        tray(o, hw, y1, -d, 14.0, 0, [[-100.0, 56.0], [100.0, 56.0]])
      end
      o
    end

    # ================= 로봇: 원점 = 로봇 가운데 바닥, 앞 = -y =================
    FR = -Math::PI / 2 unless defined?(FR)

    def self.robot(f)
      r = f[:rw] / 2.0
      o = []
      case f[:look]
      when 'ss'
        top = f[:rh] - 16.0; zt = top + 0.3
        lathe(o, :dark, [[r - 18.0, 5.0], [r - 4.0, 9.0], [r - 4.0, 14.0]], 64)
        lathe(o, :ss, [[r - 4.0, 14.0], [r, 17.0], [r, top - 3.0]], 64)
        lathe(o, :ss_dark, [[r + 0.3, top - 3.0], [r + 0.3, top - 0.6], [r - 2.5, top]], 64)                 # 윗가장자리 짙은 테
        disc(o, :ss, 0.0, 0.0, top, r - 2.5, 64)
        # 윗면: 가로 이음선, 뒤쪽 세로 이음선, 버튼 두 개
        sy = -48.0; ch = Math.sqrt((r - 3.0)**2 - sy * sy)
        line(o, :seam, -ch, sy, -27.0, sy, zt); line(o, :seam, 27.0, sy, ch, sy, zt); line(o, :seam, 0.0, sy + 41.0, 0.0, r - 3.0, zt)
        [-17.0, 17.0].each { |x| o << [:seam, ring(4.2, zt, 12, x, -133.0)]; o << [:ss, ring(3.0, zt + 0.1, 12, x, -133.0)] }
        # 길쭉한 센서 탑 (옆은 짙고 뚜껑은 몸통색)
        oval = lambda { |ins, z|
          (0..12).map { |i| a = Math::PI * i / 12; [(26.5 - ins) * Math.cos(a), sy + 14.0 + (26.5 - ins) * Math.sin(a), z] } +
            (0..12).map { |i| a = Math::PI + Math::PI * i / 12; [(26.5 - ins) * Math.cos(a), sy - 14.0 + (26.5 - ins) * Math.sin(a), z] }
        }
        a = oval.call(0.0, top); b = oval.call(0.0, top + 12.5); c = oval.call(3.0, top + 16.0)
        [[a, b], [b, c]].each { |p, q| p.size.times { |i| j = (i + 1) % p.size; o << [:ss_dark, [p[i], p[j], q[j], q[i]]] } }
        o << [:ss, c]
        # 앞 카메라 모듈 (몸통 높이를 다 차지하는 검은 틀 + 안쪽 창 + 렌즈)
        patch(o, :window, r + 1.2, FR, 78.0, (16.0 + top - 0.5) / 2, top - 16.5, 4.0)
        patch(o, :ss_glass, r + 1.6, FR, 58.0, 53.0, 34.0, 3.0)
        patch(o, :ss_glass, r + 1.6, FR, 58.0, 26.0, 11.0, 2.0)
        sdisc(o, :lens, r + 2.0, FR, -11.0, 58.0, 5.5); sdisc(o, :lens, r + 2.0, FR, 11.0, 58.0, 5.5)
        patch(o, :lens_l, r + 2.0, FR, 22.0, 43.0, 2.4)
        # 앞 양옆 센서 창, 옆 창·통풍구
        [-1, 1].each do |s|
          patch(o, :window, r + 0.4, FR, 44.0, 50.0, 13.0, 4.0, s * 118.0)
          ac = s > 0 ? 0.0 : Math::PI
          patch(o, :window, r + 0.4, ac, 24.0, 47.0, 30.0, 3.0, s * 20.0)
          5.times { |i| patch(o, :seam, r + 0.4, ac, 18.0, 36.0 + i * 5.0, 1.6, 0.0, s * 62.0) }
        end
        # 뒤: 넓은 검은 창 + 아래 통풍 살 + 작은 판
        patch(o, :window, r + 0.4, -FR, 178.0, 46.0, 42.0, 5.0)
        4.times { |i| patch(o, :rib, r + 0.8, -FR, 150.0, 30.0 + i * 4.5, 1.6) }
        [-70.0, 70.0].each { |s| patch(o, :lens_l, r + 0.8, -FR, 20.0, 60.0, 8.0, 1.5, s) }
        patch(o, :ss_panel, r + 0.4, -FR, 30.0, 46.0, 36.0, 4.0, 120.0)
        # 회전 물걸레 두 장 (뒤 아래), 사이드 브러시
        [-1, 1].each { |s| lathe(o, :pad, [[66.0, 0.5], [72.0, 2.0], [72.0, 9.0]], 24, s * 78.0, 68.0); disc(o, :pad, s * 78.0, 68.0, 9.0, 72.0, 24) }
        brush(o, :brush, -112.0, -124.0, 62.0)
      when 'rr'
        top = f[:rh] - 1.5; zt = top + 0.3
        lathe(o, :dark, [[r - 26.0, 5.0], [r - 8.0, 8.0], [r - 5.0, 13.0]], 64)
        lathe(o, :rr_white, [[r - 5.0, 13.0], [r, 16.0], [r, top - 7.5]], 64)
        lathe(o, :dark, [[r - 0.9, top - 7.5], [r - 0.9, top - 6.0]], 64)                                      # 윗덮개 아래 틈
        lathe(o, :rr_white, [[r, top - 6.0], [r, top - 1.5], [r - 1.5, top]], 64)
        disc(o, :rr_white, 0.0, 0.0, top, r - 1.5, 64)
        ch = Math.sqrt((r - 2.0)**2 - 12.0**2); line(o, :seam, -ch, 12.0, ch, 12.0, zt)
        # 접이식 센서 뚜껑 (접힌 모습), 버튼 두 개
        ly = -108.0
        o << [:seam, ring(31.5, zt, 32, 0.0, ly)]
        lathe(o, :rr_white, [[29.5, top], [29.5, top + 1.5]], 32, 0.0, ly); disc(o, :rr_white, 0.0, ly, top + 1.5, 29.5, 32)
        [-15.0, 15.0].each { |x| flat(o, :seam, rrect(x - 6.0, x + 6.0, -153.0, -148.0, 2.4, 3), zt) }
        # 앞 센서 창: 검은 창 + 은색 틀 + 렌즈
        patch(o, :window, r + 0.4, FR, 104.0, 41.0, 46.0, 10.0)
        patch(o, :rr_silver, r + 0.8, FR, 86.0, 42.0, 30.0, 5.0)
        patch(o, :window, r + 1.1, FR, 78.0, 42.0, 22.0, 3.0)
        sdisc(o, :lens_l, r + 1.5, FR, -24.0, 42.0, 5.0); sdisc(o, :ss_glass, r + 1.5, FR, 0.0, 42.0, 6.5); sdisc(o, :lens_l, r + 1.5, FR, 24.0, 42.0, 5.0)
        [-1, 1].each { |s| patch(o, :window, r + 0.4, s > 0 ? 0.0 : Math::PI, 40.0, 40.0, 10.0, 5.0) }
        5.times { |i| patch(o, :seam, r + 0.4, -FR, 70.0, 30.0 + i * 4.5, 1.6) }
        brush(o, :brush, -114.0, -122.0, 60.0)
      else           # LG 로니
        top = f[:rh] - 23.0; zt = top + 0.3
        lathe(o, :dark, [[r - 32.0, 6.0], [r - 13.0, 10.0]], 64)
        lathe(o, :lg_graphite2, [[r - 13.0, 10.0], [r - 4.0, 22.0], [r - 1.0, 30.0]], 64)                      # 안으로 말린 아랫몸
        lathe(o, :dark, [[r + 0.2, 29.6], [r + 0.2, 31.0]], 64)                                                 # 범퍼 이음선
        lathe(o, :lg_graphite, [[r, 31.0], [r, top - 2.2]], 64)
        lathe(o, :lg_metal, [[r, top - 2.2], [r - 2.2, top]], 64)                                              # 윗모서리 밝은 선
        disc(o, :lg_graphite, 0.0, 0.0, top, r - 2.2, 64)
        # 둥근 센서 탑: 모서리 둥근 네모 자리 + 가는 목 + 넓은 금속 뚜껑
        cy = -58.0
        flat(o, :lg_dark, rrect(-52.0, 52.0, cy - 52.0, cy + 52.0, 24.0), zt)
        lathe(o, :dark, [[40.0, top], [40.0, top + 11.0]], 40, 0.0, cy)
        disc(o, :dark, 0.0, cy, top + 11.0, 46.0, 40)
        lathe(o, :lg_graphite2, [[46.0, top + 11.0], [47.0, top + 12.5], [47.0, top + 21.0], [45.0, top + 23.0]], 40, 0.0, cy)
        disc(o, :lg_cap, 0.0, cy, top + 23.0, 45.0, 40)
        [-9.0, 9.0].each { |x| flat(o, :lg_dark, rrect(x - 3.5, x + 3.5, cy - 2.5, cy + 2.5, 1.0, 2), top + 23.3) }
        # 앞 센서 창: 알약 모양 유리 + 가운데 모듈 + 렌즈 3개
        patch(o, :lg_dark, r + 0.3, FR, 184.0, 48.0, 50.0, 25.0)
        patch(o, :window, r + 0.6, FR, 172.0, 48.0, 40.0, 20.0)
        patch(o, :lg_dark, r + 0.9, FR, 86.0, 48.0, 34.0, 2.0)
        [-48.0, 48.0].each { |s| patch(o, :lg_graphite, r + 0.9, FR, 9.0, 48.0, 34.0, 0.0, s, 2) }
        sdisc(o, :lens_l, r + 1.3, FR, -27.0, 48.0, 6.5)
        sdisc(o, :lens, r + 1.3, FR, 0.0, 48.0, 8.5); sdisc(o, :lens_g, r + 1.6, FR, 0.0, 48.0, 4.5)
        sdisc(o, :lg_graphite, r + 1.3, FR, 28.0, 48.0, 10.5); sdisc(o, :lens, r + 1.6, FR, 28.0, 48.0, 6.0)
        # 옆 충전 단자
        patch(o, :window, r + 0.4, 0.0, 30.0, 50.0, 18.0, 4.0)
        [-7.0, 7.0].each { |s| patch(o, :lg_metal, r + 0.8, 0.0, 6.0, 50.0, 10.0, 0.0, s, 2) }
        [-1, 1].each { |s| lathe(o, :pad, [[62.0, 0.5], [68.0, 2.0], [68.0, 9.0]], 24, s * 76.0, 56.0); disc(o, :pad, s * 76.0, 56.0, 9.0, 68.0, 24) }
        brush(o, :dark, -112.0, -120.0, 62.0)
      end
      o
    end

    def self.reach(f)
      -(station(f).flat_map { |_, q| q.map { |v| v[1] } }.min)
    end

    def self.full_name(f)
      nm = "#{f[:brand]} #{f[:name]}"
      nm += " #{f[:code]}" unless f[:name].include?(f[:code]) || f[:code].include?(f[:name])
      nm
    end

    # 로봇이 들어가면 문이 닫히는 스테이션 (LG 오브제스테이션·히든스테이션)
    def self.door?(f)
      %w[lgo lgh].include?(f[:look])
    end

    def self.label(f = pick)
      full_name(f)
    end

    # ================= 스케치업 소스 만들기 =================
    module Build
      NAMES = { ss: '삼성 몸통', ss_dark: '삼성 짙은 부분', ss_panel: '삼성 뒤판', ss_glass: '센서 유리', lg_white: 'LG 흰색', lg_beige: 'LG 베이지',
                lg_graphite: 'LG 그라파이트', lg_graphite2: 'LG 그라파이트 (짙은)', lg_dark: 'LG 짙은 부분', lg_metal: '금속 Steel', lg_cap: 'LG 센서 뚜껑',
                rr_white: '로보락 흰색', rr_silver: '로보락 은색', dark: '짙은 회색', inner: '안쪽', window: '검은 창', pad: '물걸레', seam: '이음선',
                rib: '골 무늬', lens: '렌즈', lens_g: '렌즈 (초록)', lens_l: '밝은 표시', brush: '브러시' }.freeze
      VER = 1

      def self.mat(model, key)
        name = "다빈_로봇청소기_#{NAMES[key] || key}"
        m = model.materials[name]
        unless m
          m = model.materials.add(name)
          m.color = Sketchup::Color.new(*COL[key])
        end
        m
      end

      def self.fill(model, ents, polys)
        polys.group_by { |m, _| m }.each do |mk, list|
          mesh = Geom::PolygonMesh.new
          list.each do |_, q|
            pts = []
            q.each do |x, y, z|
              pt = Geom::Point3d.new(x * MM, y * MM, z * MM)
              pts << pt unless pts.last && pts.last.distance(pt) < 0.02 * MM
            end
            pts.pop if pts.size > 1 && pts.first.distance(pts.last) < 0.02 * MM
            mesh.add_polygon(pts) if pts.size >= 3
          end
          m = mat(model, mk)
          ents.add_faces_from_mesh(mesh, 0, m, m)
        end
        ents.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.9
          ed.soft = true
          ed.smooth = true
        end
      end

      def self.station(model, f, closed = false)
        d, fresh = DabinAppliance::Builder.take(model, "#{Robo.full_name(f)} 스테이션" + (closed ? ' (문 닫힘)' : ''), VER)
        return d unless fresh
        fill(model, d.entities, Robo.station(f, closed))
        d.set_attribute(DICT, 'item', 'robo_station')
        d
      end

      def self.robot(model, f)
        d, fresh = DabinAppliance::Builder.take(model, "#{Robo.full_name(f)} 로봇", VER)
        return d unless fresh
        fill(model, d.entities, Robo.robot(f))
        d.set_attribute(DICT, 'item', 'robo')
        d
      end
    end

    # ================= 바닥에 놓는 도구 =================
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
        @f = Robo.pick
        help
      end

      def help
        Sketchup.status_text = "#{Robo.label(@f)}: 바닥에 마우스를 올리고 클릭하세요. Tab = 90도씩 돌리기 (주황 화살표 = 로봇이 나오는 앞쪽). 벽 가까이 가면 뒤가 벽에 붙습니다. Esc = 끝내기"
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
        Sketchup.write_default(DICT, 'robo_rot', (Robo.rot + 1) % 4)
        @hit = find(view)
        view.invalidate
        true
      end

      def find(view)
        fc = @ip.face
        return nil unless fc
        tr = @ip.transformation
        n = fc.normal.transform(tr)
        return nil if n.length.to_f <= 0
        n.normalize!
        return nil if n.z < 0.8
        loopw = fc.outer_loop.vertices.map { |v| v.position.transform(tr) }
        pt = @ip.position.project_to_plane([loopw[0], Z_AXIS])
        best = nil; len = 0.0
        loopw.each_with_index do |a, i|
          v = loopw[(i + 1) % loopw.size] - a
          v.z = 0
          (best = v; len = v.length.to_f) if v.length.to_f > len
        end
        return nil unless best && len > 0
        e0 = best.normalize
        cands = [e0, Z_AXIS * e0, e0.reverse, (Z_AXIS * e0).reverse]     # 뒤쪽(+y) 방향 후보
        cam = view.camera.eye - pt
        cam.z = 0
        base = (0..3).max_by { |i| cam.length.to_f > 0 ? cands[i].reverse % cam : 0 }     # 앞(-y)이 보는 사람 쪽
        ey = cands[(base + Robo.rot) % 4]
        ex = ey * Z_AXIS
        loop2d = loopw.map { |q| w = q - pt; [(w % ex) / MM, (w % ey) / MM] }
        back = Cook.ray(loop2d, 0.0, 0.0, 0.0, 1.0)
        snapped = false
        if back && back < 300.0
          pt = pt.offset(ey, back * MM) if back > 0.01
          back = 0.0
          snapped = true
        end
        { tr: Geom::Transformation.axes(pt, ex, ey, Z_AXIS), back: back, snapped: snapped }
      rescue StandardError => e
        DabinAppliance.log("로봇청소기 자리 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      def onMouseMove(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        view.invalidate
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[-2000, -2500, -100], [2000, 500, 1200]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit[:tr])) } if @hit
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

      # 미리보기: 스테이션 몸통(파란 상자) · 받침판 · 로봇(원) · 앞 화살표(주황) · 앞에 비울 자리(초록 점선)
      def draw(view)
        @ip.draw(view) if @ip && @ip.display?
        return unless @hit
        f = @f
        at = lambda { |px, py, pz = 1.0| Geom::Point3d.new(px * MM, py * MM, pz * MM).transform(@hit[:tr]) }
        hw = f[:sw] / 2.0; b = f[:body]; h = f[:sh]; rc = Robo.reach(f)
        blue = Sketchup::Color.new(30, 90, 200); orange = Sketchup::Color.new(240, 120, 20); green = Sketchup::Color.new(20, 140, 70)
        view.line_stipple = ''
        base = [[-hw, 0.0], [hw, 0.0], [hw, -b], [-hw, -b]]
        view.drawing_color = Sketchup::Color.new(120, 160, 230, 70)
        view.draw(GL_POLYGON, base.map { |x, y| at.call(x, y, h) })
        view.draw(GL_POLYGON, [[-hw, -b, 0.0], [hw, -b, 0.0], [hw, -b, h], [-hw, -b, h]].map { |x, y, z| at.call(x, y, z) })
        view.line_width = 2
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, base.map { |x, y| at.call(x, y, 1.0) })
        view.draw(GL_LINE_LOOP, base.map { |x, y| at.call(x, y, h) })
        base.each { |x, y| view.draw(GL_LINES, [at.call(x, y, 1.0), at.call(x, y, h)]) }
        # 로봇이 드나드는 아래 칸 (짙게)
        view.drawing_color = Sketchup::Color.new(30, 32, 38, 170)
        view.draw(GL_POLYGON, [[-hw + 18, -b - 1, 0.0], [hw - 18, -b - 1, 0.0], [hw - 18, -b - 1, f[:cav]], [-hw + 18, -b - 1, f[:cav]]].map { |x, y, z| at.call(x, y, z) })
        # 받침판·열린 문
        view.line_width = 1
        view.drawing_color = Sketchup::Color.new(60, 62, 68)
        view.draw(GL_LINE_LOOP, [[-hw, -b], [hw, -b], [hw, -rc], [-hw, -rc]].map { |x, y| at.call(x, y, 2.0) })
        # 로봇
        r = f[:rw] / 2.0
        ring = (0...32).map { |i| a = 2 * Math::PI * i / 32; at.call(r * Math.cos(a), -f[:dock] + r * Math.sin(a), f[:rh]) }
        view.drawing_color = Sketchup::Color.new(*(f[:look] == 'lgo' || f[:look] == 'lgh' ? [66, 67, 72] : [232, 232, 228]), 200)
        view.draw(GL_POLYGON, ring)
        view.drawing_color = Sketchup::Color.new(40, 42, 48)
        view.draw(GL_LINE_LOOP, ring)
        # 앞 화살표
        y0 = -rc - 60.0; y1 = -rc - 320.0
        view.line_width = 4
        view.drawing_color = orange
        view.draw(GL_LINES, [at.call(0.0, y0, 2.0), at.call(0.0, y1, 2.0), at.call(0.0, y1, 2.0), at.call(-70.0, y1 + 90.0, 2.0), at.call(0.0, y1, 2.0), at.call(70.0, y1 + 90.0, 2.0)])
        text(view, at.call(0.0, y1, 2.0), '앞 (로봇이 나오는 쪽)', orange)
        # 제조사가 비우라고 한 자리
        cl = f[:clear] || {}
        if cl[:front]
          sd = cl[:side] ? hw + cl[:side] : [hw, r].max + 60.0
          yf = -b - cl[:front]
          view.line_width = 2
          view.line_stipple = '-'
          view.drawing_color = green
          view.draw(GL_LINE_LOOP, [[-sd, 0.0], [sd, 0.0], [sd, yf], [-sd, yf]].map { |x, y| at.call(x, y, 2.0) })
          view.line_stipple = ''
          text(view, at.call(-sd, yf, 2.0), "앞 #{(cl[:front] / 1000.0).to_s.sub(/\.0\z/, '')}m 비우기" + (cl[:side] ? " · 양옆 #{(cl[:side] / 1000.0).to_s.sub(/\.0\z/, '')}m" : ''), green)
        end
        text(view, at.call(hw, 0.0, h), @hit[:snapped] ? '뒤가 벽에 붙음' : (@hit[:back] ? "뒤 #{@hit[:back].round}" : ''), blue)
        text(view, at.call(-hw, -b, h), "#{f[:sw].round} × #{f[:sh].round} × #{rc.round}", blue)
      rescue StandardError => e
        DabinAppliance.log("로봇청소기 미리보기 오류: #{e.class}: #{e.message}")
      end

      def onLButtonDown(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        return unless @hit
        model = Sketchup.active_model
        model.start_operation('로봇청소기 넣기', true)
        begin
          door = Robo.door?(@f)
          Build.station(model, @f, false) if door          # 열린 모습도 미리 만들어 둔다 (클릭했을 때 바로 바뀌게)
          ds = Build.station(model, @f, door)
          dr = Build.robot(model, @f)
          st = model.entities.add_instance(ds, @hit[:tr])
          st.set_attribute(DICT, 'item', 'robo_station')
          st.set_attribute(DICT, 'door', 'closed') if door
          st.set_attribute(DICT, 'robo_fam', @f[:id])
          rb = model.entities.add_instance(dr, @hit[:tr] * Geom::Transformation.translation(Geom::Vector3d.new(0, -@f[:dock] * MM, 0)))
          rb.set_attribute(DICT, 'item', 'robo')
          rb.set_attribute(DICT, 'robo_fam', @f[:id])
          rb.set_attribute(DICT, 'home', st.persistent_id) if st.respond_to?(:persistent_id)
          model.commit_operation
          Roam.watch(model)
          Sketchup.status_text = "#{Robo.label(@f)}: 넣었습니다. 선택 화살표로 #{door ? '스테이션을 클릭하면 문이 열리며 로봇이 나오고' : '로봇을 클릭하면 돌아다니고'}, 로봇을 다시 클릭하면 스테이션으로 돌아갑니다. 계속 클릭하면 더 넣습니다. Esc = 끝내기"
        rescue StandardError => e
          model.abort_operation
          DabinAppliance.log("로봇청소기 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          UI.messagebox("로봇청소기를 넣지 못했습니다.\n#{e.message}")
        end
        @hit = nil
        view.invalidate
      end
    end

    # ================= 로봇을 클릭하면 돌아다니기 =================
    module Roam
      SPEED = 300.0                       # 1초에 가는 거리 (mm)
      TURN = 150.0 * Math::PI / 180       # 1초에 도는 각도
      SELECT_TOOL = 21022

      class SelWatch < Sketchup::SelectionObserver
        def onSelectionBulkChange(sel)
          Roam.picked(sel)
        end

        def onSelectionAdded(sel, _ent)
          Roam.picked(sel)
        end

        def onSelectionCleared(_sel)
          Roam.cleared
        end
      end

      class AppWatch < Sketchup::AppObserver
        def onNewModel(model)
          Roam.watch(model)
        end

        def onOpenModel(model)
          Roam.watch(model)
        end
      end

      def self.watch(model)
        return unless model
        @sel ||= {}
        old = @sel[model]
        begin
          model.selection.remove_observer(old) if old
        rescue StandardError
          nil
        end
        @sel[model] = SelWatch.new
        model.selection.add_observer(@sel[model])
      end

      def self.install
        watch(Sketchup.active_model)
        Sketchup.remove_observer(@app) if @app
        @app = AppWatch.new
        Sketchup.add_observer(@app)
      rescue StandardError => e
        DabinAppliance.log("로봇청소기 감시 준비 오류: #{e.class}: #{e.message}") if DabinAppliance.respond_to?(:log)
      end

      def self.states
        @states ||= {}
      end

      def self.cleared
        @cleared_at = Time.now.to_f
      end

      # 집(스테이션)에 들어가 있는 로봇과 그 스테이션. inst 가 둘 중 하나면 [로봇, 스테이션], 아니면 nil
      def self.home_pair(model, inst)
        case inst.get_attribute(DICT, 'item')
        when 'robo'
          return nil if states[inst]
          hm = home_of(model, inst)
          hm && hm[:station] && hm[:dock].distance(inst.transformation.origin) < 40.0 * MM ? [inst, hm[:station]] : nil
        when 'robo_station'
          r = docked_robot(model, inst)
          r && !states[r] ? [r, inst] : nil
        end
      rescue StandardError
        nil
      end

      # 선택 화살표로 로봇 하나만 골랐을 때: 돌아다니기 시작 / 스테이션으로 돌아가기
      # 로봇이 집에 들어가 있을 때는 첫 클릭에 로봇 + 스테이션이 함께 선택된다 (Delete 한 번에 둘 다 지워짐). 그 상태에서 한 번 더 클릭하면 돌아다닌다
      def self.picked(sel)
        return if @busy
        return unless sel.size == 1
        inst = sel.first
        return unless inst.is_a?(Sketchup::ComponentInstance)
        model = sel.model
        return unless model.tools.active_tool_id == SELECT_TOOL
        return unless inst.parent == model
        pair = home_pair(model, inst)
        if pair
          key = pair.map(&:entityID)
          now = Time.now.to_f
          again = @pair == key && (@cleared_at.nil? || @cleared_at < @paired_at.to_f || now - @cleared_at < 0.4)
          unless again
            @pair = key; @paired_at = now
            @busy = true
            UI.start_timer(0, false) do
              begin
                pair.each { |e| sel.add(e) if e.valid? && !sel.include?(e) }
                Sketchup.status_text = '로봇청소기 + 스테이션 선택됨: Delete 를 누르면 함께 지워집니다. 한 번 더 클릭하면 돌아다닙니다.'
              rescue StandardError => e
                DabinAppliance.log("로봇청소기 함께 선택 오류: #{e.class}: #{e.message}")
              ensure
                @busy = false
              end
            end
            return
          end
          @pair = nil
        end
        case inst.get_attribute(DICT, 'item')
        when 'robo' then nil
        when 'robo_station'      # 문이 닫힌 스테이션을 누르면 안에 있는 로봇이 나온다
          return unless inst.get_attribute(DICT, 'door') == 'closed'
          inst = docked_robot(model, inst)
          return unless inst
        else return
        end
        @busy = true
        UI.start_timer(0, false) do
          begin
            sel.clear if inst.valid?
            toggle(model, inst) if inst.valid?
          rescue StandardError => e
            DabinAppliance.log("로봇청소기 클릭 오류: #{e.class}: #{e.message}")
          ensure
            @busy = false
          end
        end
      rescue StandardError => e
        @busy = false
        DabinAppliance.log("로봇청소기 선택 오류: #{e.class}: #{e.message}")
      end

      def self.robots(model)
        model.entities.grep(Sketchup::ComponentInstance).select { |i| i.get_attribute(DICT, 'item') == 'robo' }
      end

      def self.stations(model)
        model.entities.grep(Sketchup::ComponentInstance).select { |i| i.get_attribute(DICT, 'item') == 'robo_station' }
      end

      # 그 스테이션 안에 들어가 있는 로봇
      def self.docked_robot(model, st)
        fam = Robo.find(st.get_attribute(DICT, 'robo_fam'))
        dock = Geom::Point3d.new(0, -fam[:dock] * MM, 0).transform(st.transformation)
        robots(model).find { |r| r.transformation.origin.distance(dock) < 40.0 * MM }
      end

      def self.station_of(model, inst)
        pid = inst.get_attribute(DICT, 'home')
        st = pid && model.respond_to?(:find_entity_by_persistent_id) ? model.find_entity_by_persistent_id(pid.to_i) : nil
        return st if st && st.valid? && st.is_a?(Sketchup::ComponentInstance)
        # 짝을 못 찾으면 같은 제품의 가장 가까운 스테이션으로
        fam = inst.get_attribute(DICT, 'robo_fam')
        list = stations(model)
        same = list.select { |s| s.get_attribute(DICT, 'robo_fam') == fam }
        (same.empty? ? list : same).min_by { |s| s.transformation.origin.distance(inst.transformation.origin) }
      end

      # 문 열기 / 닫기 (LG): 열린 모습·닫힌 모습 소스를 바꿔 끼운다
      def self.set_door(model, st, closed)
        return unless st && st.valid?
        fam = Robo.find(st.get_attribute(DICT, 'robo_fam'))
        return unless Robo.door?(fam)
        return if (st.get_attribute(DICT, 'door') == 'closed') == closed
        model.start_operation(closed ? '로봇청소기 문 닫기' : '로봇청소기 문 열기', true)
        st.definition = Build.station(model, fam, closed)
        st.set_attribute(DICT, 'door', closed ? 'closed' : 'open')
        model.commit_operation
        @rects = nil
      rescue StandardError => e
        model.abort_operation
        DabinAppliance.log("로봇청소기 문 오류: #{e.class}: #{e.message}")
      end

      def self.heading_of(tr)
        Math.atan2(-tr.yaxis.y, -tr.yaxis.x)      # 로봇의 앞(-Y)이 가리키는 방향
      end

      def self.tr_of(pos, heading)
        f = Geom::Vector3d.new(Math.cos(heading), Math.sin(heading), 0)
        ya = f.reverse
        Geom::Transformation.axes(pos, ya * Z_AXIS, ya, Z_AXIS)
      end

      def self.home_of(model, inst)
        st = station_of(model, inst)
        return nil unless st
        fam = Robo.find(st.get_attribute(DICT, 'robo_fam') || inst.get_attribute(DICT, 'robo_fam'))
        t = st.transformation
        dock = Geom::Point3d.new(0, -fam[:dock] * MM, 0).transform(t)
        out = Geom::Point3d.new(0, -(Robo.reach(fam) + fam[:rw] / 2.0 + 250.0) * MM, 0).transform(t)
        { dock: dock, out: out, heading: Math.atan2(-t.yaxis.y, -t.yaxis.x), station: st }
      end

      def self.toggle(model, inst)
        st = states[inst]
        if st && st[:mode] == :roam
          hm = home_of(model, inst)
          if hm
            st[:mode] = :home; st[:home] = hm; st[:leg] = 0
            set_door(model, hm[:station], false)
            Sketchup.status_text = '로봇청소기: 스테이션으로 돌아갑니다.'
          else
            states.delete(inst)
            Sketchup.status_text = '로봇청소기: 멈췄습니다 (짝이 되는 스테이션을 찾지 못해 그 자리에 섭니다).'
          end
        elsif st
          st[:mode] = :roam
          st[:leave] = 0.0
          Sketchup.status_text = '로봇청소기: 다시 돌아다닙니다. 한 번 더 클릭하면 스테이션으로 돌아갑니다.'
        else
          tr = inst.transformation
          fam = Robo.find(inst.get_attribute(DICT, 'robo_fam'))
          h = heading_of(tr)
          # 스테이션에서 다 빠져나올 때까지는 막힘 검사를 하지 않는다 (스테이션 안에 있으면 사방이 막혀 있어서)
          docked = (hm = home_of(model, inst)) && hm[:dock].distance(tr.origin) < 40.0 * MM
          set_door(model, hm[:station], false) if docked
          states[inst] = { mode: :roam, pos: tr.origin, heading: h, target: h, r: fam[:rw] / 2.0, h: fam[:rh] - (fam[:look] == 'rr' ? 0.0 : 20.0),
                           leave: docked ? (Robo.reach(fam) - fam[:dock] + fam[:rw] / 2.0 + 60.0) / SPEED : 0.0 }
          Sketchup.status_text = '로봇청소기: 돌아다니기 시작. 로봇을 한 번 더 클릭하면 스테이션으로 돌아갑니다.'
        end
        @last = Time.now.to_f
        @timer ||= UI.start_timer(0.04, true) { tick }
      end

      # 쏘아 보기 (자기 자신과 도면 그림은 건너뛴다). 거리(mm) 또는 nil
      def self.look(model, inst, org, dir)
        o = org
        5.times do
          r = model.raytest([o, dir])
          return nil unless r
          path = r[1] || []
          return org.distance(r[0]).to_f / MM unless path.include?(inst) || path.any? { |e| e.is_a?(Sketchup::Image) }
          o = r[0].offset(dir, 1.0 * MM)
        end
        nil
      end

      def self.wrap(a)
        a -= 2 * Math::PI while a > Math::PI
        a += 2 * Math::PI while a < -Math::PI
        a
      end

      # 스테이션(집) 자리 = 몸통 + 받침판·열린 문까지의 네모. 로봇 원이 거기로 더 파고들면 막힌 것
      def self.station_rects(model)
        now = Time.now.to_f
        if @rects.nil? || now - (@rects_at || 0) > 1.0
          @rects = stations(model).map do |s|
            fam = Robo.find(s.get_attribute(DICT, 'robo_fam'))
            deep = Robo.door?(fam) && s.get_attribute(DICT, 'door') == 'closed' ? fam[:body] : Robo.reach(fam)
            { inv: s.transformation.inverse, hw: fam[:sw] / 2.0, deep: deep }
          end
          @rects_at = now
        end
        @rects
      end

      def self.gap_to(rc, pt)
        q = pt.transform(rc[:inv])
        x = q.x.to_f / MM; y = q.y.to_f / MM
        dx = [x.abs - rc[:hw], 0.0].max
        dy = y > 0 ? y : (y < -rc[:deep] ? -rc[:deep] - y : 0.0)
        Math.sqrt(dx * dx + dy * dy)
      end

      def self.hits_station?(model, st, f, step)
        nxt = st[:pos].offset(f, (step + 10.0) * MM)
        station_rects(model).any? do |rc|
          g1 = gap_to(rc, nxt)
          g1 < st[:r] + 25.0 && g1 < gap_to(rc, st[:pos]) - 0.001
        end
      end

      def self.blocked?(model, inst, st, step)
        f = Geom::Vector3d.new(Math.cos(st[:heading]), Math.sin(st[:heading]), 0)
        side = f * Z_AXIS
        r = st[:r]
        return true if hits_station?(model, st, f, step)
        [30.0, st[:h] - 12.0].each do |z|
          [0.0, 0.45, -0.45, 0.9, -0.9].each do |k|
            # 몸통 바로 앞(3mm 밖)에서 쏜다. 22mm + 이번 걸음 안에 뭔가 있으면 막힌 것
            o = st[:pos].offset(Z_AXIS, z * MM).offset(f, (Math.sqrt([r * r - (k * r)**2, 0.0].max) + 3.0) * MM)
            o = o.offset(side, k * r * MM) if k != 0.0
            d = look(model, inst, o, f)
            return true if d && d < 22.0 + step
          end
        end
        # 바닥이 끊긴 곳 (계단·밖)으로는 가지 않는다. 바닥이 아예 없는 모델에서는 이 검사를 건너뛴다
        down = Z_AXIS.reverse
        here = look(model, inst, st[:pos].offset(Z_AXIS, 60.0 * MM), down)
        if here && here < 90.0
          ahead = look(model, inst, st[:pos].offset(f, (r + 40.0) * MM).offset(Z_AXIS, 60.0 * MM), down)
          return true if ahead.nil? || ahead > 90.0
        end
        false
      end

      def self.turn_to(st, dt)
        diff = wrap(st[:target] - st[:heading])
        return true if diff.abs < 0.02
        mv = [TURN * dt, diff.abs].min
        st[:heading] = wrap(st[:heading] + (diff > 0 ? mv : -mv))
        false
      end

      def self.step(model, inst, st, dt)
        case st[:mode]
        when :roam
          if turn_to(st, dt)
            d = SPEED * dt
            if st[:leave].to_f <= 0 && blocked?(model, inst, st, d)
              st[:target] = wrap(st[:heading] + (rand < 0.5 ? 1 : -1) * (95.0 + rand * 110.0) * Math::PI / 180)
            else
              st[:leave] = st[:leave].to_f - dt if st[:leave].to_f > 0      # 스테이션에서 나오는 동안은 그냥 앞으로
              st[:pos] = st[:pos].offset(Geom::Vector3d.new(Math.cos(st[:heading]), Math.sin(st[:heading]), 0), d * MM)
            end
          end
        when :home
          hm = st[:home]
          goal = st[:leg] == 0 ? hm[:out] : hm[:dock]
          v = goal - st[:pos]
          v.z = 0
          dist = v.length.to_f / MM
          if st[:leg] == 2
            st[:target] = hm[:heading]
            return :done if turn_to(st, dt)
          elsif st[:leg] == 1
            # 스테이션 앞에서 앞을 밖으로 향한 채 뒤로 들어간다
            st[:target] = hm[:heading]
            if turn_to(st, dt)
              mv = [SPEED * 0.6 * dt, dist].min
              st[:pos] = st[:pos].offset(v, mv * MM) if dist > 0.5
              st[:leg] = 2 if dist <= 0.5
            end
          else
            if dist < 8.0
              st[:leg] = 1
            else
              st[:target] = Math.atan2(v.y, v.x)
              st[:pos] = st[:pos].offset(v, [SPEED * dt, dist].min * MM) if turn_to(st, dt)
            end
          end
        end
        inst.move!(tr_of(st[:pos], st[:heading]))
        :go
      end

      def self.tick
        model = Sketchup.active_model
        now = Time.now.to_f
        dt = [[now - (@last || now), 0.1].min, 0.0].max
        @last = now
        states.keys.each do |inst|
          unless inst.valid? && inst.parent == model
            states.delete(inst)
            next
          end
          st = states[inst]
          if step(model, inst, st, dt) == :done
            inst.move!(tr_of(st[:home][:dock], st[:home][:heading]))
            states.delete(inst)
            @rects = nil
            set_door(model, st[:home][:station], true)
            Sketchup.status_text = '로봇청소기: 스테이션에 돌아왔습니다.'
          end
        end
        model.active_view.invalidate
        if states.empty?
          UI.stop_timer(@timer) if @timer
          @timer = nil
        end
      rescue StandardError => e
        DabinAppliance.log("로봇청소기 움직임 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.stop_timer(@timer) if @timer
        @timer = nil
        states.clear
      end
    end

    # ================= 설정창 =================
    module Panel
      def self.icon_data
        pth = File.join(File.dirname(__FILE__), 'icon.png')
        return '' unless File.exist?(pth)
        'data:image/png;base64,' + [File.binread(pth)].pack('m0')
      end

      def self.html
        rows = LIST.map { |f| { id: f[:id], brand: f[:brand], kind: f[:kind], name: f[:name], code: f[:code], full: Robo.full_name(f), look: f[:look], sw: f[:sw], sh: f[:sh], sd: f[:sd], rw: f[:rw], rh: f[:rh],
                                body: f[:body], cav: f[:cav], dock: f[:dock], reach: Robo.reach(f).round, guide: f[:guide], space: f[:space] || [], clear: f[:clear] || {} } }.to_json
        cur = Robo.pick[:id]
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;display:flex;flex-direction:column}
.head{display:flex;align-items:center;gap:10px;padding:10px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:28px;height:28px}
.head b{font-size:15px;white-space:nowrap}
.head span{font-size:12px;color:#7a8494;margin-left:auto;white-space:nowrap}
.kind{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px;margin-left:8px}
.kind button{border:0;background:transparent;border-radius:7px;padding:6px 14px;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.kind button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.wrap{flex:1;display:flex;gap:14px;padding:12px 16px 0;min-height:0}
.left{width:320px;display:flex;flex-direction:column;min-height:0}
.right{flex:1;display:flex;flex-direction:column;min-height:0;overflow-y:auto}
.seg{display:flex;background:#e3e7ee;border-radius:8px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:6px;padding:5px 0;font-size:12px;font-family:inherit;color:#4a5564;cursor:pointer}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.grid{flex:1;overflow-y:auto;display:grid;grid-template-columns:1fr;gap:8px;align-content:start;padding:8px 4px 8px 2px}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:8px 6px 7px;cursor:pointer;text-align:center}
.card:hover{border-color:#1f64d6}
.card.on{border:2px solid #1f64d6;background:#eef4ff}
.card svg{display:block;margin:0 auto}
.card b{display:block;font-size:12.5px;margin-top:4px}
.card span{display:block;font-size:11px;color:#7a8494}
.card i{font-style:normal;display:inline-block;font-size:11px;border-radius:5px;padding:1px 7px;margin-bottom:3px;background:#e8edf5;color:#3c4a60}
.card i.dd{background:#e2f3ea;color:#17724a}
.view{background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:7px 0 0}
#guide{font-size:12.5px;color:#4a5564;line-height:1.65;padding:6px 14px 4px;text-align:left}
#guide li{margin-left:16px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 16px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>가전</b>#{DabinAppliance.kind_bar('robot')}<span>고르기 → 확인 → 바닥 클릭</span></div>
<div class="wrap">
  <div class="left">
    <div class="seg" id="brand"></div>
    <div class="grid" id="grid"></div>
  </div>
  <div class="right">
    <div class="view">
      <div class="cap">앞에서 본 모양 (빨간 점선 = 제조사가 안내한 설치 공간)</div>
      <svg id="front" width="470" height="250" viewBox="0 0 470 250"></svg>
      <div class="cap">위에서 본 모양 (초록 점선 = 비워 둘 자리)</div>
      <svg id="plan" width="470" height="250" viewBox="0 0 470 250"></svg>
      <div id="guide"></div>
    </div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="sketchup.apply(sel)">확인</button></div>
<script>
var ROWS=#{rows},sel='#{cur}',brand='';
function el(i){return document.getElementById(i);}
function cur(){for(var i=0;i<ROWS.length;i++)if(ROWS[i].id==sel)return ROWS[i];return ROWS[0];}
function R(x,y,w,h,f,s,rx,ex){return '<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+f+'" stroke="'+(s||'none')+'" stroke-width="1"'+(rx?' rx="'+rx+'"':'')+(ex||'')+'/>';}
function botcol(a){return a.brand=='LG'?'#424348':'#e9e9e6';}
// 스테이션을 앞에서 본 그림. (cx, by) = 바닥 가운데, k = 배율
function front(a,k,cx,by){var w=a.sw*k,h=a.sh*k,cv=a.cav*k,x=cx-w/2,y=by-h,ln='#4a5564',o='';
  if(a.look=='ss'){o+=R(x,y,w,h,'#e2e0da',ln,5*k+2);o+=R(x+1,y,w-2,(a.kind=='fs'?9:14)*k+1,'#3a3b3e','none',3);
    o+=R(x+18*k,by-cv,w-36*k,cv,'#1e1f22','none',8*k);}
  else if(a.look=='lgo'){o+=R(x,y,w,h,'#f0efeb',ln,1);o+=R(x+2,by-cv,w-4,cv,'#1e1f22');
    o+='<line x1="'+x+'" y1="'+(by-cv)+'" x2="'+(x+w)+'" y2="'+(by-cv)+'" stroke="'+ln+'"/><line x1="'+x+'" y1="'+(by-cv-165*k)+'" x2="'+(x+w)+'" y2="'+(by-cv-165*k)+'" stroke="'+ln+'"/>';}
  else if(a.look=='lgh'){o+=R(x,y,w,h,'#2a2b2f',ln,1);o+=R(x,y+8*k,14*k,h-8*k,'#9ea0a4')+R(x+w-14*k,y+8*k,14*k,h-8*k,'#9ea0a4');
    o+=R(x+112*k,y+14*k,w-224*k,h-14*k,'#141518');}
  else{o+=R(x,y,w,h,'#ecece9',ln,3);o+=R(x+2,y,w-4,h-cv-6*k,'#babdc2',ln,10*k);
    if(a.kind=='fs')o+='<line x1="'+(x+2)+'" y1="'+(y+185*k)+'" x2="'+(x+w-2)+'" y2="'+(y+185*k)+'" stroke="'+ln+'"/>';
    o+=R(x+18*k,by-cv,w-36*k,cv,'#1e1f22');}
  // 로봇 (앞모습)
  var rw=a.rw*k,rh=(a.rh-(a.brand=='LG'?23:a.brand=='삼성'?16:0))*k;
  o+=R(cx-rw/2,by-rh-2,rw,rh,botcol(a),ln,3);
  o+=R(cx-(a.brand=='LG'?86:a.brand=='삼성'?39:52)*k,by-rh*0.78-2,(a.brand=='LG'?172:a.brand=='삼성'?78:104)*k,rh*0.56,'#141518','none',a.brand=='LG'?rh*0.28:2);
  return o;}
function dim(x0,y0,x1,y1,t,c,dx,dy){return '<line x1="'+x0+'" y1="'+y0+'" x2="'+x1+'" y2="'+y1+'" stroke="'+c+'" stroke-width="1.2"/><text x="'+((x0+x1)/2+(dx||0))+'" y="'+((y0+y1)/2+(dy||0))+'" font-size="12" font-weight="bold" fill="'+c+'" text-anchor="middle">'+t+'</text>';}
function grid(){var b='';['삼성','LG','로보락'].forEach(function(n){b+='<button class="'+(n==brand?'on':'')+'" data-k="'+n+'">'+n+'</button>';});el('brand').innerHTML=b;
  Array.prototype.forEach.call(el('brand').children,function(x){x.onclick=function(){brand=x.getAttribute('data-k');var f=ROWS.filter(function(r){return r.brand==brand;});if(f.length)sel=f[0].id;render();};});
  var h='';ROWS.filter(function(r){return r.brand==brand;}).forEach(function(r){
    h+='<div class="card'+(r.id==sel?' on':'')+'" data-id="'+r.id+'"><i class="'+r.kind+'">'+(r.kind=='dd'?'직배수 (자동 급배수)':'일반 (물통형)')+'</i><svg width="290" height="150" viewBox="0 0 290 150">'+front(r,0.23,145,142)+'</svg><b>'+r.full+'</b><span>스테이션 '+r.sw+' × '+r.sh+' × '+r.sd+' · 로봇 '+r.rw+' × '+r.rh+'</span></div>';});
  el('grid').innerHTML=h;Array.prototype.forEach.call(el('grid').children,function(c){c.onclick=function(){sel=c.getAttribute('data-id');render();};});}
function render(){var a=cur();brand=a.brand;grid();
  var red='#e0563f',blu='#1f64d6',grn='#17844f',o='';
  // 앞에서 본 그림
  var sp=a.space.length?a.space[0]:null,mw=Math.max(a.sw,sp?sp[0]:0),mh=Math.max(a.sh,sp?sp[1]:0);
  var k=Math.min(330/mw,170/mh),cx=235,by=206;
  o+='<rect x="0" y="0" width="470" height="250" fill="#eceef2"/><rect x="0" y="'+by+'" width="470" height="'+(250-by)+'" fill="#d9d2c4"/>';
  o+=front(a,k,cx,by);
  if(sp){o+='<rect x="'+(cx-sp[0]*k/2)+'" y="'+(by-sp[1]*k)+'" width="'+(sp[0]*k)+'" height="'+(sp[1]*k)+'" fill="none" stroke="'+red+'" stroke-width="1.5" stroke-dasharray="7 4"/>';
    o+='<text x="'+cx+'" y="'+(by-sp[1]*k-7)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">설치 공간 폭 '+sp[0]+' × 높이 '+sp[1]+' 이상</text>';}
  o+=dim(cx-a.sw*k/2,by+14,cx+a.sw*k/2,by+14,'폭 '+a.sw,blu,0,16);
  o+=dim(cx+mw*k/2+16,by-a.sh*k,cx+mw*k/2+16,by,'높이 '+a.sh,blu,34,4);
  el('front').innerHTML=o;
  // 위에서 본 그림 (벽이 위, 앞이 아래)
  var cl=a.clear||{},fr=cl.front||0,sd=cl.side||0,depth=Math.max(a.reach,a.body+fr),wid=a.sw+sd*2;
  var k2=Math.min(190/depth,400/Math.max(wid,a.sw+200)),wy=26,px=235,p='';
  p+='<rect x="0" y="0" width="470" height="250" fill="#f1ece2"/><rect x="0" y="0" width="470" height="'+wy+'" fill="#b9bec7"/><text x="10" y="17" font-size="11" fill="#fff">벽 (또는 가구 안쪽)</text>';
  if(fr){var hw2=(sd?a.sw/2+sd:Math.max(a.sw,a.rw)/2+60)*k2;p+='<rect x="'+(px-hw2)+'" y="'+wy+'" width="'+(hw2*2)+'" height="'+((a.body+fr)*k2)+'" fill="rgba(23,132,79,.07)" stroke="'+grn+'" stroke-width="1.4" stroke-dasharray="7 4"/>';
    p+='<text x="'+(px+hw2-6)+'" y="'+(wy+(a.body+fr)*k2-7)+'" font-size="12" font-weight="bold" fill="'+grn+'" text-anchor="end">앞 '+(fr/1000)+'m 비우기'+(sd?' · 양옆 '+(sd/1000)+'m':'')+'</text>';}
  p+=R(px-a.sw*k2/2,wy+a.body*k2-1,a.sw*k2,(a.reach-a.body)*k2+1,'#3a3b3f','#2a2b2f',2);
  p+=R(px-a.sw*k2/2,wy,a.sw*k2,a.body*k2,a.look=='ss'?'#3a3b3e':a.look=='lgo'?'#f0efeb':a.look=='lgh'?'#2a2b2f':'#ecece9','#4a5564',3);
  p+='<circle cx="'+px+'" cy="'+(wy+a.dock*k2)+'" r="'+(a.rw*k2/2)+'" fill="'+botcol(a)+'" stroke="#4a5564" stroke-dasharray="'+(a.dock+a.rw/2<=a.body?'4 3':'0')+'"/>';
  p+='<path d="M'+px+' '+(wy+a.reach*k2+8)+' v26 m-7 -9 l7 9 l7 -9" fill="none" stroke="#f07814" stroke-width="2.4"/><text x="'+(px+12)+'" y="'+(wy+a.reach*k2+30)+'" font-size="11" font-weight="bold" fill="#f07814">앞</text>';
  p+=dim(px-a.sw*k2/2-14,wy,px-a.sw*k2/2-14,wy+a.reach*k2,'깊이 '+a.reach,blu,-40,4);
  el('plan').innerHTML=p;
  var g='<b style="color:'+blu+'">'+a.full+'</b> · '+(a.kind=='dd'?'직배수 (자동 급배수)':'일반 (물통형)')+'<br>';
  a.guide.forEach(function(t){g+='<li>'+t+'</li>';});
  if(a.space.length>1){g+='<li>빨간 점선은 첫 번째 조건('+a.space[0][3]+')으로 그렸습니다</li>';}
  g+='<span style="color:#8a93a1">넣을 때: 바닥을 클릭하면 스테이션과 로봇이 놓입니다 (아무것도 뚫지 않음). Tab = 90도씩 돌리기.<br>넣은 뒤: 선택 화살표로 로봇을 클릭하면 돌아다니고, 한 번 더 클릭하면 스테이션으로 돌아갑니다.'+(a.brand=='LG'?'<br>LG는 로봇이 들어가 있으면 문이 닫혀 있습니다. 스테이션을 클릭하면 문이 열리며 로봇이 나오고, 돌아오면 다시 닫힙니다.':'')+'</span>';
  el('guide').innerHTML=g;}
render();
</script></body></html>
        HTML
      end

      def self.show
        @dlg.close if @dlg && @dlg.visible?
        @dlg = UI::HtmlDialog.new(dialog_title: '가전', preferences_key: 'DabinApplianceRobo1',
                                  width: 860, height: 800, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('apply') do |_ctx, fam|
          Sketchup.write_default(DICT, 'robo_fam', Robo.find(fam)[:id])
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
      DabinAppliance.log("로봇청소기 설정창 오류: #{e.class}: #{e.message}")
      UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
    end

    Roam.install if defined?(Sketchup) && Sketchup.respond_to?(:active_model)
  end
end
