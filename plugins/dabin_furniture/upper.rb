# frozen_string_literal: true
# 다빈 가구 - 상부장 탭 (붙박이장과 같은 통 방식으로 단순하게)
#   박스 앞면을 클릭하면 가로를 통(한 통 최대 900)으로 나누고, 통마다 선반 수와 후드만 정한다.
#   전체: 통 수 · 반통 · 위 몰딩 · 옆 EP.  문은 통 폭 600 넘으면 두 짝, 아니면 한 짝. 손잡이 없이 문이 통보다 20 내려와 그 밑을 잡고 연다
#   후드: 통마다 "없음 / 하츠 IB60S-HZ(D)" 를 고르면 그 통 밑에 후드가 들어간다 (밑판은 후드 자리만 따내고 나머지는 막는다 · 좌우 위치는 10 단위로 옮긴다)
#   부재 = [이름, 종류, x0, x1, d0, d1, z0, z1] (mm, x 왼→오, d 벽→앞, z 위로)

require 'json'

module DabinFurniture
  module Upper
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    T = 18.0; DT = 18.0; BUMP = 2.0; BACK = 9.0; GAP = 4.0; ET = 18.0
    DROP = 20.0        # 문이 통 밑으로 내려오는 길이 (손 거는 자리)
    MH = 60.0          # 위 몰딩 높이
    FIL = 18.0         # 코너 휠라 (ㄱ자·ㄷ자로 만나는 자리에서 문끼리 안 부딪히게 띄우는 막음판)
    HOOD_H = 320.0     # 후드 통에서 후드가 들어가는 아래 칸 높이
    # 침니 후드 (밖으로 보이는 후드): 통의 '후드' 값 2 · 3. 그 자리는 장을 만들지 않고 비우고, 양옆 장의 옆면은 EP 로 마감한다.
    #   후드 아랫면 = 문 아랫선, 연통 윗면 = 장 윗면(몰딩 포함) — 연통(위쪽)만 늘이고 줄인다. 소스는 dabin_furniture/hood (없으면 소스 보관함의 후드 탭)
    CHIM = { 2 => ['하츠 침니 화이트 600용 후드 KCH-60WH', 600.0], 3 => ['하츠 침니 화이트 900용 후드', 900.0] }.freeze unless defined?(CHIM)
    MOULDS = { 'none' => '무몰딩', 'in' => '속몰딩', 'surround' => '서라운딩' }.freeze
    HALVES = { 'none' => '없음', 'l' => '왼쪽 끝', 'r' => '오른쪽 끝' }.freeze

    def self.fix(m)
      m = {} unless m.is_a?(Hash)
      { 'sh' => [[(m['sh'] || 2).to_i, 0].max, 4].min, 'hood' => [[m['hood'].to_i, 0].max, 3].min, 'hx' => [[m['hx'].to_i, -1500].max, 1500].min }
    end

    def self.opts
      raw = begin
        JSON.parse(Sketchup.read_default(DICT, 'up_mods', '[]').to_s.tr("'", '"'))
      rescue StandardError
        []
      end
      raw = [] unless raw.is_a?(Array)
      ml = Sketchup.read_default(DICT, 'up_mould', 'in').to_s
      hv = Sketchup.read_default(DICT, 'up_half', 'none').to_s
      { n: [Sketchup.read_default(DICT, 'up_n', 0).to_i, 0].max, half: HALVES.key?(hv) ? hv : 'none', mods: raw.map { |m| fix(m) },
        mould: MOULDS.key?(ml) ? ml : 'in', hood_path: Sketchup.read_default(DICT, 'up_hood_path', '').to_s,
        ep_l: Sketchup.read_default(DICT, 'up_ep_l', '0').to_s == '1', ep_r: Sketchup.read_default(DICT, 'up_ep_r', '0').to_s == '1',
        hk: [[Sketchup.read_default(DICT, 'up_hood_kind', 1).to_i, 1].max, 3].min,      # 자동으로 넣을 후드 종류 (마지막에 고른 것): 1 하이드 · 2 침니 600 · 3 침니 900
        hauto: Sketchup.read_default(DICT, 'up_hood_auto', 1).to_i == 1 }      # 후드를 아래 인덕션에 자동으로 맞출지 (후드를 손으로 만지면 꺼진다 · 새 박스를 인식하면 다시 켜진다)
    end

    # 상부장 박스 아래에 있는 인덕션의 가운데 (박스 왼쪽 끝에서의 가로 거리 mm). 없으면 nil.
    #   하부장에 들어 있는 인덕션과 따로 넣은 인덕션(다빈 가전) 모두 찾는다. 박스 아래쪽에 걸친 묶음 안만 들여다본다 (모델 전체를 뒤지지 않는다)
    def self.sense_cook(model, plan, dd)
      et = DabinFurniture.et
      w = plan[:w].to_f
      zone = Geom::BoundingBox.new
      [[0.0, -300.0], [w, -300.0], [w, dd + 700.0], [0.0, dd + 700.0]].each do |x, d|
        q = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM)
        [-1500.0, 0.0].each { |z| zone.add(Geom::Point3d.new(q.x, q.y, q.z + z * MM)) }
      end
      best = nil
      walk = lambda do |ents, tr, depth|
        ents.each do |e|
          next unless (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.valid?
          t = tr * e.transformation
          if e.get_attribute('DabinAppliance', 'item').to_s == 'cooktop'
            v = e.definition.bounds.center.transform(t) - plan[:origin]
            x = (v % plan[:right]) / MM; d = (v % plan[:out]) / MM; z = v.z.to_f / MM
            best = [x, z] if x > 0.0 && x < w && z < 0.0 && z > -1500.0 && d > -300.0 && d < dd + 700.0 && (best.nil? || z > best[1])
            next
          end
          next if depth >= 4
          if depth.zero?                                         # 맨 위 묶음은 박스 아래쪽에 걸친 것만
            bb = Geom::BoundingBox.new
            b0 = e.definition.bounds
            (0..7).each { |i| bb.add(b0.corner(i).transform(t)) }
            next if bb.intersect(zone).empty?
          end
          walk.call(e.definition.entities, t, depth + 1)
        end
      end
      walk.call(model.active_entities, et, 0)
      best && best[0]
    rescue StandardError => e
      DabinFurniture.log("인덕션 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def self.count(o, span)
      hf = %w[l r].include?(o[:half].to_s) ? 0.5 : 0.0
      n = o[:n].to_i
      n = [(span / 900.0 - hf).ceil, 1].max if n < 1
      [[n, 1].max, [(span / 250.0 - hf).floor, 1].max].min
    end

    # 계산. 돌려주는 것: { parts:, hoods:, notes:, error:, info: }
    def self.calc(o, w, h, dd)
      out = { parts: [], hoods: [], cuts: [], hinges: [], notes: [], error: nil, info: {} }
      swings = []
      pt = out[:parts]
      cl = o[:cl]; cr = o[:cr]                                   # 코너 (sense 가 찾는다): { t: :butt, x: } = 옆 장 앞에서 시작 · { t: :blind, bw: } = 옆 장에 가려지는 멍장
      epl = o[:ep_l] && cl.nil?; epr = o[:ep_r] && cr.nil?
      # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝은 EP 자리에 폭 = 반지름인 둥근 기둥이 선다
      rndl, rndr, rad = DabinFurniture.rounds(o)
      rndl &&= epl; rndr &&= epr
      ewl = rndl ? rad : ET; ewr = rndr ? rad : ET
      x0 = epl ? ewl : 0.0; x1 = w - (epr ? ewr : 0.0)
      df = dd; dc = df - DT - BUMP
      # 코너 구조 (실제 싱크대처럼): 통끼리 바로 붙는다. 문 면에는 휠라 한 쪽씩만 붙어 안쪽 모서리에서 ㄱ자로 만난다.
      #   la/rb = 휠라가 시작하는 자리 · ca/cb = 끝 통의 옆판이 가는 자리 · 문은 x0..x1 에서 나눈다
      back = DT + BUMP                                           # 문 면에서 통 앞까지
      la = x0; rb = x1; ca = x0; cb = x1
      sa = 0.0; sb = w                                           # 이 장이 실제로 차지하는 범위 (옆 장이 코너를 찾을 때 쓴다)
      if cl
        if cl[:t] == :butt then sa = [cl[:x].to_f, 0.0].max; la = sa; ca = sa - back; x0 = sa + FIL     # 통은 옆 장 통 앞에 바로 붙고, 휠라는 옆 장 문 면에서 시작
        else la = cl[:bw].to_f - back; ca = 0.0; x0 = cl[:bw].to_f + FIL                               # 통은 벽까지, 휠라는 옆 장 통 앞에서 시작
        end
      end
      if cr
        if cr[:t] == :butt then sb = w - [cr[:x].to_f, 0.0].max; rb = sb; cb = sb + back; x1 = sb - FIL
        else rb = w - cr[:bw].to_f + back; cb = w; x1 = w - cr[:bw].to_f - FIL
        end
      end
      out[:span] = [sa, sb]
      if h < 300.0 then out[:error] = '박스가 낮습니다 (높이 300 이상).'
      elsif x1 - x0 < 250.0 then out[:error] = (cl || cr) ? '코너를 빼면 남는 가로가 250 보다 좁습니다.' : '박스가 좁습니다 (가로 250 이상).' + DabinFurniture.round_hint(rndl, rndr, rad)
      elsif dd < 200.0 then out[:error] = '박스가 얕습니다 (깊이 200 이상).'
      end
      return out if out[:error]
      ml = o[:mould]
      hb = ml == 'none' ? h : h - MH                              # 통 윗면 (몰딩이 있으면 몰딩 밑)
      dtop = { 'none' => h - 2.0, 'in' => h - 20.0, 'surround' => h - MH - GAP }[ml]
      epb = DabinFurniture.respond_to?(:ep_back?) && DabinFurniture.ep_back?      # EP 를 문 뒤에 두면 EP 는 문 뒤에서 끝나고, 문이 EP 앞날까지 덮는다
      epd = epb ? df - DT - 2.0 : df
      epm = epb ? 2.0 - ET : GAP
      epml = rndl ? GAP : epm; epmr = rndr ? GAP : epm           # 둥근 EP 는 늘 문 앞선까지 나온다 (문이 덮지 않는다)
      pt << (rndl ? ['EP(왼쪽) 라운드', :ep, 0.0, ewl, 0.0, df, 0.0, h, DabinFurniture.round_mark(:l, rad)] : ['EP(왼쪽)', :ep, 0.0, ET, 0.0, epd, 0.0, h]) if epl
      pt << (rndr ? ['EP(오른쪽) 라운드', :ep, w - ewr, w, 0.0, df, 0.0, h, DabinFurniture.round_mark(:r, rad)] : ['EP(오른쪽)', :ep, w - ET, w, 0.0, epd, 0.0, h]) if epr
      pt << ['속몰딩', :mould, la, rb, df - DT - 18.0, df - DT, h - MH, h] if ml == 'in'
      pt << ['서라운딩 몰딩', :mould, la, rb, df - DT, df, h - MH, h] if ml == 'surround'
      pt << ['윗면 막음', :body, la, rb, 0.0, (ml == 'in' ? df - DT - 18.0 : df - DT), h - T, h] if ml != 'none'   # 윗면 막음: 몰딩이 있어도 장 위가 비어 보이지 않게 맨 위를 판으로 덮는다 (모든 가구 윗면 통일)
      fills = []
      [[cl, '왼쪽', la, x0], [cr, '오른쪽', x1, rb]].each do |c, side, a, b|
        next unless c
        ftop = ml == 'surround' ? h - MH : h                                  # 휠라는 맨 위까지 (서라운딩이면 몰딩 밑에 딱 붙게) - 코너 위가 비지 않게
        pt << ["휠라(#{side})", :fill, a, b, df - DT, df, 0.0, ftop]          # 통 앞에 바로 붙는 막음판 (뒤에 빈 틈 없음)
        out[:notes] << (c[:t] == :butt ? "#{side} 끝: 코너 — 통은 옆 상부장 통에 바로 붙고, 문 쪽에 휠라 #{FIL.round} 이 들어갑니다." : "#{side} 끝: 코너장 — 통은 벽까지 가고 옆 상부장에 가려지는 #{c[:bw].round} 은 문이 없습니다. 문 쪽에 휠라 #{FIL.round}.")
        fills << [a, b, 0.0, ftop]
      end
      nf = count(o, x1 - x0)
      half = %w[l r].include?(o[:half].to_s) ? o[:half].to_s : nil
      unit = (x1 - x0) / (nf + (half ? 0.5 : 0.0))
      ws = Array.new(nf, unit)
      ws.unshift(unit / 2.0) if half == 'l'
      ws.push(unit / 2.0) if half == 'r'
      # 아래에 인덕션이 있으면 (자동일 때) 후드 통을 인덕션 가운데에 오게 놓고, 그 왼쪽·오른쪽 남은 자리를 나머지 통이 나눠 채운다.
      #   통을 똑같은 폭으로만 나누면 통 경계 때문에 후드가 인덕션 가운데로 못 간다 (통 안에서 후드가 움직일 수 있는 폭이 몇 cm 뿐이라서)
      ck = o[:cook] ? o[:cook].to_f : nil
      ck = nil unless ck && ck > x0 && ck < x1
      mwi = unit                                                   # 설정창이 '반통'을 가려내는 기준 폭
      grid = nil
      if ck && half.nil? && o[:n].to_i < 1
        # 통 수 '자동': 문짝 폭이 고르게 나오도록 계산한다. 후드 통(문 두 짝)을 인덕션 가운데에 놓고, 왼쪽·오른쪽 남은 자리를 그 문 폭에 가장 가까운 문 수로 나눈다.
        #   문 두 짝씩 한 통으로 묶고, 문이 한 짝 남으면 그 끝에 반통(문 한 짝)이 저절로 생긴다
        ga = ck - x0; gb = x1 - ck
        wt = (x1 - x0) / (2.0 * nf)                                 # 보통 문 폭 (통 수 자동일 때의 문 한 짝)
        best = nil
        nmax = [((x1 - x0) / 310.0).floor, 24].min
        (0..nmax).each do |dl|                                      # 후드 통 왼쪽의 문 수
          (0..nmax).each do |dr|                                    # 후드 통 오른쪽의 문 수
            next if (dl + dr + 2) * 310.0 > x1 - x0 + 1.0 || (dl + dr + 2) * 560.0 < x1 - x0 - 1.0
            # 후드 통의 문 폭 hh 를 정하면 왼쪽·오른쪽 문 폭이 정해진다. 세 폭이 가장 고른 hh 를 찾는다
            cands = [(ga + gb) / (dl + dr + 2.0)]
            cands << ga / (dl + 1.0) << gb / (dr + 1.0)
            cands << ga if dl.zero?
            cands << gb if dr.zero?
            cands.each do |hh|
              hh = [[hh, 320.0].max, 520.0].min
              next if hh > ga + 0.01 || hh > gb + 0.01
              next if dl.zero? && ga - hh > 1.0
              next if dr.zero? && gb - hh > 1.0
              wl = dl.positive? ? (ga - hh) / dl : hh; wr = dr.positive? ? (gb - hh) / dr : hh
              next if wl < 310.0 || wl > 560.0 || wr < 310.0 || wr > 560.0
              sp = [wl, hh, wr].max - [wl, hh, wr].min
              sc = sp + ((ga + gb) / (dl + dr + 2.0) - wt).abs * 0.25          # 문 폭이 고를수록, 그리고 보통 문 폭에 가까울수록 좋다
              best = [sc, dl, dr, hh, wl, wr] if best.nil? || sc < best[0] - 0.001
            end
          end
        end
        if best
          _sc, dl, dr, hh, wl, wr = best
          lw = (dl.odd? ? [wl] : []) + Array.new(dl / 2, wl * 2.0)
          rw = Array.new(dr / 2, wr * 2.0) + (dr.odd? ? [wr] : [])
          grid = lw + [hh * 2.0] + rw
        end
      end
      if grid
        ws = grid
        nf = ws.size
        mwi = ws.select { |v| v > 600.0 }.min || ws.min
      elsif ck && half.nil?
        hw = [[unit, 640.0].max, x1 - x0].min                       # 후드 통 폭 (후드 598 + 옆판)
        a = ck - hw / 2.0; b = ck + hw / 2.0
        (b += x0 - a; a = x0) if a < x0
        (a -= b - x1; b = x1) if b > x1
        a = [a, x0].max
        ll = a - x0; rr = x1 - b; rest = nf - 1
        nl = ll + rr > 1.0 ? (rest * ll / (ll + rr)).round : 0
        nl = [[nl, (ll >= 300.0 ? 1 : 0)].max, rest - (rr >= 300.0 ? 1 : 0)].min
        nl = [[nl, 0].max, rest].min
        nl = 0 if ll < 300.0
        nr = rr < 300.0 ? 0 : rest - nl
        a = x0 if nl.zero?                                          # 옆에 통이 못 들어가는 좁은 자리는 후드 통이 끝까지 차지한다 (후드는 통 안에서 인덕션 쪽으로 옮긴다)
        b = x1 if nr.zero?
        cw = Array.new(nl, nl.zero? ? 0.0 : (a - x0) / nl) + [b - a] + Array.new(nr, nr.zero? ? 0.0 : (x1 - b) / nr)
        if cw.size == nf                                            # 통 수는 정한 그대로일 때만 (못 맞추는 좁은 박스는 똑같은 폭으로 나누고, 후드만 통 안에서 인덕션 쪽으로 옮긴다)
          ws = cw
          mwi = ws.min
        end
      end
      # 침니 후드: 후드 폭(600·900)만큼 비우고, 그 왼쪽·오른쪽을 통이 나눠 채운다. 비운 자리 옆에 통이 있으면 그 사이에 EP 한 장씩
      chim = nil
      hk0 = [[o[:hk].to_i, 1].max, 3].min
      kc0 = ck ? (0...ws.size).find { |k| a = x0 + ws[0, k].sum; ck >= a && ck < a + ws[k] } : nil
      kq = kc0 ? (hk0 >= 2 ? kc0 : nil) : (0...ws.size).find { |k| (o[:mods][k] || {})['hood'].to_i >= 2 }
      if kq
        kind = kc0 ? hk0 : o[:mods][kq]['hood'].to_i
        hw = CHIM[kind][1]
        nn = ws.size
        ga0 = lambda do |nl, nr|                                    # 양쪽 통을 모두 같은 폭으로 놓았을 때 후드의 왼쪽 끝과 그 통 폭
          free = x1 - x0 - hw - (nl > 0 ? ET : 0.0) - (nr > 0 ? ET : 0.0)
          u = nl + nr > 0 ? free / (nl + nr) : 0.0
          [x0 + nl * u + (nl > 0 ? ET : 0.0), u]
        end
        if x1 - x0 < hw - 0.5
          out[:notes] << "침니 후드 #{hw.round} 이 들어갈 폭이 안 됩니다 (장 폭 #{(x1 - x0).round})."
        elsif kc0                                                  # 자동: 후드를 인덕션 가운데에
          ga = [[ck - hw / 2.0, x0].max, x1 - hw].min
          lr = ga - x0 - ET; rr = x1 - ga - hw - ET
          if lr < 250.0 then ga = x0; lr = 0.0; rr = x1 - ga - hw - ET end      # 옆에 통이 못 들어가는 좁은 자리는 두지 않는다 (후드를 그 끝에 붙인다)
          if rr < 250.0
            rr = 0.0
            if lr > 0.0 then ga = x1 - hw; lr = ga - x0 - ET; (ga = x0; lr = 0.0) if lr < 250.0 end
          end
          unit0 = [(x1 - x0) / nn, 300.0].max
          cnt = lambda do |reg, share|
            next 0 unless reg > 0.0
            c = o[:n].to_i < 1 ? (reg / unit0).round : share
            [[c, 1].max, [(reg / 250.0).floor, 1].max].min
          end
          rest = nn - 1
          nl = cnt.call(lr, lr + rr > 0.0 ? (rest * lr / (lr + rr)).round : 0)
          nr = cnt.call(rr, rest - nl)
          g0, = ga0.call(nl, nr)
          chim = { k: nl, kind: kind, hw: hw, ga: ga, nl: nl, nr: nr, lr: lr, rr: rr, hoff: ga - g0, hlim: 0.0, auto: true }
          if o[:n].to_i < 1                                         # 통 수 '자동': 문 폭이 고르게 — 문 두 짝씩 한 통, 한 짝 남으면 바깥 끝에 반통
            wt = (x1 - x0) / (2.0 * nn)
            split = lambda do |reg, outer_first|
              next [] unless reg > 0.0
              nd = [[(reg / wt).round, (reg / 560.0).ceil, 1].max, [(reg / 310.0).floor, 1].max].min
              dwid = reg / nd
              one = nd.odd? ? [dwid] : []
              outer_first ? one + Array.new(nd / 2, dwid * 2.0) : Array.new(nd / 2, dwid * 2.0) + one
            end
            chim[:lw] = split.call(lr, true); chim[:rw] = split.call(rr, false)
            chim[:nl] = chim[:lw].size; chim[:nr] = chim[:rw].size; chim[:k] = chim[:nl]
            chim[:hoff] = ga - ga0.call(chim[:nl], chim[:nr])[0]
          end
          off = (ck - (ga + hw / 2.0)).round
          out[:notes] << (off.abs <= 1 ? '후드를 아래 인덕션 가운데에 맞췄습니다.' : "후드를 인덕션 쪽으로 붙였지만 #{off.abs}mm 어긋납니다 (옆에 통이 들어갈 자리가 250 이 안 돼서).")
        else                                                       # 손으로: 그 통 자리(순서)에 놓고, '후드 위치'로 좌우로 옮긴다
          nl = kq; nr = nn - 1 - kq
          g0, u = ga0.call(nl, nr)
          if nl + nr > 0 && u < 250.0
            out[:notes] << "침니 후드 #{hw.round} 을 넣으면 나머지 통이 250 보다 좁아집니다 (#{u.round}). 통 수를 줄여 주세요."
          else
            hl = nl > 0 && nr > 0 ? nl * (u - 250.0) : 0.0; hr = nl > 0 && nr > 0 ? nr * (u - 250.0) : 0.0
            hoff = [[(o[:mods][kq] || {})['hx'].to_f, -hl].max, hr].min
            ga = g0 + hoff
            chim = { k: nl, kind: kind, hw: hw, ga: ga, nl: nl, nr: nr, lr: (nl > 0 ? ga - x0 - ET : 0.0), rr: (nr > 0 ? x1 - ga - hw - ET : 0.0), hoff: hoff, hlim: ([hl, hr].max / 10.0).floor * 10.0, auto: false }
          end
        end
        if chim
          chim[:gb] = chim[:ga] + hw
          chim[:el] = chim[:nl] > 0 ? ET : 0.0; chim[:er] = chim[:nr] > 0 ? ET : 0.0
          ws = (chim[:lw] || Array.new(chim[:nl], chim[:nl] > 0 ? chim[:lr] / chim[:nl] : 0.0)) + [chim[:el] + hw + chim[:er]] + (chim[:rw] || Array.new(chim[:nr], chim[:nr] > 0 ? chim[:rr] / chim[:nr] : 0.0))
          half = nil
          nf = ws.size
          mwi = (ws[0, chim[:k]] + ws[chim[:k] + 1..-1].to_a).min || hw
          left = x1 - x0 - ws.sum
          out[:notes] << "후드 옆에 #{left.round} 이 남습니다 (통이 들어가기에는 좁은 자리)." if left > 1.0
        end
      end
      n = ws.size
      mods = []; doors = []
      kc = ck && chim.nil? ? (0...n).find { |k| a = x0 + ws[0, k].sum; ck >= a && ck < a + ws[k] } : nil
      n.times do |k|
        m = o[:mods][k] || fix({})
        mw = ws[k]; xa = x0 + ws[0, k].sum; xb = xa + mw
        m = m.merge('hood' => (k == kc ? 1 : 0), 'hx' => (k == kc ? (ck - (xa + xb) / 2.0).round : 0)) if kc
        if chim
          m = m.merge('hood' => 0) if chim[:auto] || m['hood'].to_i >= 2          # 침니 후드는 한 대만. (자동일 때는 다른 통의 후드도 끈다)
          if k == chim[:k]
            ga = chim[:ga]; gb = chim[:gb]
            pt << ['후드 옆 EP(왼쪽)', :ep, ga - ET, ga, 0.0, epd, 0.0, h] if chim[:el] > 0.0
            pt << ['후드 옆 EP(오른쪽)', :ep, gb, gb + ET, 0.0, epd, 0.0, h] if chim[:er] > 0.0
            out[:hoods] << { chim: chim[:kind], name: CHIM[chim[:kind]][0], xc: (ga + gb) / 2.0, x: [ga, gb], z: 0.0, h: h }
            mods << { x: [xa, xb], hood: true, chim: chim[:kind], gap: [ga.round(1), gb.round(1)], hxc: ((ga + gb) / 2.0).round(1), hoff: chim[:hoff].round, hlim: chim[:hlim].round, ns: 0, dn: 0, dw: 0.0 }
            next
          end
        end
        qa = k.zero? && cl ? ca : xa; qb = k == n - 1 && cr ? cb : xb        # 코너에 닿는 끝 통은 통만 코너까지 길어진다 (문 폭은 그대로)
        ia = qa + T; ib = qb - T
        tag = "#{k + 1}통"
        hood = m['hood'] == 1
        zb = DROP                                                  # 통 밑면
        pt << ["#{tag} 옆판(왼쪽)", :body, qa, ia, 0.0, dc, zb, hb]
        pt << ["#{tag} 옆판(오른쪽)", :body, ib, qb, 0.0, dc, zb, hb]
        pt << ["#{tag} 윗판", :body, ia, ib, 0.0, dc, hb - T, hb]
        z0 = zb + T
        hxc = (xa + xb) / 2.0; hoff = 0.0; hlim = 0.0
        if hood && hb - zb > HOOD_H + 150.0
          pt << ["#{tag} 후드 위 판", :body, ia, ib, 0.0, dc, zb + HOOD_H, zb + HOOD_H + T]
          pt << ["#{tag} 뒷판", :back, ia, ib, 0.0, BACK, zb + HOOD_H + T, hb - T]
          z0 = zb + HOOD_H + T
          hlim = [(((xb - xa - 2 * T - 598.0) / 2.0 - 2.0) / 10.0).floor * 10.0, 0.0].max      # 프레임(598)이 통 안쪽을 벗어나지 않는 범위
          hoff = [[m['hx'].to_f, -hlim].max, hlim].min
          hxc += hoff
          dmid = (BACK + dc) / 2.0
          # 밑판: 후드 본체 자리만 따내고 나머지는 막는다 (프레임 테두리가 따낸 자리를 덮는다)
          ha = hxc - 285.0; hb2 = hxc + 285.0; cd0 = dmid - 135.0; cd1 = dmid + 131.0
          if ha > ia + 1.0 && hb2 < ib - 1.0 && cd0 > 1.0 && cd1 < dc - 1.0
            out[:cuts] << { name: "#{tag} 밑판 (후드 타공)", x: [ia, ib], d: [0.0, dc], z: [zb, zb + T], hole: [ha, hb2, cd0, cd1] }
          else
            ha = [ha, ia].max; hb2 = [hb2, ib].min; cd0 = [cd0, 0.0].max; cd1 = [cd1, dc].min
            pt << ["#{tag} 밑판(뒤)", :body, ia, ib, 0.0, cd0, zb, zb + T] if cd0 > 1.0
            pt << ["#{tag} 밑판(앞)", :body, ia, ib, cd1, dc, zb, zb + T] if dc - cd1 > 1.0
            pt << ["#{tag} 밑판(왼쪽)", :body, ia, ha, cd0, cd1, zb, zb + T] if ha - ia > 1.0
            pt << ["#{tag} 밑판(오른쪽)", :body, hb2, ib, cd0, cd1, zb, zb + T] if ib - hb2 > 1.0
          end
          out[:hoods] << { name: "#{tag} 후드", xc: hxc, x: [ia, ib], z: zb, h: HOOD_H }
          if k == kc
            off = (ck - hxc).round
            out[:notes] << (off.abs <= 1 ? "후드를 아래 인덕션 가운데에 맞췄습니다." : "후드를 인덕션 쪽으로 끝까지 옮겼지만 #{off.abs}mm 어긋납니다 (통 안에 후드가 다 들어가야 해서) — 통 수를 바꿔 보세요.")
          end
          out[:notes] << "#{tag}: 통 안쪽 폭 #{(ib - ia).round} 이 후드 폭 598 보다 좁습니다. 통 수를 줄여 주세요." if xb - xa - 2 * T < 598.0
        else
          hood = false
          pt << ["#{tag} 밑판", :body, ia, ib, 0.0, dc, zb, zb + T]
          pt << ["#{tag} 뒷판", :back, ia, ib, 0.0, BACK, zb + T, hb - T]
        end
        z1 = hb - T
        ns = [m['sh'], ((z1 - z0) / 150.0).floor - 1].min
        ns = 0 if ns < 0
        szs = (0...ns).map { |q| z0 + (z1 - z0) * (q + 1) / (ns + 1.0) }
        szs.each_with_index { |zz, q| pt << ["#{tag} 선반 #{q + 1}", :body, ia, ib, BACK, dc - 20.0, zz - T / 2.0, zz + T / 2.0] }
        mlf = k.zero? && epl ? epml : (k.zero? && cl ? GAP : (chim && k == chim[:k] + 1 ? epm : GAP / 2.0))      # 침니 후드 옆 통의 문은 후드 옆 EP 를 끝 EP 처럼 대한다
        mrt = k == n - 1 && epr ? epmr : (k == n - 1 && cr ? GAP : (chim && k == chim[:k] - 1 ? epm : GAP / 2.0))
        dn = mw > 600.0 ? 2 : 1
        dw = (mw - mlf - mrt - GAP * (dn - 1)) / dn
        dn.times do |q|
          a = xa + mlf + (dw + GAP) * q; b = a + dw
          pt << ["#{tag} 문 #{q + 1}", :door, a, b, df - DT, df, 0.0, dtop]
          doors << [a, b, 0.0, dtop]
          # 경첩 쪽: 두 짝이면 바깥쪽 옆판. 한 짝이면 오른쪽 끝 통만 오른쪽, 나머지는 왼쪽 옆판
          left = dn == 2 ? q.zero? : !(k == n - 1 && k > 0)
          swings << [a, b, 0.0, dtop, left]
          # 110° 까지 열리는 것은 경첩 쪽이 장의 트인 끝일 때뿐 (EP · 코너 · 옆 통이 있으면 90°: 20° 넘어가는 만큼 그것과 겹친다)
          free = left ? (k.zero? && !epl && !cl) : (k == n - 1 && !epr && !cr)
          # px · py = 문이 열릴 때 도는 세로축 (문 끝에서 7.5 · 문 뒷면에서 앞으로 10.5: 옆 문 · 몸통과 부딪히지 않는 자리)
          Upper.hinge_zs(z0, z1, dtop, szs).each { |hz| out[:hinges] << { x: (left ? ia : ib), sg: (left ? 1 : -1), z: hz, d: dc, mx: (left ? a + 14.0 : b - 14.0), door: "#{tag} 문 #{q + 1}", px: (left ? a + 7.5 : b - 7.5), py: df - DT + 10.5, mxa: (free ? 110.0 : 90.0) } }
        end
        mods << { x: [xa, xb], hood: hood, hxc: hxc.round(1), hoff: hoff.round, hlim: hlim.round, ns: ns, dn: dn, dw: dw.round(1) }
      end
      if chim                                                      # 몰딩·윗면 막음은 후드 자리에서 끊는다 (연통이 장 윗면까지 올라간다)
        a = chim[:ga] - chim[:el]; b = chim[:gb] + chim[:er]
        ['속몰딩', '서라운딩 몰딩', '윗면 막음'].each do |nm|
          i = pt.index { |q| q[0] == nm }
          next unless i
          q = pt.delete_at(i)
          pt << ["#{nm}(왼쪽)", q[1], q[2], a, *q[4, 4]] if a - q[2] > 1.0
          pt << ["#{nm}(오른쪽)", q[1], b, q[3], *q[4, 4]] if q[3] - b > 1.0
        end
        out[:notes] << "후드: #{CHIM[chim[:kind]][0]} — 폭 #{chim[:hw].round} 만큼 장을 비우고#{chim[:el] + chim[:er] > 0.0 ? ' 옆 장은 EP 로 마감합니다' : ''}. 후드 아랫면은 문 아랫선, 연통 윗면은 장 윗면에 맞춥니다."
      end
      out[:info] = { n: n, nf: nf, half: half, mw: mwi.round(1), mods: mods, doors: doors, swings: swings, fills: fills, df: df, hb: hb, chim: (chim ? { k: chim[:k], kind: chim[:kind], x: [chim[:ga], chim[:gb]] } : nil) }
      out[:notes] << (chim ? "통 #{nf - 1}개 + 후드 자리 #{chim[:hw].round}" : "온통 #{nf}개#{half ? " + 반통 1개 (#{half == 'l' ? '왼쪽' : '오른쪽'} 끝)" : ''} · 온통 폭 #{unit.round}") + " · 문 틈 #{GAP.round} · 문은 통보다 #{DROP.round} 내려옵니다 (손잡이 없음)."
      out[:notes] << "#{MOULDS[ml]}#{ml == 'in' ? ' (문 위로 20 보임)' : (ml == 'surround' ? ' (위 60, 문과 같은 면)' : '')}."
      unless out[:hoods].reject { |q| q[:chim] }.empty?
        out[:notes] << "후드: 하츠 IB60S-HZ(D) 하이드 빌트인 (598 × 285 × 145) #{out[:hoods].count { |q| !q[:chim] }}개 — 통 밑면에 맞춰 넣고, 밑판은 후드 자리만 따내고 나머지는 막습니다. 좌우 위치는 \"후드 위치\" 로 10 씩 옮깁니다."
      end
      out
    end

    # 코너 찾기: 직각으로 놓인 다른 상부장을 보고 왼쪽·오른쪽 끝이 코너인지 정한다.
    #   옆 장이 이 장의 끝을 가로막고 있으면(벽에서부터) → :butt (그 장 앞면에서 시작)
    #   옆 장이 이 장 앞면 끝에 붙어 있으면            → :blind (그만큼은 가려지는 멍장)
    def self.sense(model, plan, h, dd, skip = [], note = nil, skip_uid = nil)
      res = { l: nil, r: nil, nb: [] }
      w = plan[:w]
      at = lambda { |p| v = p - plan[:origin]; [(v % plan[:right]) / MM, (v % plan[:out]) / MM, v.z.to_f / MM] }
      et = DabinFurniture.et
      cands = []                                   # [묶음, 변환, 만든 상부장인가, xa, xb, h, d] — 맨 위의 상부장·박스 + 상부장 세트 안의 다리들
      model.active_entities.grep(Sketchup::Group).each do |g|
        next unless g.valid?
        if g.get_attribute(DICT, 'kind') == 'upperset' && defined?(Closet) && Closet.respond_to?(:shoe_legs_of)
          Closet.shoe_legs_of(g).each do |lg|
            next if skip_uid && lg['uid'] == skip_uid
            a = lg['attrs'].is_a?(Hash) ? lg['attrs'] : {}
            cands << [g, et * g.transformation * Geom::Transformation.new(lg['t']), false, a['xa'], a['xb'], a['h'], a['d']]
          end
          next
        end
        made = g.get_attribute(DICT, 'kind') == 'upper'
        next if skip.include?(g) || !(made || (g.get_attribute(DICT, 'leg') && g.get_attribute(DICT, 'kind').nil?))   # 만든 상부장, 또는 ㄱ자 박스에서 나눠 둔 아직 안 만든 다리
        cands << [g, et * g.transformation, made, g.get_attribute(DICT, 'xa'), g.get_attribute(DICT, 'xb'), g.get_attribute(DICT, 'h'), g.get_attribute(DICT, 'd')]
      end
      cands.each do |g, tw, made, xa, xb, hn, dn|
        dot = (tw.xaxis.normalize % plan[:right]).abs
        if dot > 0.2 || tw.zaxis.normalize.z < 0.9
          DabinFurniture.log("코너 찾기[#{note}]: #{g.name} 은 직각이 아님 (#{dot.round(2)})") if note
          next
        end
        pts = if xa && xb && hn && dn
                [xa, xb].flat_map { |x| [0.0, -dn.to_f].flat_map { |y| [0.0, hn.to_f].map { |z| Geom::Point3d.new(x.to_f * MM, y * MM, z * MM).transform(tw) } } }
              else
                bb = g.definition.bounds; (0..7).map { |i| bb.corner(i).transform(tw) }
              end
        q = pts.map { |p| at.call(p) }
        xs = q.map { |v| v[0] }.minmax; ds = q.map { |v| v[1] }.minmax; zs = q.map { |v| v[2] }.minmax
        DabinFurniture.log("코너 찾기[#{note}]: #{g.name} | 내 박스 w #{w.round} d #{dd.round} h #{h.round} | 옆 장 x #{xs.map(&:round).inspect} d #{ds.map(&:round).inspect} z #{zs.map(&:round).inspect} | 치수기록 #{xa ? '있음' : '없음'}") if note
        next if [zs[1], h].min - [zs[0], 0.0].max < 100.0
        [[:l, xs[0], xs[1]], [:r, w - xs[1], w - xs[0]]].each do |side, a, b|
          c = nil
          if ds[0] >= dd - 60.0 && ds[0] <= dd + 100.0 && a >= -400.0 && a <= 600.0 && b >= 150.0 && b - a >= 150.0 && b - a <= 900.0 && b < w - 250.0
            c = { t: :blind, bw: b.round(1) }
          elsif ds[0] <= 60.0 && ds[1] >= dd - 60.0 && b >= -100.0 && b <= 900.0 && b - a >= 150.0 && b < w - 250.0
            c = { t: :butt, x: [b, 0.0].max.round(1) }
          end
          next unless c
          res[side] ||= c
          res[:nb] << g unless !made || res[:nb].include?(g)
        end
      end
      DabinFurniture.log("코너 찾기[#{note}] 결과: 왼쪽 #{res[:l].inspect} · 오른쪽 #{res[:r].inspect} · 옆 장 #{res[:nb].size}개") if note
      res
    rescue StandardError => er
      DabinFurniture.log("상부장 코너 찾기 오류: #{er.class}: #{er.message}")
      { l: nil, r: nil, nb: [] }
    end

    # 경첩 높이: 통 안쪽 위아래에서 90. 문이 길면 사이에 고르게 더 단다 (900 까지 2개 · 1600 까지 3개 · 2000 까지 4개 · 그 위 5개).
    # 선반과 겹치면(가운데끼리 45 안쪽) 선반을 비켜 가까운 쪽으로 옮긴다
    def self.hinge_zs(z0, z1, dh, shelves)
      return [] if z1 - z0 < 120.0
      n = dh <= 900.0 ? 2 : (dh <= 1600.0 ? 3 : (dh <= 2000.0 ? 4 : 5))
      mg = [90.0, (z1 - z0) * 0.25].min
      lo = z0 + mg; hi = z1 - mg
      (0...n).map do |i|
        z = lo + (hi - lo) * i / (n - 1.0)
        s = shelves.find { |q| (q - z).abs < 45.0 }
        next z unless s
        cand = [s - 45.0, s + 45.0].select { |c| c >= z0 + 35.0 && c <= z1 - 35.0 && shelves.none? { |q| (q - c).abs < 44.9 } }
        cand.min_by { |c| (c - z).abs } || z
      end
    end

    module Build
      def self.mat(model, kind)
        Lower::Build.mat(model, kind == :mould ? :door : kind)
      end

      # 블룸 클립탑 블루모션 110° 경첩 + 십자 받침판. 모양은 hinge/blum_cliptop_110.json 에 부품별로 들어 있다 (점 · 삼각형 · 재질):
      #   fixed = 팔 + 받침판 (옆판에 붙어 그대로 있는 것) · cup = 컵 (문과 함께 돈다) · l1 / l2 = 그 사이를 잇는 연결쇠 두 마디
      #   부품마다 모델에 한 번만 만들고 문마다 불러 쓴다 (가볍게). 원점 = 옆판 안쪽 면 · 몸통 앞끝 · 경첩 가운데 높이
      HINGE_NAME = '블룸 클립탑 블루모션 110° 경첩' unless const_defined?(:HINGE_NAME)
      HINGE_PARTS = { 'fixed' => "#{HINGE_NAME} 팔", 'cup' => "#{HINGE_NAME} 컵", 'l1' => "#{HINGE_NAME} 연결쇠 1", 'l2' => "#{HINGE_NAME} 연결쇠 2" }.freeze unless const_defined?(:HINGE_PARTS)
      def self.hinge_data
        f = File.join(File.dirname(__FILE__), 'hinge', 'blum_cliptop_110.json')
        return nil unless File.exist?(f)
        @hinge_data = nil unless @hinge_mt == File.mtime(f)
        @hinge_mt = File.mtime(f)
        @hinge_data ||= JSON.parse(File.read(f, encoding: 'UTF-8'))
      end

      def self.hinge_defs(model)
        j = hinge_data
        return nil unless j
        out = {}
        HINGE_PARTS.each do |k, nm|
          d = model.definitions[nm]
          unless d && d.entities.size.positive? && d.get_attribute(DICT, 'hv').to_i == j['ver'].to_i
            d ||= model.definitions.add(nm)
            d.entities.clear! if d.entities.size.positive?                  # 예전 모양 → 새 모양 (이미 달린 경첩도 함께 바뀐다)
            d.set_attribute(DICT, 'hv', j['ver'].to_i)
            pd = j['parts'][k]
            # 스케치업은 1mm 안팎의 아주 작은 면을 만들다가 빼먹는다 (경첩에 구멍이 나던 원인). 100배로 크게 만든 뒤 제 크기로 줄인다
            big = 100.0
            pts = pd['pts'].each_slice(3).map { |x, y, z| Geom::Point3d.new(x * MM * big, y * MM * big, z * MM * big) }
            by = Hash.new { |h, q| h[q] = [] }
            pd['tris'].each_slice(4) { |a, b, c, mi| by[mi] << [a, b, c] }
            by.each do |mi, ts|
              mn, rgb = j['mats'][mi]
              m = model.materials[mn] || model.materials.add(mn)
              m.color = Sketchup::Color.new(*rgb)
              mesh = Geom::PolygonMesh.new(ts.size * 3, ts.size)
              ts.each { |a, b, c| mesh.add_polygon(pts[a], pts[b], pts[c]) }
              d.entities.add_faces_from_mesh(mesh, 0, m, m)
            end
            # 쓸데없는 선 정리: 같은 평면의 선은 지우고, 둥근 면의 선은 부드럽게 숨긴다
            kill = []
            d.entities.grep(Sketchup::Edge).each do |e|
              fs = e.faces
              next unless fs.size == 2
              dot = (fs[0].normal % fs[1].normal).abs
              # 선을 지워도 되는 것은 두 면이 정확히 한 평면일 때뿐 — 조금이라도 비틀려 있으면 스케치업이 두 면을 함께 지워 구멍이 난다 (그때는 숨기기만)
              flat = dot > 0.99995 && fs[0].material == fs[1].material && fs[1].vertices.all? { |v| v.position.distance_to_plane(fs[0].plane).abs < 0.001 }
              if flat then kill << e
              elsif dot > 0.76 then e.soft = true; e.smooth = true
              end
            end
            d.entities.erase_entities(kill) unless kill.empty?
            if k == 'cup'
              # 문 두께 속(문 구멍 안)에 들어가는 선은 모두 숨긴다 — 얇은 문 너머로 선이 비쳐 겉에서 보이기 때문
              deep = -2.5 * MM * big
              d.entities.grep(Sketchup::Edge).each { |e| e.hidden = true if e.start.position.y < deep && e.end.position.y < deep }
            end
            d.entities.transform_entities(Geom::Transformation.scaling(1.0 / big), d.entities.to_a)
          end
          out[k] = d
        end
        out
      rescue StandardError => er
        DabinFurniture.log("경첩 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 문마다 경첩을 달고, 문 묶음에는 열릴 때 도는 축을 적어 둔다 (문을 눌러 여닫을 때 쓴다)
      def self.hinges(model, g, list)
        return if list.nil? || list.empty?
        defs = hinge_defs(model)
        return unless defs
        list.each do |q|
          st = { 'door' => q[:door].to_s, 'sg' => q[:sg].to_i, 'x' => q[:x].to_f, 'z' => q[:z].to_f, 'd' => q[:d].to_f, 'px' => q[:px].to_f, 'py' => q[:py].to_f }
          HINGE_PARTS.each do |k, nm|
            inst = g.entities.add_instance(defs[k], Swing.pose(k, st, 0.0))
            inst.name = nm
            inst.set_attribute(DICT, 'hp', k)
            inst.set_attribute(DICT, 'hq', st.to_json)
            inst.visible = false if k == 'l1' || k == 'l2'                   # 연결쇠는 닫힌 문 구멍 속에 접혀 있다 → 숨김 (열 때 보인다)
          end
        end
        g.entities.grep(Sketchup::Group).each do |dg|
          q = list.find { |h| h[:door].to_s == dg.name.to_s }
          next unless q
          dg.set_attribute(DICT, 'sw', { 'sg' => q[:sg].to_i, 'px' => q[:px].to_f, 'py' => q[:py].to_f, 'max' => q[:mxa].to_f }.to_json)
          dg.set_attribute(DICT, 'open', 0.0)
          # 문에 붙은 것(손잡이 등: 이름이 '문 이름 + 띄어쓰기'로 시작)은 문과 함께 돈다 → 닫힌 자리를 적어 둔다
          Swing.mates(g, dg).each { |e| e.set_attribute(DICT, 'sw0', e.transformation.to_a) }
          # 컵 · 연결쇠는 문과 같은 태그에 둔다 (붙박이장 '안쪽 보기'로 문을 숨기면 같이 숨는다)
          g.entities.grep(Sketchup::ComponentInstance).each do |i|
            next unless %w[cup l1 l2].include?(i.get_attribute(DICT, 'hp').to_s) && (JSON.parse(i.get_attribute(DICT, 'hq').to_s) rescue {})['door'].to_s == dg.name.to_s
            i.layer = dg.layer
          end
          # 문 뒷면에 컵 구멍(지름 35 · 깊이 13)을 실제로 뚫는다 — 컵이 그 속에 들어간다
          bo = (hinge_data || {})['bore']
          next unless bo
          inv = dg.transformation.inverse
          list.each do |h|
            next unless h[:door].to_s == dg.name.to_s
            t = inv * Swing.pose('cup', { 'sg' => h[:sg].to_i, 'x' => h[:x].to_f, 'z' => h[:z].to_f, 'd' => h[:d].to_f, 'px' => h[:px].to_f, 'py' => h[:py].to_f }, 0.0)
            bore(dg, Geom::Point3d.new(bo['x'] * MM, bo['y'] * MM, 0).transform(t), Geom::Vector3d.new(0, -1, 0).transform(t), bo['r'] * MM, bo['d'] * MM)
          end
        end
      rescue StandardError => er
        DabinFurniture.log("경첩 달기 오류: #{er.class}: #{er.message}")
      end

      # 문 묶음 dg 의 뒷면에서 c 자리에 ax 방향(문 속으로)으로 둥근 구멍을 판다
      def self.bore(dg, c, ax, r, depth)
        ents = dg.entities
        out = ax.reverse
        face = ents.grep(Sketchup::Face).find do |f|
          f.normal.samedirection?(out) && c.distance_to_plane(f.plane) < 1.0 * MM && f.classify_point(c.project_to_plane(f.plane)) == Sketchup::Face::PointInside
        end
        return false unless face
        c = c.project_to_plane(face.plane)
        edges = ents.add_circle(c, out, r, 48)
        pick = lambda { edges[0].faces.find { |f| f.loops.size == 1 && f.outer_loop.edges.size == edges.size } }
        inner = pick.call
        unless inner
          edges[0].find_faces
          inner = pick.call
        end
        return false unless inner
        inner.pushpull(inner.normal.samedirection?(out) ? -depth : depth)
        # 구멍 바닥의 둥근 선은 숨긴다 (문 앞면에서 5 뒤라 겉에서 비쳐 보인다)
        ents.grep(Sketchup::Edge).each do |e|
          a = e.start.position; b = e.end.position
          next unless ((a - c) % ax - depth).abs < 0.2 * MM && ((b - c) % ax - depth).abs < 0.2 * MM
          e.hidden = true
        end
        ents.grep(Sketchup::Edge).each do |e|                               # 구멍 벽의 세로선은 부드럽게 숨긴다
          next unless e.line[1].parallel?(ax) && (e.length - depth).abs < 0.5 * MM
          next unless (e.start.position.project_to_line([c, ax]).distance(e.start.position) - r).abs < 0.5 * MM
          e.soft = true; e.smooth = true
        end
        true
      rescue StandardError => er
        DabinFurniture.log("문 타공 오류: #{er.class}: #{er.message}")
        false
      end

      # 코너에서 만난 옆 상부장을 지금 상태(새 장이 생긴 뒤)로 다시 만든다 - 멍장/휠라가 양쪽에 맞게 들어가도록
      def self.rebuild(model, g)
        js = g.get_attribute(DICT, 'opts'); wn = g.get_attribute(DICT, 'w'); hn = g.get_attribute(DICT, 'h'); dn = g.get_attribute(DICT, 'd')
        if js && wn && hn && dn
          v = JSON.parse(js.to_s)
          o = { n: v['n'].to_i, half: v['half'].to_s, mods: (v['mods'] || []).map { |m| Upper.fix(m) }, mould: v['mould'].to_s, ep_l: v['ep_l'] ? true : false, ep_r: v['ep_r'] ? true : false,
                rnd_l: v['rnd_l'] ? true : false, rnd_r: v['rnd_r'] ? true : false, rad: v['rad'].to_f }      # 끝 라운드는 그 장을 만들 때의 값 그대로 (적혀 있지 않은 예전 장은 없음)
        else                                                     # 코너 기능 전에 만든 상부장: 크기는 이름에서 읽고, 구성은 지금 설정창 그대로 다시 만든다
          mt = g.name.to_s.match(/상부장\s*(\d+(?:\.\d+)?)×(\d+(?:\.\d+)?)×(\d+(?:\.\d+)?)/)
          return :old unless mt
          wn, hn, dn = mt[1].to_f, mt[2].to_f, mt[3].to_f
          o = Upper.opts.merge(n: 0)
        end
        tw = DabinFurniture.et * g.transformation
        plan = { origin: tw.origin, right: tw.xaxis.normalize, out: tw.yaxis.normalize.reverse, w: wn.to_f }
        cn = Upper.sense(model, plan, hn.to_f, dn.to_f, [g], "옆 장 #{g.name}")
        return false if [cn[:l], cn[:r]].inspect == g.get_attribute(DICT, 'csig').to_s
        m = g.material; ly = g.layer
        ng = build(model, plan, hn.to_f, dn.to_f, o, [g], false)
        if ng.is_a?(Sketchup::Group)
          ng.material = m if m
          ng.layer = ly if ly
          %w[tab dim prefs].each { |k| v = g.get_attribute(DICT, k); ng.set_attribute(DICT, k, v) unless v.nil? }
        end
        g.erase! if g.valid?
        true
      rescue StandardError => er
        DabinFurniture.log("옆 상부장 다시 만들기 오류: #{er.class}: #{er.message}")
        :error
      end

      # 하츠 IB60S-HZ(D) 하이드 빌트인 후드 (다른 채팅에서 만든 소스와 같은 치수·구성: 598 × 285 × 145).
      # 원점 = 상부장 밑면의 프레임 가운데. 아래에서 보이는 면만 디테일: 스테인리스 프레임(모서리 둥글게, 3 내려옴) · 알루미늄 필터 테두리 + 망 ·
      # 필터 손잡이 · 스위치(검정 하우징 + 버튼 2개). 장 속 본체는 가려지므로 단순한 상자. 필터는 뒤쪽으로 치우쳐 있다 (앞 여백 60 · 뒤 33)
      def self.hood(model, ents, q, dmid)
        g = ents.add_group
        tx = lambda { |f| File.join(File.dirname(__FILE__), 'tex', f) }
        mk = lambda do |name, rgb, file = nil, size = 60.0|
          m = model.materials[name]
          next m if m
          m = model.materials.add(name); m.color = Sketchup::Color.new(*rgb)
          if file && File.exist?(tx.call(file))
            m.texture = tx.call(file); m.texture.size = [size * MM, size * MM] if m.texture
          end
          m
        end
        sus = mk.call('IB60_스테인리스 헤어라인', [196, 196, 197], 'alu_hairline.png'); alu = mk.call('IB60_필터 테두리 알루미늄', [214, 215, 216])
        mesh = mk.call('IB60_알루미늄 망', [160, 161, 163], 'hood_mesh.png', 40.0); pla = mk.call('IB60_손잡이 플라스틱', [205, 205, 200]); pl2 = mk.call('IB60_손잡이 안쪽', [176, 176, 172])
        blk = mk.call('IB60_스위치 하우징', [24, 24, 26]); btn = mk.call('IB60_스위치 버튼', [48, 49, 52]); mark = mk.call('IB60_버튼 표시', [225, 225, 225]); body = mk.call('IB60_본체 함석', [176, 180, 184])
        pt = lambda { |x, y, w| Geom::Point3d.new((q[:xc] + x) * MM, -(dmid - y) * MM, (q[:z] - w) * MM) }     # x 오른쪽 · y 뒤쪽(벽 쪽) · w 아래로
        rr = lambda do |hx, hy, r, cx = 0.0, cy = 0.0|
          [[1, 1, 0], [-1, 1, 90], [-1, -1, 180], [1, -1, 270]].flat_map do |sx, sy, a0|
            (0..6).map { |i| an = (a0 + 15.0 * i) * Math::PI / 180.0; [cx + sx * (hx - r) + r * Math.cos(an), cy + sy * (hy - r) + r * Math.sin(an)] }
          end
        end
        slab = lambda do |outer, inner, w0, w1, m, nm|
          sg = g.entities.add_group
          f = sg.entities.add_face(outer.map { |x, y| pt.call(x, y, w0) })
          if inner
            fi = sg.entities.add_face(inner.map { |x, y| pt.call(x, y, w0) })
            fi.erase! if fi && fi.valid?
            f = sg.entities.grep(Sketchup::Face).max_by(&:area)
          end
          f.reverse! if f.normal.z < 0
          f.pushpull(-(w1 - w0) * MM)
          sg.entities.grep(Sketchup::Face).each { |fc| fc.material = m; fc.back_material = m }
          sg.entities.grep(Sketchup::Edge).each { |ed| fs = ed.faces; ed.soft = ed.smooth = true if fs.size == 2 && ed.line[1].parallel?(Z_AXIS) && fs[0].normal.angle_between(fs[1].normal) < 0.6 }
          sg.name = nm
          sg
        end
        cy = 13.5
        slab.call(rr.call(299.0, 142.5, 4.0), rr.call(248.5, 87.5, 1.5, 0.0, cy), 0.0, 3.0, sus, '스테인리스 프레임')
        slab.call(rr.call(247.7, 86.7, 3.0, 0.0, cy), rr.call(238.7, 77.7, 2.0, 0.0, cy), 0.0, 1.2, alu, '필터 테두리')
        slab.call(rr.call(238.7, 77.7, 2.0, 0.0, cy), nil, 0.0, 0.6, mesh, '필터 망')
        hx = 217.7
        slab.call(rr.call(15.0, 31.0, 4.5, hx, cy), rr.call(9.0, 22.0, 3.0, hx, cy), 0.6, 2.4, pla, '필터 손잡이')
        slab.call(rr.call(9.0, 22.0, 3.0, hx, cy), nil, 0.6, 0.9, pl2, '필터 손잡이 안쪽')
        sx = 274.0; sy = 102.0
        slab.call(rr.call(11.5, 11.5, 3.0, sx, sy), nil, 3.0, 4.4, blk, '스위치 하우징')
        [-5.1, 5.1].each do |dx|
          slab.call(rr.call(4.3, 8.6, 1.8, sx + dx, sy), nil, 4.4, 5.5, btn, '스위치 버튼')
          slab.call([[sx + dx - 1.1, sy + 4.4], [sx + dx + 1.1, sy + 4.4], [sx + dx + 1.1, sy + 5.6], [sx + dx - 1.1, sy + 5.6]], nil, 5.5, 5.62, mark, '버튼 표시')
        end
        slab.call([[-282.0, -128.0], [282.0, -128.0], [282.0, 132.0], [-282.0, 132.0]], nil, -142.0, -0.2, body, '장 속 본체')
        g.name = '하츠 IB60S-HZ(D)'
        g
      rescue StandardError => er
        DabinFurniture.log("후드 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 침니 후드: 소스를 불러와 비운 자리 가운데에 놓고, 연통(위쪽)만 늘이거나 줄여 장 윗면에 맞춘다. 몸통(아래쪽) 모양은 그대로 둔다.
      #   소스: 뒷면이 벽(y = 0), 아랫면이 z = 0, 가로 가운데가 원점. 높이 795 — 아래 연통 윗선 500, 위 연통 윗선 795
      def self.chimney(model, ents, q)
        name = CHIM[q[:chim]][0]
        path = [File.join(File.dirname(__FILE__), 'hood', "#{name}.skp"), File.join(File.dirname(File.dirname(__FILE__)), 'dabin_library', 'sources', '후드', "#{name}.skp")].find { |f| File.exist?(f) }
        raise "후드 소스 파일이 없습니다: #{name}.skp" unless path
        defn = model.definitions.load(path)
        inst = ents.add_instance(defn, Geom::Transformation.new(Geom::Point3d.new(q[:xc] * MM, 0, q[:z] * MM)))
        top = q[:h].to_f - q[:z].to_f                               # 후드 전체 높이 (아랫면에서 연통 윗면까지)
        # 높이는 소스에 적힌 숫자가 아니라 지금 모양에서 읽는다: 같은 파일을 다시 불러오면 전에 늘여 둔 것이 올 수도 있다
        zs = defn.entities.grep(Sketchup::Edge).flat_map { |e| [e.start.position.z.to_f / MM, e.end.position.z.to_f / MM] }
        ztop = zs.max.to_f                                          # 위 연통 윗선 (원래 795)
        zmid = zs.select { |z| z < ztop - 1.0 }.max.to_f            # 아래 연통 윗선 (원래 500)
        mid = [500.0, top - 20.0].min                               # 장이 아주 낮으면 아래 연통도 같이 줄인다
        if (ztop - top).abs > 0.5 || (zmid > 250.0 && (zmid - mid).abs > 0.5)
          inst.make_unique
          d2 = inst.definition
          seen = {}
          d2.entities.grep(Sketchup::Edge).each { |e| seen[e.start] = true; seen[e.end] = true }
          vs = []; mv = []
          seen.each_key do |v|
            z = v.position.z.to_f / MM
            nz = if (z - ztop).abs < 0.5 then top
                 elsif zmid > 250.0 && (z - zmid).abs < 0.5 then mid
                 end
            next unless nz && (nz - z).abs > 0.01
            vs << v; mv << Geom::Vector3d.new(0, 0, (nz - z) * MM)
          end
          d2.entities.transform_by_vectors(vs, mv) unless vs.empty?
        end
        inst.name = name                                            # 제안서에 제품 이름 그대로 나온다 (가구 안에 들어간 것 → 후드)
        inst.set_attribute('DabinLibrary', 'src', "후드/#{name}")
        wm = model.materials['다빈_후드 화이트'] || model.materials.add('다빈_후드 화이트')
        wm.color = Sketchup::Color.new(246, 246, 244)
        inst.material = wm                                          # 색 없는 면이 장 색(문 색)을 따라가지 않게
        inst
      rescue StandardError => er
        DabinFurniture.log("침니 후드 만들기 오류: #{er.class}: #{er.message}")
        raise
      end

      # 후드 통 밑판: 한 장에 후드 자리만 뚫는다 (조각으로 나누면 밑에서 이음선이 보인다)
      def self.cut(model, ents, c)
        g = ents.add_group
        pt = lambda { |x, d| Geom::Point3d.new(x * MM, -d * MM, c[:z][0] * MM) }
        f = g.entities.add_face([pt.call(c[:x][0], c[:d][1]), pt.call(c[:x][1], c[:d][1]), pt.call(c[:x][1], c[:d][0]), pt.call(c[:x][0], c[:d][0])])
        a, b, d0, d1 = c[:hole]
        fi = g.entities.add_face([pt.call(a, d1), pt.call(b, d1), pt.call(b, d0), pt.call(a, d0)])
        fi.erase! if fi && fi.valid?
        f = g.entities.grep(Sketchup::Face).max_by(&:area)
        f.reverse! if f.normal.z < 0
        f.pushpull((c[:z][1] - c[:z][0]) * MM)
        g.material = mat(model, :body)
        g.name = c[:name]
        g
      rescue StandardError => er
        DabinFurniture.log("후드 밑판 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      def self.build(model, plan, h, dd, o, skip = [], spread = true)
        cn = Upper.sense(model, plan, h, dd, skip, spread ? '새 장' : nil)
        o = o.merge(cl: o[:cl] || cn[:l], cr: o[:cr] || cn[:r])      # 박스를 먼저 만든 가구 앞까지 줄였을 때는 그쪽 코너가 미리 정해져 온다
        res = Upper.calc(o, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        res[:parts].each { |part| DabinFurniture::Builder.box(g.entities, part, %i[door ep mould fill].include?(part[1]) ? nil : mat(model, part[1])) }   # 문·EP·몰딩은 그룹 색을 따른다 (페인트통 한 번)
        res[:cuts].each { |c| cut(model, g.entities, c) }
        res[:hoods].each { |q| q[:chim] ? chimney(model, g.entities, q) : hood(model, g.entities, q, (BACK + dd - DT - BUMP) / 2.0) }
        hinges(model, g, res[:hinges])
        g.material = mat(model, :door)
        tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
        g.transformation = DabinFurniture.et.inverse * tr
        g.name = "상부장 #{plan[:w].round}×#{h.round}×#{dd.round}"
        g.set_attribute(DICT, 'kind', 'upper')
        DabinFurniture.snap(g, 'upper', plan[:w], h, dd) if spread      # 옆 장을 다시 만들 때는 그 장의 옛 설정을 옮겨 적는다 (rebuild)
        { 'w' => plan[:w].to_f, 'h' => h.to_f, 'd' => dd.to_f, 'xa' => res[:span][0].to_f, 'xb' => res[:span][1].to_f, 'csig' => [cn[:l], cn[:r]].inspect,
          'opts' => { 'n' => (res[:info][:chim] ? res[:info][:n].to_i : o[:n].to_i), 'half' => o[:half].to_s,
                      # 침니 후드가 들어간 장은 만든 그대로(통 수 · 후드 자리)를 적어 둔다 → 옆 장 때문에 다시 만들어져도 후드가 그 자리에 그대로 있다
                      'mods' => (res[:info][:chim] ? (0...res[:info][:n]).map { |k| im = res[:info][:mods][k]; (o[:mods][k] || Upper.fix({})).merge('hood' => (im[:hood] ? (im[:chim] || 1) : 0), 'hx' => im[:hoff].to_i) } : o[:mods]), 'mould' => o[:mould].to_s, 'ep_l' => o[:ep_l] ? true : false, 'ep_r' => o[:ep_r] ? true : false,
                      'rnd_l' => DabinFurniture.rounds(o)[0], 'rnd_r' => DabinFurniture.rounds(o)[1], 'rad' => DabinFurniture.rounds(o)[2] }.to_json }.each { |k, v| g.set_attribute(DICT, k, v) }
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        if spread                                                            # 코너에서 만난 옆 장도 맞춰서 다시 만든다
          bad = cn[:nb].select(&:valid?).map { |nb| rebuild(model, nb) }
          DabinFurniture.log("옆 장 다시 만들기 결과: #{bad.inspect}")
          if bad.include?(:old) || bad.include?(:error)
            UI.messagebox("코너에서 만난 옆 상부장을 코너에 맞게 자동으로 바꾸지 못했습니다.\n" + (bad.include?(:old) ? '그 상부장은 예전 방식으로 만든 것입니다. ' : '') + "그 상부장을 지우고 다시 만들어 주세요.\n(그대로 두면 코너 쪽 문이 옆 장에 막혀 열리지 않습니다.)")
          end
        end
        g
      end
    end

    # ================= 문을 누르면 열리고 닫힌다 (경첩도 함께 움직인다) =================
    # 선택 화살표로 상부장을 고른 뒤, 그 장의 문을 한 번 더 누르면 그 문이 열린다. 열린 문을 다시 누르면 닫힌다.
    #   (처음 누를 때는 보통처럼 장만 선택된다 — 옮기거나 지우려고 고를 때마다 문이 열리지 않게)
    module Swing
      MAXA = 110.0
      F0 = [14.0, 16.0].freeze; M0 = [3.5, -7.5].freeze; L1 = 30.0; L2 = 18.0      # 팔 쪽 축 · 컵 쪽 축 (경첩 자리 기준) · 연결쇠 길이

      # 문은 '문 열기' 버튼(도구)을 켰을 때만 열린다. 선택 화살표로 눌러 여는 방식은 뺐다 —
      # 그 방식이 이번 실행 중에 붙여 둔 선택 감시가 남아 있으면 떼어 낸다
      def self.unwatch
        (@sel || {}).each do |model, ob|
          begin
            model.selection.remove_observer(ob) if model.valid?
          rescue StandardError
            nil
          end
        end
        @sel = nil
        Sketchup.remove_observer(@app) if @app
        @app = nil
      rescue StandardError => e
        DabinFurniture.log("선택 감시 떼기 오류: #{e.class}: #{e.message}")
      end

      # 경첩 자리 기준 좌표(lx = 장 안쪽으로, ly = 뒤쪽으로)를 장 묶음 좌표의 점으로
      def self.pt(st, lx, ly)
        Geom::Point3d.new((st['x'] + st['sg'] * lx) * MM, (-st['d'] + ly) * MM, st['z'] * MM)
      end

      # 문이 deg 만큼 열렸을 때의 회전 (장 묶음 좌표). 왼쪽 경첩이면 위에서 볼 때 시계 방향
      def self.turn(st, deg)
        Geom::Transformation.rotation(Geom::Point3d.new(st['px'] * MM, -st['py'] * MM, 0), Geom::Vector3d.new(0, 0, 1), -st['sg'] * deg * Math::PI / 180.0)
      end

      def self.bar(st, a, b, len = nil)
        pa = pt(st, a[0], a[1]); pb = pt(st, b[0], b[1])
        x = pb - pa
        dist = x.length / MM
        x.length = 1.0
        z = Geom::Vector3d.new(0, 0, 1)
        t = Geom::Transformation.axes(pa, x, z * x, z)
        k = len && len.positive? ? dist / len : 1.0
        (k - 1.0).abs > 0.005 ? t * Geom::Transformation.scaling(k, 1.0, 1.0) : t
      end

      # 경첩 부품 하나의 자리 (deg = 문이 열린 각도)
      def self.pose(kind, st, deg)
        base = Geom::Transformation.axes(pt(st, 0.0, 0.0), Geom::Vector3d.new(st['sg'], 0, 0), Geom::Vector3d.new(0, 1, 0), Geom::Vector3d.new(0, 0, 1))
        return base if kind == 'fixed'
        return turn(st, deg) * base if kind == 'cup'
        # 연결쇠: 팔 쪽 축(F0)에서 컵 쪽 축(문과 함께 도는 M)까지를 두 마디로 잇는다
        cx = st['sg'] * (st['px'] - st['x']); cy = st['d'] - st['py']
        t = deg * Math::PI / 180.0
        dx = M0[0] - cx; dy = M0[1] - cy
        m = [cx + dx * Math.cos(t) + dy * Math.sin(t), cy - dx * Math.sin(t) + dy * Math.cos(t)]
        full = Math.hypot(m[0] - F0[0], m[1] - F0[1])
        if full > L1 + L2 - 0.01                                            # 두 마디를 다 펴도 안 닿는다 → 일직선으로 놓고 같은 비율로 늘인다
          k = [F0[0] + (m[0] - F0[0]) * L1 / (L1 + L2), F0[1] + (m[1] - F0[1]) * L1 / (L1 + L2)]
          return kind == 'l1' ? bar(st, F0, k, L1) : bar(st, k, m, L2)
        end
        d = full
        d = (L1 - L2).abs + 0.01 if d < (L1 - L2).abs + 0.01
        a = (L1 * L1 - L2 * L2 + d * d) / (2.0 * d)
        h = Math.sqrt([L1 * L1 - a * a, 0.0].max)
        ux = (m[0] - F0[0]) / d; uy = (m[1] - F0[1]) / d
        k = [F0[0] + a * ux - h * uy, F0[1] + a * uy + h * ux]
        kind == 'l1' ? bar(st, F0, k) : bar(st, k, m)
      end

      # 문 열기 도구: 가구를 고르지 않아도, 이 도구를 켠 채 문을 누르면 열리고 다시 누르면 닫힌다. 스페이스 = 선택 화살표로
      def self.tool_on?; @tool_on ? true : false; end
      def self.tool_on=(v); @tool_on = v; end
      # 문 door 에 붙어 함께 도는 것들 (손잡이 등): 같은 장 안에서 이름이 '문 이름 + 띄어쓰기'로 시작하는 묶음. 경첩 부품은 뺀다
      def self.mates(g, door)
        pre = "#{door.name} "
        g.entities.select do |e|
          (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e != door && e.name.to_s.start_with?(pre) && !e.get_attribute(DICT, 'hp')
        end
      end

      def self.door_at(model, view, x, y)
        hit = model.raytest(view.pickray(x, y))
        return nil unless hit
        path = hit[1]
        i = path.index { |e| e.is_a?(Sketchup::Group) && e.get_attribute(DICT, 'sw') }
        return [path[i - 1], path[i]] if i && i.positive?
        # 문에 붙은 손잡이를 눌렀으면 그 문
        path.each_cons(2) do |g, part|
          next unless g.respond_to?(:entities) && part.respond_to?(:name)
          door = g.entities.grep(Sketchup::Group).find { |d| d.get_attribute(DICT, 'sw') && part.name.to_s.start_with?("#{d.name} ") }
          return [g, door] if door
        end
        nil
      end

      class Tool
        TIP = '문 열기: 가구의 문을 누르면 열리고, 다시 누르면 닫힙니다. 스페이스 = 선택 화살표'.freeze
        def activate
          Swing.tool_on = true
          Sketchup.status_text = TIP
          # 전에 열어 둔 문이 있는 장은 크기를 새로 재게 한다 (안 그러면 열린 문이 잘려 보이고 눌러도 안 잡힌다)
          Sketchup.active_model.definitions.each do |d|
            next unless d.group? && d.entities.any? { |e| e.is_a?(Sketchup::Group) && e.get_attribute(DICT, 'open').to_f > 1.0 }
            d.invalidate_bounds
          end
        rescue StandardError => e
          DabinFurniture.log("문 열기 도구 켜기 오류: #{e.class}: #{e.message}")
        end

        def deactivate(view)
          Swing.tool_on = false
          view.invalidate
        end

        def resume(view); Sketchup.status_text = TIP; end

        def onSetCursor
          @@cursor ||= begin
            ic = File.join(File.dirname(__FILE__), 'cursor_swing.png')
            File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
          end
          UI.set_cursor(@@cursor) if @@cursor
        end

        def onLButtonDown(_flags, x, y, view)
          model = view.model
          g, door = Swing.door_at(model, view, x, y)
          if door
            model.selection.clear                                            # 가구가 선택 상태(파란 테두리)로 남지 않게
            Swing.toggle(model, g, door)
          else
            Sketchup.status_text = '여기는 열리는 문이 아닙니다. 경첩이 달린 상부장 문을 눌러 주세요. (스페이스 = 선택 화살표)'
          end
        rescue StandardError => e
          DabinFurniture.log("문 열기 도구 오류: #{e.class}: #{e.message}")
        end

        def onKeyDown(key, _repeat, _flags, view)
          view.model.select_tool(nil) if key == 32                           # 스페이스 (단축키가 꺼져 있어도 선택 화살표로)
        end
      end

      # 장 묶음 안에 들어가 있는(편집 중인) 동안에는 스케치업이 그 안 물체의 자리를 모델 전체 기준으로 다룬다.
      # 그래서 그때는 장의 자리(edit_transform)를 곱해 준다 — 안 곱하면 문이 모델 원점 쪽으로 날아간다.
      def self.apply(model, g, door, sw, parts, deg, mates = [])
        base = model.active_path && model.active_path.last == g ? model.edit_transform : Geom::Transformation.new
        door.move!(base * turn(sw, deg))
        mates.each { |e, t0| e.move!(base * turn(sw, deg) * t0) if e.valid? }   # 손잡이는 문과 함께
        parts.each { |inst, k, st| inst.move!(base * pose(k, st, deg)) if inst.valid? }
        # move! 는 장 묶음의 크기(경계 상자)를 새로 재지 않는다. 그대로 두면 스케치업이 열린 문을 장 밖으로 보고 잘라서 그린다
        g.definition.invalidate_bounds if g.valid? && g.respond_to?(:definition)
      end

      # 이 문이 열리는 각도. 가구 경첩은 보통 110° 짜리(블룸 클립탑 표준)라서 걸리는 것이 없으면 110° 까지 연다.
      #   다 열었을 때 문 앞면이 지나가는 자리에 무엇인가 있으면(벽 · 다른 가구 · 옆 문의 손잡이) 90° 까지만 연다.
      #   같은 칸막이에 등을 맞대고 달린 옆 문이 이미 열려 있으면 toggle 에서 두 문을 함께 BOTH 로 맞춘다
      BOTH = 85.0 unless const_defined?(:BOTH)                              # 마주 열린 두 문: 손잡이가 서로 닿지 않는 각도
      def self.limit(model, g, door, sw)
        bb = door.bounds                                                    # 닫힌 문 (장 묶음 좌표)
        w = bb.width.to_f / MM
        tw = g.transformation * turn(sw, MAXA)
        ya = -(sw['py'] + 7.5 + 5.0) * MM                                   # 다 열린 문의 앞면에서 5 바깥
        blocked = [bb.min.z + 60.0 * MM, (bb.min.z + bb.max.z) / 2.0, bb.max.z - 60.0 * MM].any? do |z|
          a = Geom::Point3d.new((sw['px'] + sw['sg'] * 20.0) * MM, ya, z).transform(tw)
          b = Geom::Point3d.new((sw['px'] + sw['sg'] * (w - 7.5)) * MM, ya, z).transform(tw)
          hit = model.raytest([a, b - a])
          next false unless hit && a.distance(hit[0]) < a.distance(b)
          i = hit[1].index(g)
          part = i && hit[1][i + 1]
          i.nil? || (part && part != door && !part.get_attribute(DICT, 'hp') && !(part.respond_to?(:name) && part.name.to_s.start_with?("#{door.name} ")))
        end
        blocked ? 90.0 : MAXA
      rescue StandardError => e
        DabinFurniture.log("문 여는 각도 정하기 오류: #{e.class}: #{e.message}")
        90.0
      end

      # 같은 칸막이(옆판)에 등을 맞대고 달린 옆 문
      def self.twin_of(g, door, sw)
        g.entities.grep(Sketchup::Group).find do |o|
          next false if o == door
          ow = (JSON.parse(o.get_attribute(DICT, 'sw').to_s) rescue nil)
          ow && ow['sg'].to_i != sw['sg'].to_i && (ow['px'].to_f - sw['px'].to_f).abs < 40.0
        end
      end

      # 문 하나를 to 각도로 움직이는 데 필요한 것 (문 · 축 · 경첩 부품 · 손잡이 · 연결쇠)
      def self.job(g, door, to)
        sw = JSON.parse(door.get_attribute(DICT, 'sw').to_s)
        parts = g.entities.grep(Sketchup::ComponentInstance).map do |i|
          k = i.get_attribute(DICT, 'hp')
          st = k && (JSON.parse(i.get_attribute(DICT, 'hq').to_s) rescue nil)
          st && st['door'].to_s == door.name.to_s && k != 'fixed' ? [i, k, st] : nil
        end.compact
        mt = mates(g, door).map do |e|
          a = e.get_attribute(DICT, 'sw0')
          a.is_a?(Array) && a.size == 16 ? [e, Geom::Transformation.new(a)] : nil
        end.compact
        { door: door, sw: sw, parts: parts, mt: mt, links: parts.select { |_i, k, _st| k == 'l1' || k == 'l2' }.map(&:first), from: door.get_attribute(DICT, 'open').to_f, to: to }
      end

      def self.toggle(model, g, door)
        return if @anim
        sw = JSON.parse(door.get_attribute(DICT, 'sw').to_s)
        jobs = []
        if door.get_attribute(DICT, 'open').to_f > 1.0
          jobs << job(g, door, 0.0)
        else
          tw = twin_of(g, door, sw)
          if tw && tw.get_attribute(DICT, 'open').to_f > 1.0                 # 옆 문이 열려 있다 → 두 문을 같은 각도로 (손잡이가 서로 안 닿게)
            jobs << job(g, door, BOTH)
            jobs << job(g, tw, BOTH) if tw.get_attribute(DICT, 'open').to_f > BOTH + 0.5
          else
            jobs << job(g, door, limit(model, g, door, sw))
          end
        end
        jobs.each { |q| q[:links].each { |i| i.visible = true if i.valid? } }   # 여는 동안 · 열려 있는 동안에는 연결쇠가 보인다
        t0 = Time.now.to_f; dur = 0.5
        @anim = UI.start_timer(0.02, true) do
          begin
            u = [(Time.now.to_f - t0) / dur, 1.0].min
            e = u * u * (3.0 - 2.0 * u)
            jobs.each do |q|
              raise '문이 없어졌습니다' unless q[:door].valid?
              apply(model, g, q[:door], q[:sw], q[:parts], q[:from] + (q[:to] - q[:from]) * e, q[:mt])
            end
            model.active_view.invalidate
            if u >= 1.0
              UI.stop_timer(@anim); @anim = nil
              jobs.each do |q|
                q[:door].set_attribute(DICT, 'open', q[:to])
                q[:links].each { |i| i.visible = false if i.valid? } if q[:to] < 1.0   # 다 닫히면 연결쇠는 다시 숨긴다 (문 속 선이 겉에서 비치지 않게)
              end
              Sketchup.status_text = jobs[0][:to] > 1.0 ? "문을 열었습니다 (#{jobs[0][:to].round}°). 같은 문을 한 번 더 누르면 닫힙니다." : '문을 닫았습니다.'
            end
          rescue StandardError => e
            UI.stop_timer(@anim) if @anim
            @anim = nil
            DabinFurniture.log("문 여닫기 오류: #{e.class}: #{e.message}")
          end
        end
      end
    end

    # 박스를 고르기 전에 설정창만 보여 줄 때 쓰는 예시 (가로 2400 × 높이 800 × 깊이 330)
    class Ghost
      def size; [2400.0, 800.0, 330.0]; end
      def result; Upper.calc(Upper.opts, *size); end
      def ghost?; true; end
      def changed; Panel.push(self); end
      def step(by)
        Sketchup.write_default(DICT, 'up_n', [[result[:info][:nf].to_i + by, 1].max, 12].min)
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
        Sketchup.status_text = '상부장: ← → = 통 수 | 설정창 그림에서 통을 눌러 선반·후드 | Enter = 만들기 | Esc = 취소'
      end

      def plan; @box[:plan]; end
      def size; [plan[:w], @box[:h], @box[:d]]; end
      def corners
        return { l: @box[:pre][:l], r: @box[:pre][:r], nb: [] } if @box[:split] && @box[:pre]      # ㄱ자 덩어리(아직 안 나눔): 모양에서 읽은 코너로 미리 보여 준다
        if @box[:trim] && @box[:pre]                               # 먼저 만든 가구 앞까지 줄인 박스: 그쪽은 코너(휠라)로 만난다
          sn = (@cn0 ||= Upper.sense(Sketchup.active_model, plan, @box[:h], @box[:d], @box[:ents].grep(Sketchup::Group), nil, (@box[:sset] ? @box[:uid] : nil)))
          return { l: @box[:pre][:l] || sn[:l], r: @box[:pre][:r] || sn[:r], nb: [] }
        end
        @cn ||= Upper.sense(Sketchup.active_model, plan, @box[:h], @box[:d], @box[:ents].grep(Sketchup::Group), nil, (@box[:sset] ? @box[:uid] : nil))
      end

      # 박스 아래의 인덕션 자리: 박스를 인식했을 때 한 번만 찾는다
      def cook_x
        @cook = [Upper.sense_cook(Sketchup.active_model, plan, @box[:d])] unless @cook
        @cook[0]
      end

      def result
        o = Upper.opts
        Upper.calc(o.merge(cl: corners[:l], cr: corners[:r], cook: (o[:hauto] ? cook_x : nil)), *size)
      end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def onReturn(_view); commit; end

      def step(by)
        Sketchup.write_default(DICT, 'up_n', [[result[:info][:nf].to_i + by, 1].max, 12].min)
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
        model.start_operation('박스를 상부장으로', true)
        begin
          if @box[:split]                                          # ㄱ자·ㄷ자 덩어리: 클릭할 때는 나누지 않고, 만들 때 비로소 이 다리만 떼어 낸다 (되돌리기 한 번에 덩어리로 돌아간다)
            nbx = DabinFurniture::BoxTool.new.split_box(model, @box, false)
            raise 'ㄱ자 박스에서 이 다리를 떼어 내지 못했습니다.' unless nbx
            @box = nbx
            @cn = nil
          end
          @box = Closet.open_sets(model, @box, 'upper') if defined?(Closet) && Closet.respond_to?(:open_sets)      # 근처의 상부장 세트는 다리별로 잠깐 풀어 놓고 만든다 (끝에 다시 합친다)
          uo = Upper.opts
          @cook = nil                                              # (박스가 나뉘었을 수 있으니 인덕션 자리는 지금 박스로 다시 찾는다)
          uo = uo.merge(cook: cook_x) if uo[:hauto]                 # 미리보기와 똑같이: 후드를 아래 인덕션에 맞춘다
          uo = uo.merge(cl: (@box[:pre] || {})[:l], cr: (@box[:pre] || {})[:r]) if @box[:trim]
          Build.build(model, plan, @box[:h], @box[:d], uo, @box[:ents].grep(Sketchup::Group))
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          Closet.wrap_legs(model, 'upper') if defined?(Closet) && Closet.respond_to?(:wrap_legs)      # ㄱ자·ㄴ자·ㄷ자로 만나는 상부장들은 한 묶음으로
          model.commit_operation
          @made = true
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("박스→상부장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("상부장으로 바꾸지 못했습니다.\n#{e.message}")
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

      # 미리보기: 문(파랑) · 후드 통(주황 테두리와 글씨) · EP(보라). 통 번호를 문 위에 적는다
      def draw(view)
        res = result
        return if res[:error]
        inf = res[:info]
        view.line_stipple = ''
        res[:parts].each do |_n, kind, x0, x1, _d0, d1, z0, z1|
          next unless kind == :ep
          fr = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map { |x, z| world(x, d1, z) }
          view.drawing_color = Sketchup::Color.new(120, 90, 200, 90); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(100, 70, 180); view.draw(GL_LINE_LOOP, fr)
        end
        (inf[:fills] || []).each do |a, b, z0, z1|                 # 코너 휠라·멍장 막음판 (회색 + 가위표)
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(90, 95, 105, 110); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(60, 64, 72); view.draw(GL_LINE_LOOP, fr); view.draw(GL_LINES, [fr[0], fr[2], fr[1], fr[3]])
        end
        inf[:doors].each do |a, b, z0, z1|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 70); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, fr)
        end
        # 문 열리는 방향: 점선이 모이는 쪽이 경첩 쪽 · 작은 동그라미 = 경첩 자리
        view.line_width = 2; view.drawing_color = Sketchup::Color.new(215, 70, 40)
        view.line_stipple = '-'
        (inf[:swings] || []).each do |a, b, z0, z1, left|
          hx, ox = left ? [a, b] : [b, a]
          view.draw(GL_LINE_STRIP, [world(ox, inf[:df] + 1.0, z1), world(hx, inf[:df] + 1.0, (z0 + z1) / 2.0), world(ox, inf[:df] + 1.0, z0)])
        end
        view.line_stipple = ''
        (res[:hinges] || []).each do |q|
          view.draw(GL_LINE_LOOP, (0...12).map { |i| t = Math::PI * 2.0 * i / 12.0; world(q[:mx] + 9.0 * Math.cos(t), inf[:df] + 1.0, q[:z] + 9.0 * Math.sin(t)) })
        end
        inf[:mods].each_with_index do |m, k|
          if m[:chim]
            fr = [[m[:gap][0], 0.0], [m[:gap][1], 0.0], [m[:gap][1], size[1]], [m[:gap][0], size[1]]].map { |x, z| world(x, inf[:df] + 2.0, z) }
            view.line_width = 3; view.drawing_color = Sketchup::Color.new(230, 120, 20); view.draw(GL_LINE_LOOP, fr)
          elsif m[:hood]
            fr = [[m[:hxc] - 299.0, DROP - 3.0], [m[:hxc] + 299.0, DROP - 3.0], [m[:hxc] + 299.0, DROP + 145.0], [m[:hxc] - 299.0, DROP + 145.0]].map { |x, z| world(x, inf[:df] + 2.0, z) }
            view.line_width = 3; view.drawing_color = Sketchup::Color.new(230, 120, 20); view.draw(GL_LINE_LOOP, fr)
          end
          sc = view.screen_coords(world((m[:x][0] + m[:x][1]) / 2.0, inf[:df], size[1] * 0.6))
          txt = "#{k + 1}통#{m[:hood] ? ' 후드' : ''}"
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y, 0), txt, color: Sketchup::Color.new(20, 60, 160), size: 13, bold: true)
          rescue StandardError
            view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y, 0), txt)
          end
        end
      rescue StandardError => e
        DabinFurniture.log("상부장 미리보기 오류: #{e.class}: #{e.message}")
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
        o = Upper.opts
        res = tool.result
        w, h, d = tool.size
        n = res[:info][:n].to_i
        { w: w.round(1), h: h.round(1), d: d.round(1), ghost: tool.ghost?, n: n, nf: res[:info][:nf].to_i, auto: o[:n].zero?, half: o[:half], mould: o[:mould],
          ep_l: o[:ep_l], ep_r: o[:ep_r], hood_file: File.exist?(o[:hood_path]) ? File.basename(o[:hood_path]) : '',
          hauto: (o[:hauto] && res[:info][:mods].any? { |q| q[:hood] } && res[:notes].any? { |t| t.include?('인덕션') }) ? 1 : 0,
          # 후드가 인덕션에 자동으로 맞춰져 있을 때는 그 자리(통·좌우)를 통 구성에도 그대로 실어 보낸다 → 그 상태에서 손으로 옮기면 거기서부터 움직인다
          mods: (0...n).map { |k| mm = o[:mods][k] || Upper.fix({}); im = res[:info][:mods][k]; o[:hauto] && im ? mm.merge('hood' => (im[:hood] ? (im[:chim] || 1) : 0), 'hx' => im[:hoff].to_i) : mm }, info: res[:info],
          parts: res[:parts].map { |q| [q[1].to_s] + q[2, 6].map { |v| v.round(1) } }, notes: DabinFurniture::Hub.door_notes(res[:parts]) + res[:notes], error: res[:error] }
      end

      def self.push(tool)
        return unless @dlg && @dlg.visible?
        @dlg.execute_script("setState(#{state(tool).to_json})")
      rescue StandardError => e
        DabinFurniture.log("상부장 설정창 오류: #{e.class}: #{e.message}")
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
.line>b{width:54px;font-weight:normal;color:#4a5564}
.num{min-width:36px;text-align:center;font-weight:bold;font-size:14px}
label{display:inline-flex;align-items:center;gap:5px;margin-right:12px}
#notes{font-size:12.5px;line-height:1.6;color:#4a5564}
#notes .err{color:#d03a2e;font-weight:bold}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
#{DabinFurniture::Hub.tabs_html('upper')}
<div class="head">상부장<span id="size"></span></div>
<div class="pic"><svg id="pic" width="680" height="250" viewBox="0 0 680 250"></svg></div>
<div class="row">
  <div class="box"><h4 id="selttl"></h4>
    <div class="line"><b>통 순서</b><div class="chips"><button onclick="swap(-1)">◀ 왼쪽으로</button><button onclick="swap(1)">오른쪽으로 ▶</button></div></div>
    <div class="line"><b>선반</b><div class="chips"><button onclick="bump(-1)">−</button><span class="num" id="sh"></span><button onclick="bump(1)">+</button></div></div>
    <div class="line"><b>후드</b><div class="chips" id="hood"></div></div>
    <div class="line" id="hxrow"><b>후드 위치</b><div class="chips"><button onclick="hmove(-1)">◀</button><span class="num" id="hx" style="min-width:120px"></span><button onclick="hmove(1)">▶</button><button onclick="hmove(0)">가운데</button></div></div>
  </div>
  <div class="box"><h4>통 수</h4>
    <div class="chips"><button onclick="sketchup.step(-1)" title="통 하나 빼기 (← 키)">−</button><b id="cn" style="min-width:130px;text-align:center;font-size:14px"></b><button onclick="sketchup.step(1)" title="통 하나 추가 (→ 키)">+</button><button id="cauto" onclick="sketchup.auto()" title="가로에 맞춰 자동으로 채우기">자동</button></div>
    <div class="line" style="margin-top:8px"><b>반통</b><div class="chips"><button id="hadd" onclick="send({half:(S.half=='none'?'r':'none')})" title="문 한 짝짜리 반통을 끝에 넣습니다. 그림에서 반통을 반대쪽으로 끌면 그쪽 끝으로 갑니다"></button></div></div>
    <h4 style="margin-top:10px">위 몰딩</h4><div class="chips" id="mould"></div>
    <h4 style="margin-top:10px">옆 마감</h4><label><input type="checkbox" id="ep_l"> 왼쪽 EP</label><label><input type="checkbox" id="ep_r"> 오른쪽 EP</label>
  </div>
</div>
<div class="row"><div class="box"><div id="notes"></div></div></div>
<div class="foot"><button onclick="sketchup.change(JSON.stringify({reset:1}))" style="margin-right:auto" title="통 구성을 처음 상태로 되돌립니다 (손잡이·몰딩·EP 같은 설정은 그대로)">초기화</button><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="mk()">만들기</button></div>
<script>
var MOULDS=#{MOULDS.to_json},HALVES=#{HALVES.to_json},S=null,SEL=0;
function el(i){return document.getElementById(i);}
function send(x){var v={mods:S.mods,mould:S.mould,half:S.half};if(x)for(var k in x)v[k]=x[k];sketchup.change(JSON.stringify(v));}
function cur(){return S.mods[SEL]||S.mods[0];}
function hmove(by){var m=cur(),im=(S.info.mods||[])[SEL]||{},L=im.hlim||0,v=by==0?0:(im.hoff||0)+by*10;m.hx=Math.max(-L,Math.min(L,v));send({hman:1});}
// 통을 고르고 Delete 를 누르면 그 통을 뺀다 (남은 통이 그 자리를 나눠 채운다). 반통을 빼면 반통이 없어진다. 마지막 한 통은 빼지 않는다
document.addEventListener('keydown',function(e){if(e.key!='Delete'||!S)return;if(/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName))return;
  var ms=(S.info&&S.info.mods)||[];if(ms.length<2||SEL<0||SEL>=S.mods.length)return;e.preventDefault();
  var hi=-1;for(var q=0;q<ms.length;q++){if((ms[q].x[1]-ms[q].x[0])<S.info.mw-1)hi=q;}
  var i=SEL;S.mods.splice(i,1);if(SEL>=S.mods.length)SEL=S.mods.length-1;
  if(i==hi&&S.half!='none')send({half:'none'});else send({n:S.nf-1});});
function swap(by){var j=SEL+by;if(j<0||j>=S.mods.length)return;var t=S.mods[SEL];S.mods[SEL]=S.mods[j];S.mods[j]=t;SEL=j;send();}
function bump(by){var m=cur();m.sh=Math.max(0,Math.min(4,(m.sh||0)+by));send();}
function chips(id,list,val,fn){var h='';list.forEach(function(q){h+='<button data-k="'+q[0]+'" class="'+(String(q[0])==String(val)?'on':'')+'">'+q[1]+'</button>';});el(id).innerHTML=h;
  Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});}
function pic(){var o='',W=S.w,H=S.h,k=Math.min(640/W,190/H),x0=(680-W*k)/2,by=215,f=S.info||{};
  function R(a,b,z0,z1,fill,st,sw,ex){return '<rect x="'+(x0+a*k)+'" y="'+(by-z1*k)+'" width="'+Math.max((b-a)*k,0.6)+'" height="'+Math.max((z1-z0)*k,0.6)+'" fill="'+fill+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||0.7)+'" '+(ex||'')+'/>';}
  o+='<rect x="0" y="0" width="680" height="250" rx="8" fill="#eceef2"/>';
  (f.mods||[]).forEach(function(m){if(m.chim){var a=m.gap[0],b=m.gap[1],c=(a+b)/2,P=function(x,z){return (x0+x*k)+','+(by-z*k);};
      o+=R(a,b,0,33,'#f4f4f2','#6a6f77',1.1);o+='<polygon points="'+P(a,33)+' '+P(b,33)+' '+P(c+125,193)+' '+P(c-125,193)+'" fill="#f4f4f2" stroke="#6a6f77" stroke-width="1.1"/>';o+=R(c-112,c+112,193,H,'#f4f4f2','#6a6f77',1.1);
      o+='<text x="'+(x0+c*k)+'" y="'+(by-H*0.55*k+4)+'" font-size="10.5" font-weight="bold" fill="#3a3f47" text-anchor="middle">침니</text><text x="'+(x0+c*k)+'" y="'+(by-H*0.55*k+17)+'" font-size="10.5" font-weight="bold" fill="#3a3f47" text-anchor="middle">'+(m.chim==3?900:600)+'</text>';return;}
    o+=R(m.x[0],m.x[1],20,f.hb||H,'#fbfbf9','#5d6877',0.8);if(m.hood){var hc=m.hxc;o+=R(hc-299,hc+299,20,165,'#e3e5e8','#6a6f77',1.2);o+='<text x="'+(x0+hc*k)+'" y="'+(by-92*k+4)+'" font-size="10.5" font-weight="bold" fill="#3a3f47" text-anchor="middle">후드 IB60</text>';}});
  (S.parts||[]).forEach(function(p){if(p[0]=='ep')o+=R(p[1],p[2],p[5],p[6],'#e1dfd8','#5d6877');if(p[0]=='mould')o+=R(p[1],p[2],p[5],p[6],'#dcd9d0','#5d6877');});
  (S.parts||[]).forEach(function(p){if(p[0]!='body')return;if((p[2]-p[1])>30&&(p[6]-p[5])>30)return;o+=R(p[1],p[2],p[5],p[6],'#e9e7e1','#5d6877',0.6);});
  (f.fills||[]).forEach(function(d){o+=R(d[0],d[1],d[2],d[3],'#c9ccd2','#5d6877',1);o+='<text x="'+(x0+(d[0]+d[1])/2*k)+'" y="'+(by-(d[2]+d[3])/2*k+4)+'" font-size="10.5" font-weight="bold" fill="#3a3f47" text-anchor="middle">코너</text>';});
  (f.doors||[]).forEach(function(d){o+=R(d[0],d[1],d[2],d[3],'#1f64d6','#1f64d6',1,'fill-opacity="0.05" stroke-dasharray="5 4"');});
  (f.swings||[]).forEach(function(d){var hx=d[4]?d[0]:d[1],ox=d[4]?d[1]:d[0],Q=function(x,z){return (x0+x*k)+','+(by-z*k);};      // 문 열리는 방향: 점선이 모이는 쪽이 경첩 쪽
    o+='<polyline points="'+Q(ox,d[3])+' '+Q(hx,(d[2]+d[3])/2)+' '+Q(ox,d[2])+'" fill="none" stroke="#d7462a" stroke-width="1.1" stroke-dasharray="5 4" style="pointer-events:none"/>';});
  (f.mods||[]).forEach(function(m,i){var on=i==SEL;o+='<rect data-i="'+i+'" x="'+(x0+m.x[0]*k)+'" y="'+(by-H*k)+'" width="'+((m.x[1]-m.x[0])*k)+'" height="'+(H*k)+'" fill="#1f64d6" fill-opacity="'+(on?0.07:0)+'" stroke="'+(on?'#1f64d6':'none')+'" stroke-width="2.4" style="cursor:pointer"/>';
    o+='<text x="'+(x0+(m.x[0]+m.x[1])/2*k)+'" y="'+(by+17)+'" font-size="12" font-weight="bold" fill="'+(on?'#1f64d6':'#4a5564')+'" text-anchor="middle">'+(m.chim?'후드 · '+Math.round(m.gap[1]-m.gap[0]):(i+1)+'통'+((m.x[1]-m.x[0])<f.mw-1?'(반)':'')+' · '+Math.round(m.x[1]-m.x[0]))+'</text>';});
  o+='<text x="340" y="'+(by+31)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">전체 '+Math.round(W)+' × '+Math.round(H)+' — 통을 누르면 그 통의 선반·후드를 바꿉니다 · Delete = 그 통 빼기 (점선 = 문)</text>';
  o+='<rect id="mk" x="0" y="'+(by-H*k-4)+'" width="4" height="'+(H*k+8)+'" rx="2" fill="#f08a24" style="display:none;pointer-events:none"/>';PG={x0:x0,k:k};
  (S.parts||[]).forEach(function(p){if(p[0]!='door'||p[2]-p[1]<80||p[6]-p[5]<60)return;o+='<text x="'+(x0+(p[1]+p[2])/2*k)+'" y="'+(by-(p[5]+p[6])/2*k+(p[6]-p[5]>400?-14:4))+'" font-size="10.5" font-weight="bold" fill="#1857c2" text-anchor="middle" style="pointer-events:none">'+Math.round(p[2]-p[1])+'</text>';});
  el('pic').innerHTML=o;}
// 통을 끌어서 다른 통 사이로 옮긴다 (하부장처럼). 그냥 누르면 그 통(칸)을 고른다
var PG=null,DRAG=null;
function svgX(e){var sv=el('pic'),p=sv.createSVGPoint();p.x=e.clientX;p.y=e.clientY;return p.matrixTransform(sv.getScreenCTM().inverse()).x;}
function modAt(x){var ms=(S&&S.info&&S.info.mods)||[];for(var i=0;i<ms.length;i++){if(x>=PG.x0+ms[i].x[0]*PG.k&&x<PG.x0+ms[i].x[1]*PG.k)return i;}return -1;}
function dropAt(x){var i=modAt(x);if(i<0||!DRAG)return null;var m=S.info.mods[i],mid=PG.x0+(m.x[0]+m.x[1])/2*PG.k,pos=x<mid?i:i+1;return {lx:pos==i?m.x[0]:m.x[1],to:pos>DRAG.i?pos-1:pos};}
el('pic').onmousedown=function(e){if(!PG||!S)return;var i=modAt(svgX(e));if(i<0)return;var t=e.target;DRAG={i:i,c:(t&&t.getAttribute&&t.getAttribute('data-c'))||'a',x:e.clientX,mv:false};e.preventDefault();};
document.addEventListener('mousemove',function(e){if(!DRAG)return;if(Math.abs(e.clientX-DRAG.x)>6)DRAG.mv=true;var mk=el('mk');if(!mk)return;var d=DRAG.mv?dropAt(svgX(e)):null;
  if(d&&d.to!=DRAG.i){mk.setAttribute('x',PG.x0+d.lx*PG.k-2);mk.style.display='';el('pic').style.cursor='grabbing';}else{mk.style.display='none';}});
document.addEventListener('mouseup',function(e){if(!DRAG)return;var g=DRAG,d=g.mv?dropAt(svgX(e)):null;DRAG=null;el('pic').style.cursor='';
  var hq=-1,mq=(S.info&&S.info.mods)||[];if(S.half!='none'){for(var q=0;q<mq.length;q++){if((mq[q].x[1]-mq[q].x[0])<S.info.mw-1)hq=q;}}
  if(d&&d.to!=g.i&&g.i==hq){var side=(d.to<mq.length/2)?'l':'r',mm=S.mods.splice(g.i,1)[0];if(side=='l')S.mods.unshift(mm);else S.mods.push(mm);SEL=(side=='l')?0:S.mods.length-1;send({half:side});}      // 반통을 끌면 그쪽 끝으로 간다
  else if(d&&d.to!=g.i&&g.i<S.mods.length&&d.to<S.mods.length){var m=S.mods.splice(g.i,1)[0];S.mods.splice(d.to,0,m);SEL=d.to;if(typeof SELC!='undefined')SELC='a';send();}
  else{SEL=g.i;if(typeof SELC!='undefined')SELC=g.c;setState(S);}});

function setState(s){S=s;if(SEL>=s.mods.length)SEL=s.mods.length-1;if(SEL<0)SEL=0;var m=cur();
  el('size').textContent=s.ghost?'예시 크기 — 박스 앞면을 클릭하면 그 자리에 만듭니다':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);
  el('selttl').textContent=(SEL+1)+'통 (그림에서 통을 눌러 고릅니다)';
  var im=(s.info.mods||[])[SEL]||{};el('sh').textContent=m.sh+(im.ns!=m.sh?' → '+im.ns:'');
  el('hxrow').style.display=im.hood?'flex':'none';el('hx').textContent=s.hauto?'인덕션에 맞춤':!im.hoff?'가운데':(im.hoff<0?'왼쪽으로 ':'오른쪽으로 ')+Math.abs(im.hoff);
  chips('hood',[[0,'없음'],[1,'하츠 IB60S-HZ(D) 하이드 600'],[2,'하츠 침니 화이트 600'],[3,'하츠 침니 화이트 900']],m.hood||0,function(v){v=+v;
    if(v>=2)S.mods.forEach(function(q){if(q!==m&&q.hood>=2)q.hood=0;});          // 침니 후드는 한 대만
    var auto=s.hauto&&im.hood&&v>0;m.hood=v;send(auto?{hk:v}:(v>0?{hman:1,hk:v}:{hman:1}));});          // 인덕션에 맞춰진 후드의 종류만 바꾸면 자동 맞춤은 그대로 둔다
  el('cn').textContent=s.nf+'통'+(s.half!='none'?' + 반통':'')+' · 한 통 '+Math.round(s.info.mw);el('cauto').className=s.auto?'on':'';
  el('hadd').textContent=(s.half=='none')?'+ 반통 추가':'− 반통 빼기';el('hadd').className=(s.half=='none')?'':'on';
  var ml=[];for(var k2 in MOULDS)ml.push([k2,MOULDS[k2]]);chips('mould',ml,s.mould,function(v){send({mould:v});});
  el('ep_l').checked=s.ep_l;el('ep_r').checked=s.ep_r;
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});el('notes').innerHTML=n;pic();}
var SENT=false;function mk(){if(SENT)return;SENT=true;sketchup.apply();setTimeout(function(){SENT=false;},1500);}
document.addEventListener('keydown',function(e){if(e.target.tagName=='INPUT')return;if(e.key=='ArrowLeft'){sketchup.step(-1);e.preventDefault();}if(e.key=='ArrowRight'){sketchup.step(1);e.preventDefault();}if(e.key=='Enter'){e.preventDefault();if(!e.repeat)mk();}});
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
        if v['reset'].to_i == 1                                     # 초기화: 통 구성만 처음으로 (통 수 자동 · 반통 없음 · 통마다의 선반·후드 구성 기본). 몰딩·EP 는 그대로
          Sketchup.write_default(DICT, 'up_mods', '[]'); Sketchup.write_default(DICT, 'up_n', 0); Sketchup.write_default(DICT, 'up_half', 'none'); Sketchup.write_default(DICT, 'up_hood_auto', 1)
          return
        end
        Sketchup.write_default(DICT, 'up_mods', v['mods'].map { |m| Upper.fix(m) }.to_json.gsub('"', "'")) if v['mods'].is_a?(Array)
        Sketchup.write_default(DICT, 'up_mould', v['mould'].to_s) if MOULDS.key?(v['mould'].to_s)
        Sketchup.write_default(DICT, 'up_half', v['half'].to_s) if HALVES.key?(v['half'].to_s)
        Sketchup.write_default(DICT, 'up_n', [[v['n'].to_i, 1].max, 12].min) if v.key?('n')
        Sketchup.write_default(DICT, 'up_hood_kind', v['hk'].to_i) if (1..3).include?(v['hk'].to_i)          # 마지막에 고른 후드 종류 (인덕션에 자동으로 맞출 때 이 종류로 넣는다)
        Sketchup.write_default(DICT, 'up_hood_auto', 0) if v['hman'].to_i == 1      # 후드를 손으로 켜고 끄거나 옮겼다: 그때부터는 손으로 정한 대로      # 통을 Delete 로 뺐을 때: 남은 통 수로
        %w[ep_l ep_r].each { |k| Sketchup.write_default(DICT, "up_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
      end

      def self.show(tool)
        close
        Sketchup.write_default(DICT, 'up_n', 0) unless tool.ghost? || (tool.instance_variable_get(:@box) || {})[:edit]      # 새 박스는 가로에 맞춰 자동으로 채운다 (만들어 둔 상부장을 고칠 때는 그때 통 수 그대로)
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구', preferences_key: 'DabinFurnitureUpper2', width: 730, height: 760, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('change') do |_ctx, json|
          store(json)
          tool.changed
        end
        dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }      # 설정창에서 스페이스를 눌러도 선택 도구로 간다
        dlg.add_action_callback('step') { |_ctx, by| tool.step(by.to_i) }
        dlg.add_action_callback('auto') do |_ctx|
          Sketchup.write_default(DICT, 'up_n', 0)
          Sketchup.write_default(DICT, 'up_half', 'none')            # 자동: 반통도 알아서 (문짝 폭이 고르게 나오도록 계산한다)
          tool.changed
        end
        dlg.add_action_callback('pick') do |_ctx|
          path = UI.openpanel('후드 소스 고르기 (.skp)', File.dirname(Upper.opts[:hood_path].to_s), 'SketchUp 파일|*.skp||')
          if path && File.exist?(path)
            Sketchup.write_default(DICT, 'up_hood_path', path.tr('\\', '/'))
            tool.changed
          end
        end
        dlg.add_action_callback('apply') { |_ctx| tool.commit }
        dlg.add_action_callback('cancel') { |_ctx| tool.cancel }
        dlg.set_html(html(tool))
        dlg.set_on_closed { tool.closed }
        DabinFurniture::Hub.present(dlg)
      end
    end

    Swing.unwatch if defined?(Sketchup) && Sketchup.respond_to?(:active_model)
  end
end
