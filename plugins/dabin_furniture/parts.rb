# encoding: UTF-8
# 다빈 가구 - 부재 계산 (스케치업 없이도 돌아가는 순수 계산)
#   좌표(mm): x = 앞에서 봤을 때 왼쪽 → 오른쪽, d = 벽에서 방 쪽으로 나온 거리, z = 아래 → 위
#   돌려주는 것: [[이름, 종류, x0, x1, d0, d1, z0, z1, 덧붙임], ...]
#   종류: :body 통 / :back 뒷판 / :shelf 선반 / :door 문 / :ep 옆판(EP) / :mould 몰딩 / :filler 목대 / :hood 후드 몸체 / :hood_dark 후드의 어두운 부분 / :hood_light 조명·버튼
#   덧붙임: 지금은 쓰지 않는다 (빈 해시)
module DabinFurniture
  module Parts
    BUMP = 2.0        # 통 앞과 문 사이 (문 완충 간격)
    BACK = 9.0        # 뒷판 두께
    INSET = 20.0      # 선반이 통 앞에서 들어간 깊이
    OVER = 10.0       # 속몰딩일 때 문 윗부분이 속몰딩을 덮는 높이

    # 방금 계산한 후드 자리 정보: { n: 후드 칸을 뺀 문 짝수, k: 후드 왼쪽의 문 짝수 }
    def self.meta
      @meta || { n: 0, k: nil }
    end

    def self.doors_auto(width)
      [(width / 450.0).round, 1].max
    end

    # 하이드 후드 = 상부장 밑에 매립하는 빌트인 후드. 하츠 IB60S 규격을 기준으로 한다:
    #   폭 598 × 깊이 285 × 높이 145, 알루미늄 필터 한 장(499 × 187), 밑면 앞쪽에 2단 스위치와 LED 램프, 배기구 Ø100
    HOOD_H = 145.0
    HOOD_D = 285.0

    #   m0·m1 = 후드가 차지하는 좌우 범위, dc = 통 깊이(통 앞면), top = 통 윗판 아랫면
    def self.hide_hood(out, m0, m1, dc, top, t)
      # 후드 폭은 규격(598 또는 898)을 넘지 않는다. 칸이 더 넓으면 가운데에 놓고 남는 자리는 밑판으로 막는다
      hwid = m1 - m0 > 750.0 ? 898.0 : 598.0
      hwid = [hwid, m1 - m0 - 2.0].min
      cx = (m0 + m1) / 2.0
      x0 = cx - hwid / 2.0; x1 = cx + hwid / 2.0; w = x1 - x0
      d1 = dc; d0 = [dc - HOOD_D, BACK + 2.0].max
      # 후드가 덮지 못하는 나머지 밑면은 통 밑판으로 막는다 (후드 뒤쪽, 그리고 옆에 남는 자리)
      out << ['통 밑판(후드 뒤)', :body, m0, m1, 0.0, d0, 0.0, t, {}] if d0 > 1.0
      out << ['통 밑판(후드 왼쪽)', :body, m0, x0, d0, dc, 0.0, t, {}] if x0 - m0 > 1.5
      out << ['통 밑판(후드 오른쪽)', :body, x1, m1, d0, dc, 0.0, t, {}] if m1 - x1 > 1.5
      # 본체(스테인리스 상자)와 밑판. 밑판은 상부장 밑면과 같은 높이
      out << ['후드 본체', :hood, x0, x1, d0, d1, 3.0, HOOD_H, {}]
      out << ['후드 밑판', :hood, x0, x1, d0, d1, 0.0, 3.0, {}]
      # 필터(어두운 망): 600은 한 장(499 × 187), 900은 두 장. 뒤쪽으로 치우쳐 있고 앞쪽에 조작부가 있다
      fd0 = d0 + 28.0; fd1 = [fd0 + 187.0, d1 - 62.0].min
      if w < 700.0
        fs = [[cx - 249.5, cx + 249.5]]
      else
        fw = (w - 90.0) / 2.0
        fs = [[x0 + 30.0, x0 + 30.0 + fw], [x1 - 30.0 - fw, x1 - 30.0]]
      end
      fs.each_with_index do |(f0, f1), k|
        out << ["후드 필터 테 #{k + 1}", :hood, f0 - 5.0, f1 + 5.0, fd0 - 5.0, fd1 + 5.0, -1.0, 0.0, {}]
        out << ["후드 필터 #{k + 1}", :hood_dark, f0, f1, fd0, fd1, -2.0, -1.0, {}]
        out << ["후드 필터 손잡이 #{k + 1}", :hood, (f0 + f1) / 2.0 - 26.0, (f0 + f1) / 2.0 + 26.0, fd1 - 22.0, fd1 - 12.0, -5.0, -2.0, {}]
      end
      # 밑면 앞쪽: LED 램프(왼쪽)와 2단 로커 스위치(오른쪽)
      out << ['후드 LED 램프', :hood_light, x0 + 50.0, x0 + 190.0, d1 - 42.0, d1 - 16.0, -1.5, 0.0, {}]
      out << ['후드 스위치 판', :hood_dark, x1 - 122.0, x1 - 40.0, d1 - 44.0, d1 - 14.0, -1.5, 0.0, {}]
      [x1 - 114.0, x1 - 76.0].each_with_index do |sx, k|
        out << ["후드 스위치 #{k + 1}", :hood_light, sx, sx + 28.0, d1 - 38.0, d1 - 20.0, -4.0, -1.5, {}]
      end
      # 배기구 Ø100: 본체 위 가운데에서 통 윗판까지
      out << ['후드 배기구 목', :hood_dark, cx - 56.0, cx + 56.0, d0 + 60.0, d0 + 172.0, HOOD_H, HOOD_H + 20.0, {}]
      out << ['후드 덕트', :hood, cx - 50.0, cx + 50.0, d0 + 66.0, d0 + 166.0, HOOD_H + 20.0, top, {}] if top > HOOD_H + 30.0
    end

    # o = 설정(해시), w = 전체 가로
    def self.upper(o, w)
      h = o[:h]; dd = o[:d]; t = o[:t]; dt = o[:door_t]; g = o[:gap]
      ep = o[:ep_mode]                       # 'show' = EP가 보임 / 'cover' = 문이 EP를 덮음 / 'none'
      ep_l = ep != 'none' && o[:ep_l]; ep_r = ep != 'none' && o[:ep_r]
      et = o[:ep_t]
      mould = o[:mould]                      # 'none' / 'in' 속몰딩 / 'surround' 서라운딩
      mh = mould == 'none' ? 0.0 : o[:mh]
      fl = o[:fl]; fr = o[:fr]
      drop = o[:drop]
      # 서라운딩은 좌우에도 문 앞면과 같은 면의 띠가 돈다. EP가 없는 쪽은 목대를 몰딩 높이만큼은 두른다
      if mould == 'surround'
        fl = [fl, mh].max unless ep_l
        fr = [fr, mh].max unless ep_r
      end
      dc = dd - dt - BUMP                    # 통 깊이
      hc = h - mh                            # 통 높이
      cx0 = fl + (ep_l ? et : 0.0)
      cx1 = w - fr - (ep_r ? et : 0.0)
      out = []
      return out if cx1 - cx0 < 2 * t + 50.0 || hc < 2 * t + 50.0 || dc < 100.0
      # 목대: 문 앞면과 같은 면. 문을 아래로 내렸으면 목대도 그 끝까지 내려온다
      out << ['목대(왼쪽)', :filler, 0.0, fl, dd - dt, dd, -drop, h, {}] if fl > 0
      out << ['목대(오른쪽)', :filler, w - fr, w, dd - dt, dd, -drop, h, {}] if fr > 0
      # EP: 보이면 문 앞면까지 나오고 전체 높이(문 내림 끝까지), 문이 덮으면 통 깊이까지만
      show = ep == 'show'
      ep_d = show ? dd : dc
      ep_z0 = -drop                          # 문을 내리면 EP도 그 끝까지 같이 내려온다 (보이든 문이 덮든)
      ep_z1 = show ? h : hc
      out << ['EP(왼쪽)', :ep, fl, fl + et, 0.0, ep_d, ep_z0, ep_z1, {}] if ep_l
      out << ['EP(오른쪽)', :ep, w - fr - et, w - fr, 0.0, ep_d, ep_z0, ep_z1, {}] if ep_r
      # 문 자리: EP가 보이면 EP 사이, 문이 EP를 덮으면 EP 바깥 끝까지
      dx0 = show ? cx0 : fl
      dx1 = show ? cx1 : w - fr
      il = (show && ep_l) || fl > 0 ? g : 0.0       # 옆에 EP·목대가 있으면 그 사이에 틈
      ir = (show && ep_r) || fr > 0 ? g : 0.0
      dz0 = -drop
      dz1 = case mould
            when 'in' then hc + [OVER, mh - 5.0].min   # 문 윗부분이 속몰딩을 살짝 덮는다
            when 'surround' then hc - g
            else hc
            end
      # 후드 자리: 하이드 후드는 상부장 한 칸(폭 600 또는 900)을 차지한다. 그 칸은 밑판이 없고 속에 후드 본체가 들어간다
      hood = o[:hood].to_s == 'hide'
      hw = o[:hood_w].to_f >= 800.0 ? 900.0 : 600.0
      segs = []                                   # [시작, 끝, :doors 또는 :hood]
      counts = {}
      @meta = { n: 0, k: nil }
      if hood && dx1 - dx0 >= hw
        # 후드 칸의 문(두 짝)이 기준이고, 나머지 문은 남은 폭을 모두 같은 폭으로 나눈다.
        # 후드는 그 문들 사이를 문 한 짝씩 건너뛰며 옮겨진다: k = 후드 왼쪽에 오는 문 짝수
        free_w = dx1 - dx0 - hw
        n = if free_w < 150.0
              0
            else
              o[:doors].to_i > 0 ? o[:doors].to_i : doors_auto(free_w)
            end
        k = o[:hood_k].nil? || o[:hood_k].to_i < 0 ? n / 2 : [o[:hood_k].to_i, n].min
        hx0 = n.zero? ? dx0 : dx0 + free_w * k / n
        sa = [dx0, hx0, :doors]; sh = [hx0, hx0 + hw, :hood]; sb = [hx0 + hw, dx1, :doors]
        if k > 0
          segs << sa
          counts[sa] = k
        end
        segs << sh
        counts[sh] = 2                             # 후드 앞의 문은 600이든 900이든 두 짝으로 나눈다
        if n - k > 0
          segs << sb
          counts[sb] = n - k
        end
        @meta = { n: n, k: k }
      else
        hood = false
        one = [dx0, dx1, :doors]
        segs << one
        counts[one] = o[:doors].to_i > 0 ? o[:doors].to_i : doors_auto(dx1 - dx0)
      end
      # 문 자리와 칸: 구간 안에서는 문 두 짝마다 한 칸, 후드 구간은 통째로 한 칸
      doors = []          # [x0, x1]
      bay_defs = []       # [[문 번호...], 후드 칸인가]
      segs.each_with_index do |q, k|
        a = q[0] + (k.zero? ? il : g / 2.0)
        b = q[1] - (k == segs.size - 1 ? ir : g / 2.0)
        c = counts[q]
        w1 = (b - a - g * (c - 1)) / c
        ids = (0...c).map { |i| doors << [a + (w1 + g) * i, a + (w1 + g) * i + w1]; doors.size - 1 }
        if q[2] == :hood
          bay_defs << [ids, true]
        else
          ids.each_slice(2) { |pair| bay_defs << [pair, false] }
        end
      end
      dn = doors.size
      # 칸막이: 칸과 칸 사이, 문 틈 바로 뒤. 후드 칸 옆의 칸막이는 밑판이 없으므로 바닥까지 내려온다
      mids = (0...bay_defs.size - 1).map { |k| (doors[bay_defs[k][0].last][1] + doors[bay_defs[k + 1][0].first][0]) / 2.0 }
      bays = []           # [안쪽 왼쪽 면, 안쪽 오른쪽 면, [문 번호...], 후드 칸인가]
      bay_defs.each_with_index do |(ids, is_hood), k|
        b0 = k.zero? ? cx0 + t : mids[k - 1] + t / 2.0
        b1 = k == bay_defs.size - 1 ? cx1 - t : mids[k] - t / 2.0
        bays << [b0, b1, ids, is_hood]
      end
      mids.each_with_index do |m, k|
        by_hood = bay_defs[k][1] || bay_defs[k + 1][1]
        # 후드 옆 칸막이는 후드 본체(폭이 칸 전체) 위에 얹힌다
        out << ["칸막이 #{k + 1}", :body, m - t / 2.0, m + t / 2.0, BACK, dc, by_hood ? HOOD_H : t, hc - t, {}]
      end
      # 통
      out << ['통 옆판(왼쪽)', :body, cx0, cx0 + t, 0.0, dc, 0.0, hc, {}]
      out << ['통 옆판(오른쪽)', :body, cx1 - t, cx1, 0.0, dc, 0.0, hc, {}]
      out << ['통 윗판', :body, cx0 + t, cx1 - t, 0.0, dc, hc - t, hc, {}]
      out << ['뒷판', :back, cx0 + t, cx1 - t, 0.0, BACK, t, hc - t, {}]
      # 밑판: 후드 칸에는 없다. 이웃한 칸끼리는 칸막이 밑으로 이어진다
      run = nil
      bays.each_with_index do |(b0, b1, _, is_hood), k|
        if is_hood
          out << ["통 밑판 #{out.size}", :body, run[0], run[1], 0.0, dc, 0.0, t, {}] if run
          run = nil
        else
          # 후드 옆에서는 밑판이 칸막이 가운데(후드가 시작되는 곳)까지 간다
          lo = k > 0 && bays[k - 1][3] ? mids[k - 1] : b0
          hi = k < bays.size - 1 && bays[k + 1][3] ? mids[k] : b1
          run ||= [lo, hi]
          run[1] = hi
        end
        out << ["통 밑판 #{out.size}", :body, run[0], run[1], 0.0, dc, 0.0, t, {}] if run && k == bays.size - 1
      end
      n = o[:shelves].to_i
      bays.each_with_index do |(b0, b1, _, is_hood), bi|
        next if is_hood
        n.times do |i|
          z = t + (hc - 2 * t) * (i + 1) / (n + 1.0) - t / 2.0
          out << ["선반 #{bi + 1}-#{i + 1}", :shelf, b0, b1, BACK, dc - INSET, z, z + t, {}]
        end
      end
      # 문 (경첩은 그리지 않는다)
      bays.each do |b0, b1, ids, is_hood|
        ids.each { |di| x0, x1 = doors[di]; out << ["문 #{di + 1}", :door, x0, x1, dd - dt, dd, dz0, dz1, {}] }
        next unless is_hood
        k = bays.index { |q| q[2] == ids }
        m0 = k.zero? ? b0 : mids[k - 1]              # 후드는 칸막이 가운데에서 가운데까지 (폭 600·900 그대로)
        m1 = k == bays.size - 1 ? b1 : mids[k]
        hide_hood(out, m0, m1, dc, hc - t, t)
      end
      # 몰딩: 속몰딩은 문 안쪽 선(문 뒷면)에 딱 붙는다
      if mould == 'in'
        out << ['속몰딩', :mould, dx0, dx1, dd - dt - dt, dd - dt, hc, h, {}]
      elsif mould == 'surround'
        out << ['서라운딩 몰딩(위)', :mould, dx0, dx1, dd - dt, dd, hc, h, {}]
      end
      out
    end
  end
end
