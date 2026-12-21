# frozen_string_literal: true
# 다빈 가구 - 붙박이장 탭
#   박스 앞면을 클릭하면 가로를 통(한 통 최대 1000)으로 나누고, 통마다 안쪽 구성을 따로 정한다:
#   상단 칸 · 옷봉(없음/1단/2단) · 선반 수 · 속서랍 수.
#   손잡이: 젤라 7717 히든 사각 라운드 플랩손잡이 화이트 140 (문 옆날에 붙는 흰 판) / 일체형 알루미늄 손잡이(문 높이 전체)
#   부재 = [이름, 종류, x0, x1, d0, d1, z0, z1] (mm, x 왼→오, d 벽→앞, z 위로) - 다른 탭과 같은 규칙

require 'json'

module DabinFurniture
  module Closet
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    T = 18.0; DT = 18.0; BUMP = 2.0; BACK = 9.0; GAP = 4.0; ET = 18.0      # GAP = 문 사이 틈 · EP 와의 틈
    PL = 60.0          # 좌대 높이
    PL_IN = 20.0       # 좌대가 문 앞선에서 들어간 깊이
    PL_SHOW = 20.0     # 문 밑으로 보이는 좌대 높이 (문은 바닥에서 20 떠서 시작)
    MH = 60.0          # 상단 몰딩 높이
    MOULDS = { 'none' => '무몰딩', 'in' => '속몰딩', 'surround' => '서라운딩' }.freeze
    DOOR_TAG = '다빈 붙박이장 문'
    TOP_H = 400.0      # 상단 칸 높이
    DR_H = 200.0       # 속서랍 한 단 앞판 높이
    XD_H = 295.0       # 노출 서랍(문 밑에 밖으로 보이는 서랍) 한 단 앞판 높이 (3단이면 문 아랫선 914)
    DR_IN = 40.0       # 속서랍 앞판이 통 앞에서 들어간 깊이 (문·경첩에 안 걸리게)
    SP = 22.0          # 속서랍 양옆 목대 (경첩을 피하는 덧판)
    HANG = 1000.0      # 옷봉 아래로 비워 두는 옷 길이
    # 손잡이 3가지: 플랩 손잡이 2종 (문 옆날에 붙는 흰색) + 일체형 알루미늄 (두 짝이면 오른쪽 문에만)
    #   len = 길이, rr = 휘는 반지름, sweep = 휘는 각도(도), tail = 끝 곧은 길이, cr = 끝 모서리 반지름
    HANDLES = { 'ikea' => '이케아 빌스브로 120', 'f7717' => '젤라 7717 140' }.freeze     # 손잡이는 이 두 가지만 (긴 손잡이·알루미늄 손잡이는 뺐다)
    HALVES = { 'none' => '없음', 'l' => '왼쪽 끝', 'r' => '오른쪽 끝' }.freeze
    SHAPES = {
      'ikea' => { name: '이케아 빌스브로 120 화이트 (703.343.02)', len: 120.0, rr: 15.0, sweep: 90.0, tail: 3.0, cr: 12.0, mat: '다빈_가구_이케아 빌스브로 (화이트)' },
      'f7717' => { name: '젤라 7717 히든 사각 라운드 플랩손잡이 화이트 140', len: 140.0, rr: 17.0, sweep: 120.0, tail: 4.0, cr: 10.0, mat: '다빈_가구_젤라 7717 (화이트)' },
      'long' => { name: '모데나 롱 가구손잡이 화이트 1000', len: 1000.0 }       # 이것만 모양이 달라 calc 에서 따로 만든다 (문 앞면에 붙는 긴 막대)
    }.freeze
    DEF_MOD = { 'top' => 1, 'rod' => 1, 'sh' => 1, 'dr' => 2, 'xd' => 0 }.freeze

    def self.fix(m)
      m = {} unless m.is_a?(Hash)
      { 'top' => m['top'].to_i.zero? && m.key?('top') ? 0 : 1, 'rod' => [[(m['rod'] || 1).to_i, 0].max, 2].min,
        'sh' => [[(m['sh'] || 1).to_i, 0].max, 8].min, 'dr' => [[(m['dr'] || 2).to_i, 0].max, 5].min, 'xd' => [[(m['xd'] || 0).to_i, 0].max, 4].min }
    end

    def self.opts
      raw = begin
        JSON.parse(Sketchup.read_default(DICT, 'closet_mods', '[]').to_s.tr("'", '"'))
      rescue StandardError
        []
      end
      raw = [] unless raw.is_a?(Array)
      hd = Sketchup.read_default(DICT, 'closet_handle', 'ikea').to_s
      ml = Sketchup.read_default(DICT, 'closet_mould', 'in').to_s
      hv = Sketchup.read_default(DICT, 'closet_half', 'none').to_s
      { half: HALVES.key?(hv) ? hv : 'none', n: [Sketchup.read_default(DICT, 'closet_n', 0).to_i, 0].max, mods: raw.map { |m| fix(m) }, handle: HANDLES.key?(hd) ? hd : 'ikea', mould: MOULDS.key?(ml) ? ml : 'in',
        ep_l: Sketchup.read_default(DICT, 'closet_ep_l', '0').to_s == '1', ep_r: Sketchup.read_default(DICT, 'closet_ep_r', '0').to_s == '1' }
    end

    # 통 수: 자동 = 한 통이 1000 을 넘지 않게, ← → 로 바꾸면 그 수로
    def self.count(o, span)
      hf = o[:half].to_s == 'l' || o[:half].to_s == 'r' ? 0.5 : 0.0       # 반통이 있으면 그만큼을 빼고 센다
      n = o[:n].to_i
      n = [(span / 1000.0 - hf).ceil, 1].max if n < 1
      [[n, 1].max, [(span / 300.0 - hf).floor, 1].max].min
    end

    # 계산. 돌려주는 것: { parts:, polys:, rods:, plates:, notes:, error:, info: }
    def self.calc(o, w, h, dd)
      out = { parts: [], polys: [], profs: [], lofts: [], rods: [], plates: [], notes: [], error: nil, info: {} }
      pt = out[:parts]
      x0 = o[:ep_l] ? ET : 0.0; x1 = w - (o[:ep_r] ? ET : 0.0)
      df = dd; dc = df - DT - BUMP
      if h < 1500.0 then out[:error] = '박스가 낮습니다. 붙박이장은 높이 1500 이상의 박스에 만듭니다.'
      elsif x1 - x0 < 300.0 then out[:error] = '박스가 좁습니다 (가로 300 이상).'
      elsif dd < 350.0 then out[:error] = '박스가 얕습니다 (깊이 350 이상).'
      end
      return out if out[:error]
      # 위 몰딩: 무몰딩 = 문이 맨 위까지 / 속몰딩 = 문 뒤에 서고 문 위로 20 보임 / 서라운딩 = 문과 같은 면으로 60 이 다 보임. 통 윗면은 몰딩 밑에서 끝난다
      ml = o[:mould]
      hb = ml == 'none' ? h : h - MH
      dtop = { 'none' => h - 2.0, 'in' => h - 20.0, 'surround' => h - MH - GAP }[ml]
      pt << ['속몰딩', :mould, x0, x1, df - DT - 18.0, df - DT, h - MH, h] if ml == 'in'
      pt << ['서라운딩 몰딩', :mould, x0, x1, df - DT, df, h - MH, h] if ml == 'surround'
      n = count(o, x1 - x0)
      # 반통: 온통의 절반 폭 · 문 한 짝짜리 통을 왼쪽 끝이나 오른쪽 끝에 하나 더 둔다
      nf = n
      half = %w[l r].include?(o[:half].to_s) ? o[:half].to_s : nil
      unit = (x1 - x0) / (nf + (half ? 0.5 : 0.0))
      ws = Array.new(nf, unit)
      ws.unshift(unit / 2.0) if half == 'l'
      ws.push(unit / 2.0) if half == 'r'
      n = ws.size
      pt << ['EP(왼쪽)', :ep, 0.0, ET, 0.0, df, 0.0, h] if o[:ep_l]
      pt << ['EP(오른쪽)', :ep, w - ET, w, 0.0, df, 0.0, h] if o[:ep_r]
      pt << ['좌대', :kick, x0, x1, 0.0, df - PL_IN, 0.0, PL]
      mods = []; doors = []
      n.times do |k|
        m = o[:mods][k] || fix(DEF_MOD)
        mw = ws[k]
        xa = x0 + ws[0, k].sum; xb = xa + mw
        ia = xa + T; ib = xb - T
        ml = k.zero? && o[:ep_l] ? GAP : GAP / 2.0                  # 문 좌우 여유: EP 쪽은 틈 4, 통과 통 사이는 2 + 2
        mr = k == n - 1 && o[:ep_r] ? GAP : GAP / 2.0
        tag = "#{k + 1}통#{mw < unit - 1.0 ? '(반통)' : ''}"
        z0 = PL + T; z1 = hb - T
        pt << ["#{tag} 옆판(왼쪽)", :body, xa, ia, 0.0, dc, PL, hb]
        pt << ["#{tag} 옆판(오른쪽)", :body, ib, xb, 0.0, dc, PL, hb]
        pt << ["#{tag} 밑판", :body, ia, ib, 0.0, dc, PL, z0]
        pt << ["#{tag} 윗판", :body, ia, ib, 0.0, dc, z1, hb]
        pt << ["#{tag} 뒷판", :back, ia, ib, 0.0, BACK, z0, z1]
        zt = z1                                                   # 가운데 칸의 위
        if m['top'] == 1 && z1 - z0 > TOP_H + 600.0
          pt << ["#{tag} 상단 칸 선반", :body, ia, ib, BACK, dc - 20.0, z1 - TOP_H - T, z1 - TOP_H]
          zt = z1 - TOP_H - T
        end
        # 노출 서랍: 문 밑에 밖으로 보이는 서랍 (통 폭 그대로). 문은 그 위에서 시작하고, 안쪽은 서랍 위에 칸막이 판을 깔고 그 위부터 쓴다
        xd = [m['xd'].to_i, ((zt - z0 - 700.0) / (XD_H + GAP)).floor].min
        xd = 0 if xd < 0
        dz0 = PL_SHOW + (XD_H + GAP) * xd                         # 문 아랫선
        xds = []
        xd.times do |q|
          a = PL_SHOW + (XD_H + GAP) * q; b = a + XD_H
          pt << ["#{tag} 노출 서랍 #{q + 1}", :door, xa + ml, xb - mr, df - DT, df, a, b]
          xds << [a, b]
          # 서랍 손잡이: 고른 플랩 손잡이를 서랍 앞판 윗날 가운데에 가로로 단다
          shd = SHAPES[o[:handle]] || SHAPES['ikea']
          out[:plates] << { name: "#{tag} 노출 서랍 #{q + 1} #{shd[:name]}", top: true, xc: (xa + xb) / 2.0, zt: b, df: df, len: [shd[:len], mw - 80.0].min, shape: shd }
        end
        zf = z0                                                   # 안쪽을 쓰기 시작하는 높이
        if xd.positive?
          pt << ["#{tag} 노출 서랍 윗판", :body, ia, ib, BACK, dc, dz0 - 8.0 - T, dz0 - 8.0]
          zf = dz0 - 8.0
        end
        zb = zf                                                   # 가운데 칸의 아래
        nd = m['dr']
        nd = [nd, ((zt - zf - 500.0) / (DR_H + GAP)).floor].min
        nd = 0 if nd < 0
        if nd.positive?
          hh = (DR_H + GAP) * nd
          pt << ["#{tag} 속서랍 목대(왼쪽)", :body, ia, ia + SP, BACK, dc - DR_IN, zf, zf + hh]
          pt << ["#{tag} 속서랍 목대(오른쪽)", :body, ib - SP, ib, BACK, dc - DR_IN, zf, zf + hh]
          fa = ia + SP + 2.0; fb = ib - SP - 2.0; fc = (fa + fb) / 2.0
          nd.times do |q|
            a = zf + (DR_H + GAP) * q + GAP; b = a + DR_H - GAP
            nw = [[(fb - fa) * 0.22, 90.0].max, 140.0].min / 2.0      # 손 넣는 따냄 (가운데 위)
            out[:polys] << ["#{tag} 속서랍 #{q + 1} 앞판", :body, [[fa, a], [fb, a], [fb, b], [fc + nw, b], [fc + nw - 14.0, b - 28.0], [fc - nw + 14.0, b - 28.0], [fc - nw, b], [fa, b]], dc - DR_IN - 16.0, dc - DR_IN, [a, b]]
            pt << ["#{tag} 속서랍 #{q + 1} 통 옆(왼쪽)", :drw, fa + 4.0, fa + 16.0, BACK + 20.0, dc - DR_IN - 16.0, a + 12.0, b - 36.0]
            pt << ["#{tag} 속서랍 #{q + 1} 통 옆(오른쪽)", :drw, fb - 16.0, fb - 4.0, BACK + 20.0, dc - DR_IN - 16.0, a + 12.0, b - 36.0]
            pt << ["#{tag} 속서랍 #{q + 1} 통 바닥", :drw, fa + 16.0, fb - 16.0, BACK + 20.0, dc - DR_IN - 16.0, a + 12.0, a + 24.0]
            pt << ["#{tag} 속서랍 #{q + 1} 통 뒤", :drw, fa + 16.0, fb - 16.0, BACK + 20.0, BACK + 32.0, a + 24.0, b - 36.0]
          end
          pt << ["#{tag} 속서랍 윗판", :body, ia, ib, BACK, dc - 20.0, zf + hh, zf + hh + T]
          zb = zf + hh + T
        end
        rod = m['rod']; ns = m['sh']; rods = []
        sa = zb; sb = zt; top_at = false                          # 선반이 들어갈 구간
        if rod >= 1
          zr = zt - 60.0
          rods << zr
          if rod == 2 && zt - zb > 1500.0
            rods << zb + (zt - zb) / 2.0 - 60.0
            ns = 0
          else
            sb = zr - HANG; top_at = true
          end
        end
        if ns.positive? && sb - sa < 180.0
          ns = 0
        end
        ns = [ns, ((sb - sa) / 150.0).floor].min if ns.positive?
        ns.times do |q|
          zz = top_at ? sa + (sb - sa) * (q + 1) / ns.to_f : sa + (sb - sa) * (q + 1) / (ns + 1.0)
          pt << ["#{tag} 선반 #{q + 1}", :body, ia, ib, BACK, dc - 20.0, zz - T, zz]
        end
        rc = (BACK + dc) / 2.0
        rods.each_with_index do |zr, q|
          out[:rods] << { name: "#{tag} 옷봉 #{q + 1}", x0: ia, x1: ib, d: rc, z: zr }
        end
        # 문: 통 폭이 600 을 넘으면 두 짝 (가운데서 마주 열림), 아니면 한 짝
        dn = mw > 600.0 ? 2 : 1
        dw = (mw - ml - mr - GAP * (dn - 1)) / dn
        dn.times do |q|
          a = xa + ml + (dw + GAP) * q; b = a + dw
          left = dn == 2 && q == 1
          e = left ? a : b; sg = left ? 1.0 : -1.0
          doors << [a, b, dz0, dtop, e, sg, !(dn == 2 && q.zero?)]
          if o[:handle] == 'bar'
            # 테라칸 장농·붙박이장 1M 알루미늄 손잡이 (손잡이1번가 제품 사진 기준): 문 앞면, 여는 쪽 끝에 세로로 붙는 길이 1000 · 폭 30 프로파일.
            # 문에 닿는 좁은 발 위에 비스듬히 들린 넓은 날개가 얹힌 단면이고, 날개 밑으로 손가락을 걸어 당긴다. 두 짝이면 두 문에 마주 보게 하나씩
            pt << ["#{tag} 문 #{q + 1}", :door, a, b, df - DT, df, dz0, dtop]
            hl = [1000.0, dtop - dz0 - 200.0].min
            hc = [[1000.0, dz0 + hl / 2.0 + 80.0].max, dtop - hl / 2.0 - 80.0].min
            out[:lofts] << { name: "#{tag} 문 #{q + 1} 테라칸 알루미늄 손잡이 1M", e: e, sg: sg, df: df, z0: hc - hl / 2.0, z1: hc + hl / 2.0 }
            out[:info][:hz] = [hc - hl / 2.0, hc + hl / 2.0]
          else
            pt << ["#{tag} 문 #{q + 1}", :door, a, b, df - DT, df, dz0, dtop]
            if o[:handle] == 'long'
              # 모데나 롱 가구손잡이 1000 (철물로 제품 사진 기준): 문 앞면, 여는 쪽 끝에 세로로 붙는 납작한 긴 막대 (폭 20 · 두께 10 · 끝 둥글게).
              # 문 틈 쪽 옆구리가 위쪽 480 구간에서 절반(10)만큼 비스듬히 파여 있어 거기로 손가락을 걸어 당긴다. 문 아래 끝에서 15 위부터 시작
              hl = [1000.0, dtop - dz0 - 200.0].min
              hz0 = dz0 + 15.0
              hk = hl / 1000.0
              arc = lambda { |cu, cv, a0| (0..8).map { |i| an = (a0 + 11.25 * i) * Math::PI / 180.0; [cu + 6.0 * Math.cos(an), cv + 6.0 * Math.sin(an)] } }
              uv = arc.call(14.0, 6.0, -90.0) + arc.call(14.0, hl - 6.0, 0.0) + arc.call(6.0, hl - 6.0, 90.0)       # 아래 오른쪽 → 위 오른쪽 → 위 왼쪽 모서리 (둥글게)
              v1 = 920.0 * hk; v0 = 440.0 * hk                                                                         # 문 틈 쪽 옆구리의 파인 자리 (들어가고 나오는 곳도 둥글게)
              uv += (0..6).map { |i| t = Math::PI / 2.0 * i / 6.0; [10.0 - 10.0 * Math.cos(t), v1 + 10.0 - 10.0 * Math.sin(t)] }
              uv += (0..6).map { |i| t = Math::PI / 2.0 * i / 6.0; [10.0 - 10.0 * Math.sin(t), v0 - 10.0 + 10.0 * Math.cos(t)] }
              uv += arc.call(6.0, 6.0, 180.0)[0..-2]                                                                    # 아래 왼쪽 모서리
              out[:polys] << ["#{tag} 문 #{q + 1} #{SHAPES['long'][:name]}", :hwhite, uv.map { |u, v| [e + sg * u, hz0 + v] }, df, df + 10.0, [hz0, hz0 + hl]]
              out[:info][:hz] = [hz0, hz0 + hl]
              next
            end
            next if dn == 2 && q.zero?                      # 두 짝이면 손잡이는 오른쪽 문에만 단다 (왼쪽 문은 민짜)
            sh = SHAPES[o[:handle]] || SHAPES['ikea']
            hl = [sh[:len], dtop - dz0 - 200.0].min
            hz = [[1000.0, dz0 + hl / 2.0 + 60.0].max, dtop - hl / 2.0 - 60.0].min
            out[:plates] << { name: "#{tag} 문 #{q + 1} #{sh[:name]}", e: e, sg: sg, df: df, z0: hz - hl / 2.0, z1: hz + hl / 2.0, shape: sh }
            out[:info][:hz] = [hz - hl / 2.0, hz + hl / 2.0]
          end
        end
        mods << { x: [xa, xb], top: (zt < z1 ? [zt + T, z1] : nil), rods: rods, nd: nd, ns: ns, xd: xds, dn: dn, dw: dw.round(1) }
      end
      out[:info] = { n: n, nf: nf, half: half, mw: unit.round(1), mods: mods, doors: doors, df: df, hz: out[:info][:hz] }
      out[:notes] << "온통 #{nf}개#{half ? " + 반통 1개 (#{half == 'l' ? '왼쪽' : '오른쪽'} 끝 · 폭 #{(unit / 2.0).round} · 문 1짝)" : ''} · 온통 폭 #{unit.round} · 문 한 짝 #{mods[half == 'l' ? [1, n - 1].min : 0][:dw].round}."
      out[:notes] << "#{MOULDS[ml]}#{ml == 'in' ? ' (문 위로 20 보임)' : (ml == 'surround' ? ' (위 60, 문과 같은 면)' : '')} · 문 틈 #{GAP.round} · 좌대는 문 밑으로 #{PL_SHOW.round} 보임 (좌대 높이 #{PL.round})."
      out[:notes] << "상단 칸 높이 #{TOP_H.round} · 속서랍 한 단 #{DR_H.round} · 옷봉 아래 #{HANG.round} 비움."
      out[:notes] << (o[:handle] == 'bar' ? "손잡이: 테라칸 알루미늄 1M (헤어라인 실버 · 폭 30 · 문 앞면 여는 쪽 끝 · 높이 #{(out[:info][:hz] || []).map(&:round).join('~')})." : "손잡이: #{(SHAPES[o[:handle]] || SHAPES['ikea'])[:name]} · 문 옆날 · 높이 #{(out[:info][:hz] || []).map(&:round).join('~')}.")
      out
    end

    module Build
      def self.mat(model, kind)
        return Lower::Build.mat2(model, '다빈_가구_손잡이 (알루미늄)', [196, 198, 202]) if kind == :metal
        return Lower::Build.mat2(model, '다빈_가구_모데나 긴 손잡이 (화이트)', [246, 246, 244]) if kind == :hwhite
        return Lower::Build.mat2(model, '다빈_가구_속서랍 통', [236, 236, 232]) if kind == :drw
        Lower::Build.mat(model, kind == :mould ? :door : kind)
      end

      # 옆에서 본 모양(pts = [[d, z], ...])을 가로 xa~xb 로 뽑은 부재 (옷봉 · 빌스브로 판). 둥근 곳의 선은 부드럽게 숨긴다
      def self.xprism(ents, name, m, pts, xa, xb)
        g = ents.add_group
        f = g.entities.add_face(pts.map { |d, z| Geom::Point3d.new(xa * MM, -d * MM, z * MM) })
        f.reverse! if f.normal.x < 0
        f.pushpull((xb - xa) * MM)
        g.entities.grep(Sketchup::Edge).each do |ed|
          next unless ed.faces.size == 2 && ed.faces[0].normal.angle_between(ed.faces[1].normal) < 0.7
          ed.soft = true; ed.smooth = true
        end
        g.material = m
        g.name = name
        g
      rescue StandardError => er
        DabinFurniture.log("붙박이장 부재 오류(#{name}): #{er.class}: #{er.message}")
        nil
      end

      def self.round_rect(d0, z0, d1, z1, r)
        pts = [[d0, z0]]
        [[d1 - r, z0 + r, -90], [d1 - r, z1 - r, 0]].each do |cd, cz, a0|
          0.upto(5) { |i| an = (a0 + 18.0 * i) * Math::PI / 180.0; pts << [cd + r * Math.cos(an), cz + r * Math.sin(an)] }
        end
        pts << [d0, z1]
        pts
      end

      # 플랩 손잡이 (이케아 빌스브로 · 젤라 7717 · 긴 플랩 손잡이 — 제품 사진 기준). 모양 값은 SHAPES, 길이는 z0~z1 로 받는다: 얇은 흰 판이 문 옆날을 타고 앞으로 나와, 문 쪽으로 둥글게 말리는 작은 혀 모양.
      # 길이 140, 끝 두 모서리는 둥글다. 문 뒤에 피스로 고정하는 날개는 안 보이므로 만들지 않는다.
      # 단면 경로 (s = 문 안쪽 방향, f = 앞 방향): 문 옆날을 따라 곧게 → 반지름 17 로 완만하게 휘어 문 앞면 쪽으로 내려옴 → 끝 4 곧게
      def self.billsbro(ents, model, q)
        sh = q[:shape] || SHAPES['ikea']
        m = Lower::Build.mat2(model, sh[:mat], [247, 247, 245])
        th = 1.2; rr = sh[:rr]; hw = (q[:top] ? q[:len] : q[:z1] - q[:z0]) / 2.0; cr = sh[:cr]; sw = sh[:sweep] * Math::PI / 180.0
        path = [[-1.4, -DT], [-1.4, 2.0]]
        1.upto(16) { |i| an = Math::PI - sw * i / 16.0; path << [-1.4 + rr + rr * Math.cos(an), 2.0 + rr * Math.sin(an)] }     # 문 앞면 쪽으로 휜다
        ae = Math::PI - sw
        path << [path[-1][0] + sh[:tail] * Math.sin(ae), path[-1][1] - sh[:tail] * Math.cos(ae)]                       # 휜 끝에서 그 방향 그대로 곧게
        len = [0.0]
        1.upto(path.size - 1) { |i| len << len[-1] + Math.hypot(path[i][0] - path[i - 1][0], path[i][1] - path[i - 1][1]) }
        tot = len[-1]
        # 끝 모서리(반지름 cr)가 각지지 않게: 모서리 구간을 원을 따라 7.5도씩 잘게 다시 나눈다
        cuts = len + (0..12).map { |i| tot - cr + cr * Math.sin(Math::PI / 2.0 * i / 12.0) }
        cuts = cuts.sort.each_with_object([]) { |l, acc| acc << l if acc.empty? || l - acc[-1] > 0.05 }
        path = cuts.map do |l|
          i = (1...len.size).find { |k| len[k] >= l - 1e-6 } || len.size - 1
          t = (l - len[i - 1]) / (len[i] - len[i - 1])
          [path[i - 1][0] + (path[i][0] - path[i - 1][0]) * t, path[i - 1][1] + (path[i][1] - path[i - 1][1]) * t]
        end
        len = cuts
        nrm = path.each_index.map do |i|
          a = path[[i - 1, 0].max]; b = path[[i + 1, path.size - 1].min]
          l = Math.hypot(b[0] - a[0], b[1] - a[1]); [(b[1] - a[1]) / l, -(b[0] - a[0]) / l]
        end
        half = len.map { |l| l > tot - cr ? hw - cr + Math.sqrt([cr * cr - (l - (tot - cr))**2, 0.0].max) : hw }      # 끝으로 갈수록 모서리가 둥글게 줄어든다
        # 세로(문 옆날): s = 문 안쪽으로, 폭은 위아래 / 가로(서랍 윗날): s = 아래로, 폭은 좌우
        if q[:top]
          pt = lambda { |i, side, k| Geom::Point3d.new((q[:xc] + side * half[i]) * MM, -(q[:df] + path[i][1] + nrm[i][1] * k) * MM, (q[:zt] - (path[i][0] + nrm[i][0] * k)) * MM) }
        else
          zc = (q[:z0] + q[:z1]) / 2.0
          pt = lambda { |i, side, k| Geom::Point3d.new((q[:e] + q[:sg] * (path[i][0] + nrm[i][0] * k)) * MM, -(q[:df] + path[i][1] + nrm[i][1] * k) * MM, (zc + side * half[i]) * MM) }
        end
        g = ents.add_group
        mesh = Geom::PolygonMesh.new
        (path.size - 1).times do |i|
          j = i + 1
          [0.0, th].each { |k| mesh.add_polygon(pt.call(i, -1, k), pt.call(j, -1, k), pt.call(j, 1, k), pt.call(i, 1, k)) }      # 앞면 · 뒷면
          [-1, 1].each { |sd| mesh.add_polygon(pt.call(i, sd, 0.0), pt.call(j, sd, 0.0), pt.call(j, sd, th), pt.call(i, sd, th)) }   # 옆 두께
        end
        [0, path.size - 1].each { |i| mesh.add_polygon(pt.call(i, -1, 0.0), pt.call(i, 1, 0.0), pt.call(i, 1, th), pt.call(i, -1, th)) }   # 양 끝 두께
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
        g.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal).then { |an| [an, Math::PI - an].min } < 0.6
        end
        g.name = q[:name]
        g
      rescue StandardError => er
        DabinFurniture.log("빌스브로 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 헤어라인 알루미늄 재질 (결 그림 파일이 있으면 입힌다. 결은 손잡이 길이 방향)
      def self.alu(model)
        name = '다빈_가구_테라칸 손잡이 (헤어라인 실버)'
        m = model.materials[name]
        return m if m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(202, 204, 207)
        tex = File.join(File.dirname(__FILE__), 'tex', 'alu_hairline.png')
        if File.exist?(tex)
          m.texture = tex
          m.texture.size = [60 * MM, 60 * MM] if m.texture
        end
        m
      rescue StandardError => er
        DabinFurniture.log("알루미늄 재질 오류: #{er.class}: #{er.message}")
        m
      end

      # 테라칸 1M 알루미늄 손잡이. 단면 (u = 문 끝에서 안쪽으로, v = 문 앞면에서 앞으로):
      #   발: u 4~13 · 높이 8 (문에 닿는 면)  /  날개: 발 위에서 u 34 까지 비스듬히 들리는 3T 판, 끝은 둥글다  /  발과 날개가 만나는 안쪽은 둥글게 메움
      # 양 끝 4mm 는 날개 끝이 둥글게 줄어든다 (제품의 곡선 마감)
      def self.terakan(ents, model, q)
        m = alu(model)
        sec = [[4.0, 0.0], [13.0, 0.0], [13.0, 5.0]]
        1.upto(4) { |i| an = Math::PI - Math::PI / 2.4 * i / 4.0; sec << [16.0 + 3.0 * Math.cos(an), 5.0 + 3.0 * Math.sin(an) * 0.9] }            # 안쪽 둥근 메움
        sec += [[24.0, 10.2], [32.4, 12.9]]
        0.upto(6) { |i| an = -Math::PI / 2.0 + 0.31 + Math::PI * i / 6.0; sec << [32.5 + 1.5 * Math.cos(an), 14.4 + 1.5 * Math.sin(an)] }             # 날개 끝 (반달)
        sec += [[24.0, 13.3], [12.0, 9.6], [5.0, 8.0]]
        1.upto(3) { |i| an = Math::PI / 2.0 + Math::PI / 2.0 * i / 3.0; sec << [5.0 + 1.0 * Math.cos(an), 7.0 + 1.0 * Math.sin(an)] }                 # 발 위 모서리
        zs = []
        [0.0, 0.25, 0.7, 1.4, 2.3, 3.2, 4.0].each { |t| zs << [q[:z0] + t, 4.0 - Math.sqrt(16.0 - (4.0 - t)**2)] }
        [4.0, 3.2, 2.3, 1.4, 0.7, 0.25, 0.0].each { |t| zs << [q[:z1] - t, 4.0 - Math.sqrt(16.0 - (4.0 - t)**2)] }
        pt = lambda do |u, v, z, cut|
          u2 = u > 13.0 ? 13.0 + (u - 13.0) * (21.0 - cut * 3.0) / 21.0 : u                     # 끝에서는 날개가 조금씩 짧아진다
          Geom::Point3d.new((q[:e] + q[:sg] * u2) * MM, -(q[:df] + v) * MM, z * MM)
        end
        g = ents.add_group
        mesh = Geom::PolygonMesh.new
        n = sec.size
        (zs.size - 1).times do |k|
          z0, c0 = zs[k]; z1, c1 = zs[k + 1]
          n.times { |i| j = (i + 1) % n; mesh.add_polygon(pt.call(*sec[i], z0, c0), pt.call(*sec[j], z0, c0), pt.call(*sec[j], z1, c1), pt.call(*sec[i], z1, c1)) }
        end
        [zs[0], zs[-1]].each { |z, c| mesh.add_polygon(sec.map { |u, v| pt.call(u, v, z, c) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
        g.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal).then { |an| [an, Math::PI - an].min } < 0.5
        end
        # 헤어라인 결이 손잡이 길이(위아래) 방향으로 가게 면마다 맞춘다. 안 되면 기본 맞춤 그대로 둔다
        if m.texture
          g.entities.grep(Sketchup::Face).each do |f|
            begin
              nz = f.normal
              ax = nz.parallel?(Z_AXIS) ? X_AXIS : nz.cross(Z_AXIS)
              vs = f.outer_loop.vertices.map(&:position)
              p0 = vs[0]; p1 = vs.find { |p| p.distance(p0) > 0.01 }; p2 = vs.find { |p| p1 && !p.on_line?([p0, p1]) }
              next unless p1 && p2
              uvp = lambda { |p| Geom::Point3d.new((p - ORIGIN).dot(ax) / (60 * MM), p.z / (60 * MM), 0) }
              f.position_material(m, [p0, uvp.call(p0), p1, uvp.call(p1), p2, uvp.call(p2)], true)
              f.position_material(m, [p0, uvp.call(p0), p1, uvp.call(p1), p2, uvp.call(p2)], false)
            rescue StandardError
              next
            end
          end
        end
        g.name = q[:name]
        g
      rescue StandardError => er
        DabinFurniture.log("테라칸 손잡이 오류: #{er.class}: #{er.message}")
        nil
      end

      def self.build(model, plan, h, dd, o)
        res = Closet.calc(o, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        tag = model.layers[DOOR_TAG] || model.layers.add(DOOR_TAG)      # 문과 손잡이는 따로 태그 → 설정창의 '문 숨기기' 로 안쪽을 본다
        res[:parts].each do |part|
          pg = DabinFurniture::Builder.box(g.entities, part, %i[door ep mould].include?(part[1]) ? nil : mat(model, part[1]))   # 문·EP·몰딩은 그룹 색을 따른다 (페인트통 한 번)
          pg.layer = tag if pg && (part[1] == :door || part[1] == :metal)
        end
        res[:polys].each do |nm, kind, pts, d0, d1|
          pg = Tall::Build.prism(g.entities, nm, mat(model, kind), pts, d0, d1)
          next unless pg && kind == :hwhite
          pg.layer = tag
          pg.entities.grep(Sketchup::Edge).each { |ed| fs = ed.faces; ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < 0.6 }   # 둥근 끝의 선은 숨긴다
        end
        # 옷봉 (검정 무광): 지름 25 둥근 봉 + 양 끝 브래킷 (옆판에 붙는 둥근 받침 지름 50 · 봉을 무는 목 지름 34 · 피스 머리 2개)
        res[:rods].each do |r|
          rg = g.entities.add_group
          bm = Lower::Build.mat2(model, '다빈_가구_옷봉 (블랙)', [40, 40, 42]); km = Lower::Build.mat2(model, '다빈_가구_옷봉 브래킷 (블랙)', [28, 28, 30]); sm = Lower::Build.mat2(model, '다빈_가구_옷봉 피스', [120, 122, 126])
          circ = lambda { |rad, n, dz = 0.0| (0...n).map { |i| t = Math::PI * 2 * i / n; [r[:d] + rad * Math.cos(t), r[:z] + dz + rad * Math.sin(t)] } }
          xprism(rg.entities, '봉', bm, circ.call(12.5, 24), r[:x0] + 18.0, r[:x1] - 18.0)
          [[r[:x0], 1.0], [r[:x1], -1.0]].each do |xw, dir|
            f0, f1 = [xw, xw + dir * 4.0].minmax
            xprism(rg.entities, '브래킷 받침', km, circ.call(25.0, 24), f0, f1)
            c0, c1 = [xw + dir * 4.0, xw + dir * 18.0].minmax
            xprism(rg.entities, '브래킷 목', km, circ.call(17.0, 24), c0, c1)
            s0, s1 = [xw + dir * 4.0, xw + dir * 5.2].minmax
            [-21.0, 21.0].each { |dz| xprism(rg.entities, '피스 머리', sm, circ.call(2.6, 10, dz), s0, s1) }
          end
          rg.name = r[:name]
        end
        res[:plates].each { |q| hg = billsbro(g.entities, model, q); hg.layer = tag if hg && !q[:top] }      # 서랍 손잡이는 문 숨기기와 상관없이 남는다
        res[:lofts].each { |q| hg = terakan(g.entities, model, q); hg.layer = tag if hg }
        res[:profs].each { |nm, kind, pts, za, zb2| hg = Tall::Build.prof(g.entities, nm, mat(model, kind), pts, za, zb2); hg.layer = tag if hg }
        g.material = mat(model, :door)
        tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
        g.transformation = DabinFurniture.et.inverse * tr
        g.name = "붙박이장 #{plan[:w].round}×#{h.round}×#{dd.round}"
        g.set_attribute(DICT, 'kind', 'closet')
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        res
      end
    end

    # 박스를 고르기 전에 설정창만 보여 줄 때 쓰는 예시 (가로 2700 × 높이 2300 × 깊이 600)
    class Ghost
      def size; [2700.0, 2300.0, 600.0]; end
      def result; Closet.calc(Closet.opts, *size); end
      def ghost?; true; end
      def changed; Panel.push(self); end
      def step(by)
        Sketchup.write_default(DICT, 'closet_n', [[result[:info][:nf].to_i + by, 1].max, 12].min)
        changed
      end
      def commit; DabinFurniture::Hub.again; end        # 박스를 아직 안 골랐으면 알림창 대신 박스 고르기로 바로 들어간다
      def cancel; Panel.close; end
      def closed; end
    end

    class Tool
      def initialize(box)
        @box = box
      end

      def ghost?; false; end

      def activate
        @view = Sketchup.active_model.active_view
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.show(self)
        help
        @view.invalidate
      end

      def deactivate(view)
        @done = true
        Panel.close
        DabinFurniture::Hub.leave(self)        # 선택 도구 등으로 나간 것이면 설정창을 다시 띄워 둔다
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def help
        Sketchup.status_text = '붙박이장: ← → = 통 수 | 설정창 그림에서 통을 눌러 안쪽 구성 | Enter = 만들기 | Esc = 취소'
      end

      def plan; @box[:plan]; end
      def size; [plan[:w], @box[:h], @box[:d]]; end
      def result; Closet.calc(Closet.opts, *size); end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def onReturn(_view); commit; end

      def step(by)
        Sketchup.write_default(DICT, 'closet_n', [[result[:info][:nf].to_i + by, 1].max, 12].min)
        changed
      end

      def onKeyDown(key, _repeat, _flags, _view)
        step(-1) if key == VK_LEFT
        step(1) if key == VK_RIGHT
      end
      def onCancel(_reason, _view); cancel; end
      def closed; cancel unless @done; end

      def back
        @done = true
        DabinFurniture::Hub.box = nil
        Panel.close
        Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
      end

      def cancel; back; end

      def commit
        model = Sketchup.active_model
        res = result
        return UI.messagebox("만들 수 없습니다.\n#{res[:error]}") if res[:error]
        model.start_operation('박스를 붙박이장으로', true)
        begin
          Build.build(model, plan, @box[:h], @box[:d], Closet.opts)
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("박스→붙박이장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("붙박이장으로 바꾸지 못했습니다.\n#{e.message}")
          return
        end
        back
      end

      def world(x, d, z)
        plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM).offset(Z_AXIS, z * MM)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[0, 0, 0], [plan[:w], @box[:d] + 300, @box[:h]]].each { |q| bb.add(world(*q)) }
        bb
      end

      # 미리보기: 문(파랑) · 노출 서랍(초록) · 손잡이(굵은 선) · 좌대(주황) · EP(보라). 통 번호를 문 위에 적는다
      def draw(view)
        res = result
        return if res[:error]
        inf = res[:info]
        view.line_stipple = ''
        res[:parts].each do |_n, kind, x0, x1, _d0, d1, z0, z1|
          st = { ep: [[120, 90, 200, 90], [100, 70, 180]], kick: [[240, 120, 20, 110], [220, 100, 10]] }[kind]
          next unless st
          fr = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map { |x, z| world(x, d1, z) }
          view.drawing_color = Sketchup::Color.new(*st[0]); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(*st[1]); view.draw(GL_LINE_LOOP, fr)
        end
        inf[:doors].each do |a, b, z0, z1, e, sg, hnd|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 70); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, fr)
          next unless hnd
          view.line_width = 5; view.drawing_color = Sketchup::Color.new(20, 20, 24)
          view.draw(GL_LINES, [world(e + sg * 12.0, inf[:df] + 10.0, (inf[:hz] || [930.0, 1070.0])[0]), world(e + sg * 12.0, inf[:df] + 10.0, (inf[:hz] || [930.0, 1070.0])[1])])
        end
        inf[:mods].each do |m|
          (m[:xd] || []).each do |z0, z1|
            fr = [[m[:x][0] + 1.5, z0], [m[:x][1] - 1.5, z0], [m[:x][1] - 1.5, z1], [m[:x][0] + 1.5, z1]].map { |x, z| world(x, inf[:df], z) }
            view.drawing_color = Sketchup::Color.new(40, 160, 110, 80); view.draw(GL_POLYGON, fr)
            view.line_width = 2; view.drawing_color = Sketchup::Color.new(20, 120, 80); view.draw(GL_LINE_LOOP, fr)
            xc = (m[:x][0] + m[:x][1]) / 2.0
            view.line_width = 5; view.drawing_color = Sketchup::Color.new(20, 20, 24)
            view.draw(GL_LINES, [world(xc - 60.0, inf[:df] + 10.0, z1 - 8.0), world(xc + 60.0, inf[:df] + 10.0, z1 - 8.0)])
          end
        end
        inf[:mods].each_with_index do |m, k|
          sc = view.screen_coords(world((m[:x][0] + m[:x][1]) / 2.0, inf[:df], size[1] * 0.8))
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 12, sc.y, 0), "#{k + 1}통", color: Sketchup::Color.new(20, 60, 160), size: 13, bold: true)
          rescue StandardError
            view.draw_text(Geom::Point3d.new(sc.x - 12, sc.y, 0), "#{k + 1}통")
          end
        end
      rescue StandardError => e
        DabinFurniture.log("붙박이장 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    # 문 태그를 켜고 끈다 (안쪽 구성을 보려고). 모델 안의 붙박이장 문 전체에 적용
    def self.doors_on?
      l = Sketchup.active_model.layers[DOOR_TAG]
      l.nil? || l.visible?
    end

    def self.toggle_doors
      model = Sketchup.active_model
      l = model.layers[DOOR_TAG] || model.layers.add(DOOR_TAG)
      l.visible = !l.visible?
      model.active_view.invalidate
    end

    module Panel
      def self.close
        DabinFurniture::Hub.keep(@dlg)
        @dlg.close if @dlg && @dlg.visible?
      rescue StandardError
        nil
      end

      def self.state(tool)
        o = Closet.opts
        res = tool.result
        w, h, d = tool.size
        n = res[:info][:n].to_i
        { w: w.round(1), h: h.round(1), d: d.round(1), ghost: tool.ghost?, n: n, auto: o[:n].zero?, handle: o[:handle], half: o[:half], nf: res[:info][:nf].to_i, mould: o[:mould], doors_on: Closet.doors_on?, ep_l: o[:ep_l], ep_r: o[:ep_r],
          mods: (0...n).map { |k| o[:mods][k] || Closet.fix(DEF_MOD) }, info: res[:info],
          parts: res[:parts].map { |q| [q[1].to_s] + q[2, 6].map { |v| v.round(1) } }, fronts: res[:polys].reject { |q| q[1] == :hwhite }.map { |q| [q[2][0][0].round(1), q[2][1][0].round(1)] + q[5].map { |v| v.round(1) } },
          rods: res[:rods].map { |r| [r[:x0].round(1), r[:x1].round(1), r[:z].round(1)] }, notes: DabinFurniture::Hub.door_notes(res[:parts]) + res[:notes], error: res[:error] }
      end

      def self.push(tool)
        return unless @dlg && @dlg.visible?
        @dlg.execute_script("setState(#{state(tool).to_json})")
      rescue StandardError => e
        DabinFurniture.log("붙박이장 설정창 오류: #{e.class}: #{e.message}")
      end

      def self.html(tool)
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.pic{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:6px;margin:10px 12px 0}
.row{display:flex;gap:10px;padding:10px 12px 0}
.box{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px}
.box h4{margin:0 0 8px;font-size:12px;color:#5d6877}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.line{display:flex;align-items:center;gap:8px;margin-bottom:8px}.line:last-child{margin-bottom:0}
.line>b{width:70px;font-weight:normal;color:#4a5564}
.num{min-width:44px;text-align:center;font-weight:bold;font-size:14px}
label{display:inline-flex;align-items:center;gap:5px;margin-right:12px}
#notes{font-size:12.5px;line-height:1.6;color:#4a5564}
#notes .err{color:#d03a2e;font-weight:bold}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
#{DabinFurniture::Hub.tabs_html('closet')}
<div class="head">붙박이장<span id="size"></span></div>
<div class="pic"><svg id="pic" width="680" height="330" viewBox="0 0 680 330"></svg></div>
<div class="row">
  <div class="box" style="flex:1.25"><h4 id="selttl"></h4>
    <div class="line"><b>상단 칸</b><div class="chips" id="top"></div></div>
    <div class="line"><b>옷봉</b><div class="chips" id="rod"></div></div>
    <div class="line"><b>선반</b><div class="chips"><button onclick="bump('sh',-1)">−</button><span class="num" id="sh"></span><button onclick="bump('sh',1)">+</button></div></div>
    <div class="line"><b>속서랍</b><div class="chips"><button onclick="bump('dr',-1)">−</button><span class="num" id="dr"></span><button onclick="bump('dr',1)">+</button></div></div>
    <div class="line"><b>노출 서랍</b><div class="chips"><button onclick="bump('xd',-1)">−</button><span class="num" id="xd"></span><button onclick="bump('xd',1)">+</button><span style="color:#7a8494;font-size:12px">문 밑에 밖으로 보이는 서랍</span></div></div>
    <div class="line"><b></b><div class="chips"><button onclick="copyAll()">이 구성을 모든 통에</button></div></div>
  </div>
  <div class="box"><h4>통 수 (가로에 맞춰 자동 · ← → 키로도 바꿉니다)</h4>
    <div class="chips"><button onclick="sketchup.step(-1)">◀</button><b id="cn" style="min-width:130px;text-align:center;font-size:14px"></b><button onclick="sketchup.step(1)">▶</button><button id="cauto" onclick="sketchup.auto()">자동</button></div>
    <div class="line" style="margin-top:8px"><b>반통</b><div class="chips" id="half"></div></div>
    <h4 style="margin-top:12px">손잡이</h4><div class="chips" id="handle"></div>
    <h4 style="margin-top:12px">위 몰딩</h4><div class="chips" id="mould"></div>
    <h4 style="margin-top:12px">옆 마감</h4><label><input type="checkbox" id="ep_l"> 왼쪽 EP</label><label><input type="checkbox" id="ep_r"> 오른쪽 EP</label>
  </div>
</div>
<div class="row"><div class="box"><div id="notes"></div></div></div>
<div class="foot"><button id="dtog" style="margin-right:auto" onclick="sketchup.doors()"></button><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="sketchup.apply()">만들기</button></div>
<script>
var HANDLES=#{HANDLES.to_json},HALVES=#{HALVES.to_json},MOULDS=#{MOULDS.to_json},S=null,SEL=0;
function el(i){return document.getElementById(i);}
function send(x){var v={mods:S.mods,handle:S.handle,mould:S.mould};if(x)for(var k in x)v[k]=x[k];sketchup.change(JSON.stringify(v));}
function cur(){return S.mods[SEL]||S.mods[0];}
function bump(k,by){var m=cur(),mx=k=='sh'?8:(k=='xd'?4:5);m[k]=Math.max(0,Math.min(mx,(m[k]||0)+by));send();}
function copyAll(){var m=cur();S.mods=S.mods.map(function(){return {top:m.top,rod:m.rod,sh:m.sh,dr:m.dr,xd:m.xd||0};});send();}
function pic(){var o='',W=S.w,H=S.h,k=Math.min(640/W,270/H),x0=(680-W*k)/2,by=292,f=S.info||{};
  function R(a,b,z0,z1,fill,st,sw,ex){return '<rect x="'+(x0+a*k)+'" y="'+(by-z1*k)+'" width="'+Math.max((b-a)*k,0.6)+'" height="'+Math.max((z1-z0)*k,0.6)+'" fill="'+fill+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||0.7)+'" '+(ex||'')+'/>';}
  o+='<rect x="0" y="0" width="680" height="330" rx="8" fill="#eceef2"/><rect x="0" y="'+by+'" width="680" height="38" fill="#d9d2c4"/>';
  (f.mods||[]).forEach(function(m){o+=R(m.x[0],m.x[1],60,(S.mould=='none'?H:H-60),'#fbfbf9','#5d6877',0.8);});
  (S.parts||[]).forEach(function(p){if(p[0]=='kick')o+=R(p[1],p[2],p[5],p[6],'#d0cec7','#5d6877');if(p[0]=='ep')o+=R(p[1],p[2],p[5],p[6],'#e1dfd8','#5d6877');if(p[0]=='mould')o+=R(p[1],p[2],p[5],p[6],'#dcd9d0','#5d6877');});
  (S.parts||[]).forEach(function(p){if(p[0]!='body')return;if((p[2]-p[1])>30&&(p[6]-p[5])>30)return;o+=R(p[1],p[2],p[5],p[6],'#e9e7e1','#5d6877',0.6);});
  (S.fronts||[]).forEach(function(q){o+=R(q[0],q[1],q[2],q[3],'#f3f1ec','#5d6877',0.8);var cx=x0+(q[0]+q[1])/2*k,y=by-q[3]*k;o+='<path d="M'+(cx-9)+' '+y+' l3 5 h12 l3 -5" fill="#fbfbf9" stroke="#5d6877" stroke-width="0.8"/>';});
  (S.rods||[]).forEach(function(r){var y=by-r[2]*k;o+='<line x1="'+(x0+r[0]*k)+'" y1="'+y+'" x2="'+(x0+r[1]*k)+'" y2="'+y+'" stroke="#2a2a2c" stroke-width="3.2" stroke-linecap="round"/>';
    for(var i=1;i<=3;i++){var hx=x0+(r[0]+(r[1]-r[0])*i/4)*k;o+='<path d="M'+hx+' '+y+' v6 l-9 7 h18 l-9 -7" fill="none" stroke="#b9bdc4" stroke-width="1"/>';}});
  (f.doors||[]).forEach(function(d){o+=R(d[0],d[1],d[2],d[3],'#1f64d6','#1f64d6',1,'fill-opacity="0.05" stroke-dasharray="5 4"');
    if(d[6]===false)return;var hx=x0+(d[4]+d[5]*(S.handle=='bar'?19:10))*k;if(S.handle=='bar'){var hb=f.hz||[500,1500];o+='<rect x="'+(hx-Math.max(15*k,2))+'" y="'+(by-hb[1]*k)+'" width="'+Math.max(30*k,4)+'" height="'+((hb[1]-hb[0])*k)+'" rx="1.5" fill="#c9cbd0" stroke="#6a6f77" stroke-width="0.9"/>';}
    else{var hz=f.hz||[930,1070];o+='<rect x="'+(hx-3)+'" y="'+(by-hz[1]*k)+'" width="6" height="'+((hz[1]-hz[0])*k)+'" rx="2.5" fill="#fff" stroke="#3a3f47" stroke-width="1.1"/>';}});
  (f.mods||[]).forEach(function(m){(m.xd||[]).forEach(function(z){o+=R(m.x[0]+1.5,m.x[1]-1.5,z[0],z[1],'#ebe9e3','#5d6877',0.9);var xc=x0+(m.x[0]+m.x[1])/2*k;o+='<rect x="'+(xc-60*k)+'" y="'+(by-z[1]*k-1)+'" width="'+(120*k)+'" height="4" rx="1.5" fill="#fff" stroke="#3a3f47" stroke-width="0.9"/>';});});
  (f.mods||[]).forEach(function(m,i){var on=i==SEL;o+='<rect data-i="'+i+'" x="'+(x0+m.x[0]*k)+'" y="'+(by-H*k)+'" width="'+((m.x[1]-m.x[0])*k)+'" height="'+(H*k)+'" fill="#1f64d6" fill-opacity="'+(on?0.07:0)+'" stroke="'+(on?'#1f64d6':'none')+'" stroke-width="2.4" style="cursor:pointer"/>';
    o+='<text x="'+(x0+(m.x[0]+m.x[1])/2*k)+'" y="'+(by+17)+'" font-size="12" font-weight="bold" fill="'+(on?'#1f64d6':'#4a5564')+'" text-anchor="middle">'+(i+1)+'통'+((m.x[1]-m.x[0])<S.info.mw-1?'(반)':'')+' · '+Math.round(m.x[1]-m.x[0])+'</text>';
    if(m.top){o+='<text x="'+(x0+(m.x[0]+m.x[1])/2*k)+'" y="'+(by-(m.top[0]+m.top[1])/2*k+4)+'" font-size="10.5" fill="#8a93a0" text-anchor="middle">상단 칸</text>';}});
  o+='<text x="340" y="'+(by+33)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">전체 '+Math.round(W)+' × '+Math.round(H)+' — 통을 누르면 그 통의 안쪽 구성을 바꿉니다 (점선 = 문)</text>';
  el('pic').innerHTML=o;
  Array.prototype.forEach.call(el('pic').querySelectorAll('rect[data-i]'),function(r){r.onclick=function(){SEL=+r.getAttribute('data-i');setState(S);};});}
function chips(id,list,val,fn){var h='';list.forEach(function(q){h+='<button data-k="'+q[0]+'" class="'+(String(q[0])==String(val)?'on':'')+'">'+q[1]+'</button>';});el(id).innerHTML=h;
  Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});}
