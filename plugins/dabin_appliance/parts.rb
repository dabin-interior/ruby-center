# encoding: UTF-8
# 다빈 가전 - 품번 표와 모양 틀 (스케치업 없이도 계산되는 부분)
module DabinAppliance
  module Data
    # 품번 표. codes = 품번 앞자리(이걸로 찾는다) / w·h·d = 가로·높이·깊이(mm, 제조사 표기) / type = 문 구성 틀
    #   sbs 양문형(좌우 통문 2짝) · 1d 1도어 · 2d 2도어(위 냉장, 아래 냉동) · 4d 4도어 · k3 김치 3도어(위 문 + 서랍 2) · k4 김치 4도어(위 문 2 + 서랍 2)
    #   fs = 프리스탠딩(깊어서 장 앞으로 나온다. 옆 50 띄움, 다른 제품과 페어 설치 불가 — 삼성·LG 안내 기준) /
    #   eg = 냉장고장 옆판과 이 제품 사이 틈 / fm = 틈 4mm 로 붙는 계열(삼성 키친핏 Max, LG Fit & Max) / oh·od = 냉장고장 안쪽 최소 높이·깊이
    FRIDGES = [
      { id: 'rf60', brand: '삼성', name: '비스포크 냉장고 4도어 키친핏', codes: %w[RF60], ex: 'RF60DB9KF2AP', w: 912.0, h: 1853.0, d: 697.0, type: '4d', eg: 12.0, oh: 1900.0, od: 700.0 },
      { id: 'rm70f', brand: '삼성', name: '비스포크 AI 4도어 키친핏 Max', codes: %w[RM70F], ex: 'RM70F64Q1XJ', w: 912.0, h: 1853.0, d: 683.0, type: '4d', eg: 4.0, fm: true, oh: 1900.0, od: 700.0 },
      { id: 'rb33', brand: '삼성', name: '비스포크 냉장고 2도어 키친핏', codes: %w[RB33], ex: 'RB33A3662AP', w: 595.0, h: 1853.0, d: 669.0, type: '2d', eg: 5.0, oh: 1900.0, od: 700.0 },
      { id: 'rr40', brand: '삼성', name: '비스포크 1도어 키친핏 (냉장)', codes: %w[RR40 RR39], ex: 'RR40C7985AP', w: 595.0, h: 1853.0, d: 688.0, type: '1d', eg: 5.0, oh: 1900.0, od: 700.0 },
      { id: 'rz34', brand: '삼성', name: '비스포크 1도어 키친핏 (냉동)', codes: %w[RZ34], ex: 'RZ34C7855AP', w: 595.0, h: 1853.0, d: 688.0, type: '1d', eg: 5.0, oh: 1900.0, od: 700.0 },
      { id: 'rq34', brand: '삼성', name: '김치플러스 1도어 키친핏', codes: %w[RQ34 RQ32], ex: 'RQ34C7915AP', w: 595.0, h: 1853.0, d: 688.0, type: '1d', eg: 5.0, oh: 1900.0, od: 700.0 },
      { id: 'rz24', brand: '삼성', name: '비스포크 1도어 키친핏 (변온)', codes: %w[RZ24], ex: 'RZ24C58G0AP', w: 455.0, h: 1853.0, d: 638.0, type: '1d', eg: 5.0, oh: 1900.0, od: 700.0 },
      { id: 'inf1', brand: '삼성', name: 'Infinite Line 1도어 키친핏', codes: %w[RR40C99 RZ38C98 RQ38C99 RW33C99], ex: 'RR40C9981APG', w: 595.0, h: 1855.0, d: 688.0, type: '1d', eg: 5.0, oh: 1900.0, od: 700.0 },
      { id: 'rq42', brand: '삼성', name: '김치플러스 4도어 키친핏', codes: %w[RQ42], ex: 'RQ42DB94Q2AP', w: 795.0, h: 1853.0, d: 697.0, type: 'k4', eg: 12.0, oh: 1900.0, od: 700.0 },
      { id: 'rk80', brand: '삼성', name: '김치플러스 4도어 키친핏 Max', codes: %w[RK80F42], ex: 'RK80F42C2A', w: 799.0, h: 1853.0, d: 697.0, type: 'k4', eg: 4.0, fm: true, oh: 1900.0, od: 700.0 },
      { id: 'rq33', brand: '삼성', name: '김치플러스 3도어 키친핏', codes: %w[RQ33], ex: 'RQ33DB74E1AP', w: 695.0, h: 1853.0, d: 600.0, type: 'k3', eg: 12.0, oh: 1900.0, od: 700.0 },
      { id: 'rf85', brand: '삼성', name: '비스포크 냉장고 4도어 프리스탠딩', codes: %w[RF85], ex: 'RF85B9001AP', w: 912.0, h: 1853.0, d: 930.0, type: '4d', eg: 50.0, fs: true, oh: 1900.0, od: 700.0 },
      { id: 'rm90', brand: '삼성', name: '비스포크 AI 하이브리드 4도어 프리스탠딩', codes: %w[RM90F RM80F], ex: 'RM90F91D1W', w: 912.0, h: 1853.0, d: 930.0, type: '4d', eg: 50.0, fs: true, oh: 1900.0, od: 700.0 },
      { id: 'rf90', brand: '삼성', name: '비스포크 냉장고 4도어 프리스탠딩 (905L)', codes: %w[RF90], ex: 'RF90DG9012S9', w: 912.0, h: 1830.0, d: 922.0, type: '4d', eg: 50.0, fs: true, oh: 1900.0, od: 700.0 },
      { id: 'rs84', brand: '삼성', name: '양문형 냉장고 프리스탠딩', codes: %w[RS84], ex: 'RS84DB5002CW', w: 912.0, h: 1780.0, d: 915.0, type: 'sbs', eg: 50.0, fs: true, oh: 1900.0, od: 700.0 },
      { id: 'rs70', brand: '삼성', name: '양문형 냉장고 (깊이 716)', codes: %w[RS70F], ex: 'RS70F65Q2Y', w: 912.0, h: 1786.0, d: 716.0, type: 'sbs', eg: 50.0, fs: true, oh: 1900.0, od: 700.0 },
      { id: 'rk80fs', brand: '삼성', name: 'AI 김치플러스 4도어 프리스탠딩', codes: %w[RK80F58], ex: 'RK80F58B1A', w: 799.0, h: 1853.0, d: 892.0, type: 'k4', eg: 50.0, fs: true, oh: 1900.0, od: 700.0 },
      { id: 'lg_m626', brand: 'LG', name: '디오스 오브제 냉장고 4도어 Fit & Max', codes: %w[M626], ex: 'M626GBB032', w: 914.0, h: 1860.0, d: 698.0, type: '4d', eg: 4.0, fm: true, oh: 1875.0, od: 700.0 },
      { id: 'lg_g646', brand: 'LG', name: '디오스 AI 오브제 냉장고 4도어 Fit & Max', codes: %w[G646], ex: 'G646GBB021', w: 914.0, h: 1860.0, d: 698.0, type: '4d', eg: 4.0, fm: true, oh: 1869.0, od: 700.0 },
      { id: 'lg_d646', brand: 'LG', name: '디오스 AI 오브제 Fit & Max (컨버터블 드로어)', codes: %w[D646], ex: 'D646MEE021', w: 914.0, h: 1860.0, d: 698.0, type: 'k4', eg: 4.0, fm: true, oh: 1869.0, od: 700.0 },
      { id: 'lg_m516', brand: 'LG', name: '디오스 오브제 냉장고 4도어 Fit & Max (500L)', codes: %w[M516], ex: 'M516GGA012S', w: 835.0, h: 1860.0, d: 685.0, type: '4d', eg: 4.0, fm: true, oh: 1875.0, od: 700.0 },
      { id: 'lg_q336', brand: 'LG', name: '모던엣지 AI 냉장고 2도어 Fit & Max', codes: %w[Q336], ex: 'Q336MEE153', w: 597.0, h: 1860.0, d: 674.0, type: '2d', eg: 4.0, fm: true, oh: 1869.0, od: 700.0 },
      { id: 'lg_x324', brand: 'LG', name: '컨버터블 패키지 1도어 Fit & Max (냉장)', codes: %w[X324 X326], ex: 'X324GB3S', w: 598.0, h: 1860.0, d: 670.0, type: '1d', eg: 4.0, fm: true, oh: 1875.0, od: 700.0 },
      { id: 'lg_y324', brand: 'LG', name: '컨버터블 패키지 1도어 Fit & Max (냉동)', codes: %w[Y324 Y326], ex: 'Y326GQ5', w: 598.0, h: 1860.0, d: 670.0, type: '1d', eg: 4.0, fm: true, oh: 1875.0, od: 700.0 },
      { id: 'lg_z386', brand: 'LG', name: '디오스 AI 오브제 김치톡톡 3도어 Fit & Max', codes: %w[Z386], ex: 'Z386GBB281', w: 697.0, h: 1860.0, d: 696.0, type: 'k3', eg: 4.0, fm: true, oh: 1869.0, od: 700.0 },
      { id: 'lg_z334', brand: 'LG', name: '디오스 오브제 김치톡톡 3도어 Fit & Max', codes: %w[Z334], ex: 'Z334GBB122', w: 666.0, h: 1860.0, d: 685.0, type: 'k3', eg: 4.0, fm: true, oh: 1875.0, od: 700.0 },
      { id: 'lg_m625', brand: 'LG', name: '디오스 오브제 냉장고 4도어 빌트인 타입', codes: %w[M625 M623], ex: 'M625MRH052S', w: 914.0, h: 1860.0, d: 698.0, type: '4d', eg: 16.5, oh: 1880.0, od: 700.0 },
      { id: 'lg_q342', brand: 'LG', name: '모던엣지 냉장고 2도어 빌트인 타입', codes: %w[Q342], ex: 'Q342GBB153', w: 595.0, h: 1860.0, d: 676.0, type: '2d', eg: 16.5, oh: 1880.0, od: 700.0 },
      { id: 'lg_x322', brand: 'LG', name: '컨버터블 패키지 1도어 (냉장)', codes: %w[X322], ex: 'X322GB3S', w: 595.0, h: 1860.0, d: 670.0, type: '1d', eg: 16.5, oh: 1880.0, od: 700.0 },
      { id: 'lg_y322', brand: 'LG', name: '컨버터블 패키지 1도어 (냉동)', codes: %w[Y322], ex: 'Y322GB3S', w: 595.0, h: 1860.0, d: 670.0, type: '1d', eg: 16.5, oh: 1880.0, od: 700.0 },
      { id: 'lg_z322', brand: 'LG', name: '컨버터블 패키지 1도어 (김치)', codes: %w[Z322], ex: 'Z322GN8CS', w: 595.0, h: 1860.0, d: 670.0, type: '1d', eg: 16.5, oh: 1880.0, od: 700.0 },
      { id: 'lg_z484', brand: 'LG', name: '디오스 오브제 김치톡톡 4도어 Fit & Max', codes: %w[Z484], ex: 'Z484GBB173', w: 835.0, h: 1860.0, d: 685.0, type: 'k4', eg: 4.0, fm: true, oh: 1875.0, od: 700.0 },
      { id: 'lg_m875', brand: 'LG', name: '디오스 오브제 냉장고 4도어 프리스탠딩', codes: %w[M875 M874], ex: 'M875GBB031S', w: 914.0, h: 1860.0, d: 918.0, type: '4d', eg: 50.0, fs: true, oh: 1880.0, od: 700.0 },
      { id: 'lg_s834', brand: 'LG', name: '디오스 오브제 양문형 냉장고 프리스탠딩', codes: %w[S834], ex: 'S834MEE111', w: 913.0, h: 1790.0, d: 913.0, type: 'sbs', eg: 50.0, fs: true, oh: 1810.0, od: 700.0 },
      { id: 'lg_z495', brand: 'LG', name: '디오스 AI 오브제 김치톡톡 4도어 프리스탠딩', codes: %w[Z495], ex: 'Z495GBB261', w: 835.0, h: 1860.0, d: 838.0, type: 'k4', eg: 50.0, fs: true, oh: 1880.0, od: 700.0 },
      { id: 'lg_z333', brand: 'LG', name: '디오스 오브제 김치톡톡 3도어 스탠드형', codes: %w[Z333], ex: 'Z333GCB161', w: 666.0, h: 1860.0, d: 685.0, type: 'k3', eg: 50.0, fs: true, oh: 1880.0, od: 700.0 }
    ].freeze

    def self.find(id)
      FRIDGES.find { |f| f[:id] == id.to_s }
    end

    # 품번으로 찾는다 (가장 길게 맞는 앞자리)
    def self.match(code)
      c = code.to_s.upcase.gsub(/[^A-Z0-9]/, '')
      best = nil; len = 0
      FRIDGES.each do |f|
        f[:codes].each do |k|
          next unless c.start_with?(k) && k.length > len
          best = f; len = k.length
        end
      end
      best
    end
  end

  module Parts
    DOOR_T = 62.0   # 문 두께 (패널 포함)
    SEAL = 3.0      # 문과 몸통 사이 틈 (가스켓)
    FOOT = 40.0     # 바닥에서 문 밑까지
    TOPC = 12.0     # 문 위 힌지 덮개 높이
    HGAP = 22.0     # 위아래 문 사이 손잡이 홈
    VGAP = 4.0      # 좌우 문 사이 틈
    SIDE = 2.0      # 몸통이 문보다 안쪽으로 들어간 양

    # 문 나눔. [[이름, x0, x1, z0, z1, 여닫이?(힌지 쪽 'L'/'R') 또는 nil(서랍)], …]
    def self.doors(type, w, h, hinge)
      zb = FOOT; zt = h - TOPC; span = zt - zb; cx = w / 2.0; hg = hinge == 'R' ? 'R' : 'L'
      case type
      when '2d'
        zs = zb + span * 0.40
        [['아래 문 (냉동)', 0.0, w, zb, zs - HGAP / 2, hg], ['위 문 (냉장)', 0.0, w, zs + HGAP / 2, zt, hg]]
      when 'sbs'
        [['왼쪽 문 (냉동)', 0.0, cx - VGAP / 2, zb, zt, 'L'], ['오른쪽 문 (냉장)', cx + VGAP / 2, w, zb, zt, 'R']]
      when '4d'
        zs = zb + span * 0.40
        [['왼쪽 아래 문', 0.0, cx - VGAP / 2, zb, zs - HGAP / 2, 'L'], ['오른쪽 아래 문', cx + VGAP / 2, w, zb, zs - HGAP / 2, 'R'],
         ['왼쪽 위 문', 0.0, cx - VGAP / 2, zs + HGAP / 2, zt, 'L'], ['오른쪽 위 문', cx + VGAP / 2, w, zs + HGAP / 2, zt, 'R']]
      when 'k3'
        z1 = zb + span * 0.25; z2 = zb + span * 0.50
        [['아래 서랍', 0.0, w, zb, z1 - HGAP / 2, nil], ['가운데 서랍', 0.0, w, z1 + HGAP / 2, z2 - HGAP / 2, nil], ['위 문', 0.0, w, z2 + HGAP / 2, zt, hg]]
      when 'k4'
        z1 = zb + span * 0.25; z2 = zb + span * 0.50
        [['아래 서랍', 0.0, w, zb, z1 - HGAP / 2, nil], ['가운데 서랍', 0.0, w, z1 + HGAP / 2, z2 - HGAP / 2, nil],
         ['왼쪽 위 문', 0.0, cx - VGAP / 2, z2 + HGAP / 2, zt, 'L'], ['오른쪽 위 문', cx + VGAP / 2, w, z2 + HGAP / 2, zt, 'R']]
      else
        [['문', 0.0, w, zb, zt, hg]]
      end
    end

    PANEL_T = 6.0   # 문 앞 패널 두께
    FIL = 2.2       # 패널 앞 모서리 둥글림
    RC = 4.0        # 패널 네 귀퉁이 둥글림
    GRIP = 22.0     # 손잡이 홈 높이
    # 패널 색. [이름, RGB, 브랜드]  (RGB 는 이름에 맞춰 잡은 근사치)
    COLORS = { 'white' => ['코타 화이트', [244, 244, 241], '삼성'], 'gwhite' => ['글램 화이트', [250, 250, 250], '삼성'], 'vanilla' => ['글램 바닐라', [240, 232, 212], '삼성'],
               'beige' => ['새틴 베이지', [226, 216, 200], '삼성'], 'gray' => ['새틴 그레이', [178, 180, 182], '삼성'], 'charcoal' => ['코타 차콜', [72, 74, 78], '삼성'],
               'green' => ['새틴 세이지 그린', [184, 198, 182], '삼성'], 'blue' => ['코타 모닝블루', [176, 198, 214], '삼성'], 'pink' => ['글램 핑크', [238, 210, 208], '삼성'],
               'peach' => ['글램 피치', [244, 214, 194], '삼성'], 'navy' => ['글램 네이비', [44, 58, 84], '삼성'], 'violet' => ['쉬머 바이올렛', [186, 178, 204], '삼성'],
               'lwhite' => ['크림 화이트', [242, 240, 232], 'LG'], 'lewhite' => ['에센스 화이트', [248, 248, 246], 'LG'], 'lbeige' => ['베이지', [222, 208, 190], 'LG'],
               'lalmond' => ['아몬드', [214, 196, 172], 'LG'], 'ltaupe' => ['토프', [152, 140, 128], 'LG'], 'lgray' => ['크림 그레이', [202, 202, 198], 'LG'],
               'lsilver' => ['실버', [190, 192, 195], 'LG'], 'lpink' => ['클레이 핑크', [214, 182, 172], 'LG'], 'lpeach' => ['크림 피치', [240, 214, 196], 'LG'],
               'lsky' => ['크림 스카이', [198, 214, 224], 'LG'], 'lgreen' => ['그린', [112, 132, 114], 'LG'], 'lnavy' => ['네이비', [50, 60, 80], 'LG'] }.freeze

    # 문마다 손잡이 홈이 어느 쪽에 있는지: 위에 다른 문이 있으면 윗변, 맨 윗줄이면 아랫변
    def self.grip_side(q, zt)
      (q[4] - zt).abs < 0.01 ? :bottom : :top
    end

    # 귀퉁이가 둥근 네모의 둘레 점 [[u, v], …] (반시계). ins 만큼 안쪽으로
    def self.rrect(u0, u1, v0, v1, r, ins = 0.0, k = 4)
      rr = [r - ins, 0.0].max; pts = []
      [[u1 - ins - rr, v1 - ins - rr, 0], [u0 + ins + rr, v1 - ins - rr, 90], [u0 + ins + rr, v0 + ins + rr, 180], [u1 - ins - rr, v0 + ins + rr, 270]].each do |cu, cv, a0|
        (0..k).each do |i|
          t = (a0 + 90.0 * i / k) * Math::PI / 180.0
          pts << [cu + rr * Math.cos(t), cv + rr * Math.sin(t)]
        end
      end
      pts
    end

    # 둘레 두 줄 사이를 면으로 잇는다
    def self.skin(out, la, lb)
      n = la.size
      n.times { |i| j = (i + 1) % n; out << [la[i], la[j], lb[j], lb[i]] }
    end

    # 문 한 짝의 면들. { panel:, seam:, frame:, grip: }  면 = [[x, y, z], …] (mm)
    #   앞 패널(귀퉁이·앞 모서리 둥글림) + 가는 이음 틈 + 뒤 문틀(메탈) + 손잡이 홈(문틀 한쪽을 파낸 면)
    def self.door_polys(x0, x1, z0, z1, yf, yd, grip)
      out = { panel: [], seam: [], frame: [], grip: [] }
      yp = yf + PANEL_T
      loop3 = lambda { |ins, y, r| rrect(x0, x1, z0, z1, r, ins).map { |x, z| [x, y, z] } }
      l0 = loop3.call(FIL, yf, RC)
      out[:panel] << l0.reverse
      prev = l0
      [30.0, 60.0, 90.0].each do |t|
        a = t * Math::PI / 180.0
        cur = loop3.call(FIL * (1 - Math.sin(a)), yf + FIL * (1 - Math.cos(a)), RC)
        skin(out[:panel], prev, cur)
        prev = cur
      end
      side = loop3.call(0.0, yp, RC)
      skin(out[:panel], prev, side)
      # 패널과 문틀 사이 가는 틈 (어두운 선)
      s1 = loop3.call(1.6, yp, RC); s2 = loop3.call(1.6, yp + 1.4, RC)
      skin(out[:seam], side, s1)
      skin(out[:seam], s1, s2)
      # 문틀: (y, z) 단면을 x 방향으로 민다. 손잡이 홈 쪽은 앞부분을 파낸다
      ins = 0.6; yq = yp + 1.4; fx0 = x0 + ins; fx1 = x1 - ins; fz0 = z0 + ins; fz1 = z1 - ins
      if grip == :top
        low = [[yq, fz0], [yd, fz0], [yd, fz1 - GRIP], [yq, fz1 - GRIP]]
        up = [[yq + 24.0, fz1 - GRIP], [yd, fz1 - GRIP], [yd, fz1], [yq + 32.0, fz1]]
        walls = [[low[0], low[1], :frame], [low[1], up[2], :frame], [up[2], up[3], :frame], [up[3], up[0], :grip], [up[0], low[3], :grip], [low[3], low[0], :frame]]
      else
        low = [[yq, fz0 + GRIP], [yd, fz0 + GRIP], [yd, fz1], [yq, fz1]]
        up = [[yq + 32.0, fz0], [yd, fz0], [yd, fz0 + GRIP], [yq + 24.0, fz0 + GRIP]]
        walls = [[low[3], low[2], :frame], [low[2], up[1], :frame], [up[1], up[0], :frame], [up[0], up[3], :grip], [up[3], low[0], :grip], [low[0], low[3], :frame]]
      end
      walls.each { |p, q, m| out[m] << [[fx0, p[0], p[1]], [fx1, p[0], p[1]], [fx1, q[0], q[1]], [fx0, q[0], q[1]]] }
      [fx0, fx1].each { |x| [low, up].each { |sec| out[:frame] << sec.map { |y, z| [x, y, z] } } }
      out
    end

    # 귀퉁이가 둥근 납작한 덮개 (위에서 본 모양이 둥근 네모)
    def self.cap_polys(x0, x1, y0, y1, z0, z1, r)
      out = []
      lo = rrect(x0, x1, y0, y1, r).map { |x, y| [x, y, z0] }
      e = [z1 - z0, 2.5].min * 0.6
      mid = rrect(x0, x1, y0, y1, r).map { |x, y| [x, y, z1 - e] }
      top = rrect(x0, x1, y0, y1, r, e).map { |x, y| [x, y, z1] }
      skin(out, lo, mid)
      skin(out, mid, top)
      out << top
      out
    end

    # 둥근 다리 (받침 + 기둥)
    def self.leg_polys(cx, cy, h)
      out = []
      ring = lambda { |r, z| (0...12).map { |i| a = 2 * Math::PI * i / 12; [cx + r * Math.cos(a), cy + r * Math.sin(a), z] } }
      a = ring.call(21.0, 0.0); b = ring.call(21.0, 5.0); c = ring.call(13.0, 6.5); d = ring.call(13.0, h)
      skin(out, a, b)
      skin(out, b, c)
      skin(out, c, d)
      out << a.reverse
      out
    end

    # 냉장고 한 대의 면으로 만든 부품들 (문·힌지 덮개·다리). [[이름, {재질 => 면들}], …]
    def self.fridge_meshes(type, w, h, d, hinge = 'L')
      yf = -d; yd = yf + DOOR_T; yb = yd + SEAL; zt = h - TOPC
      ds = doors(type, w, h, hinge)
      # 맨 윗줄 문은 :panel(위 칸 색), 그 아래는 :panel2(아래 칸 색)
      out = ds.map do |q|
        h2 = door_polys(q[1], q[2], q[3], q[4], yf, yd, grip_side(q, zt))
        h2[:panel2] = h2.delete(:panel) unless (q[4] - zt).abs < 0.01
        [q[0], h2]
      end
      ds.select { |q| (q[4] - zt).abs < 0.01 && q[5] }.each do |nm, x0, x1, _z0, _z1, hg|
        hx0 = hg == 'L' ? x0 + 3.0 : x1 - 93.0
        out << ["힌지 덮개 (#{nm})", { top: cap_polys(hx0, hx0 + 90.0, yf + 14.0, yb + 58.0, zt, h, 9.0) }]
      end
      out << ['윗면 덮개', { top: cap_polys(w / 2.0 - 150.0, w / 2.0 + 150.0, -150.0, -24.0, zt + 2.0, h - 2.0, 8.0) }]
      [[38.0, yb + 48.0], [w - 38.0, yb + 48.0], [38.0, -52.0], [w - 38.0, -52.0]].each_with_index do |(x, y), i|
        out << ["다리 #{i + 1}", { leg: leg_polys(x, y, 18.0) }]
      end
      out
    end

    # 냉장고 한 대의 부품 상자들(문 빼고). 원점 = 뒤 왼쪽 바닥 모서리, 앞(문) = -y
    #   [[이름, 재질, x0, x1, y0, y1, z0, z1], …]   재질: :body 몸통 / :dark 틈·그릴 / :top 윗판 / :slat 통풍구 살
    def self.fridge(type, w, h, d, hinge = 'L')
      out = []
      yf = -d; yd = yf + DOOR_T; yb = yd + SEAL        # 문 앞면 / 문 뒷면 / 몸통 앞면
      zt = h - TOPC; mh = 190.0                         # mh = 뒤 아래 기계실 높이
      out << ['몸통', :body, SIDE, w - SIDE, yb, 0.0, mh, zt - 2.0]
      out << ['몸통 아래', :body, SIDE, w - SIDE, yb, -12.0, 18.0, mh]
      out << ['기계실 덮개', :dark, 30.0, w - 30.0, -12.0, -9.0, 26.0, mh - 8.0]
      6.times { |i| out << ["기계실 통풍구 #{i + 1}", :slat, 60.0, w - 60.0, -9.0, -4.0, 40.0 + i * 22.0, 52.0 + i * 22.0] }
      out << ['윗판', :top, SIDE, w - SIDE, yb, 0.0, zt - 2.0, zt + 2.0]
      out << ['가스켓', :dark, 6.0, w - 6.0, yd, yb, FOOT + 6.0, zt - 6.0]
      out << ['아래 앞 덮개', :body, 8.0, w - 8.0, yb, yb + 8.0, 19.0, FOOT - 6.0]
      out << ['아래 그릴', :dark, 14.0, w - 14.0, yb + 8.0, yb + 14.0, 3.0, 19.0]
      # 아래 그릴의 가로 살
      4.times { |i| out << ["아래 그릴 살 #{i + 1}", :slat, 24.0, w - 24.0, yb + 6.5, yb + 8.0, 6.0 + i * 3.0, 7.2 + i * 3.0] }
      out
    end

    # ---------------- 냉장고장 ----------------
    CAB_T = 18.0      # EP·몸통 판 두께
    CAB_DT = 18.0     # 위 장 문 두께
    CAB_MH = 60.0     # 몰딩 높이
    CAB_IN_SHOW = 20.0   # 속몰딩이 정면에서 보이는 높이

    # 위 장 문이 나뉘는 자리(x). 냉장고 문 한 줄에 위 장 문 하나: 4도어류는 2짝, 나머지는 1짝
    #   us = [{type:, w:}, …], xs = 각 제품 왼쪽 x, gw = 장 안쪽 가로.  [[모든 경계…], [제품 사이 경계…]]
    def self.cab_bounds(us, xs, gw)
      all = [0.0]; unit = []
      us.each_with_index do |u, i|
        all << xs[i] + u[:w] / 2.0 if %w[4d k4 sbs].include?(u[:type].to_s)
        next unless us[i + 1]
        b = (xs[i] + u[:w] + xs[i + 1]) / 2.0
        all << b
        unit << b
      end
      all << gw
      [all, unit]
    end

    # 몰딩 종류별 높이. [몸통 윗면, 문 윗선, 몰딩 상자 [y0, y1] 또는 nil]   (gd = 장 깊이, hh = 최종 높이)
    def self.cab_tops(mould, hh, gd)
      case mould.to_s
      when 'in' then [hh - CAB_MH, hh - CAB_IN_SHOW, [-gd + CAB_DT, -gd + CAB_DT * 2]]   # 문이 속몰딩을 덮고 위로 20mm만 보인다
      when 'out' then [hh - CAB_MH, hh - CAB_MH - 3.0, [-gd, -gd + CAB_DT]]
      else [hh, hh - 3.0, nil]
      end
    end

    # 냉장고장 부품 상자들. 원점 = 장 안쪽 뒤 왼쪽 바닥 구석, 앞 = -y
    #   [[이름, 재질, x0, x1, y0, y1, z0, z1], …]   재질: :ep 옆판 / :cbody 위 장 몸통 / :cdoor 위 장 문 / :cmould 몰딩
    #   gw·gh·gd = 장 안쪽 가로·냉장고 칸 높이·깊이, hh = 최종 높이, fh = 냉장고 높이, tgap = 냉장고와 위 장 문 사이 틈
    def self.cabinet(us, xs, gw, gh, gd, hh, mould, fh, tgap)
      out = []; t = CAB_T
      gh = [gh, fh + tgap].max                      # 위 장 몸통 밑은 문 아랫선보다 낮지 않게
      out << ['EP (왼쪽)', :ep, -t, 0.0, -gd, 0.0, 0.0, hh]
      out << ['EP (오른쪽)', :ep, gw, gw + t, -gd, 0.0, 0.0, hh]
      btop, dtop, my = cab_tops(mould, hh, gd)
      yb = -gd + CAB_DT + 2.0                       # 몸통 앞선 (문 뒤 2mm)
      out << ['위 장 밑판', :cbody, 0.0, gw, yb, 0.0, gh, gh + t]
      out << ['위 장 윗판', :cbody, 0.0, gw, yb, 0.0, btop - t, btop]
      out << ['위 장 왼쪽 판', :cbody, 0.0, t, yb, 0.0, gh + t, btop - t]
      out << ['위 장 오른쪽 판', :cbody, gw - t, gw, yb, 0.0, gh + t, btop - t]
      out << ['위 장 뒤판', :cbody, t, gw - t, -9.0, 0.0, gh + t, btop - t]
      all, unit = cab_bounds(us, xs, gw)
      unit.each_with_index { |b, i| out << ["위 장 칸막이 #{i + 1}", :cbody, b - t / 2.0, b + t / 2.0, yb, -9.0, gh + t, btop - t] }
      zb = fh + tgap
      (all.size - 1).times do |i|
        x0 = all[i] + (i.zero? ? 2.0 : 1.5); x1 = all[i + 1] - (i == all.size - 2 ? 2.0 : 1.5)
        out << ["위 장 문 #{i + 1}", :cdoor, x0, x1, -gd, -gd + CAB_DT, zb, dtop]
      end
      out << [mould.to_s == 'in' ? '속몰딩' : '노출몰딩', :cmould, 0.0, gw, my[0], my[1], hh - CAB_MH, hh] if my
      # (윗면 막음 판은 두지 않는다 — 다른 장과 같게)
      out
    end

    # 위 장 문의 경첩 자리 (가구 루비의 경첩 형식: x = 경첩이 붙는 판의 안쪽 면, sg = 왼쪽 경첩 1 · 오른쪽 -1, d = 몸통 앞선, px·py = 문이 도는 축. 깊이는 뒤에서 앞으로 잰다)
    #   맨 왼쪽 문은 왼쪽 판에, 맨 오른쪽 문은 오른쪽 판에, 가운데 문은 옆에 있는 칸막이에 단다
    def self.cabinet_hinges(us, xs, gw, gh, gd, hh, mould, fh, tgap)
      t = CAB_T
      gh = [gh, fh + tgap].max
      btop, dtop, = cab_tops(mould, hh, gd)
      dc = gd - CAB_DT - 2.0
      all, unit = cab_bounds(us, xs, gw)
      zb = fh + tgap
      za = [zb + 100.0, gh + t + 50.0].max; zc = [dtop - 100.0, btop - t - 50.0].min
      zs = zc - za >= 80.0 ? [za, zc] : [(za + zc) / 2.0]
      out = []
      (all.size - 1).times do |i|
        x0 = all[i] + (i.zero? ? 2.0 : 1.5); x1 = all[i + 1] - (i == all.size - 2 ? 2.0 : 1.5)
        hx, sg = if i.zero? then [t, 1]
                 elsif i == all.size - 2 then [gw - t, -1]
                 elsif unit.include?(all[i]) then [all[i] + t / 2.0, 1]
                 elsif unit.include?(all[i + 1]) then [all[i + 1] - t / 2.0, -1]
                 end
        next unless hx
        zs.each do |z|
          out << { x: hx, sg: sg, z: z, d: dc, door: "위 장 문 #{i + 1}", px: (sg > 0 ? x0 + 7.5 : x1 - 7.5), py: gd - CAB_DT + 10.5, mxa: 90.0 }
        end
      end
      out
    end
  end
end
