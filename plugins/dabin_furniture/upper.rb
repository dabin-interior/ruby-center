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
    HANDLES = { 'drop' => '손잡이 없음', 'knob' => '화이트 원형 꼭지 손잡이 30', 'pull' => '화이트 ㄷ자 손잡이 96' }.freeze unless const_defined?(:HANDLES)      # 여는 방법: 문이 내려와 밑을 잡는다 · 원형 · ㄷ자
    DROP = 20.0        # 문이 통 밑으로 내려오는 길이 (손 거는 자리)
    MH = 60.0          # 위 몰딩 높이 (예전 값 · 지금은 calc 의 mh 를 쓴다: 속몰딩 30 · 몰딩 40)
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
        side: Sketchup.read_default(DICT, 'up_side', 'ep').to_s == 'sur' ? 'sur' : 'ep',      # 양쪽 마감 종류: ep = EP · sur = 서라운딩(폭 60 테)
        handle: (HANDLES.key?(Sketchup.read_default(DICT, 'up_handle', 'drop').to_s) ? Sketchup.read_default(DICT, 'up_handle', 'drop').to_s : 'drop'),
        cno: Sketchup.read_default(DICT, 'up_cno', '0').to_s == '1',      # 코너 ㄱ자 선반: 코너에서 만나는 두 장의 속을 터서 한 통으로 쓴다 (코너 쪽 문은 한 짝씩, 코너 반대쪽 옆판에 달린다)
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
      h -= 10.0 if o[:mould].to_s == 'none' && h > 310.0          # 무몰딩: 장 전체가 천장에서 10 떠 있다
      out = { parts: [], hoods: [], cuts: [], hinges: [], notes: [], error: nil, info: {} }
      swings = []
      pt = out[:parts]
      cl = o[:cl]; cr = o[:cr]                                   # 코너 (sense 가 찾는다): { t: :butt, x: } = 옆 장 앞에서 시작 · { t: :blind, bw: } = 옆 장에 가려지는 멍장
      epl = o[:ep_l] && cl.nil?; epr = o[:ep_r] && cr.nil?
      # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝은 EP 자리에 폭 = 반지름인 둥근 기둥이 선다
      rndl, rndr, rad = DabinFurniture.rounds(o)
      rndl &&= epl; rndr &&= epr
      sur = o[:side].to_s == 'sur'                               # 양쪽 마감 = 서라운딩: 끝에 EP 대신 문 면에 폭 60 짜리 테가 선다 (통은 그 안쪽에서 시작)
      rndl = rndr = false if sur
      ewl = sur ? 60.0 : (rndl ? rad : ET); ewr = sur ? 60.0 : (rndr ? rad : ET)
      x0 = epl ? ewl : 0.0; x1 = w - (epr ? ewr : 0.0)
      df = dd; dc = df - DT - BUMP
      # 코너 구조 (실제 싱크대처럼): 통끼리 바로 붙는다. 문 면에는 휠라 한 쪽씩만 붙어 안쪽 모서리에서 ㄱ자로 만난다.
      #   la/rb = 휠라가 시작하는 자리 · ca/cb = 끝 통의 옆판이 가는 자리 · 문은 x0..x1 에서 나눈다
      back = DT + BUMP                                           # 문 면에서 통 앞까지
      la = x0; rb = x1; ca = x0; cb = x1
      sa = 0.0; sb = w                                           # 이 장이 실제로 차지하는 범위 (옆 장이 코너를 찾을 때 쓴다)
      # 코너 ㄱ자 선반(cno): 휠라 없이 두 문이 안쪽 모서리에서 맞닿는다 — 벽까지 간 장(blind)의 문이 모서리 끝(옆 장 문 뒷면 자리)까지 가고,
      #   옆 장 앞에서 시작하는 장(butt)의 문은 그 문 앞면에서 틈(GAP)만큼 띄우고 멈춘다
      cno = o[:cno] ? true : false
      if cl
        # 코너를 활용하지 않을 때: 벽까지 간 장(blind)의 문 면에 코너 EP 한 장이 벽에서 옆 장 문 면까지 서고, 옆 장(butt)은 온전한 통으로 그 EP 앞면에서 시작한다 (휠라 없음)
        if cl[:t] == :butt then sa = [cl[:x].to_f, 0.0].max; la = sa; ca = cno ? sa - back : sa; x0 = sa
        else la = cl[:bw].to_f - back; ca = 0.0; x0 = cno ? cl[:bw].to_f - DT - GAP : cl[:bw].to_f
        end
      end
      if cr
        if cr[:t] == :butt then sb = w - [cr[:x].to_f, 0.0].max; rb = sb; cb = cno ? sb + back : sb; x1 = sb
        else rb = w - cr[:bw].to_f + back; cb = w; x1 = cno ? w - cr[:bw].to_f + DT + GAP : w - cr[:bw].to_f
        end
      end
      out[:span] = [sa, sb]
      if h < 300.0 then out[:error] = '박스가 낮습니다 (높이 300 이상).'
      elsif x1 - x0 < 250.0 then out[:error] = (cl || cr) ? '코너를 빼면 남는 가로가 250 보다 좁습니다.' : '박스가 좁습니다 (가로 250 이상).' + DabinFurniture.round_hint(rndl, rndr, rad)
      elsif dd < 200.0 then out[:error] = '박스가 얕습니다 (깊이 200 이상).'
      end
      return out if out[:error]
      ml = o[:mould]
      mh = ml == 'in' ? 30.0 : 40.0                               # 위 몰딩 높이: 속몰딩 30 (문 위로 20 보이고 문이 10 덮는다) · 몰딩 40
      hb = ml == 'none' ? h : h - mh                              # 통 윗면 (몰딩이 있으면 몰딩 밑)
      dtop = { 'none' => h - 2.0, 'in' => h - 20.0, 'surround' => h - mh - GAP }[ml]
      epb = DabinFurniture.respond_to?(:ep_back?) && DabinFurniture.ep_back?      # EP 를 문 뒤에 두면 EP 는 문 뒤에서 끝나고, 문이 EP 앞날까지 덮는다
      epd = epb ? df - DT - 2.0 : df
      epm = epb ? 2.0 - ET : GAP
      epml = (rndl || sur) ? GAP : epm; epmr = (rndr || sur) ? GAP : epm           # 둥근 EP 는 늘 문 앞선까지 나온다 (문이 덮지 않는다)
      pt << (rndl ? ['EP(왼쪽) 라운드', :ep, 0.0, ewl, 0.0, df, 0.0, h, DabinFurniture.round_mark(:l, rad)] : ['EP(왼쪽)', :ep, 0.0, ET, 0.0, epd, 0.0, h]) if epl && !sur
      pt << (rndr ? ['EP(오른쪽) 라운드', :ep, w - ewr, w, 0.0, df, 0.0, h, DabinFurniture.round_mark(:r, rad)] : ['EP(오른쪽)', :ep, w - ET, w, 0.0, epd, 0.0, h]) if epr && !sur
      pt << ['서라운딩(왼쪽)', :mould, 0.0, 60.0, df - DT, df, 0.0, h] if epl && sur
      pt << ['서라운딩(오른쪽)', :mould, w - 60.0, w, df - DT, df, 0.0, h] if epr && sur
      # 코너 활용(ㄱ자 한 통): 두 장의 몰딩이 안쪽 모서리에서 빈틈없이 ㄱ자로 만나게 한다 (벽까지 가는 장이 모서리 칸을 채우고, 옆 장이 그 앞면에 붙는다)
      mi = ml == 'in' ? 18.0 : 0.0
      mla = la; mrb = rb
      if cno && cl then mla = cl[:t] == :blind ? cl[:bw].to_f - DT - mi : sa - (ml == 'in' ? DT : 0.0) end
      if cno && cr then mrb = cr[:t] == :blind ? w - cr[:bw].to_f + DT + mi : sb + (ml == 'in' ? DT : 0.0) end
      pt << ['속몰딩', :mould, mla, mrb, df - DT - 18.0, df - DT, h - mh, h] if ml == 'in'
      pt << ['서라운딩 몰딩', :mould, mla, mrb, df - DT, df, h - mh, h] if ml == 'surround'
      # (윗면 막음 판은 넣지 않는다 — 실제 상부장 설치에는 없는 판)
      fills = []
      [[cl, '왼쪽', la, x0], [cr, '오른쪽', x1, rb]].each do |c, side, a, b|
        next unless c
        if cno
          out[:notes] << (c[:t] == :butt ? "#{side} 끝: 코너 ㄱ자 — 휠라 없이, 이 장의 코너 문은 옆 장 문 앞에서 #{GAP.round} 띄우고 멈춥니다 (이 문을 먼저 엽니다)." : "#{side} 끝: 코너 ㄱ자 — 휠라 없이, 이 장의 코너 문이 모서리 끝까지 갑니다 (옆 장 코너 문이 이 문 끝을 덮습니다).")
          next
        end
        ftop = ml == 'surround' ? h - mh : h                                  # 코너 EP 는 맨 위까지 (서라운딩이면 몰딩 밑에 딱 붙게) - 코너 위가 비지 않게
        if c[:t] == :blind
          ea, eb = side == '왼쪽' ? [0.0, c[:bw].to_f] : [w - c[:bw].to_f, w]
          pt << ["코너 EP(#{side})", :ep, ea, eb, df - DT, df, 0.0, ftop]      # 문 면에 서는 한 장: 가려지는 자리(멍장) 앞을 막고, 안쪽 모서리의 문 사이 마감도 된다
          fills << [ea, eb, 0.0, ftop]
          out[:notes] << "#{side} 끝: 코너 — 통과 선반은 벽까지 가서 코너 쪽 문을 열면 안쪽까지 씁니다. 옆 상부장에 가려지는 #{c[:bw].round} 은 코너 EP 한 장으로 막습니다."
        else
          out[:notes] << "#{side} 끝: 코너 — 온전한 통으로 옆 상부장의 코너 EP 앞에서 시작합니다 (휠라 없음)."
        end
      end
      half = %w[l r].include?(o[:half].to_s) ? o[:half].to_s : nil
      # 코너에서 벽까지 가는 장: 코너 쪽 통은 '가려지는 폭 + 문 한 짝' 이 한 통이다 (문 한 짝짜리 통) — 문 두 짝짜리 통에 가려지는 폭까지 붙으면 한 통 반이 된다
      fl = cl && cno; fr = cr && cno      # 코너 활용(ㄱ자 한 통): 두 장 모두 코너 쪽이 문 한 짝짜리 통이고, 그 사이 옆판을 터서 한 통으로 쓴다
      uh = half ? true : false                                   # 설정창에서 '반통 추가'를 눌러 두었다
      half = (fl ? 'l' : 'r') if fl || fr
      both = (fl && fr) || ((fl || fr) && uh)                    # 코너 쪽이 이미 문 한 짝짜리(반통)인 장에서 반통을 추가하면 반대쪽 끝에 붙는다
      nf = count(o.merge(half: half.to_s), x1 - x0)
      hx2 = (half ? 0.5 : 0.0) + (both ? 0.5 : 0.0)
      nf -= 1 while (fl || fr) && o[:n].to_i < 1 && nf > 1 && (x1 - x0) / (nf + hx2) <= 620.0      # (자동일 때) 코너 쪽 문 한 짝이 너무 좁아지지 않게: 통 수를 줄여 문 폭을 맞춘다
      nf += 1 while (fl || fr) && (x1 - x0) / (nf + hx2) / 2.0 > 600.0      # 코너 활용: 코너 쪽 통은 문 한 짝(600 까지)이어야 한다 → 통 수가 너무 적으면 맞는 수까지 늘린다
      unit = (x1 - x0) / (nf + hx2)
      ws = Array.new(nf, unit)
      ws.unshift(unit / 2.0) if half == 'l' || both
      ws.push(unit / 2.0) if half == 'r' || both
      # 구석까지 가는 장 (코너 EP · 코너 활용 아님): 코너 통은 늘 문 두 짝 (가려지는 폭 + 문 두 짝 = 한 통 반, 코너 쪽 문은 경첩대에 단다).
      #   그래서 이 장은 문 수로 나눈다 — 문 폭을 모두 같게, 코너에서부터 두 짝씩 한 통으로 묶고, 한 짝이 남으면 코너 반대쪽 끝에 반통
      bl = cl && cl[:t] == :blind && !cno; br = cr && cr[:t] == :blind && !cno
      ah = false; qdn = nil; qws = nil
      if bl || br
        area = x1 - x0
        dq = o[:n].to_i < 1 ? ws.sum { |v| v > 600.0 ? 2 : 1 } : 2 * nf + (uh ? 1 : 0)
        dq += 1 while area / dq > 560.0
        dq -= 1 while dq > 1 && area / dq < 250.0
        dwq = area / dq
        if dq >= 2
          nf = dq / 2
          full = Array.new(nf, 2.0 * dwq)
          ws = if dq.even? then full
               elsif bl && br then full[0, (nf + 1) / 2] + [dwq] + full[(nf + 1) / 2..-1].to_a
               elsif bl then full + [dwq]
               else [dwq] + full
               end
          half = dq.odd? ? (bl && !br ? 'r' : 'l') : nil
          both = false
          unit = 2.0 * dwq
          ah = dq.odd? && !uh
          qws = ws; qdn = ws.map { |v| v > 1.5 * dwq ? 2 : 1 }
        end
      end
      out[:notes] << '코너 쪽 통은 문 한 짝짜리입니다 (옆 상부장에 가려지는 폭 + 문 한 짝 = 한 통).' if fl || fr
      # 아래에 인덕션이 있으면 (자동일 때) 후드 통을 인덕션 가운데에 오게 놓고, 그 왼쪽·오른쪽 남은 자리를 나머지 통이 나눠 채운다.
      #   통을 똑같은 폭으로만 나누면 통 경계 때문에 후드가 인덕션 가운데로 못 간다 (통 안에서 후드가 움직일 수 있는 폭이 몇 cm 뿐이라서)
      ck = o[:cook] ? o[:cook].to_f : nil
      ck = nil unless ck && ck > x0 && ck < x1
      mwi = unit                                                   # 설정창이 '반통'을 가려내는 기준 폭
      grid = nil
      nf0 = nf; half0 = half                                       # 고른 통 수 · 반통 (아래에서 후드에 맞추며 바뀌기 전 값)
      # 후드 통(문 두 짝)을 인덕션 가운데에 놓고, 왼쪽·오른쪽 남은 자리를 문 폭이 가장 고르게 나오는 문 수로 나눈다.
      #   문 두 짝씩 한 통으로 묶고, 문이 한 짝 남으면 그 끝에 반통(문 한 짝)이 생긴다. want = 문 수를 정했을 때 (없으면 문 수도 알아서)
      even_grid = lambda do |want|
        ga = ck - x0; gb = x1 - ck
        wt = (x1 - x0) / (want ? want.to_f : 2.0 * nf)             # 보통 문 폭
        best = nil
        nmax = [((x1 - x0) / 310.0).floor, 24].min
        (0..nmax).each do |dl|                                      # 후드 통 왼쪽의 문 수
          (0..nmax).each do |dr|                                    # 후드 통 오른쪽의 문 수
            next if want && dl + dr + 2 != want
            next if (fl && dl.even?) || (fr && dr.even?)            # 코너 활용: 코너 쪽 끝은 늘 문 한 짝짜리 통 (두 장의 코너 문 두 짝이 한 통을 연다)
            next if (dl + dr + 2) * 310.0 > x1 - x0 + 1.0 || (dl + dr + 2) * 560.0 < x1 - x0 - 1.0
            # 후드 통의 문 폭 hh 를 정하면 왼쪽·오른쪽 문 폭이 정해진다. 세 폭이 가장 고른 hh 를 찾는다
            cands = [(ga + gb) / (dl + dr + 2.0)]
            cands << ga / (dl + 1.0) << gb / (dr + 1.0)
            cands << (ga * dr - gb * dl) / (dr - dl).to_f if want && dl != dr && dl.positive? && dr.positive?      # 왼쪽 문 = 오른쪽 문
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
        next nil unless best
        _sc, dl, dr, hh, wl, wr = best
        (dl.odd? ? [wl] : []) + Array.new(dl / 2, wl * 2.0) + [hh * 2.0] + Array.new(dr / 2, wr * 2.0) + (dr.odd? ? [wr] : [])
      end
      doors_n = nil                                                # 통 수(반통)를 손으로 정했을 때의 문 수
      if ck && half.nil? && o[:n].to_i < 1
        grid = even_grid.call(nil)                                 # 통 수 '자동'
      elsif ck && (o[:hk].to_i <= 1)
        # 통을 더하거나 반통을 붙여도: 후드는 인덕션 위 그대로, 문은 모두 고르게.
        #   ① 문을 모두 똑같은 폭으로 나눠도 후드가 인덕션 위에 들어가는 통이 있으면 그대로 (반통은 필요한 끝에 붙는다)
        #   ② 안 되면 후드 통을 인덕션 가운데에 놓고 양쪽 문 폭을 가장 고르게
        doors_n = 2 * nf0 + (half0 ? 1 : 0)
        u = (x1 - x0) / doors_n
        pats = if doors_n.even?
                 [Array.new(nf0, 2.0 * u), [u] + Array.new(nf0 - 1, 2.0 * u) + [u]]
               else
                 pl = [u] + Array.new(nf0, 2.0 * u); pr = Array.new(nf0, 2.0 * u) + [u]
                 half0 == 'l' ? [pl, pr] : [pr, pl]
               end
        pats = pats.select { |q| (!fl || q.first < 1.5 * u) && (!fr || q.last < 1.5 * u) }      # 코너 활용: 코너 쪽 끝이 문 한 짝짜리인 나눔만
        grid = pats.find do |wsq|
          k = (0...wsq.size).find { |q| a = x0 + wsq[0, q].sum; ck >= a && ck < a + wsq[q] }
          next false unless k && wsq[k] > 1.5 * u
          next false if wsq.any? { |v| v < 1.5 * u } && (u > 560.0 || u < 310.0)      # 반통은 문 한 짝 — 문 폭으로 맞는 크기일 때만
          lim = [(((wsq[k] - 2 * T - 598.0) / 2.0 - 2.0) / 10.0).floor * 10.0, 0.0].max
          (ck - (x0 + wsq[0, k].sum + wsq[k] / 2.0)).abs <= lim
        end
        unless grid
          grid = even_grid.call(doors_n)
          if grid
            dws = grid.flat_map { |v| v > 600.0 ? [v / 2.0, v / 2.0] : [v] }
            out[:notes] << "후드를 인덕션 위에 두면 이 통 수로는 문 폭이 똑같이 안 나옵니다 (#{dws.min.round} ~ #{dws.max.round}). 통을 하나 더하거나 빼면 고르게 맞는 수가 있습니다." if dws.max - dws.min > 5.0
          end
        end
        doors_n = nil unless grid
      end
      if grid
        ws = grid
        nf = ws.size
        mwi = ws.select { |v| v > 600.0 }.min || ws.min
        half = nil if doors_n                                      # 반통은 문 폭이 고르게 나오는 끝에 붙였다 (한쪽 · 양쪽)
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
      # 그래도 후드가 인덕션 가운데에 못 오는 나눔이면 (후드 통이 인덕션에서 치우쳐 있어 통 안에서 다 못 옮길 때) 어떻게든 가운데에 오게 다시 나눈다:
      #   후드 통을 인덕션에 맞춰 놓고, 끝까지 남는 자리가 좁으면 후드 통이 끝까지 가거나 (후드는 통 안에서 인덕션 위로) 그 옆에 문 한 짝짜리 작은 장(250 ~)을 둔다.
      #   인덕션이 끝에서 320 보다 가까우면 후드(598)가 장 밖으로 나가므로 맞출 수 없다 → 그때는 위에서 나눈 그대로 둔다.
      if ck && o[:hk].to_i <= 1
        kx = (0...ws.size).find { |k| a = x0 + ws[0, k].sum; ck >= a && ck < a + ws[k] }
        fit = kx && ws[kx] > 600.0 && begin
          lm = [(((ws[kx] - 2 * T - 598.0) / 2.0 - 2.0) / 10.0).floor * 10.0, 0.0].max
          (ck - (x0 + ws[0, kx].sum + ws[kx] / 2.0)).abs <= lm + 0.5
        end
        unless fit
          ga = ck - x0; gb = x1 - ck
          dn0 = 2 * nf0 + (half0 ? 1 : 0)
          wt = (x1 - x0) / dn0.to_f                                  # 고른 통 수대로일 때의 문 폭
          side = lambda do |r, cor = false|                                       # 인덕션에서 한쪽 끝까지(r)의 가능한 나눔: [후드 통이 그쪽으로 차지하는 길이, 문 수, 문 폭]
            list = []
            list << [r, 0, nil] if r >= 320.0 && r <= 800.0          # 후드 통이 끝까지
            (1..[(r / 250.0).floor, 16].min).each do |d|
              lo = d == 1 ? 250.0 : (cor ? 280.0 : 310.0)            # 좁은 문(250 ~ 310)은 작은 장 하나일 때만
              hi = cor && d == 1 ? 600.0 : 560.0                     # 코너 활용의 코너 통(문 한 짝)은 600 까지 — 그 사이 폭에서도 후드가 인덕션 위에 오게
              l = 320.0
              while l <= 560.01
                wq = (r - l) / d
                list << [l, d, wq] if wq >= lo - 0.01 && wq <= hi + 0.01
                l += 10.0
              end
            end
            list
          end
          best = nil
          rs = side.call(gb, fr ? true : false)
          side.call(ga, fl ? true : false).each do |la, dl, wl|
            rs.each do |lb, dr, wr|
              next if (fl && dl.even?) || (fr && dr.even?)          # 코너 활용: 코너 쪽 끝은 늘 문 한 짝짜리 통
              u = la + lb
              next if u < 640.0 || u > 1120.0
              hl = [(((u - 2 * T - 598.0) / 2.0 - 2.0) / 10.0).floor * 10.0, 0.0].max
              next if ((la - lb) / 2.0).abs > hl + 0.01
              ds = [u / 2.0]; ds << wl if wl; ds << wr if wr
              sc = (ds.max - ds.min) + (u / 2.0 - wt).abs * 0.25 + (dl + dr + 2 - dn0).abs * 15.0      # 문 폭이 고를수록 · 보통 문 폭에 가까울수록 · 고른 문 수에 가까울수록 좋다
              best = [sc, la, dl, wl, lb, dr, wr] if best.nil? || sc < best[0] - 0.001
            end
          end
          if best
            _sc, la, dl, wl, lb, dr, wr = best
            ws = (dl.odd? ? [wl] : []) + Array.new(dl / 2) { wl * 2.0 } + [la + lb] + Array.new(dr / 2) { wr * 2.0 } + (dr.odd? ? [wr] : [])
            nf = ws.size
            mwi = ws.select { |v| v > 600.0 }.min || ws.min
            half = nil
            doors_n = nil
            out[:notes] << '후드를 인덕션 가운데에 맞추려고 통을 다시 나눴습니다 (후드 통을 인덕션 위에 두고 나머지 문 폭을 가장 고르게).'
          end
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
          if o[:n].to_i >= 1 || half0                                # 통 수(반통)를 정했을 때도: 후드는 그 자리, 양쪽 문 폭이 가장 비슷하게 문 수를 나눈다
            dsum = 2 * (nf0 - 1) + (half0 ? 1 : 0)
            pick = nil
            (0..dsum).each do |dl|
              dr = dsum - dl
              next if (lr > 0.0) != dl.positive? || (rr > 0.0) != dr.positive?
              wl = dl.positive? ? lr / dl : nil; wr = dr.positive? ? rr / dr : nil
              next if [wl, wr].compact.any? { |v| v < 250.0 }
              sc = wl && wr ? (wl - wr).abs : 0.0
              pick = [sc, dl, dr] if pick.nil? || sc < pick[0] - 0.001
            end
            if pick
              pair = lambda do |reg, nd, outer_first|
                next [] unless nd.positive?
                dwid = reg / nd
                one = nd.odd? ? [dwid] : []
                outer_first ? one + Array.new(nd / 2, dwid * 2.0) : Array.new(nd / 2, dwid * 2.0) + one
              end
              chim[:lw] = pair.call(lr, pick[1], true); chim[:rw] = pair.call(rr, pick[2], false)
              chim[:nl] = chim[:lw].size; chim[:nr] = chim[:rw].size; chim[:k] = chim[:nl]
              chim[:hoff] = ga - ga0.call(chim[:nl], chim[:nr])[0]
              doors_n = dsum + 2
            end
          end
          off = (ck - (ga + hw / 2.0)).round
          out[:notes] << (off.abs <= 1 ? '후드를 아래 인덕션 가운데에 맞췄습니다.' : "후드를 인덕션 쪽으로 붙였지만 #{off.abs}mm 어긋납니다 (옆에 통이 들어갈 자리가 250 이 안 돼서).")
        else                                                       # 손으로: 그 통 자리(순서)에 놓고, '후드 위치'로 좌우로 옮긴다
          nl = kq; nr = nn - 1 - kq
          g0, u = ga0.call(nl, nr)
          hf = (0...nn).map { |i| i != kq && ws[i] < unit * 0.75 }      # 반통(문 한 짝)인 통 — 후드를 넣어도 반통은 반통, 온통은 문 두 짝 그대로 둔다
          dl = (0...kq).sum { |i| hf[i] ? 1 : 2 }; dr = (kq + 1...nn).sum { |i| hf[i] ? 1 : 2 }
          pd = 0.0
          if hf.any?
            pd = (x1 - x0 - hw - (nl > 0 ? ET : 0.0) - (nr > 0 ? ET : 0.0)) / (dl + dr)      # 문 한 짝 폭 (양쪽 모두 같게)
            g0 = x0 + dl * pd + (nl > 0 ? ET : 0.0); u = pd * 2.0
          end
          if nl + nr > 0 && u < 250.0
            out[:notes] << "침니 후드 #{hw.round} 을 넣으면 나머지 통이 250 보다 좁아집니다 (#{u.round}). 통 수를 줄여 주세요."
          else
            hl = nl > 0 && nr > 0 ? nl * (u - 250.0) : 0.0; hr = nl > 0 && nr > 0 ? nr * (u - 250.0) : 0.0
            hoff = [[(o[:mods][kq] || {})['hx'].to_f, -hl].max, hr].min
            ga = g0 + hoff
            chim = { k: nl, kind: kind, hw: hw, ga: ga, nl: nl, nr: nr, lr: (nl > 0 ? ga - x0 - ET : 0.0), rr: (nr > 0 ? x1 - ga - hw - ET : 0.0), hoff: hoff, hlim: ([hl, hr].max / 10.0).floor * 10.0, auto: false }
            if hf.any?
              chim[:lw] = (0...kq).map { |i| (hf[i] ? 1 : 2) * chim[:lr] / dl }
              chim[:rw] = (kq + 1...nn).map { |i| (hf[i] ? 1 : 2) * chim[:rr] / dr }
              chim[:dns] = (0...nn).map { |i| i == kq ? nil : (hf[i] ? 1 : 2) }
              chim[:fw] = pd * 2.0
            end
          end
        end
        if chim
          chim[:gb] = chim[:ga] + hw
          chim[:el] = chim[:nl] > 0 ? ET : 0.0; chim[:er] = chim[:nr] > 0 ? ET : 0.0
          ws = (chim[:lw] || Array.new(chim[:nl], chim[:nl] > 0 ? chim[:lr] / chim[:nl] : 0.0)) + [chim[:el] + hw + chim[:er]] + (chim[:rw] || Array.new(chim[:nr], chim[:nr] > 0 ? chim[:rr] / chim[:nr] : 0.0))
          half = nil
          nf = ws.size
          mwi = (ws[0, chim[:k]] + ws[chim[:k] + 1..-1].to_a).min || hw
          mwi = chim[:fw] if chim[:fw]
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
        # 코너 ㄱ자 선반: 옆 장 앞에서 시작하는 끝(butt)은 코너 쪽 옆판을 세우지 않는다 → 옆 장(벽까지 간 통)의 속과 이어져 ㄱ자 한 통이 된다
        #   문이 한 짝인 통(폭 600 까지)만 튼다 — 두 짝이면 코너 쪽 문의 경첩이 달릴 옆판이 있어야 해서 그대로 둔다
        opl = o[:cno] && mw <= 600.0 && k.zero? && cl && cl[:t] == :butt
        opr = o[:cno] && mw <= 600.0 && k == n - 1 && cr && cr[:t] == :butt
        # 코너 활용(ㄱ자 한 통)에서 벽까지 가는 장: 코너 쪽 옆판은 벽에 붙는 자리라, 옆 장의 뒷판과 같은 두께로 해서 속에서 한 면으로 이어지게 한다 (18 과 9 가 만나 턱이 지지 않게)
        thl = o[:cno] && k.zero? && cl && cl[:t] == :blind; thr = o[:cno] && k == n - 1 && cr && cr[:t] == :blind
        ia = opl ? qa : qa + (thl ? BACK : T); ib = opr ? qb : qb - (thr ? BACK : T)
        tag = "#{k + 1}통"
        hood = m['hood'] == 1
        zb = DROP                                                  # 통 밑면
        pt << ["#{tag} 옆판(왼쪽)", :body, qa, ia, 0.0, dc, zb, hb] unless opl || thl
        pt << ["#{tag} 옆판(오른쪽)", :body, ib, qb, 0.0, dc, zb, hb] unless opr || thr
        out[:cm] ||= [nil, nil]                                    # 코너 통의 안쪽 끝 (옆 장이 ㄱ자 한 통을 짤 때 읽는다)
        out[:cm][0] = ib if k.zero?
        out[:cm][1] = ia if k == n - 1
        # 코너 활용(ㄱ자 한 통): 벽까지 가는 장이 코너 통의 윗판 · 밑판 · 선반을 옆 장 코너 통 속까지 ㄱ자 한 장으로 짠다 (이음선 없이). 옆 장(opl · opr)은 그 판들을 넣지 않는다
        ex = thl ? cl[:ext].to_f : (thr ? cr[:ext].to_f : 0.0)
        ta = thl ? qa : ia; tb = thr ? qb : ib                     # ㄱ자 한 통의 윗판 · 밑판은 벽까지 간다 (뒷판이 그 사이에 끼는 것은 다른 통과 같다 → 뒤에서 본 모습이 통일된다)
        ell = lambda do |front, shelf = false|                     # front = 그 판의 앞날 (윗판 · 밑판 = dc, 선반 = dc - 20)
          next [] unless ex > front + 50.0
          [{ ell: (thl ? [(shelf ? ia : qa), front, front, ex] : [w - front, (shelf ? ib : qb), front, ex]) }]
        end
        one = (opl || opr)                                         # 옆 장의 코너 통: 윗판 · 밑판 · 선반 · 뒷판은 벽까지 가는 장이 ㄱ자로 짠다
        # 코너 통의 벽 쪽 면: 옆판 대신 뒷판과 같은 판 한 장이 옆 장 코너 통 끝까지 이어진다 (이음선 · 턱 없이)
        pt << ["#{tag} 뒷판(코너)", :back, (thl ? qa : ib), (thl ? ia : qb), BACK, (ex > dc + 50.0 ? ex : dc), zb + T, hb - T] if thl || thr
        pt << (["#{tag} 윗판", :body, ta, tb, 0.0, dc, hb - T, hb] + ell.call(dc)) unless one
        z0 = zb + T
        hxc = (xa + xb) / 2.0; hoff = 0.0; hlim = 0.0
        if hood && hb - zb > HOOD_H + 150.0
          pt << ["#{tag} 후드 위 판", :body, ia, ib, 0.0, dc, zb + HOOD_H, zb + HOOD_H + T]
          pt << ["#{tag} 뒷판", :back, ia, ib, 0.0, BACK, zb + HOOD_H + T, hb - T]
          pt << ["#{tag} 뒷판(후드 뒤)", :back, ia, ib, 0.0, BACK, zb + T, zb + HOOD_H]      # 후드가 들어가는 아래 칸도 뒤를 막는다 (문을 열면 벽이 그대로 보이지 않게)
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
          pt << (["#{tag} 밑판", :body, ta, tb, 0.0, dc, zb, zb + T] + ell.call(dc)) unless one
          pt << ["#{tag} 뒷판", :back, ta, tb, 0.0, BACK, zb + T, hb - T] unless one
        end
        z1 = hb - T
        ns = [m['sh'], ((z1 - z0) / 150.0).floor - 1].min
        ns = (z1 - z0 >= 200.0 ? 1 : 0) if hood                    # 후드가 들어간 통은 후드 위 칸에 선반 1개 (칸 높이가 200 은 되어야 넣는다)
        ns = 0 if ns < 0
        szs = (0...ns).map { |q| z0 + (z1 - z0) * (q + 1) / (ns + 1.0) }
        # 튼 쪽은 선반이 옆 장 선반 앞날(통 앞에서 20 들어간 자리)까지 가서 ㄱ자로 만난다
        # 구석까지 가는 장의 코너 통 (가려지는 폭 + 문 두 짝 = 한 통 반): 코너 쪽 문의 경첩을 달 세로 판(경첩대)을 코너 EP 끝, 보통 옆판이 서는 자리에 세운다.
        #   통 속은 그 뒤로 벽까지 트여 있고, 선반은 경첩대 뒤로 돌아 들어간다 (경첩대 자리만큼 앞날이 물러난 ㄱ자 한 장)
        pl = k.zero? && cl && cl[:t] == :blind && !cno && !hood && xa - qa > 100.0 && (chim.nil? || chim[:k] != k)
        pr = k == n - 1 && cr && cr[:t] == :blind && !cno && !hood && qb - xb > 100.0 && (chim.nil? || chim[:k] != k)
        dnk = (chim && chim[:dns] && chim[:dns][k]) || (qdn && ws.equal?(qws) ? qdn[k] : (mw > 600.0 ? 2 : 1))      # 이 통의 문 수
        pl = false unless dnk == 2                                 # 문 한 짝짜리 통은 반대쪽 옆판에 단다 (경첩대가 필요 없다)
        pr = false unless dnk == 2
        pt << ["#{tag} 경첩대(왼쪽)", :body, xa, xa + T, dc - 100.0, dc, zb + T, hb - T] if pl
        pt << ["#{tag} 경첩대(오른쪽)", :body, xb - T, xb, dc - 100.0, dc, zb + T, hb - T] if pr
        szs.each_with_index do |zz, q|
          next if one
          if pl || pr
            pt << ["#{tag} 선반 #{q + 1}", :body, ia, ib, BACK, dc - 100.0, zz - T / 2.0, zz + T / 2.0, { ell: [(pl ? xa + T : ia), (pr ? xb - T : ib), dc - 100.0, dc - 20.0] }]
          else
            pt << (["#{tag} 선반 #{q + 1}", :body, ia, ib, BACK, dc - 20.0, zz - T / 2.0, zz + T / 2.0] + ell.call(dc - 20.0, true))
          end
        end
        mlf = k.zero? && epl ? epml : (k.zero? && cl ? GAP : (chim && k == chim[:k] + 1 ? epm : GAP / 2.0))      # 침니 후드 옆 통의 문은 후드 옆 EP 를 끝 EP 처럼 대한다
        mrt = k == n - 1 && epr ? epmr : (k == n - 1 && cr ? GAP : (chim && k == chim[:k] - 1 ? epm : GAP / 2.0))
        dn = dnk                                                   # 보통은 폭 600 넘으면 두 짝. 침니 후드 옆 · 구석까지 가는 장은 온통 = 두 짝 · 반통 = 한 짝 (폭이 줄어도 그대로)
        dw = (mw - mlf - mrt - GAP * (dn - 1)) / dn
        dn.times do |q|
          a = xa + mlf + (dw + GAP) * q; b = a + dw
          pt << ["#{tag} 문 #{q + 1}", :door, a, b, df - DT, df, 0.0, dtop]
          doors << [a, b, 0.0, dtop]
          # 경첩 쪽: 두 짝이면 바깥쪽 옆판. 한 짝이면 오른쪽 끝 통만 오른쪽, 나머지는 왼쪽 옆판
          left = dn == 2 ? q.zero? : !(k == n - 1 && k > 0)
          # 코너 ㄱ자 선반: 코너에 닿는 통의 한 짝 문은 코너 반대쪽 옆판에 달려, 코너 쪽에서 벌어진다 (양쪽 문을 열면 코너 속이 한눈에 보인다)
          left = false if o[:cno] && dn == 1 && k.zero? && cl
          left = true if o[:cno] && dn == 1 && k == n - 1 && cr
          # 벽까지 가는 장의 코너 통: 코너 쪽 옆판은 옆 상부장 뒤(벽 쪽)에 있어 문에서 멀다 → 코너 문은 반대쪽 옆판에 단다 (경첩 팔이 길게 늘어나지 않게)
          left = false if dn == 1 && k.zero? && cl && cl[:t] == :blind
          left = true if dn == 1 && k == n - 1 && cr && cr[:t] == :blind
          swings << [a, b, 0.0, dtop, left]
          hk = o[:handle].to_s                                      # 손잡이: 경첩 반대쪽 아래 구석 (문 끝에서 40 · 문 밑에서 45). ㄷ자는 가로로 눕는다 (가운데가 문 끝에서 40 + 48)
          hin = hk == 'pull' ? 88.0 : 40.0
          (out[:handles] ||= []) << { door: "#{tag} 문 #{q + 1}", kind: hk, x: (left ? b - hin : a + hin), z: 45.0, d: df } if %w[knob pull].include?(hk) && b - a > (hk == 'pull' ? 190.0 : 120.0)
          wide = o[:cno] && dn == 1 && ((k.zero? && cl) || (k == n - 1 && cr)) ? true : false      # 코너 활용(ㄱ자 한 통)의 코너 문: 155° 경첩으로 거의 활짝 열린다
          # 110° 까지 열리는 것은 경첩 쪽이 장의 트인 끝일 때뿐 (EP · 코너 · 옆 통이 있으면 90°: 20° 넘어가는 만큼 그것과 겹친다)
          free = left ? (k.zero? && !epl && !cl) : (k == n - 1 && !epr && !cr)
          # px · py = 문이 열릴 때 도는 세로축 (문 끝에서 7.5 · 문 뒷면에서 앞으로 10.5: 옆 문 · 몸통과 부딪히지 않는 자리)
          Upper.hinge_zs(z0, z1, dtop, szs).each { |hz| out[:hinges] << { x: (left ? (pl ? xa + T : ia) : (pr ? xb - T : ib)), sg: (left ? 1 : -1), z: hz, d: dc, mx: (left ? a + 14.0 : b - 14.0), door: "#{tag} 문 #{q + 1}", px: (wide ? (left ? a : b) : (left ? a + 7.5 : b - 7.5)), py: (wide ? df + 3.0 : df - DT + 10.5), mxa: (wide ? 155.0 : (free ? 110.0 : 90.0)), cor: (!wide && ((left && k.zero? && cl) || (!left && k == n - 1 && cr)) ? 1 : 0) } }      # 155° 로 열리는 코너 문은 문 앞면 모서리 바로 앞(3)을 축으로 돈다 → 활짝 열려도 옆 문 · 몸통을 파고들지 않고 옆 문 앞으로 젖혀진다
        end
        if o[:cno] && ((k.zero? && cl) || (k == n - 1 && cr))
          out[:notes] << (dn == 1 ? "#{tag}: 코너 ㄱ자 선반 — 문은 코너 반대쪽에 달려 코너 쪽에서 열립니다. 옆 상부장의 선반 수를 같게 두면 선반이 ㄱ자로 이어집니다." : "#{tag}: 이 통은 문 두 짝이라 (폭 #{mw.round}) 코너를 트지 않았습니다. 코너 쪽 끝에 반통을 붙이면 ㄱ자 선반이 됩니다.")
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
      nf = nf0 if doors_n                                          # ＋ / － 는 고른 통 수에서 한 통씩 (반통이 끼어도 건너뛰지 않게)
      out[:info] = { n: n, nf: nf, nfull: mods.count { |q| q[:dn] != 1 }, fc: (fl ? 'l' : (fr ? 'r' : (br && !bl ? 'r' : nil))), ah: (ah && qws && ws.equal?(qws) ? 1 : 0), half: half, mw: mwi.round(1), mods: mods, doors: doors, swings: swings, fills: fills, df: df, hb: hb, chim: (chim ? { k: chim[:k], kind: chim[:kind], x: [chim[:ga], chim[:gb]] } : nil) }
      out[:notes] << (chim ? "통 #{n - 1}개 + 후드 자리 #{chim[:hw].round}" : (doors_n ? "문 #{doors_n}짝을 고르게 나눴습니다 (통 #{n}칸, 후드는 인덕션 위 그대로)" : "온통 #{nf}개#{half ? " + 반통 1개 (#{half == 'l' ? '왼쪽' : '오른쪽'} 끝)" : ''} · 온통 폭 #{unit.round}")) + " · 문 틈 #{GAP.round} · 문은 통보다 #{DROP.round} 내려옵니다 (손잡이 없음)."
      out[:notes] << "#{MOULDS[ml]}#{ml == 'in' ? ' (문 위로 20 보임)' : (ml == 'surround' ? ' (위 40, 문과 같은 면)' : '')}."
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
            cands << [g, et * g.transformation * Geom::Transformation.new(lg['t']), false, a['xa'], a['xb'], a['h'], a['d'], a['cml'], a['cmr']]
          end
          next
        end
        made = g.get_attribute(DICT, 'kind') == 'upper'
        next if skip.include?(g) || !(made || (g.get_attribute(DICT, 'leg') && g.get_attribute(DICT, 'kind').nil?))   # 만든 상부장, 또는 ㄱ자 박스에서 나눠 둔 아직 안 만든 다리
        cands << [g, et * g.transformation, made, g.get_attribute(DICT, 'xa'), g.get_attribute(DICT, 'xb'), g.get_attribute(DICT, 'h'), g.get_attribute(DICT, 'd'), g.get_attribute(DICT, 'cml'), g.get_attribute(DICT, 'cmr')]
      end
      cands.each do |g, tw, made, xa, xb, hn, dn, cml, cmr|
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
            if xa && xb && cml && cmr                               # 옆 장 코너 통의 안쪽 끝 (내 깊이 방향 자리) — 코너 활용에서 ㄱ자 판을 거기까지 짠다
              c[:ext] = ((tw.xaxis.normalize % plan[:out]) > 0 ? ds[0] + (cml.to_f - xa.to_f) : ds[0] + (xb.to_f - cmr.to_f)).round(1)
            end
          elsif ds[0] <= 60.0 && ds[1] >= dd - 60.0 && b >= -100.0 && b <= 900.0 && b - a >= 150.0 && b < w - 250.0
            c = { t: :butt, x: [b, 0.0].max.round(1) }
          end
          next unless c
          # 같은 자리에 아직 안 지운 빈 박스와 이미 만든 장이 겹쳐 있으면, 치수 기록(ㄱ자 판이 뻗을 길이)이 있는 만든 장 쪽을 쓴다
          res[side] = c if res[side].nil? || (c[:ext] && !res[side][:ext] && res[side][:t] == c[:t])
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
      # 경첩 모형 자료: 보통 문 = 110° · 코너 활용(ㄱ자 한 통)의 코너 문 = 155° (wide)
      def self.hinge_data(wide = false)
        key = wide ? '155' : '110'
        f = File.join(File.dirname(__FILE__), 'hinge', "blum_cliptop_#{key}.json")
        return nil unless File.exist?(f)
        @hdata ||= {}; @hmt ||= {}
        @hdata[key] = nil unless @hmt[key] == File.mtime(f)
        @hmt[key] = File.mtime(f)
        @hdata[key] ||= JSON.parse(File.read(f, encoding: 'UTF-8'))
      end

      def self.hinge_parts(wide = false)
        return HINGE_PARTS unless wide
        nm = '블룸 클립탑 155° 경첩'
        { 'fixed' => "#{nm} 팔", 'cup' => "#{nm} 컵", 'l1' => "#{nm} 연결쇠 1", 'l2' => "#{nm} 연결쇠 2" }
      end

      def self.hinge_defs(model, wide = false)
        j = hinge_data(wide)
        return nil unless j
        out = {}
        hinge_parts(wide).each do |k, nm|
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

      # 손잡이 모형 (루비 폴더 handle/ 에 들어 있다) → 정의 하나로 만들어 문마다 붙인다
      def self.handle_def(model, kind)
        f = File.join(File.dirname(__FILE__), 'handle', "handle_#{kind}.json")
        return nil unless File.exist?(f)
        j = JSON.parse(File.read(f, encoding: 'UTF-8'))
        nm = j['name'].to_s
        d = model.definitions[nm]
        return d if d && d.entities.size.positive? && d.get_attribute(DICT, 'hv').to_i == j['ver'].to_i
        d ||= model.definitions.add(nm)
        d.entities.clear! if d.entities.size.positive?
        d.set_attribute(DICT, 'hv', j['ver'].to_i)
        big = 100.0                                                 # (아주 작은 면을 빼먹지 않게 크게 만든 뒤 줄인다 — 경첩과 같은 방법)
        pd = j['parts']['body']
        pts = pd['pts'].each_slice(3).map { |x, y, z| Geom::Point3d.new(x * MM * big, y * MM * big, z * MM * big) }
        mn, rgb = j['mats'][0]
        m = model.materials[mn] || model.materials.add(mn)
        m.color = Sketchup::Color.new(*rgb)
        ts = pd['tris'].each_slice(4).to_a
        mesh = Geom::PolygonMesh.new(ts.size * 3, ts.size)
        ts.each { |a, b, c, _mi| mesh.add_polygon(pts[a], pts[b], pts[c]) }
        d.entities.add_faces_from_mesh(mesh, 0, m, m)
        kill = []
        d.entities.grep(Sketchup::Edge).each do |e|
          fs = e.faces
          next unless fs.size == 2
          dot = (fs[0].normal % fs[1].normal).abs
          flat = dot > 0.99995 && fs[1].vertices.all? { |v| v.position.distance_to_plane(fs[0].plane).abs < 0.001 }
          if flat then kill << e
          elsif dot > 0.6 then e.soft = true; e.smooth = true     # 둥근 면의 선은 부드럽게 숨긴다
          end
        end
        d.entities.erase_entities(kill) unless kill.empty?
        d.entities.transform_entities(Geom::Transformation.scaling(1.0 / big), d.entities.to_a)
        d
      rescue StandardError => er
        DabinFurniture.log("손잡이 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 문마다 손잡이를 단다. 이름을 '문 이름 + 손잡이'로 붙여 두면 문을 열 때 함께 돈다
      def self.handles(model, g, list)
        return if list.nil? || list.empty?
        list.each do |q|
          d = handle_def(model, q[:kind])
          next unless d
          t = Geom::Transformation.new(Geom::Point3d.new(q[:x] * MM, -q[:d] * MM, q[:z] * MM)) * Geom::Transformation.rotation(ORIGIN, Z_AXIS, Math::PI)      # 모형의 +y(문 앞) → 장의 앞쪽
          t *= Geom::Transformation.rotation(ORIGIN, Y_AXIS, Math::PI / 2.0) if q[:kind].to_s == 'pull'      # ㄷ자 손잡이는 가로로
          inst = g.entities.add_instance(d, t)
          inst.name = "#{q[:door]} 손잡이"
        end
      rescue StandardError => er
        DabinFurniture.log("손잡이 달기 오류: #{er.class}: #{er.message}")
      end

      # 문마다 경첩을 달고, 문 묶음에는 열릴 때 도는 축을 적어 둔다 (문을 눌러 여닫을 때 쓴다)
      def self.hinges(model, g, list)
        return if list.nil? || list.empty?
        defs = hinge_defs(model)
        return unless defs
        wdefs = list.any? { |q| q[:mxa].to_f > 150.0 } ? hinge_defs(model, true) : nil      # 155° 로 열리는 문이 있으면 155° 경첩 모형도 준비한다
        list.each do |q|
          wd = wdefs && q[:mxa].to_f > 150.0
          st = { 'door' => q[:door].to_s, 'sg' => q[:sg].to_i, 'x' => q[:x].to_f, 'z' => q[:z].to_f, 'd' => q[:d].to_f, 'px' => q[:px].to_f, 'py' => q[:py].to_f }
          st['w'] = 1 if wd
          st['r'] = 1 if q[:rear]
          hinge_parts(wd).each do |k, nm|
            inst = g.entities.add_instance((wd ? wdefs : defs)[k], Swing.pose(k, st, 0.0))
            inst.name = nm
            inst.set_attribute(DICT, 'hp', k)
            inst.set_attribute(DICT, 'hq', st.to_json)
            inst.visible = false if k == 'l1' || k == 'l2'                   # 연결쇠는 닫힌 문 구멍 속에 접혀 있다 → 숨김 (열 때 보인다)
          end
        end
        g.entities.grep(Sketchup::Group).each do |dg|
          q = list.find { |h| h[:door].to_s == dg.name.to_s }
          next unless q
          dg.set_attribute(DICT, 'sw', { 'sg' => q[:sg].to_i, 'px' => q[:px].to_f, 'py' => q[:py].to_f, 'max' => q[:mxa].to_f, 'c' => q[:cor].to_i, 'r' => (q[:rear] ? 1 : 0) }.to_json)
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
            t = inv * Swing.pose('cup', { 'sg' => h[:sg].to_i, 'x' => h[:x].to_f, 'z' => h[:z].to_f, 'd' => h[:d].to_f, 'px' => h[:px].to_f, 'py' => h[:py].to_f, 'r' => (h[:rear] ? 1 : 0) }, 0.0)
            ok = bore(dg, Geom::Point3d.new(bo['x'] * MM, bo['y'] * MM, 0).transform(t), Geom::Vector3d.new(0, -1, 0).transform(t), bo['r'] * MM, bo['d'] * MM)
            DabinFurniture.log("경첩 컵 구멍을 못 뚫음: #{dg.name} (z #{h[:z].to_f.round})") unless ok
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
        unless face          # 왜 못 찾았는지 적어 둔다 (문 뒷면이 없는지 · 자리가 면 밖인지)
          fs = ents.grep(Sketchup::Face)
          same = fs.select { |f| f.normal.samedirection?(out) }
          near = same.min_by { |f| c.distance_to_plane(f.plane).abs }
          DabinFurniture.log("문 타공: 뒷면을 못 찾음 — 면 #{fs.size} · 같은 방향 #{same.size} · 가장 가까운 면까지 #{near ? (c.distance_to_plane(near.plane).abs / MM).round(2) : '-'} · 그 면에서의 자리 #{near ? near.classify_point(c.project_to_plane(near.plane)) : '-'} · 자리 (#{(c.x / MM).round(1)}, #{(c.y / MM).round(1)}, #{(c.z / MM).round(1)}) · 방향 (#{out.x.round(2)}, #{out.y.round(2)}, #{out.z.round(2)}) · 문 상자 #{ents.parent.bounds.min.to_a.map { |v| (v / MM).round(1) }.inspect} ~ #{ents.parent.bounds.max.to_a.map { |v| (v / MM).round(1) }.inspect}")
          return false
        end
        c = c.project_to_plane(face.plane)
        edges = ents.add_circle(c, out, r, 48)
        pick = lambda { edges[0].faces.find { |f| f.loops.size == 1 && f.outer_loop.edges.size == edges.size } }
        inner = pick.call
        unless inner
          edges[0].find_faces
          inner = pick.call
        end
        unless inner
          DabinFurniture.log('문 타공: 둥근 구멍 면을 못 만듦')
          return false
        end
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
      def self.rebuild(model, g, cno = nil)
        js = g.get_attribute(DICT, 'opts'); wn = g.get_attribute(DICT, 'w'); hn = g.get_attribute(DICT, 'h'); dn = g.get_attribute(DICT, 'd')
        if js && wn && hn && dn
          v = JSON.parse(js.to_s)
          o = { n: v['n'].to_i, half: v['half'].to_s, mods: (v['mods'] || []).map { |m| Upper.fix(m) }, mould: v['mould'].to_s, ep_l: v['ep_l'] ? true : false, ep_r: v['ep_r'] ? true : false,
                rnd_l: v['rnd_l'] ? true : false, rnd_r: v['rnd_r'] ? true : false, rad: v['rad'].to_f,      # 끝 라운드는 그 장을 만들 때의 값 그대로 (적혀 있지 않은 예전 장은 없음)
                handle: (HANDLES.key?(v['handle'].to_s) ? v['handle'].to_s : 'drop'), cno: v['cno'] ? true : false, side: g.get_attribute(DICT, 'side').to_s == 'sur' ? 'sur' : 'ep' }
        else                                                     # 코너 기능 전에 만든 상부장: 크기는 이름에서 읽고, 구성은 지금 설정창 그대로 다시 만든다
          mt = g.name.to_s.match(/상부장\s*(\d+(?:\.\d+)?)×(\d+(?:\.\d+)?)×(\d+(?:\.\d+)?)/)
          return :old unless mt
          wn, hn, dn = mt[1].to_f, mt[2].to_f, mt[3].to_f
          o = Upper.opts.merge(n: 0)
        end
        tw = DabinFurniture.et * g.transformation
        plan = { origin: tw.origin, right: tw.xaxis.normalize, out: tw.yaxis.normalize.reverse, w: wn.to_f }
        was = o[:cno]
        o = o.merge(cno: cno) unless cno.nil?                    # 코너 ㄱ자 선반은 코너에서 만나는 두 장이 같이 따른다 (새로 만든 장의 설정대로)
        cn = Upper.sense(model, plan, hn.to_f, dn.to_f, [g], "옆 장 #{g.name}")
        return false if [cn[:l], cn[:r]].inspect == g.get_attribute(DICT, 'csig').to_s && was == o[:cno]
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
        o0 = o
        cn = Upper.sense(model, plan, h, dd, skip, spread ? '새 장' : nil)
        o = o.merge(cl: o[:cl] || cn[:l], cr: o[:cr] || cn[:r])      # 박스를 먼저 만든 가구 앞까지 줄였을 때는 그쪽 코너가 미리 정해져 온다
        res = Upper.calc(o, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        res[:parts].each { |part| DabinFurniture::Builder.box(g.entities, part, %i[door ep mould fill].include?(part[1]) ? nil : mat(model, part[1])) }   # 문·EP·몰딩은 그룹 색을 따른다 (페인트통 한 번)
        res[:cuts].each { |c| cut(model, g.entities, c) }
        res[:hoods].each { |q| q[:chim] ? chimney(model, g.entities, q) : hood(model, g.entities, q, (BACK + dd - DT - BUMP) / 2.0) }
        handles(model, g, res[:handles])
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
                      'rnd_l' => DabinFurniture.rounds(o)[0], 'rnd_r' => DabinFurniture.rounds(o)[1], 'rad' => DabinFurniture.rounds(o)[2], 'cno' => (o[:cno] ? true : false), 'handle' => o[:handle].to_s }.to_json }.each { |k, v| g.set_attribute(DICT, k, v) }
        g.set_attribute(DICT, 'side', o[:side].to_s == 'sur' ? 'sur' : 'ep')
        g.set_attribute(DICT, 'cml', res[:cm][0].to_f) if res[:cm] && res[:cm][0]
        g.set_attribute(DICT, 'cmr', res[:cm][1].to_f) if res[:cm] && res[:cm][1]
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        if spread                                                            # 코너에서 만난 옆 장도 맞춰서 다시 만든다
          bad = cn[:nb].select(&:valid?).map { |nb| rebuild(model, nb, o[:cno] ? true : false) }
          DabinFurniture.log("옆 장 다시 만들기 결과: #{bad.inspect}")
          if bad.include?(:old) || bad.include?(:error)
            UI.messagebox("코너에서 만난 옆 상부장을 코너에 맞게 자동으로 바꾸지 못했습니다.\n" + (bad.include?(:old) ? '그 상부장은 예전 방식으로 만든 것입니다. ' : '') + "그 상부장을 지우고 다시 만들어 주세요.\n(그대로 두면 코너 쪽 문이 옆 장에 막혀 열리지 않습니다.)")
          end
        end
        # 코너 활용(ㄱ자 한 통): 옆 장을 다시 만든 뒤에야 그 장의 코너 통 폭을 알 수 있다 → 달라졌으면 이 장을 그 폭에 맞춰 한 번 더 만든다
        if spread && o[:cno] && !o0[:cl] && !o0[:cr]
          cn2 = Upper.sense(model, plan, h, dd, skip + [g])
          if [cn2[:l], cn2[:r]].inspect != [cn[:l], cn[:r]].inspect
            g2 = build(model, plan, h, dd, o0, skip + [g], false)
            %w[tab dim prefs].each { |kk| vv = g.get_attribute(DICT, kk); g2.set_attribute(DICT, kk, vv) unless vv.nil? }
            g.erase!
            g = g2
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
      remove_const(:WIDE) if const_defined?(:WIDE)
      WIDE = [[12.0, 10.0].freeze, [3.5, -7.5].freeze, 30.0, 45.0].freeze      # 155° 경첩: 팔 쪽 축 · 컵 쪽 축 · 마디 길이 둘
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
        # (r = 1: 뒤를 보는 장의 문 — 하부장 거실 쪽 코너장. 장 안쪽이 반대 방향이다)
        Geom::Point3d.new((st['x'] + st['sg'] * lx) * MM, (st['r'].to_i == 1 ? -st['d'] - ly : -st['d'] + ly) * MM, st['z'] * MM)
      end

      # 문이 deg 만큼 열렸을 때의 회전 (장 묶음 좌표). 왼쪽 경첩이면 위에서 볼 때 시계 방향
      def self.turn(st, deg)
        Geom::Transformation.rotation(Geom::Point3d.new(st['px'] * MM, -st['py'] * MM, 0), Geom::Vector3d.new(0, 0, 1), -st['sg'] * (st['r'].to_i == 1 ? -1 : 1) * deg * Math::PI / 180.0)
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
        base = Geom::Transformation.axes(pt(st, 0.0, 0.0), Geom::Vector3d.new(st['sg'], 0, 0), Geom::Vector3d.new(0, (st['r'].to_i == 1 ? -1 : 1), 0), Geom::Vector3d.new(0, 0, 1))
        return base if kind == 'fixed'
        return turn(st, deg) * base if kind == 'cup'
        # 연결쇠: 팔 쪽 축(F0)에서 컵 쪽 축(문과 함께 도는 M)까지를 두 마디로 잇는다
        f0, m0, l1, l2 = st['w'].to_i == 1 ? WIDE : [F0, M0, L1, L2]          # 155° 경첩은 팔 쪽 축 · 마디 길이가 다르다
        cx = st['sg'] * (st['px'] - st['x']); cy = (st['r'].to_i == 1 ? -1 : 1) * (st['d'] - st['py'])
        t = deg * Math::PI / 180.0
        dx = m0[0] - cx; dy = m0[1] - cy
        m = [cx + dx * Math.cos(t) + dy * Math.sin(t), cy - dx * Math.sin(t) + dy * Math.cos(t)]
        full = Math.hypot(m[0] - f0[0], m[1] - f0[1])
        if full > l1 + l2 - 0.01                                            # 두 마디를 다 펴도 안 닿는다 → 일직선으로 놓고 같은 비율로 늘인다
          k = [f0[0] + (m[0] - f0[0]) * l1 / (l1 + l2), f0[1] + (m[1] - f0[1]) * l1 / (l1 + l2)]
          return kind == 'l1' ? bar(st, f0, k, l1) : bar(st, k, m, l2)
        end
        d = full
        d = (l1 - l2).abs + 0.01 if d < (l1 - l2).abs + 0.01
        a = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
        h = Math.sqrt([l1 * l1 - a * a, 0.0].max)
        ux = (m[0] - f0[0]) / d; uy = (m[1] - f0[1]) / d
        k = [f0[0] + a * ux - h * uy, f0[1] + a * uy + h * ux]
        kind == 'l1' ? bar(st, f0, k) : bar(st, k, m)
      end

      # 문 열기 도구: 가구를 고르지 않아도, 이 도구를 켠 채 문을 누르면 열리고 다시 누르면 닫힌다. 스페이스 = 선택 화살표로
      def self.tool_on?; @tool_on ? true : false; end
      def self.tool_on=(v); @tool_on = v; end
      # 문 door 에 붙어 함께 도는 것들 (손잡이 등): 같은 장 안에서 이름이 '문 이름 + 띄어쓰기'로 시작하는 묶음. 경첩 부품은 뺀다
      # 세트(ㄱ자·ㄷ자 한 묶음) 안에서는 여러 장의 부재가 한 묶음에 섞여 있고 문 이름('1통 문 1')도 장마다 겹친다.
      #   그래서 문과 같은 장의 부재만 함께 움직이고(lg = 그 부재가 속한 장), 도는 축도 그 장의 자리(leg_t)에서 잡는다
      def self.same_leg?(e, door)
        dl = door.get_attribute(DICT, 'lg')
        dl.nil? || e.get_attribute(DICT, 'lg') == dl
      end

      def self.leg_t(g, door)
        uid = door.get_attribute(DICT, 'lg')
        return Geom::Transformation.new unless uid
        legs = JSON.parse(g.get_attribute(DICT, 'legs').to_s)
        lg = legs.is_a?(Array) ? legs.find { |q| q.is_a?(Hash) && q['uid'] == uid } : nil
        lg && lg['t'].is_a?(Array) && lg['t'].size == 16 ? Geom::Transformation.new(lg['t']) : Geom::Transformation.new
      rescue StandardError
        Geom::Transformation.new
      end

      def self.mates(g, door)
        pre = "#{door.name} "
        g.entities.select do |e|
          (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e != door && e.name.to_s.start_with?(pre) && !e.get_attribute(DICT, 'hp') && same_leg?(e, door)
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
          elsif defined?(DabinFurniture::Lower::Build::Slide) && (hit = DabinFurniture::Lower::Build::Slide.at(model, view, x, y))   # 하부장 서랍: 레일을 따라 빠진다
            model.selection.clear
            DabinFurniture::Lower::Build::Slide.toggle(model, hit[0], hit[1])
          else
            Sketchup.status_text = '여기는 열리는 문이 아닙니다. 경첩이 달린 문이나 서랍을 눌러 주세요. (스페이스 = 선택 화살표)'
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
      def self.apply(model, g, door, sw, parts, deg, mates = [], lt = nil, hard = false)
        base = model.active_path && model.active_path.last == g ? model.edit_transform : Geom::Transformation.new
        base *= lt if lt                                                       # 세트 안의 문: 그 문이 속한 장의 자리에서 돈다
        # 움직이는 동안에는 move! (되돌리기에 안 남는다) · 마지막 자리는 hard 로 한 번 적는다 (되돌리기 한 번에 문 · 손잡이 · 경첩이 함께 돌아간다)
        mv = lambda { |e, t| hard ? (e.transformation = t) : e.move!(t) }
        mv.call(door, base * turn(sw, deg))
        mates.each { |e, t0| mv.call(e, base * turn(sw, deg) * t0) if e.valid? }   # 손잡이는 문과 함께
        parts.each { |inst, k, st| mv.call(inst, base * pose(k, st, deg)) if inst.valid? }
        # move! 는 장 묶음의 크기(경계 상자)를 새로 재지 않는다. 그대로 두면 스케치업이 열린 문을 장 밖으로 보고 잘라서 그린다
        g.definition.invalidate_bounds if g.valid? && g.respond_to?(:definition)
      end

      # 이 문이 열리는 각도. 가구 경첩은 보통 110° 짜리(블룸 클립탑 표준)라서 걸리는 것이 없으면 110° 까지 연다.
      #   다 열었을 때 문 앞면이 지나가는 자리에 무엇인가 있으면(벽 · 다른 가구 · 옆 문의 손잡이) 90° 까지만 연다.
      #   같은 칸막이에 등을 맞대고 달린 옆 문이 이미 열려 있으면 toggle 에서 두 문을 함께 BOTH 로 맞춘다
      BOTH = 85.0 unless const_defined?(:BOTH)                              # 마주 열린 두 문: 손잡이가 서로 닿지 않는 각도
      # 문을 다 열었을 때 손잡이가 다른 문 · 다른 손잡이 속에 파묻히지 않는 각도까지만 연다.
      #   위에서 본 자리(네모)끼리 겹치는지를 2° 씩 줄여 가며 본다: 이 문의 손잡이 ↔ 다른 문 · 다른 손잡이, 이 문 ↔ 다른 손잡이
      def self.limit(model, g, door, sw)
        lim = limit0(model, g, door, sw)
        hs = mates(g, door).select { |e| e.name.to_s.end_with?('손잡이') }
        others = g.entities.select { |e| e.is_a?(Sketchup::ComponentInstance) && e.name.to_s.end_with?('손잡이') && !hs.include?(e) }
        return lim if hs.empty? && others.empty?
        return lim if door.get_attribute(DICT, 'open').to_f > 1.0
        gt = g.transformation
        rect = lambda do |tr, bb, pad|                              # 묶음의 상자를 위에서 본 네모 (pad 만큼 키운다)
          p0 = bb.min; p1 = bb.max
          [[p0.x - pad, p0.y - pad], [p1.x + pad, p0.y - pad], [p1.x + pad, p1.y + pad], [p0.x - pad, p1.y + pad]].map { |x, y| q = Geom::Point3d.new(x, y, p0.z).transform(tr); [q.x.to_f, q.y.to_f] }
        end
        hit = lambda do |pa, pb|                                    # 볼록한 두 네모가 겹치는가 (나누는 축이 하나라도 있으면 안 겹친다)
          [pa, pb].all? do |pl|
            pl.each_index.all? do |i|
              a1 = pl[i]; b1 = pl[(i + 1) % pl.size]
              nx = -(b1[1] - a1[1]); ny = b1[0] - a1[0]
              ra = pa.map { |x, y| x * nx + y * ny }.minmax; rb = pb.map { |x, y| x * nx + y * ny }.minmax
              ra[1] > rb[0] && rb[1] > ra[0]
            end
          end
        end
        pad = 3.0 * MM
        o_doors = g.entities.grep(Sketchup::Group).select { |e| e != door && e.get_attribute(DICT, 'sw') }.map { |e| rect.call(gt * e.transformation, e.definition.bounds, 0.0) }
        o_hands = others.map { |e| rect.call(gt * e.transformation, e.definition.bounds, pad) }
        lt = leg_t(g, door)
        h0 = hs.map { |e| a0 = e.get_attribute(DICT, 'sw0'); a0.is_a?(Array) && a0.size == 16 ? [Geom::Transformation.new(a0), e.definition.bounds] : nil }.compact
        ang = lim
        while ang > 30.0
          tw = gt * lt * turn(sw, ang)
          mine = h0.map { |t0, bb| rect.call(tw * t0, bb, pad) }
          slab = rect.call(tw, door.definition.bounds, 0.0)
          bad = mine.any? { |r| o_doors.any? { |o| hit.call(r, o) } || o_hands.any? { |o| hit.call(r, o) } } || o_hands.any? { |o| hit.call(slab, o) }
          break unless bad
          ang -= 2.0
        end
        ang
      rescue StandardError => e
        DabinFurniture.log("손잡이 여유 각도 오류: #{e.class}: #{e.message}")
        limit0(model, g, door, sw)
      end

      def self.limit0(model, g, door, sw)
        return 90.0 if sw['c'].to_i == 1                                    # 코너 쪽 옆판에 달린 문: 90° 를 넘으면 옆 장(직각으로 만나는 장) 속으로 파고든다 → 늘 90° 까지만
        return sw['max'].to_f if sw['max'].to_f > MAXA + 1.0                  # 코너 문(155° 경첩): 옆 문 위로 젖혀지며 활짝 열린다
        return 90.0                                                         # 그 밖의 문은 모두 90° 까지 연다 (옆이 트여 있어도 110° 까지 젖히지 않는다 — 2026-12-30)
        bb = door.definition.bounds                                         # 닫힌 문 (장 좌표)
        w = bb.width.to_f / MM
        tw = g.transformation * leg_t(g, door) * turn(sw, MAXA)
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
          next false if o == door || !same_leg?(o, door)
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
          st && st['door'].to_s == door.name.to_s && k != 'fixed' && same_leg?(i, door) ? [i, k, st] : nil
        end.compact
        mt = mates(g, door).map do |e|
          a = e.get_attribute(DICT, 'sw0')
          a.is_a?(Array) && a.size == 16 ? [e, Geom::Transformation.new(a)] : nil
        end.compact
        { door: door, sw: sw, parts: parts, mt: mt, links: parts.select { |_i, k, _st| k == 'l1' || k == 'l2' }.map(&:first), lt: leg_t(g, door), from: door.get_attribute(DICT, 'open').to_f, to: to }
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
            hd = [door, tw].any? { |d| mates(g, d).any? { |e| e.name.to_s.end_with?('손잡이') } }      # 손잡이(원형 · ㄷ자)가 달린 문만 서로 안 닿게 85° — 손잡이가 없으면 둘 다 90°
            both = hd ? BOTH : 90.0
            jobs << job(g, door, both)
            jobs << job(g, tw, both) if tw.get_attribute(DICT, 'open').to_f > both + 0.5
          else
            jobs << job(g, door, limit(model, g, door, sw))
          end
        end
        # 문 여닫기 한 번 = 되돌리기 한 번: 연결쇠 보이기 · 문과 경첩의 마지막 자리 · 열림 표시를 한 작업에 담는다
        #   (따로따로 적히면 되돌리기를 누를 때 경첩부터 사라지고 문은 열린 채로 남는다)
        DabinFurniture.log("문 여닫기: #{jobs.map { |q| "#{q[:door].name} #{q[:from].round}→#{q[:to].round}° (축 #{q[:sw]['px'].to_f.round(1)},#{q[:sw]['py'].to_f.round(1)} · sg #{q[:sw]['sg']} · c #{q[:sw]['c']} · 경첩 부품 #{q[:parts].size})" }.join(' / ')}")
        model.start_operation('문 여닫기', true)
        jobs.each { |q| q[:links].each { |i| i.visible = true if i.valid? } }   # 여는 동안 · 열려 있는 동안에는 연결쇠가 보인다
        t0 = Time.now.to_f; dur = 0.5
        @anim = UI.start_timer(0.02, true) do
          begin
            u = [(Time.now.to_f - t0) / dur, 1.0].min
            e = u * u * (3.0 - 2.0 * u)
            jobs.each do |q|
              raise '문이 없어졌습니다' unless q[:door].valid?
              apply(model, g, q[:door], q[:sw], q[:parts], q[:from] + (q[:to] - q[:from]) * e, q[:mt], q[:lt])
            end
            model.active_view.invalidate
            if u >= 1.0
              UI.stop_timer(@anim); @anim = nil
              jobs.each do |q|
                apply(model, g, q[:door], q[:sw], q[:parts], q[:from], q[:mt], q[:lt])            # 처음 자리로 돌려놓고
                apply(model, g, q[:door], q[:sw], q[:parts], q[:to], q[:mt], q[:lt], true)        # 마지막 자리를 되돌리기에 남게 적는다
                q[:door].set_attribute(DICT, 'open', q[:to])
                q[:links].each { |i| i.visible = false if i.valid? } if q[:to] < 1.0   # 다 닫히면 연결쇠는 다시 숨긴다 (문 속 선이 겉에서 비치지 않게)
              end
              model.commit_operation
              Sketchup.status_text = jobs[0][:to] > 1.0 ? "문을 열었습니다 (#{jobs[0][:to].round}°). 같은 문을 한 번 더 누르면 닫힙니다." : '문을 닫았습니다.'
            end
          rescue StandardError => e
            UI.stop_timer(@anim) if @anim
            @anim = nil
            model.abort_operation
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
        @mate = box[:mates] ? box[:mates][0] : nil      # ㄱ자 박스의 옆 장 (같이 읽어 둔 것) — 설정창 '통 선택'에서 바꿔 가며 정하고, 만들 때 둘 다 만든다
        @m3 = box[:mates3]                              # ㄷ자 박스의 나머지 두 장 (ㄱ자와 같은 방식: 장을 골라 가며 정하고, 만들 때 세 장 다 만든다)
        @box = box.reject { |k, _| k == :mates || k == :mates3 }
        @lo = {}
        rearm_hood
      end

      # 후드는 기본으로 넣지 않는다. ⑤에서 후드를 고르면 그때 넣고, 아래에 인덕션이 있으면 그 가운데 위에 맞춘다.
      #   새 박스 = 후드 없음에서 시작 (앞 가구의 후드 설정을 이어 쓰지 않는다) · 만들어 둔 상부장 고치기 = 그 상부장의 후드 그대로
      def rearm_hood
        x = Upper.sense_cook(Sketchup.active_model, @box[:plan], @box[:d])
        @cook = [x]
        mods = begin
          JSON.parse(Sketchup.read_default(DICT, 'up_mods', '[]').to_s.tr("'", '"'))
        rescue StandardError
          []
        end
        mods = [] unless mods.is_a?(Array)
        if @box[:edit]
          hk = mods.map { |m| m.is_a?(Hash) ? m['hood'].to_i : 0 }.max.to_i
          hk = Sketchup.read_default(DICT, 'up_hood_kind', 1).to_i if hk.zero? && Sketchup.read_default(DICT, 'up_hood_auto', 0).to_i == 1 && x
          Sketchup.write_default(DICT, 'up_hood_want', [[hk, 0].max, 3].min)
        else
          mods.each { |m| (m['hood'] = 0; m['hx'] = 0) if m.is_a?(Hash) }
          Sketchup.write_default(DICT, 'up_mods', mods.to_json.tr('"', "'"))
          Sketchup.write_default(DICT, 'up_hood_auto', 0)
          Sketchup.write_default(DICT, 'up_hood_want', 0)
        end
        DabinFurniture.log("상부장: 아래 인덕션 #{x ? "#{x.round} (왼쪽 끝에서)" : '없음'} · #{@box[:edit] ? '고치기' : '새 박스 (후드 없음에서 시작)'}")
      rescue StandardError => e
        DabinFurniture.log("상부장 후드 설정 오류: #{e.class}: #{e.message}")
      end

      # ㄷ자: 나머지 두 장을, 지금 고른 코너 조합에 맞는 길이로
      def mates3
        return [] unless @m3 && @box[:leg3]
        @m3.map { |m| DabinFurniture::BoxTool.pick3(m) }
      end

      LEG3 = { 'sl' => '왼쪽 장', 'mid' => '가운데 장', 'sr' => '오른쪽 장' }.freeze

      # ㄷ자: 설정창에서 고른 장(sl · mid · sr)으로 바꿔 든다
      def pick_leg3(kind)
        i = (@m3 || []).index { |m| m[:leg3] == kind }
        return unless i && @box[:leg3]
        keep_leg
        cur = @box
        nb = DabinFurniture::BoxTool.pick3(@m3[i])
        @m3[i] = cur.reject { |k, _| k == :topsel }
        @box = nb
        @box[:topsel] = cur[:topsel] if cur[:topsel]
        lv = leg_saved(@box)
        Sketchup.write_default(DICT, 'up_n', lv[:n]); Sketchup.write_default(DICT, 'up_mods', lv[:mods]); Sketchup.write_default(DICT, 'up_half', lv[:half]); Sketchup.write_default(DICT, 'up_hood_auto', lv[:hauto])
        @cn = nil; @cn0 = nil; @cook = nil
        DabinFurniture::Hub.box = @box
      rescue StandardError => e
        DabinFurniture.log("ㄷ자 통 선택 오류: #{e.class}: #{e.message}")
      end

      def ghost?; false; end

      # 일자 박스인가: ㄱ자·ㄷ자 덩어리가 아니고, 옆에서 만나는 상부장(코너)도 없다 → 설정창 ①에 코너 그림을 띄우지 않는다
      def straight?
        return false if @box[:split] || @mate || @m3
        c = corners
        !(c[:l] || c[:r])
      rescue StandardError
        false
      end

      # 옆 장을, 지금 장과 겹치지 않는 쪽으로 (지금 장이 벽까지 가면 옆 장은 그 앞에서 시작 · 아니면 옆 장이 벽까지)
      def mate_box
        m = @mate
        return nil unless m
        m = m[:alt] if m[:alt] && (m[:wall] ? true : false) == (@box[:wall] ? true : false)
        m
      end

      def leg_key(b); return "L3#{b[:leg3]}" if b[:leg3]; r = b[:plan][:right]; "#{r.x.round(2)},#{r.y.round(2)}"; end

      # 장마다 따로 가지는 설정 (통 수 · 통 구성 · 반통 · 후드 자동): 장을 바꿀 때 적어 두었다가 돌아오면 되살린다
      def keep_leg
        @lo[leg_key(@box)] = { n: Sketchup.read_default(DICT, 'up_n', 0).to_i, mods: Sketchup.read_default(DICT, 'up_mods', '[]').to_s,
                               half: Sketchup.read_default(DICT, 'up_half', 'none').to_s, hauto: Sketchup.read_default(DICT, 'up_hood_auto', 1).to_i }
      end

      def leg_saved(b)
        @lo[leg_key(b)] || { n: 0, mods: '[]', half: 'none', hauto: (Sketchup.read_default(DICT, 'up_hood_want', 0).to_i > 0 ? 1 : 0) }      # 후드를 안 골랐으면 어느 장에도 후드 없음
      end

      # ㄱ자 · ㄷ자의 나머지 장들
      def other_legs
        l = []
        mb = mate_box
        l << mb if mb
        l.concat(mates3)
        l.select { |b| b.is_a?(Hash) && b[:plan] }
      rescue StandardError
        []
      end

      # 지금 만지는 장 말고 다른 장 아래에 인덕션이 있는가 (있으면 후드는 그 장에 들어간다)
      def cook_else?
        m = Sketchup.active_model
        other_legs.any? { |b| Upper.sense_cook(m, b[:plan], b[:d]) }
      rescue StandardError
        false
      end

      # ⑤에서 후드를 고르거나 뺐다: 후드는 인덕션 위에만 한 대. 나머지 장들에 적어 둔 후드를 지우고, 인덕션이 있는 장만 그 위에 맞추게 해 둔다
      def hood_legs(want)
        m = Sketchup.active_model
        other_legs.each do |b|
          lv = leg_saved(b)
          mods = begin
            JSON.parse(lv[:mods].to_s.tr("'", '"'))
          rescue StandardError
            []
          end
          mods = [] unless mods.is_a?(Array)
          mods.each { |q| (q['hood'] = 0; q['hx'] = 0) if q.is_a?(Hash) }
          @lo[leg_key(b)] = lv.merge(mods: mods.to_json.tr('"', "'"), hauto: (want.to_i > 0 && Upper.sense_cook(m, b[:plan], b[:d]) ? 1 : 0))
        end
      rescue StandardError => e
        DabinFurniture.log("상부장 옆 장 후드 맞추기 오류: #{e.class}: #{e.message}")
      end

      # 설정창 '통 선택': 지금 만지는 장을 옆 장으로 바꾼다
      def pick_leg
        nb = mate_box
        return unless nb
        keep_leg
        other = @mate.equal?(nb) ? @mate[:alt] : @mate
        cur = @box
        @mate = cur.reject { |k, _| k == :topsel }
        @box = nb.reject { |k, _| k == :alt }
        @box[:topsel] = cur[:topsel] if cur[:topsel]
        @box[:alt] = other.reject { |k, _| k == :alt } if other
        lv = leg_saved(@box)
        Sketchup.write_default(DICT, 'up_n', lv[:n]); Sketchup.write_default(DICT, 'up_mods', lv[:mods]); Sketchup.write_default(DICT, 'up_half', lv[:half]); Sketchup.write_default(DICT, 'up_hood_auto', lv[:hauto])
        @cn = nil; @cn0 = nil; @cook = nil
        DabinFurniture::Hub.box = @box
      rescue StandardError => e
        DabinFurniture.log("통 선택 오류: #{e.class}: #{e.message}")
      end

      # 설정창 ① 그림과 '통 선택'에 보낼 것: 위에서 본 모양(가로 = 지금 장의 오른쪽 · 세로 = 앞) · 장별 길이 · 벽까지 가는 장
      # ① 카드 그림을 스케치업 화면에 보이는 방향 그대로 돌리는 값 [a, b, c, d]: 그림의 오른쪽(1,0) → 화면의 (a,b) · 그림의 아래쪽(0,1) → 화면의 (c,d)
      #   u = 그림의 오른쪽에 해당하는 실제 방향 · v = 그림의 아래쪽에 해당하는 실제 방향. 박스를 인식한 때의 화면 방향으로 한 번만 정한다 (화면을 돌려도 그림이 따라 돌지 않게)
      def view_m(u, v)
        cam = Sketchup.active_model.active_view.camera
        sr = cam.xaxis; dr = cam.direction; up = cam.up
        g = Math.hypot(dr.x, dr.y) > 0.05 ? [dr.x, dr.y] : [up.x, up.y]
        gl = Math.hypot(g[0], g[1]); sl = Math.hypot(sr.x, sr.y)
        return [1, 0, 0, 1] if gl < 1.0e-6 || sl < 1.0e-6
        sc = lambda { |w| [(w.x * sr.x + w.y * sr.y) / sl, -(w.x * g[0] + w.y * g[1]) / gl] }
        ax = lambda { |q| q[0].abs >= q[1].abs ? [q[0] >= 0 ? 1 : -1, 0] : [0, q[1] >= 0 ? 1 : -1] }
        pu = sc.call(u); pv = sc.call(v)
        a = ax.call(pu); c = ax.call(pv)
        if (a[0] * c[0] + a[1] * c[1]).abs > 0          # 비스듬히 봐서 둘이 같은 쪽으로 읽히면: 아래쪽을 오른쪽과 직각으로 맞춘다
          c = a[0].zero? ? [pv[0] >= 0 ? 1 : -1, 0] : [0, pv[1] >= 0 ? 1 : -1]
        end
        [a[0], a[1], c[0], c[1]]
      rescue StandardError
        [1, 0, 0, 1]
      end

      def legs_info
        if @box[:leg3] && @m3 && @box[:split]                      # ㄷ자: 세 장 (왼쪽 · 가운데 · 오른쪽 순서)
          all = [@box] + mates3
          @vo3 ||= begin
            cen = lambda { |k| b = all.find { |q| q[:leg3] == k }; b ? b[:plan][:origin].offset(b[:plan][:right], b[:plan][:w].to_f * MM / 2.0) : nil }
            cl = cen.call('sl'); cm = cen.call('mid'); cr = cen.call('sr')
            cl && cm && cr ? view_m(cr - cl, Geom::Point3d.linear_combination(0.5, cl, 0.5, cr) - cm) : [1, 0, 0, 1]
          rescue StandardError
            [1, 0, 0, 1]
          end
          return { vo: @vo3, three: %w[sl mid sr].map { |k| b = all.find { |q| q[:leg3] == k }; b ? { k: k, name: LEG3[k], len: b[:plan][:w].round, cur: (b.equal?(@box) ? 1 : 0) } : nil }.compact,
                   lens: [@box[:plan][:w].round, 0], curname: LEG3[@box[:leg3]] }
        end
        sp = @box[:split]; mb = mate_box
        return nil unless sp && mb && mb[:split]
        pl = @box[:plan]
        to2 = lambda { |q| v = q - pl[:origin]; [((v % pl[:right]) / MM).round, ((v % pl[:out]) / MM).round] }
        @vo2 ||= begin                             # 카드의 기준: 긴 장이 가로(위) · 짧은 장이 세로(왼쪽 아래) · 구석이 왼쪽 위
          long_cur = (@box[:lens] || [])[0].to_f >= (@box[:lens] || [])[1].to_f
          rl = long_cur ? sp[:rect] : mb[:split][:rect]; rs = long_cur ? mb[:split][:rect] : sp[:rect]
          cen = lambda { |r| Geom::Point3d.new(r.sum(&:x) / r.size, r.sum(&:y) / r.size, r.sum(&:z) / r.size) }
          axs = lambda { |r| e1 = r[1] - r[0]; e2 = r[2] - r[1]; e1.length >= e2.length ? e1 : e2 }
          d = cen.call(rs) - cen.call(rl)
          u = axs.call(rl); u.reverse! if (d % u) > 0
          v = axs.call(rs); v.reverse! if (d % v) < 0
          view_m(u, v)
        rescue StandardError
          nil
        end
        { vo: @vo2, poly: sp[:poly].map { |q| to2.call(q) }, cur: sp[:rect].map { |q| to2.call(q) }, mate: mb[:split][:rect].map { |q| to2.call(q) },
          wall: (@box[:wall] ? 'cur' : 'mate'), lens: [(@box[:lens] || [])[0].to_f.round, (@box[:lens] || [])[1].to_f.round] }
      rescue StandardError
        nil
      end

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
        rewall
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      # 설정창 ①에서 '이 장이 벽까지 / 옆 장이 벽까지'를 바꿨다: ㄱ자 박스에서 읽어 둔 다른 쪽 길이로 바꿔 든다 (박스를 다시 누르지 않아도 된다)
      def rewall
        if @box[:alts3] && @box[:split]                            # ㄷ자: 고른 코너 조합에 맞는 길이로 바꿔 든다
          nb = DabinFurniture::BoxTool.pick3(@box)
          if (nb[:plan][:w] - @box[:plan][:w]).abs > 0.5 || nb[:plan][:origin].distance(@box[:plan][:origin]) > 0.01
            nb[:topsel] = @box[:topsel] if @box[:topsel]
            @box = nb
            @cn = nil; @cn0 = nil; @cook = nil
            DabinFurniture::Hub.box = @box
          end
          return
        end
        alt = @box[:alt]
        return unless alt && @box[:split]
        me = @box[:lens] ? DabinFurniture::BoxTool.wall_me?(@box[:lens]) : (@box[:wall] ? true : false)
        return if me == (@box[:wall] ? true : false)
        old = @box.reject { |k, _| k == :alt }
        @box = alt.merge(alt: old.reject { |k, _| k == :topsel })
        @box[:topsel] = old[:topsel] if old[:topsel]
        @cn = nil; @cn0 = nil; @cook = nil
        DabinFurniture::Hub.box = @box
      rescue StandardError => e
        DabinFurniture.log("벽까지 가는 장 바꾸기 오류: #{e.class}: #{e.message}")
      end

      def onReturn(_view); commit; end

      # 설정창에서 지금 펼친 칸 (1 코너 · 2 몰딩 · 3 양쪽 마감 · 4 후드 · 5 통 나누기)
      def stage(json)
        v = JSON.parse(json.to_s)
        @stage = (v['stage'].to_i == 7 ? 2 : v['stage'].to_i) if v.is_a?(Hash) && v['stage'].to_i.positive?      # (7 = 손잡이 칸: 코너 · 몰딩 칸처럼 통 미리보기 없이)
        hood_legs(v['hw']) if v.is_a?(Hash) && v.key?('hw')
        pick_leg if v.is_a?(Hash) && v['pickleg'].to_i == 1
        pick_leg3(v['pickleg3'].to_s) if v.is_a?(Hash) && LEG3.key?(v['pickleg3'].to_s)
      rescue StandardError
        nil
      end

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
          mb = nil; rest = []; m3 = []
          if @box[:split]                                          # ㄱ자·ㄷ자 덩어리: 클릭할 때는 나누지 않고, 만들 때 비로소 이 다리만 떼어 낸다 (되돌리기 한 번에 덩어리로 돌아간다)
            mb = mate_box                                          # ㄱ자 박스의 옆 장: 이 장을 만든 다음 바로 이어서 만든다 (Enter 한 번에 둘 다)
            m3 = mates3                                            # ㄷ자 박스의 나머지 두 장 (Enter 한 번에 세 장 다)
            nbx = DabinFurniture::BoxTool.new.split_box(model, @box, false)
            raise 'ㄱ자 박스에서 이 다리를 떼어 내지 못했습니다.' unless nbx
            rest = (nbx[:rest] || []).map { |q| q[:g] }
            @box = nbx
            @cn = nil
            if m3.size == 2                                        # ㄷ자: 남은 덩어리 대신, 나머지 두 장의 자리를 박스 하나씩으로 세워 둔다 (먼저 만드는 장이 이 박스를 보고 코너를 맞춘다)
              rest.each { |g| g.erase! if g.valid? }
              rest = m3.map do |b3|
                g = model.active_entities.add_group
                f = g.entities.add_face(b3[:split][:rect])
                f.reverse! if f.normal.z < 0
                f.pushpull(b3[:split][:h])
                g.set_attribute(DICT, 'leg', 1)
                g
              end
              mb = nil
            end
          end
          @box = Closet.open_sets(model, @box, 'upper') if defined?(Closet) && Closet.respond_to?(:open_sets)      # 근처의 상부장 세트는 다리별로 잠깐 풀어 놓고 만든다 (끝에 다시 합친다)
          uo = Upper.opts
          @cook = nil                                              # (박스가 나뉘었을 수 있으니 인덕션 자리는 지금 박스로 다시 찾는다)
          uo = uo.merge(cook: cook_x) if uo[:hauto]                 # 미리보기와 똑같이: 후드를 아래 인덕션에 맞춘다
          uo = uo.merge(cl: (@box[:pre] || {})[:l], cr: (@box[:pre] || {})[:r]) if @box[:trim]
          Build.build(model, plan, @box[:h], @box[:d], uo, @box[:ents].grep(Sketchup::Group))
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          if mb && rest.size == 1 && rest[0].valid?                 # 옆 장: 남은 박스 자리에, 그 장에 정해 둔 통 구성(안 만졌으면 자동)으로 만든다
            lv = leg_saved(mb)
            mods2 = begin
              JSON.parse(lv[:mods].to_s.tr("'", '"')).map { |m| Upper.fix(m) }
            rescue StandardError
              []
            end
            uo2 = Upper.opts.merge(n: [lv[:n].to_i, 0].max, mods: mods2, half: (HALVES.key?(lv[:half].to_s) ? lv[:half].to_s : 'none'), hauto: lv[:hauto].to_i == 1)
            uo2 = uo2.merge(cook: Upper.sense_cook(model, mb[:plan], mb[:d])) if uo2[:hauto]
            Build.build(model, mb[:plan], mb[:h], mb[:d], uo2, [rest[0]])
            rest[0].erase! if rest[0].valid?
          end
          if m3.size == 2 && rest.size == 2                         # ㄷ자의 나머지 두 장: 그 장에 정해 둔 통 구성(안 만졌으면 자동)으로 이어서 만든다
            m3.each_with_index do |b3, i|
              next unless rest[i].valid?
              lv = leg_saved(b3)
              mods3 = begin
                JSON.parse(lv[:mods].to_s.tr("'", '"')).map { |m| Upper.fix(m) }
              rescue StandardError
                []
              end
              uo3 = Upper.opts.merge(n: [lv[:n].to_i, 0].max, mods: mods3, half: (HALVES.key?(lv[:half].to_s) ? lv[:half].to_s : 'none'), hauto: lv[:hauto].to_i == 1)
              uo3 = uo3.merge(cook: Upper.sense_cook(model, b3[:plan], b3[:d])) if uo3[:hauto]
              Build.build(model, b3[:plan], b3[:h], b3[:d], uo3, [rest[i]])
              rest[i].erase! if rest[i].valid?
            end
          end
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

      # 양쪽 마감 미리보기: 이 장과 (ㄱ자면) 옆 장의 끝에 서는 EP · 서라운딩을 주황 덩어리로 그린다
      def draw_ends(view)
        list = [[plan, result]]
        mb = mate_box
        if mb && @box[:split] && @box[:split][:rect]
          c = @box[:split][:rect]
          ctr = Geom::Point3d.new(c.map { |q| q.x.to_f }.sum / 4.0, c.map { |q| q.y.to_f }.sum / 4.0, c[0].z)
          x = ((ctr - mb[:plan][:origin]) % mb[:plan][:right]) / MM
          side = x < mb[:plan][:w] / 2.0 ? :cl : :cr            # 옆 장에서 코너가 있는 쪽 (그쪽 끝에는 EP 가 서지 않는다)
          list << [mb[:plan], Upper.calc(Upper.opts.merge(n: 0, mods: [], half: 'none', cook: nil, side => { t: :butt, x: 0.0 }), mb[:plan][:w], mb[:h], mb[:d])]
        end
        mates3.each do |b3|                                        # ㄷ자: 나머지 두 장 (코너 쪽 끝에는 EP 가 서지 않는다)
          cs = (b3[:pre] || {})
          list << [b3[:plan], Upper.calc(Upper.opts.merge(n: 0, mods: [], half: 'none', cook: nil, cl: cs[:l], cr: cs[:r]), b3[:plan][:w], b3[:h], b3[:d])]
        end
        view.line_stipple = ''
        list.each do |pl, res|
          next if res[:error]
          res[:parts].each do |nm, kind, x0, x1, d0, d1, z0, z1|
            next unless (kind == :ep && nm.to_s.start_with?('EP(')) || nm.to_s.start_with?('서라운딩(')
            pt3 = lambda { |xx, dd, zz| pl[:origin].offset(pl[:right], xx * MM).offset(pl[:out], dd * MM).offset(Z_AXIS, zz * MM) }
            c8 = [[x0, d0, z0], [x1, d0, z0], [x1, d1, z0], [x0, d1, z0], [x0, d0, z1], [x1, d0, z1], [x1, d1, z1], [x0, d1, z1]].map { |q| pt3.call(*q) }
            view.drawing_color = Sketchup::Color.new(224, 120, 50, 210)
            view.draw(GL_QUADS, [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]].flat_map { |q| q.map { |i| c8[i] } })
            view.line_width = 2; view.drawing_color = Sketchup::Color.new(150, 70, 20)
            view.draw(GL_LINES, [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]].flat_map { |a, b| [c8[a], c8[b]] })
          end
        end
      rescue StandardError => e
        DabinFurniture.log("양쪽 마감 미리보기 오류: #{e.class}: #{e.message}")
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[0, 0, 0], [plan[:w], @box[:d] + 300, @box[:h]]].each { |q| bb.add(world(*q)) }
        bb
      end

      # 미리보기: 문(파랑) · 후드 통(주황 테두리와 글씨) · EP(보라). 통 번호를 문 위에 적는다
      def draw(view)
        DabinFurniture::BoxTool.draw_corner_top(view, @box, (@box[:leg3] && @m3 ? [@box] + mates3 : nil)) if @box[:split] && @box[:topsel]      # ㄱ자 박스: 어느 장이 벽까지 가는지 색으로 (설정창 ①을 바꾸면 바로 바뀐다)
        if @box[:topsel] && !@box[:split]                           # 일자 박스: 인식한 윗면을 ㄱ자와 같은 진한 파랑으로 칠해 둔다 (통 미리보기가 안 뜨는 칸에서도 인식된 것이 보이게)
          upv0 = Geom::Vector3d.new(0, 0, 2.0 * MM)
          view.drawing_color = Sketchup::Color.new(31, 100, 214, 235)
          view.draw(GL_TRIANGLES, @box[:topsel][:tris].map { |q| q + upv0 })
          view.line_stipple = ''; view.line_width = 3; view.drawing_color = Sketchup::Color.new(15, 63, 150)
          view.draw(GL_LINE_LOOP, @box[:topsel][:loop].map { |q| q + upv0 })
        end
        if (@stage || 1) == 3 && !@box[:edit]                      # 양쪽 마감 칸: 장의 양끝(EP · 서라운딩)만 보여 준다
          draw_ends(view)
          return
        end
        if (@stage || 1) >= 4 && (@mate || @m3) && @box[:split] && @box[:split][:rect]      # 통을 만지는 칸: 지금 만지는 장을 박스 위에 주황 테두리로 표시한다
          upv = Geom::Vector3d.new(0, 0, @box[:split][:h].to_f + 4.0 * MM)
          view.line_stipple = ''; view.line_width = 5; view.drawing_color = Sketchup::Color.new(224, 120, 50)
          view.draw(GL_LINE_LOOP, @box[:split][:rect].map { |q| q + upv })
        end
        return if (@stage || 1) < 4 && !@box[:edit]                # 코너 · 몰딩 · 양쪽 마감을 고르는 동안에는 통 미리보기를 띄우지 않는다 (통을 만지는 칸부터 보여 준다)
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
        { w: w.round(1), h: h.round(1), d: d.round(1), ghost: tool.ghost?, n: n, nf: res[:info][:nf].to_i, nfull: res[:info][:nfull].to_i, fc: res[:info][:fc].to_s, ah: res[:info][:ah].to_i, auto: o[:n].zero?, half: o[:half], mould: o[:mould],
          ep_l: o[:ep_l], ep_r: o[:ep_r], cno: o[:cno], handle: o[:handle].to_s, wall: Sketchup.read_default(DICT, 'up_wall', 'long').to_s == 'short' ? 'short' : 'long', wall3: (%w[mm ss sm ms].include?(Sketchup.read_default(DICT, 'up_wall3', 'mm').to_s) ? Sketchup.read_default(DICT, 'up_wall3', 'mm').to_s : 'mm'), side: o[:side], epb: (DabinFurniture.ep_back? ? 1 : 0), legs: (tool.respond_to?(:legs_info) ? tool.legs_info : nil), one: (tool.respond_to?(:straight?) && tool.straight? ? 1 : 0), rnd_l: DabinFurniture.round?(:l), rnd_r: DabinFurniture.round?(:r), rad: DabinFurniture.round_r.round, hood_file: File.exist?(o[:hood_path]) ? File.basename(o[:hood_path]) : '',
          hauto: (o[:hauto] && res[:info][:mods].any? { |q| q[:hood] } && res[:notes].any? { |t| t.include?('인덕션') }) ? 1 : 0,
          want: [[Sketchup.read_default(DICT, 'up_hood_want', 0).to_i, 0].max, 3].min, cook: ((tool.respond_to?(:cook_x) && tool.cook_x) ? 1 : 0), cookelse: ((tool.respond_to?(:cook_else?) && !(tool.respond_to?(:cook_x) && tool.cook_x) && tool.cook_else?) ? 1 : 0),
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
html,body{overflow-y:auto}
.step{border:1px solid #d6dae0;border-radius:10px;padding:8px 10px;margin:6px 8px;background:#fff}
.sth{font-weight:bold;font-size:14px;margin-bottom:6px}.sth i{display:inline-block;width:22px;height:22px;line-height:22px;border-radius:11px;background:#1f64d6;color:#fff;text-align:center;font-style:normal;margin-right:8px}
.cards{display:flex;gap:8px;flex-wrap:wrap}.card{border:1px solid #d6dae0;border-radius:8px;padding:6px 8px;cursor:pointer;background:#fafafa;width:176px}.card.on{border:2px solid #e07832;background:#fff7f0}.card b{display:block;font-size:13px}.card span{font-size:11px;color:#5d6877}
.arr{text-align:center;color:#5d6877;font-size:11px;line-height:11px}
.sth{cursor:pointer;margin-bottom:0}.step.open .sth{margin-bottom:8px}.step:not(.open){background:#f6f8fb}.step:not(.open) .sth i{background:#9aa6b8}
.sum{font-weight:normal;color:#1857c2;font-size:12.5px;margin-left:10px}.tip{font-size:12px;color:#5d6877;margin-bottom:6px}
.card.sm{width:128px}.nx{margin-left:auto;border:1px solid #1f64d6;background:#fff;color:#1f64d6;border-radius:16px;padding:6px 14px;font-family:inherit;font-size:13px;font-weight:bold;cursor:pointer}
.hubpick .rndside{display:none}.hubtabs .epside{display:none}#picslot4 .pic,#picslot5 .pic{margin:8px 0}.card svg{max-width:100%;height:auto}#cnocards .card{width:150px}.pic{margin:6px 8px}
</style></head><body>
#{DabinFurniture::Hub.tabs_html('upper')}
<div class="head">상부장<span id="size"></span></div>
<div class="step" id="st1"><div class="sth" onclick="go(1)"><i>1</i>자리 · 코너<span class="sum" id="s1"></span></div><div id="b1"><div class="tip">박스 윗면을 눌러 인식합니다 · ㄱ자 박스 위에 색으로 표시됩니다 (진한 파랑 = 구석까지 가는 장)</div><div style="display:flex;gap:10px;align-items:flex-start"><svg id="topv" width="170" height="105" viewBox="0 0 210 130" style="flex:none;display:none"></svg><div class="cards" id="cnocards"></div></div><div id="cnoprev"></div><div class="line" style="margin-top:6px"><button class="nx" onclick="go(2)">다음 ▼</button></div></div></div>
<div class="step" id="st2"><div class="sth" onclick="go(2)"><i>2</i>위 몰딩<span class="sum" id="s2"></span></div><div id="b2"><div class="tip">옆에서 본 모습 (왼쪽이 벽 · 위가 천장 · 오른쪽이 문)</div><div class="cards" id="mouldcards"></div><div class="line" style="margin-top:6px"><button class="nx" onclick="go(3)">다음 ▼</button></div></div></div>
<div class="step" id="st3"><div class="sth" onclick="go(3)"><i>3</i>양쪽 마감<span class="sum" id="s3"></span></div><div id="b3"><div class="tip">위에서 자른 모습 (아래가 문 쪽) · ㄱ자는 ㄱ자의 양쪽 끝을 막습니다 (코너 쪽은 자동으로 빠집니다)</div><div class="cards" id="epcards"></div>
  <div class="line" style="margin-top:8px"><b style="width:auto;white-space:nowrap">막을 끝</b><div class="chips" id="epsides"></div><button class="nx" onclick="go(7)">다음 ▼</button></div>
  <div class="line"><b style="width:auto;white-space:nowrap">끝 라운드</b><div class="chips" id="rnd"></div></div></div></div>
<div class="pic" id="picwrap"><svg id="pic" width="680" height="250" viewBox="0 0 680 250"></svg></div>
<div class="step" id="st7"><div class="sth" onclick="go(7)"><i>4</i>손잡이<span class="sum" id="s7"></span></div><div id="b7"><div class="tip">문을 앞에서 본 모습 (문 아래쪽) · 점선 = 통 밑면</div><div class="cards" id="handcards"></div><div class="line" style="margin-top:6px"><button class="nx" onclick="go(4)">다음 ▼</button></div></div></div>
<div class="step" id="st4"><div class="sth" onclick="go(4)"><i>5</i>후드<span class="sum" id="s4"></span></div><div id="b4">
  <div class="tip">넣을 장을 고르고 후드를 누릅니다 · 같은 후드를 한 번 더 누르면 빠집니다 (아래에 인덕션이 있으면 그 위로 자동으로 맞춰집니다)</div>
  <div class="line" id="legrow4"><b style="width:auto;white-space:nowrap">넣을 장</b><div class="chips" id="legs4"></div></div>
  <div class="cards" id="hoodcards"></div>
  <div id="picslot4"></div>
  <div class="line"><div class="chips"><span id="hname"></span></div><button class="nx" onclick="go(5)">다음 ▼</button></div>
  <div class="line" id="hxrow" style="margin-top:8px"><b>후드 위치</b><div class="chips"><button onclick="hmove(-1)">◀</button><span class="num" id="hx" style="min-width:120px"></span><button onclick="hmove(1)">▶</button><button onclick="hmove(0)">가운데</button></div></div></div></div>
<div class="step" id="st5"><div class="sth" onclick="go(5)"><i>6</i>통 선택 · 나누기<span class="sum" id="s5"></span></div><div id="b5">
  <div class="line" id="legrow"><b style="width:auto;white-space:nowrap">만질 장</b><div class="chips" id="legs"></div><span class="tip" id="legtip" style="margin:0"></span></div>
  <div id="picslot5"></div>
  <div class="line"><div class="chips"><button onclick="sketchup.step(1)" title="통 하나 추가 (→ 키)">한통 추가</button><button onclick="addhalf()" title="문 한 짝짜리 반통을 끝에 넣습니다. 한 번 더 누르면 반통 둘이 한 통이 됩니다">반통 추가</button><button onclick="sketchup.change(JSON.stringify({reset:1}))" title="통 구성을 처음 상태(자동)로 되돌립니다 (몰딩 · 마감은 그대로)">초기화</button><b id="cn" style="margin-left:10px;font-size:13px;color:#4a5564;font-weight:normal"></b></div></div>
  <div class="tip" style="margin:6px 0 0">통을 빼려면 그림에서 통을 누르고 Delete · 통 순서는 그림에서 마우스로 끌어 옮깁니다</div></div></div>
<div class="row"><div class="box"><div id="notes"></div></div></div>
<div class="foot"><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="mk()">만들기 (Enter)</button></div>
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
function pic(){var o='',W=S.w,H=S.h,k=Math.min(640/W,190/H),x0=(680-W*k)/2,by=Math.round(H*k)+18,PH=by+40,f=S.info||{};      // 그림 높이를 장 높이에 맞춘다 (길고 낮은 장이 빈 칸 맨 아래에 붙어 보이지 않게)
  function R(a,b,z0,z1,fill,st,sw,ex){return '<rect x="'+(x0+a*k)+'" y="'+(by-z1*k)+'" width="'+Math.max((b-a)*k,0.6)+'" height="'+Math.max((z1-z0)*k,0.6)+'" fill="'+fill+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||0.7)+'" '+(ex||'')+'/>';}
  o+='<rect x="0" y="0" width="680" height="'+PH+'" rx="8" fill="#eceef2"/>';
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
  o+='<text x="340" y="'+(by+31)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">전체 '+Math.round(W)+' × '+Math.round(H)+' — 통을 끌어서 순서를 바꿉니다 · 통을 누르고 Delete = 그 통 빼기 (점선 = 문)</text>';
  o+='<rect id="mk" x="0" y="'+(by-H*k-4)+'" width="4" height="'+(H*k+8)+'" rx="2" fill="#f08a24" style="display:none;pointer-events:none"/>';PG={x0:x0,k:k};
  (S.parts||[]).forEach(function(p){if(p[0]!='door'||p[2]-p[1]<80||p[6]-p[5]<60)return;o+='<text x="'+(x0+(p[1]+p[2])/2*k)+'" y="'+(by-(p[5]+p[6])/2*k+(p[6]-p[5]>400?-14:4))+'" font-size="10.5" font-weight="bold" fill="#1857c2" text-anchor="middle" style="pointer-events:none">'+Math.round(p[2]-p[1])+'</text>';});
  el('pic').setAttribute('height',PH);el('pic').setAttribute('viewBox','0 0 680 '+PH);el('pic').innerHTML=o;}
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

var OPEN=1,HOPEN=false,HN=['없음','하츠 IB60S-HZ(D) 하이드 600','하츠 침니 화이트 600','하츠 침니 화이트 900'];
function card(on,svg,t,sub,fn,sm){return '<div class="card'+(sm?' sm':'')+(on?' on':'')+'" onclick="'+fn+'">'+svg+'<b>'+t+'</b><span>'+sub+'</span></div>';}
function go(n){OPEN=n;fold();sketchup.change(JSON.stringify({stage:n}));}      // 지금 펼친 칸을 스케치업에도 알린다 (통 미리보기는 통을 만지는 칸부터 보여 준다)
function pk(x,n){send(x);}      // 그림을 골라도 다음 칸으로 넘어가지 않는다 (다음 ▼ 을 눌러야 넘어간다)
function fold(){if(!S)return;var T3=S.legs&&S.legs.three,W3={mm:'가운데 장이 양쪽 구석까지',ss:'양옆 장이 구석까지',sm:'왼쪽 장 + 가운데 장(오른쪽 구석)',ms:'가운데 장(왼쪽 구석) + 오른쪽 장'};var sm=['',S.one?'일자 장 (코너 없음)':S.cno?'코너 활용 (ㄱ자 한 통)':T3?W3[S.wall3]+' (코너 EP)':(S.wall=='short'?'짧은 장이 벽까지 (코너 EP 한 장)':'긴 장이 벽까지 (코너 EP 한 장)'),S.mould=='none'?'무몰딩':(S.mould=='in'?'속몰딩 30':'몰딩 40'),
    (!S.ep_l&&!S.ep_r?'없음':(S.side=='sur'?'서라운딩':(S.epb?'EP · 문 뒤':'EP · 문짝과 맞춤'))+(S.ep_l&&S.ep_r?' · 양쪽':S.ep_l?' · 왼쪽':' · 오른쪽'))+(S.side!='sur'&&((S.rnd_l&&S.ep_l)||(S.rnd_r&&S.ep_r))?' · 끝 라운드 R'+S.rad:''),
    (function(){var t=[];(S.info.mods||[]).forEach(function(m,i){if(m.hood)t.push((i+1)+'통 '+HN[m.chim||1]);});return t.length?t.join(' · '):'없음';})(),
    (S.legs?(T3?S.legs.curname:legname(true))+' '+S.legs.lens[0]+' · ':'')+S.nf+'통'+(S.half!='none'?' + 반통':'')];
  sm[7]=S.handle=='knob'?'원형 손잡이':(S.handle=='pull'?'ㄷ자 손잡이':'없음 (문 밑을 잡고 엽니다)');
  for(var q7=0,i;q7<6;q7++){i=[1,2,3,7,4,5][q7];el('b'+i).style.display=i==OPEN?'':'none';el('s'+i).textContent=i==OPEN?'':sm[i];el('st'+i).className='step'+(i==OPEN?' open':'');}
  var PIC=OPEN==5,pw=el('picwrap'),hb=PIC?el('picslot'+OPEN):null;if(hb&&hb.appendChild&&pw.parentNode!==hb)hb.appendChild(pw);      // 통 그림은 펼친 칸(후드 · 통 선택) 안에 넣는다
  pw.style.display=PIC?'':'none';}
function cards(){
  var mk=function(k){var ty=k=='none'?12:(k=='in'?21:23),dy=k=='none'?12:(k=='in'?17:25);      // 옆에서 본 모습: 왼쪽 벽 · 위 천장 · 통 · 문(오른쪽) · 몰딩(주황)
    var o='<svg width="160" height="92" viewBox="0 0 160 92"><rect x="14" y="4" width="8" height="88" fill="#c9c9c9"/><rect x="14" y="4" width="138" height="5" fill="#5a5a5a"/>';
    o+='<rect x="22" y="'+ty+'" width="82" height="'+(84-ty)+'" fill="#f1efe9" stroke="#5d6877"/><line x1="22" y1="'+(ty+26)+'" x2="104" y2="'+(ty+26)+'" stroke="#b9c0ca"/>';
    if(k=='in')o+='<rect x="96" y="9" width="8" height="12" fill="#fae1c8" stroke="#e07832"/>';
    if(k=='surround')o+='<rect x="106" y="9" width="8" height="14" fill="#fae1c8" stroke="#e07832"/>';
    o+='<rect x="106" y="'+dy+'" width="8" height="'+(90-dy)+'" fill="#fff" stroke="#1f2733" stroke-width="1.4"/>';
    o+='<text x="63" y="60" text-anchor="middle" font-size="10" fill="#7a8494">통</text><text x="128" y="60" text-anchor="middle" font-size="10" fill="#7a8494">문</text>';
    return o+'</svg>';};
  el('mouldcards').innerHTML=card(S.mould=='none',mk('none'),'무몰딩','문이 맨 위까지',"pk({mould:'none'},3)")+card(S.mould=='in',mk('in'),'속몰딩','높이 30 · 문 위로 20 보임',"pk({mould:'in'},3)")+card(S.mould=='surround',mk('surround'),'몰딩','높이 40 · 문과 같은 면',"pk({mould:'surround'},3)");
  // 코너가 긴 장의 오른쪽 끝에 있으면 (긴 장을 마주 보고 설 때) 그림을 좌우로 뒤집는다 → 스케치업의 박스와 같은 쪽에 코너가 온다
  var MIR=false,VO=(S.legs&&S.legs.vo)||null,VID=!VO||(VO[0]==1&&VO[1]==0&&VO[2]==0&&VO[3]==1);
  // 카드 그림을 스케치업 화면에 보이는 방향 그대로 돌린다 (글자는 바로 서게 되돌린다)
  var ori=function(svg){if(VID)return svg;var i=svg.indexOf('>'),j=svg.lastIndexOf('</svg>');if(i<0||j<0||svg.indexOf('viewBox="')<0)return svg;
    var head=svg.slice(0,i+1),inner=svg.slice(i+1,j),vb=head.split('viewBox="')[1].split('"')[0].split(' '),hh=+(head.split('height="')[1]||'92').split('"')[0];
    var W=+vb[2],H=+vb[3],rot=VO[0]==0,W2=rot?H:W,H2=rot?W:H,e=W2/2-(VO[0]*W/2+VO[2]*H/2),f=H2/2-(VO[1]*W/2+VO[3]*H/2),dh=rot?Math.round(hh*1.25):hh,dw=Math.round(dh*W2/H2);
    return '<svg width="'+dw+'" height="'+dh+'" viewBox="0 0 '+W2+' '+H2+'"><g transform="matrix('+VO[0]+' '+VO[1]+' '+VO[2]+' '+VO[3]+' '+e+' '+f+')">'+inner+'</g></svg>';};
  var ori2=function(g){if(VID)return g;var e=116-(VO[0]*116+VO[2]*116),f=116-(VO[1]*116+VO[3]*116);
    g=g.replace(/<text x="([0-9.-]+)" y="([0-9.-]+)"/g,function(q,x,y){return '<text transform="translate('+x+' '+y+') matrix('+VO[0]+' '+VO[2]+' '+VO[1]+' '+VO[3]+' 0 0) translate('+(-x)+' '+(-y)+')" x="'+x+'" y="'+y+'"';});
    return '<g transform="matrix('+VO[0]+' '+VO[1]+' '+VO[2]+' '+VO[3]+' '+e+' '+f+')">'+g+'</g>';};
  if(S.legs&&!S.legs.three&&S.legs.cur&&S.legs.mate){var cx=function(a){var t=0;a.forEach(function(q){t+=q[0];});return t/a.length;},mr=cx(S.legs.mate)>cx(S.legs.cur),cl=S.legs.lens[0]>=S.legs.lens[1];MIR=cl?mr:!mr;}
  if(VO)MIR=false;      // (화면 방향으로 돌릴 때는 좌우 뒤집기도 그 안에 들어 있다)
  var cv=function(k){var w='<line x1="10" y1="8" x2="150" y2="8" stroke="#787878" stroke-width="5"/><line x1="10" y1="8" x2="10" y2="88" stroke="#787878" stroke-width="5"/>',D='fill="#1f64d6" stroke="#0f3f96"',L='fill="#b0cdf5" stroke="#5d6877"',P='stroke="#7f77dd" stroke-width="4"';
    return '<svg width="160" height="92" viewBox="0 0 160 92"><g'+(MIR?' transform="translate(160,0) scale(-1,1)"':'')+'>'+w+(k=='cno'?'<polygon points="13,11 150,11 150,40 42,40 42,88 13,88" fill="#78cdaa" stroke="#1d9e75"/>':(k=='long'?'<rect x="13" y="11" width="137" height="29" '+D+'/><rect x="13" y="42" width="29" height="46" '+L+'/><line x1="13" y1="41" x2="42" y2="41" '+P+'/>':'<rect x="13" y="11" width="29" height="77" '+D+'/><rect x="44" y="11" width="106" height="29" '+L+'/><line x1="43" y1="11" x2="43" y2="40" '+P+'/>'))+'</g></svg>';};
  var c3=function(k){var w='<line x1="10" y1="8" x2="150" y2="8" stroke="#787878" stroke-width="5"/><line x1="10" y1="8" x2="10" y2="88" stroke="#787878" stroke-width="5"/><line x1="150" y1="8" x2="150" y2="88" stroke="#787878" stroke-width="5"/>',D='fill="#1f64d6" stroke="#0f3f96"',L='fill="#b0cdf5" stroke="#5d6877"';
    if(k=='cno')return '<svg width="112" height="64" viewBox="0 0 160 92">'+w+'<polygon points="13,11 147,11 147,88 118,88 118,40 42,40 42,88 13,88" fill="#78cdaa" stroke="#1d9e75"/></svg>';
    var lc=k.charAt(0)=='s',rc=k.charAt(1)=='s',mx0=lc?44:13,mx1=rc?116:147;      // 왼쪽 코너 · 오른쪽 코너를 옆 장이 갖는가
    return '<svg width="112" height="64" viewBox="0 0 160 92">'+w+'<rect x="13" y="'+(lc?11:42)+'" width="29" height="'+(lc?77:46)+'" '+(lc?D:L)+'/><rect x="118" y="'+(rc?11:42)+'" width="29" height="'+(rc?77:46)+'" '+(rc?D:L)+'/><rect x="'+mx0+'" y="11" width="'+(mx1-mx0)+'" height="29" '+((!lc||!rc)?D:L)+'/></svg>';};
  if(S.one){el('cnocards').innerHTML=card(true,'<svg width="160" height="92" viewBox="0 0 160 92"><line x1="10" y1="8" x2="150" y2="8" stroke="#787878" stroke-width="5"/><rect x="13" y="11" width="134" height="29" fill="#1f64d6" stroke="#0f3f96"/></svg>','일자 장','코너가 없어 고를 것이 없습니다',"go(2)");}
  else if(S.legs&&S.legs.three){var w3=function(k,t,sub){return card(!S.cno&&S.wall3==k,ori(c3(k)),t,sub,"pk({cno:'0',wall3:'"+k+"'},2)",1);};
    el('cnocards').innerHTML=w3('mm','가운데 장이 구석까지','양쪽 구석 다 가운데 장')+w3('ss','양옆 장이 구석까지','가운데 장은 그 사이')+w3('sm','한쪽씩 ①','왼쪽 구석 = 왼쪽 장')+w3('ms','한쪽씩 ②','오른쪽 구석 = 오른쪽 장')+card(!!S.cno,ori(c3('cno')),'코너 활용','코너마다 ㄱ자 한 통',"pk({cno:'1'},2)",1);}
  else el('cnocards').innerHTML=card(!S.cno&&S.wall!='short',ori(cv('long')),'긴 장이 벽까지','진한 파랑이 구석까지 · 코너 EP 한 장',"pk({cno:'0',wall:'long'},2)")+card(!S.cno&&S.wall=='short',ori(cv('short')),'짧은 장이 벽까지','진한 파랑이 구석까지 · 코너 EP 한 장',"pk({cno:'0',wall:'short'},2)")+card(!!S.cno,ori(cv('cno')),'코너 활용','ㄱ자 한 통 · 문 두 짝',"pk({cno:'1'},2)");
  var ev=function(k){var body='<rect x="'+(k=='sur'?30:(k=='none'?12:20))+'" y="8" width="'+(k=='sur'?70:(k=='none'?88:80))+'" height="38" fill="#f1efe8" stroke="#5d6877"/>',E='fill="#cecbf6" stroke="#7f77dd"',D='fill="#e6f1fb" stroke="#1f64d6"';
    var x=k=='back'?'<rect x="12" y="8" width="8" height="38" '+E+'/><rect x="12" y="50" width="88" height="7" '+D+'/>':(k=='front'?'<rect x="12" y="8" width="8" height="49" '+E+'/><rect x="22" y="50" width="78" height="7" '+D+'/>':(k=='sur'?'<rect x="12" y="50" width="18" height="7" fill="#fae1c8" stroke="#e07832"/><rect x="32" y="50" width="68" height="7" '+D+'/>':'<rect x="12" y="50" width="88" height="7" '+D+'/>'));
    return '<svg width="112" height="64" viewBox="0 0 112 64">'+body+x+'</svg>';};
  var any=S.ep_l||S.ep_r,on2=any?{}:{ep_l:'1',ep_r:'1'},tp=!any?'none':(S.side=='sur'?'sur':(S.epb?'back':'front'));
  EPON=on2;
  el('epcards').innerHTML=card(tp=='back',ev('back'),'EP · 문 뒤','문이 EP 앞날을 덮음',"ept('ep','back')",1)+card(tp=='front',ev('front'),'EP · 문짝과 맞춤','EP 가 앞에서 보임',"ept('ep','front')",1)+card(tp=='sur',ev('sur'),'서라운딩','옆에 60 테',"ept('sur','')",1)+card(tp=='none',ev('none'),'없음','통 옆판 그대로',"send({ep_l:'0',ep_r:'0'})",1);
  el('epsides').innerHTML='<button class="'+(S.ep_l?'on':'')+'" onclick="tg(1)">왼쪽</button><button class="'+(S.ep_r?'on':'')+'" onclick="tg(2)">오른쪽</button>';
  // 코너 부위를 위에서 본 그림: 고른 방식대로 (구석까지 가는 장 + 코너 EP + 경첩대 / 코너 활용 ㄱ자 한 통). ㄷ자는 왼쪽 · 오른쪽 코너를 나란히
  var cgeo=function(mode,own,mir){
    var P=function(x,y){var t;if(own=='b'){t=x;x=y;y=t;}if(mir)x=232-x;return [x,y];};
    var R=function(x0,y0,x1,y1,st){var a=P(x0,y0),b=P(x1,y1);return '<rect x="'+Math.min(a[0],b[0])+'" y="'+Math.min(a[1],b[1])+'" width="'+Math.abs(b[0]-a[0])+'" height="'+Math.abs(b[1]-a[1])+'" '+st+'/>';};
    var T=function(x,y,t,st){var a=P(x,y);return '<text x="'+a[0]+'" y="'+(a[1]+4)+'" text-anchor="middle" font-size="11" '+st+'>'+t+'</text>';};
    var C=function(x,y){var a=P(x,y);return '<circle cx="'+a[0]+'" cy="'+a[1]+'" r="4" fill="#c0392b"/>';};
    var L=function(x0,y0,x1,y1){var a=P(x0,y0),b=P(x1,y1);return '<line x1="'+a[0]+'" y1="'+a[1]+'" x2="'+b[0]+'" y2="'+b[1]+'" stroke="#787878" stroke-width="6"/>';};
    var W='fill="#fbfbf9" stroke="#9aa3af"',D='fill="#e6f1fb" stroke="#1f64d6"',o=L(8,8,226,8)+L(8,8,8,226);
    if(mode=='cno'){
      var pts=[[12,12],[150,12],[150,66],[66,66],[66,150],[12,150]].map(function(q){return P(q[0],q[1]).join(',');}).join(' ');
      o+=R(150,12,224,66,W)+R(12,150,66,224,W)+'<polygon points="'+pts+'" fill="#bfe8d6" stroke="#1d9e75" stroke-width="2"/>';
      o+=R(72,68,150,74,D)+R(68,72,74,150,D)+C(148,71)+C(71,148);
      o+=T(46,40,'ㄱ자 한 통','font-weight="bold" fill="#0f6e52"')+T(112,90,'문 1','font-weight="bold" fill="#1f64d6"')+T(92,114,'문 2','font-weight="bold" fill="#1f64d6"');
    }else{
      o+=R(12,12,224,66,W)+R(12,12,170,66,'fill="#dbe7fb" stroke="#1f64d6" stroke-width="2"')+R(12,76,62,224,W)+R(62,80,68,224,'fill="#eef3fb" stroke="#9bbcec"');
      o+=R(12,66,66,72,'fill="#cecbf6" stroke="#7f77dd"')+R(66,48,72,66,'fill="#e07832" stroke="#96481a"')+R(70,66,118,72,D)+R(120,66,170,72,D)+C(73,69)+C(168,69);
      o+=T(92,36,((own=='b')!=(!VID&&VO[0]==0)?'코너 통':'코너 통 (안쪽까지 한 통)'),'font-weight="bold" fill="#1f64d6"')+T(94,(own=='b'?98:88),'문 1','font-weight="bold" fill="#1f64d6"')+T(146,(own=='b'?98:88),'문 2','font-weight="bold" fill="#1f64d6"')+T(37,150,'옆 장','fill="#7a8494"');
    }
    return o;};
  var leg='<span style="display:inline-block;width:10px;height:10px;border-radius:5px;background:#c0392b;margin-right:4px"></span>경첩 ';
  var legE='<span style="display:inline-block;width:14px;height:8px;background:#cecbf6;border:1px solid #7f77dd;margin:0 4px 0 10px"></span>코너 EP 한 장 <span style="display:inline-block;width:8px;height:12px;background:#e07832;margin:0 4px 0 10px"></span>경첩대 (코너 쪽 문을 다는 세로 판)';
  var legC=' · 코너 쪽 옆판이 없어 속이 한 통 · 문은 코너 반대쪽에 달려 155° 로 열림';
  var box=function(g,cap){return '<div style="flex:1;min-width:0"><div class="tip" style="margin:0 0 2px">'+cap+'</div><svg viewBox="0 0 232 232" style="background:#eef0f4;border-radius:8px;width:100%;max-width:330px;height:auto;display:block">'+ori2(g)+'</svg></div>';};
  if(S.one)el('cnoprev').innerHTML='';
  else if(S.legs&&S.legs.three){
    var lm=S.cno?'cno':'ep',lo=S.wall3.charAt(0)=='m'?'a':'b',ro=S.wall3.charAt(1)=='m'?'a':'b';
    el('cnoprev').innerHTML='<div style="display:flex;gap:10px;margin-top:8px">'+box(cgeo(lm,lo,false),'왼쪽 코너'+(S.cno?'':' — '+(lo=='a'?'가운데 장':'왼쪽 장')+'이 구석까지'))+box(cgeo(lm,ro,true),'오른쪽 코너'+(S.cno?'':' — '+(ro=='a'?'가운데 장':'오른쪽 장')+'이 구석까지'))+'</div><div class="tip" style="margin-top:4px">'+leg+(S.cno?legC:legE)+'</div>';
  }else{
    var ow=S.wall=='short'?'b':'a';
    el('cnoprev').innerHTML='<div style="display:flex;gap:12px;margin-top:8px;align-items:center">'+box(cgeo(S.cno?'cno':'ep',ow,MIR),'코너 부위를 위에서 본 모습')+'<div style="flex:1;font-size:12px;color:#4a5564;line-height:1.9">'+(S.cno?'<b style="color:#0f6e52">코너 활용 (ㄱ자 한 통)</b><br>· 선반 · 윗판 · 밑판이 ㄱ자 한 장<br>· 코너 쪽 옆판이 없어 속이 트임<br>· 문 두 짝 · 경첩은 코너 반대쪽 (155°)<br>· 코너 EP · 막음 판 없음':'<b style="color:#1f64d6">'+(ow=='a'?'긴 장':'짧은 장')+'이 구석까지</b><br>· 코너 통 = 가려지는 폭 + 문 두 짝<br>· 가려지는 앞은 코너 EP 한 장<br>· 코너 쪽 문은 경첩대에 달림 (90°)<br>· 옆 장은 코너 EP 앞에서 시작')+'<br>'+leg+'</div></div>';
  }
  var hv=function(k){var D='fill="#e6f1fb" stroke="#1f64d6"',o='<rect x="14" y="4" width="64" height="'+(k=='drop'?74:74)+'" '+D+'/><rect x="82" y="4" width="64" height="74" '+D+'/><line x1="6" y1="64" x2="154" y2="64" stroke="#5d6877" stroke-dasharray="4 3"/>';
    if(k=='drop')o+='<path d="M80 86 v-6 M74 86 h12" stroke="#e07832" stroke-width="2" fill="none"/><text x="92" y="90" font-size="10" fill="#e07832">손 넣는 자리 20</text>';
    if(k=='knob')o+='<circle cx="68" cy="66" r="5" fill="#fff" stroke="#8a8f98"/><circle cx="92" cy="66" r="5" fill="#fff" stroke="#8a8f98"/>';
    if(k=='pull')o+='<rect x="44" y="63" width="28" height="5" rx="2.5" fill="#fff" stroke="#8a8f98"/><rect x="88" y="63" width="28" height="5" rx="2.5" fill="#fff" stroke="#8a8f98"/>';
    return '<svg width="160" height="92" viewBox="0 0 160 92">'+o+'</svg>';};
  el('handcards').innerHTML=card(S.handle=='drop',hv('drop'),'손잡이 없음','문이 통보다 20 내려와 밑을 잡고 엽니다',"pk({handle:'drop'},4)")+card(S.handle=='knob',hv('knob'),'원형 손잡이','화이트 원형 30',"pk({handle:'knob'},4)")+card(S.handle=='pull',hv('pull'),'ㄷ자 손잡이','화이트 96 · 가로로',"pk({handle:'pull'},4)");
  legsdraw();
  var nx={100:150,150:200,200:300,300:100}[S.rad]||150;
  el('rnd').innerHTML='<button class="'+(S.rnd_l?'on':'')+'" onclick="rt(1)">왼쪽</button><button class="'+(S.rnd_r?'on':'')+'" onclick="rt(2)">오른쪽</button><button onclick="send({rad:'+nx+'})" title="반지름 (누를 때마다 100 → 150 → 200 → 300)">R'+S.rad+'</button><span style="font-size:12px;color:#7a8494">EP 끝의 앞 모서리를 둥글게</span>';
}
var EPON={};
function addhalf(){var nfu=S.nfull||S.nf;      // 지금 있는 통(문 두 짝)은 그대로 두고 반통만 하나 더한다 · 한 번 더 누르면 반통 둘 = 한 통
  var mq=((S.info&&S.info.mods)||[]).filter(function(m){return !m.chim;});
  if(S.half=='none'&&mq.length&&mq.every(function(m){return m.dn==1;})){send({half:'none',n:S.nf+1});return;}      // 통이 모두 문 한 짝짜리(좁은 장)면: 반통 추가 = 문 한 짝 더 → 문 폭이 모두 같게 나온다 (온통 폭의 절반짜리 좁은 문이 생기지 않게)
  if(S.half!='none'||S.ah){send({half:'none',n:nfu+1});return;}      // 반통이 이미 있으면 (자동으로 붙은 것도) 반통 둘 = 한 통
  var v={half:'r',n:nfu};
  if(S.fc=='r'&&S.mods){v.mods=[{sh:2,hood:0,hx:0}].concat(S.mods);v.hman=1;}      // 오른쪽이 코너면 반통은 왼쪽 끝에 붙는다 → 통마다의 구성(후드 자리)을 한 칸씩 밀어 제자리에 둔다
  send(v);}
function tg(w){if(w==1)send({ep_l:S.ep_l?'0':'1'});else send({ep_r:S.ep_r?'0':'1'});}
function ept(side,eps){var v={side:side};if(eps)v.eps=eps;for(var k in EPON)v[k]=EPON[k];send(v);}
function legname(cur){var L=S.legs.lens;return ((cur?L[0]>=L[1]:L[1]>L[0])?'긴 장':'짧은 장');}
// ① 위에서 본 박스 그림 (진한 파랑 = 구석까지 가는 장 · 주황 테두리 = 지금 통을 만지는 장) + ④ 통 선택
function legsdraw(){var g=S.legs,sv=el('topv');
  if(!g){sv.style.display='none';el('legrow').style.display='none';el('legrow4').style.display='none';return;}
  el('legrow').style.display='flex';el('legrow4').style.display='flex';
  if(g.three){sv.style.display='none';el('legtip').textContent='안 만진 장은 자동으로 채워집니다 · Enter 한 번에 세 장 다 만듭니다';
    el('legs').innerHTML=g.three.map(function(q){return q.cur?'<button class="on">'+q.name+' '+q.len+'</button>':'<button onclick="pl3(&quot;'+q.k+'&quot;)">'+q.name+' '+q.len+'</button>';}).join('');el('legs4').innerHTML=el('legs').innerHTML;return;}      // 늘 왼쪽 · 가운데 · 오른쪽 순서
  var xs=g.poly.map(function(q){return q[0];}),ys=g.poly.map(function(q){return q[1];}),x0=Math.min.apply(null,xs),x1=Math.max.apply(null,xs),y0=Math.min.apply(null,ys),y1=Math.max.apply(null,ys);
  var k=Math.min(180/(x1-x0),100/(y1-y0)),P=function(q){return (15+(q[0]-x0)*k).toFixed(1)+','+(15+(q[1]-y0)*k).toFixed(1);},pts=function(a){return a.map(P).join(' ');};
  var C=function(a){var cx=0,cy=0;a.forEach(function(q){cx+=q[0];cy+=q[1];});return [15+(cx/4-x0)*k,15+(cy/4-y0)*k];};
  var wr=g.wall=='cur'?g.cur:g.mate,o='<polygon points="'+pts(g.poly)+'" fill="'+(S.cno?'#78cdaa':'#b0cdf5')+'" stroke="#5d6877"/>';
  if(!S.cno)o+='<polygon points="'+pts(wr)+'" fill="#1f64d6" stroke="#0f3f96"/>';
  o+='<polygon points="'+pts(g.cur)+'" fill="none" stroke="#e07832" stroke-width="3"/>';
  var c1=C(g.cur),c2=C(g.mate);
  o+='<text x="'+c1[0]+'" y="'+(c1[1]+4)+'" font-size="11" font-weight="bold" text-anchor="middle" fill="'+(g.wall=='cur'&&!S.cno?'#fff':'#1f2733')+'">'+g.lens[0]+'</text><text x="'+c2[0]+'" y="'+(c2[1]+4)+'" font-size="11" font-weight="bold" text-anchor="middle" fill="'+(g.wall=='mate'&&!S.cno?'#fff':'#1f2733')+'">'+g.lens[1]+'</text>';
  sv.style.display='none';      // (①의 위에서 본 그림은 뺐다 — 스케치업 박스 위 색으로 본다)
  el('legtip').textContent='안 만진 장은 자동으로 채워집니다 · Enter 한 번에 두 장 다 만듭니다';
  var bc='<button class="on">'+legname(true)+' '+g.lens[0]+'</button>',bm='<button onclick="sketchup.change(JSON.stringify({pickleg:1}))">'+legname(false)+' '+g.lens[1]+'</button>';
  el('legs').innerHTML=g.lens[0]>=g.lens[1]?bc+bm:bm+bc;el('legs4').innerHTML=el('legs').innerHTML;}      // 늘 긴 장이 왼쪽 · 짧은 장이 오른쪽 (고른 쪽만 파랗게 바뀐다)
function pl3(k){sketchup.change(JSON.stringify({pickleg3:k}));}
function rt(w){if(w==1)send({rnd_l:S.rnd_l?'0':'1'});else send({rnd_r:S.rnd_r?'0':'1'});}
function hoods(m,im,s){
  var hv=function(v){var c='<rect x="10" y="6" width="92" height="'+(v>=2?0:40)+'" fill="#fbfbf9" stroke="#5d6877"/>',w=v==3?92:62,x=(112-w)/2;
    if(v==1)c+='<rect x="14" y="46" width="84" height="7" fill="#c9ccd2" stroke="#6a6f77"/>';
    if(v>=2)c='<rect x="46" y="6" width="20" height="34" fill="#f4f4f2" stroke="#6a6f77"/><polygon points="'+x+',54 '+(x+w)+',54 66,40 46,40" fill="#f4f4f2" stroke="#6a6f77"/><rect x="'+x+'" y="54" width="'+w+'" height="6" fill="#e3e5e8" stroke="#6a6f77"/>';
    return '<svg width="112" height="66" viewBox="0 0 112 66">'+c+'</svg>';};
  var sub=['후드를 넣지 않음','통 밑에 숨는 후드','연통이 보이는 후드','연통이 보이는 후드'],h='';
  var W=s.want||0,hi=-1;(s.info.mods||[]).forEach(function(q,i){if(q.hood&&hi<0)hi=i;});
  for(var v=0;v<4;v++)h+=card(W==v,hv(v),['없음','하이드 600','침니 600','침니 900'][v],sub[v],'hpick('+v+')',1);
  el('hoodcards').innerHTML=h;
  el('hname').innerHTML=!W?'<span style="font-size:12px;color:#7a8494">후드를 고르면 '+(s.cook?'아래 인덕션 가운데 위에':'가운데 통에')+' 들어갑니다</span>'
    :'<b style="color:#1f64d6">'+HN[W]+'</b>'+(hi>=0?' : '+(hi+1)+'통'+(s.hauto?' · 인덕션 가운데 위에 맞춤':(s.cook?' · 손으로 옮긴 자리 (⑥의 초기화를 누르면 다시 인덕션 위로)':' · 아래에 인덕션이 없어 가운데 통에 넣음 (⑥에서 통을 끌어 옮깁니다)')):(s.cookelse?' <span style="font-size:12px;color:#7a8494">— 인덕션이 있는 옆 장에 들어갑니다 (이 장에는 넣지 않음)</span>':' <span style="font-size:12px;color:#d03a2e">— 넣을 자리가 없습니다</span>'));
  // 초기화한 뒤: 인덕션이 없는 곳은 고른 후드를 가운데 통에 다시 넣는다 (한 번만)
  if(W>0&&!s.cook&&!s.cookelse&&hi<0&&!REPUT&&S.mods.length){REPUT=true;var mid=Math.floor(S.mods.length/2);S.mods[mid].hood=W;S.mods[mid].hx=0;send({hman:1,hk:W});}
  if(hi>=0||!W)REPUT=false;
}
var REPUT=false;
function hpick(v){
  if(v>0&&(S.want||0)==v)v=0;          // 고른 후드를 한 번 더 누르면 뺀다
  S.mods.forEach(function(q){q.hood=0;q.hx=0;});          // 후드는 한 대만 · 자리는 다시 잡는다
  HOPEN=false;REPUT=false;
  if(v==0){send({hw:0,hman:1});return;}
  if(S.cook){send({hw:v,hk:v,hon:1});return;}          // 아래에 인덕션이 있다: 인덕션 가운데 위에 맞춘다
  if(S.cookelse){send({hw:v,hk:v,hman:1});return;}          // 인덕션이 옆 장 아래에 있다: 후드는 그 장에만 들어간다 (이 장에는 넣지 않는다)
  var mid=Math.floor(S.mods.length/2);S.mods[mid].hood=v;send({hw:v,hk:v,hman:1});}          // 인덕션이 없다: 가운데 통에          // 인덕션에 맞춰진 후드의 종류만 바꾸면 자동 맞춤은 그대로 둔다
function setState(s){S=s;if(SEL>=s.mods.length)SEL=s.mods.length-1;if(SEL<0)SEL=0;
  if(OPEN==4){var hq=-1;(s.info.mods||[]).forEach(function(q,i){if(q.hood&&hq<0)hq=i;});if(hq>=0)SEL=hq;}          // ⑤ 후드: 후드가 든 통을 잡아 둔다 (후드 위치 ◀ ▶ 가 그 통을 옮긴다)
  var m=cur();
  el('size').textContent=s.ghost?'예시 크기 — 박스 윗면을 클릭하면 그 자리에 만듭니다':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);
  var im=(s.info.mods||[])[SEL]||{};
  el('hxrow').style.display=im.hood?'flex':'none';el('hx').textContent=s.hauto?'인덕션에 맞춤':!im.hoff?'가운데':(im.hoff<0?'왼쪽으로 ':'오른쪽으로 ')+Math.abs(im.hoff);
  el('cn').textContent=s.nf+'통'+(s.half!='none'?' + 반통':'')+' · 한 통 '+Math.round(s.info.mw)+(s.auto?' (자동)':'');
  cards();hoods(m,im,s);
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});el('notes').innerHTML=n;pic();fold();}
var SENT=false;function mk(){if(SENT)return;SENT=true;sketchup.apply();setTimeout(function(){SENT=false;},1500);}
document.addEventListener('keydown',function(e){if(e.target.tagName=='INPUT')return;if(e.key=='ArrowLeft'){sketchup.step(-1);e.preventDefault();}if(e.key=='ArrowRight'){sketchup.step(1);e.preventDefault();}if(e.key=='Enter'){e.preventDefault();if(!e.repeat)mk();}});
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
          Sketchup.write_default(DICT, 'up_mods', '[]'); Sketchup.write_default(DICT, 'up_n', 0); Sketchup.write_default(DICT, 'up_half', 'none')
          Sketchup.write_default(DICT, 'up_hood_auto', Sketchup.read_default(DICT, 'up_hood_want', 0).to_i > 0 ? 1 : 0)      # 후드를 골라 두었으면 다시 인덕션 위로 (안 골랐으면 후드 없음)
          return
        end
        Sketchup.write_default(DICT, 'up_mods', v['mods'].map { |m| Upper.fix(m) }.to_json.gsub('"', "'")) if v['mods'].is_a?(Array)
        Sketchup.write_default(DICT, 'up_mould', v['mould'].to_s) if MOULDS.key?(v['mould'].to_s)
        Sketchup.write_default(DICT, 'up_half', v['half'].to_s) if HALVES.key?(v['half'].to_s)
        Sketchup.write_default(DICT, 'up_n', [[v['n'].to_i, 1].max, 12].min) if v.key?('n')
        Sketchup.write_default(DICT, 'up_hood_kind', v['hk'].to_i) if (1..3).include?(v['hk'].to_i)          # 마지막에 고른 후드 종류 (인덕션에 자동으로 맞출 때 이 종류로 넣는다)
        Sketchup.write_default(DICT, 'up_hood_want', v['hw'].to_i) if v.key?('hw') && (0..3).include?(v['hw'].to_i)      # ⑤에서 고른 후드 (0 = 없음)
        Sketchup.write_default(DICT, 'up_hood_auto', 1) if v['hon'].to_i == 1       # 후드를 골랐고 아래에 인덕션이 있다: 인덕션 가운데 위에 맞춘다
        Sketchup.write_default(DICT, 'up_hood_auto', 0) if v['hman'].to_i == 1      # 후드를 손으로 켜고 끄거나 옮겼다: 그때부터는 손으로 정한 대로      # 통을 Delete 로 뺐을 때: 남은 통 수로
        %w[ep_l ep_r cno].each { |k| Sketchup.write_default(DICT, "up_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
        Sketchup.write_default(DICT, 'up_handle', v['handle'].to_s) if HANDLES.key?(v['handle'].to_s)      # 여는 방법 (손잡이)
        Sketchup.write_default(DICT, 'up_wall3', v['wall3'].to_s) if %w[mm ss sm ms].include?(v['wall3'].to_s)      # ㄷ자: 두 코너를 어느 장이 갖는가
        Sketchup.write_default(DICT, 'up_wall', v['wall'].to_s) if %w[long short].include?(v['wall'].to_s)      # 코너에서 벽까지 가는 장: long = 긴 장 · short = 짧은 장
        Sketchup.write_default(DICT, 'up_side', v['side'].to_s) if %w[ep sur].include?(v['side'].to_s)      # 양쪽 마감 종류
        Sketchup.write_default(DICT, 'ep_side', v['eps'].to_s) if %w[front back].include?(v['eps'].to_s)      # EP 를 문 뒤에 / 문짝과 맞춤 (모든 가구 공통 설정 — 탭 줄의 버튼과 같은 값)
        %w[l r].each { |k| Sketchup.write_default(DICT, "round_#{k}", v["rnd_#{k}"].to_i) if %w[0 1].include?(v["rnd_#{k}"].to_s) }      # 끝 라운드 (모든 가구 공통 설정 — 탭 줄의 버튼과 같은 값)
        Sketchup.write_default(DICT, 'round_rad', v['rad'].to_i) if DabinFurniture::ROUND_RADS.include?(v['rad'].to_f)
      end

      def self.show(tool)
        close
        Sketchup.write_default(DICT, 'up_n', 0) unless tool.ghost? || (tool.instance_variable_get(:@box) || {})[:edit]      # 새 박스는 가로에 맞춰 자동으로 채운다 (만들어 둔 상부장을 고칠 때는 그때 통 수 그대로)
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구', preferences_key: 'DabinFurnitureUpper2', width: 730, height: 760, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('change') do |_ctx, json|
          keep = nil
          if json.to_s.include?('"reset"') && !tool.ghost?           # 초기화: 넣어 둔 후드는 지우지 않는다 (통 수 · 반통 · 선반만 처음으로)
            begin
              r0 = tool.result
              unless r0[:error]
                hs = r0[:info][:mods].select { |q| q[:hood] }.map { |q| [(q[:x][0] + q[:x][1]) / 2.0, (q[:chim] || 1).to_i] }
                keep = [hs, Sketchup.read_default(DICT, 'up_hood_auto', 1).to_i] unless hs.empty? || (tool.respond_to?(:cook_x) && tool.cook_x)      # 아래에 인덕션이 있으면 초기화 때 다시 인덕션 위로 간다 (자리를 지킬 필요가 없다)
              end
            rescue StandardError
              keep = nil
            end
          end
          store(json)
          if keep
            begin
              Sketchup.write_default(DICT, 'up_hood_auto', keep[1])
              r1 = tool.result
              if !r1[:error] && r1[:info][:mods].none? { |q| q[:hood] }      # (인덕션 위에 자동으로 다시 들어갔으면 그대로 둔다)
                ms = r1[:info][:mods]
                mods = ms.map { Upper.fix({}) }
                keep[0].each do |cx, kind|
                  k = (0...ms.size).min_by { |i| ((ms[i][:x][0] + ms[i][:x][1]) / 2.0 - cx).abs }
                  mods[k] = mods[k].merge('hood' => kind) if k
                end
                Sketchup.write_default(DICT, 'up_mods', mods.to_json.gsub('"', "'"))
                Sketchup.write_default(DICT, 'up_hood_auto', 0)
              end
            rescue StandardError => e
              DabinFurniture.log("초기화 후드 지키기 오류: #{e.class}: #{e.message}")
            end
          end
          tool.stage(json) if tool.respond_to?(:stage)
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