function setState(s){S=s;if(SEL>=s.mods.length)SEL=s.mods.length-1;if(SEL<0)SEL=0;var m=cur();
  el('size').textContent=s.ghost?'예시 크기 — 박스 앞면을 클릭하면 그 자리에 만듭니다':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);
  el('selttl').textContent=(SEL+1)+'통 안쪽 구성 (그림에서 통을 눌러 고릅니다)';
  chips('top',[[1,'있음'],[0,'없음']],m.top,function(v){m.top=+v;send();});
  chips('rod',[[0,'없음'],[1,'1단 (긴 옷)'],[2,'2단']],m.rod,function(v){m.rod=+v;send();});
  var im=(s.info.mods||[])[SEL]||{};
  el('sh').textContent=m.sh+(im.ns!=m.sh?' → '+im.ns:'');el('dr').textContent=m.dr+(im.nd!=m.dr?' → '+im.nd:'');el('xd').textContent=(m.xd||0)+((im.xd||[]).length!=(m.xd||0)?' → '+(im.xd||[]).length:'');
  el('cn').textContent=s.nf+'통'+(s.half!='none'?' + 반통':'')+' · 한 통 '+Math.round(s.info.mw);
  var hv=[];for(var k3 in HALVES)hv.push([k3,HALVES[k3]]);chips('half',hv,s.half,function(v){send({half:v});});el('cauto').className=s.auto?'on':'';
  var hl=[];for(var k in HANDLES)hl.push([k,HANDLES[k]]);chips('handle',hl,s.handle,function(v){send({handle:v});});
  var ml=[];for(var k2 in MOULDS)ml.push([k2,MOULDS[k2]]);chips('mould',ml,s.mould,function(v){send({mould:v});});
  el('dtog').textContent=s.doors_on?'모델의 붙박이장 문 숨기기 (안쪽 보기)':'모델의 붙박이장 문 다시 보이기';
  el('ep_l').checked=s.ep_l;el('ep_r').checked=s.ep_r;
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});
  if(im.ns!=m.sh||im.nd!=m.dr)n+='<div>· '+(SEL+1)+'통: 자리가 모자라 선반·속서랍 수를 줄여서 만들었습니다 (→ 뒤의 숫자).</div>';
  el('notes').innerHTML=n;pic();}
