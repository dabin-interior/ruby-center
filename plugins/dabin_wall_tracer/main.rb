# encoding: UTF-8
# =============================================================================
#  다빈 벽라인 그리기 (Dabin Wall Tracer) v2.0  — 새로 짠 판
#  오늘의집(3D 평면도) 도면 이미지에서 진한 회색 '벽'만 골라, 반듯한 벽을 세웁니다.
#
#  사용법
#   1) 도면 이미지를 불러와 바닥에 놓고, 치수에 맞게 크기를 맞춘다
#   2) 도면(이미지나 이미지가 든 그룹)을 고르고 '벽라인 그리기'를 누른다  (도면이 하나뿐이면 고르지 않아도 된다)
#   3) 벽 높이를 넣으면 벽이 선다  (0 이면 바닥 면만)
#
#  문·창 자리는 뚫린 채로 둔다. 얼룩무늬 회색 바닥(실외기실 등)은 벽으로 보지 않는다.
#  벽은 가로·세로로 반듯한 것만 만든다 (비스듬한 벽은 따로 그려야 한다).
#  필요 버전: SketchUp 2018 이상 (ImageRep 사용)
# =============================================================================

module DabinWallTracer

  # ---------------------------------------------------------------------------
  #  Core : 스케치업과 무관한 순수 이미지 처리 (픽셀 → 벽 네모들)
  #   1) 가장 많은 회색 = 벽 색.  2) 그 색이 '꽉 찬' 곳만 벽 (얼룩무늬 회색 바닥은 벽이 아니다)
  #   3) 벽 가장자리가 지나가는 가로줄·세로줄을 모아 격자를 만들고, 칸마다 벽이 절반 넘게 찼으면 벽 칸
  #   → 선이 전부 반듯하고, 같은 줄에 있는 벽은 좌표가 정확히 같다. 문·창 자리는 뚫린 채로 둔다
  # ---------------------------------------------------------------------------
  module Core
    module_function

    # rgb : 길이 w*h*3 의 정수 배열 (위쪽 행부터, 왼→오)
    # 반환: { rects: [[x0, y0, x1, y1], …] (픽셀, y 아래로 증가), thickness:, wall_lum:, xs:, ys: }
    def trace(rgb, w, h)
      n = w * h
      gray = Array.new(n, false)
      lum = Array.new(n, 0)
      hist = Array.new(256, 0)
      i = 0
      j = 0
      while i < n
        r = rgb[j]; g = rgb[j + 1]; b = rgb[j + 2]
        if (r - g).abs <= 6 && (g - b).abs <= 6 && r >= 90 && r <= 215
          gray[i] = true
          lum[i] = r
          hist[r] += 1
        end
        i += 1
        j += 3
      end
      mode = 1
      best = -1
      (1..254).each do |v|
        s = hist[v - 1] + hist[v] + hist[v + 1]
        (best = s; mode = v) if s > best
      end
      m = Array.new(n, 0)
      # 벽 색: 가장 많은 회색과 같거나 조금 어두운 것까지 (도면 바탕의 모눈 선이 벽 위를 지나가면 벽이 살짝 어두워진다). 더 밝은 얼룩은 벽이 아니다
      n.times { |q| m[q] = 1 if gray[q] && (d = lum[q] - mode) >= -7 && d <= 3 }
      # 벽 가장자리의 어두운 한 줄(테두리·번짐)도 벽이다: 벽 바로 옆에 붙은 것만
      near = box(m, w, h, 1, false)
      n.times { |q| m[q] = 1 if m[q] == 0 && near[q] == 1 && gray[q] && (d = lum[q] - mode) >= -45 && d < -7 }

      t = thickness(m, w, h)
      k = [t / 5, 1].max                                 # 보통 벽의 절반 두께인 얇은 벽(가벽·날개벽)도 벽이다. 그보다 가는 선(창 그림·치수선)만 걸러 낸다
      core = box(m, w, h, k, true)                       # 둘레 k 칸이 전부 벽 색인 '속'
      a = box(core, w, h, k, false)
      b1 = box(m, w, h, 1, false)
      # 얼룩무늬 구역: 벽 색과 조금 다른 회색이 둘레 7×7 칸의 30% 넘게 섞인 곳 (벽 가장자리의 번진 한 줄은 14%쯤이라 걸리지 않는다)
      tex = Array.new(n, 0)
      n.times { |q| tex[q] = 1 if gray[q] && (d = lum[q] - mode) >= 4 && d <= 14 }
      tz = boxsum(tex, w, h, 3)
      m2 = Array.new(n) { |q| a[q] == 1 && b1[q] == 1 && tz[q] <= 14 ? 1 : 0 }
      m2 = box(box(m2, w, h, 2, false), w, h, 2, true)   # 치수 눈금 자국 같은 작은 틈 메우기

      minlen = [(t * 0.4).round, 3].max          # 두께의 절반쯤 되는 짧은 턱도 선으로 잡는다 (문 옆 짧은 벽 등)
      xs = lines(m2, w, h, minlen, true)
      ys = lines(m2, w, h, minlen, false)
      xs = ([0] + xs + [w]).uniq.sort
      ys = ([0] + ys + [h]).uniq.sort

      # 적분 그림 → 칸마다 벽이 얼마나 찼는지
      ii = Array.new((w + 1) * (h + 1), 0)
      h.times do |y|
        row = 0
        base = y * w
        o1 = (y + 1) * (w + 1)
        o0 = y * (w + 1)
        w.times do |x|
          row += m2[base + x]
          ii[o1 + x + 1] = ii[o0 + x + 1] + row
        end
      end
      nx = xs.size - 1
      ny = ys.size - 1
      cells = Array.new(ny) { Array.new(nx, false) }
      ny.times do |cj|
        y0 = ys[cj]; y1 = ys[cj + 1]
        nx.times do |ci|
          x0 = xs[ci]; x1 = xs[ci + 1]
          area = (x1 - x0) * (y1 - y0)
          next if area <= 0
          sm = ii[y1 * (w + 1) + x1] - ii[y0 * (w + 1) + x1] - ii[y1 * (w + 1) + x0] + ii[y0 * (w + 1) + x0]
          cells[cj][ci] = sm >= 0.5 * area
        end
      end

      # 눈금 자국으로 끊긴 짧은 틈 잇기 (벽-빈칸-벽 이고 빈 길이가 두께의 2배 이하). 문은 이보다 훨씬 넓어 그대로 뚫려 있다
      bridge(cells, xs, 2.0 * t)
      ct = cells.transpose
      bridge(ct, ys, 2.0 * t)
      cells = ct.transpose

      drop_small(cells, xs, ys, 2 * t * t)

      # 벽 칸 → 네모 (가로로 잇고, 위아래로 같은 폭이면 합친다)
      rects = []
      open = {}
      ny.times do |cj|
        runs = []
        ci = 0
        while ci < nx
          if cells[cj][ci]
            st = ci
            ci += 1 while ci < nx && cells[cj][ci]
            runs << [xs[st], xs[ci]]
          else
            ci += 1
          end
        end
        nxt = {}
        runs.each do |rn|
          if (r0 = open[rn])
            r0[3] = ys[cj + 1]
            nxt[rn] = r0
          else
            r0 = [rn[0], ys[cj], rn[1], ys[cj + 1]]
            rects << r0
            nxt[rn] = r0
          end
        end
        open = nxt
      end
      { rects: rects, thickness: t, wall_lum: mode, xs: xs, ys: ys, cells: cells }
    end

    # 벽 두께(픽셀): 가로·세로로 이어진 벽 색 길이 가운데 가장 흔한 값 (3~60)
    def thickness(m, w, h)
      cnt = Array.new(61, 0)
      h.times do |y|
        run = 0
        base = y * w
        w.times do |x|
          if m[base + x] == 1
            run += 1
          else
            cnt[run] += 1 if run >= 3 && run <= 60
            run = 0
          end
        end
        cnt[run] += 1 if run >= 3 && run <= 60
      end
      w.times do |x|
        run = 0
        h.times do |y|
          if m[y * w + x] == 1
            run += 1
          else
            cnt[run] += 1 if run >= 3 && run <= 60
            run = 0
          end
        end
        cnt[run] += 1 if run >= 3 && run <= 60
      end
      best = cnt.each_with_index.max_by { |c, _| c }
      best[0] > 0 ? best[1] : 8
    end

    # 네모 창(가로세로 ±k)으로 깎기(erode=true: 창 안이 전부 1) / 넓히기(false: 창 안에 1이 하나라도). 그림 밖은 세지 않는다
    def box(m, w, h, k, erode)
      tmp = Array.new(w * h, 0)
      pre = Array.new([w, h].max + 1, 0)
      h.times do |y|
        base = y * w
        w.times { |x| pre[x + 1] = pre[x] + m[base + x] }
        w.times do |x|
          a = x - k; a = 0 if a < 0
          b = x + k + 1; b = w if b > w
          s = pre[b] - pre[a]
          tmp[base + x] = (erode ? s == b - a : s > 0) ? 1 : 0
        end
      end
      out = Array.new(w * h, 0)
      w.times do |x|
        h.times { |y| pre[y + 1] = pre[y] + tmp[y * w + x] }
        h.times do |y|
          a = y - k; a = 0 if a < 0
          b = y + k + 1; b = h if b > h
          s = pre[b] - pre[a]
          out[y * w + x] = (erode ? s == b - a : s > 0) ? 1 : 0
        end
      end
      out
    end

    # 네모 창(가로세로 ±k) 안의 1의 개수
    def boxsum(m, w, h, k)
      tmp = Array.new(w * h, 0)
      pre = Array.new([w, h].max + 1, 0)
      h.times do |y|
        base = y * w
        w.times { |x| pre[x + 1] = pre[x] + m[base + x] }
        w.times do |x|
          a = x - k; a = 0 if a < 0
          b = x + k + 1; b = w if b > w
          tmp[base + x] = pre[b] - pre[a]
        end
      end
      out = Array.new(w * h, 0)
      w.times do |x|
        h.times { |y| pre[y + 1] = pre[y] + tmp[y * w + x] }
        h.times do |y|
          a = y - k; a = 0 if a < 0
          b = y + k + 1; b = h if b > h
          out[y * w + x] = pre[b] - pre[a]
        end
      end
      out
    end

    # 따로 떨어진 작은 벽 조각(넓이 min 픽셀 미만)은 잡티로 보고 지운다
    def drop_small(cells, xs, ys, min)
      ny = cells.size
      nx = ny > 0 ? cells[0].size : 0
      seen = Array.new(ny) { Array.new(nx, false) }
      ny.times do |j|
        nx.times do |i|
          next if !cells[j][i] || seen[j][i]
          comp = []
          st = [[i, j]]
          seen[j][i] = true
          area = 0
          until st.empty?
            ci, cj = st.pop
            comp << [ci, cj]
            area += (xs[ci + 1] - xs[ci]) * (ys[cj + 1] - ys[cj])
            [[1, 0], [-1, 0], [0, 1], [0, -1]].each do |dx, dy|
              a = ci + dx; b = cj + dy
              next if a < 0 || b < 0 || a >= nx || b >= ny || !cells[b][a] || seen[b][a]
              seen[b][a] = true
              st << [a, b]
            end
          end
          comp.each { |ci, cj| cells[cj][ci] = false } if area < min
        end
      end
    end

    # 벽 가장자리가 길게(두께 이상) 지나가는 세로줄의 x 들 (vertical=true) / 가로줄의 y 들. 2칸 안에 붙은 것은 하나로 (무게 평균)
    def lines(m, w, h, minlen, vertical)
      len = vertical ? w : h
      cnt = Array.new(len, 0)
      if vertical
        h.times do |y|
          base = y * w
          (w - 1).times { |x| cnt[x] += 1 if m[base + x] != m[base + x + 1] }
        end
      else
        (h - 1).times do |y|
          base = y * w
          w.times { |x| cnt[y] += 1 if m[base + x] != m[base + w + x] }
        end
      end
      # 가장자리가 몰린 줄(봉우리)만 고른다: 양옆 한 칸보다 크거나 같은 곳. 가까운 줄끼리 뭉뚱그리지 않는다 (서로 다른 벽의 선이 섞이면 치수가 틀어진다)
      out = []
      (len - 1).times do |p0|
        c = cnt[p0]
        next unless c >= minlen
        l = p0 > 0 ? cnt[p0 - 1] : 0
        r = cnt[p0 + 1] || 0
        next unless c > l && c >= r
        out << p0 + 1
      end
      out
    end

    def bridge(cells, pos, maxgap)
      cells.each do |row|
        n = row.size
        i = 0
        while i < n
          if row[i]
            i += 1
            next
          end
          st = i
          i += 1 while i < n && !row[i]
          (st...i).each { |q| row[q] = true } if st > 0 && i < n && pos[i] - pos[st] <= maxgap
        end
      end
    end

    # 벽 칸들의 테두리 고리: [[ [x, y], … ], …] (픽셀). 벽을 오른쪽에 두고 돈다 → 바깥 테두리는 area > 0, 구멍은 area < 0
    def loops(cells, xs, ys)
      ny = cells.size
      nx = ny > 0 ? cells[0].size : 0
      out_of = Hash.new { |hh, kk| hh[kk] = [] }
      wall = lambda { |i, j| i >= 0 && j >= 0 && i < nx && j < ny && cells[j][i] }
      ny.times do |j|
        nx.times do |i|
          next unless cells[j][i]
          out_of[[i, j]] << [i + 1, j] unless wall.call(i, j - 1)             # 위
          out_of[[i + 1, j]] << [i + 1, j + 1] unless wall.call(i + 1, j)     # 오른쪽
          out_of[[i + 1, j + 1]] << [i, j + 1] unless wall.call(i, j + 1)     # 아래
          out_of[[i, j + 1]] << [i, j] unless wall.call(i - 1, j)             # 왼쪽
        end
      end
      res = []
      until out_of.empty?
        start = out_of.keys.first
        cur = start
        prev = nil
        pts = []
        loop do
          nexts = out_of[cur]
          break if nexts.nil? || nexts.empty?
          nx2 = nexts[0]
          if nexts.size > 1 && prev
            dx = cur[0] - prev[0]; dy = cur[1] - prev[1]
            dx = dx <=> 0; dy = dy <=> 0
            want = [cur[0] - dy, cur[1] + dx]          # 오른쪽으로 꺾는 쪽 (모서리만 맞닿은 벽은 따로 돈다)
            nx2 = nexts.find { |q| (q[0] - cur[0] <=> 0) == (want[0] - cur[0] <=> 0) && (q[1] - cur[1] <=> 0) == (want[1] - cur[1] <=> 0) } || nexts[0]
          end
          nexts.delete_at(nexts.index(nx2))
          out_of.delete(cur) if nexts.empty?
          pts << cur
          prev = cur
          cur = nx2
          break if cur == start
        end
        # 일직선 위의 점은 뺀다
        n = pts.size
        keep = (0...n).select do |q|
          a = pts[q - 1]; b = pts[q]; c = pts[(q + 1) % n]
          !((a[0] == b[0] && b[0] == c[0]) || (a[1] == b[1] && b[1] == c[1]))
        end
        lp = keep.map { |q| [xs[pts[q][0]], ys[pts[q][1]]] }
        res << lp if lp.size >= 4
      end
      res
    end

    # 고리 넓이 (화면 좌표, 시계 방향이면 +)
    def area(pts)
      s = 0.0
      pts.each_with_index do |p, i|
        q = pts[(i + 1) % pts.size]
        s += p[0] * q[1] - q[0] * p[1]
      end
      s / 2.0
    end

    # 바깥 창 자리: 벽과 벽 사이가 벽 두께만큼 끊긴 곳 가운데, 창 그림(끊긴 자리 한가운데를 따라 이어진 선)이 있고
    # 한쪽 바깥으로 벽이 하나도 없는 곳. → [[x0, y0, x1, y1], …] (픽셀). 문 자리(선이 한 줄)와 방 사이 창(양쪽에 벽)은 넣지 않는다
    def windows(rgb, w, h, res)
      t = res[:thickness]
      xs = res[:xs]
      ys = res[:ys]
      cells = res[:cells]
      out = []
      cands = []                     # 창 표시가 있는 끊긴 자리 전부 (방 사이 창 포함)
      # 창 가운데 선은 도면마다 짙기가 다르다(두 줄이 겹치면 더 짙다) → 옅은 회색부터 검정까지, 선이면 다 창 표시로 본다.
      # 현관문·방문 자리는 가운데가 비어 있어(문짝과 열리는 호만 있다) 여기에 걸리지 않는다
      midline = lambda { |x, y| q = (y * w + x) * 3; r = rgb[q]; r <= 225 && (r - rgb[q + 1]).abs <= 12 && (rgb[q + 1] - rgb[q + 2]).abs <= 12 }
      [false, true].each do |vert|
        c = vert ? cells.transpose : cells
        pm = vert ? ys : xs          # 끊긴 길이 방향
        pc = vert ? xs : ys          # 두께 방향
        nj = c.size
        ni = nj > 0 ? c[0].size : 0
        open = {}                    # [st, en] → [처음 줄, 마지막 줄]
        flush = lambda do |key, j0, j1|
          st, en = key
          a0 = pm[st]; a1 = pm[en]; b0 = pc[j0]; b1 = pc[j1 + 1]
          th = b1 - b0
          len = a1 - a0
          next if th < 0.4 * t || th > 1.7 * t || len < 1.5 * t      # 얇은 외벽(보통 벽의 절반 두께)에 난 창도 본다
          # 창 표시 = 끊긴 자리의 한가운데(두께의 25~75%)를 길이 방향으로 가로지르는 회색 선이 있다. 문 자리는 가운데가 비어 있다
          mid = false
          m0 = b0 + (th * 0.25).floor
          m1 = b1 - (th * 0.25).floor
          (m0...m1).each do |b|
            n = 0
            (a0...a1).each { |a| n += 1 if vert ? midline.call(b, a) : midline.call(a, b) }
            (mid = true; break) if n >= 0.8 * len
          end
          next unless mid
          cands << [vert, st, en, j0, j1, len, (vert ? [b0, a0, b1, a1] : [a0, b0, a1, b1])]
        end
        nj.times do |j|
          row = c[j]
          cur = {}
          i = 0
          while i < ni
            if row[i]
              i += 1
              next
            end
            st = i
            i += 1 while i < ni && !row[i]
            cur[[st, i]] = true if st > 0 && i < ni
          end
          open.keys.each do |key|
            next if cur[key]
            flush.call(key, open[key][0], open[key][1])
            open.delete(key)
          end
          cur.each_key { |key| open[key] ? (open[key][1] = j) : (open[key] = [j, j]) }
        end
        open.each { |key, v| flush.call(key, v[0], v[1]) }
      end
      # 바깥 샤시만 남긴다: 한쪽 바깥으로 벽이 하나도 없는 곳.
      #   창 자리를 먼저 모두 벽으로 메우고 본다 — 안 그러면 방과 발코니 사이의 창이, 그 너머 바깥 벽의 창(뚫린 자리)과 나란할 때 바깥으로 뚫린 것으로 잘못 읽힌다
      filled = with_rects(cells, xs, ys, cands.map(&:last))
      ft = filled.transpose
      cands.each do |vert, st, en, j0, j1, len, rect|
        c = vert ? ft : filled
        pm = vert ? ys : xs
        nj = c.size
        free = [0, 0]
        (st...en).each do |i|
          px = pm[i + 1] - pm[i]
          free[0] += px if (0...j0).none? { |jj| c[jj][i] }
          free[1] += px if ((j1 + 1)...nj).none? { |jj| c[jj][i] }
        end
        out << rect if free.max >= 0.8 * len
      end
      out
    end

    # 창 자리 네모를 벽 칸에 더한 칸 (턱까지 한 덩어리로 올리려고)
    def with_rects(cells, xs, ys, rects)
      c = cells.map(&:dup)
      rects.each do |x0, y0, x1, y1|
        c.each_index do |j|
          next unless ys[j] >= y0 && ys[j + 1] <= y1
          c[j].each_index { |i| c[j][i] = true if xs[i] >= x0 && xs[i + 1] <= x1 }
        end
      end
      c
    end

    # 이미지 크기 바꾸기 (양선형). 스케치업이 이미지를 1024x1024 처럼 늘려서 줄 때 원래 비율로 되돌리는 용도
    def resample(rgb, w, h, nw, nh)
      return rgb if w == nw && h == nh
      # 가장 가까운 픽셀 방식: 색이 섞이지 않아서 벽/노란점 색 판별이 정확함
      out = Array.new(nw * nh * 3, 0)
      xs = (0...nw).map { |x| [((x + 0.5) * w / nw).floor, w - 1].min }
      nh.times do |y|
        sy = [((y + 0.5) * h / nh).floor, h - 1].min
        row = sy * w
        o = y * nw * 3
        xs.each_with_index do |sx, x|
          i = (row + sx) * 3
          j = o + x * 3
          out[j] = rgb[i]; out[j + 1] = rgb[i + 1]; out[j + 2] = rgb[i + 2]
        end
      end
      out
    end

    # 화면(y아래) 좌표 기준 부호있는 면적
  end

  if defined?(Sketchup)
    require 'sketchup.rb'

    PLUGIN_NAME = '벽라인 그리기'.freeze
    DICT = 'DabinWallTracer'.freeze unless defined?(DICT)

    def self.find_image(ent, tr = Geom::Transformation.new)
      case ent
      when Sketchup::Image
        [ent, tr]
      when Sketchup::Group, Sketchup::ComponentInstance
        defn = ent.respond_to?(:definition) ? ent.definition : ent.entities.parent
        t2 = tr * ent.transformation
        defn.entities.each do |e|
          r = find_image(e, t2)
          return r if r
        end
        nil
      end
    end

    # ImageRep → 위쪽 행부터의 RGB 배열
    #  mode: :auto / :keep / :flip
    #  반환: [rgb, w, h, info]
    def self.read_pixels(rep, mode = :auto)
      w = rep.width
      h = rep.height
      bpp = rep.bits_per_pixel / 8
      data = rep.data.unpack('C*')
      pad = rep.row_padding.to_i
      stride = w * bpp + pad
      # 데이터 첫 줄이 이미지 위쪽인지 아래쪽인지 자동 판별:
      # color_at_uv(u, v) 는 v=0 이 이미지 아래쪽 → 데이터 픽셀과 비교해서 투표
      votes_top = 0
      votes_bottom = 0
      if rep.respond_to?(:color_at_uv)
        400.times do |i|
          x = (i * 7919 + 13) % w
          r = (i * 104729 + 7) % h
          s = r * stride + x * bpp
          db = data[s]; dg = data[s + 1]; dr = data[s + 2]
          u = (x + 0.5) / w
          c_top = rep.color_at_uv(u, 1.0 - (r + 0.5) / h)   # 첫 줄 = 위쪽 가정
          c_bot = rep.color_at_uv(u, (r + 0.5) / h)         # 첫 줄 = 아래쪽 가정
          mt = (c_top.red - dr).abs + (c_top.green - dg).abs + (c_top.blue - db).abs <= 24
          mb = (c_bot.red - dr).abs + (c_bot.green - dg).abs + (c_bot.blue - db).abs <= 24
          votes_top += 1 if mt && !mb
          votes_bottom += 1 if mb && !mt
        end
      end
      first_row_top = votes_top >= votes_bottom
      first_row_top = true if mode == :keep
      first_row_top = !first_row_top if mode == :flip
      rgb = Array.new(w * h * 3, 0)
      h.times do |r|
        y = first_row_top ? r : (h - 1 - r)
        src = r * stride
        dst = y * w * 3
        w.times do |x|
          s = src + x * bpp
          d = dst + x * 3
          rgb[d]     = data[s + 2]
          rgb[d + 1] = data[s + 1]
          rgb[d + 2] = data[s]
        end
      end
      info = { w: w, h: h, bpp: bpp * 8, pad: pad, votes_top: votes_top,
               votes_bottom: votes_bottom, first_row_top: first_row_top }
      [rgb, w, h, info]
    end

    # 가장 선명한 픽셀 데이터 고르기.
    # 스케치업은 가져온 이미지를 내부에 작게(예: 512px) 줄여 저장하는 경우가 많아서,
    # 그걸로 벽을 따면 동그라미/노란점/두께가 틀어짐 → 원본 파일이 있으면 원본에서 읽음.
    def self.best_rep(image)
      ow = image.respond_to?(:pixelwidth) ? image.pixelwidth.to_i : 0
      oh = image.respond_to?(:pixelheight) ? image.pixelheight.to_i : 0
      try_file = lambda do |path|
        next nil unless path && !path.empty? && File.exist?(path)
        r = (Sketchup::ImageRep.new(path) rescue nil)
        next nil unless r && r.width > 0
        # 가로세로 비율이 이 이미지와 같아야 같은 도면으로 인정
        if ow > 0 && oh > 0
          next nil if ((r.width.to_f / r.height) - (ow.to_f / oh)).abs > 0.02
        end
        r
      end
      path = (image.path rescue nil)
      r = try_file.call(path)
      return [r, "원본 파일 (#{File.basename(path)})"] if r

      r = image.image_rep
      small = ow > 0 && r.width < ow * 0.95
      if small
        msg = "스케치업 안에 저장된 도면 이미지가 원본보다 작습니다 (#{r.width}x#{r.height}, 원본 #{ow}x#{oh}).\n" \
              "작은 이미지로 하면 벽 두께·모서리·노란점이 부정확해집니다.\n\n" \
              "원본 도면 이미지 파일을 선택할까요?\n(아니오 = 작은 이미지로 그냥 진행)"
        ans = UI.messagebox(msg, MB_YESNOCANCEL)
        return [nil, nil] if ans == IDCANCEL
        if ans == IDYES
          dir = path && !path.empty? ? File.dirname(path) : nil
          f = UI.openpanel('원본 도면 이미지 선택', dir, 'Image Files|*.png;*.jpg;*.jpeg;*.bmp||')
          r2 = try_file.call(f)
          if r2
            return [r2, "선택한 파일 (#{File.basename(f)})"]
          elsif f
            UI.messagebox('선택한 파일의 가로세로 비율이 도면 이미지와 달라서 사용할 수 없습니다. 작은 이미지로 진행합니다.')
          end
        end
      end
      [r, small ? '스케치업 내부 이미지 (작음)' : '스케치업 내부 이미지']
    end

    # 이미지 픽셀(왼쪽 위 원점, y 아래로) → 모델 좌표 변환기.
    # image.transformation 을 쓰면 회전·뒤집기(대칭)·기울기까지 그대로 반영됨.
    # 그 transformation 의 로컬 단위(픽셀/인치/1)를 이미지 실제 크기와 비교해서 자동으로 알아냄.
    def self.pixel_mapper(image, tr, w, h)
      org = image.origin
      if image.respond_to?(:transformation)
        t = image.transformation
        [[w.to_f, h.to_f, 'pixel'], [image.width.to_f, image.height.to_f, 'model'], [1.0, 1.0, 'unit']].each do |lw, lh, name|
          px = t * Geom::Point3d.new(lw, 0, 0)
          py = t * Geom::Point3d.new(0, lh, 0)
          p0 = t * Geom::Point3d.new(0, 0, 0)
          next unless p0.distance(org) < 0.01
          next unless (p0.distance(px) - image.width).abs < 0.01 && (p0.distance(py) - image.height).abs < 0.01
          return [lambda { |x, y| tr * (t * Geom::Point3d.new(x * lw / w, (h - y) * lh / h, 0)) }, "transformation(#{name})"]
        end
      end
      ang = image.zrotation
      xa = Geom::Vector3d.new(Math.cos(ang), Math.sin(ang), 0)
      ya = Geom::Vector3d.new(-Math.sin(ang), Math.cos(ang), 0)
      sx = image.width / w.to_f
      sy = image.height / h.to_f
      [lambda { |x, y| tr * org.offset(xa, x * sx).offset(ya, (h - y) * sy) }, 'origin+zrotation']
    end

    def self.log(msg)
      dir = File.join(File.dirname(__FILE__), '_info')
      Dir.mkdir(dir) unless File.directory?(dir)
      File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
    rescue StandardError
      nil
    end

    # 고른 것에서 도면 이미지를 찾는다. 고른 것이 없으면, 모델에 도면이 하나뿐일 때 그것을 쓴다
    def self.pick_image(model)
      model.selection.each { |e| (f = find_image(e)) && (return f) }
      all = []
      model.active_entities.each { |e| (f = find_image(e)) && all << f }
      all.size == 1 ? all[0] : nil
    end

    def self.run
      model = Sketchup.active_model
      found = pick_image(model)
      unless found
        UI.messagebox('도면 이미지(또는 이미지가 들어 있는 그룹)를 먼저 골라 주세요.')
        return
      end
      unless Sketchup::Image.method_defined?(:image_rep)
        UI.messagebox('SketchUp 2018 이상에서만 쓸 수 있습니다.')
        return
      end
      last = Sketchup.read_default(DICT, 'height', 2300).to_f
      sill_on = Sketchup.read_default(DICT, 'sill_on', '넣기').to_s
      sill_on = '넣기' unless %w[넣기 안\ 넣기].include?(sill_on)
      sill_h = 200.0          # 바깥 샤시 하부턱 높이 (mm)
      input = UI.inputbox(['벽 높이 (mm, 0 이면 바닥 면만)', '바깥 샤시 하부턱 (200)'], [last.round, sill_on], ['', '넣기|안 넣기'], PLUGIN_NAME)
      return unless input
      height = input[0].to_f
      height = 0.0 if height < 0
      sill_on = input[1].to_s
      Sketchup.write_default(DICT, 'height', height)
      Sketchup.write_default(DICT, 'sill_on', sill_on)

      image, tr = found
      rep, src = best_rep(image)
      return unless rep
      Sketchup.status_text = '벽라인 그리기: 도면에서 벽을 찾는 중…'
      rgb, w, h, info = read_pixels(rep, :auto)
      # 스케치업이 넘겨준 픽셀 크기가 원본과 다르면(늘리거나 줄여서 줌) 원본 비율로 되돌린다. 아주 크면 줄인다 (느려지지 않게)
      ow = image.respond_to?(:pixelwidth) ? image.pixelwidth.to_i : w
      oh = image.respond_to?(:pixelheight) ? image.pixelheight.to_i : h
      ow = w if ow <= 0
      oh = h if oh <= 0
      k = [1.0, 1600.0 / [ow, oh].max].min
      nw = (ow * k).round
      nh = (oh * k).round
      if nw != w || nh != h
        rgb = Core.resample(rgb, w, h, nw, nh)
        w = nw
        h = nh
      end
      res = Core.trace(rgb, w, h)
      # 바깥 샤시 자리(도면 바깥 둘레의 창 표시)는 아래 턱을 만들어 막는다: 턱까지 한 덩어리로 올린 뒤 벽만 더 올린다
      wins = sill_on == '넣기' && sill_h > 0 && height > sill_h ? Core.windows(rgb, w, h, res) : []
      cells = wins.empty? ? res[:cells] : Core.with_rects(res[:cells], res[:xs], res[:ys], wins)
      loops = Core.loops(cells, res[:xs], res[:ys])
      log("읽음: #{src} #{info[:w]}x#{info[:h]} → #{w}x#{h} | 벽 색 #{res[:wall_lum]} 두께 #{res[:thickness]}px | 고리 #{loops.size} | 바깥 샤시 턱 #{wins.size}곳")
      if loops.empty?
        UI.messagebox('벽을 찾지 못했습니다. 오늘의집 도면(진한 회색 벽) 이미지인지 확인해 주세요.')
        return
      end
      to_model, = pixel_mapper(image, tr, w, h)

      model.start_operation(PLUGIN_NAME, true)
      begin
        grp = model.active_entities.add_group
        grp.name = '벽'
        # '벽' 태그에 넣는다 (없으면 만든다). 꺼 둔 태그면 만든 벽이 안 보이므로 켠다
        lay = model.layers['벽'] || model.layers.add('벽')
        lay.visible = true unless lay.visible?
        grp.layer = lay
        ents = grp.entities
        polys = loops.map { |lp| { pts: lp.map { |x, y| to_model.call(x, y) }, area: Core.area(lp) } }
        polys.select { |q| q[:area] > 0 }.sort_by { |q| -q[:area] }.each { |q| (ents.add_face(q[:pts]) rescue nil) }
        # 벽으로 둘러싸인 방 자리(구멍)는 면을 지운다
        polys.select { |q| q[:area] < 0 }.each do |q|
          f = (ents.add_face(q[:pts]) rescue nil)
          f.erase! if f && f.valid?
        end
        base = ents.grep(Sketchup::Face).select(&:valid?)
        base.each { |f| f.reverse! if f.normal.z < 0 }
        if wins.empty?
          base.each { |f| f.pushpull(height.mm) if f.valid? && height > 0 }
        else
          # 1) 벽과 턱을 한 덩어리로 턱 높이까지 올린다
          base.each { |f| f.pushpull(sill_h.mm) if f.valid? }
          # 2) 턱 윗면에서 턱과 벽의 경계에 선을 긋는다 (끊긴 길이의 양 끝, 두께를 가로질러)
          up = Geom::Vector3d.new(0, 0, sill_h.mm)
          top = lambda { |x, y| to_model.call(x, y).offset(up) }
          sills = wins.map do |x0, y0, x1, y1|
            horiz = (x1 - x0) >= (y1 - y0)
            if horiz
              ents.add_line(top.call(x0, y0), top.call(x0, y1))
              ents.add_line(top.call(x1, y0), top.call(x1, y1))
            else
              ents.add_line(top.call(x0, y0), top.call(x1, y0))
              ents.add_line(top.call(x0, y1), top.call(x1, y1))
            end
            [top.call(x0, y0), top.call(x1, y0), top.call(x1, y1), top.call(x0, y1)]
          end
          # 3) 턱이 아닌 윗면(벽)만 나머지 높이만큼 더 올린다
          zt = sills[0][0].z
          tops = ents.grep(Sketchup::Face).select { |f| f.valid? && f.normal.z > 0.99 && (f.bounds.min.z - zt).abs < 0.01 && (f.bounds.max.z - zt).abs < 0.01 }
          tops.each do |f|
            next unless f.valid?
            c = f.bounds.center
            bb = f.bounds
            is_sill = sills.any? do |q|
              xa = q.map(&:x).minmax; ya = q.map(&:y).minmax
              c.x > xa[0] && c.x < xa[1] && c.y > ya[0] && c.y < ya[1] &&
                bb.min.x >= xa[0] - 0.05 && bb.max.x <= xa[1] + 0.05 && bb.min.y >= ya[0] - 0.05 && bb.max.y <= ya[1] + 0.05
            end
            f.pushpull((height - sill_h).mm) unless is_sill
          end
        end
        model.commit_operation
        model.selection.clear
        model.selection.add(grp)
        Sketchup.status_text = "벽라인 그리기: 벽을 만들었습니다 (높이 #{height.round}#{wins.empty? ? '' : " · 바깥 샤시 턱 #{wins.size}곳 #{sill_h.round}"})."
      rescue StandardError => e
        model.abort_operation
        log("오류: #{e.class}: #{e.message}")
        UI.messagebox("벽을 만들지 못했습니다.\n#{e.class}: #{e.message}")
      end
    end

    # ---- 벽 꾸미기: 벽의 맨 윗면을 짙은 회색(RGB 76·76·76)으로, 집 바깥을 보는 외벽 면을 아파트 외벽처럼 칠한다 ----
    #   고른 벽이 있으면 그 벽만, 없으면 '벽' 태그의 벽 묶음 전부. 다시 눌러도 같은 결과다 (되돌리기 한 번)
    #   재질 이름을 [ ] 로 싸 둔다 → 제안서의 마감재 표에는 적히지 않는다 (마감재가 아니라 도면 표현이므로)
    TOP_MAT = '[벽 윗면]'.freeze unless defined?(TOP_MAT)
    OUT_MAT = '[아파트 외벽]'.freeze unless defined?(OUT_MAT)

    def self.deco_mats(model)
      top = model.materials[TOP_MAT] || model.materials.add(TOP_MAT)
      top.color = Sketchup::Color.new(76, 76, 76)
      out = model.materials[OUT_MAT]
      unless out
        out = model.materials.add(OUT_MAT)
        out.color = Sketchup::Color.new(226, 222, 214)
        tex = File.join(File.dirname(__FILE__), 'tex', 'apt_wall.png')
        if File.exist?(tex)
          out.texture = tex
          out.texture.size = [2400.mm, 2400.mm] if out.texture          # 가로 줄눈이 1200 마다 온다
        end
      end
      [top, out]
    end

    def self.wall_groups(model)
      wall = lambda { |e| e.is_a?(Sketchup::Group) && (e.name.to_s == '벽' || e.layer.name.to_s == '벽') }
      sel = model.selection.select { |e| wall.call(e) }
      sel.empty? ? model.active_entities.select { |e| wall.call(e) && !e.hidden? } : sel
    end

    # 벽 묶음에서 집 바깥을 보는 세로 면만 칠한다 → 칠한 면 수
    #   1) 위에서 본 벽 자리를 100mm 칸으로 옮긴다 (벽 윗면·바닥면·턱·인방 등 가로로 누운 면이 덮는 칸 = 벽)
    #   2) 벽을 사방으로 부풀려 문·창 자리를 막은 뒤, 바깥 모서리에서부터 빈 칸을 채워 나간다 = 바깥
    #      (부풀리는 양은 집 안으로 물이 새지 않는 가장 작은 값 — 0 ~ 800. 인방·하부턱이 있는 문·창은 이미 막혀 있다)
    #   3) 그 '바깥'을 다시 같은 만큼 벽 쪽으로 넓힌다 → 벽 바로 앞까지 바깥이 된다 (문 자리 안쪽으로는 못 들어온다).
    #      부풀린 채로 두면 꺾인 안쪽 모서리 옆의 짧은 외벽(1600 보다 짧은 면)이 부풀린 옆벽에 덮여 빠진다
    #   4) 세로 면마다 바깥쪽으로 250 떨어진 자리가 '바깥'이면 외벽이다 (면의 1/4 · 가운데 · 3/4 세 군데 가운데 두 군데 이상)
    def self.paint_outside(grp, faces, mat)
      list = outside_faces(faces)
      list.each { |f| f.material = mat }
      list.size
    end

    def self.outside_faces(faces)
      step = 100.mm; grow = 8
      flat = faces.select { |f| f.valid? && f.normal.z.abs > 0.99 }
      return [] if flat.empty?
      bb = Geom::BoundingBox.new
      faces.each { |f| bb.add(f.bounds) }
      pad = 2000.mm
      x0 = bb.min.x - pad; y0 = bb.min.y - pad
      nx = ((bb.max.x + pad - x0) / step).ceil + 1; ny = ((bb.max.y + pad - y0) / step).ceil + 1
      return [] if nx * ny > 1_500_000
      wall = Array.new(ny) { Array.new(nx, false) }
      flat.each do |f|
        fb = f.bounds; z = fb.min.z
        i0 = [((fb.min.x - x0) / step).floor, 0].max; i1 = [((fb.max.x - x0) / step).ceil, nx - 1].min
        j0 = [((fb.min.y - y0) / step).floor, 0].max; j1 = [((fb.max.y - y0) / step).ceil, ny - 1].min
        (j0..j1).each do |j|
          row = wall[j]
          (i0..i1).each do |i|
            next if row[i]
            c = f.classify_point(Geom::Point3d.new(x0 + (i + 0.5) * step, y0 + (j + 0.5) * step, z))
            row[i] = true if c == Sketchup::Face::PointInside || c == Sketchup::Face::PointOnEdge || c == Sketchup::Face::PointOnVertex
          end
        end
      end
      # 한 방향으로 g 칸 넓히기를 가로·세로로 한 번씩 (네모로 부풀리기)
      spread = lambda do |src, g|
        mid = Array.new(ny) { Array.new(nx, false) }
        ny.times do |j|
          row = src[j]; out = mid[j]; last = -10_000
          nx.times { |i| last = i if row[i]; out[i] = true if i - last <= g }
          last = 10_000_000
          (nx - 1).downto(0) { |i| last = i if row[i]; out[i] = true if last - i <= g }
        end
        res = Array.new(ny) { Array.new(nx, false) }
        nx.times do |i|
          last = -10_000
          ny.times { |j| last = j if mid[j][i]; res[j][i] = true if j - last <= g }
          last = 10_000_000
          (ny - 1).downto(0) { |j| last = j if mid[j][i]; res[j][i] = true if last - j <= g }
        end
        res
      end
      free = 0
      wall.each { |row| row.each { |v| free += 1 unless v } }
      # 벽을 g 칸 부풀려 틈을 막고 → 바깥 모서리에서 빈 칸을 채우고 → 그 바깥을 다시 g 칸 벽 쪽으로 넓힌다. [바깥 칸, 집 안 칸 수]
      flood = lambda do |g|
        shut = g.zero? ? wall : spread.call(wall, g)
        out = Array.new(ny) { Array.new(nx, false) }
        stack = [[0, 0]]
        out[0][0] = true
        until stack.empty?
          i, j = stack.pop
          [[i + 1, j], [i - 1, j], [i, j + 1], [i, j - 1]].each do |p, q|
            next if p < 0 || q < 0 || p >= nx || q >= ny || out[q][p] || shut[q][p]
            out[q][p] = true
            stack << [p, q]
          end
        end
        out = spread.call(out, g) unless g.zero?
        cnt = 0
        ny.times { |j| nx.times { |i| out[j][i] = false if wall[j][i]; cnt += 1 if out[j][i] } }
        [out, free - cnt]
      end
      # 틈은 '집 안으로 물이 새지 않는 만큼만' 막는다. 많이 막을수록 폭 좁은 꺾인 자리(1600 안쪽)의 외벽이 집 안으로 잘못 들어간다.
      #   가장 많이 막았을 때(800)의 집 안 넓이를 기준으로, 그 넓이가 거의(97%) 그대로인 가장 작은 막음을 고른다
      outside, inner = flood.call(grow)
      (0...grow).each do |g|
        o, n = flood.call(g)
        next if n < inner * 0.97
        outside = o
        break
      end
      out_at = lambda do |x, y|
        i = ((x - x0) / step).floor; j = ((y - y0) / step).floor
        i >= 0 && j >= 0 && i < nx && j < ny && outside[j][i]
      end
      reach = 250.mm
      wall_at = lambda do |x, y|
        i = ((x - x0) / step).floor; j = ((y - y0) / step).floor
        i >= 0 && j >= 0 && i < nx && j < ny && wall[j][i]
      end
      list = []
      faces.each do |f|
        next unless f.valid? && f.normal.z.abs < 0.01
        xy = f.vertices.map { |v| [v.position.x.to_f, v.position.y.to_f] }
        a = xy.min_by { |q| q[0] * 7.0 + q[1] }; b = xy.max_by { |q| q[0] * 7.0 + q[1] }
        next if Math.hypot(b[0] - a[0], b[1] - a[1]) < 50.mm
        nv = f.normal
        mx = (a[0] + b[0]) / 2.0; my = (a[1] + b[1]) / 2.0
        nv = nv.reverse if wall_at.call(mx + nv.x * 60.mm, my + nv.y * 60.mm) && !wall_at.call(mx - nv.x * 60.mm, my - nv.y * 60.mm)          # 면이 뒤집혀 있으면 벽 바깥쪽으로 본다
        hits = [0.25, 0.5, 0.75].count { |t| out_at.call(a[0] + (b[0] - a[0]) * t + nv.x * reach, a[1] + (b[1] - a[1]) * t + nv.y * reach) }
        next if hits < 2
        list << f
      end
      list
    end

    def self.decorate
      model = Sketchup.active_model
      walls = wall_groups(model)
      if walls.empty?
        UI.messagebox("꾸밀 벽이 없습니다. '벽라인 그리기'로 만든 벽(벽 태그의 묶음)이 있어야 합니다.")
        return
      end
      model.start_operation('벽 꾸미기', true)
      begin
        top_m, out_m = deco_mats(model)
        nt = 0; no = 0
        walls.each do |g|
          g.make_unique if g.respond_to?(:make_unique) && g.definition.count_instances > 1
          faces = g.entities.grep(Sketchup::Face)
          next if faces.empty?
          zmax = faces.flat_map { |f| f.vertices.map { |v| v.position.z } }.max
          # 맨 윗면: 위를 보는 면 가운데 가장 높은 면 (샤시 하부턱 윗면은 낮아서 빠진다)
          faces.each do |f|
            next unless f.normal.z > 0.99 && (f.bounds.min.z - zmax).abs < 0.02
            f.material = top_m
            nt += 1
          end
          # 외벽: 집 바깥에서 물을 부었을 때 물이 닿는 면만. (문 자리는 벽이 끊겨 있어서 '바깥 둘레 선'으로는 못 가린다 — 문으로 물이 새어 들어가지 않게 틈을 막고 본다)
          faces.each { |f| f.material = nil if f.valid? && f.material == out_m }          # 앞서 잘못 칠한 외벽 색은 먼저 벗긴다
          no += paint_outside(g, faces, out_m)
        end
        model.commit_operation
        log("벽 꾸미기: 벽 #{walls.size}개 · 윗면 #{nt} · 외벽 면 #{no}")
        Sketchup.status_text = "벽 꾸미기: 윗면 #{nt}곳을 짙은 회색으로, 외벽 면 #{no}곳을 아파트 외벽으로 칠했습니다."
      rescue StandardError => e
        model.abort_operation
        log("벽 꾸미기 오류: #{e.class}: #{e.message}")
        UI.messagebox("벽을 꾸미지 못했습니다.\n#{e.class}: #{e.message}")
      end
    end

    # ---- 도면 넣기: 캡처해서 복사해 둔 도면 그림을 Ctrl+V 로 바닥에 깐다 (파일로 저장할 필요가 없다) ----
    PASTE_HTML = <<-HTML unless defined?(PASTE_HTML)
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
html,body{margin:0;height:100%;font-family:'Malgun Gothic',sans-serif;background:#f3f4f6;color:#222;overflow:hidden}
#box{position:absolute;left:14px;right:14px;top:14px;bottom:14px;border:2px dashed #9aa3af;border-radius:10px;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;background:#fff}
b{font-size:19px}p{margin:8px 0 0;font-size:13px;color:#5b6676}#msg{color:#c2410c;min-height:18px}
</style></head><body><div id="box" tabindex="0"><b>여기서 Ctrl + V</b><p>캡처해서 복사해 둔 도면이 바닥에 깔립니다</p><p id="msg"></p></div>
<script>
var busy=false;
function say(t){document.getElementById('msg').textContent=t;}
document.addEventListener('paste',function(ev){
  if(busy)return;
  var items=(ev.clipboardData||{}).items||[],f=null;
  for(var i=0;i<items.length;i++){if(items[i].type&&items[i].type.indexOf('image')===0){f=items[i].getAsFile();break;}}
  ev.preventDefault();
  if(!f){say('복사해 둔 그림이 없습니다. 도면을 캡처(복사)한 뒤 다시 Ctrl+V 를 눌러 주세요.');return;}
  busy=true;say('도면을 넣는 중…');
  var rd=new FileReader();
  rd.onload=function(){
    var img=new Image();
    img.onload=function(){
      var c=document.createElement('canvas');c.width=img.width;c.height=img.height;c.getContext('2d').drawImage(img,0,0);
      sketchup.put(c.toDataURL('image/png'));
    };
    img.onerror=function(){busy=false;say('그림을 읽지 못했습니다.');};
    img.src=rd.result;
  };
  rd.readAsDataURL(f);
});
function failed(t){busy=false;say(t);}
window.onload=function(){document.getElementById('box').focus();};
</script></body></html>
    HTML

    def self.paste_plan
      if @paste && @paste.visible?
        @paste.bring_to_front
        return
      end
      @paste = UI::HtmlDialog.new(dialog_title: '도면 넣기', preferences_key: 'DabinWallTracerPaste', width: 380, height: 210, resizable: false, style: UI::HtmlDialog::STYLE_DIALOG)
      dlg = @paste
      dlg.add_action_callback('put') do |_ctx, data|
        begin
          b64 = data.to_s.sub(/\Adata:image\/\w+;base64,/, '')
          bin = b64.unpack1('m')
          raise '그림이 비어 있습니다.' if bin.nil? || bin.bytesize < 100
          dir = File.join(File.dirname(__FILE__), '_info')
          Dir.mkdir(dir) unless File.directory?(dir)
          # 예전에 넣은 것은 5장만 남긴다
          old = Dir.glob(File.join(dir, 'plan_*.png')).sort
          old[0...-4].each { |f| File.delete(f) rescue nil } if old.size > 4
          path = File.join(dir, "plan_#{Time.now.strftime('%Y%m%d_%H%M%S')}.png")
          File.binwrite(path, bin)
          rep = Sketchup::ImageRep.new(path)
          model = Sketchup.active_model
          model.start_operation('도면 넣기', true)
          # 크기는 어림(1픽셀 = 15mm)으로 깔아 둔다. 정확한 크기는 줄자로 맞춘다
          # 도면은 '도면' 태그의 묶음 안에 넣는다 (태그를 끄면 도면만 숨는다)
          grp = model.active_entities.add_group
          img = grp.entities.add_image(path, ORIGIN, (rep.width * 15).mm)
          raise '도면을 넣지 못했습니다.' unless img
          grp.name = '도면'
          grp.layer = model.layers['도면'] || model.layers.add('도면')
          model.commit_operation
          model.selection.clear
          model.selection.add(grp)
          model.active_view.zoom_extents
          log("도면 넣기: #{rep.width}x#{rep.height}")
          Sketchup.status_text = '도면 넣기: 도면을 바닥에 깔았습니다. 줄자로 크기를 맞춘 뒤 벽라인 그리기를 누르세요.'
          dlg.close
        rescue StandardError => e
          (Sketchup.active_model.abort_operation rescue nil)
          log("도면 넣기 오류: #{e.class}: #{e.message}")
          dlg.execute_script("failed(#{("도면을 넣지 못했습니다: " + e.message).inspect})")
        end
      end
      dlg.set_html(PASTE_HTML)
      dlg.center
      dlg.show
    end

    unless file_loaded?(__FILE__)
      icon_dir = File.join(File.dirname(__FILE__), 'icons')
      cmd = UI::Command.new(PLUGIN_NAME) { run }
      cmd.small_icon = File.join(icon_dir, 'wall_16.png')
      cmd.large_icon = File.join(icon_dir, 'wall_24.png')
      cmd.tooltip = PLUGIN_NAME
      cmd.status_bar_text = '도면을 고르고 누르면 벽 테두리를 따라 벽을 세웁니다. (도면이 하나뿐이면 고르지 않아도 됩니다)'
      cmd.menu_text = PLUGIN_NAME

      cmdp = UI::Command.new('도면 넣기') { paste_plan }
      cmdp.small_icon = File.join(icon_dir, 'plan_16.png')
      cmdp.large_icon = File.join(icon_dir, 'plan_24.png')
      cmdp.tooltip = '도면 넣기'
      cmdp.status_bar_text = '캡처해서 복사해 둔 도면을 Ctrl+V 로 바닥에 깝니다 (파일로 저장하지 않아도 됩니다).'
      cmdp.menu_text = '도면 넣기 (Ctrl+V)'

      cmdd = UI::Command.new('벽 꾸미기') { decorate }
      cmdd.small_icon = File.join(icon_dir, 'deco_16.png')
      cmdd.large_icon = File.join(icon_dir, 'deco_24.png')
      cmdd.tooltip = '벽 꾸미기'
      cmdd.status_bar_text = '벽 맨 윗면을 짙은 회색(RGB 76)으로, 바깥을 보는 외벽을 아파트 외벽처럼 칠합니다. (벽을 고르지 않으면 벽 전부)'
      cmdd.menu_text = '벽 꾸미기 (윗면 · 외벽)'

      tb = UI::Toolbar.new('벽라인')
      tb.add_item(cmd)
      tb.add_item(cmdp)
      tb.add_item(cmdd)
      tb.restore  # 처음 설치하면 툴바가 바로 보이게

      UI.menu('Extensions').add_item(cmd)
      UI.menu('Extensions').add_item(cmdp)
      UI.menu('Extensions').add_item(cmdd)
      UI.add_context_menu_handler do |menu|
        menu.add_item(cmd)
      end
      file_loaded(__FILE__)
    end
  end
end
