# encoding: UTF-8
# 다빈 가구 - 주방 키큰장 · 기능장 (밥솥 + 전자레인지)
#   바닥에 놓인 키 큰 박스의 앞면을 클릭하면 그 자리에 기능장이 생긴다. 치수는 따로 정하지 않는다:
#   - 옆에 붙은 냉장고장을 알아보고: 그쪽에는 EP 를 달지 않고, 문 앞선과 윗장 문 아랫선을 냉장고장에 맞춘다
#   - 냉장고 문이 위아래로 나뉘는 높이(손잡이 높이)에 목찬넬을 둔다
#   - 아래: 좌대(앞에서 30 보임) + 문/서랍/로봇청소기, 그 위: 밥솥 칸(레일 선반) → 전자레인지 칸 → 윗장
#   - 깊이는 박스가 깊어도 밥솥장 깊이(600)까지만 만든다. 밥솥 칸·전자레인지 칸에는 코너 콘센트
require 'sketchup.rb'
require 'json'

module DabinFurniture
  module Tall
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    T = 18.0; DT = 18.0; BUMP = 2.0; BACK = 9.0; GAP = 4.0; ET = 18.0      # GAP = 문 사이 틈 · EP 와의 틈
    BODY_D = 600.0     # 기능장 깊이 (문 포함)
    PL = 30.0          # 좌대: 앞에서 보이는 높이
    PL_IN = 20.0       # 좌대가 문 앞선에서 들어간 깊이
    CH = 30.0          # 목찬넬 입구
    CR = 25.0          # 목찬넬이 통 앞에서 들어간 깊이
    ZS = 780.0         # 냉장고를 못 찾았을 때의 목찬넬 높이 (4도어 문 나뉘는 높이쯤)
    LOWS = { 'door' => '문', 'd2' => '서랍 2단', 'd3' => '서랍 3단', 'robo' => '로봇청소기' }.freeze

    def self.low
      v = Sketchup.read_default(DICT, 'tall_low', 'door').to_s
      LOWS.key?(v) ? v : 'door'
    end

    # 문 짝수: 가로가 길면 그만큼 나눈다. 자동 = 한 짝이 450 을 넘지 않게 (550 이하는 한 짝), ← → 로 바꾸면 그 수로
    def self.doors(o, span)
      n = o[:dn].to_i
      n = span > 550.0 ? (span / 450.0).ceil : 1 if n < 1
      [[n, 1].max, [(span / 200.0).floor, 1].max].min
    end

    def self.opts
      { dn: [Sketchup.read_default(DICT, 'tall_dn', 0).to_i, 0].max, kind: (%w[func bar glass].include?(Sketchup.read_default(DICT, 'tall_kind', 'func').to_s) ? Sketchup.read_default(DICT, 'tall_kind', 'func').to_s : 'func'), shelves: [[Sketchup.read_default(DICT, 'tall_shelves', 1).to_i, 0].max, 3].min, gsh: Sketchup.read_default(DICT, 'tall_gsh', 0).to_i,
        mould: Sketchup.read_default(DICT, 'tall_mould', 'in').to_s == 'none' ? 'none' : 'in', low: low, ep_l: Sketchup.read_default(DICT, 'tall_ep_l', 'auto').to_s, ep_r: Sketchup.read_default(DICT, 'tall_ep_r', 'auto').to_s,
        robo: Lower.robo, robo_put: Lower.robo_put?,
        side: (Sketchup.read_default(DICT, 'tall_side', 'ep').to_s == 'sur' ? 'sur' : 'ep'),      # 옆 마감 종류: ep = EP · sur = 서라운딩 (문 면에 서는 폭 60 테 · 상부장과 같다)
        bin: (Sketchup.read_default(DICT, 'tall_bar_in', 'flap').to_s == 'shelf' ? 'shelf' : 'flap'),      # 홈바 칸 안쪽: flap 플랩장 / shelf 선반
        bside: (%w[l r].include?(Sketchup.read_default(DICT, 'tall_bar_side', 'none').to_s) ? Sketchup.read_default(DICT, 'tall_bar_side', 'none').to_s : 'none') }   # 홈바 칸 옆 트임: none / l / r
    end

    # 박스 옆의 냉장고장·냉장고를 알아본다. { side: :l/:r, df: 문 앞선(박스 뒤에서), zl: 윗장 문 아랫선, zs: 냉장고 문이 나뉘는 높이 } (못 찾은 것은 없음)
    def self.sense(model, plan, dd)
      res = {}
      at = lambda { |pt| v = pt - plan[:origin]; [(v % plan[:right]) / MM, (v % plan[:out]) / MM, v.z.to_f / MM] }
      box = lambda { |defn, t| bb = defn.bounds; (0..7).map { |i| at.call(bb.corner(i).transform(t)) } }
      ents = (model.active_entities.to_a | model.entities.to_a).select { |e| e.valid? && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) }
      near = lambda do |pts|       # 박스 왼쪽/오른쪽에 붙어 있나 → [틈, 쪽]
        xs = pts.map { |q| q[0] }; ds = pts.map { |q| q[1] }
        return nil if ds.max < -50.0 || ds.min > dd + 400.0
        gl = xs.max.abs; gr = (xs.min - plan[:w]).abs
        gl <= gr ? [gl, :l] : [gr, :r]
      end
      best = nil
      ents.each do |g|
        next unless g.is_a?(Sketchup::Group) && g.get_attribute('DabinAppliance', 'item') == 'fridge_cab'
        n = near.call(box.call(g.definition, g.transformation))
        best = [n[0], g, n[1]] if n && n[0] <= 80.0 && (best.nil? || n[0] < best[0])
      end
      if best
        g = best[1]; res[:side] = best[2]
        all = box.call(g.definition, g.transformation)          # 냉장고장 전체: 뒤 선 · 앞 선 · 맨 위 (기능장 EP 를 이 선에 맞춘다)
        res[:cback] = all.map { |q| q[1] }.min
        res[:cfront] = all.map { |q| q[1] }.max
        res[:ctop] = all.map { |q| q[2] }.max
        doors = g.entities.grep(Sketchup::Group).select { |c| c.name.to_s.include?('위 장 문') }
        unless doors.empty?
          pts = doors.flat_map { |c| box.call(c.definition, g.transformation * c.transformation) }
          res[:zl] = pts.map { |q| q[2] }.min
          res[:ztop] = pts.map { |q| q[2] }.max
          res[:df] = pts.map { |q| q[1] }.max
        end
        ml = g.entities.grep(Sketchup::Group).select { |c| c.name.to_s.include?('몰딩') }
        unless ml.empty?
          pts = ml.flat_map { |c| box.call(c.definition, g.transformation * c.transformation) }
          res[:mz] = pts.map { |q| q[2] }.min
          res[:md] = pts.map { |q| q[1] }.minmax
        end
      end
      fb = nil
      ents.each do |f|
        next unless f.is_a?(Sketchup::ComponentInstance) && f.get_attribute('DabinAppliance', 'item') == 'fridge'
        pts = box.call(f.definition, f.transformation)
        xs = pts.map { |q| q[0] }
        gap = [xs.max.abs, (xs.min - plan[:w]).abs].min
        next if gap > 2500.0
        fb = [gap, f, pts] if fb.nil? || gap < fb[0]
      end
      if fb
        f = fb[1]
        lows = f.definition.entities.grep(Sketchup::Group).select { |c| c.name.to_s.include?('아래 문') }
        if lows.empty?
          zz = fb[2].map { |q| q[2] }
          res[:zs] = zz.min + (zz.max - zz.min) * 0.42
        else
          res[:zs] = lows.flat_map { |c| box.call(c.definition, f.transformation * c.transformation) }.map { |q| q[2] }.max
          # 냉장고 위아래 문 사이의 손잡이 홈: 아래 문 윗선 ~ 위 문 아랫선. 키큰장의 목찬넬 입구를 이 두 선에 그대로 맞춘다
          ups = f.definition.entities.grep(Sketchup::Group).select { |c| c.name.to_s.include?('위 문') }
          uz = ups.flat_map { |c| box.call(c.definition, f.transformation * c.transformation) }.map { |q| q[2] }.select { |z| z > res[:zs] - 1.0 }.min
          if uz && uz - res[:zs] >= 10.0 && uz - res[:zs] <= 60.0
            res[:za] = res[:zs]; res[:zb] = uz; res[:zs] = (res[:za] + uz) / 2.0
          end
        end
        res[:df] ||= fb[2].map { |q| q[1] }.max
      end
      # 바로 옆에 붙은 다른 키큰장(기능장·홈바장)이 있으면 그 장의 선을 그대로 따른다: 윗장 문 아랫선·윗선, 문 앞선, 목찬넬 높이, 속몰딩
      tb = nil
      ents.each do |g|
        next unless g.is_a?(Sketchup::Group) && g.get_attribute(DICT, 'kind') == 'tall'
        n = near.call(box.call(g.definition, g.transformation))
        tb = [n[0], g, n[1]] if n && n[0] <= 80.0 && (tb.nil? || n[0] < tb[0])
      end
      if tb
        g = tb[1]; res[:side2] = tb[2]
        kids = g.entities.grep(Sketchup::Group)
        pick = lambda { |&test| kids.select { |c| test.call(c.name.to_s) }.flat_map { |c| box.call(c.definition, g.transformation * c.transformation) } }
        d = pick.call { |nm| nm.start_with?('윗장 문') && !nm.include?('틈') }
        unless d.empty?
          res[:zl] = d.map { |q| q[2] }.min; res[:ztop] = d.map { |q| q[2] }.max; res[:df] = d.map { |q| q[1] }.max
        end
        c = pick.call { |nm| nm == '목찬넬' }
        unless c.empty?
          res[:za] = c.map { |q| q[2] }.min; res[:zb] = c.map { |q| q[2] }.max
          lip = pick.call { |nm| nm == '목찬넬 턱' }                # 입구 아래 끝은 턱(입구 아래 30부터)에서 읽는다 - 목찬넬 판이 문 뒤까지 한 장이어도 같게 나오도록
          res[:za] = lip.map { |q| q[2] }.min + 30.0 unless lip.empty?
          res[:zs] = (res[:za] + res[:zb]) / 2.0
        end
        m = pick.call { |nm| nm == '속몰딩' }
        if m.empty? then res.delete(:mz); res.delete(:md)
        else res[:mz] = m.map { |q| q[2] }.min; res[:md] = m.map { |q| q[1] }.minmax
        end
        res[:tall] = true
      end
      res
    rescue StandardError => e
      DabinFurniture.log("냉장고장 알아보기 오류: #{e.class}: #{e.message}")
      {}
    end

    # 계산. sn = sense 결과. 돌려주는 것: { parts:, outlets:, robo:, notes:, error:, info: }
    # 걸레받이 공간형 로봇청소기(히든스테이션)를 고르면: 박스가 더 넓어도 장 폭을 스테이션 폭(600)에 딱 맞춰 만든다 (옆에 틈·좌대 없이).
    # 자리는 옆에 붙은 장 쪽으로 붙이고(오른쪽에만 장이 있으면 오른쪽), 없으면 박스 왼쪽 끝에 맞춘다
    # 문짝의 경첩 자리 (블룸 110° · 상부장 · 붙박이장과 같은 것): 통 옆판에 닿는 문(맨 왼쪽 · 맨 오른쪽)에만 단다. 옆 장과 붙어 서므로 90° 까지 연다
    def self.door_hinges(out, fmt, n, fa, dw, ia, ib, dc, df, z0, z1)
      hgt = z1 - z0
      return if hgt < 250.0
      cnt = hgt <= 900.0 ? 2 : (hgt <= 1600.0 ? 3 : 4)
      zs = (0...cnt).map { |j| z0 + 100.0 + (hgt - 200.0) * j / (cnt - 1) }
      n.times do |k|
        left = n == 1 ? true : k.zero?
        next unless left || k == n - 1
        a = fa + (dw + GAP) * k; b = a + dw
        zs.each do |hz|
          (out[:hinges] ||= []) << { x: (left ? ia : ib), sg: (left ? 1 : -1), z: hz, d: dc, door: format(fmt, k + 1), px: (left ? a + 7.5 : b - 7.5), py: df - DT + 10.5, mxa: 90.0 }
        end
      end
    end

    def self.calc(o, sn, w, h, dd)
      rf = o[:low] == 'robo' ? o[:robo] : nil
      sp = rf && rf[:space] ? rf[:space][0] : nil
      return calc0(o, sn, w, h, dd) unless sp && sp[1] <= 200.0 && o[:kind] != 'glass'
      r0 = calc0(o, sn, w, h, dd)
      return r0 if r0[:error]
      wn = sp[0] + (r0[:info][:ep_l] ? (r0[:info][:ew_l] || ET) : 0.0) + (r0[:info][:ep_r] ? (r0[:info][:ew_r] || ET) : 0.0)
      return r0 unless w > wn + 1.0
      res = calc0(o, sn, wn, h, dd)
      return res if res[:error]
      sides = [sn[:side], sn[:side2]].compact
      xs = sides.include?(:r) && !sides.include?(:l) ? w - wn : 0.0
      if xs > 0.0
        res[:parts] = res[:parts].map { |q| q[0, 2] + [q[2] + xs, q[3] + xs] + q[4..-1] }
        res[:polys] = res[:polys].map { |nm, kind, pts, d0, d1| [nm, kind, pts.map { |x, z| [x + xs, z] }, d0, d1] } if res[:polys]
        res[:profs] = res[:profs].map { |nm, kind, pts, z0, z1| [nm, kind, pts.map { |x, d| [x + xs, d] }, z0, z1] } if res[:profs]
        (res[:outlets] || []).each { |q| q[:x] += xs }
        (res[:plates] || []).each { |q| q[:x] += xs }
        res[:robo][:xc] += xs if res[:robo]
        res[:info][:gdoors] = res[:info][:gdoors].map { |g| [g[0] + xs, g[1] + xs, g[2], g[3], g[4] + xs, g[5]] } if res[:info][:gdoors]
      end
      res[:info][:fit] = [xs.round(1), (xs + wn).round(1)]      # 실제로 장이 서는 가로 범위 (설정창 미리보기가 홈바·밥솥 같은 표시를 이 범위에 맞춰 그린다)
      res[:notes] << "#{rf[:brand]} #{rf[:name]}: 장 폭을 스테이션에 맞춰 #{wn.round} 으로 만들었습니다 (박스 폭 #{w.round} 중 #{xs > 0.0 ? '오른쪽' : '왼쪽'} 끝에 붙임, 남는 #{(w - wn).round} 은 비워 둠)."
      res
    end

    def self.calc0(o, sn, w, h, dd)
      out = { parts: [], outlets: [], robo: nil, notes: [], error: nil, info: {} }
      pt = out[:parts]
      side = sn[:side]
      sides = [sn[:side], sn[:side2]].compact                   # 옆에 붙은 장이 있는 쪽 (냉장고장 · 다른 키큰장)
      ep_l = o[:ep_l] == 'auto' ? !sides.include?(:l) && !sides.empty? : o[:ep_l] == '1'
      ep_r = o[:ep_r] == 'auto' ? !sides.include?(:r) && !sides.empty? : o[:ep_r] == '1'
      # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝은 EP 자리에 폭 = 반지름인 둥근 기둥이 선다 (앞 바깥 모서리가 둥글다)
      rnd_l, rnd_r, rad = DabinFurniture.rounds(o)
      rnd_l &&= ep_l; rnd_r &&= ep_r
      sur = o[:side].to_s == 'sur'                              # 서라운딩: 끝에 EP 대신 문 면에 폭 60 테가 선다 (통은 그 안쪽에서 시작 · 상부장과 같다)
      rnd_l = rnd_r = false if sur
      ew_l = sur ? 60.0 : (rnd_l ? rad : ET); ew_r = sur ? 60.0 : (rnd_r ? rad : ET)
      x0 = ep_l ? ew_l : 0.0; x1 = w - (ep_r ? ew_r : 0.0)
      df = sn[:df] && sn[:df] > 300.0 ? sn[:df] : dd            # 문 앞선
      db = [df - BODY_D, 0.0].max                               # 통 뒤 (박스가 깊어도 밥솥장 깊이까지만)
      db = 0.0 unless o[:kind] == 'glass'                       # 밥솥장(기능장)·홈바장은 뒤에 틈이 남지 않게 통을 벽(박스 뒤)까지 채운다
      dc = df - DT - BUMP
      cd = dc - CR
      zs = sn[:zs] && sn[:zs] > 400.0 && sn[:zs] < 1300.0 ? sn[:zs] : ZS
      za = zs - CH / 2.0; zb = zs + CH / 2.0                    # 목찬넬 입구 아래·위
      if sn[:za] && sn[:zb] && sn[:zs] && (zs - sn[:zs]).abs < 0.01 && sn[:zb] - sn[:za] >= 10.0 && sn[:zb] - sn[:za] <= 60.0
        za = sn[:za]; zb = sn[:zb]                               # 옆 냉장고의 손잡이 홈(또는 옆 키큰장의 목찬넬)과 위아래 선을 똑같이
      end
      zl = sn[:zl] && sn[:zl] > zb + 600.0 && sn[:zl] < h - 150.0 ? sn[:zl] : [h - 450.0, zb + 800.0].max   # 윗장 문 아랫선
      # 상단 속몰딩: 냉장고장에 몰딩이 있으면 그 선을 그대로 잇고, 없으면 높이 60 · 문 위로 20 보이게
      mould = o[:mould] == 'in'
      keep = sn[:mz] && sn[:md] && sn[:mz] > zl + 200.0 && sn[:mz] < h - 5.0
      mz = mould ? (keep ? sn[:mz] : h - 30.0) : nil
      md = mould ? (keep ? sn[:md].dup : [df - DT - 18.0, df - DT]) : nil
      ztop = sn[:ztop] && sn[:ztop] > zl + 200.0 && sn[:ztop] <= h ? sn[:ztop] : (mould ? h - 20.0 : h - 2.0)
      ztop = [ztop, h - 2.0].min
      ztop = [ztop, h - 20.0].min if mould              # 속몰딩이면 옆 장이 무몰딩이어도 문 위로 20 은 꼭 보이게 (상부장·붙박이장과 같은 기준)
      if mould
        md[1] = [md[1], df - DT].min if ztop > mz        # 문과 겹치지 않게
        md[0] = [md[0], md[1] - 18.0].min
      end
      hb = mould ? mz : h                               # 통 윗면: 냉장고장처럼 몰딩이 있으면 몰딩 밑에서 끝나고, 몰딩이 그 위로 선다
      cm = mould ? [dc, md[0]].min : dc                 # 몰딩 높이에서는 통이 몰딩 뒤에서 끝난다 (부재끼리 겹치지 않게)
      out[:info] = { ep_l: ep_l, ep_r: ep_r, df: df, db: db, zs: zs, zl: zl, side: side, ew_l: ew_l, ew_r: ew_r }
      if h < 1700.0 then out[:error] = '박스가 낮습니다. 키큰장은 높이 1700 이상의 박스에 만듭니다.'
      elsif x1 - x0 < 400.0 then out[:error] = '박스가 좁습니다 (가로 400 이상).' + DabinFurniture.round_hint(rnd_l, rnd_r, rad)
      elsif df - db < 400.0 then out[:error] = '박스가 얕습니다 (깊이 400 이상).'
      elsif zl > h - 150.0 then out[:error] = '박스 높이에 비해 윗장 자리가 없습니다.'
      end
      return out if out[:error]
      out[:notes] << if sn[:tall] then "#{sn[:side2] == :l ? '왼쪽' : '오른쪽'}에 붙은 키큰장에 맞췄습니다: 그쪽 EP 없음 · 문 앞선 · 윗장 문 선 #{zl.round} · 목찬넬 · 몰딩."
                     elsif side then "#{side == :l ? '왼쪽' : '오른쪽'}의 냉장고장에 맞췄습니다: 그쪽 EP 없음 · 문 앞선 · 윗장 문 아랫선 #{zl.round}."
                     else '옆에서 냉장고장이나 키큰장을 찾지 못해 기본값으로 만들었습니다 (박스를 그 옆에 붙여 그리면 거기에 맞춥니다).'
                     end
      out[:notes] << "목찬넬 #{za.round}~#{zb.round} (입구 #{(zb - za).round}) (#{sn[:tall] ? '옆 키큰장과 같게' : (sn[:zs] ? '냉장고 문이 나뉘는 높이' : '냉장고를 못 찾아 기본값')})."
      out[:notes] << "박스 깊이 #{dd.round} 중 앞에서 #{(df - db).round} 만 씁니다 (밥솥장 깊이)." if db > 1.0
      # EP: 냉장고장이 옆에 있으면 냉장고장 EP 와 같은 선 (뒤 · 앞 · 높이). 통은 600 깊이여도 EP 는 냉장고장 깊이만큼 간다
      e0 = sn[:cback] && sn[:cback] < db ? sn[:cback] : db
      e1 = sn[:cfront] && (sn[:cfront] - df).abs < 60.0 ? sn[:cfront] : df
      ez = sn[:ctop] && (sn[:ctop] - h).abs < 300.0 ? sn[:ctop] : h
      out[:notes] << "EP 를 냉장고장 선에 맞췄습니다 (깊이 #{(e1 - e0).round} · 높이 #{ez.round})." if side && sn[:cback] && (ep_l || ep_r)
      epb = DabinFurniture.ep_back?                          # EP 를 문 뒤에 두면 EP 는 문 뒤에서 끝나고, 문이 EP 앞날까지 덮는다
      e1f = e1                                               # 둥근 EP 는 늘 문 앞선까지 나온다 (문이 둥근 면을 덮을 수 없다)
      e1 = [e1, df - DT - 2.0].min if epb
      epm_l = epb && !rnd_l && !sur ? 2.0 - ET : GAP
      epm_r = epb && !rnd_r && !sur ? 2.0 - ET : GAP
      # 홈바 칸이 옆으로 트인 쪽 (:l / :r). 그쪽은 홈바 칸 높이에서 옆판·EP 없이 열려 있다
      bopen = o[:kind] == 'bar' && %w[l r].include?(o[:bside].to_s) ? o[:bside].to_sym : nil
      [[ep_l, :l, '왼쪽', 0.0, ew_l, rnd_l], [ep_r, :r, '오른쪽', w - ew_r, w, rnd_r]].each do |on, sd, nm, a, b, rn|
        next unless on
        mk = rn ? [DabinFurniture.round_mark(sd, rad)] : []    # 둥근 EP 표시 (만들 때 앞 바깥 모서리를 둥글게)
        ef = rn ? e1f : e1
        rt = rn ? ' 라운드' : ''
        if sur                                                # 서라운딩: 문 면(문 두께)에 서는 폭 60 테
          if bopen == sd
            pt << ["서라운딩(#{nm}) 아래", :mould, a, b, df - DT, df, 0.0, zb]
            pt << ["서라운딩(#{nm}) 위", :mould, a, b, df - DT, df, zl - GAP, h]
          else
            pt << ["서라운딩(#{nm})", :mould, a, b, df - DT, df, 0.0, h]
          end
        elsif bopen == sd                                        # 트인 쪽 EP 는 홈바 칸 아래·위 두 토막
          pt << ["EP(#{nm}) 아래#{rt}", :ep, a, b, e0, ef, 0.0, zb] + mk
          pt << ["EP(#{nm}) 위#{rt}", :ep, a, b, e0, ef, zl - GAP, ez] + mk
        else
          pt << ["EP(#{nm})#{rt}", :ep, a, b, e0, ef, 0.0, ez] + mk
        end
      end
      if o[:kind] == 'glass'
        # 유리장: 좌대 위부터 맨 위까지 통으로 유리문인 키큰장. 아래 문·목찬넬·윗장 없이, 안쪽은 우드(옆·뒷판·선반)
        ia = x0 + T; ib = x1 - T
        [[x0, x0 + T, '왼쪽'], [x1 - T, x1, '오른쪽']].each do |a, b, nm|
          pt << ["옆판(#{nm})", :wood, a, b, db, dc, PL, hb]
        end
        pt << ['좌대', :kick, x0, x1, db, df - PL_IN, 0.0, PL]
        pt << ['밑판', :wood, ia, ib, db, dc, PL, PL + T]
        pt << ['윗판', :wood, ia, ib, db, dc, hb - T, hb]
        pt << ['뒷판', :back, ia, ib, db, db + BACK, PL + T, hb - T]
        f0 = db + BACK + 5.0
        pt << ['유리장 뒷판 (우드)', :wood, ia, ib, db + BACK, f0, PL + T, hb - T]
        s0 = PL + T; s1 = hb - T
        ns = [[((s1 - s0) / 380.0).floor - 1, 3].max, 6].min
        ns = o[:gsh].to_i if (1..8).cover?(o[:gsh].to_i)          # 유리장 선반 수를 직접 골랐으면 그 수대로 (0 = 높이에 맞춰 자동)
        fa = x0 + (ep_l ? epm_l : GAP / 2.0); fb = x1 - (ep_r ? epm_r : GAP / 2.0)
        gn = Tall.doors(o, fb - fa)
        gw = (fb - fa - GAP * (gn - 1)) / gn
        # 칸막이: 문 두 짝마다 한 장 (문 사이 틈 가운데). 경첩이 달리는 자리이고, 선반은 칸마다 따로
        cuts = (1...gn).select(&:even?).map { |j| fa + (gw + GAP) * j - GAP / 2.0 }
        cuts.each_with_index do |cx, k|
          pt << ["칸막이 #{k + 1}", :wood, cx - T / 2.0, cx + T / 2.0, f0, dc, PL + T, hb - T]
        end
        edges = [ia] + cuts.flat_map { |cx| [cx - T / 2.0, cx + T / 2.0] } + [ib]
        bays = edges.each_slice(2).to_a
        ns.times do |k|
          zz = s0 + (s1 - s0) * (k + 1) / (ns + 1.0)
          bays.each_with_index { |(a, b), q| pt << ["유리장 선반 #{k + 1}#{bays.size > 1 ? "-#{q + 1}" : ''}", :wood, a, b, f0, dc - 30.0, zz - T / 2.0, zz + T / 2.0] }
        end
        pt << ['속몰딩', :mould, x0, x1, md[0], md[1], mz, h] if mould
        # (윗면 막음 판은 넣지 않는다 — 상부장과 같게)
        gz0 = PL; gz1 = ztop; fw = 22.0; bw = 5.0
        out[:polys] = []; out[:profs] = []; out[:info][:gdoors] = []
        gn.times do |k|
          ga = fa + (gw + GAP) * k; gb = ga + gw
          # 알루미늄 프레임: 네 변을 45도로 맞댄 가는 테 (앞에서 본 모양을 깊이 20 으로 뽑는다)
          out[:polys] << ["유리문 #{k + 1} 프레임(왼쪽)", :frame, [[ga, gz0], [ga + fw, gz0 + fw], [ga + fw, gz1 - fw], [ga, gz1]], df - 20.0, df]
          out[:polys] << ["유리문 #{k + 1} 프레임(오른쪽)", :frame, [[gb, gz0], [gb, gz1], [gb - fw, gz1 - fw], [gb - fw, gz0 + fw]], df - 20.0, df]
          out[:polys] << ["유리문 #{k + 1} 프레임(아래)", :frame, [[ga, gz0], [gb, gz0], [gb - fw, gz0 + fw], [ga + fw, gz0 + fw]], df - 20.0, df]
          out[:polys] << ["유리문 #{k + 1} 프레임(위)", :frame, [[ga, gz1], [ga + fw, gz1 - fw], [gb - fw, gz1 - fw], [gb, gz1]], df - 20.0, df]
          # 유리를 잡는 안쪽 턱 (프레임 앞면에서 6 들어감) + 유리
          ix0 = ga + fw; ix1 = gb - fw; iz0 = gz0 + fw; iz1 = gz1 - fw
          pt << ["유리문 #{k + 1} 유리 턱(왼쪽)", :frame2, ix0, ix0 + bw, df - 16.0, df - 6.0, iz0, iz1]
          pt << ["유리문 #{k + 1} 유리 턱(오른쪽)", :frame2, ix1 - bw, ix1, df - 16.0, df - 6.0, iz0, iz1]
          pt << ["유리문 #{k + 1} 유리 턱(아래)", :frame2, ix0 + bw, ix1 - bw, df - 16.0, df - 6.0, iz0, iz0 + bw]
          pt << ["유리문 #{k + 1} 유리 턱(위)", :frame2, ix0 + bw, ix1 - bw, df - 16.0, df - 6.0, iz1 - bw, iz1]
          pt << ["유리문 #{k + 1} 유리", :pane, ix0 + bw, ix1 - bw, df - 13.0, df - 8.0, iz0 + bw, iz1 - bw]
          # 손잡이: 프레임 일체형 F자 핸들 (한샘 시그니처 글래스 사진 참고). 여는 쪽 세로 프레임에서 문 높이 전체로 앞으로 나온 날개 +
          # 끝이 둥근 손걸이 턱(위 획) + 짧은 가운데 턱(아래 획). 위에서 본 단면이 F 자. 두 짝씩 마주 보고 열린다
          left = k.odd? || (gn > 1 && gn.odd? && k == gn - 1) # 여는 쪽이 왼쪽인 문 (경첩은 옆판·칸막이 쪽)
          e = left ? ga : gb                               # 여는 쪽 문 끝
          sg = left ? 1.0 : -1.0                           # 문 안쪽 방향
          uv = [[0.0, 0.0], [0.0, 18.5], [1.5, 20.0], [14.0, 20.0]]
          1.upto(5) { |q| an = Math::PI / 2.0 - Math::PI * q / 6.0; uv << [14.0 + 2.0 * Math.cos(an), 18.0 + 2.0 * Math.sin(an)] }
          uv += [[14.0, 16.0], [4.0, 16.0], [4.0, 9.5], [11.0, 9.5], [11.0, 6.0], [4.0, 6.0], [4.0, 0.0]]
          out[:profs] << ["유리문 #{k + 1} 손잡이 (F자 일체형)", :handle, uv.map { |u, v| [e + sg * u, df + v] }, gz0, gz1]
          hx = e + sg * 8.0; hz = (gz0 + gz1) / 2.0
          out[:info][:gdoors] << [ga, gb, gz0, gz1, hx, hz]
        end
        out[:notes].reject! { |t| t.start_with?('목찬넬') }
        out[:notes] << "유리장: 좌대 위부터 #{gz1.round} 까지 통 유리문 #{gn}짝 (가는 프레임 · F자 일체형 손잡이) · 안쪽 우드 · 선반 #{ns}단#{cuts.empty? ? '' : " · 칸막이 #{cuts.size}장 (문 두 짝마다)"}."
        out[:notes] << (mould ? "상단 속몰딩#{keep ? ' (옆 장 몰딩 선에 이음)' : ''} · 유리문 위 끝 #{ztop.round}." : '무몰딩.')
        out[:info].merge!(kind: 'glass', gsh: ns, glass: [gz0 + fw, gz1 - fw], mould: o[:mould], zs: nil, zl: nil, doors: [gn, gw.round(1)])
        return out
      end
      # 아래 칸: 로봇청소기면 좌대 없이 아래를 열어 둔다
      rf = o[:low] == 'robo' ? o[:robo] : nil
      rb = o[:low] == 'robo'
      sp = rf && rf[:space] ? rf[:space][0] : nil
      bay = rb ? (sp ? sp[1] : (rf ? rf[:sh] + 20.0 : 350.0)) : nil        # 스테이션이 들어가는 안 높이
      open_h = rb ? (bay <= 200.0 ? bay : [(rf ? rf[:rh] : 100.0) + 35.0, bay].min) : nil
      base = rb ? bay : PL                                              # 통 밑판 높이
      pt << ['좌대', :kick, x0, x1, db, df - PL_IN, 0.0, PL] unless rb
      if rb
        out[:robo] = { xc: (x0 + x1) / 2.0, front: df - PL_IN } if rf && o[:robo_put]
        out[:notes] << "아래 칸: #{rf ? "#{rf[:brand]} #{rf[:name]}" : '로봇청소기'} 자리 (안 높이 #{bay.round} · 입구 #{open_h.round})#{sp ? " — 설치 가이드 공간 폭 #{sp[0].round} · 높이 #{sp[1].round}" : ''}."
        inw = bay > 200.0 ? x1 - x0 - 2 * T : x1 - x0
        need = sp ? sp[0] : (rf ? rf[:sw] + 10.0 : 0.0)
        rnm = rf ? "#{rf[:brand]} #{rf[:name]}" : '로봇청소기'
        gtx = sp ? "설치 가이드 공간 폭 #{sp[0].round} · 높이 #{sp[1].round}" : (rf ? "스테이션 폭 #{rf[:sw].round} + 여유 10 · 높이 #{rf[:sh].round} + 여유 20" : '')
        # 히든스테이션(걸레받이 높이에 들어가는 것): EP 때문에만 자리가 모자라면 알아서 맞춘다 — EP 를 스테이션 자리 위에서부터 세워 아래는 박스 폭 전체를 쓴다
        if bay <= 200.0 && inw < need - 0.5 && w >= need - 0.5
          pt.each { |q| q[6] = bay if q[1] == :ep && q[6].to_f.abs < 0.01 }
          inw = w
          out[:robo][:xc] = w / 2.0 if out[:robo]
          out[:notes] << "#{rnm}: 스테이션 자리(폭 #{need.round})가 나오도록 EP 를 스테이션 자리 위(#{bay.round})에서부터 세웠습니다."
        end
        # 박스가 가이드 공간보다 작으면 만들지 않고 왜 안 되는지 알려 준다
        if inw < need - 0.5
          lose = w - inw                                           # 박스 폭에서 옆판·EP 로 빠지는 몫
          out[:error] = "#{rnm}: 이 박스에는 들어가지 않습니다. 필요한 안쪽 폭은 #{need.round} (#{gtx}) 인데, 이 박스(폭 #{w.round})는 #{bay > 200.0 ? '옆판' : 'EP'}#{lose > 0.5 ? " #{lose.round} 을 빼면" : ''} 안쪽이 #{inw.round} 입니다. 박스를 #{(need - inw).ceil} 이상 넓게 그리거나 다른 로봇청소기를 골라 주세요."
          return out
        end
        if za - 30.0 - (bay + T) < 150.0
          out[:error] = "#{rnm}: 이 박스에는 들어가지 않습니다. 스테이션 자리 높이가 #{bay.round} (#{gtx}) 인데, 그 위 목찬넬(#{za.round})까지 남는 높이가 #{(za - 30.0 - bay - T).round} 뿐이라 아래 문을 달 수 없습니다. 다른 로봇청소기를 고르거나 아래 칸을 문·서랍으로 바꿔 주세요."
          return out
        end
      end
      bar = o[:kind] == 'bar'
      glass = o[:kind] == 'glass'
      lined = bar || glass                                      # 가운데 칸 안쪽을 우드로 두르는 장
      mf = glass ? dc : df                                      # 가운데 칸의 통 앞: 유리장은 유리문이 앞을 덮으므로 통 앞선, 나머지는 문 앞선(ㅁ자)
      zq = zl - GAP                                             # ㅁ자 테두리 윗면: 윗장 문(푸시) 밑에 3mm 틈을 둔다
      # 아래 칸이 서랍이면 서랍 사이마다 목찬넬이 한 줄씩 더 들어간다
      zf = rb ? open_h : PL                                    # 아래 앞판이 시작하는 높이
      nd = { 'd2' => 2, 'd3' => 3 }[o[:low]]
      dh = nd ? (za - zf - CH * (nd - 1)) / nd : nil             # 서랍 앞판 높이
      mids = nd ? (1...nd).map { |k| zf + dh * k + CH * (k - 1) } : []   # 서랍 사이 찬넬의 아래 끝
      # 통: 옆판 (목찬넬 자리는 앞을 따낸다)
      sz = rb ? (bay > 200.0 ? 0.0 : bay) : PL
      [[x0, x0 + T, '왼쪽'], [x1 - T, x1, '오른쪽']].each do |a, b, nm|
        zz = sz
        mids.each_with_index do |zm, k|
          pt << ["옆판(#{nm}) 아래 #{k + 1}", :body, a, b, db, dc, zz, zm - 20.0]
          pt << ["옆판(#{nm}) 서랍 찬넬 따냄 #{k + 1}", :body, a, b, db, cd - T, zm - 20.0, zm + CH + 20.0]
          zz = zm + CH + 20.0
        end
        pt << ["옆판(#{nm}) 아래", :body, a, b, db, dc, zz, za - 30.0]
        pt << ["옆판(#{nm}) 따냄", :body, a, b, db, cd - T, za - 30.0, zb]     # 목찬넬 자리는 따낸다 (찬넬이 전체 폭으로 지나간다)
        pt << ["옆판(#{nm}) 열린 칸", (lined ? :wood : :open), a, b, (bopen ? [e0, 0.0].min : db), mf, zb, zq] unless (bopen == :l && nm == '왼쪽') || (bopen == :r && nm == '오른쪽')            # ㅁ자 테두리의 양옆: 찬넬 위에서 윗장 문 밑 3mm 아래까지만 문 앞선으로 나온다
        pt << ["옆판(#{nm}) 문 틈", :body, a, b, db, dc, zq, zl]
        pt << ["옆판(#{nm}) 윗장", :body, a, b, db, dc, zl, hb]
      end
      ia = x0 + T; ib = x1 - T
      na = bopen == :l ? (ep_l ? 0.0 : x0) : ia                # 홈바 칸 바닥·천장·뒷판의 좌우 끝: 트인 쪽은 장 바깥 끝까지
      nb = bopen == :r ? (ep_r ? w : x1) : ib
      # 옆으로 트인 홈바 칸은 뒤에 빈 공간이 보이지 않게 벽(EP 뒤 선)까지 깊게 만든다. yn = 홈바 칸의 뒤 끝
      yn = bopen ? [e0, 0.0].min : nil
      pt << ['밑판', :body, ia, ib, db, dc, base, base + T]
      pt << ['윗판', :body, ia, ib, db, dc, hb - T, hb]
      if bopen                                                 # 트인 홈바: 통 뒷판은 홈바 칸 아래·위로만 (칸 안에 흰 판이 서지 않게)
        pt << ['뒷판 (아래)', :back, ia, ib, db, db + BACK, base + T, zb]
        pt << ['뒷판 (위)', :back, ia, ib, db, db + BACK, zq, hb - T]
      elsif lined
        pt << ['뒷판', :back, ia, ib, db, db + BACK, base + T, hb - T]
      else                                                     # 밥솥·전자레인지 칸: 열린 칸 안쪽은 겉으로 보이는 면이라 색 없이 만든다 (가구를 칠하면 같이 칠해진다) → 뒷판도 그 높이만 따로
        pt << ['뒷판 (아래)', :back, ia, ib, db, db + BACK, base + T, zb]
        pt << ['뒷판 (열린 칸)', :open, ia, ib, db, db + BACK, zb, zq]
        pt << ['뒷판 (위)', :back, ia, ib, db, db + BACK, zq, hb - T]
      end
      pt << ['목찬넬', :chan, x0, x1, cd - T, cd, za - 30.0, zb]             # 문 뒤로 내려가는 부분까지 한 장 (따로 만들면 중간에 가로선이 생긴다)
      pt << ['목찬넬 턱', :chanh, x0, x1, cd, dc, za - 30.0, za - 12.0]
      mids.each_with_index do |zm, k|
        pt << ["서랍 목찬넬 #{k + 1}", :chan, x0, x1, cd - T, cd, zm - 20.0, zm + CH + 20.0]      # 서랍 뒤로 숨는 위아래까지 한 장
      end
      # 밥솥 칸 · 전자레인지 칸
      zr = zb + T                                              # 밥솥 칸 바닥 윗면
      # 트인 쪽 끝이 라운드면 홈바 칸 바닥·천장도 둥근 EP 와 같은 선으로 모서리를 둥글게 한다
      nmk = (bopen == :l && rnd_l) || (bopen == :r && rnd_r) ? [DabinFurniture.round_mark(bopen, rad)] : []
      nfr = nmk.empty? ? mf : [mf, e1f].max
      pt << [(bar ? '홈바 칸 바닥 (ㅁ자 아래)' : (glass ? '유리장 칸 바닥' : '밥솥 칸 바닥 (ㅁ자 아래)')), (lined ? :wood : :open), na, nb, (yn || db + BACK), nfr, zb, zr] + nmk
      pt << [(glass ? '유리장 칸 윗판' : '열린 칸 윗판 (ㅁ자 위)'), (lined ? :wood : :open), na, nb, (yn || db + BACK), nfr, zq - T, zq] + nmk
      pt << ['윗장 문 밑 틈 막이', :body, ia, ib, db + BACK, dc, zq, zl]
      pt << ['윗장 밑판', :body, ia, ib, db + BACK, dc, zl, zl + T]
      zs2 = zl + T + (hb - T - zl - T) / 2.0
      pt << ['윗장 선반', :shelf, ia, ib, db + BACK, dc - 20.0, zs2 - T / 2.0, zs2 + T / 2.0]
      right = !sides.include?(:r) || sides.include?(:l)        # 콘센트 구석: 옆 장이 없는 쪽 (양쪽 다 있으면 오른쪽)
      out[:info][:kind] = o[:kind]
      if o[:kind] == 'bar'
        # 홈바장 (보내 주신 사진 기준): 흰 장 가운데에 우드로 두른 열린 칸. ㅁ자 테두리 · 안쪽 옆 · 바닥 · 천장 · 뒷판이 모두 우드이고, 안쪽 위에 우드 플랩장이 들어간다
        nz0 = zr; nz1 = zq - T                                   # 홈바 칸 바닥 윗면 · 천장 밑면
        out[:info][:bar] = [nz0, nz1]
        f0 = (yn || db + BACK) + (bopen ? T : 5.0)          # 홈바 뒷판 두께: 옆에서 단면이 보이는 트인 홈바는 18T
        pt << ['홈바 뒷판 (우드)', :wood, na, nb, (yn || db + BACK), f0, nz0, nz1]
        # 홈바 칸 안쪽: 플랩장(위로 여는 장) 또는 선반 한 단. 둘 다 뒷판에서 310 쯤 나온다
        inner = o[:bin].to_s == 'shelf' ? 'shelf' : 'flap'
        dep = [310.0, df - f0 - 120.0].min
        if inner == 'shelf'
          zsf = nz0 + (nz1 - nz0) * 0.68
          pt << ['홈바 선반 (우드)', :wood, na, nb, f0, f0 + dep, zsf - T / 2.0, zsf + T / 2.0]
          out[:info][:bshelf] = zsf
        else
          fh = [280.0, (nz1 - nz0) * 0.36].min                     # 플랩장 높이
          fd = dep                                                 # 플랩장 깊이 (뒷판에서부터)
          pt << ['홈바 플랩장 밑판', :wood, na, nb, f0, f0 + fd - DT - BUMP, nz1 - fh, nz1 - fh + T]
          # 트인 쪽은 플랩장 속이 들여다보이지 않게 옆을 막는다
          pt << ['홈바 플랩장 옆 마감', :wood, (bopen == :l ? na : nb - T), (bopen == :l ? na + T : nb), f0, f0 + fd - DT - BUMP, nz1 - fh + T, nz1] if bopen
          fn = [(Tall.doors(o, nb - na) + 1) / 2, 1].max          # 플랩장 문은 문 두 짝 폭에 한 짝
          fw = (nb - na - 3.0 - GAP * (fn - 1)) / fn
          fn.times { |k| pt << ["홈바 플랩장 문 #{k + 1} (위로 열림)", :wood, na + 1.5 + (fw + GAP) * k, na + 1.5 + (fw + GAP) * k + fw, f0 + fd - DT, f0 + fd, nz1 - fh, nz1 - GAP] }
          out[:info][:flap] = [nz1 - fh, nz1]
        end
        out[:info][:bside] = bopen.to_s if bopen
        # 콘센트는 넣지 않는다 (쿠스코 콘센트는 소스 보관함의 소스로 직접 넣는다)
        out[:notes] << "홈바 칸 높이 #{(nz1 - nz0).round} · 안쪽 폭 #{(ib - ia).round} · 우드 마감#{bopen ? " · #{bopen == :l ? '왼쪽' : '오른쪽'} 트임 (그쪽은 옆판·EP 없이 열림 · 뒷면은 벽까지)" : ''}. 안쪽 위에 #{inner == 'shelf' ? "선반 한 단 (깊이 #{dep.round})" : "플랩장 (높이 #{fh.round} · 깊이 #{fd.round} · 문 #{fn}짝)"}. 윗장 문은 푸시로 엽니다."
      elsif glass
        # 유리장: 같은 틀에 가운데 칸만 유리문(가는 프레임 + 브론즈 유리). 안쪽은 우드 뒷판과 우드 선반
        nz0 = zr; nz1 = zq - T
        out[:info][:glass] = [nz0, nz1]
        f0 = db + BACK + 5.0
        pt << ['유리장 뒷판 (우드)', :wood, ia, ib, db + BACK, f0, nz0, nz1]
        ns = [[((nz1 - nz0) / 330.0).floor - 1, 1].max, 3].min
        ns.times do |k|
          zz = nz0 + (nz1 - nz0) * (k + 1) / (ns + 1.0)
          pt << ["유리장 선반 #{k + 1}", :wood, ia, ib, f0, dc - 30.0, zz - T / 2.0, zz + T / 2.0]
        end
        out[:notes] << "유리장 칸 높이 #{(nz1 - nz0).round} · 안쪽 폭 #{(ib - ia).round} · 우드 선반 #{ns}단 · 유리문(가는 프레임). 윗장 문은 푸시로 엽니다."
      else
        hn = (zq - T - zr - T) / 2.0                             # 두 칸 높이 (같게)
        zm = zr + hn                                             # 칸 사이 선반 밑
        pt << ['전자레인지 칸 바닥', :open, ia, ib, db + BACK, df, zm, zm + T]
        out[:info][:rice] = [zr, zm]; out[:info][:micro] = [zm + T, zq - T]
        out[:notes] << "밥솥 칸 높이 #{hn.round} · 전자레인지 칸 높이 #{hn.round} · 안쪽 폭 #{(ib - ia).round}. 윗장 문은 푸시로 엽니다 (손잡이·찬넬 없음)."
        out[:notes] << '칸 높이가 300 보다 낮습니다. 박스 높이나 냉장고장 윗장 선을 확인해 주세요.' if hn < 300.0
        # 밥솥 레일 선반 (앞으로 빼는 선반): 바닥판 + 3면 턱 + 양쪽 볼 레일(고정쪽·움직이는 쪽) + 앞 마감판
        ra = ia + 13.0; rb2 = ib - 13.0; ty = zr + 30.0; tf = df - DT                 # 선반 좌우 · 바닥판 밑 · 선반 앞(마감판 뒤)
        # 레일은 선반 밑에 숨는 블룸 언더레일 (하부장 밥솥장 · 서랍과 같은 것). 문 열기 버튼으로 앞 마감판을 누르면 선반째 빠진다
        (out[:slides] ||= []) << { front: '밥솥 레일 앞 마감판', d: [dc - 160.0, 380.0].min,
                                   mates: ['밥솥 선반 바닥', '밥솥 선반 날개(왼쪽)', '밥솥 선반 날개(오른쪽)', '밥솥 선반 날개(뒤)'],
                                   rail: { a: ia, b: ib, z: zr + 1.0, tag: '밥솥 선반', bk: db } }
        # 바닥판이 위, 테두리 날개는 그 밑: 날개 윗선이 바닥판 밑면에 붙어 아래로 내려온다 (윗면은 턱 없이 평평하다)
        pt << ['밥솥 선반 바닥', :shelf, ra, rb2, db + 40.0, tf, ty + 26.0, ty + 26.0 + T]
        pt << ['밥솥 선반 날개(왼쪽)', :shelf, ra, ra + 12.0, db + 52.0, tf, ty, ty + 26.0]
        pt << ['밥솥 선반 날개(오른쪽)', :shelf, rb2 - 12.0, rb2, db + 52.0, tf, ty, ty + 26.0]
        pt << ['밥솥 선반 날개(뒤)', :shelf, ra, rb2, db + 40.0, db + 52.0, ty, ty + 26.0]
        pt << ['밥솥 레일 앞 마감판', :door, ia + 1.5, ib - 1.5, tf, df, zr + 1.5, zr + 82.0]      # 레일과 선반 단면을 가린다
          # 코너 콘센트: 두 칸의 안쪽 뒤 구석 (냉장고장 반대쪽)
        [zr + 90.0, zm + T + 60.0].each { |z| out[:outlets] << { x: right ? ib : ia, d: db + BACK, z: z, right: right } }
      end
      # 앞판
      fa = x0 + (ep_l ? epm_l : GAP / 2.0); fb = x1 - (ep_r ? epm_r : GAP / 2.0)      # 문 좌우 끝: EP 쪽은 틈 4, 옆 장·벽 쪽은 절반(2) - 옆 장의 2 와 만나 4 가 된다
      if glass                                                # 유리문: 프레임(세로대 2 + 가로대 2) + 유리 한 장
        gn = Tall.doors(o, fb - fa)
        gw = (fb - fa - GAP * (gn - 1)) / gn
        gz0 = zb + GAP; gz1 = zl - GAP; fw = 22.0
        gn.times do |k|
          ga = fa + (gw + GAP) * k; gb = ga + gw
          pt << ["유리문 #{k + 1} 세로대(왼쪽)", :frame, ga, ga + fw, df - 20.0, df, gz0, gz1]
          pt << ["유리문 #{k + 1} 세로대(오른쪽)", :frame, gb - fw, gb, df - 20.0, df, gz0, gz1]
          pt << ["유리문 #{k + 1} 가로대(아래)", :frame, ga + fw, gb - fw, df - 20.0, df, gz0, gz0 + fw]
          pt << ["유리문 #{k + 1} 가로대(위)", :frame, ga + fw, gb - fw, df - 20.0, df, gz1 - fw, gz1]
          pt << ["유리문 #{k + 1} 유리", :pane, ga + fw, gb - fw, df - 13.0, df - 8.0, gz0 + fw, gz1 - fw]
        end
        out[:info][:gdoor] = [gz0, gz1]
      end
      z0 = zf
      if nd
        nd.times do |k|
          pt << ["아래 서랍 #{nd - k}", :door, fa, fb, df - DT, df, z0 + (dh + CH) * k, z0 + (dh + CH) * k + dh]
          (out[:drawers] ||= []) << { name: "아래 서랍 #{nd - k}", a: ia, b: ib, z0: z0 + (dh + CH) * k, z1: z0 + (dh + CH) * k + dh, base: z0 + (dh + CH) * k, low: false, inner: false, bk: db }      # 서랍통 + 언더레일
        end
      else
        n = Tall.doors(o, fb - fa)
        dw = (fb - fa - GAP * (n - 1)) / n
        n.times { |k| pt << ["아래 문 #{k + 1}", :door, fa + (dw + GAP) * k, fa + (dw + GAP) * k + dw, df - DT, df, z0, za] }
        Tall.door_hinges(out, '아래 문 %d', n, fa, dw, ia, ib, dc, df, z0, za)
      end
      n = Tall.doors(o, fb - fa)
      dw = (fb - fa - GAP * (n - 1)) / n
      pt << ['속몰딩', :mould, x0, x1, md[0], md[1], mz, h] if mould
      # (윗면 막음 판은 넣지 않는다 — 상부장과 같게)
      out[:notes] << (mould ? "상단 속몰딩#{keep ? ' (냉장고장 몰딩 선에 이음)' : ''} · 윗장 문 위 끝 #{ztop.round}." : '무몰딩.')
      out[:info][:mould] = o[:mould]
      n.times { |k| pt << ["윗장 문 #{k + 1} (푸시)", :door, fa + (dw + GAP) * k, fa + (dw + GAP) * k + dw, df - DT, df, zl, ztop] }
      Tall.door_hinges(out, '윗장 문 %d (푸시)', n, fa, dw, ia, ib, dc, df, zl, ztop)
      out[:door_df] = df
      out[:info][:open_h] = open_h
      dl = pt.select { |q| q[1] == :door && q[0].start_with?('윗장 문') }
      out[:info][:doors] = [dl.size, (dl[0][3] - dl[0][2]).round(1)] unless dl.empty?
      out
    end

    module Build
      COLORS = { rail: [150, 152, 156] }.freeze

      def self.mat(model, kind)
        return Lower::Build.mat(model, kind) if Lower::COLORS.key?(kind)
        return Lower::Build.mat(model, :door) if kind == :mould
        return Lower::Build.mat2(model, '다빈_가구_홈바 우드', [176, 136, 102]) if kind == :wood
        return Lower::Build.mat2(model, '다빈_가구_유리문 프레임', [62, 60, 58]) if kind == :frame || kind == :handle
        return Lower::Build.mat2(model, '다빈_가구_유리문 프레임 (안쪽 턱)', [44, 43, 42]) if kind == :frame2
        if kind == :pane
          m = Lower::Build.mat2(model, '다빈_가구_유리 (브론즈)', [158, 138, 118])
          m.alpha = 0.35 if m.respond_to?(:alpha=) && m.alpha > 0.99
          return m
        end
        return Lower::Build.mat2(model, '다빈_가구_라인조명', [255, 244, 214]) if kind == :led
        if kind == :glass
          m = Lower::Build.mat2(model, '다빈_가구_유리 선반', [205, 228, 232])
          m.alpha = 0.45 if m.respond_to?(:alpha=) && m.alpha > 0.99
          return m
        end
        return Lower::Build.mat2(model, '다빈_가구_레일 (안쪽)', [222, 224, 227]) if kind == :rail2
        Lower::Build.mat2(model, '다빈_가구_레일 Steel', [196, 198, 202])
      end

      # 코너 콘센트 (2구): 구석에 세로로 선 세모기둥. 벽에 닿는 두 모서리는 6mm 접혀 있고, 비스듬한 면에 둥글게 파인 꽂는 자리 2개 (핀 구멍 2 + 접지 쇠)
      def self.outlet(ents, model, q)
        s = 62.0; c = 6.0; hh = 190.0; r = 19.5; dep = 13.0
        sx = q[:right] ? -1.0 : 1.0
        g = ents.add_group
        e = g.entities
        wm = Lower::Build.mat2(model, '다빈_코너 콘센트', [246, 246, 244]); im = Lower::Build.mat2(model, '다빈_코너 콘센트 안쪽', [226, 227, 228])
        dm = Lower::Build.mat2(model, '다빈_코너 콘센트 구멍', [52, 54, 58]); mm2 = Lower::Build.mat2(model, '다빈_코너 콘센트 접지 쇠', [188, 190, 194])
        p3 = lambda { |x, d, z| Geom::Point3d.new((q[:x] + x) * MM, -(q[:d] + d) * MM, (q[:z] + z) * MM) }
        paint = lambda { |fc, m| (fc.material = m; fc.back_material = m) if fc }
        sec = [[0.0, 0.0], [sx * s, 0.0], [sx * s, c], [sx * c, s], [0.0, s]]                 # 단면 (구석 → 뒷벽 따라 → 접힌 모서리 → 비스듬한 면 → 옆벽)
        [0.0, hh].each { |z| paint.call(e.add_face(sec.map { |x, d| p3.call(x, d, z) }), wm) }
        [[1, 2], [3, 4]].each { |i, j| paint.call(e.add_face(p3.call(*sec[i], 0.0), p3.call(*sec[j], 0.0), p3.call(*sec[j], hh), p3.call(*sec[i], hh)), wm) }
        # 비스듬한 면의 좌표: u = 면을 따라 가로, n = 방 쪽
        b1 = sec[2]; c1 = sec[3]
        len = Math.sqrt((c1[0] - b1[0])**2 + (c1[1] - b1[1])**2)
        u = [(c1[0] - b1[0]) / len, (c1[1] - b1[1]) / len]
        n = [u[1], -u[0]]
        mid = [(b1[0] + c1[0]) / 2.0, (b1[1] + c1[1]) / 2.0]
        n = [-n[0], -n[1]] if n[0] * mid[0] + n[1] * mid[1] < 0
        fp = lambda { |a, z, k| p3.call(mid[0] + u[0] * a + n[0] * k, mid[1] + u[1] * a + n[1] * k, z) }      # a = 가로, z = 높이, k = 면에서 나온 거리(안쪽은 -)
        seg = 24
        zcs = [52.0, 138.0]
        hl = len / 2
        # 비스듬한 면: 구멍을 나중에 뚫지 않고, 처음부터 둥근 자리를 비운 조각들로 만든다 (스케치업에서 구멍이 안 뚫리는 일이 없게)
        cuts = [0.0] + zcs.flat_map { |zc| [zc - r, zc + r] } + [hh]
        cuts.each_slice(2) { |z0, z1| paint.call(e.add_face(fp.call(-hl, z0, 0.0), fp.call(hl, z0, 0.0), fp.call(hl, z1, 0.0), fp.call(-hl, z1, 0.0)), wm) }
        zcs.each do |zc|
          ring = (0...seg).map { |i| t = Math::PI * 2 * i / seg; [r * Math.cos(t), zc + r * Math.sin(t)] }
          left = [[-hl, zc - r]] + (6..18).to_a.reverse.map { |i| ring[i] } + [[-hl, zc + r]]
          right = [[hl, zc + r]] + [6, 5, 4, 3, 2, 1, 0, 23, 22, 21, 20, 19, 18].map { |i| ring[i] } + [[hl, zc - r]]
          [left, right].each { |pl| paint.call(e.add_face(pl.map { |a, z| fp.call(a, z, 0.0) }), wm) }
          seg.times { |i| j = (i + 1) % seg; paint.call(e.add_face(fp.call(*ring[i], 0.0), fp.call(*ring[j], 0.0), fp.call(*ring[j], -dep), fp.call(*ring[i], -dep)), im) }
          paint.call(e.add_face(ring.map { |a, z| fp.call(a, z, -dep) }), im)
          # 꽂는 자리 둘레의 얇은 테 (면에서 0.8 도드라짐)
          r2 = r + 3.2
          out = (0...seg).map { |i| t = Math::PI * 2 * i / seg; [r2 * Math.cos(t), zc + r2 * Math.sin(t)] }
          seg.times { |i| j = (i + 1) % seg; paint.call(e.add_face(fp.call(*ring[i], 0.8), fp.call(*ring[j], 0.8), fp.call(*out[j], 0.8), fp.call(*out[i], 0.8)), im) }
          [-9.5, 9.5].each do |px|                                                                              # 핀 구멍 2개
            paint.call(e.add_face((0...10).map { |i| t = Math::PI * 2 * i / 10; fp.call(px + 2.6 * Math.cos(t), zc + 2.6 * Math.sin(t), -dep + 0.4) }), dm)
          end
          [-1, 1].each do |sg|                                                                                  # 접지 쇠 (위·아래)
            z0 = zc + sg * (r - 5.5); paint.call(e.add_face(fp.call(-3.0, z0 - 1.6, -dep + 0.4), fp.call(3.0, z0 - 1.6, -dep + 0.4), fp.call(3.0, z0 + 1.6, -dep + 0.4), fp.call(-3.0, z0 + 1.6, -dep + 0.4)), mm2)
          end
        end
        # 위아래 마개 선 (면에서 살짝 띄운 가는 띠)
        [9.0, hh - 9.0].each { |z| paint.call(e.add_face(fp.call(-len / 2, z - 0.4, 0.3), fp.call(len / 2, z - 0.4, 0.3), fp.call(len / 2, z + 0.4, 0.3), fp.call(-len / 2, z + 0.4, 0.3)), im) }
        e.grep(Sketchup::Edge).each { |ed| fs = ed.faces; ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < 0.45 }
        g.name = '코너 콘센트 (2구)'
        g
      rescue StandardError => er
        DabinFurniture.log("코너 콘센트 오류: #{er.class}: #{er.message}")
        nil
      end

      # 쿠스코 ZC-C90 3구 빌트인콘센트 (제품 사진·치수 기준: 211 × 59, 알루미늄 판 3T, 덮개까지 11).
      # 보이는 부분만: 모서리 둥근 얇은 판 + 왼쪽 빈 자리(로고 자리, 글자는 안 넣음) + 모서리 둥근 네모 덮개 3개 + 덮개 가운데 점자 돌기
      def self.plate(ents, model, q)
        g = ents.add_group
        e = g.entities
        pm = Lower::Build.mat2(model, '다빈_쿠스코 ZC-C90 판 (브라운)', [152, 120, 100]); cm = Lower::Build.mat2(model, '다빈_쿠스코 ZC-C90 덮개 (브라운)', [138, 108, 90])
        dm = Lower::Build.mat2(model, '다빈_쿠스코 ZC-C90 틈 (브라운)', [84, 66, 56])
        p3 = lambda { |x, k, z| Geom::Point3d.new((q[:x] + x) * MM, -(q[:d] + k) * MM, (q[:z] + z) * MM) }
        paint = lambda { |fc, m| (fc.material = m; fc.back_material = m) if fc }
        rr = lambda do |x0, z0, x1, z1, r|
          pts = []
          [[x1 - r, z0 + r, -90], [x1 - r, z1 - r, 0], [x0 + r, z1 - r, 90], [x0 + r, z0 + r, 180]].each do |cx, cz, a0|
            0.upto(4) { |i| an = (a0 + 22.5 * i) * Math::PI / 180.0; pts << [cx + r * Math.cos(an), cz + r * Math.sin(an)] }
          end
          pts
        end
        slab = lambda do |pts, k0, k1, m|
          paint.call(e.add_face(pts.map { |x, z| p3.call(x, k1, z) }), m)
          pts.each_with_index { |a, i| b = pts[(i + 1) % pts.size]; paint.call(e.add_face(p3.call(a[0], k0, a[1]), p3.call(b[0], k0, b[1]), p3.call(b[0], k1, b[1]), p3.call(a[0], k1, a[1])), m) }
        end
        slab.call(rr.call(0.0, 0.0, 211.0, 59.0, 4.0), 0.0, 3.0, pm)
        3.times do |i|
          x0 = 40.0 + 57.0 * i
          slab.call(rr.call(x0, 1.0, x0 + 57.0, 58.0, 5.0), 3.0, 4.2, dm)               # 덮개 밑 그림자 틈
          slab.call(rr.call(x0 + 1.0, 2.0, x0 + 56.0, 57.0, 5.0), 4.2, 10.2, cm)         # 덮개 몸
          slab.call(rr.call(x0 + 2.2, 3.2, x0 + 54.8, 55.8, 4.2), 10.2, 11.0, cm)        # 덮개 윗면 (가장자리 한 단 접힘)
          cx = x0 + 28.5
          [[-6.0, 1.6], [-3.0, 1.6], [0.0, 1.6], [3.0, -1.6], [6.0, 1.6], [0.0, -1.6], [-6.0, -1.6]].each do |dx, dz|   # 점자 돌기
            paint.call(e.add_face((0...8).map { |j| t = Math::PI * 2 * j / 8; p3.call(cx + dx + 0.8 * Math.cos(t), 11.25, 29.5 + dz + 0.8 * Math.sin(t)) }), pm)
          end
        end
        e.grep(Sketchup::Edge).each { |ed| fs = ed.faces; ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < 0.45 }
        g.name = '쿠스코 ZC-C90 3구 빌트인콘센트 (브라운)'
        g
      rescue StandardError => er
        DabinFurniture.log("콘센트 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 앞에서 본 모양(pts = [[x, z], ...])을 깊이 d0~d1 로 뽑은 부재 (45도로 맞댄 프레임처럼 네모가 아닌 것)
      def self.prism(ents, name, m, pts, d0, d1)
        g = ents.add_group
        f = g.entities.add_face(pts.map { |x, z| Geom::Point3d.new(x * MM, -d0 * MM, z * MM) })
        dist = (d1 - d0) * MM
        f.pushpull(f.normal.y < 0 ? dist : -dist)
        g.entities.grep(Sketchup::Face).each { |fc| fc.material = m }
        g.name = name
        g
      rescue StandardError => er
        DabinFurniture.log("프레임 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 위에서 본 단면(pts = [[x, d], ...])을 높이 z0~z1 로 뽑은 부재 (손잡이 프로파일). 둥근 부분의 세로 선은 부드럽게 숨긴다
      def self.prof(ents, name, m, pts, z0, z1)
        g = ents.add_group
        f = g.entities.add_face(pts.map { |x, d| Geom::Point3d.new(x * MM, -d * MM, z0 * MM) })
        f.reverse! if f.normal.z < 0
        f.pushpull((z1 - z0) * MM)
        g.entities.grep(Sketchup::Edge).each do |ed|
          next unless ed.faces.size == 2 && ed.line[1].parallel?(Z_AXIS)
          next unless ed.faces[0].normal.angle_between(ed.faces[1].normal) < 0.7
          ed.soft = true; ed.smooth = true
        end
        g.material = m
        g.name = name
        g
      rescue StandardError => er
        DabinFurniture.log("손잡이 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 경첩 · 레일 달기 (상부장의 경첩 · 하부장의 언더레일을 그대로 쓴다) → 문 열기 버튼으로 문 · 서랍 · 밥솥 선반이 열린다
      def self.hardware(model, g, res)
        ub = defined?(DabinFurniture::Upper::Build) ? DabinFurniture::Upper::Build : nil
        ub.hinges(model, g, res[:hinges]) if ub && ub.respond_to?(:hinges) && res[:hinges] && !res[:hinges].empty?
        rl = defined?(DabinFurniture::Lower::Build::Rail) ? DabinFurniture::Lower::Build::Rail : nil
        return unless rl && res[:door_df]
        rl.drawers(model, g, res[:drawers], res[:door_df]) if res[:drawers] && !res[:drawers].empty? && rl.respond_to?(:drawers)
        (res[:slides] || []).each do |q|
          fr = g.entities.grep(Sketchup::Group).find { |x| x.name == q[:front] }
          next unless fr
          ms = q[:mates].dup
          ms.concat(rl.pair(model, g, q[:rail], res[:door_df])) if q[:rail] && rl.respond_to?(:pair)
          fr.set_attribute(DICT, 'sl', { 'd' => q[:d].to_f, 'm' => ms }.to_json)
          fr.set_attribute(DICT, 'open', 0.0)
        end
      rescue StandardError => er
        DabinFurniture.log("키큰장 경첩 · 레일 넣기 오류: #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}")
      end

      def self.build(model, plan, h, dd, o, sn)
        res = Tall.calc(o, sn, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        # 우드 판들은 '우드 칸' 한 묶음에 모은다 (판마다 색을 넣지 않고 묶음에만 우드 색) → 가구 안에서 그 묶음을 한 번 칠하면 우드가 다 바뀐다
        wg = nil
        res[:parts].each do |part|
          if part[1] == :wood
            wg ||= g.entities.add_group
            DabinFurniture::Builder.box(wg.entities, part, nil)
          else
            DabinFurniture::Builder.box(g.entities, part, %i[door ep mould chan fill kick open].include?(part[1]) ? nil : mat(model, part[1]))   # 겉면(문·EP·몰딩·좌대)은 색 없이 → 가구를 한 번 칠하면 칠해진다. 속(통·뒷판·선반)과 목대는 정해 둔 제 색
          end
        end
        wg.name = '우드 칸 (우드)' if wg          # 우드 칸도 색 없이: 가구 안에서 이 묶음을 한 번 칠하면 우드만 따로 칠해진다
        g.material = nil          # 가구 묶음에도 기본 색을 넣지 않는다
        (res[:polys] || []).each { |nm, kind, pts, d0, d1| prism(g.entities, nm, mat(model, kind), pts, d0, d1) }
        (res[:profs] || []).each { |nm, kind, pts, z0, z1| prof(g.entities, nm, mat(model, kind), pts, z0, z1) }
        res[:outlets].each { |q| outlet(g.entities, model, q) }
        (res[:plates] || []).each { |q| plate(g.entities, model, q) }
        hardware(model, g, res)
        tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
        g.transformation = DabinFurniture.et.inverse * tr
        Lower::Build.robot(model, tr, res[:robo][:xc], res[:robo][:front], o[:robo]) if res[:robo]
        g.name = "#{{ 'bar' => '홈바장', 'glass' => '유리장' }[o[:kind]] || '기능장 (밥솥 · 전자레인지)'} #{plan[:w].round}×#{h.round}"
        g.set_attribute(DICT, 'kind', 'tall')
        DabinFurniture.snap(g, 'tall', plan[:w], h, dd)
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        res
      end
    end

    # 박스를 고르기 전에 설정창만 보여 줄 때 쓰는 예시 (가로 600 × 높이 2300 × 깊이 700)
    class Ghost
      def plan; { w: 600.0 }; end
      def size; [600.0, 2300.0, 700.0]; end
      def sense; {}; end
      def result; Tall.calc(Tall.opts, {}, 600.0, 2300.0, 700.0); end
      def ghost?; true; end
      def changed; Panel.push(self); end
      def step(by)
        cur = (result[:info][:doors] || [1])[0]
        Sketchup.write_default(DICT, 'tall_dn', [[cur + by, 1].max, 12].min)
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
        @sense = Tall.sense(Sketchup.active_model, plan, @box[:d])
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
        Sketchup.status_text = "키큰장: #{sense[:tall] ? '옆의 키큰장에 맞췄습니다. ' : (sense[:side] ? '옆의 냉장고장에 맞췄습니다. ' : '')}← → = 문 짝수 | Enter = 만들기 | Esc = 취소"
      end

      def plan; @box[:plan]; end
      def size; [plan[:w], @box[:h], @box[:d]]; end
      def sense; @sense || {}; end
      def result; Tall.calc(Tall.opts, sense, plan[:w], @box[:h], @box[:d]); end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def onReturn(_view); commit; end

      # ← → : 문 짝수를 하나씩 줄이고 늘린다 (설정창에서도 같은 키)
      def step(by)
        cur = (result[:info][:doors] || [1])[0]
        n = [[cur + by, 1].max, 12].min
        Sketchup.write_default(DICT, 'tall_dn', n)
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
        return if @made                            # 이미 만든 도구(만들기가 여러 번 눌리거나 Enter 가 겹쳐 들어올 때)는 다시 만들지 않는다 — 가구가 겹쳐 생기지 않게
        model = Sketchup.active_model
        res = result
        return UI.messagebox("만들 수 없습니다.\n#{res[:error]}") if res[:error]
        model.start_operation('박스를 기능장으로', true)
        begin
          if @box[:split]                                          # ㄱ자·ㄷ자 덩어리: 클릭할 때는 나누지 않고, 만들 때 비로소 이 다리만 떼어 낸다 (되돌리기 한 번에 덩어리로 돌아간다)
            nbx = DabinFurniture::BoxTool.new.split_box(model, @box, false)
            raise 'ㄱ자 박스에서 이 다리를 떼어 내지 못했습니다.' unless nbx
            @box = nbx
            @sense = Tall.sense(model, plan, @box[:d])
          end
          if defined?(Closet) && Closet.respond_to?(:open_sets)     # 근처의 키큰장 세트는 다리별로 잠깐 풀어 놓고 만든다 (끝에 다시 합친다)
            had = @box[:sset] || !Closet.sets_near(model, plan, @box[:h], @box[:d], @box[:ents], 'tall').empty?
            @box = Closet.open_sets(model, @box, 'tall')
            @sense = Tall.sense(model, plan, @box[:d]) if had        # 풀어 놓은 옆 장의 선을 따르게 다시 읽는다
          end
          Build.build(model, plan, @box[:h], @box[:d], Tall.opts, sense)
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          Closet.wrap_legs(model, 'tall') if defined?(Closet) && Closet.respond_to?(:wrap_legs)      # ㄱ자·ㄴ자·ㄷ자로 만나는 키큰장들은 한 묶음으로
          model.commit_operation
          @made = true
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("박스→기능장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("기능장으로 바꾸지 못했습니다.\n#{e.message}")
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

      # 미리보기: 문(파랑) · 목찬넬(짙은 회색) · EP(보라) · 좌대(주황) · 밥솥·전자레인지 칸(초록 글씨)
      def draw(view)
        res = result
        return if res[:error]
        styles = { frame: [[30, 30, 34, 170], [20, 20, 24]], door: [[40, 110, 230, 80], [30, 90, 200]], ep: [[120, 90, 200, 90], [100, 70, 180]], kick: [[240, 120, 20, 110], [220, 100, 10]], chan: [[40, 44, 50, 150], [30, 34, 40]] }
        view.line_stipple = ''
        res[:parts].each do |_n, kind, x0, x1, _d0, d1, z0, z1|
          st = styles[kind]
          next unless st
          fr = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map { |x, z| world(x, d1, z) }
          view.drawing_color = Sketchup::Color.new(*st[0]); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(*st[1]); view.draw(GL_LINE_LOOP, fr)
        end
        inf = res[:info]
        (inf[:gdoors] || []).each do |ga, gb, z0, z1, hx, hz|
          fr = [[ga, z0], [gb, z0], [gb, z1], [ga, z1]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(150, 130, 110, 60); view.draw(GL_POLYGON, fr)
          view.line_width = 4; view.drawing_color = Sketchup::Color.new(30, 30, 34); view.draw(GL_LINE_LOOP, fr)
          view.line_width = 5; view.draw(GL_LINES, [world(hx, inf[:df] + 15.0, z0), world(hx, inf[:df] + 15.0, z1)])
        end
        green = Sketchup::Color.new(20, 140, 70)
        [[inf[:rice], '밥솥 (레일 선반)'], [inf[:micro], '전자레인지'], [inf[:bar], '홈바'], [inf[:glass], '유리장']].each do |zz, name|
          next unless zz
          fa, fb = inf[:fit] || [0.0, plan[:w]]                      # 장이 박스보다 좁게 설 때(로봇청소기 스테이션 폭에 맞춤)는 그 범위에 그린다
          fr = [[fa + 18.0, zz[0]], [fb - 18.0, zz[0]], [fb - 18.0, zz[1]], [fa + 18.0, zz[1]]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = green; view.line_width = 2; view.draw(GL_LINE_LOOP, fr)
          sc = view.screen_coords(world((fa + fb) / 2.0, inf[:df], (zz[0] + zz[1]) / 2.0))
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 40, sc.y - 8, 0), name, color: green, size: 12, bold: true)
          rescue StandardError
            view.draw_text(Geom::Point3d.new(sc.x - 40, sc.y - 8, 0), name)
          end
        end
      rescue StandardError => e
        DabinFurniture.log("기능장 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    module Panel
      def self.close
        DabinFurniture::Hub.keep(@dlg)
        DabinFurniture::Hub.shut(@dlg)
      rescue StandardError
        nil
      end

      def self.state(tool)
        o = Tall.opts
        res = tool.result
        w, h, d = tool.size
        robos = defined?(::DabinAppliance::Robo) ? ::DabinAppliance::Robo::LIST.map { |f| { id: f[:id], name: "#{f[:brand]} #{f[:name]}" } } : []
        { w: w.round(1), h: h.round(1), d: d.round(1), ghost: tool.ghost?, dn: o[:dn], kind: o[:kind], bside: o[:bside], bin: o[:bin], shelves: o[:shelves], mould: o[:mould], low: o[:low], ep_l: res[:info][:ep_l] ? true : false, ep_r: res[:info][:ep_r] ? true : false,
          robo: !o[:robo_put] ? 'none' : (o[:robo] ? o[:robo][:id] : 'none'), robos: robos, info: res[:info],
          parts: res[:parts].map { |q| [q[1].to_s] + q[2, 6].map { |n| n.round(1) } }, notes: DabinFurniture::Hub.door_notes(res[:parts]) + res[:notes], error: res[:error] }
      end

      def self.push(tool)
        return unless @dlg && @dlg.visible?
        @dlg.execute_script("setState(#{state(tool).to_json})")
      rescue StandardError => e
        DabinFurniture.log("기능장 설정창 오류: #{e.class}: #{e.message}")
      end

      def self.html(tool)
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.wrap{display:flex;gap:12px;padding:10px 12px 0}
.pic{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:6px}
.side{flex:1}
.box{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px;margin-bottom:10px}
.box h4{margin:0 0 8px;font-size:12px;color:#5d6877}
.chips{display:flex;gap:6px;flex-wrap:wrap}
#kind button{padding:8px 16px;font-size:14px}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
select{padding:5px 6px;border:1px solid #cfd6e0;border-radius:6px;font-family:inherit;max-width:100%;margin-top:8px}
label{display:inline-flex;align-items:center;gap:5px;margin-right:12px}
#notes{font-size:12.5px;line-height:1.6;color:#4a5564}
#notes .err{color:#d03a2e;font-weight:bold}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:8px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
#{DabinFurniture::Hub.tabs_html('tall')}
<div class="head"><span id="ttl" style="font-size:15px;font-weight:bold;color:#1f2733;margin:0"></span><span id="size"></span></div>
<div class="chips" id="kind" style="padding:10px 12px 0"></div>
<div class="wrap">
  <div class="pic"><svg id="pic" width="300" height="470" viewBox="0 0 300 470"></svg></div>
  <div class="side">
    <div class="box" id="lowbox"><h4>아래 칸</h4><div class="chips" id="low"></div><select id="robo" style="display:none"></select></div>
    <div class="box"><h4>문 짝수</h4><div class="chips" style="align-items:center"><button onclick="sketchup.step(-1)" title="문 한 짝 빼기 (← 키)">−</button><b id="dn" style="min-width:150px;text-align:center;font-size:14px"></b><button onclick="sketchup.step(1)" title="문 한 짝 추가 (→ 키)">+</button><button id="dauto" onclick="sketchup.auto()" title="가로에 맞춰 자동으로 채우기">자동</button></div></div>
    <div class="box" id="bsbox"><h4>홈바 칸 안쪽 (뒷판에서 310 나옴)</h4><div class="chips" id="bin"></div><h4 style="margin-top:8px">홈바 칸 옆 트임</h4><div class="chips" id="bside"></div></div>
    <div class="box"><h4>몰딩</h4><div class="chips" id="mould"></div></div>
    <div class="box"><h4>옆 마감 (냉장고장 쪽은 알아서 뺍니다)</h4><label><input type="checkbox" id="ep_l"> 왼쪽 EP</label><label><input type="checkbox" id="ep_r"> 오른쪽 EP</label></div>
    <div class="box"><h4>알아서 맞춘 것</h4><div id="notes"></div></div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.change(JSON.stringify({reset:1}))" style="margin-right:auto" title="문 짝수·선반·아래 칸을 처음 상태로 되돌립니다 (종류·몰딩·EP 는 그대로)">초기화</button><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="mk()">만들기</button></div>
<script>
var LOWS=#{LOWS.to_json},S=null;
function el(i){return document.getElementById(i);}
function send(x){var v={low:S.low,robo:el('robo').value||S.robo};if(x)for(var k in x)v[k]=x[k];sketchup.change(JSON.stringify(v));}
function pic(){var o='',W=S.w,H=S.h,k=Math.min(240/W,400/H),x0=(300-W*k)/2,by=436;
  o+='<rect x="0" y="0" width="300" height="470" rx="8" fill="#eceef2"/><rect x="0" y="'+by+'" width="300" height="34" fill="#d9d2c4"/>';
  var col={body:'#f8f8f5',ep:'#e1dfd8',kick:'#d0cec7',chan:'#9a9a9c',shelf:'#efefeb',rail:'#b4b7bb',mould:'#dcd9d0',door:'#ebe9e3',wood:'#b98f6b',frame:'#3e3c3a',open:'#f8f8f5'},ord=['body','open','wood','ep','kick','shelf','rail','chan','mould','door','frame'];
  ord.forEach(function(kind){(S.parts||[]).forEach(function(p){if(p[0]!=kind)return;if((kind=='body'||kind=='open')&&(p[2]-p[1])>60&&(p[6]-p[5])>60)return;
    o+='<rect x="'+(x0+p[1]*k)+'" y="'+(by-p[6]*k)+'" width="'+((p[2]-p[1])*k)+'" height="'+((p[6]-p[5])*k)+'" fill="'+col[kind]+'" stroke="#5d6877" stroke-width="0.8"/>';});});
  var f=S.info||{},FX=f.fit||[0,W],fa=FX[0],fw=FX[1]-FX[0],cx=x0+(fa+fw/2)*k;      // 장이 박스보다 좁게 설 때(로봇청소기 스테이션 폭에 맞춤)는 그 범위에 맞춰 그린다
  (S.parts||[]).forEach(function(p){if(p[0]!='pane')return;o+='<rect x="'+(x0+p[1]*k)+'" y="'+(by-p[6]*k)+'" width="'+((p[2]-p[1])*k)+'" height="'+((p[6]-p[5])*k)+'" fill="#c9b8a4" fill-opacity="0.45" stroke="#3e3c3a" stroke-width="0.6"/>';});
  (f.gdoors||[]).forEach(function(g){o+='<rect x="'+(x0+g[0]*k+1.5)+'" y="'+(by-g[3]*k+1.5)+'" width="'+((g[1]-g[0])*k-3)+'" height="'+((g[3]-g[2])*k-3)+'" fill="none" stroke="#3e3c3a" stroke-width="3"/><line x1="'+(x0+g[4]*k)+'" y1="'+(by-g[3]*k)+'" x2="'+(x0+g[4]*k)+'" y2="'+(by-g[2]*k)+'" stroke="#111" stroke-width="2.6"/>';});
  if(f.glass&&!(f.gdoors||[]).length){o+='<text x="'+cx+'" y="'+(by-(f.glass[0]+f.glass[1])/2*k+4)+'" font-size="12" font-weight="bold" fill="#fff" text-anchor="middle">유리문</text>';}
  [[f.rice,'밥솥 (레일 선반)'],[f.micro,'전자레인지'],[f.bar,'홈바']].forEach(function(q){if(!q[0])return;var y0=by-q[0][1]*k,y1=by-q[0][0]*k;
    var bar=q[1]=='홈바';o+='<rect x="'+(x0+(fa+20)*k)+'" y="'+y0+'" width="'+((fw-40)*k)+'" height="'+(y1-y0)+'" fill="'+(bar?'none':'#f7f7f4')+'" stroke="#17844f" stroke-width="1.2"/><text x="'+cx+'" y="'+((bar?y0+(y1-y0)*0.68:(y0+y1)/2)+4)+'" font-size="12" font-weight="bold" fill="'+(bar?'#fff':'#17844f')+'" text-anchor="middle">'+q[1]+'</text>';});
  if(f.flap){o+='<rect x="'+(x0+(fa+24)*k)+'" y="'+(by-f.flap[1]*k)+'" width="'+((fw-48)*k)+'" height="'+((f.flap[1]-f.flap[0])*k)+'" fill="#a37a58" stroke="#5d4630" stroke-width="0.8"/>';o+='<text x="'+cx+'" y="'+(by-(f.flap[0]+f.flap[1])/2*k+4)+'" font-size="11.5" font-weight="bold" fill="#fff" text-anchor="middle">플랩장 ▲</text>';}
  (S.parts||[]).forEach(function(p){if(p[0]!='shelf'&&p[0]!='rail'&&p[0]!='rail2')return;if(p[6]-p[5]>70)return;if(!f.rice||p[5]<f.rice[0]||p[6]>f.rice[1])return;o+='<rect x="'+(x0+p[1]*k)+'" y="'+(by-p[6]*k)+'" width="'+((p[2]-p[1])*k)+'" height="'+((p[6]-p[5])*k)+'" fill="#d7d9dc" stroke="#5d6877" stroke-width="0.6"/>';});
  if(f.open_h){o+='<rect x="'+(x0+(fa+20)*k)+'" y="'+(by-f.open_h*k)+'" width="'+((fw-40)*k)+'" height="'+(f.open_h*k)+'" fill="#3a3d44"/><text x="'+cx+'" y="'+(by-f.open_h*k/2+4)+'" font-size="10" fill="#fff" text-anchor="middle">로봇청소기</text>';}
  if(f.zs){o+='<text x="'+(x0+W*k+6)+'" y="'+(by-f.zs*k+4)+'" font-size="10.5" fill="#4a5564">찬넬 '+Math.round(f.zs)+'</text>';}
  if(f.zl){o+='<text x="'+(x0+W*k+6)+'" y="'+(by-f.zl*k+4)+'" font-size="10.5" fill="#4a5564">'+Math.round(f.zl)+'</text>';}
  o+='<text x="150" y="'+(by+20)+'" font-size="12" font-weight="bold" fill="#4a5564" text-anchor="middle">'+Math.round(W)+' × '+Math.round(H)+'</text>';
  (S.parts||[]).forEach(function(p){if(p[0]!='door'||p[2]-p[1]<80||p[6]-p[5]<60)return;o+='<text x="'+(x0+(p[1]+p[2])/2*k)+'" y="'+(by-(p[5]+p[6])/2*k+(p[6]-p[5]>400?-14:4))+'" font-size="10.5" font-weight="bold" fill="#1857c2" text-anchor="middle" style="pointer-events:none">'+Math.round(p[2]-p[1])+'</text>';});
  if(S.error){o+='<rect x="20" y="150" width="260" height="92" rx="8" fill="#fff" stroke="#c0392b" stroke-width="1.5"/><text x="150" y="186" font-size="14" font-weight="bold" fill="#c0392b" text-anchor="middle">이 박스로는 만들 수 없습니다</text><text x="150" y="212" font-size="12" fill="#c0392b" text-anchor="middle">이유는 아래 빨간 글을 봐 주세요</text>';}
  el('pic').innerHTML=o;}
function setState(s){S=s;
  el('size').textContent=s.ghost?'예시 크기 — 박스 앞면을 클릭하면 그 자리에 만듭니다':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);
  var h='';for(var k in LOWS){h+='<button data-k="'+k+'" class="'+(k==s.low?'on':'')+'">'+LOWS[k]+'</button>';}el('low').innerHTML=h;
  Array.prototype.forEach.call(el('low').children,function(b){b.onclick=function(){S.low=b.getAttribute('data-k');send();};});
  el('lowbox').style.display=s.kind=='glass'?'none':'';
  var dd=(s.info||{}).doors;el('dn').textContent=dd?dd[0]+'짝 · 한 짝 폭 '+dd[1]:'-';el('dauto').className=s.dn?'':'on';
  el('ttl').textContent='주방 키큰장 · '+({bar:'홈바장',glass:'유리장'}[s.kind]||'기능장 (밥솥 + 전자레인지)');
  var kh='';[['func','기능장 (밥솥 · 전자레인지)'],['bar','홈바장'],['glass','유리장']].forEach(function(q){kh+='<button data-k="'+q[0]+'" class="'+(q[0]==s.kind?'on':'')+'">'+q[1]+'</button>';});el('kind').innerHTML=kh;
  Array.prototype.forEach.call(el('kind').children,function(b){b.onclick=function(){send({kind:b.getAttribute('data-k')});};});
  var mh='';[['in','속몰딩'],['none','무몰딩']].forEach(function(q){mh+='<button data-k="'+q[0]+'" class="'+(q[0]==s.mould?'on':'')+'">'+q[1]+'</button>';});el('mould').innerHTML=mh;
  Array.prototype.forEach.call(el('mould').children,function(b){b.onclick=function(){send({mould:b.getAttribute('data-k')});};});
  el('bsbox').style.display=s.kind=='bar'?'':'none';
  var bh='';[['none','막힘 (기본)'],['l','왼쪽 트임'],['r','오른쪽 트임']].forEach(function(q){bh+='<button data-k="'+q[0]+'" class="'+(q[0]==s.bside?'on':'')+'">'+q[1]+'</button>';});el('bside').innerHTML=bh;
  Array.prototype.forEach.call(el('bside').children,function(b){b.onclick=function(){send({bside:b.getAttribute('data-k')});};});
  var ih='';[['flap','플랩장'],['shelf','선반']].forEach(function(q){ih+='<button data-k="'+q[0]+'" class="'+(q[0]==s.bin?'on':'')+'">'+q[1]+'</button>';});el('bin').innerHTML=ih;
  Array.prototype.forEach.call(el('bin').children,function(b){b.onclick=function(){send({bin:b.getAttribute('data-k')});};});
  el('robo').style.display=(s.low=='robo'&&s.robos.length)?'':'none';
  el('robo').innerHTML=s.robos.map(function(d){return '<option value="'+d.id+'"'+(d.id==s.robo?' selected':'')+'>'+d.name+'</option>';}).join('')+'<option value="none"'+(s.robo=='none'?' selected':'')+'>넣지 않음 (자리만)</option>';
  el('ep_l').checked=s.ep_l;el('ep_r').checked=s.ep_r;
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});el('notes').innerHTML=n;
  pic();}
el('robo').onchange=function(){send();};
var SENT=false;function mk(){if(SENT)return;SENT=true;sketchup.apply();setTimeout(function(){SENT=false;},1500);}
document.addEventListener('keydown',function(e){if(e.target.tagName=='INPUT'||e.target.tagName=='SELECT')return;if(e.key=='ArrowLeft'){sketchup.step(-1);e.preventDefault();}if(e.key=='ArrowRight'){sketchup.step(1);e.preventDefault();}if(e.key=='Enter'){e.preventDefault();if(!e.repeat)mk();}});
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
        if v['reset'].to_i == 1                                     # 초기화: 문 짝수 자동 · 선반 1단 · 아래 칸 기본. 종류(기능장·홈바장·유리장)·몰딩·EP 는 그대로
          Sketchup.write_default(DICT, 'tall_dn', 0); Sketchup.write_default(DICT, 'tall_shelves', 1); Sketchup.write_default(DICT, 'tall_low', 'door')
          return
        end
        Sketchup.write_default(DICT, 'tall_low', v['low'].to_s) if LOWS.key?(v['low'].to_s)
        Sketchup.write_default(DICT, 'tall_mould', v['mould'].to_s) if %w[in none].include?(v['mould'].to_s)
        Sketchup.write_default(DICT, 'tall_kind', v['kind'].to_s) if %w[func bar glass].include?(v['kind'].to_s)
        Sketchup.write_default(DICT, 'tall_bar_side', v['bside'].to_s) if %w[none l r].include?(v['bside'].to_s)
        Sketchup.write_default(DICT, 'tall_bar_in', v['bin'].to_s) if %w[flap shelf].include?(v['bin'].to_s)
        Sketchup.write_default(DICT, 'tall_shelves', v['shelves'].to_i) if v.key?('shelves') && (0..3).cover?(v['shelves'].to_i)
        %w[ep_l ep_r].each { |k| Sketchup.write_default(DICT, "tall_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
        rbv = v['robo'].to_s
        Sketchup.write_default(DICT, 'lower_robo', rbv) if rbv == 'none' || (defined?(::DabinAppliance::Robo) && ::DabinAppliance::Robo::LIST.any? { |f| f[:id] == rbv })
      end

      def self.show(tool)
        close
        # 박스를 새로 고를 때마다 EP 는 다시 알아서 정한다 (냉장고장 쪽은 빼고)
        unless tool.ghost? || (tool.instance_variable_get(:@box) || {})[:edit]      # (만들어 둔 키큰장을 고칠 때는 그때 설정 그대로)
          Sketchup.write_default(DICT, 'tall_ep_l', 'auto'); Sketchup.write_default(DICT, 'tall_ep_r', 'auto')
          Sketchup.write_default(DICT, 'tall_dn', 0)          # 문 짝수도 박스 가로에 맞춰 다시 자동으로
        end
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구', preferences_key: 'DabinFurnitureTall2', width: 720, height: 790, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('change') do |_ctx, json|
          store(json)
          tool.changed
        end
        dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }      # 설정창에서 스페이스를 눌러도 선택 도구로 간다
        dlg.add_action_callback('step') { |_ctx, by| tool.step(by.to_i) }
        dlg.add_action_callback('auto') do |_ctx|
          Sketchup.write_default(DICT, 'tall_dn', 0)
          tool.changed
        end
        dlg.add_action_callback('apply') { |_ctx| tool.commit }
        dlg.add_action_callback('cancel') { |_ctx| tool.cancel }
        dlg.set_html(html(tool))
        dlg.set_on_closed { tool.closed }
        DabinFurniture::Hub.present(dlg)
      end
    end
  end

  # ================= 탭 (상부장 · 하부장 · 주방 키큰장): 가구 버튼을 누르면 설정창이 바로 뜬다 =================
  # 옆 마감 EP 의 자리 (모든 가구 공통): 문 앞 = EP 가 문 면까지 나와 정면에서 보인다 / 문 뒤 = EP 가 문 뒤에서 끝나고 문이 EP 앞날을 덮는다
  # 만든 가구를 다시 클릭해서 고치기: 만들 때의 설정(탭 · 크기 · 설정값)을 가구에 적어 두고, 클릭하면 그대로 불러온다
  remove_const(:SNAP) if const_defined?(:SNAP)      # 파일을 다시 읽을 때 새 목록(신발장 등)이 꼭 들어가게 한다
  SNAP = { 'closet' => %w[closet_mods closet_handle closet_mould closet_half closet_hpos closet_n closet_ep_l closet_ep_r ep_side round_l round_r round_rad],
           'shoe' => %w[shoe_mods closet_handle shoe_mould shoe_half shoe_hpos shoe_n shoe_ep_l shoe_ep_r shoe_float shoe_fh shoe_lf shoe_lo shoe_oz shoe_oh shoe_ch shoe_sn ep_side round_l round_r round_rad],
           'vanity' => %w[vanity_mod closet_handle vanity_mould vanity_ep_l vanity_ep_r ep_side round_l round_r round_rad],
           'tall' => %w[tall_dn tall_kind tall_bar_side tall_bar_in tall_shelves tall_mould tall_low tall_ep_l tall_ep_r ep_side round_l round_r round_rad],
           'upper' => %w[up_mods up_n up_half up_mould up_ep_l up_ep_r up_hood_auto up_hood_kind up_handle ep_side round_l round_r round_rad] }.freeze

  def self.snap(g, tab, w, h, d)
    pf = {}
    (SNAP[tab] || []).each { |k| v = Sketchup.read_default(DICT, k, nil); pf[k] = v unless v.nil? }
    pf['round_l'] = round?(:l) ? 1 : 0; pf['round_r'] = round?(:r) ? 1 : 0; pf['round_rad'] = round_r      # 끝 라운드는 한 번도 안 건드렸어도 지금 값을 꼭 적어 둔다
    g.set_attribute(DICT, 'tab', tab)
    g.set_attribute(DICT, 'dim', [w.to_f, h.to_f, d.to_f])
    g.set_attribute(DICT, 'prefs', pf.to_json)
  rescue StandardError => e
    log("설정 적어 두기 오류: #{e.class}: #{e.message}")
  end

  def self.read_snap(g)
    tab = g.get_attribute(DICT, 'tab').to_s
    dim = g.get_attribute(DICT, 'dim')
    return nil unless g.is_a?(Sketchup::Group) && SNAP.key?(tab) && dim.is_a?(Array) && dim.size == 3
    pf = JSON.parse(g.get_attribute(DICT, 'prefs').to_s)
    return nil unless pf.is_a?(Hash)
    tr = et * g.transformation
    right = Geom::Vector3d.new(tr.xaxis.x, tr.xaxis.y, 0); out = Geom::Vector3d.new(-tr.yaxis.x, -tr.yaxis.y, 0)
    return nil if right.length.to_f < 1.0e-9 || out.length.to_f < 1.0e-9
    right.normalize!; out.normalize!
    st = begin
      JSON.parse(g.get_attribute(DICT, 'steps').to_s)
    rescue StandardError
      nil
    end
    { ents: [g], plan: { origin: tr.origin, right: right, out: out, w: dim[0].to_f }, h: dim[1].to_f, d: dim[2].to_f, edit: true, tab: tab, prefs: pf, steps: st }
  rescue StandardError => e
    log("만든 가구 읽기 오류: #{e.class}: #{e.message}")
    nil
  end

  def self.load_snap(box)
    box[:prefs].each { |k, v| Sketchup.write_default(DICT, k, v) if SNAP[box[:tab]].include?(k) }
    %w[round_l round_r].each { |k| Sketchup.write_default(DICT, k, 0) unless box[:prefs].key?(k) }      # 라운드 기능 전에 만든 가구는 라운드 없음
    if box[:tab] == 'closet' || box[:tab] == 'shoe'
      Sketchup.write_default(DICT, "#{box[:tab]}_empty", 0)
      Sketchup.write_default(DICT, "#{box[:tab]}_manual", 1)
    end
    Sketchup.write_default(DICT, 'hub_tab', box[:tab])
  end

  def self.ep_back?
    Sketchup.read_default(DICT, 'ep_side', 'front').to_s == 'back'
  end

  # ---------------------------------------------------------------
  # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝의 앞 바깥 모서리를 둥글게 마감한다
  # ---------------------------------------------------------------
  remove_const(:ROUND_RADS) if const_defined?(:ROUND_RADS)
  ROUND_RADS = [100.0, 150.0, 200.0, 300.0].freeze

  def self.round?(side)
    Sketchup.read_default(DICT, "round_#{side}", 0).to_i == 1
  end

  def self.round_r
    v = Sketchup.read_default(DICT, 'round_rad', 150).to_f
    ROUND_RADS.include?(v) ? v : 150.0
  end

  # [왼쪽 라운드?, 오른쪽 라운드?, 반지름]. 만들어 둔 가구를 다시 만들 때는 그 가구에 적힌 값(o), 아니면 지금 설정
  def self.rounds(o)
    [o.key?(:rnd_l) ? (o[:rnd_l] ? true : false) : round?(:l),
     o.key?(:rnd_r) ? (o[:rnd_r] ? true : false) : round?(:r),
     o[:rad].to_f > 0.0 ? o[:rad].to_f : round_r]
  end

  # 둥근 부재 표시: 부재(상자)의 9번째 칸에 넣는다. 계산·미리보기는 상자 그대로 쓰고, 만들 때만 그쪽 앞 모서리를 둥글게 한다
  def self.round_mark(side, r)
    { round: side, r: r.to_f }
  end

  # 가로가 모자라 못 만들 때 덧붙이는 안내 (끝 라운드가 켜져 있을 때만)
  def self.round_hint(on_l, on_r, rad)
    return '' unless on_l || on_r
    " 끝 라운드 R#{rad.round} 이 #{on_l && on_r ? '양쪽에서' : '한쪽에서'} #{rad.round} 씩 차지합니다 — 반지름을 줄이거나 라운드를 꺼 보세요."
  end

  def self.round_part?(part)
    part[8].is_a?(Hash) && part[8][:round] ? true : false
  end

  # 위에서 본 모양 [[x, d], ...]: 상자 x0~x1 · d0~d1 에서 side(:l / :r) 쪽 앞 모서리를 반지름 r 로 둥글린 것
  def self.round_pts(x0, x1, d0, d1, side, r, seg = 20)
    r = [r.to_f, x1 - x0, d1 - d0].min
    pts = []
    if side == :l
      pts << [x0, d0] << [x1, d0] << [x1, d1]
      (0..seg).each { |i| a = Math::PI / 2.0 * (1.0 + i.to_f / seg); pts << [x0 + r + r * Math.cos(a), d1 - r + r * Math.sin(a)] }
    else
      pts << [x1, d0]
      (0..seg).each { |i| a = Math::PI / 2.0 * i / seg; pts << [x1 - r + r * Math.cos(a), d1 - r + r * Math.sin(a)] }
      pts << [x0, d1] << [x0, d0]
    end
    pts.each_with_object([]) { |q, o| o << q if o.empty? || (o.last[0] - q[0]).abs > 1.0e-6 || (o.last[1] - q[1]).abs > 1.0e-6 }
  end

  # 둥근 부재를 만든다 (자기 묶음 하나). 둥근 면의 세로 선은 부드럽게 숨겨 한 면처럼 보이게 한다
  def self.round_box(ents, part, m)
    name, _kind, x0, x1, d0, d1, z0, z1, mk = part
    g = ents.add_group
    f = g.entities.add_face(round_pts(x0, x1, d0, d1, mk[:round], mk[:r]).map { |x, d| Geom::Point3d.new(x * MM, -d * MM, z0 * MM) })
    f.reverse! if f.normal.z < 0
    f.pushpull((z1 - z0) * MM)
    g.entities.grep(Sketchup::Edge).each do |ed|
      next unless ed.faces.size == 2 && ed.line[1].parallel?(Z_AXIS)
      next unless ed.faces[0].normal.angle_between(ed.faces[1].normal) < 0.7
      ed.soft = true; ed.smooth = true
    end
    g.material = m
    g.name = name
    g
  rescue StandardError => er
    log("둥근 부재 만들기 오류(#{name}): #{er.class}: #{er.message}")
    g.erase! if g && g.valid?
    nil
  end

  module Hub
    remove_const(:TABS) if const_defined?(:TABS) && !(TABS.size == 7 && TABS[4][0] == 'shoe')
    remove_const(:TABS) if const_defined?(:TABS)      # 탭이 늘면(아일랜드) 다시 읽을 때 새 목록이 들어가게
    TABS = [%w[upper 상부장], %w[lower 하부장], %w[island 아일랜드], %w[plan 도안], ['tall', '주방 키큰장'], %w[closet 붙박이장], %w[shoe 신발장], %w[vanity 화장대], %w[door 도어]].freeze

    class << self
      attr_accessor :box, :live
    end

    # 가구 도구가 켜질 때·꺼질 때 부른다. 다른 가구 도구로 넘어가는 중이 아니라 선택 도구 등으로 나간 것이면(스페이스),
    # 설정창이 꺼진 채로 두지 않고 지금 탭의 설정창을 같은 자리에 다시 띄워 둔다. 닫는 것은 창의 X 로만 한다.
    # 되돌리기(Ctrl+Z)를 하면 스케치업이 가구 도구를 꺼 버려서, 설정창은 떠 있는데 박스가 안 골라지는 일이 있다.
    # 되돌리기 직전까지 가구 도구가 켜져 있었고 설정창이 떠 있으면, 박스 고르기 도구를 다시 켠다
    class UndoWatch < Sketchup::ModelObserver
      def onTransactionUndo(_model); DabinFurniture::Hub.after_undo; end
      def onTransactionRedo(_model); DabinFurniture::Hub.after_undo; end
    end

    # 가구 설정창이 떠 있으면, 선택 도구로 만든 가구를 클릭하기만 해도 (만들기를 누르지 않아도) 그 가구의 설정을 불러와 고친다
    class PickWatch < Sketchup::SelectionObserver
      def onSelectionBulkChange(sel); DabinFurniture::Hub.picked(sel); end
      def onSelectionAdded(sel, _e = nil); DabinFurniture::Hub.picked(sel); end
    end

    # 새 박스를 처음 인식했을 때: 앞에 만든 가구의 구성을 이어 쓰지 않고, 모든 탭을 기본 구성(가로에 맞춰 자동)으로 채운다.
    #   각 탭의 '초기화' 버튼과 같은 범위다 — 통 수 자동 · 반통 없음 · 통(칸) 안쪽 구성 기본. 손잡이·몰딩·EP·띄움·걸레받이 같은 설정은 그대로 둔다.
    #   만들어 둔 가구를 클릭해서 고칠 때는 부르지 않는다 (그때는 그 가구의 설정을 불러온다)
    def self.fresh!
      w = lambda { |k, v| Sketchup.write_default(DICT, k, v) }
      %w[closet shoe].each do |pk|
        w.call("#{pk}_mods", '[]'); w.call("#{pk}_n", 0); w.call("#{pk}_half", 'none')
        w.call("#{pk}_hpos", -1); w.call("#{pk}_manual", 0); w.call("#{pk}_empty", 0)
      end
      w.call('shoe_sn', 0)
      w.call('vanity_mod', '{}')
      w.call('tall_dn', 0); w.call('tall_shelves', 1); w.call('tall_low', 'door')
      w.call('up_mods', '[]'); w.call('up_n', 0); w.call('up_half', 'none'); w.call('up_hood_auto', 1)
      w.call('lower_mods', '[]'); w.call('isl_mods', '[]'); w.call('lower_rmods', '[]'); w.call('isl_rmods', '[]')
    rescue StandardError => e
      DabinFurniture.log("새 박스 기본 구성 오류: #{e.class}: #{e.message}")
    end

    def self.picked(sel)
      return                                               # 쓰지 않는다: 인식은 가구 버튼이나 '가구 인식' 버튼을 누른 뒤에만 한다 (그냥 클릭으로는 아무 일도 없게)
      return unless live.nil? && sel && sel.size == 1
      g = sel.first
      return unless g.is_a?(Sketchup::Group) && g.get_attribute(DICT, 'kind')
      UI.start_timer(0, false) do
        begin
          m = Sketchup.active_model
          if live.nil? && ghost_up? && g.valid? && m.selection.size == 1 && m.selection.first.equal?(g)
            box = g.get_attribute(DICT, 'tab') ? DabinFurniture.read_snap(g) : (g.get_attribute(DICT, 'kind') == 'lower' ? Lower.read_made(m, g) : nil)
            if box
              if box[:tab]
                DabinFurniture.load_snap(box)
              else
                Lower.load_cfg(box[:cfg])
                Sketchup.write_default(DICT, 'hub_tab', 'lower')
              end
              m.selection.clear
              self.box = nil
              m.select_tool(BoxTool.new(box))
            end
          end
        rescue StandardError => e
          DabinFurniture.log("만든 가구 클릭해서 고치기 오류: #{e.class}: #{e.message}")
        end
      end
    end

    def self.after_undo
      UI.start_timer(0.2, false) do
        begin
          if live.nil? && @left_at && Time.now - @left_at < 3.0 && ghost_up?
            Sketchup.active_model.select_tool(BoxTool.new)
          end
        rescue StandardError => e
          DabinFurniture.log("되돌린 뒤 가구 도구 다시 켜기 오류: #{e.class}: #{e.message}")
        end
      end
    end

    def self.watch_undo
      m = Sketchup.active_model
      return if m.nil? || (@undo_model.equal?(m) && @undo_obs && @pick_obs)
      begin
        @undo_model.remove_observer(@undo_obs) if @undo_model && @undo_obs && @undo_model.valid?
        @undo_model.selection.remove_observer(@pick_obs) if @undo_model && @pick_obs && @undo_model.valid?
      rescue StandardError
        nil
      end
      @undo_obs = UndoWatch.new                                # 변수에 잡아 둔다 (안 잡아 두면 루비가 치워 버린다)
      @undo_model = m
      m.add_observer(@undo_obs)
      @pick_obs = PickWatch.new
      m.selection.add_observer(@pick_obs)
    rescue StandardError => e
      DabinFurniture.log("되돌리기 지켜보기 오류: #{e.class}: #{e.message}")
    end

    def self.enter(tool)
      watch_undo
      self.live = tool
      @ghost = nil unless tool.is_a?(BoxTool)      # 박스를 고른 가구 도구는 자기 설정창을 띄운다
    end

    def self.leave(tool)
      @left_at = Time.now if live.equal?(tool)
      self.box = nil if live.equal?(tool) && !tool.is_a?(BoxTool)      # 가구 도구에서 나가면(스페이스 등) 고쳐 보던 박스·가구는 잊는다 — 나중에 탭을 눌렀을 때 옛것에 다시 붙지 않게
      self.live = nil if live.equal?(tool)
      up = begin
        @shared && @shared.visible? ? true : false      # 가구 창을 X 로 닫아 둔 상태면, 스페이스로 나갈 때 다시 띄우지 않는다
      rescue StandardError
        false
      end
      UI.start_timer(0, false) do
        if live.nil? && up
          idle
          Sketchup.focus if Sketchup.respond_to?(:focus)      # 다시 뜬 설정창이 키보드를 가져가지 않게 스케치업으로 돌려준다
        end
      end
    rescue StandardError
      nil
    end

    # 문짝 하나하나의 치수 (가로 × 세로, 두께는 문 두께). 설정창 안내 글 맨 위에 보여 준다. parts = [[이름, 종류, x0, x1, d0, d1, z0, z1], ...]
    def self.door_notes(parts)
      doors = (parts || []).select { |q| q[1] == :door }.sort_by { |q| [q[2].to_f.round, -q[7].to_f.round] }
      return [] if doors.empty?
      size = lambda { |q| "#{(q[3] - q[2]).round}×#{(q[7] - q[6]).round}" }
      thick = (doors[0][5] - doors[0][4]).round
      each = doors.map { |q| "#{q[0]} #{size.call(q)}" }.join(' · ')
      sum = doors.group_by { |q| size.call(q) }.map { |k, v| "#{k} #{v.size}짝" }.join(' · ')
      ["문짝 치수 (가로×세로 · 두께 #{thick}) — 모두 #{doors.size}짝: #{sum}", "문짝별: #{each}"]
    rescue StandardError
      []
    end

    # 박스 고르기부터 다시: 가구 버튼을 다시 누른 것과 같다 (설정창은 같은 자리에 그대로 뜬다)
    def self.again
      self.box = nil
      Sketchup.focus if Sketchup.respond_to?(:focus)
      Sketchup.active_model.select_tool(BoxTool.new)
      Sketchup.status_text = '가구: 가구로 바꿀 박스의 앞면을 클릭하세요.'
    rescue StandardError => e
      DabinFurniture.log("다시 고르기 오류: #{e.class}: #{e.message}")
    end

    # 설정창에 커서가 가 있을 때 스페이스를 누른 경우: 스케치업으로 돌아가 선택 도구로 바꾼다
    def self.space
      Sketchup.focus if Sketchup.respond_to?(:focus)
      Sketchup.active_model.select_tool(nil)
    rescue StandardError
      nil
    end

    def self.mode
      m = Sketchup.read_default(DICT, 'hub_tab', 'upper').to_s
      TABS.any? { |t| t[0] == m } ? m : 'upper'
    end

    # 도안은 탭이 아니다 (하부장·아일랜드 탭에서 박스 윗면을 누르면 열리는 화면) — 탭 줄에는 그리지 않고, 열어 준 탭을 켜진 것으로 보여 준다
    def self.plan_home
      m = Sketchup.read_default(DICT, 'plan_from', 'lower').to_s
      %w[lower island].include?(m) ? m : 'lower'
    end

    def self.tabs_html(cur)
      cur = plan_home if cur.to_s == 'plan'
      btn = TABS.reject { |k, _n| k == 'plan' }.map { |k, n| "<button class=\"#{k == cur ? 'on' : ''}\" onclick=\"sketchup.tab('#{k}')\">#{n}</button>" }.join
      eb = DabinFurniture.ep_back?
      # 끝 라운드 (모든 가구 공통): 왼쪽 · 오른쪽을 켜고 끄고, 반지름 칩은 누를 때마다 100 → 150 → 200 → 300 으로 바뀐다
      rl = DabinFurniture.round?(:l); rr = DabinFurniture.round?(:r); rv = DabinFurniture.round_r
      rnx = DabinFurniture::ROUND_RADS[(DabinFurniture::ROUND_RADS.index(rv).to_i + 1) % DabinFurniture::ROUND_RADS.size]
      rnd = "<span class=\"epside rndside\" title=\"EP 가 있는 끝의 앞 모서리를 둥글게 마감합니다 (모든 가구 공통)\">끝 라운드<i class=\"#{rl ? 'on' : ''}\" onclick=\"sketchup.tab('rnd:l')\">왼쪽</i><i class=\"#{rr ? 'on' : ''}\" onclick=\"sketchup.tab('rnd:r')\">오른쪽</i><i onclick=\"sketchup.tab('rad:#{rnx.round}')\" title=\"반지름 (누를 때마다 100 → 150 → 200 → 300)\">R#{rv.round}</i></span>"
      pick = cur == 'door' ? '' : "<div class=\"hubpick\"><button onclick=\"sketchup.tab('pick')\">가구 인식</button><span>누른 다음, 가구로 바꿀 박스나 고칠 가구를 클릭하세요</span>#{rnd}</div>"
      btn += "<span class=\"epside\">EP<i class=\"#{eb ? '' : 'on'}\" onclick=\"sketchup.tab('ep:front')\">문 앞</i><i class=\"#{eb ? 'on' : ''}\" onclick=\"sketchup.tab('ep:back')\">문 뒤</i></span>" unless cur == 'door'
      "<style>.epside{margin-left:auto;display:flex;align-items:center;gap:4px;font-size:12px;color:#4a5564;padding-bottom:6px}.epside i{font-style:normal;border:1px solid #b9c2d0;background:#fff;border-radius:12px;padding:3px 10px;cursor:pointer}.epside i.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}.hubpick{display:flex;align-items:center;gap:10px;padding:8px 12px;background:#fff;border-bottom:1px solid #dde2ea}.hubpick button{border:0;background:#1f64d6;color:#fff;font-weight:bold;border-radius:8px;padding:8px 18px;font-size:14px;font-family:inherit;cursor:pointer}.hubpick button:active{background:#174fae}.hubpick span{font-size:12px;color:#7a8494}.hubpick{flex-wrap:wrap}.hubpick .rndside{padding-bottom:0;color:#4a5564;white-space:nowrap}.hubtabs{display:flex;gap:4px;padding:8px 12px 0;background:#dfe4ec}.hubtabs button{border:0;background:#cdd4df;color:#4a5564;border-radius:9px 9px 0 0;padding:9px 9px;white-space:nowrap;font-size:13px;font-family:inherit;cursor:pointer}.hubtabs button.on{background:#fff;color:#1857c2;font-weight:bold}</style><div class=\"hubtabs\">#{btn}</div>#{pick}<script>document.addEventListener('keydown',function(e){if((e.key==' '||e.code=='Space')&&!/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)){e.preventDefault();e.stopPropagation();if(document.activeElement&&document.activeElement.blur){document.activeElement.blur();}sketchup.space();}},true);</script>"
    end

    # 창을 닫기 전에 자리를 기억해 두었다가, 다음 창(다른 탭)을 같은 자리에 연다
    def self.keep(dlg)
      @pos = dlg.get_position if dlg && dlg.visible? && dlg.respond_to?(:get_position)
    rescue StandardError
      nil
    end

    def self.place(dlg)
      x, y = @pos || [60, 120]
      dlg.set_position(x.to_i, y.to_i)
    rescue StandardError
      nil
    end

    # 가구 설정창은 탭이 달라도 창 하나를 같이 쓴다: 탭을 누르거나 박스를 고를 때 창을 닫았다 새로 띄우지 않고 내용만 바꾼다 (깜빡이지 않게).
    # 닫기는 잠깐 미뤄 두었다가, 그 사이에 다른 설정창이 뜨면 닫지 않고 그대로 이어 쓴다
    def self.dialog(opts)
      @shut_id = @shut_id.to_i + 1
      @pending = nil
      @owner = opts[:preferences_key].to_s                     # 지금 이 창에 어느 탭의 내용이 떠 있는가
      if @shared && @shared.visible?
        begin
          cw, ch = @shared.get_size
          @shared.set_size([cw, opts[:width].to_i].max, [ch, opts[:height].to_i].max) if cw < opts[:width].to_i || ch < opts[:height].to_i
        rescue StandardError
          nil
        end
        # 창을 이어 쓸 때: 앞 탭이 달아 둔 버튼 동작이 남아 새 탭에서 엉뚱하게 불리지 않게 모두 비운다 (새 탭이 곧 자기 것을 다시 단다)
        %w[apply auto cancel change doors flip hoodstep jslog kind pick plan space step tab zchange zone].each { |nm| @shared.add_action_callback(nm) { |*_a| nil } }
        return @shared
      end
      DabinFurniture.log("설정창: 새로 띄움 (#{@owner})")
      @shared = UI::HtmlDialog.new(opts.merge(dialog_title: '가구', preferences_key: 'DabinFurnitureOne'))
      # 버튼 동작은 이름마다 창에 딱 한 번만 단다. 같은 이름을 다시 달면 '지금 것'으로 바꿔 끼우기만 한다.
      #   (창을 이어 쓰면서 같은 이름을 달 때마다 동작이 하나씩 더 쌓여, 버튼 한 번에 여러 번 불렸다 → '통 추가' 한 번에 통이 둘씩 늘고, 만들기가 두세 번 불렸다)
      def @shared.add_action_callback(name, &blk)
        @dabin_cb ||= {}
        first = !@dabin_cb.key?(name)
        @dabin_cb[name] = blk
        return unless first
        super(name) do |*args|
          cb = @dabin_cb[name]
          cb.call(*args) if cb
        end
      end
      # 창이 뜨기 전에 모든 버튼 이름을 미리 달아 둔다: 창이 뜬 뒤에 처음 다는 이름은 버튼을 눌러도 불리지 않는다
      #   (기다리는 화면처럼 탭 버튼만 있는 화면으로 창이 처음 뜨면, 나중에 그 창에 들어오는 가구 설정의 버튼이 전부 먹지 않았다)
      %w[apply auto cancel change doors flip hoodstep jslog kind pick plan space step tab zchange zone].each { |nm| @shared.add_action_callback(nm) { |*_a| nil } }
      # 창의 X 를 누르면 가구를 완전히 끈다: 어느 탭이 '닫힘' 동작을 달든, 먼저 여기로 알려 오게 한다
      def @shared.set_on_closed(&blk)
        super() do
          DabinFurniture::Hub.x_closed
          blk.call if blk
        end
      end
      @shared.set_on_closed {}
      @shared
    end

    # 사용자가 창의 X 를 눌렀다: 가구 도구에서 나가 선택 도구로 가고, 그 바람에 창이 다시 뜨지 않게 잠깐 막는다
    def self.x_closed
      return if @self_close                       # 루비가 닫은 것(탭을 바꿀 때 등)은 X 가 아니다
      @x_at = Time.now
      UI.start_timer(0, false) do
        begin
          self.box = nil
          Sketchup.active_model.select_tool(nil)
        rescue StandardError
          nil
        end
      end
    rescue StandardError
      nil
    end

    def self.present(dlg)
      return if dlg.visible?
      return if @x_at && Time.now - @x_at < 1.0   # 방금 X 로 닫았다: 다시 띄우지 않는다
      place(dlg)
      dlg.show
    end

    def self.shut(dlg)
      return unless dlg && dlg.visible?
      @shut_id = @shut_id.to_i + 1
      id = @shut_id
      @pending = dlg
      UI.start_timer(0.2, false) do
        begin
          if @shut_id == id && @pending
            @pending = nil
            DabinFurniture.log('설정창: 닫음') if dlg.visible?
            if dlg.visible?
              @self_close = true
              begin
                dlg.close
              ensure
                @self_close = false
              end
            end
          end
        rescue StandardError
          nil
        end
      end
    end

    def self.adopt
      @shut_id = @shut_id.to_i + 1
      @pending = nil
    end

    def self.owner; @owner.to_s; end
    # 가구 창이 지금 떠 있는가 (닫히는 중인 것은 빼고)
    def self.window_up?
      @shared && @shared.visible? && !pending?(@shared) ? true : false
    rescue StandardError
      false
    end

    def self.front
      return unless window_up? && @shared.respond_to?(:bring_to_front)
      @shared.bring_to_front
      Sketchup.focus if Sketchup.respond_to?(:focus)      # 키보드는 스케치업에 그대로 둔다
    rescue StandardError
      nil
    end
    def self.pending?(dlg); !@pending.nil? && @pending.equal?(dlg); end

    def self.close_all
      Panel.close
      Lower::Panel.close
      Tall::Panel.close
      Closet::Panel.close if defined?(Closet::Panel)
      Door::Panel.close if defined?(Door::Panel)
      Upper::Panel.close if defined?(Upper::Panel)
      Plan::Panel.close if defined?(Plan::Panel)
    end

    # 박스를 고르기 전: 지금 탭의 설정창을 예시 크기로 보여 준다
    # 지금 탭의 예시 설정창(박스를 고르기 전 창)이 이미 떠 있는가
    def self.ghost_up?
      return true if mode == 'plan' && defined?(Plan::Panel) && Plan::Panel.resting? && window_up? && owner == Plan::Panel.key      # 도안: 스페이스로 나가도 나눠 둔 도안 창을 그대로 둔다
      return false unless @ghost == mode
      pan = { 'lower' => Lower::Panel, 'tall' => Tall::Panel, 'closet' => (defined?(Closet::Panel) ? Closet::Panel : nil), 'vanity' => (defined?(Closet::Panel) ? Closet::Panel : nil), 'shoe' => (defined?(Closet::Panel) ? Closet::Panel : nil), 'upper' => (defined?(Upper::Panel) ? Upper::Panel : nil),
              'door' => (defined?(Door::Panel) ? Door::Panel : nil) }[mode]
      return window_up? && owner == 'DabinFurnitureIdle' unless mode == 'door'      # 도어 말고는 '기다리는 화면' 하나를 같이 쓴다
      d = pan && pan.instance_variable_get(:@dlg)
      d && d.visible? && !pending?(d) ? true : false
    rescue StandardError
      false
    end

    def self.ghost=(m); @ghost = m; end

    # 박스를 고르기 전 · 가구 도구에서 나온 뒤의 화면: 예시 가구는 보여 주지 않고, 탭과 '가구 인식' 버튼, 안내 글만 둔다
    def self.idle_page
      m = mode
      dlg = dialog(dialog_title: '가구', preferences_key: 'DabinFurnitureIdle', width: 730, height: 260, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
      dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }
      nm = (TABS.find { |t| t[0] == m } || [m, '가구'])[1]
      dlg.set_html(<<-HTML)
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.msg{margin:18px 14px;background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:22px 20px;line-height:1.9;font-size:14px}
.msg b{color:#1857c2}.msg span{color:#7a8494;font-size:12.5px}
</style></head><body>
#{tabs_html(m)}
<div class="msg"><b>#{nm}</b> — 위의 <b>가구 인식</b>을 누른 다음, 가구로 바꿀 박스나 고칠 가구를 클릭하세요.<br><span>클릭하면 그 박스 크기에 맞춘 설정과 그림이 여기에 뜹니다.</span></div>
</body></html>
      HTML
      dlg.set_on_closed {}
      present(dlg)
      @ghost = m
    rescue StandardError => e
      DabinFurniture.log("기다리는 화면 오류: #{e.class}: #{e.message}")
    end

    def self.idle
      if ghost_up?                 # 같은 창이 이미 떠 있으면 닫았다 다시 띄우지 않는다 (스페이스를 누를 때 깜빡이지 않게)
        front if live.is_a?(BoxTool)      # 가구 버튼·가구 인식을 누른 것이면 떠 있던 창을 앞으로
        return
      end
      close_all
      @ghost = mode
      return idle_page unless mode == 'door'                      # 박스를 고르기 전에는 예시 화면을 보여 주지 않는다 (탭 · 가구 인식 버튼만)
      case mode
      when 'lower' then Lower::Panel.show(Lower::Ghost.new)
      when 'tall' then Tall::Panel.show(Tall::Ghost.new)
      when 'closet' then Closet::Panel.show(Closet::Ghost.new)
      when 'shoe' then Closet::Panel.show(Closet::SGhost.new)        # 신발장 탭
      when 'vanity' then Closet::Panel.show(Closet::VGhost.new)      # 화장대 탭 (붙박이장과 같은 창을 통 하나짜리로)
      when 'door' then Door::Panel.show(Door::PickTool.new(Door.kind))      # 설정창만 먼저 띄운다 (창을 만지면 넣기 도구가 켜진다)
      else defined?(Upper::Panel) ? Upper::Panel.show(Upper::Ghost.new) : Panel.show(nil)
      end
    rescue StandardError => e
      DabinFurniture.log("탭 설정창 오류: #{e.class}: #{e.message}")
    end

    # 탭을 바꾼다. 이미 박스를 골랐으면 그 박스를 새 탭의 가구로 다시 보여 준다
    def self.switch(tab)
      return again if tab.to_s == 'pick'                   # 탭 줄 아래의 '가구 인식' 버튼: 박스·만든 가구를 고르는 도구를 켠다
      if tab.to_s.start_with?('ep:')                       # 탭 줄의 'EP 문 앞 / 문 뒤' 버튼: 설정을 바꾸고 지금 탭을 다시 그린다
        Sketchup.write_default(DICT, 'ep_side', tab.to_s == 'ep:back' ? 'back' : 'front')
        tab = mode
        @ghost = nil
      end
      if tab.to_s =~ /\Arnd:([lr])\z/                      # 탭 줄의 '끝 라운드 왼쪽 / 오른쪽' 버튼: 누를 때마다 켜고 끈다
        Sketchup.write_default(DICT, "round_#{$1}", DabinFurniture.round?($1) ? 0 : 1)
        tab = mode
        @ghost = nil
      elsif tab.to_s =~ /\Arad:(\d+)\z/                    # 라운드 반지름
        Sketchup.write_default(DICT, 'round_rad', $1.to_f) if DabinFurniture::ROUND_RADS.include?($1.to_f)
        tab = mode
        @ghost = nil
      end
      return unless TABS.any? { |t| t[0] == tab.to_s }
      Sketchup.write_default(DICT, 'hub_tab', tab.to_s)
      b = box
      self.box = nil
      b = nil unless b && b[:ents].all?(&:valid?)
      Sketchup.active_model.select_tool(BoxTool.new(b))
    rescue StandardError => e
      DabinFurniture.log("탭 바꾸기 오류: #{e.class}: #{e.message}")
    end
  end
end