document.addEventListener('keydown',function(e){if(e.target.tagName=='INPUT')return;if(e.key=='ArrowLeft'){sketchup.step(-1);e.preventDefault();}if(e.key=='ArrowRight'){sketchup.step(1);e.preventDefault();}if(e.key=='Enter'){sketchup.apply();}});
el('ep_l').onchange=function(){send({ep_l:el('ep_l').checked?'1':'0'});};el('ep_r').onchange=function(){send({ep_r:el('ep_r').checked?'1':'0'});};
setState(#{state(tool).to_json});
</script></body></html>
        HTML
      end

      def self.store(json)
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'closet_mods', v['mods'].map { |m| Closet.fix(m) }.to_json.gsub('"', "'")) if v['mods'].is_a?(Array)
        Sketchup.write_default(DICT, 'closet_handle', v['handle'].to_s) if HANDLES.key?(v['handle'].to_s)
        Sketchup.write_default(DICT, 'closet_mould', v['mould'].to_s) if MOULDS.key?(v['mould'].to_s)
        Sketchup.write_default(DICT, 'closet_half', v['half'].to_s) if HALVES.key?(v['half'].to_s)
        %w[ep_l ep_r].each { |k| Sketchup.write_default(DICT, "closet_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
      end

      def self.show(tool)
        close
        Sketchup.write_default(DICT, 'closet_n', 0) unless tool.ghost?       # 박스를 새로 고르면 통 수는 가로에 맞춰 다시 자동으로
        @dlg = UI::HtmlDialog.new(dialog_title: '가구', preferences_key: 'DabinFurnitureCloset3', width: 730, height: 990, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('change') do |_ctx, json|
          store(json)
          tool.changed
        end
        dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }      # 설정창에서 스페이스를 눌러도 선택 도구로 간다
        dlg.add_action_callback('step') { |_ctx, by| tool.step(by.to_i) }
        dlg.add_action_callback('auto') do |_ctx|
          Sketchup.write_default(DICT, 'closet_n', 0)
          tool.changed
        end
        dlg.add_action_callback('doors') do |_ctx|
          Closet.toggle_doors
          push(tool)
        end
        dlg.add_action_callback('apply') { |_ctx| tool.commit }
        dlg.add_action_callback('cancel') { |_ctx| tool.cancel }
        dlg.set_html(html(tool))
        dlg.set_on_closed { tool.closed }
        DabinFurniture::Hub.place(dlg)
        dlg.show
      end
    end
  end
end
