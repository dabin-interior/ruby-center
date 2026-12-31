# encoding: UTF-8
# 가구 · 하부장 단계 화면 (상부장처럼 순서대로): ① 자리·코너 → ② 상판 두께 → ③ 양쪽 마감 → ④ 걸레받이 → ⑤ 손잡이 → ⑥ 자리 잡기(싱크볼·기기) → ⑦ 문(자동) · 만들기
#   박스 윗면 모양(일자 · ㄱ자 · ㄷ자)과 벽을 읽어 장을 알아서 나누고, 만들기는 도안(plan.rb)의 만들기를 그대로 쓴다.
#   (단이 진 모양 등 여기서 못 읽는 모양과 아일랜드는 예전 도안 화면으로 열린다)
require 'json'

module DabinFurniture
  module LStep
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    VER = '2026-12-31z2'.freeze unless defined?(VER)
    remove_const(:TOPS) if const_defined?(:TOPS)
    TOPS = [12.0, 20.0, 30.0, 40.0].freeze
    remove_const(:ITEMS) if const_defined?(:ITEMS)
    ITEMS = { 'sink' => '싱크볼', 'cook' => '인덕션', 'dish' => '식세기', 'robo' => '로청장', 'mang' => '망장', 'rice' => '밥솥장', 'drawer' => '서랍장' }.freeze
    remove_const(:OPP) if const_defined?(:OPP)
    OPP = { 'n' => 's', 's' => 'n', 'e' => 'w', 'w' => 'e' }.freeze
    # 코너 쪽 끝에서 첫 칸까지 (휠라 18 − 상판이 문 앞으로 내민 길이)
    def self.co; 18.0 - DabinFurniture::Lower::OVER; end
    STEP = 50.0 unless defined?(STEP)      # 자리 잡기에서 움직이는 단위
    MINW = 250.0 unless defined?(MINW)     # 남는 자리의 가장 좁은 폭 (이보다 좁게 남으면 옆에 붙인다)

    def self.memo; @memo ||= {}; end

    # ---------------------------------------------------------------
    # 모양 읽기: 위에서 본 테두리 → 일자(:one) · ㄱ자(:ell) · ㄷ자(:u). 못 읽으면 nil
    #   좌표: x 오른쪽 · y 앞쪽(화면 아래). legs = 장 [{x0,y0,x1,y1,front}] · corners = [{a:, b:, sq:}] (a·b = 만나는 두 장)
    # ---------------------------------------------------------------
    def self.clean(poly)
      p = poly.map { |q| [q[0].to_f, q[1].to_f] }
      p = p.each_with_index.reject { |q, i| (q[0] - p[i - 1][0]).abs < 0.5 && (q[1] - p[i - 1][1]).abs < 0.5 }.map(&:first)
      loop do
        n = p.size
        break if n < 4
        k = (0...n).find do |i|
          a = p[i - 1]; b = p[i]; c = p[(i + 1) % n]
          ((a[0] - b[0]).abs < 0.5 && (b[0] - c[0]).abs < 0.5) || ((a[1] - b[1]).abs < 0.5 && (b[1] - c[1]).abs < 0.5)
        end
        break unless k
        p.delete_at(k)
      end
      p
    end

    def self.shape(poly)
      return nil unless poly.is_a?(Array) && poly.size >= 4
      p = clean(poly)
      n = p.size
      return nil unless [4, 6, 8].include?(n)
      n.times { |i| a = p[i]; b = p[(i + 1) % n]; return nil unless (a[0] - b[0]).abs < 0.5 || (a[1] - b[1]).abs < 0.5 }
      bx0, bx1 = p.map(&:first).minmax; by0, by1 = p.map(&:last).minmax
      near = lambda { |q, c| (q[0] - c[0]).abs < 1.0 && (q[1] - c[1]).abs < 1.0 }
      has = [[bx0, by0], [bx1, by0], [bx1, by1], [bx0, by1]].map { |c| p.any? { |q| near.call(q, c) } }      # 왼쪽 뒤 · 오른쪽 뒤 · 오른쪽 앞 · 왼쪽 앞
      inner = p.select { |q| q[0] > bx0 + 1.0 && q[0] < bx1 - 1.0 && q[1] > by0 + 1.0 && q[1] < by1 - 1.0 }
      rect = lambda { |x0, y0, x1, y1, f| { x0: x0, y0: y0, x1: x1, y1: y1, front: f } }
      cut = lambda { |a, b| { x0: [a[:x0], b[:x0]].max, y0: [a[:y0], b[:y0]].max, x1: [a[:x1], b[:x1]].min, y1: [a[:y1], b[:y1]].min } }
      if n == 4
        return nil unless has.all?
        return { kind: :one, legs: [rect.call(bx0, by0, bx1, by1, '')], corners: [], box: [bx0, by0, bx1, by1] }
      elsif n == 6
        return nil unless has.count(true) == 3 && inner.size == 1
        r = inner[0]; miss = has.index(false)
        h = [2, 3].include?(miss) ? rect.call(bx0, by0, bx1, r[1], 's') : rect.call(bx0, r[1], bx1, by1, 'n')
        v = [1, 2].include?(miss) ? rect.call(bx0, by0, r[0], by1, 'e') : rect.call(r[0], by0, bx1, by1, 'w')
        return { kind: :ell, legs: [h, v], corners: [{ a: 0, b: 1, sq: cut.call(h, v) }], box: [bx0, by0, bx1, by1] }
      else
        unless has.all? && inner.size == 2          # 두 다리 길이가 다른 ㄷ자 (한쪽 끝 모서리가 비어 있다): 홈이 열린 쪽을 돌려 가며 맞춰 본다
          return shape_u2(p, [bx0, by0, bx1, by1])
        end
        r1, r2 = inner
        if (r1[1] - r2[1]).abs < 0.5                 # 홈이 앞이나 뒤로 열려 있다 (가운데 장이 가로)
          nx0, nx1 = [r1[0], r2[0]].minmax
          south = p.any? { |q| near.call(q, [nx0, by1]) }; north = p.any? { |q| near.call(q, [nx0, by0]) }
          return nil unless south ^ north
          m = south ? rect.call(bx0, by0, bx1, r1[1], 's') : rect.call(bx0, r1[1], bx1, by1, 'n')
          l = rect.call(bx0, by0, nx0, by1, 'e'); rr = rect.call(nx1, by0, bx1, by1, 'w')
        elsif (r1[0] - r2[0]).abs < 0.5              # 홈이 옆으로 열려 있다 (가운데 장이 세로)
          ny0, ny1 = [r1[1], r2[1]].minmax
          east = p.any? { |q| near.call(q, [bx1, ny0]) }; west = p.any? { |q| near.call(q, [bx0, ny0]) }
          return nil unless east ^ west
          m = east ? rect.call(bx0, by0, r1[0], by1, 'e') : rect.call(r1[0], by0, bx1, by1, 'w')
          l = rect.call(bx0, by0, bx1, ny0, 's'); rr = rect.call(bx0, ny1, bx1, by1, 'n')
        else
          return nil
        end
        return { kind: :u, legs: [l, m, rr], corners: [{ a: 1, b: 0, sq: cut.call(m, l) }, { a: 1, b: 2, sq: cut.call(m, rr) }], box: [bx0, by0, bx1, by1] }
      end
    rescue StandardError
      nil
    end

    # 두 다리 길이가 다른 ㄷ자. 가운데 장이 놓인 변(뒤 n · 앞 s · 왼쪽 w · 오른쪽 e)을 하나씩 가정해, 꼭짓점 8개가 그 모양과 꼭 맞는지 본다
    #   기준 모양(가운데 장이 위쪽 변 y = 0 ~ t, 다리 둘이 아래로): (0,0)(W,0)(W,yr)(nx1,yr)(nx1,t)(nx0,t)(nx0,yl)(0,yl)
    def self.shape_u2(p, bb)
      bx0, by0, bx1, by1 = bb
      rect = lambda { |x0, y0, x1, y1, f| { x0: x0, y0: y0, x1: x1, y1: y1, front: f } }
      cut = lambda { |a, b| { x0: [a[:x0], b[:x0]].max, y0: [a[:y0], b[:y0]].max, x1: [a[:x1], b[:x1]].min, y1: [a[:y1], b[:y1]].min } }
      %w[n s w e].each do |bar|
        # 기준 좌표로 옮긴다: 가운데 장이 y = 0 쪽에 오게 (u = 가운데 장을 따라 · v = 다리 쪽으로)
        to = case bar
             when 'n' then lambda { |q| [q[0] - bx0, q[1] - by0] }
             when 's' then lambda { |q| [q[0] - bx0, by1 - q[1]] }
             when 'w' then lambda { |q| [q[1] - by0, q[0] - bx0] }
             else lambda { |q| [q[1] - by0, bx1 - q[0]] }
             end
        c = p.map { |q| to.call(q) }
        w = c.map(&:first).max; hh = c.map(&:last).max
        eq = lambda { |a, b| (a - b).abs < 1.0 }
        on = lambda { |u, v| c.any? { |q| eq.call(q[0], u) && eq.call(q[1], v) } }
        next unless on.call(0.0, 0.0) && on.call(w, 0.0)
        yl = c.select { |q| eq.call(q[0], 0.0) }.map(&:last).max
        yr = c.select { |q| eq.call(q[0], w) }.map(&:last).max
        mid = c.select { |q| q[0] > 1.0 && q[0] < w - 1.0 }
        next unless mid.size == 4
        us = mid.map(&:first).uniq { |u| u.round }.sort
        next unless us.size == 2
        nx0, nx1 = us
        t = mid.map(&:last).min
        next unless t > 1.0 && yl > t + 1.0 && yr > t + 1.0 && eq.call([yl, yr].max, hh)
        next unless on.call(nx0, t) && on.call(nx1, t) && on.call(nx0, yl) && on.call(nx1, yr)
        # 원래 좌표로 되돌린 네모 셋 (가운데 장 m · 다리 l(u 가 작은 쪽) · rr)
        back = case bar
               when 'n' then lambda { |u0, v0, u1, v1| [bx0 + u0, by0 + v0, bx0 + u1, by0 + v1] }
               when 's' then lambda { |u0, v0, u1, v1| [bx0 + u0, by1 - v1, bx0 + u1, by1 - v0] }
               when 'w' then lambda { |u0, v0, u1, v1| [bx0 + v0, by0 + u0, bx0 + v1, by0 + u1] }
               else lambda { |u0, v0, u1, v1| [bx1 - v1, by0 + u0, bx1 - v0, by0 + u1] }
               end
        fm, fl, fr = { 'n' => %w[s e w], 's' => %w[n e w], 'w' => %w[e s n], 'e' => %w[w s n] }[bar]
        m = rect.call(*back.call(0.0, 0.0, w, t), fm)
        l = rect.call(*back.call(0.0, 0.0, nx0, yl), fl)
        rr = rect.call(*back.call(nx1, 0.0, w, yr), fr)
        return { kind: :u, legs: [l, m, rr], corners: [{ a: 1, b: 0, sq: cut.call(m, l) }, { a: 1, b: 2, sq: cut.call(m, rr) }], box: [bx0, by0, bx1, by1] }
      end
      nil
    rescue StandardError
      nil
    end

    def self.hz?(q); %w[n s].include?(q[:front]); end

    # 네모 q 의 한 변이 테두리의 벽 변(want = true) 또는 열린 변(want = false) 위에 놓인 비율 (0~1). 안쪽에 있는 변은 0
    def self.frac(q, side, poly, walls, want)
      g = { 'n' => [q[:x0], q[:y0], q[:x1], q[:y0]], 's' => [q[:x0], q[:y1], q[:x1], q[:y1]], 'w' => [q[:x0], q[:y0], q[:x0], q[:y1]], 'e' => [q[:x1], q[:y0], q[:x1], q[:y1]] }[side]
      hz = (g[1] - g[3]).abs < 0.5
      len = hz ? g[2] - g[0] : g[3] - g[1]
      return 0.0 if len < 1.0
      sum = 0.0
      n = poly.size
      n.times do |i|
        a = poly[i]; b = poly[(i + 1) % n]
        next if ((a[1] - b[1]).abs < 0.5) != hz || (walls[i] ? true : false) != want
        if hz
          next unless (a[1] - g[1]).abs < 0.5
          lo = [[a[0], b[0]].min, g[0]].max; hi = [[a[0], b[0]].max, g[2]].min
        else
          next unless (a[0] - g[0]).abs < 0.5
          lo = [[a[1], b[1]].min, g[1]].max; hi = [[a[1], b[1]].max, g[3]].min
        end
        sum += hi - lo if hi - lo > 0.5
      end
      sum / len
    end

    # 장 이름: 설정창 그림에 보이는 방향대로 (rot = 화면 방향으로 돌리는 값 [a, b, c, d] — 그림 x = a·x + b·y, 그림 y = c·x + d·y)
    def self.leg_names(sh, rot = nil)
      rot ||= [1, 0, 0, 1]
      swap = rot[0].zero?
      wide = lambda { |q| hz?(q) != swap }
      cen = lambda { |q| x = (q[:x0] + q[:x1]) / 2.0; y = (q[:y0] + q[:y1]) / 2.0; [rot[0] * x + rot[1] * y, rot[2] * x + rot[3] * y] }
      case sh[:kind]
      when :one then ['일자 장']
      when :ell then sh[:legs].map { |q| wide.call(q) ? '가로 쪽 장' : '세로 쪽 장' }
      else
        a = sh[:legs][0]; b = sh[:legs][2]
        if wide.call(a)
          first = cen.call(a)[1] <= cen.call(b)[1]
          [first ? '위쪽 장' : '아래쪽 장', '가운데 장', first ? '아래쪽 장' : '위쪽 장']
        else
          first = cen.call(a)[0] <= cen.call(b)[0]
          [first ? '왼쪽 장' : '오른쪽 장', '가운데 장', first ? '오른쪽 장' : '왼쪽 장']
        end
      end
    end

    # ---------------------------------------------------------------
    # 장 나누기: 모양 · 벽 · 고른 코너 방식 → 장마다의 자리(zone) · 쓸 수 있는 범위 · 코너 정보
    #   env = { fin: 'epb'|'epf'|'none', rl:, rr:, rad: } (양쪽 마감 · 끝 라운드)
    # ---------------------------------------------------------------
    def self.layout(sh, poly, walls, ls, env)
      full = sh[:legs]
      legs = full.map(&:dup)
      names = leg_names(sh, env[:rot])
      if sh[:kind] == :one                       # 일자: 벽이 아닌 긴 쪽이 문 쪽
        q = legs[0]
        if q[:x1] - q[:x0] >= q[:y1] - q[:y0]
          q[:front] = frac(q, 's', poly, walls, true) >= 0.5 && frac(q, 'n', poly, walls, true) < 0.5 ? 'n' : 's'
        else
          q[:front] = frac(q, 'e', poly, walls, true) >= 0.5 && frac(q, 'w', poly, walls, true) < 0.5 ? 'w' : 'e'
        end
      end
      ends = legs.map { { lo: nil, hi: nil } }
      extras = []; seat = {}; cz = {}; cuse = {}
      corners = []
      which = lambda { |i, sq| h = hz?(full[i]); (h ? (sq[:x0] - full[i][:x0]).abs : (sq[:y0] - full[i][:y0]).abs) < 1.0 ? :lo : :hi }
      trim = lambda do |i, sq|
        q = legs[i]; e = which.call(i, sq)
        if hz?(q) then e == :lo ? (q[:x0] = sq[:x1]) : (q[:x1] = sq[:x0])
        else e == :lo ? (q[:y0] = sq[:y1]) : (q[:y1] = sq[:y0])
        end
      end
      ch = ls['ch'].is_a?(Hash) ? ls['ch'] : {}
      sh[:corners].each_with_index do |c, k|
        sq = c[:sq]
        wa = frac(sq, OPP[full[c[:a]][:front]], poly, walls, true) >= 0.5      # a 장의 등(코너 자리)이 벽인가
        wb = frac(sq, OPP[full[c[:b]][:front]], poly, walls, true) >= 0.5
        ov = (ls['cw'].is_a?(Hash) ? ls['cw'][k.to_s] : nil).to_s      # 구석 벽을 직접 고른 경우 (읽힌 것과 다를 때): two = 양쪽 다 벽 · one = 한쪽만 벽
        sensed = wa && wb ? 'two' : 'one'
        wa = wb = true if ov == 'two'
        (wa = wb = false) if ov == 'one' && wa && wb
        la = hz?(full[c[:a]]) ? full[c[:a]][:x1] - full[c[:a]][:x0] : full[c[:a]][:y1] - full[c[:a]][:y0]
        lb = hz?(full[c[:b]]) ? full[c[:b]][:x1] - full[c[:b]][:x0] : full[c[:b]][:y1] - full[c[:b]][:y0]
        cx = (sq[:x0] + sq[:x1]) / 2.0; cy = (sq[:y0] + sq[:y1]) / 2.0
        if !(wa && wb)                            # 한쪽만 벽(또는 벽이 없음): 벽 쪽 장(w) + 뒤가 트인 장(p). 구석(멍장)은 뒤가 트인 장에 붙는다
          if wa ^ wb then pi = wa ? c[:b] : c[:a]
          else                                    # 둘 다 뒤가 트여 있다: 고른 장, 안 골랐으면 긴 장을 뒤가 트인 장으로 본다
            pl = (ls['pl'].is_a?(Hash) ? ls['pl'][k.to_s] : nil).to_s
            pi = pl == 'a' ? c[:a] : (pl == 'b' ? c[:b] : (la >= lb ? c[:a] : c[:b]))
          end
          wi = pi == c[:a] ? c[:b] : c[:a]
          cur = %w[rear seat block front].include?(ch[k.to_s].to_s) ? ch[k.to_s].to_s : 'rear'
          trim.call(wi, sq); ends[wi][which.call(wi, sq)] = [:butt]
          bw = hz?(full[pi]) ? sq[:x1] - sq[:x0] : sq[:y1] - sq[:y0]
          if cur == 'rear' || cur == 'seat'       # 멍장을 뒤(거실 쪽)에서 여는 문장으로 (식탁으로 쓸 때도 멍장은 뒤에서 연다)
            trim.call(pi, sq); ends[pi][which.call(pi, sq)] = [:cz]
            cz[pi] = true
            seat[pi] = true if cur == 'seat'
            extras << { x0: sq[:x0], y0: sq[:y0], x1: sq[:x1], y1: sq[:y1], kind: 'cab', front: OPP[full[pi][:front]], panels: [], cpiece: true }
          else
            ends[pi][which.call(pi, sq)] = [:blind, bw]
            cuse[pi] = true if cur == 'front'        # 코너장(앞에서 쓰기): 멍장 속을 옆 칸과 튼다
          end
          corners << { id: k, sensed: sensed, type: 'one', cur: cur, p: pi, w: wi, sq: sq, cx: cx, cy: cy, pn: names[pi], wn: names[wi], free: !(wa ^ wb), pa: pi == c[:a] }
        else                                      # 양쪽 다 벽: 어느 장이 구석까지 갈지
          cur = %w[short use].include?(ch[k.to_s].to_s) ? ch[k.to_s].to_s : 'long'
          li = la >= lb ? c[:a] : c[:b]; si = li == c[:a] ? c[:b] : c[:a]
          ri = cur == 'short' ? si : li; oi = ri == c[:a] ? c[:b] : c[:a]
          # 코너 활용 = ㄱ자 코너장: 두 장의 구석 옆 통(문 한 짝씩)이 한 통으로 이어지고, 문 두 짝이 안쪽 모서리에서 만난다 (끝에 :g 표시)
          trim.call(oi, sq); ends[oi][which.call(oi, sq)] = cur == 'use' ? [:butt, nil, :g] : [:butt]
          bw = hz?(full[ri]) ? sq[:x1] - sq[:x0] : sq[:y1] - sq[:y0]
          ends[ri][which.call(ri, sq)] = cur == 'use' ? [:blind, bw, :g] : [:blind, bw]
          corners << { id: k, sensed: sensed, type: 'two', cur: cur, reach: ri, other: oi, rend: which.call(ri, sq), oend: which.call(oi, sq), sq: sq, cx: cx, cy: cy, ln: names[li], sn: names[si] }
        end
      end
      info = legs.each_with_index.map do |q, i|
        h = hz?(q); rev = %w[n e].include?(q[:front])
        lo = h ? q[:x0] : q[:y0]; hi = h ? q[:x1] : q[:y1]
        sides = h ? %w[w e] : %w[n s]
        eps = [false, false]; sopen = [false, false]
        offs = [:lo, :hi].each_with_index.map do |e, j|
          t = ends[i][e]
          if t.nil?
            left = rev ? j == 1 : j.zero?          # 문 쪽에서 볼 때 왼쪽 끝인가
            opn = frac(q, sides[j], poly, walls, false) >= 0.99
            # 끝 마감: 트인 끝에는 고른 마감, 벽에 닿는 끝에도 EP · 서라운딩은 선다 (문이 벽에 바로 붙지 않게) — 상판 내림은 트인 끝에만
            if env[:fin] != 'none' && (opn || %w[epb epf sur].include?(env[:fin].to_s))
              eps[j] = true; sopen[j] = opn
              env[:fin] == 'sur' ? 60.0 : (env[:fin] == 'wf' ? env[:tt].to_f : ((left ? env[:rl] : env[:rr]) ? env[:rad].to_f : 18.0))
            else 0.0
            end
          elsif t[0] == :blind then t[1] + co
          else co
          end
        end
        backopen = frac(q, OPP[q[:front]], poly, walls, false) >= 0.5
        { i: i, q: q, hz: h, rev: rev, lo: lo, hi: hi, u0: lo + offs[0], u1: hi - offs[1], eps: eps, sopen: sopen, ends: [ends[i][:lo], ends[i][:hi]],
          seat: seat[i] ? true : false, cz: cz[i] ? true : false, cuse: cuse[i] ? true : false, gk: [ends[i][:lo], ends[i][:hi]].map { |t| t && t[2] == :g ? true : false }, back: backopen && !seat[i] && !cz[i], backopen: backopen, name: names[i], dep: h ? q[:y1] - q[:y0] : q[:x1] - q[:x0] }
      end
      { info: info, extras: extras, corners: corners }
    end

    # 남는 자리 g 를 문장으로 나눈다 (문짝 폭 450 안팎 · 2짝 통 + 홀수면 1짝 통 하나)
    def self.doors(g)
      return [] if g < 1.0
      nd = [(g / 450.0).round, 1].max
      nd += 1 while g / nd > 560.0
      nd -= 1 while nd > 1 && g / nd < 300.0
      dw = g / nd
      out = Array.new(nd / 2) { { t: 'door', w: 2.0 * dw, dn: 2 } }
      out << { t: 'door', w: dw, dn: 1 } if nd.odd?
      out
    end

    # 통 목록(문 쪽에서 볼 때 왼쪽부터)의 폭: 싱크볼 · 인덕션 · 식세기 · 로청장은 정해진 폭, 문 통은 남는 길이를 문짝 수대로 똑같이 나눈다 → [폭들, 문짝 폭, 오류 글]
    # 통을 눌러 폭을 직접 정할 수 있는 종류 (아일랜드와 같다) · 가장 좁게 줄일 수 있는 폭. 문 통은 문짝 폭을 똑같이 맞추므로 따로 정하지 않는다
    CWT = { 'cook' => 600.0, 'robo' => 600.0, 'rice' => 450.0, 'drawer' => 300.0 }.freeze unless defined?(CWT)

    # 한 통의 폭: 빈 자리 = 뺄 때의 폭 · 직접 정한 폭(cw)이 있으면 그 폭 · 아니면 종류별 기본 폭
    def self.cell_w(c, wd)
      return c['w'].to_f if c['t'] == 'void'
      w = CWT.key?(c['t']) && c['cw'].to_f > 0.0 ? c['cw'].to_f : wd[c['t']].to_f
      c['t'] == 'robo' ? [w, wd['robo'].to_f].max : w          # 로청장은 고른 로봇청소기의 최소 폭보다 좁아지지 않는다
    end

    # 로청장의 기본 폭: 600. 고른 로봇청소기가 더 넓은 자리를 요구하면 그 폭(50 단위로 올림)
    def self.robo_w(id)
      rf = defined?(::DabinAppliance::Robo) ? ::DabinAppliance::Robo::LIST.find { |f| f[:id] == id.to_s } : nil
      nd = rf && DabinFurniture::Lower.respond_to?(:robo_need) ? DabinFurniture::Lower.robo_need(rf) : nil
      nd ? [600.0, (nd[:w] / 50.0).ceil * 50.0].max : 600.0
    rescue StandardError
      600.0
    end

    def self.spread_cells(cells, usable, wd)
      fw = cells.map { |c| c['t'] == 'door' ? nil : cell_w(c, wd) }      # (void = 통을 빼고 남긴 빈 자리: 뺄 때의 폭 그대로)
      nd = cells.select { |c| c['t'] == 'door' }.sum { |c| [c['dn'].to_i, 1].max }
      # 싱크볼 문짝도 다른 문짝과 같은 폭으로 맞춘다 (싱크볼 통 = 문짝 폭 × 2짝 또는 3짝). 볼보다 좁아지면 서랍장을 450 까지 줄여서 맞추고, 그래도 안 되면 싱크볼 통만 볼 폭대로 둔다
      si = cells.index { |c| c['t'] == 'sink' }
      sdn = wd['sdn'].to_i == 3 ? 3 : 2
      if si && nd.positive? && fw[si] > 100.0
        other = fw.each_with_index.sum { |w, k| w && k != si ? w : 0.0 }
        dw = (usable - other) / (nd + sdn)
        if dw * sdn < fw[si] - 0.5
          di = cells.each_index.select { |k| cells[k]['t'] == 'drawer' }
          need = fw[si] / sdn * (nd + sdn) - (usable - other)          # 문짝 폭을 볼에 맞출 때 모자라는 길이
          if !di.empty? && need <= di.size * 150.0
            di.each { |k| fw[k] -= need / di.size }
            dw = fw[si] / sdn
          else
            dw = nil
          end
        end
        fw[si] = dw * sdn if dw
      end
      fixed = fw.compact.sum
      rest = usable - fixed
      return [fw.map(&:to_f), 0.0, rest > 1.0 ? "#{rest.round} 이 남습니다. 한통 추가나 반통 추가를 눌러 주세요." : (rest < -1.0 ? "통 폭의 합이 장 길이보다 #{(-rest).round} 깁니다. 통을 빼 주세요." : nil)] if nd.zero?
      dw = rest / nd
      err = dw < 250.0 ? "통이 너무 많습니다 (문짝 폭이 #{dw.round} 이 됩니다). 통을 빼 주세요." : nil
      [cells.each_with_index.map { |c, k| c['t'] == 'door' ? dw * [c['dn'].to_i, 1].max : fw[k] }, dw, err]
    end

    # 한 장의 칸 (문 쪽에서 볼 때 왼쪽부터): 놓은 것은 그 자리 · 그 폭 그대로, 남는 자리는 문장으로
    def self.cells(inf, items)
      seq = []; pos = inf[:u0]
      items.sort_by { |it| it['a'].to_f }.each do |it|
        seq.concat(doors(it['a'].to_f - pos))
        seq << { t: it['t'].to_s, w: it['w'].to_f, dn: 0 }
        pos = it['a'].to_f + it['w'].to_f
      end
      seq.concat(doors(inf[:u1] - pos))
      seq.reverse! if inf[:rev]
      seq
    end

    # 놓은 것 다시 확인: 종류마다 하나 · 장 안 · 서로 안 겹침. 안 맞는 것은 뺀다
    def self.fit_items(lay, items, widths)
      out = []
      (items || []).each do |it|
        next unless it.is_a?(Hash) && ITEMS.key?(it['t'].to_s) && out.none? { |o| o['t'] == it['t'].to_s }
        inf = lay[:info][it['g'].to_i]
        next unless inf
        w = widths[it['t'].to_s].to_f
        next if w < 100.0
        a = [[it['a'].to_f, inf[:u0]].max, inf[:u1] - w].min
        next if a < inf[:u0] - 0.5
        next if out.any? { |o| o['g'] == inf[:i] && a < o['a'] + o['w'] - 0.5 && a + w > o['a'] + 0.5 }
        out << { 't' => it['t'].to_s, 'g' => inf[:i], 'a' => a, 'w' => w }
      end
      out
    end

    # 자리 후보: 장 inf 안에서 s(축 좌표)를 가운데로 하는 폭 w 의 자리. 50 단위 · 다른 것과 안 겹치게 · 250 보다 좁게 남으면 옆에 붙인다 → [a, ok]
    def self.slot(inf, others, s, w)
      a = inf[:u0] + ((s - w / 2.0 - inf[:u0]) / STEP).round * STEP
      a = [[a, inf[:u0]].max, inf[:u1] - w].min
      mid = a + w / 2.0
      l = inf[:u0]; r = inf[:u1]
      others.each do |o|
        oa = o['a'].to_f; ob = oa + o['w'].to_f
        if (oa + ob) / 2.0 <= mid then l = [l, ob].max else r = [r, oa].min end
      end
      return [a, false] if r - l < w - 0.5
      a = [[a, l].max, r - w].min
      a = l if a - l > 0.5 && a - l < MINW
      a = r - w if r - (a + w) > 0.5 && r - (a + w) < MINW
      ok = !(a - l > 0.5 && a - l < MINW) && !(r - (a + w) > 0.5 && r - (a + w) < MINW)
      [a, ok]
    end

    # 싱크볼 겉 폭 (mm): 재 둔 값(sink/_lib.json) → 이름의 숫자 → 직접 재기
    def self.sink_w(id)
      nm = id.to_s.sub(/\Alib:/, '')
      c = begin
        JSON.parse(File.read(File.join(File.dirname(__FILE__), 'sink', '_lib.json'), mode: 'r:UTF-8'))[nm]
      rescue StandardError
        nil
      end
      return c['w'].to_f if c.is_a?(Hash) && c['w'].to_f > 100.0
      m = nm[/(\d{3,4})/, 1]
      return m.to_f if m && m.to_f >= 400.0 && m.to_f <= 1500.0
      b = DabinFurniture::Lower.sink_by(id)
      b ? b[:w].to_f : 0.0
    rescue StandardError
      0.0
    end

    def self.sinks
      root = defined?(::DabinLibrary) && ::DabinLibrary.respond_to?(:root) ? ::DabinLibrary.root : nil
      DabinFurniture::Lower.sink_list.map do |q|
        nm = q[:id].to_s.sub(/\Alib:/, '')
        png = root ? File.join(root, DabinFurniture::Lower::SINK_TAB, "#{nm}.png") : nil
        img = png && File.exist?(png) ? 'file:///' + png.tr('\\', '/').gsub(' ', '%20').gsub('#', '%23') : nil
        { id: q[:id], name: q[:name], w: sink_w(q[:id]).round, img: img }
      end
    rescue StandardError
      []
    end

    # 다빈 가전의 인덕션 · 식기세척기 · 로봇청소기 목록 (가전 루비가 없으면 빈 목록)
    # 로청장 아래 빈칸 높이 (하부장 만들기와 같은 규칙: 제조사 설치 공간이 있으면 그 높이, 없으면 제품 높이 + 20)
    def self.robo_nh(f)
      return 350.0 unless f
      f[:space] ? f[:space][0][1].to_f : f[:sh].to_f + 20.0
    end

    def self.appl
      ap = defined?(::DabinAppliance) ? ::DabinAppliance : nil
      return { cook: [], dish: [], robo: [] } unless ap
      { cook: (defined?(ap::Cook) ? ap::Cook::LIST.map { |f| { id: f[:id], name: "#{f[:brand]} #{f[:name]}", sub: "#{f[:w].round} × #{f[:d].round}" } } : []),
        dish: (defined?(ap::Dish) ? ap::Dish::LIST.map { |f| { id: f[:id], name: ap::Dish.full_name(f), sub: '' } } : []),
        robo: (defined?(ap::Robo) ? ap::Robo::LIST.map { |f| { id: f[:id], name: ap::Robo.full_name(f), sub: '', brand: f[:brand], kind: f[:kind], look: f[:look], sw: f[:sw], sh: f[:sh], cav: f[:cav], rw: f[:rw], rh: f[:rh], nh: LStep.robo_nh(f) } } : []) }
    rescue StandardError
      { cook: [], dish: [], robo: [] }
    end

    # 소스 보관함 주방수전 탭의 수전 목록 (카드 그림과 함께)
    def self.faucets
      root = defined?(::DabinLibrary) && ::DabinLibrary.respond_to?(:root) ? ::DabinLibrary.root : nil
      DabinFurniture::Lower.faucets.map do |nm|
        png = root ? File.join(root, DabinFurniture::Lower::FAUCET_TAB, "#{nm}.png") : nil
        img = png && File.exist?(png) ? 'file:///' + png.tr('\\', '/').gsub(' ', '%20').gsub('#', '%23') : nil
        { id: nm.to_s, name: nm.to_s, img: img }
      end
    rescue StandardError
      []
    end

    # 박스에 맞는 도구: 하부장의 일자·ㄱ자·ㄷ자 박스는 단계 화면, 그 밖(아일랜드 · 단이 진 모양 · 예전 도안으로 만든 것)은 예전 도안 화면
    def self.tool_for(box)
      pe = box[:pedit]
      use = pe.is_a?(Hash) ? pe['ls'].is_a?(Hash) : DabinFurniture::Hub.plan_home == 'lower'
      use &&= shape(box[:poly2]) ? true : false
      use ? Tool.new(box) : DabinFurniture::Plan::Tool.new(box)
    rescue StandardError => e
      DabinFurniture.log("하부장 단계 화면 열기 오류: #{e.class}: #{e.message}")
      DabinFurniture::Plan::Tool.new(box)
    end

    class Tool < DabinFurniture::Plan::Tool
      def initialize(box)
        super
        @sh = LStep.shape(box[:poly2])
        @walls = nil          # 벽은 박스를 인식할 때마다 다시 읽는다 (예전에 기억해 둔 값을 이어 쓰지 않는다)
        st = LStep.memo[@sig]
        st ||= box[:pedit]['ls'] if box[:pedit].is_a?(Hash) && box[:pedit]['ls'].is_a?(Hash)
        @ls = st.is_a?(Hash) ? JSON.parse(st.to_json) : {}
        lw = DabinFurniture::Lower
        tt = lw.num('lower_top_t', 12.0, 5.0, 60.0)
        @ls['ch'] = {} unless @ls['ch'].is_a?(Hash)
        @ls['top_t'] = (TOPS.include?(@ls['top_t'].to_f) ? @ls['top_t'].to_f : (TOPS.include?(tt) ? tt : 12.0))
        @ls['fin'] = (DabinFurniture.ep_back? ? 'epb' : 'epf') unless %w[epb epf sur wf none].include?(@ls['fin'].to_s)
        @ls['czk'] = 1 unless [0, 1].include?(@ls['czk'])
        @ls['kick'] = (Sketchup.read_default(DICT, 'lower_nokick', 0).to_i == 1 ? 0 : 1) unless [0, 1].include?(@ls['kick'])
        @ls['hand'] = Sketchup.read_default(DICT, 'lower_handle', 'chan').to_s unless %w[chan bevel knob pull push].include?(@ls['hand'].to_s)
        @ls['hand'] = 'chan' unless %w[chan bevel knob pull].include?(@ls['hand'].to_s)      # (푸시 카드는 뺐다 — 예전에 푸시로 골라 둔 것은 목찬넬로)
        @ls['items'] = [] unless @ls['items'].is_a?(Array)
        @ls['open'] = 1 unless (1..6).include?(@ls['open'].to_i)
      end

      def env
        { fin: @ls['fin'], rl: DabinFurniture.round?(:l), rr: DabinFurniture.round?(:r), rad: DabinFurniture.round_r, rot: @rot, tt: @ls['top_t'] }
      end

      # 설정창 그림을 지금 보고 있는 화면과 같은 방향으로 돌리는 값 (도안 좌표는 늘 긴 쪽이 가로라서, 그대로 그리면 화면과 돌아가 보인다)
      def view_rot
        cam = Sketchup.active_model.active_view.camera
        sr = cam.xaxis; dr = cam.direction; up = cam.up
        g = Math.hypot(dr.x, dr.y) > 0.05 ? [dr.x, dr.y] : [up.x, up.y]          # 화면에서 위쪽으로 가는 바닥 방향
        r = plan[:right].clone; u = plan[:out].clone
        r.normalize!; u.normalize!
        wv = lambda { |c| [r.x * c[0] + u.x * c[1], r.y * c[0] + u.y * c[1]] }
        cands = [[1, 0], [-1, 0], [0, 1], [0, -1]]
        ex = cands.max_by { |c| v = wv.call(c); v[0] * sr.x + v[1] * sr.y }
        ey = cands.select { |c| (c[0] * ex[0] + c[1] * ex[1]).zero? }.max_by { |c| v = wv.call(c); -(v[0] * g[0] + v[1] * g[1]) }
        [ex[0], ex[1], ey[0], ey[1]]
      rescue StandardError
        [1, 0, 0, 1]
      end

      # 변마다 벽인가. 도안의 읽기는 박스 바로 밖(3)에서 바깥으로 쏘아 60 안에 무엇이 있는지만 본다 → 박스가 벽에 딱 붙어 있으면 쏘는 자리가 벽 속이라 못 읽는다.
      #   그래서 60 안에 아무것도 없을 때는, 벽 속에서 밖으로 나가는 면(면의 겉이 쏘는 쪽을 보는 면)을 만나는지도 본다
      def sense_walls
        model = Sketchup.active_model
        own = @box[:ents]
        pl = plan
        n = poly.size
        (0...n).map do |i|
          a = poly[i]; b = poly[(i + 1) % n]
          dx = b[0] - a[0]; dy = b[1] - a[1]
          len = Math.hypot(dx, dy)
          next false if len < 1.0
          nx = dy / len; ny = -dx / len
          mx = (a[0] + b[0]) / 2.0; my = (a[1] + b[1]) / 2.0
          nx, ny = -nx, -ny if DabinFurniture::Plan.inside?(mx + nx * 5.0, my + ny * 5.0, poly)
          dir = Geom::Vector3d.new(pl[:right].x * nx + pl[:out].x * ny, pl[:right].y * nx + pl[:out].y * ny, 0)
          next false if dir.length.to_f < 1.0e-9
          dir.normalize!
          hits = [0.25, 0.5, 0.75].count do |t|
            p0 = world(a[0] + dx * t + nx * 3.0, a[1] + dy * t + ny * 3.0, @box[:h] / 2.0)
            r = model.raytest([p0, dir])
            next false unless r
            path = r[1] || []
            next false if path.any? { |e| e.is_a?(Sketchup::Image) || own.include?(e) }
            dist = p0.distance(r[0]).to_f / MM
            next true if dist < 60.0
            f = path.last
            next false unless f.is_a?(Sketchup::Face) && dist < 700.0
            tr = Geom::Transformation.new
            path[0...-1].each { |e| tr = tr * e.transformation if e.respond_to?(:transformation) }
            nv = f.normal.transform(tr)
            nv.length.to_f > 1.0e-9 && (nv.normalize % dir) > 0.5
          end
          hits >= 2
        end
      rescue StandardError => e
        DabinFurniture.log("하부장 단계: 벽 읽기 오류: #{e.class}: #{e.message}")
        poly.map { false }
      end

      # 놓는 것의 통 폭 (싱크볼 통 = 볼 폭 + 100). 한 번 읽어 두고 쓴다 (마우스를 움직일 때마다 파일을 읽지 않게)
      def widths
        @wd ||= begin
          sw = @ls['sink'] ? LStep.sink_w(@ls['sink']) : 0.0
          { 'sink' => (sw > 100.0 ? sw + 100.0 : 0.0), 'cook' => 600.0, 'dish' => 600.0, 'robo' => LStep.robo_w(@ls['roboid']), 'rice' => 600.0, 'drawer' => 600.0, 'sdn' => (@ls['sdn'].to_i == 3 ? 3 : 2), 'mang' => ([150, 200, 300].include?(@ls['mangw'].to_i) ? @ls['mangw'].to_f : 200.0) }
        end
      end

      # 고른 것대로 장을 다시 나누고, 장마다의 칸·설정(도안이 만들 때 쓰는 것)을 채운다
      def rebuild
        return unless @sh && @walls
        @slist ||= DabinFurniture::Lower.sink_list.map { |q| q[:id] }      # (보관함 목록은 박스를 인식할 때 한 번만 읽는다)
        list = @slist
        @ls['sink'] = list.first unless list.include?(@ls['sink'])
        @flist ||= DabinFurniture::Lower.faucets.map(&:to_s)
        @ls['faucet'] = (@flist.first || 'none') unless @ls['faucet'].to_s == 'none' || @flist.include?(@ls['faucet'].to_s)   # 처음에는 보관함의 첫 수전 (없음을 고르면 없음 그대로)
        # 가전 제품 (다빈 가전의 목록): 처음에는 가전 루비에서 마지막으로 고른 것
        ap = defined?(::DabinAppliance) ? ::DabinAppliance : nil
        if ap
          @ls['cookid'] = (ap::Cook.pick[:fam][:id] rescue '') if defined?(ap::Cook) && !(ap::Cook::LIST.any? { |f| f[:id] == @ls['cookid'].to_s })
          @ls['dishid'] = (ap::Dish.pick[:id] rescue '') if defined?(ap::Dish) && !(ap::Dish::LIST.any? { |f| f[:id] == @ls['dishid'].to_s })
          @ls['roboid'] = (DabinFurniture::Lower.robo_put? ? (DabinFurniture::Lower.robo || {})[:id].to_s : 'none') if defined?(ap::Robo) && @ls['roboid'].to_s != 'none' && !(ap::Robo::LIST.any? { |f| f[:id] == @ls['roboid'].to_s })
        end
        @ls['czt'] = 'door' unless %w[door robo].include?(@ls['czt'].to_s)
        @wd = nil
        @lay = LStep.layout(@sh, poly, @walls, @ls, env)
        @ls['cells'] = {} unless @ls['cells'].is_a?(Hash)
        @ls['leg'] = 0 unless @lay[:info][@ls['leg'].to_i] && @ls['leg'].to_i >= 0
        @cells = {}; @cerr = {}
        @zones = []; @cfgs = {}
        sd = @ls['sd'].to_f
        @lay[:info].each do |inf|
          q = inf[:q]
          z = { x0: q[:x0], y0: q[:y0], x1: q[:x1], y1: q[:y1], kind: 'cab', front: q[:front], panels: [] }
          @zones << z
          list = cells_of(inf[:i])
          ws, dw, er = LStep.spread_cells(list, inf[:u1] - inf[:u0], widths)
          @cerr[inf[:i]] = er
          # 최소 규격: 고른 로봇청소기가 이 장의 로청장에 안 들어가면 억지로 넣지 않고, 이유를 이 단계에서 알려 준다
          if er.nil? && @ls['roboid'].to_s != 'none' && list.any? { |c| c['t'] == 'robo' } && DabinFurniture::Lower.respond_to?(:robo_fit)
            rf = defined?(::DabinAppliance::Robo) ? ::DabinAppliance::Robo::LIST.find { |f| f[:id] == @ls['roboid'].to_s } : nil
            rk = list.index { |c| c['t'] == 'robo' }
            zc0 = @box[:h] - @ls['top_t'].to_f - (%w[knob pull push].include?(@ls['hand'].to_s) ? 4.0 : 30.0)
            bad = rf ? DabinFurniture::Lower.robo_fit(rf, ws[rk].to_f, zc0, [(q[:x1] - q[:x0]).abs, (q[:y1] - q[:y0]).abs].min) : nil
            @cerr[inf[:i]] = "이 로봇청소기는 여기에 안 들어갑니다 — #{bad}. 다른 제품을 고르거나 '자리만'을 골라 주세요." if bad
          end
          @cells[inf[:i]] = list.each_with_index.map { |c, k| { t: c['t'], w: ws[k], dn: (c['t'] == 'door' ? [c['dn'].to_i, 1].max : 0), dw: dw, cw: (LStep::CWT.key?(c['t']) ? c['cw'].to_f : 0.0) } }
          # 문 통은 폭을 비워 둔다 (만드는 쪽이 문짝 수대로 똑같이 나눈다 — 끝 마감 두께만큼의 차이도 문 통이 받는다)
          mods = list.each_with_index.map { |c, k| { 't' => c['t'], 'w' => (c['t'] == 'door' ? 0.0 : ws[k].round(2)), 'n' => (c['t'] == 'drawer' ? (@ls['drn'].to_i != 3 ? 2 : 3) : (c['t'] == 'cook' && @ls['ckn'].to_i == 2 ? 2 : 3)), 'dn' => (c['t'] == 'door' ? [c['dn'].to_i, 1].max : (c['t'] == 'sink' && @ls['sdn'].to_i == 3 ? 3 : 0)) } }
          its = list.select { |c| c['t'] == 'sink' }
          ls_side = inf[:rev] ? 1 : 0
          cfg = { 'mods' => mods, 'top_t' => @ls['top_t'], 'ep_l' => inf[:eps][ls_side] ? 1 : 0, 'ep_r' => inf[:eps][1 - ls_side] ? 1 : 0, 'back' => inf[:back] ? 1 : 0,
                  'rnd_l' => DabinFurniture.round?(:l) ? 1 : 0, 'rnd_r' => DabinFurniture.round?(:r) ? 1 : 0, 'rad' => DabinFurniture.round_r,
                  'nk' => @ls['kick'].to_i == 1 ? 0 : 1, 'nc' => (%w[knob pull push].include?(@ls['hand']) ? 1 : 0), 'handle' => @ls['hand'], 'czh' => (inf[:cz] && %w[chan knob pull push].include?(@ls['czh'].to_s) ? @ls['czh'].to_s : ''), 'side' => (%w[sur wf].include?(@ls['fin']) ? @ls['fin'] : 'ep'), 'cznk' => (inf[:cz] && @ls['czk'].to_i.zero? ? 1 : 0), 'cuse' => (inf[:cuse] ? 1 : 0), 'so_l' => (inf[:sopen][ls_side] ? 1 : 0), 'so_r' => (inf[:sopen][1 - ls_side] ? 1 : 0), 'sink' => (its.empty? ? 'none' : @ls['sink'].to_s), 'faucet' => (its.empty? ? 'none' : @ls['faucet'].to_s) }
          if inf[:seat]
            dmax = [[inf[:dep] - 300.0, 600.0].min, 150.0].max
            sd = [[inf[:dep] - 600.0, 150.0].max, dmax].min unless sd >= 150.0
            sd = [[sd, 150.0].max, dmax].min
            cfg['rear'] = { 'seat' => 'back', 'cz' => 'none', 'sd' => sd, 'rw' => -1.0, 'rs' => 'l', 'rnc' => 1, 'rm' => [] }
          end
          cfg['cookid'] = @ls['cookid'].to_s unless @ls['cookid'].to_s.empty?
          cfg['dishid'] = @ls['dishid'].to_s unless @ls['dishid'].to_s.empty?
          cfg['robo'] = @ls['roboid'].to_s unless @ls['roboid'].to_s.empty?
          cfg['czt'] = @ls['czt'].to_s if inf[:cz]
          cfg['czep'] = (%w[epb epf sur].include?(@ls['fin'].to_s) ? 1 : 0) if inf[:cz]      # 코너장 바깥 끝의 EP: ③ 양쪽 마감에서 고른 대로 (벽에 닿아 있어도)
          # 코너 통 (긴 장 · 짧은 장이 구석까지): 가려지는 자리 옆이 문 통이면 그 둘을 한 통으로 만든다
          le, re = inf[:rev] ? [inf[:ends][1], inf[:ends][0]] : inf[:ends]
          cfg['gk'] = [le && le[2] == :g ? 1 : 0, re && re[2] == :g ? 1 : 0] if inf[:gk].any?
          if !inf[:cuse] && !inf[:gk].any? && ((le && le[0] == :blind && list.first && list.first['t'] == 'door') || (re && re[0] == :blind && list.last && list.last['t'] == 'door'))
            cfg['cone'] = 1
          end
          @cfgs[zkey(z)] = cfg
        end
        @ls['sd'] = sd if sd >= 150.0
        # ㄱ자 코너장 (코너 활용): 구석까지 가는 장이 밑판 · 선반을 옆 장의 코너 문 통 속까지 ㄱ자 한 장으로 짠다 (상부장과 같은 방식) → 옆 장 코너 문 통의 폭을 알려 준다
        (@lay[:corners] || []).each do |c|
          next unless c[:type] == 'two' && c[:cur] == 'use'
          ri = c[:reach]; oi = c[:other]
          ir = @lay[:info][ri]; io = @lay[:info][oi]
          oc = @cells[oi] || []
          next if oc.empty?
          oleft = io[:rev] ? c[:oend] == :hi : c[:oend] == :lo          # 옆 장에서 코너가 문 쪽에서 볼 때 왼쪽 끝인가
          wo = (oleft ? oc.first : oc.last)[:w].to_f
          rleft = ir[:rev] ? c[:rend] == :hi : c[:rend] == :lo
          cf = @cfgs[zkey(@zones[ri])]
          next unless cf
          cf['gke'] ||= [0, 0]
          cf['gke'][rleft ? 0 : 1] = wo.round(1)
        end
        @lay[:extras].each do |x|
          z = { x0: x[:x0], y0: x[:y0], x1: x[:x1], y1: x[:y1], kind: 'cab', front: x[:front], panels: [] }
          @zones << z
          ce = %w[epb epf sur].include?(@ls['fin'].to_s) ? 1 : 0      # 코너장 바깥 끝: 벽에 닿아 있어도 ③ 양쪽 마감에서 고른 대로 EP 를 세운다
          @cfgs[zkey(z)] = { 'ep_l' => ce, 'ep_r' => ce }
        end
        @all = nil
        DabinFurniture::Plan.memo[@sig] = { zones: @zones, walls: @walls, cfgs: @cfgs, all: @all }
        LStep.memo[@sig] = @ls
        LStep.memo.shift while LStep.memo.size > 20
      rescue StandardError => e
        DabinFurniture.log("하부장 단계: 장 나누기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end

      # 장 i 의 통 목록 (문 쪽에서 볼 때 왼쪽부터). 손대지 않은 장은 길이에 맞춰 문 통으로 자동
      # ㄱ자 코너장이 붙는 끝의 통은 늘 문 한 짝짜리 (코너장의 문 — 자리가 고정된다)
      def gfix(i, c)
        inf = @lay[:info][i]
        out = c.map(&:dup)
        gl = gr = false
        if inf && inf[:gk].any?
          le, re = inf[:rev] ? [inf[:ends][1], inf[:ends][0]] : inf[:ends]
          gl = le && le[2] == :g ? true : false; gr = re && re[2] == :g ? true : false
          [[gl, :first], [gr, :last]].each do |on, wh|
            next unless on
            f = out.send(wh)
            one = { 't' => 'door', 'dn' => 1 }
            if f && f['t'] == 'door' && f['dn'].to_i >= 2
              # 문짝 수는 그대로 두고 구석 옆에 한 짝을 세운다. 남는 한 짝은 구석에서 먼 쪽 끝으로 보낸다 (구석 옆에는 두 짝 통이 온다)
              k = wh == :first ? 0 : out.size - 1
              st = wh == :first ? 1 : -1
              k += st while out[k + st] && k + st >= 0 && out[k + st]['t'] == 'door'
              out[k]['dn'].to_i >= 2 ? out[k]['dn'] = out[k]['dn'].to_i - 1 : out.delete_at(k)
              wh == :first ? out.unshift(one) : out.push(one)
            elsif f.nil? || f['t'] != 'door' then wh == :first ? out.unshift(one) : out.push(one)
            end
          end
        end
        # 문 한 짝 통 둘이 나란히 서면 한 통(문 두 짝)으로 묶는다 — ㄱ자 코너장의 문은 빼고
        j = out.size - 1
        while j >= 1
          a = out[j - 1]; b = out[j]
          if a['t'] == 'door' && b['t'] == 'door' && a['dn'].to_i == 1 && b['dn'].to_i == 1 && !(gl && j - 1 == 0) && !(gr && j == out.size - 1)
            a['dn'] = 2; out.delete_at(j); j -= 1
          end
          j -= 1
        end
        out
      end

      # 장 g 에서 ㄱ자 코너장의 문 통 번호들
      def gidx(g, n)
        inf = @lay[:info][g]
        return [] unless inf && inf[:gk].any?
        le, re = inf[:rev] ? [inf[:ends][1], inf[:ends][0]] : inf[:ends]
        (le && le[2] == :g ? [0] : []) + (re && re[2] == :g ? [n - 1] : [])
      end

      def cells_of(i)
        c = @ls['cells'][i.to_s]
        return gfix(i, c) if c.is_a?(Array) && !c.empty?
        inf = @lay[:info][i]
        out = LStep.doors(inf[:u1] - inf[:u0]).map { |m| { 't' => 'door', 'dn' => m[:dn] } }
        # ㄱ자 코너장: 구석 옆의 통은 문 한 짝짜리 (두 장의 문 한 짝씩이 안쪽 모서리에서 만난다)
        le, re = inf[:rev] ? [inf[:ends][1], inf[:ends][0]] : inf[:ends]
        bl = le && le[2] == :g; br = re && re[2] == :g      # (ㄱ자 코너장이 붙는 끝만 — 긴 장 · 짧은 장이 구석까지일 때의 코너 통은 문 두 짝 통 그대로 한 통이다)
        if (bl || br) && out.size >= 1
          nd = out.sum { |c| c['dn'] }
          one = { 't' => 'door', 'dn' => 1 }
          pairs = lambda { |n| Array.new(n / 2) { { 't' => 'door', 'dn' => 2 } } }
          if bl && br                              # 양쪽 끝이 다 구석: 양 끝에 한 짝씩 · 그 사이는 두 짝 통 (한 짝 통 둘이 나란히 서지 않게 문 수를 짝수로 맞춘다)
            g = inf[:u1] - inf[:u0]
            nd = (g / (nd + 1) >= 300.0 ? nd + 1 : [nd - 1, 2].max) if nd.odd? && nd > 1
            out = nd >= 2 ? [one.dup] + pairs.call(nd - 2) + [one.dup] : out
          elsif nd.odd? then out = bl ? [one.dup] + pairs.call(nd - 1) : pairs.call(nd - 1) + [one.dup]
          elsif nd == 2 then out = [one.dup, one.dup]
          elsif nd >= 4                            # 짝수: 구석 옆 한 짝 + 두 짝 통들 + 반대쪽 끝에 한 짝
            out = [one.dup] + pairs.call(nd - 2) + [one.dup]
          end
        end
        gfix(i, out)
      end

      # 통 k 가 박스 윗면에서 차지하는 네모 [x0, y0, x1, y1]
      def cell_rect(inf, t0, w)
        q = inf[:q]
        a = inf[:rev] ? inf[:u1] - t0 - w : inf[:u0] + t0
        inf[:hz] ? [a, q[:y0], a + w, q[:y1]] : [q[:x0], a, q[:x1], a + w]
      end
      # 놓은 것의 문 쪽에서 본 왼쪽 · 오른쪽 끝까지 거리

      def lstate
        return { err: '이 모양은 읽지 못했습니다.' } unless @sh && @lay
        zv = lambda do |lay|
          mn = {}
          (lay[:corners] || []).each { |c| mn[c[:type] == 'two' ? c[:reach] : c[:p]] = true }
          lay[:info].map do |inf|
          q = inf[:q]
          bl = []
          inf[:ends].each_with_index do |t, j|
            next unless t && t[0] == :blind
            bl << if inf[:hz] then j.zero? ? [q[:x0], q[:y0], q[:x0] + t[1], q[:y1]] : [q[:x1] - t[1], q[:y0], q[:x1], q[:y1]]
                 else j.zero? ? [q[:x0], q[:y0], q[:x1], q[:y0] + t[1]] : [q[:x0], q[:y1] - t[1], q[:x1], q[:y1]]
                 end
          end
          { x0: q[:x0], y0: q[:y0], x1: q[:x1], y1: q[:y1], front: q[:front], name: inf[:name], back: inf[:back], seat: inf[:seat], blind: bl, bo: (inf[:backopen] ? true : false), cuse: (inf[:cuse] || inf[:gk].any? ? true : false), main: (mn[inf[:i]] ? true : false), len: (inf[:hi] - inf[:lo]).round, dep: inf[:dep].round }
          end
        end
        xv = lambda { |lay| lay[:extras].map { |x| { x0: x[:x0], y0: x[:y0], x1: x[:x1], y1: x[:y1], front: x[:front] } } }
        zs = zv.call(@lay); ex = xv.call(@lay)
        # 코너마다 고를 수 있는 방식과 그 그림 (지금 박스 모양·방향 그대로, 그 방식을 골랐을 때의 장 나누기)
        cs = @lay[:corners].map do |c|
          keys = c[:type] == 'one' ? %w[rear seat front block] : %w[long short use]
          opts = keys.map do |ky|
            l2 = JSON.parse(@ls.to_json); l2['ch'][c[:id].to_s] = ky
            lay = LStep.layout(@sh, poly, @walls, l2, env)
            { k: ky, zones: zv.call(lay), extras: xv.call(lay), sd: (l2['sd'].to_f >= 150.0 ? l2['sd'].to_f : 300.0) }
          end
          c.reject { |k, _| k == :sq }.merge(opts: opts)
        end
        items = []
        fronts = @lay[:info].map do |inf|
          cl = @cells[inf[:i]] || []
          t0 = 0.0
          cl.each do |m|
            r = cell_rect(inf, t0, m[:w]); t0 += m[:w]
            items << { t: m[:t], name: ITEMS[m[:t]], x0: r[0], y0: r[1], x1: r[2], y1: r[3] } unless m[:t] == 'door' || m[:t] == 'void'
          end
          { i: inf[:i], name: inf[:name], len: (inf[:u1] - inf[:u0]).round, cells: cl.map { |m| { t: m[:t], w: m[:w].round(1), dn: m[:dn], cw: m[:cw].to_f.round } }, ep: [inf[:eps][inf[:rev] ? 1 : 0] ? 1 : 0, inf[:eps][inf[:rev] ? 0 : 1] ? 1 : 0], cz: (inf[:cz] ? true : false), seat: inf[:seat], back: inf[:back], wall: !inf[:backopen], dep: inf[:dep].round,
            err: @cerr[inf[:i]], auto: !(@ls['cells'][inf[:i].to_s].is_a?(Array) && !@ls['cells'][inf[:i].to_s].empty?), dw: (cl.first ? cl.first[:dw].to_f.round(1) : 0) }
        end
        { ver: VER, poly: poly, walls: @walls, kind: @sh[:kind].to_s, w: plan[:w].round, d: @box[:d].round, h: @box[:h].round, zones: zs, extras: ex,
          corners: cs, ls: @ls, tops: TOPS, sinks: (@sinks ||= LStep.sinks), faucets: (@faucets ||= LStep.faucets), appl: (@appl ||= LStep.appl), robo0: (LStep.robo_nh(DabinFurniture::Lower.robo) rescue 350.0), sinkw: widths['sink'].round, items: items, fronts: fronts,
          leg: @ls['leg'].to_i, names: ITEMS, hascz: @lay[:info].any? { |f| f[:cz] }, rot: (@rot || [1, 0, 0, 1]), rl: DabinFurniture.round?(:l), rr: DabinFurniture.round?(:r), rad: DabinFurniture.round_r.round }
      end

      # 설정창에서 값이 바뀌었다
      def lstore(json)
        v = JSON.parse(json.to_s)
        return unless v.is_a?(Hash)
        if v['ch'].is_a?(Hash)
          v['ch'].each { |k, x| @ls['ch'][k.to_s] = x.to_s if %w[rear seat block front long short use].include?(x.to_s) }
        end
        if v['cw'].is_a?(Hash)
          @ls['cw'] = {} unless @ls['cw'].is_a?(Hash)
          v['cw'].each { |k, x| @ls['cw'][k.to_s] = x.to_s if %w[one two].include?(x.to_s) }
        end
        if v['pl'].is_a?(Hash)
          @ls['pl'] = {} unless @ls['pl'].is_a?(Hash)
          v['pl'].each { |k, x| @ls['pl'][k.to_s] = x.to_s if %w[a b].include?(x.to_s) }
        end
        @ls['sd'] = [[v['sd'].to_f, 150.0].max, 600.0].min if v.key?('sd')
        if v.key?('top_t') && TOPS.include?(v['top_t'].to_f)
          @ls['top_t'] = v['top_t'].to_f
          Sketchup.write_default(DICT, 'lower_top_t', @ls['top_t'])
        end
        if %w[epb epf sur wf none].include?(v['fin'].to_s)
          @ls['fin'] = v['fin'].to_s
          Sketchup.write_default(DICT, 'ep_side', @ls['fin'] == 'epb' ? 'back' : 'front') if %w[epb epf].include?(@ls['fin'])
        end
        @ls['czk'] = v['czk'].to_i == 1 ? 1 : 0 if v.key?('czk')
        if v.key?('kick')
          @ls['kick'] = v['kick'].to_i == 1 ? 1 : 0
          Sketchup.write_default(DICT, 'lower_nokick', @ls['kick'] == 1 ? 0 : 1)
        end
        @ls['czh'] = v['czh'].to_s if %w[same chan knob pull push].include?(v['czh'].to_s)
        if %w[chan bevel knob pull push].include?(v['hand'].to_s)
          @ls['hand'] = v['hand'].to_s
          Sketchup.write_default(DICT, 'lower_handle', @ls['hand'])
        end
        @ls['sink'] = v['sink'].to_s if v.key?('sink')
        @ls['faucet'] = v['faucet'].to_s if v.key?('faucet')
        %w[cookid dishid roboid].each { |k| @ls[k] = v[k].to_s[0, 24] if v.key?(k) }
        @ls['czt'] = v['czt'].to_s if %w[door robo].include?(v['czt'].to_s)
        @ls['mangw'] = v['mangw'].to_i if [150, 200, 300].include?(v['mangw'].to_i)
        @ls['drn'] = v['drn'].to_i if [2, 3].include?(v['drn'].to_i)
        @ls['ckn'] = v['ckn'].to_i if [2, 3].include?(v['ckn'].to_i)
        @ls['sdn'] = v['sdn'].to_i if [2, 3].include?(v['sdn'].to_i)
        @wd = nil
        @ls['open'] = v['open'].to_i if (1..6).include?(v['open'].to_i)
        rebuild
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      rescue StandardError => e
        DabinFurniture.log("하부장 단계: 설정 바꾸기 오류: #{e.class}: #{e.message}")
      end

      # 버튼: 놓기 시작(place:종류) · 빼기(del:종류) · 놓기 그만(stop)
      # 통 선택 · 나누기 버튼: 만질 장(leg:i) · 한통/반통/싱크볼/인덕션/식세기/로청장 넣기(add:종류[:뒤에 넣을 자리]) · 빼기(rm:k) · 옮기기(mv:a:b) · 초기화(reset)
      def lcmd(s)
        s = s.to_s
        g = @ls['leg'].to_i
        if s == 'leg:cz'
          @czsel = true
        elsif s =~ /\Aleg:(\d+)\z/
          @czsel = false
          @ls['leg'] = $1.to_i if @lay[:info][$1.to_i]
        elsif s == 'reset'
          @ls['cells'].delete(g.to_s)
        else
          was = JSON.parse(@ls['cells'].to_json)
          list = cells_of(g).map(&:dup)
          if s =~ /\Aadd:(full|half|sink|cook|dish|robo|mang|rice|drawer)(?::(-?\d+))?\z/
            t = $1; at = $2 ? $2.to_i : -1
            if %w[sink cook dish robo mang rice drawer].include?(t)
              if t == 'sink' && widths['sink'] < 100.0
                Panel.note('소스 보관함의 싱크볼 탭에 싱크볼이 없습니다. 싱크볼 소스를 먼저 넣어 주세요.')
                return
              end
              had = list.index { |c| c['t'] == t }
              @lay[:info].each do |inf|                    # 종류마다 하나: 다른 장에 있던 것은 그 장에서 빼고 이 장으로 옮긴다
                next if inf[:i] == g
                o = cells_of(inf[:i]).map(&:dup)
                next unless o.any? { |c| c['t'] == t }
                o.reject! { |c| c['t'] == t }
                @ls['cells'][inf[:i].to_s] = o.empty? ? [{ 't' => 'door', 'dn' => 2 }] : o
              end
              if had then list.delete_at(had)                # 이 장에 이미 있으면 한 번 더 눌러 뺀다
              else
                c = { 't' => t, 'dn' => 0 }
                vi = at >= 0 && list[at] && list[at]['t'] == 'void' ? at : list.index { |x| x['t'] == 'void' }      # 빈 자리가 있으면 그 자리에 넣는다
                if vi then list[vi] = c
                else at >= 0 && at < list.size ? list.insert(at + 1, c) : list << c
                end
                # 넣은 만큼 문 통을 줄여 문짝 폭을 지킨다 (문짝 폭이 300 보다 좁아지면 문 통을 오른쪽부터 하나씩 뺀다)
                inf = @lay[:info][g]
                loop do
                  _ws, dw, _er = LStep.spread_cells(list, inf[:u1] - inf[:u0], widths)
                  k = list.rindex { |x| x['t'] == 'door' }
                  break if k.nil? || dw >= 300.0
                  list[k]['dn'].to_i >= 2 ? list[k]['dn'] = 1 : list.delete_at(k)
                end
              end
            else
              c = { 't' => 'door', 'dn' => (t == 'full' ? 2 : 1) }
              vi = at >= 0 && list[at] && list[at]['t'] == 'void' ? at : list.index { |x| x['t'] == 'void' }
              if vi then list[vi] = c
              else at >= 0 && at < list.size ? list.insert(at + 1, c) : list << c
              end
            end
          elsif s =~ /\Arm:(\d+)\z/
            k = $1.to_i
            if gidx(g, list.size).include?(k)
              Panel.note('코너장의 문은 자리가 정해져 있어 뺄 수 없습니다. 코너 방식을 바꾸려면 ①에서 고르세요.')
              return
            end
            if list[k] && list[k]['t'] == 'void'
              list.delete_at(k)                              # 빈 자리를 한 번 더 지우면 그 자리까지 없애고 나머지 통이 채운다
            elsif list[k]                                    # 통을 빼면 그 자리는 빈 자리로 남는다 (다른 통은 그대로)
              inf = @lay[:info][g]
              ws, = LStep.spread_cells(list, inf[:u1] - inf[:u0], widths)
              list[k] = { 't' => 'void', 'w' => ws[k].to_f.round(1), 'dn' => 0 }
              (list.size - 1).downto(1) do |j|               # 나란한 빈 자리는 하나로 합친다
                next unless list[j]['t'] == 'void' && list[j - 1]['t'] == 'void'
                list[j - 1]['w'] = (list[j - 1]['w'].to_f + list[j]['w'].to_f).round(1); list.delete_at(j)
              end
            end
          elsif s =~ /\Acw:(\d+):(auto|-1|1)\z/           # 누른 통의 폭: 자동(기본 폭) · 50 씩 줄이고 늘리기 — 남는 만큼은 문 통이 받는다
            k = $1.to_i; how = $2
            c = list[k]
            return unless c && LStep::CWT.key?(c['t'])
            if how == 'auto' then c.delete('cw')
            else
              cur = LStep.cell_w(c, widths)
              c['cw'] = [[cur + 50.0 * how.to_i, [LStep::CWT[c['t']], (c['t'] == 'robo' ? widths['robo'].to_f : 0.0)].max].max, 1200.0].min
            end
          elsif s =~ /\Amv:(\d+):(\d+)\z/
            a = $1.to_i; b = $2.to_i
            if (gidx(g, list.size) & [a, b]).any?
              Panel.note('코너장의 문은 자리가 정해져 있어 옮길 수 없습니다.')
              return
            end
            if list[a] && b >= 0 && b < list.size && a != b
              c = list.delete_at(a)
              list.insert(b, c)
            end
          else
            return
          end
          if list.empty?
            @ls['cells'].delete(g.to_s)
          else
            @ls['cells'][g.to_s] = list
            inf = @lay[:info][g]
            _ws, _dw, er = LStep.spread_cells(list, inf[:u1] - inf[:u0], widths)
            if er && list.none? { |c| c['t'] == 'door' }       # 문 통이 하나도 없는데 자리가 남으면 남는 자리를 문 통으로 채운다
              rest = (inf[:u1] - inf[:u0]) - list.sum { |c| LStep.cell_w(c, widths) }
              if rest >= 250.0
                list << { 't' => 'door', 'dn' => (rest > 600.0 ? 2 : 1) }
                _ws, _dw, er = LStep.spread_cells(list, inf[:u1] - inf[:u0], widths)
              end
            end
            if er                                          # 들어가지 않는 변경은 되돌리고 알려 준다
              @ls['cells'] = was
              Panel.note(er)
              return
            end
          end
        end
        rebuild
        Panel.note('')
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      rescue StandardError => e
        DabinFurniture.log("하부장 단계: 버튼 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      end
      # 종류 t 를 처음 놓을 자리: 가장 넓게 남은 자리의 가운데 (50 단위) → [장 번호, 자리] 또는 nil

      def activate
        @view = Sketchup.active_model.active_view
        again = @walls && Panel.mine?(self)        # 스페이스로 나갔다가 창을 만져 다시 켜진 것: 창은 그대로 둔다
        if @walls.nil? && @box[:pedit].is_a?(Hash) && @box[:pedit]['walls'].is_a?(Array) && @box[:pedit]['walls'].size == poly.size
          @walls = @box[:pedit]['walls'].map { |q| q ? true : false }
        end
        @walls ||= sense_walls
        @rot ||= view_rot
        @awake = true
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        rebuild
        again ? Panel.push(self) : Panel.show(self)
        help
        @view.invalidate
        DabinFurniture.log("하부장 단계: 박스 #{plan[:w].round}×#{@box[:h].round}×#{@box[:d].round} · #{@sh ? @sh[:kind] : '?'} · 벽 #{@walls.count(true)}변 #{@walls.map { |w| w ? 1 : 0 }.join} · 꼭짓점 #{poly.map { |x, y| "#{x.round},#{y.round}" }.join(' ')}")
      rescue StandardError => e
        DabinFurniture.log("하부장 단계 도구 켜기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
      end

      def help
        Sketchup.status_text = '하부장: 설정창에서 순서대로 고르세요. 박스 윗면에 장과 놓은 것이 같이 보입니다. | 스페이스 = 선택 도구'
      end


      # 마우스 자리(px, py)에 종류 t 를 놓을 때의 후보 → { g:, a:, w:, ok: } 또는 nil




      def deactivate(view)
        super
        Panel.push(self) unless @done
      end

      def commit
        return if @done
        rebuild
        model = Sketchup.active_model
        had = {}
        model.active_entities.grep(Sketchup::Group).each { |g| had[g.entityID] = true }
        Sketchup.write_default(DICT, 'lower_top_t', @ls['top_t'])
        keep = JSON.parse(@ls.to_json)
        super
        return unless @done
        tg = model.active_entities.grep(Sketchup::Group).find { |g| g.valid? && !had[g.entityID] && g.get_attribute('DabinFurniture', 'kind') == 'ptop' }
        if tg
          pb = JSON.parse(tg.get_attribute('DabinFurniture', 'pbox').to_s)
          pb['ls'] = keep.merge('open' => 6)
          model.start_operation('하부장 설정 적어 두기', true, false, true)
          tg.set_attribute('DabinFurniture', 'pbox', pb.to_json)
          model.commit_operation
        end
        LStep.memo.delete(@sig)
      rescue StandardError => e
        DabinFurniture.log("하부장 단계: 만들기 뒤 적기 오류: #{e.class}: #{e.message}")
      end

      def quad(r, z)
        [[r[0], r[1]], [r[2], r[1]], [r[2], r[3]], [r[0], r[3]]].map { |x, y| world(x, y, z) }
      end

      def label(view, x, y, z, str, col = [20, 40, 90], dy = -8)
        sc = view.screen_coords(world(x, y, z))
        pt = Geom::Point3d.new(sc.x - str.size * 5, sc.y + dy, 0)
        begin
          view.draw_text(pt, str, color: Sketchup::Color.new(*col), size: 12, bold: true)
        rescue StandardError
          view.draw_text(pt, str)
        end
      end

      COL = { 'sink' => [31, 111, 214], 'cook' => [201, 138, 0], 'dish' => [46, 153, 80], 'robo' => [122, 85, 199], 'mang' => [70, 120, 130], 'rice' => [150, 90, 60], 'drawer' => [60, 110, 170] }.freeze unless defined?(COL)

      # 박스 윗면에: 장(파랑) · 멍장(회색) · 뒤에서 여는 코너(보라) · 식탁 자리(살구) · 백판(보라 굵은 선) · 놓은 것
      def draw(view)
        return unless @lay
        z = @box[:h] + 2.0
        view.line_stipple = ''
        # 윗면 색 (상부장과 같게 또렷하게): 진한 파랑 = 구석까지 가는 장 · 연한 파랑 = 다른 장 · 초록 = 코너를 터서 쓰는 장
        main = {}
        (@lay[:corners] || []).each { |c| main[c[:type] == 'two' ? c[:reach] : c[:p]] = true }
        st6 = @ls['open'].to_i == 6 && (@lay[:info].size > 1 || !@lay[:extras].empty?)      # ⑥ 통 선택: 지금 만지는 장만 진하게 (상부장과 같게)
        if st6 then main = {}; main[@ls['leg'].to_i] = true unless @czsel end
        @lay[:info].each do |inf|
          q = inf[:q]
          col = main[inf[:i]] ? [36, 102, 217] : [176, 204, 244]
          view.drawing_color = Sketchup::Color.new(col[0], col[1], col[2], 235)
          view.draw(GL_POLYGON, quad([q[:x0], q[:y0], q[:x1], q[:y1]], z))
          inf[:ends].each_with_index do |t, j|               # 막은 자리(멍장): 회색
            next unless t && t[0] == :blind && (inf[:cuse] || inf[:backopen] || t[2] == :g)
            r = if inf[:hz] then j.zero? ? [q[:x0], q[:y0], q[:x0] + t[1], q[:y1]] : [q[:x1] - t[1], q[:y0], q[:x1], q[:y1]]
                else j.zero? ? [q[:x0], q[:y0], q[:x1], q[:y0] + t[1]] : [q[:x0], q[:y1] - t[1], q[:x1], q[:y1]]
                end
            view.drawing_color = inf[:cuse] || t[2] == :g ? Sketchup::Color.new(86, 190, 150, 240) : Sketchup::Color.new(163, 168, 176, 240)      # 코너장(구석을 터서 씀) = 초록 · 막은 자리 = 회색
            view.draw(GL_POLYGON, quad(r, z + 0.5))
          end
          bk = { 'n' => [q[:x0], q[:y0], q[:x1], q[:y0]], 's' => [q[:x0], q[:y1], q[:x1], q[:y1]], 'w' => [q[:x0], q[:y0], q[:x0], q[:y1]], 'e' => [q[:x1], q[:y0], q[:x1], q[:y1]] }[OPP[q[:front]]]
          if inf[:seat]
            sd = @ls['sd'].to_f
            r = { 'n' => [q[:x0], q[:y0], q[:x1], q[:y0] + sd], 's' => [q[:x0], q[:y1] - sd, q[:x1], q[:y1]], 'w' => [q[:x0], q[:y0], q[:x0] + sd, q[:y1]], 'e' => [q[:x1] - sd, q[:y0], q[:x1], q[:y1]] }[OPP[q[:front]]]
            view.drawing_color = Sketchup::Color.new(233, 176, 106, 240)
            view.draw(GL_POLYGON, quad(r, z + 0.5))
          end
        end
        @lay[:extras].each do |x|
          # 거실 쪽에서 여는 코너장 자리: 보라 면 (선 · 글자 없이 — 카드 그림과 같은 색). ⑥에서 코너장을 고르면 진하게
          view.drawing_color = st6 && @czsel ? Sketchup::Color.new(118, 78, 210, 245) : Sketchup::Color.new(183, 155, 230, 240)
          view.draw(GL_POLYGON, quad([x[:x0], x[:y0], x[:x1], x[:y1]], z + 0.5))
        end
        cs = @lay[:corners] || []                    # 코너 번호 (설정창의 '코너 1 · 코너 2' 와 같은 번호)
        cs.each_with_index { |c, k| label(view, c[:cx], c[:cy], z, "코너 #{k + 1}", [224, 120, 50], -10) } if cs.size > 1 && @ls['open'].to_i == 1
        return unless @ls['open'].to_i == 6          # 통 모습(박스 앞면의 문 모양)은 ⑥ 통 선택에서만 보여 준다
        # 통은 상부장처럼 박스 앞면에 문 모양으로 보여 준다 (윗면에는 선을 긋지 않는다). 만지는 장은 진하게
        zlo = @ls['kick'].to_i == 1 ? 100.0 : 4.0; zhi = @box[:h] - @ls['top_t'].to_f - (%w[knob pull push].include?(@ls['hand'].to_s) ? 4.0 : 30.0)
        @lay[:info].each do |inf|
          t0 = 0.0
          cur = @ls['open'].to_i == 6 && inf[:i] == @ls['leg'].to_i && @lay[:info].size > 1 && !@czsel
          fr = inf[:q][:front]
          (@cells[inf[:i]] || []).each do |m|
            r = cell_rect(inf, t0, m[:w]); t0 += m[:w]
            next if m[:t] == 'void'                          # 빈 자리는 그리지 않는다
            a, b = case fr
                   when 'n' then [[r[0], r[1]], [r[2], r[1]]]
                   when 's' then [[r[0], r[3]], [r[2], r[3]]]
                   when 'w' then [[r[0], r[1]], [r[0], r[3]]]
                   else [[r[2], r[1]], [r[2], r[3]]]
                   end
            n = m[:t] == 'door' ? [m[:dn].to_i, 1].max : (m[:t] == 'sink' ? (@ls['sdn'].to_i == 3 ? 3 : 2) : 1)
            rows = m[:t] == 'cook' ? (@ls['ckn'].to_i == 2 ? 2 : 3) : (m[:t] == 'drawer' ? (@ls['drn'].to_i == 3 ? 3 : 2) : 1)
            c = COL[m[:t]]
            n.times do |k|
              pa = [a[0] + (b[0] - a[0]) * k / n.to_f, a[1] + (b[1] - a[1]) * k / n.to_f]; pb = [a[0] + (b[0] - a[0]) * (k + 1) / n.to_f, a[1] + (b[1] - a[1]) * (k + 1) / n.to_f]
              rows.times do |rw|
                z0 = zlo + (zhi - zlo) * rw / rows.to_f; z1 = zlo + (zhi - zlo) * (rw + 1) / rows.to_f
                fq = [world(pa[0], pa[1], z0), world(pb[0], pb[1], z0), world(pb[0], pb[1], z1), world(pa[0], pa[1], z1)]
                view.drawing_color = c ? Sketchup::Color.new(c[0], c[1], c[2], cur ? 130 : 80) : Sketchup::Color.new(40, 110, 230, cur ? 110 : 45)
                view.draw(GL_POLYGON, fq)
                view.line_width = cur ? 2 : 1
                view.drawing_color = c ? Sketchup::Color.new(*c) : Sketchup::Color.new(30, 90, 200)
                view.draw(GL_LINE_LOOP, fq)
              end
            end
            label(view, (a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0, (zlo + zhi) / 2.0, "#{ITEMS[m[:t]]} #{m[:w].round}", [255, 255, 255]) if c
          end
        end
      rescue StandardError => e
        DabinFurniture.log("하부장 단계 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    # 설정창: 도안 창의 자리(같은 창 · 같은 열쇠)를 그대로 쓴다 — 스페이스로 나가도 창이 그대로 남고, 만들기의 알림 글도 이 창에 뜬다
    module Panel
      PP = DabinFurniture::Plan::Panel unless defined?(PP)

      def self.dlg; PP.instance_variable_get(:@dlg); end
      def self.tool; PP.instance_variable_get(:@tool); end
      def self.mine?(t); PP.mine?(t) && @up ? true : false; end

      def self.push(t)
        d = dlg
        return unless d && d.visible? && tool.equal?(t) && DabinFurniture::Hub.owner == PP.key
        t0 = Time.now
        js = "setS(#{t.lstate.to_json})"
        t1 = Time.now
        d.execute_script(js)
        DabinFurniture.log("하부장 단계: 화면 보내기 #{((t1 - t0) * 1000).round}ms + #{((Time.now - t1) * 1000).round}ms (#{js.size}자)") if Time.now - t0 > 0.15
      rescue StandardError => e
        DabinFurniture.log("하부장 단계: 화면 보내기 오류: #{e.class}: #{e.message}")
      end

      def self.note(msg)
        PP.note(msg)
      end

      def self.html(t)
        HTML.sub('<!--TABS-->') { DabinFurniture::Hub.tabs_html('plan') }.sub('/*STATE*/') { "setS(#{t.lstate.to_json});" }
      end

      def self.show(t)
        PP.instance_variable_set(:@tool, t)
        PP.close
        d = DabinFurniture::Hub.dialog(dialog_title: '가구 - 하부장', preferences_key: PP.key, width: 760, height: 860, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        PP.instance_variable_set(:@dlg, d)
        @up = true
        live = lambda { x = tool; x.is_a?(Tool) && !x.done? ? x : nil }
        d.add_action_callback('plan') { |_c, json| (x = live.call) && (x.wake; x.lstore(json)) }
        d.add_action_callback('step') { |_c, s| (x = live.call) && (x.wake; x.lcmd(s)) }
        d.add_action_callback('jslog') { |_c, m| DabinFurniture.log("하부장 단계 창: #{m.to_s[0, 300]}") }
        d.add_action_callback('tab') do |_c, tb|
          x = live.call
          if tb.to_s =~ /\Arnd:([lr])\z/
            Sketchup.write_default(DICT, "round_#{$1}", DabinFurniture.round?($1) ? 0 : 1)
            x.lstore('{}') if x
          elsif tb.to_s =~ /\Arad:(\d+)\z/
            Sketchup.write_default(DICT, 'round_rad', $1.to_f) if DabinFurniture::ROUND_RADS.include?($1.to_f)
            x.lstore('{}') if x
          else
            DabinFurniture::Hub.switch(tb)
          end
        end
        d.add_action_callback('space') { |_c| DabinFurniture::Hub.space }
        d.add_action_callback('apply') { |_c| (x = live.call) && x.commit }
        d.add_action_callback('cancel') { |_c| (x = tool) && x.cancel }
        d.set_html(html(t))
        d.set_on_closed { x = tool; x.closed if x }
        DabinFurniture::Hub.present(d)
      rescue StandardError => e
        DabinFurniture.log("하부장 단계 설정창 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end

      remove_const(:HTML) if const_defined?(:HTML)
      HTML = <<-'HTML'
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{overflow-y:auto}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.line{display:flex;align-items:center;gap:8px;margin-bottom:8px}.line:last-child{margin-bottom:0}
.line>b{font-weight:normal;color:#4a5564;white-space:nowrap}
.num{min-width:44px;text-align:center;font-weight:bold;font-size:15px}
.step{border:1px solid #d6dae0;border-radius:10px;padding:8px 10px;margin:6px 8px;background:#fff}
.sth{font-weight:bold;font-size:14px;cursor:pointer}.sth i{display:inline-block;width:22px;height:22px;line-height:22px;border-radius:11px;background:#1f64d6;color:#fff;text-align:center;font-style:normal;margin-right:8px}
.step.open .sth{margin-bottom:8px}.step:not(.open){background:#f6f8fb}.step:not(.open) .sth i{background:#9aa6b8}
.sum{font-weight:normal;color:#1857c2;font-size:12.5px;margin-left:10px}.tip{font-size:12px;color:#5d6877;margin-bottom:6px;line-height:1.5}
.nx{margin-left:auto;border:1px solid #1f64d6;background:#fff;color:#1f64d6;border-radius:16px;padding:6px 14px;font-family:inherit;font-size:13px;font-weight:bold;cursor:pointer}
.cards{display:flex;gap:8px;flex-wrap:wrap}.card{border:1px solid #d6dae0;border-radius:8px;padding:6px 8px;cursor:pointer;background:#fafafa;width:150px;text-align:center}
.card.on{border:2px solid #e07832;background:#fff7f0}.card.off{opacity:.5;cursor:default}#cn .card svg,#fin .card svg,#kick .card svg,#hand .card svg{width:100%;height:auto;display:block}.card b{display:block;font-size:12.5px;margin-top:4px}.card span{font-size:11px;color:#5d6877;line-height:1.5;display:block}.card img{width:120px;height:80px;object-fit:contain}
.ib{border:2px solid #9aa6b8;background:#fff;border-radius:9px;padding:8px 14px;font-family:inherit;font-size:14px;font-weight:bold;cursor:pointer}
.ib.on{color:#fff}.ib small{font-weight:normal;font-size:11px;margin-left:4px}
.lst{font-size:12.5px;line-height:2.2}.mv{border:1px solid #cfd6e0;background:#fff;border-radius:6px;padding:2px 9px;margin-left:4px;font-size:12px;cursor:pointer}.lst u{text-decoration:none;color:#c33;cursor:pointer;margin-left:10px}.lst i{display:inline-block;width:10px;height:10px;border-radius:5px;margin-right:6px}
.cn{border:1px solid #e3e7ee;border-radius:8px;padding:6px 8px;margin-bottom:6px}.cn>b{display:block;margin-bottom:5px;font-size:12.5px}
#hint{margin:6px 10px;font-size:12.5px;color:#d03a2e;font-weight:bold;min-height:16px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:4px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.hubpick .rndside{display:none}.hubtabs .epside{display:none}
svg text{font-family:'Malgun Gothic','Segoe UI',sans-serif}
</style></head><body>
<!--TABS-->
<div class="head">하부장<span id="size"></span></div>
<div class="step" id="st1"><div class="sth" onclick="go(1)"><i>1</i>자리 · 코너<span class="sum" id="s1"></span></div><div id="b1">
  <div class="tip">위에서 본 모습 — 실제 박스와 같은 방향입니다 (굵은 회색 = 벽 · 파란 띠 = 문 · 빨간 점 = 경첩). 그림을 눌러 고릅니다.</div>
  <div id="top1" style="display:none"></div><div id="cn"></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(2)">다음 ▼</button></div></div></div>
<div class="step" id="st2"><div class="sth" onclick="go(2)"><i>2</i>상판 두께<span class="sum" id="s2"></span></div><div id="b2">
  <div class="tip">옆에서 본 모습 (왼쪽이 벽 · 오른쪽이 문)</div>
  <div style="display:flex;gap:16px;align-items:center"><div id="side2"></div><div class="line"><div class="chips"><button onclick="tt(-1)">−</button><span class="num" id="ttv"></span><button onclick="tt(1)">+</button></div></div></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(3)">다음 ▼</button></div></div></div>
<div class="step" id="st3"><div class="sth" onclick="go(3)"><i>3</i>양쪽 마감<span class="sum" id="s3"></span></div><div id="b3">
  <div class="tip">코너 쪽은 자동으로 빠집니다 · 벽에 닿는 끝에도 EP · 서라운딩은 섭니다 (상판 내림은 트인 끝에만)</div>
  <div class="tip">위: 위에서 자른 모습 · 아래: 앞에서 본 끝</div><div class="cards" id="fin"></div>
  <div class="line" style="margin-top:8px"><b>끝 라운드</b><div class="chips" id="rnd"></div><button class="nx" onclick="go(4)">다음 ▼</button></div></div></div>
<div class="step" id="st4"><div class="sth" onclick="go(4)"><i>4</i>걸레받이<span class="sum" id="s4"></span></div><div id="b4">
  <div class="tip">옆에서 본 모습 (오른쪽이 벽 · 왼쪽이 문)</div><div class="cards" id="kick"></div><div class="line" id="czrow" style="margin-top:8px"><b>거실 쪽에서 여는 멍장의 걸레받이</b><div class="chips" id="czk"></div></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(5)">다음 ▼</button></div></div></div>
<div class="step" id="st5"><div class="sth" onclick="go(5)"><i>5</i>손잡이<span class="sum" id="s5"></span></div><div id="b5">
  <div class="tip">옆에서 본 문 윗부분 (왼쪽이 앞 · 상판과 문은 일직선)</div><div class="cards" id="hand"></div>
  <div class="tip" style="margin:6px 0 0"><span style="display:inline-block;width:26px;height:4px;background:#c0392b;vertical-align:middle;margin-right:6px"></span>손가락이 들어가는 길 &nbsp; <span style="display:inline-block;width:26px;height:9px;background:#c8ad84;border:1px solid #7a5f3a;vertical-align:middle;margin:0 6px 0 10px"></span>보강목 (앞 · 뒤) — 상판은 옆판 윗날과 보강목 위에 얹힙니다</div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(6)">다음 ▼</button></div></div></div>
<div class="step" id="st6"><div class="sth" onclick="go(6)"><i>6</i>통 선택 · 나누기<span class="sum" id="s6"></span></div><div id="b6">
  <div class="line" id="legrow"><b>만질 장</b><div class="chips" id="legs6"></div><span class="tip" style="margin:0">안 만진 장은 자동으로 채워집니다 · 만들기 한 번에 다 만듭니다</span></div>
  <div id="czopt" style="display:none;background:#f3f6fb;border:1px solid #d5dbe4;border-radius:8px;padding:8px 10px;margin-bottom:8px"></div>
  <div id="pic6"></div>
  <div class="line" style="margin-top:8px;flex-wrap:wrap"><div class="chips" id="ibs"></div></div>
  <div class="tip">싱크볼 · 인덕션 · 식세기 · 로청장 · 망장 · 밥솥장 · 서랍장은 한 번 더 누르면 빠집니다 (통을 눌러 두면 그 오른쪽에 들어갑니다)</div>
  <div id="opt6"></div></div></div>
<div id="hint"></div>
<div class="foot"><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="sketchup.apply()">만들기</button></div>
<script>
var SEL=-1,SELL=-1,DRAG=-1,DX=0,CX=[],CZV=false,SHOW='';
document.addEventListener('keydown',function(e){if((e.key=='Delete'||e.key=='Backspace')&&S&&S.ls.open==6&&SEL>=0){e.preventDefault();var k=SEL;SEL=-1;sketchup.step('rm:'+k);}});
var S=null,COL={sink:'#1f6fd6',cook:'#c98a00',dish:'#2e9950',robo:'#7a55c7',mang:'#467882'},BG={sink:'#d6e9ff',cook:'#ffe9b8',dish:'#dff3e4',robo:'#e8def8',mang:'#dcecef'};
function el(i){return document.getElementById(i);}
function snd(o){sketchup.plan(JSON.stringify(o));}
function go(n){snd({open:n});}
function planSelect(){}
function planUndo(){}
function rotS(s){
  var m=s.rot||[1,0,0,1];if(m[0]==1&&m[3]==1)return s;
  function P(x,y){return [m[0]*x+m[1]*y,m[2]*x+m[3]*y];}
  function RC(a,b,c,d){var p=P(a,b),q=P(c,d);return [Math.min(p[0],q[0]),Math.min(p[1],q[1]),Math.max(p[0],q[0]),Math.max(p[1],q[1])];}
  var V={n:[0,-1],s:[0,1],e:[1,0],w:[-1,0]};
  function F(f){if(!V[f])return f;var p=P(V[f][0],V[f][1]);return p[0]>0.5?'e':(p[0]<-0.5?'w':(p[1]>0.5?'s':'n'));}
  function Z(z){var r=RC(z.x0,z.y0,z.x1,z.y1);z.x0=r[0];z.y0=r[1];z.x1=r[2];z.y1=r[3];if(z.front)z.front=F(z.front);if(z.blind)z.blind=z.blind.map(function(b){return RC(b[0],b[1],b[2],b[3]);});}
  s.poly=s.poly.map(function(p){return P(p[0],p[1]);});
  (s.zones||[]).forEach(Z);(s.extras||[]).forEach(Z);(s.items||[]).forEach(Z);
  (s.corners||[]).forEach(function(c){var p=P(c.cx,c.cy);c.cx=p[0];c.cy=p[1];(c.opts||[]).forEach(function(o){o.zones.forEach(Z);o.extras.forEach(Z);});});
  return s;
}
function setS(s){S=rotS(s);try{render();}catch(e){if(window.sketchup&&sketchup.jslog)sketchup.jslog('render '+e.message);}}
function pc(k,v){var o={};o[k]=v;snd({ch:o});}
function tt(d){var i=S.tops.indexOf(S.ls.top_t)+d;if(i<0||i>=S.tops.length)return;snd({top_t:S.tops[i]});}
function sd(d){snd({sd:(S.ls.sd||300)+d});}
function topv(W,H,items,D){
  var mini=D?true:false;D=D||S;var SD=D.sd||S.ls.sd||300;
  var xs=S.poly.map(function(p){return p[0];}),ys=S.poly.map(function(p){return p[1];});
  var x0=Math.min.apply(null,xs),x1=Math.max.apply(null,xs),y0=Math.min.apply(null,ys),y1=Math.max.apply(null,ys);
  var k=Math.min((W-36)/(x1-x0),(H-36)/(y1-y0)),ox=(W-(x1-x0)*k)/2,oy=(H-(y1-y0)*k)/2;
  function X(x){return (ox+(x-x0)*k).toFixed(1);}function Y(y){return (oy+(y-y0)*k).toFixed(1);}
  function R(a,b,c,d,f,st,ex){return '<rect x="'+X(a)+'" y="'+Y(b)+'" width="'+((c-a)*k).toFixed(1)+'" height="'+((d-b)*k).toFixed(1)+'" fill="'+f+'" stroke="'+(st||'none')+'" '+(ex||'')+'/>';}
  var o='<svg width="'+W+'" height="'+H+'" viewBox="0 0 '+W+' '+H+'">';
  D.zones.forEach(function(z){
    o+=R(z.x0,z.y0,z.x1,z.y1,'#d6e9ff','#1f6fd6');
    (z.blind||[]).forEach(function(b){o+=R(b[0],b[1],b[2],b[3],'#c9cdd3','#8a9099');});
    var bs={n:'s',s:'n',e:'w',w:'e'}[z.front],sdp=SD;
    if(z.seat){var r={n:[z.x0,z.y0,z.x1,z.y0+sdp],s:[z.x0,z.y1-sdp,z.x1,z.y1],w:[z.x0,z.y0,z.x0+sdp,z.y1],e:[z.x1-sdp,z.y0,z.x1,z.y1]}[bs];o+=R(r[0],r[1],r[2],r[3],'#f1d3a6','#c98a3c');}
    else if(z.back){var g={n:[z.x0,z.y0,z.x1,z.y0],s:[z.x0,z.y1,z.x1,z.y1],w:[z.x0,z.y0,z.x0,z.y1],e:[z.x1,z.y0,z.x1,z.y1]}[bs];o+='<line x1="'+X(g[0])+'" y1="'+Y(g[1])+'" x2="'+X(g[2])+'" y2="'+Y(g[3])+'" stroke="#7a55c7" stroke-width="4"/>';}
    var cx=(z.x0+z.x1)/2,cy=(z.y0+z.y1)/2,ar={n:[0,-1],s:[0,1],e:[1,0],w:[-1,0]}[z.front],hx=ar[0]?(z.x1-z.x0)/2:0,hy=ar[1]?(z.y1-z.y0)/2:0;
    var px=+X(cx+ar[0]*hx),py=+Y(cy+ar[1]*hy);
    o+='<path d="M'+(px-ar[1]*6-ar[0]*9)+','+(py-ar[0]*6-ar[1]*9)+' L'+(px+ar[1]*6-ar[0]*9)+','+(py+ar[0]*6-ar[1]*9)+' L'+(px-ar[0]*1)+','+(py-ar[1]*1)+' Z" fill="#1f6fd6"/>';
    if(!items&&!mini){var vt=(z.y1-z.y0)>(z.x1-z.x0);o+='<text x="'+X(cx)+'" y="'+(+Y(cy)+4)+'" text-anchor="middle" font-size="11" fill="#17479e"'+(vt?' transform="rotate(-90 '+X(cx)+' '+Y(cy)+')"':'')+'>'+z.name+'</text>';}
  });
  D.extras.forEach(function(z){o+=R(z.x0,z.y0,z.x1,z.y1,'#e3d6fb','#7a55c7');var cx=(z.x0+z.x1)/2,cy=(z.y0+z.y1)/2;if(items)o+='<text x="'+X(cx)+'" y="'+(+Y(cy)+4)+'" text-anchor="middle" font-size="10" fill="#5a36a8">뒤에서 엶</text>';});
  var n=S.poly.length;
  for(var i=0;i<n;i++){var a=S.poly[i],b=S.poly[(i+1)%n];o+='<line x1="'+X(a[0])+'" y1="'+Y(a[1])+'" x2="'+X(b[0])+'" y2="'+Y(b[1])+'" stroke="'+(S.walls[i]?'#222':'#e07a10')+'" stroke-width="'+(S.walls[i]?5:1.5)+'" stroke-linecap="square"/>';}
  if(mini)return o+'</svg>';
  if(items)S.items.forEach(function(t){o+=R(t.x0,t.y0,t.x1,t.y1,BG[t.t],COL[t.t],'stroke-width="2" rx="3"');o+='<text x="'+X((t.x0+t.x1)/2)+'" y="'+(+Y((t.y0+t.y1)/2)+4)+'" text-anchor="middle" font-size="11" font-weight="bold" fill="'+COL[t.t]+'">'+t.name+'</text>';});
  else S.corners.forEach(function(c,i){o+='<circle cx="'+X(c.cx)+'" cy="'+Y(c.cy)+'" r="9" fill="#e07832"/><text x="'+X(c.cx)+'" y="'+(+Y(c.cy)+4)+'" text-anchor="middle" font-size="11" font-weight="bold" fill="#fff">'+(i+1)+'</text>';});
  return o+'</svg>';
}
function cardv(D,q,md){
  var W=206,H=160,P=30,xs=S.poly.map(function(p){return p[0];}),ys=S.poly.map(function(p){return p[1];});
  var x0=Math.min.apply(null,xs),x1=Math.max.apply(null,xs),y0=Math.min.apply(null,ys),y1=Math.max.apply(null,ys);
  H=Math.round(Math.min(250,Math.max(160,2*P+(W-2*P)*(y1-y0)/(x1-x0))));      // 세로로 긴 모양이면 그림도 세로로 길게
  var k=Math.min((W-2*P)/(x1-x0),(H-2*P)/(y1-y0)),ox=(W-(x1-x0)*k)/2,oy=(H-(y1-y0)*k)/2;
  function X(x){return ox+(x-x0)*k;}function Y(y){return oy+(y-y0)*k;}
  function R(a,b,c,d,f,st,sw){return '<rect x="'+X(a).toFixed(1)+'" y="'+Y(b).toFixed(1)+'" width="'+((c-a)*k).toFixed(1)+'" height="'+((d-b)*k).toFixed(1)+'" fill="'+f+'" stroke="'+st+'" stroke-width="'+(sw||1)+'"/>';}
  function T(x,y,t,c,sz,b){return '<text x="'+x.toFixed(1)+'" y="'+(y+3.5).toFixed(1)+'" text-anchor="middle" font-size="'+(sz||10)+'" fill="'+(c||'#7a8494')+'"'+(b?' font-weight="bold"':'')+'>'+t+'</text>';}
  var OP={n:'s',s:'n',e:'w',w:'e'},N={n:[0,-1],s:[0,1],e:[1,0],w:[-1,0]};
  function edge(z,sd){return {n:[z.x0,z.y0,z.x1,z.y0],s:[z.x0,z.y1,z.x1,z.y1],w:[z.x0,z.y0,z.x0,z.y1],e:[z.x1,z.y0,z.x1,z.y1]}[sd];}
  // 문: 그 변 바깥에 붙는 얇은 파란 네모 + 빨간 경첩 점
  function door(g,sd,lab){var n=N[sd],hz=n[1]!=0,a=hz?X(g[0])+2:Y(g[1])+2,b=hz?X(g[2])-2:Y(g[3])-2,c=hz?Y(g[1])+n[1]*2:X(g[0])+n[0]*2,t=4;
    if(b-a<6)return '';
    var r=hz?'<rect x="'+a.toFixed(1)+'" y="'+(n[1]>0?c:c-t).toFixed(1)+'" width="'+(b-a).toFixed(1)+'" height="'+t+'" fill="#fff" stroke="#1f64d6" stroke-width="1.3"/>':'<rect x="'+(n[0]>0?c:c-t).toFixed(1)+'" y="'+a.toFixed(1)+'" width="'+t+'" height="'+(b-a).toFixed(1)+'" fill="#fff" stroke="#1f64d6" stroke-width="1.3"/>';
    r+=hz?'<circle cx="'+a.toFixed(1)+'" cy="'+(c+n[1]*2).toFixed(1)+'" r="3" fill="#c0392b"/>':'<circle cx="'+(c+n[0]*2).toFixed(1)+'" cy="'+a.toFixed(1)+'" r="3" fill="#c0392b"/>';
    if(lab)r+=hz?T((a+b)/2,c+n[1]*15,lab,'#1f64d6',9.5):T(c+n[0]*20,(a+b)/2,lab,'#1f64d6',9.5);
    return r;}
  var o='<svg width="'+W+'" height="'+H+'" viewBox="0 0 '+W+' '+H+'"><rect x="0" y="0" width="'+W+'" height="'+H+'" rx="8" fill="#eff1f4"/>';
  var n=S.poly.length;
  for(var i=0;i<n;i++){if(!S.walls[i])continue;var a=S.poly[i],b=S.poly[(i+1)%n],mx=(a[0]+b[0])/2,my=(a[1]+b[1])/2,hz=Math.abs(a[1]-b[1])<0.5;
    var dx=hz?0:(mx<(x0+x1)/2?-4:4),dy=hz?(my<(y0+y1)/2?-4:4):0;
    o+='<line x1="'+(X(a[0])+dx-(hz?0:0)).toFixed(1)+'" y1="'+(Y(a[1])+dy).toFixed(1)+'" x2="'+(X(b[0])+dx).toFixed(1)+'" y2="'+(Y(b[1])+dy).toFixed(1)+'" stroke="#777" stroke-width="7" stroke-linecap="square"/>';}
  var boxes=[];
  D.zones.forEach(function(z){
    boxes.push(z);
    o+=R(z.x0,z.y0,z.x1,z.y1,'#fbfbf8','#9aa0a8');
    var hz=z.front=='n'||z.front=='s',lo=hz?z.x0:z.y0,hi=hz?z.x1:z.y1;
    (z.blind||[]).forEach(function(b){if(md=='use'){o+=R(b[0],b[1],b[2],b[3],'#bfe8d4','#2a9d6e',2);o+=T(X((b[0]+b[2])/2),Y((b[1]+b[3])/2),'코너장','#17734d',9.5,true);}else{o+=R(b[0],b[1],b[2],b[3],'#e1e3e8','#9aa0a8');
      o+='<line x1="'+X(b[0]).toFixed(1)+'" y1="'+Y(b[1]).toFixed(1)+'" x2="'+X(b[2]).toFixed(1)+'" y2="'+Y(b[3]).toFixed(1)+'" stroke="#aeb3bb"/><line x1="'+X(b[2]).toFixed(1)+'" y1="'+Y(b[1]).toFixed(1)+'" x2="'+X(b[0]).toFixed(1)+'" y2="'+Y(b[3]).toFixed(1)+'" stroke="#aeb3bb"/>';}
      if(hz){if(Math.abs(b[0]-z.x0)<1)lo=b[2];else hi=b[0];}else{if(Math.abs(b[1]-z.y0)<1)lo=b[3];else hi=b[1];}});
    var bs=OP[z.front],nb=N[bs],sd=D.sd||300;
    if(z.seat){var r={n:[z.x0,z.y0,z.x1,z.y0+sd],s:[z.x0,z.y1-sd,z.x1,z.y1],w:[z.x0,z.y0,z.x0+sd,z.y1],e:[z.x1-sd,z.y0,z.x1,z.y1]}[bs];
      o+=R(r[0],r[1],r[2],r[3],'#fde3c8','#e07832',1.5);
      var cxm=X((r[0]+r[2])/2),cym=Y((r[1]+r[3])/2);o+=T(cxm,cym,'식탁','#b85a18',9.5,true);
      var g=edge(z,bs);[0.33,0.67].forEach(function(t){var px=X(g[0]+(g[2]-g[0])*t)+nb[0]*11,py=Y(g[1]+(g[3]-g[1])*t)+nb[1]*11;o+='<circle cx="'+px.toFixed(1)+'" cy="'+py.toFixed(1)+'" r="6.5" fill="#fff" stroke="#8a9099"/>';});}
    else if(z.back){var g2=edge(z,bs);o+='<line x1="'+(X(g2[0])+nb[0]*2).toFixed(1)+'" y1="'+(Y(g2[1])+nb[1]*2).toFixed(1)+'" x2="'+(X(g2[2])+nb[0]*2).toFixed(1)+'" y2="'+(Y(g2[3])+nb[1]*2).toFixed(1)+'" stroke="#7a55c7" stroke-width="3.5"/>';
      o+=T(X((g2[0]+g2[2])/2)+nb[0]*(nb[0]?16:0),Y((g2[1]+g2[3])/2)+nb[1]*11,'백판','#7a55c7',9);}
    var f=edge(z,z.front);if(hz){f[0]=lo;f[2]=hi;}else{f[1]=lo;f[3]=hi;}
    o+=door(f,z.front,'');
    var tx=X(hz?(lo+hi)/2:(z.x0+z.x1)/2),ty=Y(hz?(z.y0+z.y1)/2:(lo+hi)/2)+(z.seat?nb[1]*-0:0);
    if(!z.seat)o+='<text x="'+tx.toFixed(1)+'" y="'+(ty+3.5).toFixed(1)+'" text-anchor="middle" font-size="9.5" fill="#7a8494"'+(hz?'':' transform="rotate(-90 '+tx.toFixed(1)+' '+ty.toFixed(1)+')"')+'>'+z.name+'</text>';
  });
  D.extras.forEach(function(z){boxes.push(z);o+=R(z.x0,z.y0,z.x1,z.y1,'#bfe8d4','#2a9d6e',2);o+=T(X((z.x0+z.x1)/2),Y((z.y0+z.y1)/2),md=='cz'?'코너장':'멍장','#17734d',md=='cz'?9:10,true);if(md!='cz')o+=door(edge(z,z.front),z.front,'문(뒤)');});
  // 주방 쪽: 테두리 네모 안에서 장이 없는 빈 곳
  var cs=[[(x0+x1)/2,(y0+y1)/2],[x0+(x1-x0)*0.3,y0+(y1-y0)*0.7],[x0+(x1-x0)*0.7,y0+(y1-y0)*0.7],[x0+(x1-x0)*0.3,y0+(y1-y0)*0.3],[x0+(x1-x0)*0.7,y0+(y1-y0)*0.3]];
  for(var j=0;j<cs.length;j++){var c=cs[j],hit=boxes.some(function(b){return c[0]>b.x0-150&&c[0]<b.x1+150&&c[1]>b.y0-150&&c[1]<b.y1+150;});if(!hit){o+=T(X(c[0]),Y(c[1]),'주방 쪽','#7a8494',10);break;}}
  if(q&&q.type=='one'){var pz=null;D.zones.forEach(function(z){if(z.name==q.pn)pz=z;});
    if(pz){var b2=OP[pz.front],m=N[b2],g3=edge(pz,b2);o+=T(X((g3[0]+g3[2])/2)+m[0]*(pz.seat?40:(pz.back?42:30)),Y((g3[1]+g3[3])/2)+m[1]*(pz.seat?24:(pz.back?23:19)),'거실 쪽','#7a8494',9.5);}}
  return o+'</svg>';
}
// 제안 그림 그대로의 코너 그림 (200×200 좌표에 그려 두고, 실제 박스 방향에 맞춰 뒤집거나 눕힌다 — 글자는 늘 바로 선다)
// 코너 방식 카드의 작은 그림: 박스 윗면에 칠해지는 색 그대로 (진한 파랑 = 구석까지 가는 장 · 연한 파랑 = 다른 장 · 보라 = 뒤에서 여는 멍장 · 주황 = 식탁 · 초록 = 코너를 터서 씀 · 회색 = 막음)
function ico(kind,tf){
  var Z=100,o='<svg width="150" height="96" viewBox="-25 2 150 96">';
  function P(x,y){if(tf.t){var q=x;x=y;y=q;}if(tf.fx)x=Z-x;if(tf.fy)y=Z-y;return [x,y];}
  function R(a,b,c,d,f,st){var p=P(a,b),q=P(c,d);return '<rect x="'+Math.min(p[0],q[0])+'" y="'+Math.min(p[1],q[1])+'" width="'+Math.abs(p[0]-q[0])+'" height="'+Math.abs(p[1]-q[1])+'" fill="'+f+'" stroke="'+(st||'#1846b8')+'" stroke-width="1"/>';}
  var DK='#2466d9',LT='#b3cdf3',PU='#b79be6',OG='#e9b06a',GN='#7dcfae',GY='#a3a8b0',WL='#777';
  if(kind=='long'||kind=='short'||kind=='use'){        // 기준: 긴 장이 가로(위) · 짧은 장이 세로(왼쪽) · 구석이 왼쪽 위 · 벽이 위와 왼쪽
    o+=R(4,4,96,9,WL,WL)+R(4,4,9,84,WL,WL);
    if(kind=='long')o+=R(9,9,96,36,DK)+R(9,36,36,84,LT);
    else if(kind=='short')o+=R(9,9,36,84,DK)+R(36,9,96,36,LT);
    else o+=R(9,9,96,36,GN,'#3d9a78')+R(9,36,36,84,GN,'#3d9a78');
  }else{                                             // 기준: 벽 쪽 장이 세로(오른쪽) · 뒤가 트인 장이 가로(아래) · 구석이 오른쪽 아래 · 벽이 오른쪽
    o+=R(91,4,96,66,WL,WL);
    o+=R(64,4,91,66,LT);
    if(kind=='rear')o+=R(4,66,64,92,DK)+R(64,66,91,92,PU,'#7f5fc4');
    else if(kind=='seat')o+=R(4,66,64,80,DK)+R(4,80,64,92,OG,'#b8802f')+R(64,66,91,92,PU,'#7f5fc4');
    else if(kind=='front')o+=R(4,66,64,92,DK)+R(64,66,91,92,GN,'#3d9a78');
    else o+=R(4,66,64,92,DK)+R(64,66,91,92,GY,'#6f7780');
  }
  return o+'</svg>';
}
// 코너 방식 카드: 그 방식을 골랐을 때 박스 윗면에 칠해지는 색 그대로 (박스 전체 · 실제 방향)
function mini(D,ci){
  var W=150,H=96,xs=S.poly.map(function(p){return p[0];}),ys=S.poly.map(function(p){return p[1];});
  var x0=Math.min.apply(null,xs),x1=Math.max.apply(null,xs),y0=Math.min.apply(null,ys),y1=Math.max.apply(null,ys);
  var k=Math.min((W-22)/(x1-x0),(H-22)/(y1-y0)),ox=(W-(x1-x0)*k)/2,oy=(H-(y1-y0)*k)/2;
  function X(x){return ox+(x-x0)*k;}function Y(y){return oy+(y-y0)*k;}
  function R(r,f,st){return '<rect x="'+X(r[0]).toFixed(1)+'" y="'+Y(r[1]).toFixed(1)+'" width="'+((r[2]-r[0])*k).toFixed(1)+'" height="'+((r[3]-r[1])*k).toFixed(1)+'" fill="'+f+'" stroke="'+st+'" stroke-width="0.8"/>';}
  var o='<svg width="'+W+'" height="'+H+'" viewBox="0 0 '+W+' '+H+'">',n=S.poly.length,sd=D.sd||300;
  for(var i=0;i<n;i++){if(!S.walls[i])continue;var a=S.poly[i],b=S.poly[(i+1)%n],hz=Math.abs(a[1]-b[1])<0.5,dx=hz?0:((a[0]+b[0])/2<(x0+x1)/2?-3:3),dy=hz?((a[1]+b[1])/2<(y0+y1)/2?-3:3):0;
    o+='<line x1="'+(X(a[0])+dx).toFixed(1)+'" y1="'+(Y(a[1])+dy).toFixed(1)+'" x2="'+(X(b[0])+dx).toFixed(1)+'" y2="'+(Y(b[1])+dy).toFixed(1)+'" stroke="#777" stroke-width="5" stroke-linecap="square"/>';}
  D.zones.forEach(function(z){
    o+=R([z.x0,z.y0,z.x1,z.y1],z.main?'#2466d9':'#b0ccf4','#1846b8');
    if(z.cuse||z.bo)(z.blind||[]).forEach(function(b){o+=z.cuse?R(b,'#56be96','#3d9a78'):R(b,'#a3a8b0','#6f7780');});      // (긴 장 · 짧은 장이 구석까지: 구석도 그 장의 통이라 그 장 색 그대로)
    if(z.seat){var bs={n:'s',s:'n',e:'w',w:'e'}[z.front];o+=R({n:[z.x0,z.y0,z.x1,z.y0+sd],s:[z.x0,z.y1-sd,z.x1,z.y1],w:[z.x0,z.y0,z.x0+sd,z.y1],e:[z.x1-sd,z.y0,z.x1,z.y1]}[bs],'#e9b06a','#b8802f');}
  });
  (D.extras||[]).forEach(function(z){o+=R([z.x0,z.y0,z.x1,z.y1],'#b79be6','#7f5fc4');});
  // 코너 번호: 이 카드가 정하는 코너는 주황, 다른 코너는 흰 바탕
  if(S.corners.length>1)S.corners.forEach(function(c,i){var on=i==ci,cx=Math.max(8,Math.min(W-8,X(c.cx))),cy=Math.max(8,Math.min(H-8,Y(c.cy)));o+='<circle cx="'+cx.toFixed(1)+'" cy="'+cy.toFixed(1)+'" r="'+(on?8:6.5)+'" fill="'+(on?'#e07832':'#fff')+'" stroke="#e07832" stroke-width="1.2"/><text x="'+cx.toFixed(1)+'" y="'+(cy+3.6).toFixed(1)+'" text-anchor="middle" font-size="'+(on?11:9.5)+'" font-weight="bold" fill="'+(on?'#fff':'#e07832')+'">'+(i+1)+'</text>';});
  return o+'</svg>';
}
function sch(kind,tf,free){
  var Z=200,o='<svg width="206" height="206" viewBox="-3 -3 206 206"><rect x="-3" y="-3" width="206" height="206" rx="8" fill="#eff1f4"/>';
  function P(x,y){if(tf.t){var q=x;x=y;y=q;}if(tf.fx)x=Z-x;if(tf.fy)y=Z-y;return [x,y];}
  function R(a,b,c,d,f,st,sw,ex){var p=P(a,b),q=P(c,d);return '<rect x="'+Math.min(p[0],q[0])+'" y="'+Math.min(p[1],q[1])+'" width="'+Math.abs(p[0]-q[0])+'" height="'+Math.abs(p[1]-q[1])+'" fill="'+f+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||1)+'" '+(ex||'')+'/>';}
  function PG(pts,f,st,sw){return '<polygon points="'+pts.map(function(q){var p=P(q[0],q[1]);return p[0]+','+p[1];}).join(' ')+'" fill="'+f+'" stroke="'+st+'" stroke-width="'+(sw||1)+'"/>';}
  function C(x,y,r,f,st){var p=P(x,y);return '<circle cx="'+p[0]+'" cy="'+p[1]+'" r="'+r+'" fill="'+f+'" stroke="'+(st||'none')+'"/>';}
  function LN(a,b,c,d,st){var p=P(a,b),q=P(c,d);return '<line x1="'+p[0]+'" y1="'+p[1]+'" x2="'+q[0]+'" y2="'+q[1]+'" stroke="'+st+'"/>';}
  function T(x,y,t,c,sz,b){var p=P(x,y);return '<text x="'+p[0]+'" y="'+(p[1]+3.5)+'" text-anchor="middle" font-size="'+(sz||9.5)+'" fill="'+(c||'#7a8494')+'"'+(b?' font-weight="bold"':'')+'>'+t+'</text>';}
  var WH='#fbfbf8',GS='#9aa0a8',BL='#1f64d6',GR='#2a9d6e',RD='#c0392b';
  function D(a,b,c,d){return R(a,b,c,d,'#fff',BL,1.3);}
  if(kind=='rear'||kind=='seat'||kind=='cz'||kind=='block'){                 // 가. 한쪽만 벽: 벽 쪽 장(세로) + 뒤가 트인 장(가로, 아래쪽이 거실)
    if(!free)o+=R(8,8,178,18,'#777')+R(168,8,178,172,'#777');
    var wy=kind=='cz'?86:116,px=kind=='cz'?84:126;
    o+=R(126,22,168,wy,WH,GS)+T(147,58,'벽 쪽',null,9.5)+T(147,70,'장',null,9.5);
    if(kind=='seat'){o+=R(20,116,126,140,WH,GS)+T(73,128,'수납 (주방 쪽 문)','#4a5564',8.5)+R(20,140,126,166,'#fde3c8','#e07832',1.5)+T(73,153,'식탁 (의자 자리)','#b85a18',8.5,true)+C(48,180,8,'#fff','#8a9099')+C(98,180,8,'#fff','#8a9099');}
    else o+=R(20,116,px,166,WH,GS);
    if(kind=='cz'){o+=PG([[84,116],[126,116],[126,86],[168,86],[168,166],[84,166]],'#bfe8d4',GR,2)+T(140,141,'코너장','#17734d',10,true);
      o+=D(121,24,125,84)+C(123,22,3.2,RD)+D(22,111,82,115)+C(20,113,3.2,RD)+D(86,111,120,115)+D(121,88,125,110)+C(84,113,3.2,RD)+C(123,86,3.2,RD);}
    else{o+=D(121,24,125,114)+C(123,22,3.2,RD)+D(22,111,120,115)+C(20,113,3.2,RD);}
    if(kind=='rear'||kind=='seat'){o+=R(126,116,168,166,'#bfe8d4',GR,2)+T(147,141,'멍장','#17734d',10,true)+D(128,168,166,172)+C(168,170,3.2,RD)+T(147,184,'문 (뒤)',BL,9.5);}
    if(kind=='block'){o+=R(126,116,168,166,'#e1e3e8',GS)+LN(126,116,168,166,'#aeb3bb')+LN(168,116,126,166,'#aeb3bb')+R(20,168,168,172,'#cfc6f3','#7a55c7')+T(147,184,'백판','#7a55c7',9.5,true);}
    o+=T(66,60,'주방 쪽',null,10)+T(kind=='seat'?73:70,kind=='seat'?197:190,kind=='seat'?'거실 쪽':'거실 쪽 (뒤가 트임)',null,9.5);
  }else{                                                                     // 나. 양쪽 다 벽: 긴 장(가로, 위) + 짧은 장(세로, 왼쪽)
    o+=R(8,8,196,18,'#777')+R(8,8,18,190,'#777');
    if(kind=='long'){o+=R(122,22,192,62,WH,GS)+T(157,42,'옆 통')+R(22,70,62,180,WH,GS)+T(42,125,'옆 장')+R(22,62,62,66,'#cfc6f3','#7a55c7')+R(22,22,122,62,'#dce8fb',BL,2)+T(72,42,'코너 통',BL,10,true);
      o+=D(64,64,92,68)+D(94,64,122,68)+D(124,64,190,68)+C(64,66,3.2,RD)+C(122,66,3.2,RD)+T(78,80,'문 1',BL,9)+T(108,80,'문 2',BL,9)+R(64,72,68,178,'#fff','#b9c8e6');}
    else if(kind=='short'){o+=R(70,22,192,62,WH,GS)+T(131,42,'옆 장')+R(22,122,62,180,WH,GS)+R(62,22,66,62,'#cfc6f3','#7a55c7')+R(22,22,62,122,'#dce8fb',BL,2)+T(42,66,'코너',BL,10,true)+T(42,79,'통',BL,10,true);
      o+=D(64,64,68,92)+D(64,94,68,122)+D(64,124,68,178)+C(66,64,3.2,RD)+C(66,122,3.2,RD)+T(84,78,'문 1',BL,9)+T(84,108,'문 2',BL,9)+R(72,64,190,68,'#fff','#b9c8e6');}
    else{o+=R(122,22,192,62,WH,GS)+T(157,42,'옆 통')+R(22,122,62,180,WH,GS)+PG([[22,22],[122,22],[122,62],[62,62],[62,122],[22,122]],'#bfe8d4',GR,2)+T(66,42,'코너장',' #17734d'.trim(),10,true);
      o+=D(64,64,120,68)+D(64,70,68,120)+C(122,66,3.2,RD)+C(66,122,3.2,RD)+T(92,80,'문 1',BL,9)+T(82,100,'문 2',BL,9)+D(124,64,190,68)+D(64,124,68,178);}
    o+=T(135,130,'주방 쪽',null,10);
  }
  return o+'</svg>';
}
function RB(){var l=(S.appl||{}).robo||[],i;for(i=0;i<l.length;i++)if(l[i].id==S.ls.roboid)return l[i];return null;}
function RNH(){var r=RB();return r?r.nh:(S.robo0||350);}
// 로봇청소기 스테이션과 로봇을 앞에서 본 그림 (다빈 가전의 제품 카드와 같은 그림). (cx, by) = 바닥 가운데, k = 배율
function RBF(a,k,cx,by){var w=a.sw*k,h=a.sh*k,cv=a.cav*k,x=cx-w/2,y=by-h,ln='#4a5564',o='';
  var Q=function(x,y,w,h,f,s,rx){return '<rect x="'+x.toFixed(1)+'" y="'+y.toFixed(1)+'" width="'+Math.max(w,0.5).toFixed(1)+'" height="'+Math.max(h,0.5).toFixed(1)+'" fill="'+f+'" stroke="'+(s||'none')+'" stroke-width="0.9"'+(rx?' rx="'+rx.toFixed(1)+'"':'')+' style="pointer-events:none"/>';};
  var LN=function(yy){return '<line x1="'+x.toFixed(1)+'" y1="'+yy.toFixed(1)+'" x2="'+(x+w).toFixed(1)+'" y2="'+yy.toFixed(1)+'" stroke="'+ln+'" stroke-width="0.8"/>';};
  if(a.look=='ss'){o+=Q(x,y,w,h,'#e2e0da',ln,5*k+2)+Q(x+1,y,w-2,(a.kind=='fs'?9:14)*k+1,'#3a3b3e','none',3)+Q(x+18*k,by-cv,w-36*k,cv,'#1e1f22','none',8*k);}
  else if(a.look=='lgo'){o+=Q(x,y,w,h,'#f0efeb',ln,1)+Q(x+2,by-cv,w-4,cv,'#1e1f22')+LN(by-cv)+LN(by-cv-165*k);}
  else if(a.look=='lgh'){o+=Q(x,y,w,h,'#2a2b2f',ln,1)+Q(x,y+8*k,14*k,h-8*k,'#9ea0a4')+Q(x+w-14*k,y+8*k,14*k,h-8*k,'#9ea0a4')+Q(x+112*k,y+14*k,w-224*k,h-14*k,'#141518');}
  else{o+=Q(x,y,w,h,'#ecece9',ln,3)+Q(x+2,y,w-4,h-cv-6*k,'#babdc2',ln,10*k);if(a.kind=='fs')o+=LN(y+185*k);o+=Q(x+18*k,by-cv,w-36*k,cv,'#1e1f22');}
  var rw=a.rw*k,rh=(a.rh-(a.brand=='LG'?23:a.brand=='삼성'?16:0))*k;
  o+=Q(cx-rw/2,by-rh-1,rw,rh,a.brand=='LG'?'#424348':'#e9e9e6',ln,3);
  o+=Q(cx-(a.brand=='LG'?86:a.brand=='삼성'?39:52)*k,by-rh*0.78-1,(a.brand=='LG'?172:a.brand=='삼성'?78:104)*k,rh*0.56,'#141518','none',a.brand=='LG'?rh*0.28:2);
  return o;}
function chip(on,t,js){return '<button class="'+(on?'on':'')+'" onclick="'+js+'">'+t+'</button>';}
function render(){
  if(!S)return;
  if(S.err){el('hint').textContent=S.err;return;}
  var L=S.ls,OPEN=L.open||1;
  el('size').textContent='박스 '+S.w+' × '+S.d+' × 높이 '+S.h+' · '+({one:'일자',ell:'ㄱ자',u:'ㄷ자'}[S.kind]);
  el('top1').innerHTML=topv(230,170,false);
  var c='';
  if(!S.corners.length)c='<div class="cn"><b>일자 장 — 고를 것이 없습니다'+(S.zones[0].back?' (뒤가 트여 있어 백판으로 막습니다)':'')+'</b>'+cardv(S,null)+'</div>';
  var NM={rear:['멍장을 뒤에서 열기 ← 추천','· 거실 쪽에 문을 달아 멍장을 수납으로<br>· 주방 쪽 문은 그대로'],seat:['식탁으로 쓰기','· 주방 쪽은 문(수납) · 거실 쪽은 식탁<br>· 멍장은 뒤에서 엽니다'],block:['막기','· 멍장을 쓰지 않고 막음<br>· 뒤쪽 줄 전체를 백판으로'],front:['코너장 (앞에서 쓰기)','· 주방 쪽 문으로 안쪽까지 쓰는 코너장<br>· 멍장 속을 옆 칸과 터서 한 통으로'],use:['코너 활용 (코너장)','· ㄱ자 한 통 — 문 두 짝이 안쪽 모서리에서 만납니다<br>· 경첩은 구석 반대쪽 · 두 문을 열면 구석까지 열립니다<br>· 코너장의 문 두 짝은 자리가 고정됩니다'],
    long:['긴 장이 구석까지','· 코너 통이 긴 장에 들어갑니다<br>· 가려지는 자리는 멍장'],short:['짧은 장이 구석까지','· 코너 통이 짧은 장에 들어갑니다<br>· 가려지는 자리는 멍장']};
  var bx=S.poly.map(function(p){return p[0];}),by=S.poly.map(function(p){return p[1];}),mxx=(Math.min.apply(null,bx)+Math.max.apply(null,bx))/2,myy=(Math.min.apply(null,by)+Math.max.apply(null,by))/2;
  function zn(nm){var r=null;S.zones.forEach(function(z){if(z.name==nm)r=z;});return r;}
  S.corners.forEach(function(q,i){
    var k="'"+q.id+"'",right=q.cx>mxx,bottom=q.cy>myy,tf;
    if(q.type=='one'){var wz=zn(q.wn),wv=wz?(wz.y1-wz.y0)>(wz.x1-wz.x0):true;tf={t:!wv,fx:!right,fy:!bottom};}      // 그림의 기준: 벽 쪽 장이 세로 · 구석이 오른쪽 아래
    else{var lz=zn(q.ln),lh=lz?(lz.x1-lz.x0)>=(lz.y1-lz.y0):true;tf={t:!lh,fx:right,fy:bottom};}                      // 그림의 기준: 긴 장이 가로 · 구석이 왼쪽 위
    c+='<div class="cn"><b>코너 '+(i+1)+(q.type=='one'?' — 한쪽만 벽 (뒤가 트인 장: '+q.pn+')':' — 양쪽 다 벽')+'</b>';
    c+='<div class="line"><b>구석 벽</b><div class="chips">'+chip(q.type=='two','양쪽 다 벽',"snd({cw:{"+k+":'two'}})")+chip(q.type=='one','한쪽만 벽',"snd({cw:{"+k+":'one'}})")+'</div><span class="tip" style="margin:0">자동으로 읽은 것: '+(q.sensed=='two'?'양쪽 다 벽':'한쪽만 벽')+' · 다르면 눌러서 바꿉니다</span></div>';
    if(q.type=='one'&&q.free)c+='<div class="line"><b>벽이 읽히지 않았습니다. 뒤가 트인 장(거실 쪽)</b><div class="chips">'+chip(q.pa,q.pa?q.pn:q.wn,"snd({pl:{"+k+":'a'}})")+chip(!q.pa,q.pa?q.wn:q.pn,"snd({pl:{"+k+":'b'}})")+'</div></div>';
    c+='<div class="cards">';
    q.opts.forEach(function(op){
      c+='<div class="card'+(q.cur==op.k?' on':'')+'" style="width:158px;text-align:left" onclick="pc('+k+",'"+op.k+"'"+')">'+mini(op,i)+'<b>'+NM[op.k][0]+'</b></div>';
    });
    c+='</div>';
    c+='<div class="tip" style="margin:8px 0 2px">코너 부위를 위에서 본 모습</div><div style="display:flex;gap:14px;align-items:center">'+sch(q.cur=='front'?'cz':q.cur,tf,q.free)+'<div style="flex:1;font-size:12.5px;color:#4a5564;line-height:1.9"><b style="color:#1f64d6">'+NM[q.cur][0]+'</b><br>'+NM[q.cur][1]+'</div></div>';
    if(q.type=='one'&&q.cur=='seat')c+='<div class="line" style="margin-top:6px"><b>의자 자리 깊이</b><div class="chips"><button onclick="sd(-50)">−50</button><span class="num">'+Math.round(L.sd||0)+'</span><button onclick="sd(50)">+50</button></div></div>';
    c+='</div>';
  });
  el('cn').innerHTML=c;
  var th=L.top_t,ty=14,tp=Math.max(3,th*0.5);
  el('side2').innerHTML='<svg width="220" height="150" viewBox="0 0 220 150"><rect x="10" y="4" width="8" height="142" fill="#c9c9c9"/><line x1="10" y1="146" x2="210" y2="146" stroke="#5a5a5a" stroke-width="2"/>'+
    '<rect x="18" y="'+ty+'" width="150" height="'+tp.toFixed(1)+'" fill="#e07832" stroke="#b85a18"/>'+
    '<rect x="18" y="'+(ty+tp)+'" width="134" height="'+(118-tp)+'" fill="#f1efe9" stroke="#5d6877"/>'+
    '<rect x="154" y="'+(ty+tp+9)+'" width="8" height="'+(109-tp)+'" fill="#fff" stroke="#1f2733" stroke-width="1.4"/>'+
    (L.kick?'<rect x="140" y="132" width="5" height="14" fill="#bbb" stroke="#555"/>':'')+
    '<text x="85" y="80" text-anchor="middle" font-size="11" fill="#7a8494">통</text><text x="180" y="'+(ty+tp/2+4)+'" font-size="11" font-weight="bold" fill="#b85a18">상판 '+th+'</text></svg>';
  el('ttv').textContent=th;
  var BG0='<rect x="0" y="0" width="200" height="HH" rx="8" fill="#eff1f4"/>',BLU='#1f64d6';
  var fv=function(k){var ep=k=='epb'||k=='epf',wf=k=='wf',sr=k=='sur',dx=(k=='epf'||wf)?44:(k=='epb'?24:(sr?58:40));
    var o='<svg viewBox="0 0 200 250">'+BG0.replace('HH',250)+'<rect x="'+(sr?54:40)+'" y="16" width="'+(sr?132:146)+'" height="58" fill="#fbfbf8" stroke="#9aa0a8"/>';
    if(sr)o+='<rect x="24" y="80" width="30" height="7" fill="#cfc6f3" stroke="#8a72dc"/>';
    if(k=='epb')o+='<rect x="24" y="16" width="16" height="58" fill="#cfc6f3" stroke="#8a72dc"/>';
    if(k=='epf')o+='<rect x="24" y="16" width="16" height="71" fill="#cfc6f3" stroke="#8a72dc"/>';
    if(wf)o+='<rect x="24" y="10" width="16" height="82" fill="#fde3c8" stroke="#e07832" stroke-width="1.5"/>';
    o+='<rect x="'+dx+'" y="80" width="'+(186-dx)+'" height="7" fill="#fff" stroke="'+BLU+'" stroke-width="1.4"/>';
    var fx=(k=='epf'||wf)?44:(sr?58:24),dw=(186-fx-4)/2;
    if(sr)o+='<rect x="24" y="126" width="30" height="116" fill="#cfc6f3" stroke="#8a72dc"/>';
    o+='<rect x="'+(wf?24:20)+'" y="118" width="'+(wf?166:170)+'" height="8" fill="#fde3c8" stroke="#e07832" stroke-width="1.4"/>';
    if(k=='epf')o+='<rect x="24" y="126" width="16" height="116" fill="#cfc6f3" stroke="#8a72dc"/>';
    if(wf)o+='<rect x="24" y="126" width="16" height="116" fill="#fde3c8" stroke="#e07832" stroke-width="1.4"/>';
    o+='<rect x="'+fx+'" y="136" width="'+dw+'" height="80" fill="#e7f0fb" stroke="'+BLU+'" stroke-width="1.4"/><rect x="'+(fx+dw+4)+'" y="136" width="'+dw+'" height="80" fill="#e7f0fb" stroke="'+BLU+'" stroke-width="1.4"/>';
    o+='<rect x="'+((k=='epf'||wf)?40:(sr?54:24))+'" y="220" width="'+((k=='epf'||wf)?150:(sr?136:166))+'" height="20" fill="#dcdfe4" stroke="#9aa0a8"/><rect x="10" y="241" width="182" height="3" fill="#777"/>';
    return o+'</svg>';};
  var fc=function(k,t,d,off){return '<div class="card'+(L.fin==k?' on':'')+(off?' off':'')+'" style="width:134px;text-align:left"'+(off?'':' onclick="snd({fin:\''+k+'\'})"')+'>'+fv(k)+'<b>'+t+'</b><span>'+d+'</span></div>';};
  el('fin').innerHTML=fc('epb','EP · 문 뒤','문이 EP 앞날을 덮음')+fc('epf','EP · 문짝과 맞춤','EP 가 앞에서 보임')+fc('sur','서라운딩','문 면에 폭 60 테<br>통은 그 안쪽')+fc('wf','상판 내림','상판이 옆으로 바닥까지<br>두께 = 상판 두께')+fc('none','없음','통 옆판 그대로');
  el('rnd').innerHTML=chip(S.rl,'왼쪽',"sketchup.tab('rnd:l')")+chip(S.rr,'오른쪽',"sketchup.tab('rnd:r')")+'<button onclick="sketchup.tab(\'rad:'+({100:150,150:200,200:300,300:100}[S.rad]||150)+'\')">R'+S.rad+'</button>';
  var kv=function(on){var o='<svg viewBox="0 0 200 190">'+BG0.replace('HH',190)+'<rect x="170" y="8" width="8" height="172" fill="#777"/><rect x="20" y="176" width="158" height="4" fill="#777"/>';
    o+='<rect x="48" y="24" width="122" height="8" fill="#fbfbf8" stroke="#9aa0a8"/><rect x="60" y="32" width="110" height="'+(on?118:138)+'" fill="#fbfbf8" stroke="#9aa0a8"/><text x="92" y="72" text-anchor="middle" font-size="11" font-weight="bold" fill="#7a8494">하부장</text>';
    o+='<rect x="54" y="40" width="5" height="'+(on?110:132)+'" fill="#fff" stroke="'+BLU+'" stroke-width="1.4"/>';
    if(on)o+='<rect x="76" y="150" width="94" height="26" fill="#f8c9a0" stroke="#e07832" stroke-width="1.4"/><text x="112" y="142" text-anchor="middle" font-size="10.5" font-weight="bold" fill="#b85a18">↓ 걸레받이 100</text>';
    else o+='<rect x="60" y="170" width="110" height="6" fill="#f8c9a0" stroke="#e07832" stroke-width="1.4"/><text x="108" y="162" text-anchor="middle" font-size="10.5" font-weight="bold" fill="#b85a18">↓ 좌대 (앞선)</text>';
    return o+'</svg>';};
  el('kick').innerHTML='<div class="card'+(L.kick==1?' on':'')+'" style="width:224px;text-align:left" onclick="snd({kick:1})">'+kv(true)+'<b>걸레받이 있음</b><span>문 밑에 걸레받이 100 · 발이 들어가게 뒤로</span></div>'+
    '<div class="card'+(L.kick!=1?' on':'')+'" style="width:224px;text-align:left" onclick="snd({kick:0})">'+kv(false)+'<b>걸레받이 없음</b><span>문이 바닥 가까이까지 · 좌대가 앞선에 맞음</span></div>';
  el('czrow').style.display=S.hascz&&L.kick==1?'':'none';
  el('czk').innerHTML=chip(L.czk==1,'있음',"snd({czk:1})")+chip(L.czk!=1,'없음',"snd({czk:0})");
  var hv=function(k){var ST='fill="#c8ad84" stroke="#7a5f3a"',PN='fill="#f5f3ee" stroke="#7a8494" stroke-width="1.3"',DR='fill="#e7f0fb" stroke="'+BLU+'" stroke-width="1.5"';
    var o='<svg viewBox="0 0 200 250">'+BG0.replace('HH',250)+'<line x1="60" y1="8" x2="60" y2="34" stroke="#9aa0a8"/><rect x="60" y="18" width="116" height="16" fill="#fde3c8" stroke="#e07832" stroke-width="1.4"/><text x="118" y="30" text-anchor="middle" font-size="10" font-weight="bold" fill="#b85a18">상판</text>';
    var fing=function(pts){return '<polyline points="'+pts+'" fill="none" stroke="#c0392b" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"/><line x1="34" y1="36" x2="34" y2="64" stroke="#333"/><text x="22" y="54" text-anchor="middle" font-size="10" font-weight="bold" fill="#333">30</text>';};
    if(k=='chan'){o+='<polygon points="82,92 176,92 176,36 120,36 120,92" '+PN+'/><rect x="82" y="92" width="94" height="148" '+PN+'/><polygon points="82,84 112,84 112,36 120,36 120,92 82,92" fill="#dcc9a8" stroke="#7a5f3a"/>';
      o+='<rect x="122" y="36" width="20" height="10" '+ST+'/><rect x="144" y="36" width="30" height="10" '+ST+'/><rect x="62" y="60" width="18" height="180" '+DR+'/>'+fing('38,48 92,50 96,74');
      o+='<text x="148" y="68" text-anchor="middle" font-size="9" font-weight="bold" fill="#7a5f3a">목찬넬 (ㄴ자)</text>';}
    else if(k=='bevel'){o+='<rect x="98" y="36" width="78" height="204" '+PN+'/><rect x="82" y="80" width="16" height="160" '+PN+'/><rect x="82" y="36" width="16" height="44" fill="#cfe0f5" stroke="'+BLU+'" stroke-width="1.4"/>';
      o+='<rect x="100" y="36" width="30" height="10" '+ST+'/><rect x="144" y="36" width="30" height="10" '+ST+'/><polygon points="62,60 68,60 80,80 80,240 62,240" '+DR+'/>'+fing('38,48 64,50 76,64');
      o+='<text x="140" y="62" text-anchor="middle" font-size="8.5" font-weight="bold" fill="'+BLU+'">서라운딩 (틈 뒤 막음)</text>';}
    else{o+='<rect x="82" y="36" width="94" height="204" '+PN+'/><rect x="84" y="36" width="30" height="10" '+ST+'/><rect x="144" y="36" width="30" height="10" '+ST+'/><rect x="62" y="40" width="18" height="200" '+DR+'/>';
      if(k=='push')o+='<circle cx="86" cy="52" r="4" fill="#59616c"/><rect x="80" y="50" width="6" height="4" fill="#59616c"/><path d="M40 120 h18 m-6 -5 l6 5 l-6 5" fill="none" stroke="#1f64d6" stroke-width="1.6"/><text x="38" y="112" text-anchor="middle" font-size="8.5" font-weight="bold" fill="#1f64d6">누름</text>';
      else if(k=='knob')o+='<rect x="50" y="86" width="12" height="8" fill="#fff" stroke="#7a8494"/><rect x="42" y="76" width="9" height="28" rx="4" fill="#fff" stroke="#7a8494"/>';
      else o+='<rect x="38" y="84" width="24" height="10" rx="5" fill="#fff" stroke="#7a8494"/>';}
    o+='<text x="130" y="150" text-anchor="middle" font-size="9" fill="#7a8494">통 옆판</text><text x="130" y="163" text-anchor="middle" font-size="9" fill="#7a8494">(상판까지 올라감)</text>';
    return o+'</svg>';};
  var hc=function(k,t,d){return '<div class="card'+(L.hand==k?' on':'')+'" style="width:168px;text-align:left" onclick="snd({hand:\''+k+'\'})">'+hv(k)+'<b>'+t+'</b><span>'+d+'</span></div>';};
  el('hand').innerHTML=hc('chan','목찬넬','ㄴ자 목찬넬 · 문 위 틈 30')+hc('bevel','빗각도어','틈 30 · 틈 뒤는 서라운딩<br>문 윗날을 안쪽으로 깎음')+hc('knob','원형 손잡이','화이트 원형 30<br>문이 상판 밑까지')+hc('pull','ㄷ자 손잡이','화이트 96 · 가로로<br>문이 상판 밑까지');
  var F=S.fronts[S.leg]||S.fronts[0],lg='';
  S.fronts.forEach(function(f){lg+=chip(!CZV&&f.i==S.leg,f.name+' '+f.len,"CZV=false;sketchup.step('leg:"+f.i+"')");});
  var hascz=S.fronts.some(function(f){return f.cz;});
  if(hascz)lg+=chip(CZV,'코너장 (거실 쪽)',"CZV=true;render();sketchup.step('leg:cz')");else CZV=false;
  el('legs6').innerHTML=lg;el('legrow').style.display=S.fronts.length>1?'':'none';
  var czh=L.czh||'same';
  el('czopt').style.display=CZV?'':'none';
  el('czopt').innerHTML='<div class="line"><b>넣을 장</b><div class="chips">'+chip(L.czt!='robo','문장',"snd({czt:'door'})")+chip(L.czt=='robo','로청장',"snd({czt:'robo'})")+'</div></div><div class="line"><b>걸레받이</b><div class="chips">'+chip(L.czk==1,'있음',"snd({czk:1})")+chip(L.czk!=1,'없음',"snd({czk:0})")+'</div></div><div class="line"><b>손잡이</b><div class="chips">'+[['same','주방 쪽과 같게'],['chan','목찬넬'],['knob','원형'],['pull','ㄷ자'],['push','푸시']].map(function(q){return chip(czh==q[0],q[1],"snd({czh:'"+q[0]+"'})");}).join('')+'</div></div><div class="tip">거실 쪽에서 여는 코너장만 따로 정합니다 (푸시 · 원형 · ㄷ자는 문이 상판 밑까지 올라갑니다)</div>'+(L.czt=='robo'?'<div class="tip" style="margin-top:4px">코너장에 넣을 로봇청소기 (다빈 가전의 제품)</div><div class="cards" style="margin-bottom:8px"><div class="card'+(L.roboid=='none'?' on':'')+'" style="width:168px;text-align:left" onclick="snd({roboid:\'none\'})"><b>자리만</b><span>로봇청소기는 넣지 않음</span></div>'+((S.appl||{}).robo||[]).map(function(q){return '<div class="card'+(q.id==L.roboid?' on':'')+'" style="width:168px;text-align:left" onclick="snd({roboid:\''+q.id+'\'})"><b>'+q.name+'</b></div>';}).join('')+'</div>':'')+(function(){
    // 코너장을 거실 쪽에서 본 모습 (상부장 통 그림과 같은 색 · 방식)
    var eh=czh=='same'?L.hand:czh,ncz=(eh=='knob'||eh=='pull'||eh=='push'),kz=L.czk==1?100:15,tt2=L.top_t||12,W2=600,H2=850,k2=0.26,ox=(680-W2*k2)/2,oy=20,zt2=H2-tt2,zd2=zt2-(ncz?3:30);
    var PX=function(x){return (ox+x*k2).toFixed(1);},PZ=function(z){return (oy+(H2-z)*k2).toFixed(1);};
    var RR=function(a,b,z0,z1,f,st,ex){return '<rect x="'+PX(a)+'" y="'+PZ(z1)+'" width="'+((b-a)*k2).toFixed(1)+'" height="'+((z1-z0)*k2).toFixed(1)+'" fill="'+f+'" stroke="'+(st||'#5d6877')+'" stroke-width="0.8" '+(ex||'')+'/>';};
    var g='<svg width="680" height="'+(oy+H2*k2+34).toFixed(0)+'"><rect x="0" y="0" width="680" height="'+(oy+H2*k2+34).toFixed(0)+'" rx="8" fill="#eceef2"/>';
    var czr=L.czt=='robo',rb2=czr?RB():null,bz=czr?Math.min(Math.max(RNH(),kz),zd2-150):kz;
    g+=RR(0,W2,bz,zt2,'#fbfbf9')+RR(0,18,czr?0:kz,zt2,'#e9e7e1')+RR(W2-18,W2,czr?0:kz,zt2,'#e9e7e1')+(czr?RR(18,W2-18,bz,bz+18,'#e9e7e1'):RR(0,W2,0,kz,'#dcd9d0'))+RR(0,W2,zt2,H2,'#e1dfd8');
    if(czr)g+=rb2?RBF(rb2,k2,ox+W2*k2/2,oy+H2*k2):'<text x="340" y="'+(oy+(H2-bz/2)*k2+4).toFixed(1)+'" font-size="11" fill="#8a93a1" text-anchor="middle">자리만</text>';
    [[2,W2/2-2,true],[W2/2+2,W2-2,false]].forEach(function(d){g+=RR(d[0],d[1],bz+2,zd2,'#1f64d6','#1f64d6','fill-opacity="0.05" stroke-dasharray="5 4"');
      var hx=d[2]?d[0]:d[1],ox2=d[2]?d[1]:d[0];g+='<polyline points="'+PX(ox2)+','+PZ(zd2)+' '+PX(hx)+','+PZ((bz+zd2)/2)+' '+PX(ox2)+','+PZ(bz+2)+'" fill="none" stroke="#d7462a" stroke-width="1.1" stroke-dasharray="5 4"/>';
      if(eh=='knob')g+='<circle cx="'+PX(d[2]?d[1]-40:d[0]+40)+'" cy="'+PZ(zd2-45)+'" r="4" fill="#fff" stroke="#5d6877"/>';
      if(eh=='pull')g+='<rect x="'+PX((d[2]?d[1]-88:d[0]+88)-48)+'" y="'+(parseFloat(PZ(zd2-45))-3).toFixed(1)+'" width="'+(96*k2).toFixed(1)+'" height="6" rx="3" fill="#fff" stroke="#5d6877"/>';
      if(eh=='push')g+='<circle cx="'+PX(d[2]?d[1]-45:d[0]+45)+'" cy="'+PZ(zt2-17)+'" r="3" fill="#59616c"/>';});
    g+='<text x="340" y="'+(oy+H2*k2+22).toFixed(1)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">코너장을 거실 쪽에서 본 모습 — '+(czr?'로청장 ('+(rb2?rb2.name:'자리만')+') · 아래 빈칸 '+Math.round(bz)+'':'걸레받이 '+(L.czk==1?'있음':'없음'))+' · 손잡이 '+({chan:'목찬넬 (위 틈 30)',bevel:'빗각도어 (위 틈 30)',knob:'원형',pull:'ㄷ자',push:'푸시 (위 틈 없음)'}[eh]||eh)+'</text></svg>';
    return g;})();
  el('pic6').style.display=CZV?'none':'';el('ibs').parentNode.style.display=CZV?'none':'';
  if(SELL!=S.leg){SEL=-1;SELL=S.leg;}
  if(SEL>=F.cells.length)SEL=-1;
  var tot=0;F.cells.forEach(function(m){tot+=m.w;});
  // 상부장의 통 선택 그림과 같은 색 · 같은 방식: 통(옆판 · 선반)은 실선, 문은 파란 점선, 빨간 점선이 모이는 쪽이 경첩
  var HT=850,k=Math.min(590/(tot||1),0.3),x0=(680-tot*k)/2,dp=Math.min(F.dep||600,700),ty=14,by=Math.round(ty+dp*k+26+HT*k),PH=by+44,o='';
  var tt=L.top_t||12,kh=L.kick?100:0,nc=(L.hand=='knob'||L.hand=='pull'||L.hand=='push'),zt=HT-tt,zd=zt-(nc?3:30);CX=[];
  function X(a){return x0+a*k;} function Z(z){return by-z*k;}
  function R(a,b,z0,z1,fill,st,sw,ex){return '<rect x="'+X(a).toFixed(1)+'" y="'+Z(z1).toFixed(1)+'" width="'+Math.max((b-a)*k,0.6).toFixed(1)+'" height="'+Math.max((z1-z0)*k,0.6).toFixed(1)+'" fill="'+fill+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||0.7)+'" '+(ex||'')+'/>';}
  function TXT(a,z,t,sz,c,dy){return '<text x="'+X(a).toFixed(1)+'" y="'+(Z(z)+(dy||4)).toFixed(1)+'" font-size="'+(sz||10.5)+'" font-weight="bold" fill="'+(c||'#3a3f47')+'" text-anchor="middle" style="pointer-events:none">'+t+'</text>';}
  function DOOR(a,b,z0,z1){return R(a+1.5,b-1.5,z0,z1,'#1f64d6','#1f64d6',1,'fill-opacity="0.05" stroke-dasharray="5 4"');}
  function SW(a,b,z0,z1,hl){var hx=hl?a:b,ox=hl?b:a;return '<polyline points="'+X(ox).toFixed(1)+','+Z(z1).toFixed(1)+' '+X(hx).toFixed(1)+','+Z((z0+z1)/2).toFixed(1)+' '+X(ox).toFixed(1)+','+Z(z0).toFixed(1)+'" fill="none" stroke="#d7462a" stroke-width="1.1" stroke-dasharray="5 4" style="pointer-events:none"/>';}
  o+='<rect x="0" y="0" width="680" height="'+PH+'" rx="8" fill="#eceef2"/>';
  // 위에서 본 상판 (위쪽이 벽 · 아래쪽이 문)
  var fy=ty+dp*k;
  o+='<rect x="'+X(0).toFixed(1)+'" y="'+ty+'" width="'+(tot*k).toFixed(1)+'" height="'+(dp*k).toFixed(1)+'" fill="#e1dfd8" stroke="#5d6877" stroke-width="0.8"/>';
  o+='<text x="340" y="'+(fy+15).toFixed(1)+'" font-size="10.5" fill="#7a8494" text-anchor="middle">▲ 위에서 본 상판 (아래쪽이 문)　·　▼ 앞에서 본 모습</text>';
  var a=0,nf=0,lab=[];
  F.cells.forEach(function(m,i){var b=a+m.w,c=(a+b)/2,T=18,last=i==F.cells.length-1;CX.push([X(a),X(b)]);
    if(m.t!='dish'&&m.t!='robo'&&m.t!='void'){o+=R(a,b,kh,zt,'#fbfbf9','#5d6877',0.8);o+=R(a,a+T,kh,zt,'#e9e7e1','#5d6877',0.6)+R(b-T,b,kh,zt,'#e9e7e1','#5d6877',0.6)+R(a+T,b-T,kh,kh+T,'#e9e7e1','#5d6877',0.6);}
    if(m.t=='drawer'){var dn2=(L.drn==3?3:2),dz=(zd-kh-2)/dn2;for(var q=0;q<dn2;q++)o+=DOOR(a,b,kh+2+q*dz,kh+2+(q+1)*dz-3);o+=TXT(c,(kh+zd)/2,'서랍 '+dn2+'단');lab.push('서랍장 · '+Math.round(m.w));}
    else if(m.t=='door'){var n=m.dn||1,w=m.w/n;nf++;o+=R(a+T,b-T,kh+(zt-kh)/2-9,kh+(zt-kh)/2+9,'#e9e7e1','#5d6877',0.6);
      for(var q=0;q<n;q++){var da=a+q*w,db=da+w,hl=n==2?q==0:!last;o+=DOOR(da,db,kh+2,zd)+SW(da,db,kh+2,zd,hl)+TXT((da+db)/2,(kh+zd)/2,Math.round(w),10.5,'#1857c2',-14);}
      lab.push(nf+'통'+(n==1?'(반)':'')+' · '+Math.round(m.w));}
    else if(m.t=='sink'){var bw=m.w-100,bd=Math.min(450,dp-150),bz=zt-200;
      o+='<path d="M'+X(c-bw/2).toFixed(1)+' '+Z(zt).toFixed(1)+' V'+Z(bz+40).toFixed(1)+' Q'+X(c-bw/2).toFixed(1)+' '+Z(bz).toFixed(1)+' '+X(c-bw/2+40).toFixed(1)+' '+Z(bz).toFixed(1)+' H'+X(c+bw/2-40).toFixed(1)+' Q'+X(c+bw/2).toFixed(1)+' '+Z(bz).toFixed(1)+' '+X(c+bw/2).toFixed(1)+' '+Z(bz+40).toFixed(1)+' V'+Z(zt).toFixed(1)+'" fill="#e3e5e8" stroke="#6a6f77" stroke-width="1.2"/>';
      o+=R(c-25,c+25,bz-70,bz,'#e3e5e8','#6a6f77',1);
      var sn=(L.sdn==3?3:2),sw=m.w/sn;for(var q=0;q<sn;q++){o+=DOOR(a+q*sw,a+(q+1)*sw,kh+2,zd)+SW(a+q*sw,a+(q+1)*sw,kh+2,zd,q<sn/2)+TXT(a+(q+0.5)*sw,(kh+zd)/2-90,Math.round(sw),10.5,'#1857c2');}
      o+=TXT(c,bz+100,'싱크볼 '+Math.round(bw));
      // 위에서 본 싱크볼 · 수전
      var sy=fy-(75+bd)*k;
      o+='<rect x="'+X(c-bw/2).toFixed(1)+'" y="'+sy.toFixed(1)+'" width="'+(bw*k).toFixed(1)+'" height="'+(bd*k).toFixed(1)+'" rx="'+(40*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77" stroke-width="1.2"/>';
      o+='<rect x="'+X(c-bw/2+18).toFixed(1)+'" y="'+(sy+18*k).toFixed(1)+'" width="'+((bw-36)*k).toFixed(1)+'" height="'+((bd-36)*k).toFixed(1)+'" rx="'+(30*k).toFixed(1)+'" fill="#e3e5e8" stroke="#9aa1ab" stroke-width="0.7"/>';
      o+='<circle cx="'+X(c).toFixed(1)+'" cy="'+(sy+bd*k/2).toFixed(1)+'" r="'+(45*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77"/>';
      if(L.faucet&&L.faucet!='none'){var gy=sy-34*k;o+='<line x1="'+X(c).toFixed(1)+'" y1="'+gy.toFixed(1)+'" x2="'+X(c).toFixed(1)+'" y2="'+(gy+200*k).toFixed(1)+'" stroke="#6a6f77" stroke-width="'+Math.max(2.5,20*k).toFixed(1)+'" stroke-linecap="round"/><circle cx="'+X(c).toFixed(1)+'" cy="'+gy.toFixed(1)+'" r="'+(26*k).toFixed(1)+'" fill="#c9ccd2" stroke="#5d6877"/>';}
      lab.push('싱크볼 통 · '+Math.round(m.w));}
    else if(m.t=='cook'){var cn=(L.ckn==2?2:3),dz=(zd-kh-2)/cn;for(var q=0;q<cn;q++)o+=DOOR(a,b,kh+2+q*dz,kh+2+(q+1)*dz-3);o+=TXT(c,(kh+zd)/2,'서랍 '+cn+'단');
      var gw=Math.min(m.w-20,590),gd=Math.min(520,dp-70),cy=fy-(45+gd)*k;
      o+='<rect x="'+X(c-gw/2).toFixed(1)+'" y="'+cy.toFixed(1)+'" width="'+(gw*k).toFixed(1)+'" height="'+(gd*k).toFixed(1)+'" rx="3" fill="#3a3f47" stroke="#22262b"/>';
      [[-0.24,0.3,105],[0.24,0.3,105],[0,0.7,80]].forEach(function(q){o+='<circle cx="'+X(c+gw*q[0]).toFixed(1)+'" cy="'+(cy+gd*k*q[1]).toFixed(1)+'" r="'+(q[2]*k).toFixed(1)+'" fill="none" stroke="#c9ccd2"/>';});
      lab.push('인덕션 · '+Math.round(m.w));}
    else if(m.t=='dish'){o+=R(a+2,b-2,kh,zt,'#e3e5e8','#6a6f77',1.2);o+=R(a+2,b-2,zt-110,zt,'#3a3f47','#22262b',1);
      o+='<rect x="'+X(c-30).toFixed(1)+'" y="'+Z(zt-36).toFixed(1)+'" width="'+(60*k).toFixed(1)+'" height="'+(38*k).toFixed(1)+'" fill="#c9ccd2"/>';
      for(var q=0;q<3;q++)o+='<circle cx="'+X(b-50-q*42).toFixed(1)+'" cy="'+Z(zt-55).toFixed(1)+'" r="'+Math.max(1.5,10*k).toFixed(1)+'" fill="#c9ccd2"/>';
      o+='<line x1="'+X(a+m.w*0.2).toFixed(1)+'" y1="'+Z(zt-150).toFixed(1)+'" x2="'+X(b-m.w*0.2).toFixed(1)+'" y2="'+Z(zt-150).toFixed(1)+'" stroke="#6a6f77" stroke-width="2.5" stroke-linecap="round"/>';
      o+=TXT(c,(kh+zt)/2-40,'식세기');lab.push('식세기 · '+Math.round(m.w));}
    else if(m.t=='robo'){var rbq=RB(),lo=Math.min(Math.max(RNH(),kh),zd-150);o+=R(a,b,lo,zt,'#fbfbf9','#5d6877',0.8)+R(a,a+T,0,zt,'#e9e7e1','#5d6877',0.6)+R(b-T,b,0,zt,'#e9e7e1','#5d6877',0.6)+R(a+T,b-T,lo,lo+T,'#e9e7e1','#5d6877',0.6);
      o+=DOOR(a,b,lo+2,zd)+SW(a,b,lo+2,zd,!last);
      o+=rbq?RBF(rbq,k,X(c),Z(0)):TXT(c,lo/2,'자리만',10,'#8a93a1');
      o+=TXT(c,(lo+zd)/2,'로청장');lab.push('로청장 · '+Math.round(m.w));}
    else if(m.t=='mang'){o+=DOOR(a,b,kh+2,zd);for(var q=1;q<=2;q++)o+=R(a+T+6,b-T-6,kh+(zt-kh)*q/3,kh+(zt-kh)*q/3+10,'#c9ccd2','#5d6877',0.6);o+=TXT(c,zd-60,'망');lab.push('망장 · '+Math.round(m.w));}
    else if(m.t=='rice'){var bh=Math.max(300,Math.min(460,(zt-kh)*0.62)),zb=zt-bh;o+=R(a+T,b-T,zb,zb+T,'#e9e7e1','#5d6877',0.6)+R(a+T+8,b-T-8,zb+T+6,zb+T+16,'#c9ccd2','#5d6877',0.6);
      o+='<rect x="'+X(c-130).toFixed(1)+'" y="'+Z(zb+T+16+230).toFixed(1)+'" width="'+(260*k).toFixed(1)+'" height="'+(230*k).toFixed(1)+'" rx="'+(45*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77" stroke-width="1.1"/>';
      o+=DOOR(a,b,kh+2,zb-30)+TXT(c,(kh+zb)/2,'서랍')+TXT(c,zb+T+130,'밥솥');lab.push('밥솥장 · '+Math.round(m.w));}
    if(m.t=='void'){o+='<rect x="'+X(a).toFixed(1)+'" y="'+Z(zt).toFixed(1)+'" width="'+(m.w*k).toFixed(1)+'" height="'+(zt*k).toFixed(1)+'" fill="#fff" stroke="#9aa5b5" stroke-width="1" stroke-dasharray="5 4"/>'+TXT(c,zt/2,'빈 자리');lab.push('빈 자리 · '+Math.round(m.w));}
    if(kh&&m.t!='robo'&&m.t!='void')o+=R(a,b,0,kh,'#dcd9d0','#5d6877',0.7);
    a=b;});
  var fin=L.fin||'epb',ew=(fin=='sur'?60:18),fn={epb:'EP',epf:'EP',sur:'서라운딩',wf:'상판 내림'}[fin];      // 양쪽 마감 (③에서 고른 것)
  if(fin!='none'&&F.ep){if(F.ep[0])o+=R(-ew,0,0,(fin=='epb'?zt:HT),'#e1dfd8','#5d6877',0.8)+TXT(-ew/2-4,HT+26,fn,9.5,'#4a5564');if(F.ep[1])o+=R(tot,tot+ew,0,(fin=='epb'?zt:HT),'#e1dfd8','#5d6877',0.8)+TXT(tot+ew/2+4,HT+26,fn,9.5,'#4a5564');}
  o+=R(0,tot,zt,HT,'#e1dfd8','#5d6877',0.8);
  a=0;F.cells.forEach(function(m,i){var b=a+m.w,on=i==SEL;
    o+='<rect x="'+X(a).toFixed(1)+'" y="'+Z(HT).toFixed(1)+'" width="'+(m.w*k).toFixed(1)+'" height="'+(HT*k).toFixed(1)+'" fill="#1f64d6" fill-opacity="'+(on?0.07:0)+'" stroke="'+(on?'#1f64d6':'none')+'" stroke-width="2.4" style="cursor:pointer"/>';
    o+='<text x="'+X((a+b)/2).toFixed(1)+'" y="'+(by+17)+'" font-size="'+(m.w*k<70?10:12)+'" font-weight="bold" fill="'+(on?'#1f64d6':'#4a5564')+'" text-anchor="middle">'+lab[i]+'</text>';a=b;});
  o+='<text x="340" y="'+(by+33)+'" font-size="11.5" fill="'+(F.err?'#d03a2e':'#7a8494')+'" text-anchor="middle">'+(F.err?F.err:'전체 '+Math.round(tot)+' × '+HT+' — 통을 끌어서 순서를 바꿉니다 · 통을 누르고 Delete = 그 통을 빼고 빈 자리로 (빈 자리를 또 지우면 나머지 통이 채움)')+'</text>';
  o+='<rect id="mk6" x="0" y="'+(Z(HT)-4).toFixed(1)+'" width="4" height="'+(HT*k+8).toFixed(1)+'" rx="2" fill="#f08a24" style="display:none;pointer-events:none"/>';
  el('pic6').innerHTML='<svg id="svg6" width="680" height="'+PH+'" viewBox="0 0 680 '+PH+'" style="cursor:pointer">'+o+'</svg>';
  var sv=el('svg6');
  function hit(e){var r=sv.getBoundingClientRect(),px=e.clientX-r.left;for(var i=0;i<CX.length;i++)if(px>=CX[i][0]&&px<CX[i][1])return i;return px<(CX[0]||[0])[0]?0:CX.length-1;}
  sv.onmousedown=function(e){DRAG=hit(e);DX=e.clientX;e.preventDefault();};
  sv.onmouseup=function(e){if(DRAG<0)return;var t=hit(e),a=DRAG;DRAG=-1;if(Math.abs(e.clientX-DX)>8&&t!=a){SEL=t;sketchup.step('mv:'+a+':'+t);}else{SEL=(SEL==a?-1:a);if(F.cells[a]&&'sink cook dish robo'.indexOf(F.cells[a].t)>=0)SHOW=F.cells[a].t;render();}};
  sv.onmousemove=function(e){var mk=el('mk6');if(!mk)return;if(DRAG<0||Math.abs(e.clientX-DX)<=8){mk.style.display='none';return;}var t=hit(e);if(t==DRAG){mk.style.display='none';return;}mk.setAttribute('x',((t>DRAG?CX[t][1]:CX[t][0])-2).toFixed(1));mk.style.display='';};      // 끌어 옮길 때 들어갈 자리를 주황 선으로
  sv.onmouseleave=function(){DRAG=-1;var mk=el('mk6');if(mk)mk.style.display='none';};
  var has=function(t){return F.cells.some(function(m){return m.t==t;});};      // 지금 만지는 장에 들어 있는 것만 (다른 장에서 고른 것은 그 장에서 보인다)
  var sm0=(SEL>=0&&F.cells[SEL])?F.cells[SEL]:null,st=sm0?sm0.t:'';      // 누른 통 — 그 통의 설정만 보인다 (다른 통의 것은 그 통을 눌렀을 때)
  var ib=chip(false,'한통 추가',"sketchup.step('add:full:'+SEL)")+chip(false,'반통 추가',"sketchup.step('add:half:'+SEL)");
  ['sink','cook','dish','drawer','robo','mang','rice'].forEach(function(t){var h=has(t);
    ib+=chip(h,S.names[t],"SHOW='"+t+"';sketchup.step('add:"+t+":'+SEL)");});
  if(sm0)ib+='<span style="font-size:12.5px;font-weight:bold;color:#1f64d6;margin-left:8px">'+(SEL+1)+'번 '+(S.names[st]||'문장')+'</span>';
  if(st=='sink'){ib+='<span style="font-size:12px;color:#4a5564;margin-left:4px">싱크볼 문</span>'+chip(L.sdn!=3,'2짝','snd({sdn:2})')+chip(L.sdn==3,'3짝','snd({sdn:3})');}
  if(st=='cook'){ib+='<span style="font-size:12px;color:#4a5564;margin-left:4px">인덕션장 서랍</span>'+chip(L.ckn==2,'2단','snd({ckn:2})')+chip(L.ckn!=2,'3단','snd({ckn:3})');}
  if(st=='drawer'){ib+='<span style="font-size:12px;color:#4a5564;margin-left:4px">서랍장</span>'+chip(L.drn!=3,'2단','snd({drn:2})')+chip(L.drn==3,'3단','snd({drn:3})');}
  if(st=='mang'){ib+='<span style="font-size:12px;color:#4a5564;margin-left:4px">망장 폭</span>';[150,200,300].forEach(function(w){ib+=chip((L.mangw||200)==w,''+w,'snd({mangw:'+w+'})');});}
  (function(){var m=SEL>=0?F.cells[SEL]:null;if(!m||'cook drawer rice robo'.indexOf(m.t)<0||m.t=='door')return;          // 누른 통의 폭 (아일랜드와 같다)
    ib+='<span style="font-size:12px;color:#4a5564;margin-left:4px">'+S.names[m.t]+' 폭</span>'+chip(!m.cw,'자동',"sketchup.step('cw:'+SEL+':auto')")+chip(false,'−50',"sketchup.step('cw:'+SEL+':-1')")+'<span style="font-size:13px;font-weight:bold;color:#1f64d6;margin:0 2px">'+Math.round(m.w)+'</span>'+chip(false,'+50',"sketchup.step('cw:'+SEL+':1')");})();
  ib+=chip(false,'초기화',"sketchup.step('reset')")+'<span style="font-size:12px;color:#4a5564;margin-left:6px">'+(F.dw?'문짝 폭 '+F.dw:'')+'</span>';
  el('ibs').innerHTML=ib;
  // 넣은 것(싱크볼 · 인덕션 · 식세기 · 로청장)을 누르면 그 제품을 고르는 카드가 아래에 뜬다
  var op='',A=S.appl||{cook:[],dish:[],robo:[]},esc=function(v){return (''+v).replace(/'/g,"\\'");};
  if(SHOW&&!has(SHOW))SHOW='';
  if(sm0)SHOW=(st=='sink'||st=='cook'||st=='dish'||st=='robo')?st:'';      // 통을 눌렀으면 그 통의 제품 고르기만
  if(!SHOW&&!sm0)['sink','cook','dish','robo'].forEach(function(t){if(!SHOW&&has(t))SHOW=t;});
  var tabs='';if(!sm0)['sink','cook','dish','robo'].forEach(function(t){if(has(t))tabs+=chip(SHOW==t,S.names[t]+' 고르기',"SHOW='"+t+"';render()");});
  if(tabs)op+='<div class="line" style="margin-top:8px"><div class="chips">'+tabs+'</div></div>';
  if(SHOW=='sink'){
    op+='<div class="tip" style="margin-top:6px">싱크볼 고르기 (소스 보관함 · 싱크볼 탭)</div><div class="cards">';
    if(!S.sinks.length)op+='<div class="tip">소스 보관함의 싱크볼 탭이 비어 있습니다.</div>';
    S.sinks.forEach(function(q){op+='<div class="card'+(q.id==L.sink?' on':'')+'" onclick="snd({sink:\''+esc(q.id)+'\'})">'+(q.img?'<img src="'+q.img+'">':'')+'<b>'+q.name+'</b><span>볼 '+q.w+' → 통 '+(q.w+100)+'</span></div>';});
    op+='</div><div class="tip" style="margin-top:8px">수전 고르기 (소스 보관함 · 주방수전 탭) — 싱크볼 뒤 상판 위에 같이 놓입니다</div><div class="cards">';
    op+='<div class="card'+(L.faucet=='none'?' on':'')+'" onclick="snd({faucet:\'none\'})"><b>없음</b><span>수전을 넣지 않음</span></div>';
    (S.faucets||[]).forEach(function(q){op+='<div class="card'+(q.id==L.faucet?' on':'')+'" onclick="snd({faucet:\''+esc(q.id)+'\'})">'+(q.img?'<img src="'+q.img+'">':'')+'<b>'+q.name+'</b></div>';});
    op+='</div>';
  }else if(SHOW=='cook'||SHOW=='dish'||SHOW=='robo'){
    var key={cook:'cookid',dish:'dishid',robo:'roboid'}[SHOW],lst=A[SHOW]||[];
    op+='<div class="tip" style="margin-top:6px">'+S.names[SHOW].replace('로청장','로봇청소기')+' 고르기 (다빈 가전의 제품)</div><div class="cards">';
    if(SHOW=='robo')op+='<div class="card'+(L.roboid=='none'?' on':'')+'" style="width:168px;text-align:left" onclick="snd({roboid:\'none\'})"><b>자리만</b><span>로봇청소기는 넣지 않음</span></div>';
    if(!lst.length)op+='<div class="tip">다빈 가전 루비가 없어 제품을 고를 수 없습니다.</div>';
    lst.forEach(function(q){op+='<div class="card'+(q.id==L[key]?' on':'')+'" style="width:168px;text-align:left" onclick="snd({'+key+':\''+esc(q.id)+'\'})"><b>'+q.name+'</b>'+(q.sub?'<span>'+q.sub+'</span>':'')+'</div>';});
    op+='</div>';
  }
  el('opt6').innerHTML=op;el('opt6').style.display=CZV?'none':'';
  var sm=['',S.corners.length?S.corners.map(function(q,i){return '코너 '+(i+1)+': '+(q.type=='one'?{rear:'멍장을 뒤에서 열기',seat:'식탁으로 쓰기',block:'막기',front:'코너장 (앞에서 쓰기)'}[q.cur]:(q.cur=='use'?'코너 활용':(q.cur=='long'?q.ln:q.sn)+'이 구석까지'));}).join(' · '):'일자 장',
    L.top_t+' T',{epb:'EP · 문 뒤',epf:'EP · 문짝과 맞춤',sur:'서라운딩',wf:'상판 내림',none:'없음'}[L.fin]+(L.fin!='none'&&(S.rl||S.rr)?' · 끝 라운드 R'+S.rad:''),(L.kick==1?'있음':'없음')+(S.hascz&&L.kick==1&&L.czk!=1?' · 뒤 멍장은 없음':''),{chan:'목찬넬',bevel:'빗각도어',knob:'원형 손잡이',pull:'ㄷ자 손잡이'}[L.hand]||'목찬넬',
    S.fronts.map(function(f){var n=0,x=[];f.cells.forEach(function(m){if(m.t=='door')n+=m.dn||1;else x.push(S.names[m.t]);});return f.name+' 문 '+n+'짝'+(x.length?' + '+x.join(' · '):'');}).join(' / ')];
  for(var i=1;i<=6;i++){el('b'+i).style.display=i==OPEN?'':'none';el('s'+i).textContent=i==OPEN?'':sm[i];el('st'+i).className='step'+(i==OPEN?' open':'');}
}
/*STATE*/
</script></body></html>
      HTML
    end
  end
end
