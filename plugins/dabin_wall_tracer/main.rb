# encoding: UTF-8
# =============================================================================
#  다빈 벽라인 그리기 (Dabin Wall Tracer) v1.0
#  오늘의집(3D 평면도) 도면 이미지에서 진한 회색 '벽'만 골라
#  외곽선을 따서 벽 면(+ 원하면 벽 높이까지)을 자동으로 만들어 줍니다.
#
#  사용법
#   1) 파일 > 가져오기 로 도면 이미지를 불러와 바닥(빨강/초록 축 평면)에 놓기
#   2) 줄자 도구로 도면 치수에 맞게 스케일 맞추기
#   3) 이미지를 선택해 그룹 만들기 (그룹이 아니어도 이미지만 선택해도 됨)
#   4) 그룹(또는 이미지)을 선택하고  확장 프로그램 > 다빈 벽라인 그리기
#
#  설치: 창 > 확장 프로그램 관리자 > 확장 설치 > dabin_wall_tracer.rbz
#  설치하면 '다빈 벽라인' 툴바(아이콘 버튼)가 생깁니다.
#  필요 버전: SketchUp 2018 이상 (ImageRep 사용)
# =============================================================================

module DabinWallTracer

  # ---------------------------------------------------------------------------
  #  Core : 스케치업과 무관한 순수 이미지 처리 (픽셀 → 벽 외곽선)
  # ---------------------------------------------------------------------------
  module Core
    module_function

    # rgb   : 길이 w*h*3 의 정수 배열 (위쪽 행부터, 왼→오)
    # 반환  : { loops: [[ [x,y], ... ], ...], thickness: t, scale: s }
    #         좌표는 원본 이미지 픽셀 기준, y 는 아래로 증가
    def trace(rgb, w, h, opts = {})
      max_dim = opts[:max_dim] || 1600
      step = [(([w, h].max) / max_dim.to_f).ceil, 1].max
      sw = (w + step - 1) / step
      sh = (h + step - 1) / step

      # --- 1. 회색 픽셀 분류 + 벽 색(가장 많은 진회색) 찾기 -----------------
      lum  = Array.new(sw * sh, -1)
      dy   = Array.new(sw * sh, 0)
      yl   = Array.new(sw * sh, 0) # 노란 점 픽셀 밝기(r+g), 0 = 노랑 아님
      hist = Array.new(256, 0)
      sh.times do |y|
        row = y * step * w
        sw.times do |x|
          i = (row + x * step) * 3
          r = rgb[i]; g = rgb[i + 1]; b = rgb[i + 2]
          mx = r > g ? (r > b ? r : b) : (g > b ? g : b)
          mn = r < g ? (r < b ? r : b) : (g < b ? g : b)
          # 반투명 노란 점(벽 끝 표시) 밑에 벽이 깔린 부분 = 어두운 노랑
          # 노란 점: 채도 높은 노랑 (나무 바닥 같은 갈색/베이지는 제외)
          if r > 120 && g * 10 >= r * 8 && b * 10 <= r * 4 && g <= r + 10
            yl[y * sw + x] = r + g
          end
          next if mx - mn > 12
          l = (r + g + b) / 3
          lum[y * sw + x] = l
          hist[l] += 1 if l >= 30 && l <= 160
        end
      end
      wall_l = opts[:wall_lum] || hist.each_with_index.max_by { |c, _| c }[1]
      tol = opts[:tol] || 18

      raw = Array.new(sw * sh, 0)
      light = Array.new(sw * sh, 0)
      dark  = Array.new(sw * sh, 0)
      edge_ok = Array.new(sw * sh, 0)
      (sw * sh).times do |i|
        l = lum[i]
        raw[i] = 1 if l >= 0 && (l - wall_l).abs <= tol
        dark[i] = 1 if l >= 0 && l < wall_l - tol
        edge_ok[i] = 1 if l >= 0 && l <= wall_l + tol + 10   # 벽 테두리선(진하거나 약간 밝은 회색)
        # 모서리 동그라미가 될 수 있는 밝은 회색(배경 흰색은 제외)
        light[i] = 1 if raw[i] == 0 && l >= 100 && l <= 242
      end

      # --- 2. 벽 두께 추정 (가로/세로 연속 길이의 최빈값) --------------------
      t = estimate_thickness(raw, sw, sh)
      return { loops: [], thickness: 0, scale: step, wall_lum: wall_l } if t <= 0

      # --- 벽 안을 지나가는 치수 눈금선(진한 사선) 자국 메우기
      fill_dark_lines(raw, dark, sw, sh, 3)

      # --- 노란 점(벽 끝 표시): 점 안에서 벽이 비치는 진한 쪽과 밝은 쪽의 경계에서 벽을 끝냄
      mark_wall_ends(raw, yl, sw, sh, t)

      # --- 모서리 동그라미 찾아서 벽으로 칠하기 (동그라미 무시하고 벽 잇기)
      paint_circles(raw, light, sw, sh, t)
      bridge_walls(raw, light, sw, sh, (t * 1.7).round, t + 3)
      # --- 문틀: 벽 끝에 붙은 검정/회색 띠(문틀)까지 벽으로 늘림

      open_k  = [[(t * 0.4).round, 3].max, t - 1].min
      open_k  = 3 if open_k < 3
      open_k += 1 if open_k.even?
      close_k = 3
      close_k = 5 if t >= 16
      gap = (t * 1.6).round      # 모서리 원(조인트 표시) 크기까지 메움
      long = t + 3               # 두께보다 길게 이어지면 그 방향 벽
      min_area = (t * t * 1.2).round

      # --- 3. 여백(pad) 붙인 격자에서 열림(가는 선 제거) → 닫힘(모서리 원/틈 메움)
      pad = gap + 4
      pw = sw + pad * 2
      ph = sh + pad * 2
      m = Array.new(pw * ph, 0)
      lg = Array.new(pw * ph, 0)
      eo = Array.new(pw * ph, 0)
      pl = Array.new(pw * ph, -1)
      sh.times do |y|
        src = y * sw
        dst = (y + pad) * pw + pad
        sw.times { |x| m[dst + x] = raw[src + x]; lg[dst + x] = light[src + x]; eo[dst + x] = edge_ok[src + x]; pl[dst + x] = lum[src + x] }
      end

      m = dilate(erode(m, pw, ph, open_k), pw, ph, open_k)   # opening
      # m = fill_joints(m, pw, ph, gap, long)                   # 모서리/이음부 원 메우기
      m = erode(dilate(m, pw, ph, close_k), pw, ph, close_k) # 잔틈 정리
      m = remove_small(m, pw, ph, min_area)
      # 동그라미 주변에 남은 자잘한 돌기/홈 정리
      sk = (t * 0.45).round
      sk = 3 if sk < 3
      sk += 1 if sk.even?
      m = dilate(erode(m, pw, ph, sk), pw, ph, sk)
      m = erode(dilate(m, pw, ph, sk), pw, ph, sk)
      # 문틀: 벽 끝에 붙은 검정/회색 띠(문틀)까지 벽으로 늘림 (다듬기 뒤에 해야 얇은 띠가 안 지워짐)
      fr = extend_frames(m, pl, pw, ph, [(t * 0.9).round, 4].max, t + 3)
      # 문틀로 붙인 픽셀의 꼭짓점 → 계단 펴기에서 보호
      prot = {}
      fr.each do |i|
        fx = i % pw; fy = i / pw
        prot[[fx, fy]] = true; prot[[fx + 1, fy]] = true; prot[[fx, fy + 1]] = true; prot[[fx + 1, fy + 1]] = true
      end
      # 벽 테두리선까지만 정확히 넓힘: 바로 옆 픽셀이 '벽 테두리 색'일 때만 1픽셀씩 (최대 2번)
      2.times do
        d = dilate(m, pw, ph, 3)
        (pw * ph).times { |i| m[i] = 1 if d[i] == 1 && eo[i] == 1 }
      end

      # --- 4. 외곽선 추적 ----------------------------------------------------
      loops = trace_loops(m, pw, ph)
      axis_loops = []
      diag_loops = []
      loops.each do |lp|
        # 사선 벽이 있는 외곽선인지 확인: 계단 모양을 직선으로 줄여 봤을 때 긴 사선 구간이 있으면 사선 외곽선
        lp0 = remove_collinear(lp)
        dp = dp_closed(lp0, 1.5)
        dpw = dp_closed(lp0, [t * 0.3, 2.0].max)
        if lp0.size >= 4 && (has_diagonal?(dp, t * 2) || has_diagonal?(dpw, t * 3))
          fitted = axis_fit(dp_closed(lp0, 2.0), t)
          diag_loops << fitted.map { |x, y| [(x - pad) * step, (y - pad) * step] } if fitted.size >= 3
        else
          lp = simplify(lp, [(t * 0.35).round, 2].max, prot)
          axis_loops << lp.map { |x, y| [(x - pad) * step, (y - pad) * step] }
        end
      end
      axis_loops.reject! { |lp| lp.size < 4 }
      loops = regularize(axis_loops + diag_loops, [(t * step * 0.2).round, 2].max, t * step * 8)
      na = axis_loops.size
      axis_part = loops[0...na].select { |lp| lp.each_with_index.all? { |p, i| q = lp[(i + 1) % lp.size]; p[0] == q[0] || p[1] == q[1] } }
      other = loops - axis_part
      # 겹치거나 꼬인 외곽선을 깨끗한 닫힌 선으로 다시 정리 (스케치업 면 생성 실패 방지) - 가로세로 외곽선만
      jog = [(t * step * 0.2).round, 2].max
      loops = loops.reject { |lp| area(lp).abs < (t * step)**2 * 0.8 }   # 벽 두께보다 작은 부스러기 조각 제거
      notch = [(t * step * 0.3).round, 3].max
      loops = retrace(axis_part).map { |lp| clean_jogs(lp, jog, notch) }.reject { |lp| lp.size < 4 } +
              other.map { |lp| clean_jogs(lp, jog, notch) }.reject { |lp| lp.size < 3 }

      { loops: loops, thickness: t * step, scale: step, wall_lum: wall_l }
    end

    # 벽 이음부의 원 표시 때문에 끊긴 곳 메우기.
    #  - 가로로 길게 뻗은 벽(hlong) 끝, 세로로 길게 뻗은 벽(vlong) 끝 사이의 틈만 메움
    #  - 방 안쪽 모서리는 가로/세로 '두께 방향' 벽만 닿으므로 메워지지 않음
    # 동그라미 = 작고 둥근 밝은 회색 덩어리이면서 벽에 붙어 있는 것.
    # 찾으면 그 네모 범위를 통째로 벽으로 칠해서 벽을 이어 줌.
    def paint_circles(raw, light, w, h, t)
      n = w * h
      # 가는 선(모눈선·치수선)을 지우고 '덩어리'만 남김 → 동그라미가 모눈선과 붙어도 분리됨
      k = (t * 0.45).round
      k = 3 if k < 3
      k += 1 if k.even?
      lt = dilate(erode(light, w, h, k), w, h, k)
      seen = Array.new(n, false)
      max_side = (t * 1.9).round
      min_side = [(t * 0.6).round, 3].max
      n.times do |s0|
        next if lt[s0] == 0 || seen[s0]
        stack = [s0]; seen[s0] = true
        x0 = x1 = s0 % w; y0 = y1 = s0 / w; cnt = 0
        too_big = false
        until stack.empty?
          p = stack.pop
          cnt += 1
          px = p % w; py = p / w
          x0 = px if px < x0; x1 = px if px > x1
          y0 = py if py < y0; y1 = py if py > y1
          too_big = true if x1 - x0 > max_side || y1 - y0 > max_side
          [p - 1, p + 1, p - w, p + w].each do |q|
            next if q < 0 || q >= n || seen[q] || lt[q] == 0
            next if (q == p - 1 && px == 0) || (q == p + 1 && px == w - 1)
            seen[q] = true
            stack << q
          end
        end
        long_ok = (x1 - x0 <= max_side * 2.2 && y1 - y0 <= max_side) || (y1 - y0 <= max_side * 2.2 && x1 - x0 <= max_side)
        next if too_big
        # 동그라미 두 개가 붙어서 길쭉해진 덩어리는 동그라미 크기로 쪼개서 각각 처리
        boxes = []
        bw0 = x1 - x0 + 1; bh0 = y1 - y0 + 1
        boxes << [x0, y0, x1, y1]
        split = boxes.size > 1
        boxes.each do |bx0, by0, bx1, by1|
        x0, y0, x1, y1 = bx0, by0, bx1, by1
        bw = x1 - x0 + 1; bh = y1 - y0 + 1
        next if bw < min_side || bh < min_side
        next if bw > bh * 1.6 || bh > bw * 1.6          # 둥근(정사각형 비율) 것만
        next if !split && cnt < bw * bh * 0.5             # 속이 찬 것만
        # 둥근지 확인: 동그라미는 네모 칸의 약 80%만 차고, 타일·네모 칸은 거의 100% 참
        inbox = 0
        (y0..y1).each { |y| (x0..x1).each { |x| inbox += 1 if lt[y * w + x] == 1 } }
        $stderr.puts "[circle] #{x0},#{y0}-#{x1},#{y1} fill=#{(inbox.to_f / (bw * bh)).round(2)}" if $DABIN_DEBUG
        next if inbox > bw * bh * 0.9
        # 네 귀퉁이(동그라미 바깥)는 밝은 회색이 아니어야 함 → 타일 바닥 같은 네모 칸 제외
        lc = [[x0 - 1, y0 - 1], [x1 + 1, y0 - 1], [x0 - 1, y1 + 1], [x1 + 1, y1 + 1]].count { |x, y| x >= 0 && y >= 0 && x < w && y < h && light[y * w + x] == 1 }
        $stderr.puts "   corners_light=#{lc}" if $DABIN_DEBUG
        next if lc > 2
        wall_at = ->(x, y) { x >= 0 && y >= 0 && x < w && y < h && raw[y * w + x] == 1 }
        # 동그라미 바깥 1~4픽셀 안에 벽이 있는지 (얇은 벽 띠도 놓치지 않게 범위로 확인)
        # 진짜 벽만 인정: 바깥 1~8픽셀 중 5개 이상이 벽 (테두리선·치수선 같은 가는 선은 제외)
        near = ->(x, y, dx, dy) { (1..8).count { |d| wall_at.(x + dx * d, y + dy * d) } >= 5 }
        cx0, cy0, cx1, cy1 = x0, y0, x1, y1
        sw0 = cx1 - cx0 + 1
        top = (cx0..cx1).select { |x| near.(x, cy0, 0, -1) }
        bot = (cx0..cx1).select { |x| near.(x, cy1, 0, 1) }
        lef = (cy0..cy1).select { |y| near.(cx0, y, -1, 0) }
        rig = (cy0..cy1).select { |y| near.(cx1, y, 1, 0) }
        # 동그라미는 '벽 끝'에 붙어 있음: 어느 한 변이 벽으로 덮여 있고,
        # 그 벽이 동그라미 폭 정도에서 끝나야 함 (치수 글자 박스처럼 긴 벽 옆면에 붙은 건 제외)
        ends_ok = lambda do |cells, dx, dy, a, b|
          # a, b: 변 양 끝 바깥쪽 대각선 지점 → 거기는 벽이 아니어야 함
          cells.size >= ((dx == 0 ? cx1 - cx0 : cy1 - cy0) + 1) * 0.6 && !near.(a[0], a[1], dx, dy) && !near.(b[0], b[1], dx, dy)
        end
        is_end = ends_ok.(top, 0, -1, [cx0 - 5, cy0], [cx1 + 5, cy0]) ||
                 ends_ok.(bot, 0, 1, [cx0 - 5, cy1], [cx1 + 5, cy1]) ||
                 ends_ok.(lef, -1, 0, [cx0, cy0 - 5], [cx0, cy1 + 5]) ||
                 ends_ok.(rig, 1, 0, [cx1, cy0 - 5], [cx1, cy1 + 5])
        $stderr.puts "   sides top=#{top.minmax} bot=#{bot.minmax} lef=#{lef.minmax} rig=#{rig.minmax} is_end=#{is_end}" if $DABIN_DEBUG
        # 사선 벽에 붙은 동그라미: 대각선 방향 양쪽(↗↙ 또는 ↖↘)에 벽이 있으면 동그라미 모양 그대로 벽으로 칠함
        # (가로/세로 띠로 칠하면 사선 밖으로 네모 턱이 튀어나옴)
        dg0 = ->(x, y) { (0..2).any? { |e| wall_at.(x + e, y) || wall_at.(x - e, y) } }
        # 모서리 바깥 대각선 방향으로 3, 6, 9픽셀 모두 벽이어야 '사선 벽'으로 인정 (글자·치수선 제외)
        # 진짜 사선 벽이면 대각선 방향으로 벽 두께의 2배 넘게 계속 벽 (가로/세로 벽 모서리는 금방 벽을 벗어남)
        dsteps = (0..(t * 2).round).step(3).to_a
        dgd = ->(x, y, sx, sy) { dsteps.all? { |k| dg0.(x + sx * k, y + sy * k) } }
        bl = dgd.(cx0 - 3, cy1 + 3, -1, 1); tr = dgd.(cx1 + 3, cy0 - 3, 1, -1)
        tl = dgd.(cx0 - 3, cy0 - 3, -1, -1); br = dgd.(cx1 + 3, cy1 + 3, 1, 1)
        d1 = bl && tr
        d2 = tl && br
        diag_ring = [bl, tr, tl, br].count(true)
        if ((d1 || d2) || (diag_ring >= 2 && !is_end)) && (!is_end || diag_ring >= 3 || (top.size < sw0 * 0.9 && bot.size < sw0 * 0.9 && lef.size < (cy1 - cy0 + 1) * 0.9 && rig.size < (cy1 - cy0 + 1) * 0.9))
          (cy0 - 2..cy1 + 2).each do |y|
            (cx0 - 2..cx1 + 2).each do |x|
              next if x < 0 || y < 0 || x >= w || y >= h
              rr = ((x - (cx0 + cx1) / 2.0) / ((cx1 - cx0) / 2.0 + 1.5))**2 + ((y - (cy0 + cy1) / 2.0) / ((cy1 - cy0) / 2.0 + 1.5))**2
              raw[y * w + x] = 1 if rr <= 1.0
            end
          end
          next
        end
        next unless is_end
        # 약하게 닿은 쪽(변 길이의 40% 미만)은 무시
        sw_ = cx1 - cx0 + 1; sh_ = cy1 - cy0 + 1
        top = [] if top.size < sw_ * 0.4
        bot = [] if bot.size < sw_ * 0.4
        lef = [] if lef.size < sh_ * 0.4
        rig = [] if rig.size < sh_ * 0.4
        # 벽 쪽으로는 4픽셀 더(빈틈 없이), 벽 없는 쪽은 동그라미 끝까지만
        ex0 = lef.empty? ? cx0 : [cx0 - 4, 0].max
        ex1 = rig.empty? ? cx1 : [cx1 + 4, w - 1].min
        ey0 = top.empty? ? cy0 : [cy0 - 4, 0].max
        ey1 = bot.empty? ? cy1 : [cy1 + 4, h - 1].min
        paint = lambda do |xa, xb, ya, yb|
          (ya..yb).each { |y| (xa..xb).each { |x| raw[y * w + x] = 1 } }
        end
        hrows = lef + rig
        vcols = top + bot
        # 가로 벽 띠: 가로 벽의 두께(행 범위)만큼, 동그라미를 가로질러
        paint.(ex0, ex1, hrows.min, hrows.max) unless hrows.empty?
        # 세로 벽 띠: 세로 벽의 두께(열 범위)만큼, 동그라미를 세로질러
        paint.(vcols.min, vcols.max, ey0, ey1) unless vcols.empty?
        end
      end
      raw
    end

    # 노란 점 하나하나에 대해:
    #  1) 점의 어느 쪽(좌/우/위/아래)에 벽이 붙어 있는지 찾음
    #  2) 벽 두께 범위의 줄마다 '진한 노랑 → 밝은 노랑' 바뀌는 위치를 찾고, 그 중간값을 경계선으로 정함
    #  3) 벽을 그 경계선까지 반듯한 네모로 연장
    def mark_wall_ends(raw, yl, w, h, t)
      n = w * h
      seen = Array.new(n, false)
      at = ->(x, y) { x >= 0 && y >= 0 && x < w && y < h && raw[y * w + x] == 1 }
      n.times do |s0|
        next if yl[s0] == 0 || seen[s0]
        stack = [s0]; seen[s0] = true; pix = []
        x0 = x1 = s0 % w; y0 = y1 = s0 / w
        until stack.empty?
          p = stack.pop
          pix << p
          px = p % w; py = p / w
          x0 = px if px < x0; x1 = px if px > x1
          y0 = py if py < y0; y1 = py if py > y1
          [p - 1, p + 1, p - w, p + w].each do |q|
            next if q < 0 || q >= n || seen[q] || yl[q] == 0
            next if (q == p - 1 && px == 0) || (q == p + 1 && px == w - 1)
            seen[q] = true
            stack << q
          end
        end
        next if pix.size < 6
        next if (x1 - x0) > t * 3 || (y1 - y0) > t * 3
        # 점 가장자리(바닥/벽과 섞인 픽셀)는 빼고 속 픽셀만으로 판단
        core = pix.select do |p|
          px = p % w
          px > 0 && px < w - 1 && yl[p - 1] > 0 && yl[p + 1] > 0 && p - w >= 0 && yl[p - w] > 0 && p + w < n && yl[p + w] > 0
        end
        core = pix if core.size < 6
        vals = core.map { |p| yl[p] }.sort
        hi = vals[(vals.size * 0.9).floor]
        mid = [hi - 15, 448].max           # 밝은 노랑 = 가장 밝은 무리에서 15 이내 (점 전체가 진하면 밝은 쪽 없음)
        dark_cnt = vals.count { |v| v < mid }
        next if dark_cnt < vals.size * 0.15 # 진한 쪽이 거의 없음 = 밑에 벽 없음
        bright = ->(x, y) { x >= 0 && y >= 0 && x < w && y < h && yl[y * w + x] >= mid }

        # 붙어 있는 쪽 찾기: 점 바깥 1~2픽셀에서 벽 픽셀 개수
        sides = {
          left:   (y0..y1).select { |y| at.(x0 - 1, y) || at.(x0 - 2, y) },
          right:  (y0..y1).select { |y| at.(x1 + 1, y) || at.(x1 + 2, y) },
          top:    (x0..x1).select { |x| at.(x, y0 - 1) || at.(x, y0 - 2) },
          bottom: (x0..x1).select { |x| at.(x, y1 + 1) || at.(x, y1 + 2) }
        }
        side, band = sides.max_by { |_, v| v.size }
        next if band.size < [t * 0.5, 2].max
        band = (band.min..band.max).to_a

        # 벽 방향으로 한 칸씩 가면서, 벽 두께 범위의 평균 밝기가 '밝은 노랑'이 되는 첫 위치 = 경계
        #  (잡티/번짐에 흔들리지 않도록 평균을 쓰고, 두 칸 연속 밝아야 인정)
        prof = lambda do |c|
          vs = band.map { |k| side == :left || side == :right ? (c >= 0 && c < w ? yl[k * w + c] : 0) : (c >= 0 && c < h ? yl[c * w + k] : 0) }
          vs = vs.select { |v| v > 0 }
          vs.size < band.size * 0.5 ? nil : vs.sum.to_f / vs.size
        end
        bright_at = ->(c) { v = prof.(c); v && v >= mid }
        e = nil
        case side
        when :left   then (x0..x1).each { |c| if bright_at.(c) && bright_at.(c + 1) then e = c; break end }
        when :right  then x1.downto(x0) { |c| if bright_at.(c) && bright_at.(c - 1) then e = c; break end }
        when :top    then (y0..y1).each { |c| if bright_at.(c) && bright_at.(c + 1) then e = c; break end }
        when :bottom then y1.downto(y0) { |c| if bright_at.(c) && bright_at.(c - 1) then e = c; break end }
        end
        if e.nil?
          # 밝은 노랑이 없음 = 점이 다른 물건(주방 상판 등)에 가려 벽 위 부분만 보임 → 점 끝까지 벽
          e = case side
              when :left then x1 + 1
              when :right then x0 - 1
              when :top then y1 + 1
              else y0 - 1
              end
        end
        $stderr.puts "[marker] bbox x#{x0}-#{x1} y#{y0}-#{y1} side=#{side} band=#{band.min}-#{band.max} e=#{e} mid=#{mid}" if $DABIN_DEBUG
        case side
        when :left   then band.each { |y| (x0 - 2...e).each { |x| raw[y * w + x] = 1 if x >= 0 } }
        when :right  then band.each { |y| (e + 1..x1 + 2).each { |x| raw[y * w + x] = 1 if x < w } }
        when :top    then band.each { |x| (y0 - 2...e).each { |y| raw[y * w + x] = 1 if y >= 0 } }
        when :bottom then band.each { |x| (e + 1..y1 + 2).each { |y| raw[y * w + x] = 1 if y < h } }
        end
      end
      raw
    end

    # 진한 픽셀 중, 가로나 세로 양쪽 r픽셀 안에 벽이 있는 것 = 벽 안의 눈금선 → 벽으로
    # (벽 테두리 진한 선은 한쪽에만 벽이 있어서 제외됨)
    # 같은 줄에서 벽이 끊겼다가 (동그라미 폭 이내의 밝은 회색 구간 뒤) 다시 벽이 나오면 그 사이를 벽으로 메움.
    # 끊긴 쪽 벽 중 하나는 그 방향으로 길게 뻗은 진짜 벽이어야 함 → 문/창 자리(넓음)나 엉뚱한 곳은 안 메워짐.
    def bridge_walls(raw, light, w, h, gap, long)
      add = []
      2.times do |dir|
        na = dir == 0 ? h : w
        nb = dir == 0 ? w : h
        idx = dir == 0 ? ->(a, b) { a * w + b } : ->(a, b) { b * w + a }
        na.times do |a|
          b = 0
          last_end = nil   # 직전 벽 구간 [시작, 끝)
          while b < nb
            if raw[idx.(a, b)] == 1
              s0 = b
              b += 1 while b < nb && raw[idx.(a, b)] == 1
              if last_end
                ls, le = last_end
                g = s0 - le
                if g > 0 && g <= gap && le - ls >= long && b - s0 >= long && [le - ls, b - s0].max >= long * 2
                  if (le...s0).all? { |k| light[idx.(a, k)] == 1 }
                    (le...s0).each { |k| add << idx.(a, k) }
                  end
                end
              end
              last_end = [s0, b]
            else
              b += 1
            end
          end
        end
      end
      add.each { |i| raw[i] = 1 }
      raw
    end

    # 벽 끝(그 방향으로 길게 뻗은 벽) 다음에 무채색 어두운~중간 회색 픽셀(문틀 선·띠)이 이어지다가
    # 흰색(문/창 자리)이 나오면, 그 문틀 부분까지 벽으로 늘림. 나무·타일 바닥(유채색/밝은색)에서는 안 늘어남.
    def extend_frames(raw, lum, w, h, fmax, long)
      t = long - 3
      frame_px = ->(i) { l = lum[i]; l >= 0 && l < 245 }   # 무채색이면서 흰색이 아닌 것 (문틀 선·띠·동그라미 가장자리)
      white_px = ->(i) { l = lum[i]; l >= 245 }             # 흰 문/창 자리
      minrun = [(t * 0.6).round, 3].max
      total = []
      2.times do |dir|
        na = dir == 0 ? h : w
        nb = dir == 0 ? w : h
        idx = dir == 0 ? ->(a, b) { a * w + b } : ->(a, b) { b * w + a }
        cand = Array.new(w * h, 0)
        na.times do |a|
          b = 0
          while b < nb
            unless raw[idx.(a, b)] == 1
              b += 1
              next
            end
            s0 = b
            b += 1 while b < nb && raw[idx.(a, b)] == 1
            next if b - s0 < minrun
            [[b, 1], [s0 - 1, -1]].each do |st, dd|
              k = 0; q = st; darkest = 255; lightn = 0
              while q >= 0 && q < nb && k < fmax && frame_px.(idx.(a, q))
                l = lum[idx.(a, q)]; darkest = l if k >= 1 && l < darkest   # 첫 픽셀(벽 테두리선)은 빼고
                lightn += 1 if l >= 200
                break if lightn > 2          # 연한 회색(타일 바닥 등)이 3픽셀 이상이면 문틀 아님
                k += 1; q += dd
              end
              next if lightn > 2
              next if k == 0 || q < 0 || q >= nb
              next unless white_px.(idx.(a, q))   # 문틀 뒤가 흰 문/창 자리일 때만
              next if darkest > 100               # 문틀에는 진한 선이 있음 (타일 줄눈 등 제외)
              q2 = st
              k.times { cand[idx.(a, q2)] = 1; q2 += dd }
            end
          end
        end
        # 덩어리별로: 늘어나는 방향과 수직인 폭이 '벽 두께 정도'인 것만 문틀로 인정
        seen = Array.new(w * h, false)
        (w * h).times do |s1|
          next if cand[s1] == 0 || seen[s1]
          st = [s1]; seen[s1] = true; pix = []
          x0 = x1 = s1 % w; y0 = y1 = s1 / w
          until st.empty?
            p = st.pop; pix << p; px = p % w; py = p / w
            x0 = px if px < x0; x1 = px if px > x1; y0 = py if py < y0; y1 = py if py > y1
            [p - 1, p + 1, p - w, p + w].each do |q|
              next if q < 0 || q >= w * h || seen[q] || cand[q] == 0
              next if (q == p - 1 && px == 0) || (q == p + 1 && px == w - 1)
              seen[q] = true; st << q
            end
          end
          across = dir == 0 ? (y1 - y0 + 1) : (x1 - x0 + 1)
          depth = dir == 0 ? (x1 - x0 + 1) : (y1 - y0 + 1)
          next if across < t * 0.6 || across > t * 1.8
          next if depth < 3
          # 문틀은 반듯한 네모 띠 → 네모 칸의 85% 이상이 차 있어야 함 (치수 글자처럼 들쭉날쭉하면 제외)
          next if pix.size < across * depth * 0.7
          total.concat(pix)
        end
      end
      total.each { |i| raw[i] = 1 }
      total
    end

    # 오츠 방식: 두 무리(진한/밝은)로 가장 잘 나뉘는 경계값
    def otsu(sorted_vals)
      n = sorted_vals.size
      total = sorted_vals.sum.to_f
      best = sorted_vals.first + 0.5
      best_v = -1.0
      sum0 = 0.0
      (0...n - 1).each do |i|
        sum0 += sorted_vals[i]
        next if sorted_vals[i] == sorted_vals[i + 1]
        n0 = i + 1; n1 = n - n0
        m0 = sum0 / n0; m1 = (total - sum0) / n1
        v = n0 * n1 * (m0 - m1)**2
        if v > best_v
          best_v = v
          best = (sorted_vals[i] + sorted_vals[i + 1]) / 2.0
        end
      end
      best
    end

    def fill_dark_lines(raw, dark, w, h, r)
      add = []
      h.times do |y|
        w.times do |x|
          i = y * w + x
          next if dark[i] == 0
          l = (1..r).any? { |k| x - k >= 0 && raw[i - k] == 1 }
          rr = (1..r).any? { |k| x + k < w && raw[i + k] == 1 }
          u = (1..r).any? { |k| y - k >= 0 && raw[i - k * w] == 1 }
          d = (1..r).any? { |k| y + k < h && raw[i + k * w] == 1 }
          add << i if (l && rr) || (u && d)
        end
      end
      add.each { |i| raw[i] = 1 }
      raw
    end

    def fill_joints(m, w, h, gap, long)
      n = w * h
      hlong = Array.new(n, false)
      vlong = Array.new(n, false)
      h.times do |y|
        base = y * w
        x = 0
        while x < w
          if m[base + x] == 1
            s = x
            x += 1 while x < w && m[base + x] == 1
            (s...x).each { |k| hlong[base + k] = true } if x - s >= long
          else
            x += 1
          end
        end
      end
      w.times do |x|
        y = 0
        while y < h
          if m[y * w + x] == 1
            s = y
            y += 1 while y < h && m[y * w + x] == 1
            (s...y).each { |k| vlong[k * w + x] = true } if y - s >= long
          else
            y += 1
          end
        end
      end
      inf = 1 << 20
      dl = Array.new(n, inf); dr = Array.new(n, inf)
      du = Array.new(n, inf); dd = Array.new(n, inf)
      h.times do |y|
        base = y * w
        d = inf
        w.times { |x| i = base + x; d = hlong[i] ? 0 : (d >= inf ? inf : d + 1); dl[i] = d }
        d = inf
        (w - 1).downto(0) { |x| i = base + x; d = hlong[i] ? 0 : (d >= inf ? inf : d + 1); dr[i] = d }
      end
      w.times do |x|
        d = inf
        h.times { |y| i = y * w + x; d = vlong[i] ? 0 : (d >= inf ? inf : d + 1); du[i] = d }
        d = inf
        (h - 1).downto(0) { |y| i = y * w + x; d = vlong[i] ? 0 : (d >= inf ? inf : d + 1); dd[i] = d }
      end
      out = m.dup
      n.times do |i|
        next if m[i] == 1
        l = dl[i] <= gap; r = dr[i] <= gap; u = du[i] <= gap; d = dd[i] <= gap
        out[i] = 1 if (l && r) || (u && d) || ((l || r) && (u || d))
      end
      out
    end

    def estimate_thickness(m, w, h)
      cnt = Hash.new(0)
      h.times do |y|
        run = 0
        base = y * w
        (w + 1).times do |x|
          if x < w && m[base + x] == 1
            run += 1
          else
            cnt[run] += 1 if run >= 3 && run <= 120
            run = 0
          end
        end
      end
      w.times do |x|
        run = 0
        (h + 1).times do |y|
          if y < h && m[y * w + x] == 1
            run += 1
          else
            cnt[run] += 1 if run >= 3 && run <= 120
            run = 0
          end
        end
      end
      return 0 if cnt.empty?
      cnt.max_by { |len, c| c }[0]
    end

    # 정사각 커널 k×k 침식 (분리 가능한 슬라이딩 윈도우)
    def erode(m, w, h, k)
      box(m, w, h, k, true)
    end

    def dilate(m, w, h, k)
      box(m, w, h, k, false)
    end

    def box(m, w, h, k, erode)
      r = k / 2
      full = r * 2 + 1
      tmp = Array.new(w * h, 0)
      # 가로
      h.times do |y|
        base = y * w
        sum = 0
        # 윈도우 [x-r, x+r]
        (0..r).each { |x| sum += m[base + x] if x < w }
        w.times do |x|
          v = erode ? (sum == full ? 1 : 0) : (sum > 0 ? 1 : 0)
          tmp[base + x] = v
          add = x + r + 1
          sub = x - r
          sum += m[base + add] if add < w
          sum -= m[base + sub] if sub >= 0
        end
      end
      out = Array.new(w * h, 0)
      # 세로
      w.times do |x|
        sum = 0
        (0..r).each { |y| sum += tmp[y * w + x] if y < h }
        h.times do |y|
          v = erode ? (sum == full ? 1 : 0) : (sum > 0 ? 1 : 0)
          out[y * w + x] = v
          add = y + r + 1
          sub = y - r
          sum += tmp[add * w + x] if add < h
          sum -= tmp[sub * w + x] if sub >= 0
        end
      end
      out
    end

    def remove_small(m, w, h, min_area)
      lab = Array.new(w * h, 0)
      cur = 0
      (w * h).times do |s|
        next if m[s] == 0 || lab[s] != 0
        cur += 1
        stack = [s]
        lab[s] = cur
        pix = []
        until stack.empty?
          p = stack.pop
          pix << p
          x = p % w
          [p - 1, p + 1, p - w, p + w].each_with_index do |q, d|
            next if d == 0 && x == 0
            next if d == 1 && x == w - 1
            next if q < 0 || q >= w * h
            next if m[q] == 0 || lab[q] != 0
            lab[q] = cur
            stack << q
          end
        end
        pix.each { |p| m[p] = 0 } if pix.size < min_area
      end
      m
    end

    # 픽셀 경계(격자선)를 따라 닫힌 루프 생성. 벽(1)이 진행방향 오른쪽(화면기준)에 오도록.
    def trace_loops(m, w, h)
      vw = w + 1
      nxt = Hash.new { |hh, k| hh[k] = [] }
      at = ->(x, y) { x >= 0 && y >= 0 && x < w && y < h ? m[y * w + x] : 0 }
      h.times do |y|
        w.times do |x|
          next if m[y * w + x] == 0
          nxt[y * vw + x]             << (y * vw + x + 1)       if at.(x, y - 1) == 0 # 위
          nxt[y * vw + x + 1]         << ((y + 1) * vw + x + 1) if at.(x + 1, y) == 0 # 오른쪽
          nxt[(y + 1) * vw + x + 1]   << ((y + 1) * vw + x)     if at.(x, y + 1) == 0 # 아래
          nxt[(y + 1) * vw + x]       << (y * vw + x)           if at.(x - 1, y) == 0 # 왼쪽
        end
      end

      loops = []
      nxt.keys.each do |start|
        while (lst = nxt[start]) && !lst.empty?
          pts = []
          prev = nil
          v = start
          loop do
            pts << v
            cands = nxt[v]
            break if cands.nil? || cands.empty?
            n = if cands.size == 1 || prev.nil?
                  cands.first
                else
                  pick_turn(prev, v, cands, vw)
                end
            cands.delete_at(cands.index(n))
            prev = v
            v = n
            break if v == start
          end
          loops << pts.map { |q| [q % vw, q / vw] } if pts.size >= 4
        end
      end
      loops
    end

    # 대각선으로만 닿은 곳: 오른쪽 회전 우선 (벽 영역을 분리해서 단순 루프 유지)
    def pick_turn(prev, v, cands, vw)
      dx = v % vw - prev % vw
      dy = v / vw - prev / vw
      best = nil
      best_score = nil
      cands.each do |c|
        ex = c % vw - v % vw
        ey = c / vw - v / vw
        cross = dx * ey - dy * ex # 화면(y아래)좌표에서 >0 이면 오른쪽 회전
        score = cross > 0 ? 0 : (cross == 0 ? 1 : 2)
        if best_score.nil? || score < best_score
          best = c
          best_score = score
        end
      end
      best
    end

    # 일직선 점 제거 + 1픽셀짜리 계단(안티앨리어싱 잔재) 정리
    def simplify(pts, jog = 2, prot = {})
      @jog = jog
      @prot = prot
      pts = remove_collinear(pts)
      changed = true
      guard = 0
      while changed && guard < 50 && pts.size > 4
        changed = false
        guard += 1
        n = pts.size
        n.times do |i|
          a = pts[i]; b = pts[(i + 1) % n]; c = pts[(i + 2) % n]; d = pts[(i + 3) % n]
          # b-c 가 길이 1 이고, a-b 와 c-d 가 같은 방향이면 계단 → b,c 를 한 줄로
          lbc = (b[0] - c[0]).abs + (b[1] - c[1]).abs
          next unless lbc <= @jog
          next if @prot[[a[0], a[1]]] || @prot[[b[0], b[1]]] || @prot[[c[0], c[1]]] || @prot[[d[0], d[1]]]
          ab = [sgn(b[0] - a[0]), sgn(b[1] - a[1])]
          cd = [sgn(d[0] - c[0]), sgn(d[1] - c[1])]
          next unless ab == cd
          lab = (b[0] - a[0]).abs + (b[1] - a[1]).abs
          lcd = (d[0] - c[0]).abs + (d[1] - c[1]).abs
          if lab <= lcd
            # a 쪽 짧은 구간을 c-d 선에 맞춤
            if ab[0] != 0 then a[1] = c[1]; b[1] = c[1] else a[0] = c[0]; b[0] = c[0] end
          else
            if ab[0] != 0 then c[1] = b[1]; d[1] = b[1] else c[0] = b[0]; d[0] = b[0] end
          end
          changed = true
          break
        end
        pts = remove_collinear(pts) if changed
      end
      pts
    end

    # 반듯하게 정리:
    #  1) 도면 전체의 가로선 높이(y)와 세로선 위치(x)를 모아서, 가까운 값(tol 이내)끼리 하나로 통일
    #     → 같은 벽면이 1~2픽셀씩 어긋나서 생기던 계단/쪼개진 면이 사라지고 벽끼리 줄이 맞음
    #  2) 길이 0 이 된 선, 일직선 위의 점 제거
    # 마지막 다듬기: 길이 jog 이하의 아주 짧은 선(1~2픽셀 계단·홈·뾰족이)을 없애서 벽선을 일직선으로
    def clean_jogs(pts, jog, notch = jog)
      pts = remove_collinear_f(pts.map { |x, y| [x, y] })
      200.times do
        n = pts.size
        break if n < 5
        changed = false
        n.times do |i|
          a = pts[(i - 1) % n]; b = pts[i]; c = pts[(i + 1) % n]; d = pts[(i + 2) % n]
          ax = ->(p, q) { p[0] == q[0] || p[1] == q[1] }
          next unless ax.(a, b) && ax.(b, c) && ax.(c, d)
          len = (b[0] - c[0]).abs + (b[1] - c[1]).abs
          next if len == 0 || len > [jog, notch].max
          vert = b[0] == c[0]
          # 앞뒤 선 방향
          d1 = vert ? (b[0] <=> a[0]) : (b[1] <=> a[1])
          d2 = vert ? (d[0] <=> c[0]) : (d[1] <=> c[1])
          l1 = (a[0] - b[0]).abs + (a[1] - b[1]).abs
          l2 = (c[0] - d[0]).abs + (c[1] - d[1]).abs
          next if d1 == d2 && len > jog
          if d1 == d2
            # 계단: 짧은 쪽 이웃 선을 긴 쪽 선 높이로 옮김
            if l1 <= l2
              if vert then a[1] = c[1]; b[1] = c[1] else a[0] = c[0]; b[0] = c[0] end
            else
              if vert then c[1] = b[1]; d[1] = b[1] else c[0] = b[0]; d[0] = b[0] end
            end
          else
            # 좁은 홈/뾰족이(U자): 짧은 쪽 깊이만큼 바닥을 끌어올림
            dep = [l1, l2].min
            dx = vert ? 0 : 0
            if vert
              s1 = a[0] <=> b[0]  # b 에서 a 로 가는 방향 (x)
              b[0] += s1 * dep; c[0] += s1 * dep
            else
              s1 = a[1] <=> b[1]
              b[1] += s1 * dep; c[1] += s1 * dep
            end
          end
          changed = true
          break
        end
        break unless changed
        pts = remove_collinear_f(pts)
      end
      pts
    end

    # 닫힌 선 Douglas-Peucker 단순화
    def dp_closed(pts, eps)
      n = pts.size
      return pts if n < 4
      far = (1...n).max_by { |i| (pts[i][0] - pts[0][0])**2 + (pts[i][1] - pts[0][1])**2 }
      a = dp_open(pts[0..far], eps)
      b = dp_open(pts[far..-1] + [pts[0]], eps)
      a[0...-1] + b[0...-1]
    end

    def dp_open(pts, eps)
      return pts if pts.size < 3
      x1, y1 = pts.first; x2, y2 = pts.last
      dx = x2 - x1; dy = y2 - y1
      len = Math.sqrt(dx * dx + dy * dy)
      best = -1; bi = 0
      (1...pts.size - 1).each do |i|
        px, py = pts[i]
        d = len < 1e-9 ? Math.sqrt((px - x1)**2 + (py - y1)**2) : ((px - x1) * dy - (py - y1) * dx).abs / len
        if d > best then best = d; bi = i end
      end
      return [pts.first, pts.last] if best <= eps
      dp_open(pts[0..bi], eps)[0...-1] + dp_open(pts[bi..-1], eps)
    end

    def edge_kind(p, q)
      dx = (q[0] - p[0]).abs; dy = (q[1] - p[1]).abs
      return :h if dy * 7 <= dx
      return :v if dx * 7 <= dy
      :d
    end

    def has_diagonal?(pts, minlen)
      n = pts.size
      n.times.any? do |i|
        p = pts[i]; q = pts[(i + 1) % n]
        edge_kind(p, q) == :d && Math.hypot(q[0] - p[0], q[1] - p[1]) >= minlen
      end
    end

    # 단순화된 외곽선을 '가로/세로/사선' 직선들로 맞춘 뒤 이웃 직선끼리의 교점을 꼭짓점으로
    def axis_fit(pts, t)
      pts = pts.map { |x, y| [x.to_f, y.to_f] }
      elen = ->(e) { Math.hypot(e[1][0] - e[0][0], e[1][1] - e[0][1]) }
      ekind = ->(e) { edge_kind(e[0], e[1]) }
      anchor = ->(e) { ekind.(e) == :d && elen.(e) >= t * 2 }
      edges = pts.each_index.map { |i| [pts[i], pts[(i + 1) % pts.size]] }
      # 가장 긴 가로/세로 선부터 시작하도록 돌림
      st = edges.each_index.select { |i| ekind.(edges[i]) != :d }.max_by { |i| elen.(edges[i]) } || 0
      edges = edges.rotate(st)
      # 1) 같은 사선 벽이 동그라미·잡티 때문에 끊긴 것: 거의 같은 방향의 긴 사선 두 개 사이 짧은 조각은 없애고 하나로
      ang = ->(e) { Math.atan2(e[1][1] - e[0][1], e[1][0] - e[0][0]) }
      dist_line = lambda do |pt, e|
        (x1, y1), (x2, y2) = e
        l = Math.hypot(x2 - x1, y2 - y1)
        ((pt[0] - x1) * (y2 - y1) - (pt[1] - y1) * (x2 - x1)).abs / l
      end
      changed = true
      while changed
        changed = false
        i = 0
        while i < edges.size
          if anchor.(edges[i])
            ((i + 1)..[i + 8, edges.size - 1].min).each do |j|
              next unless anchor.(edges[j])
              mid = edges[(i + 1)...j]
              tot = mid.sum { |e| elen.(e) }
              da = (ang.(edges[i]) - ang.(edges[j])).abs
              da = 2 * Math::PI - da if da > Math::PI
              if tot < t * 5 && da < 15 * Math::PI / 180 &&
                 dist_line.(edges[j][1], edges[i]) <= t * 0.8
                edges[i] = [edges[i][0], edges[j][1]]
                edges.slice!((i + 1)..j)
                changed = true
              end
              break
            end
          end
          i += 1
        end
      end
      # 2) 짧은 사선(사선 벽이 아닌 잡티)은 가로+세로 꺾임으로 바꿈
      npts = []
      edges.each_with_index do |e, i|
        p, q = e
        npts << p
        if ekind.(e) == :d && elen.(e) < t * 2
          pk = ekind.(edges[(i - 1) % edges.size])
          npts << (pk == :v ? [p[0], q[1]] : [q[0], p[1]])
        end
      end
      pts = remove_collinear_f(npts.map { |x, y| [x.round(2), y.round(2)] })
      n = pts.size
      lines = []
      n.times do |i|
        p = pts[i]; q = pts[(i + 1) % n]
        k = edge_kind(p, q)
        len = Math.hypot(q[0] - p[0], q[1] - p[1])
        case k
        when :h then lines << [:h, ((p[1] + q[1]) / 2.0).round, len, p]
        when :v then lines << [:v, ((p[0] + q[0]) / 2.0).round, len, p]
        else lines << [:d, [p, q], len, p]
        end
      end
      # 같은 종류 가로/세로가 연달아 오면 긴 쪽 위치로 합침
      merged = []
      lines.each do |ln|
        if merged.any? && ln[0] != :d && merged.last[0] == ln[0] && (merged.last[1] - ln[1]).abs <= 2
          merged[-1] = ln if ln[2] > merged.last[2]
        else
          merged << ln
        end
      end
      if merged.size > 1 && merged.first[0] != :d && merged.first[0] == merged.last[0] && (merged.first[1] - merged.last[1]).abs <= 2
        last = merged.pop
        merged[0] = last if last[2] > merged[0][2]
      end
      m = merged.size
      out = []
      m.times do |i|
        a = merged[(i - 1) % m]; b = merged[i]
        pt = line_cross(a, b) || b[3]
        out << pt
      end
      remove_collinear_f(out)
    end

    def line_cross(a, b)
      ka, kb = a[0], b[0]
      return [b[1], a[1]] if ka == :h && kb == :v
      return [a[1], b[1]] if ka == :v && kb == :h
      return nil if ka == kb && ka != :d
      to_line = lambda do |ln|
        case ln[0]
        when :h then [[0.0, ln[1].to_f], [1.0, ln[1].to_f]]
        when :v then [[ln[1].to_f, 0.0], [ln[1].to_f, 1.0]]
        else ln[1]
        end
      end
      (x1, y1), (x2, y2) = to_line.(a)
      (x3, y3), (x4, y4) = to_line.(b)
      den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
      return nil if den.abs < 1e-6
      px = ((x1 * y2 - y1 * x2) * (x3 - x4) - (x1 - x2) * (x3 * y4 - y3 * x4)) / den
      py = ((x1 * y2 - y1 * x2) * (y3 - y4) - (y1 - y2) * (x3 * y4 - y3 * x4)) / den
      # 너무 멀리 튀는 교점은 버림
      return nil if (px - b[3][0]).abs > 200 || (py - b[3][1]).abs > 200
      [px.round(2), py.round(2)]
    end

    def remove_collinear_f(pts)
      res = []
      pts.each { |p| res << p unless res.last && (res.last[0] - p[0]).abs < 0.01 && (res.last[1] - p[1]).abs < 0.01 }
      res.pop while res.size > 1 && (res.last[0] - res.first[0]).abs < 0.01 && (res.last[1] - res.first[1]).abs < 0.01
      loop do
        n = res.size
        break if n < 4
        i = (0...n).find do |k|
          a = res[(k - 1) % n]; b = res[k]; c = res[(k + 1) % n]
          ((b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])).abs < 0.5
        end
        break unless i
        res.delete_at(i)
      end
      res
    end

    # 정리된 외곽선들을 다시 픽셀로 칠한 뒤(짝홀 규칙) 외곽선을 새로 땀.
    # 폭 0 짜리 겹친 선, 한 점에서만 닿는 곳 등이 자동으로 분리되어 항상 단순한 닫힌 선이 됨.
    def retrace(loops)
      return loops if loops.empty?
      xs = loops.flatten(1).map(&:first); ys = loops.flatten(1).map(&:last)
      ox = xs.min - 2; oy = ys.min - 2
      w = xs.max - ox + 3; h = ys.max - oy + 3
      tog = Array.new(w * h, 0)
      loops.each do |lp|
        n = lp.size
        n.times do |i|
          a = lp[i]; b = lp[(i + 1) % n]
          next unless a[0] == b[0] # 세로선만
          x = a[0] - ox
          y0, y1 = [a[1], b[1]].minmax
          (y0...y1).each { |y| tog[(y - oy) * w + x] ^= 1 }
        end
      end
      m = Array.new(w * h, 0)
      h.times do |y|
        acc = 0
        base = y * w
        w.times { |x| acc ^= tog[base + x]; m[base + x] = acc }
      end
      out = trace_loops(m, w, h).map { |lp| remove_collinear(lp).map { |x, y| [x + ox, y + oy] } }
      out.reject { |lp| lp.size < 4 }
    end

    def regularize(loops, tol, gapmax = nil)
      # 가로/세로 선을 모아서, '가까이 붙어 있는' 선끼리만 같은 줄로 맞춤
      # (멀리 떨어진 다른 벽선과는 섞지 않음 → 벽 끝 위치가 엉뚱하게 끌려가지 않음)
      edges = [] # [loop, i, horiz?, pos, a, b, len]
      loops.each_with_index do |lp, li|
        n = lp.size
        n.times do |i|
          p1 = lp[i]; p2 = lp[(i + 1) % n]
          if p1[1] == p2[1]
            a1, b1 = [p1[0], p2[0]].minmax
            edges << [li, i, true, p1[1], a1, b1, b1 - a1]
          elsif p1[0] == p2[0]
            a1, b1 = [p1[1], p2[1]].minmax
            edges << [li, i, false, p1[0], a1, b1, b1 - a1]
          end # 사선은 줄맞춤 대상 아님
        end
      end
      # 긴 선부터 기준으로 삼고, 기준선과 tol 이내 + 가까이 붙은 선만 그 기준선 위치로 맞춤 (사슬처럼 번지지 않음)
      gapmax ||= tol * 3   # 문 하나 폭 정도 떨어진 같은 줄 벽까지 같은 선으로 맞춤
      order = (0...edges.size).sort_by { |i| -edges[i][6] }
      reps = [] # [horiz?, pos, a, b]
      newpos = {}
      order.each do |i|
        e = edges[i]
        g = reps.find do |r|
          r[0] == e[2] && (r[1] - e[3]).abs <= tol &&
            ([r[2], e[4]].max - [r[3], e[5]].min) <= gapmax
        end
        if g
          newpos[[e[0], e[1]]] = g[1]
          g[2] = [g[2], e[4]].min; g[3] = [g[3], e[5]].max
        else
          reps << [e[2], e[3], e[4], e[5]]
          newpos[[e[0], e[1]]] = e[3]
        end
      end
      loops.each_with_index.map do |lp, li|
        n = lp.size
        pts = lp.each_with_index.map do |pt, i|
          x, y = pt
          [[li, (i - 1) % n], [li, i]].each do |key|
            ei = key[1]
            q1 = lp[ei]; q2 = lp[(ei + 1) % n]
            next unless newpos.key?(key)
            if q1[1] == q2[1] then y = newpos[key] else x = newpos[key] end
          end
          [x, y]
        end
        remove_collinear(pts)
      end.reject { |lp| lp.size < 4 || area(lp).abs < tol * tol }
    end

    def sgn(v)
      v <=> 0
    end

    def remove_collinear(pts)
      res = []
      pts.each { |p| res << [p[0], p[1]] unless res.last == p }
      res.pop while res.size > 1 && res.last == res.first
      loop do
        n = res.size
        break if n < 4
        removed = false
        n.times do |i|
          a = res[(i - 1) % n]; b = res[i]; c = res[(i + 1) % n]
          cross = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
          if cross == 0 || a == b
            res.delete_at(i)
            removed = true
            break
          end
        end
        break unless removed
      end
      res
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
    def area(pts)
      s = 0
      n = pts.size
      n.times do |i|
        x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % n]
        s += x1 * y2 - x2 * y1
      end
      s / 2.0
    end
  end

  # ---------------------------------------------------------------------------
  #  SketchUp 부분
  # ---------------------------------------------------------------------------
  if defined?(Sketchup)
    require 'sketchup.rb'

    PLUGIN_NAME = '벽라인 그리기'.freeze
    @settings = { height: 2300, flip: '자동', diag: '아니오' }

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

    # 진단용: 루비가 실제로 받은 이미지와 결과 외곽선을 플러그인 폴더/debug 에 저장
    def self.save_debug(rep, info, res, w, h, image)
      dir = File.join(File.dirname(__FILE__), 'debug')
      Dir.mkdir(dir) unless File.directory?(dir)
      rep.save_file(File.join(dir, 'last_input.png')) rescue nil
      File.open(File.join(dir, 'last_info.txt'), 'w:UTF-8') do |f|
        f.puts "time=#{Time.now}"
        f.puts "src=#{info[:src]}"
        f.puts "path=#{(image.path rescue '')}"
        f.puts "rep=#{info[:w]}x#{info[:h]} bpp=#{info[:bpp]} pad=#{info[:pad]}"
        f.puts "pixelwidth=#{(image.pixelwidth rescue '?')} pixelheight=#{(image.pixelheight rescue '?')}"
        f.puts "votes_top=#{info[:votes_top]} votes_bottom=#{info[:votes_bottom]} first_row_top=#{info[:first_row_top]}"
        f.puts "resampled=#{info[:resampled]}"
        f.puts "trace=#{w}x#{h} wall_lum=#{res[:wall_lum]} thickness=#{res[:thickness]}"
        f.puts "su=#{Sketchup.version rescue '?'}"
        f.puts "loops=" + res[:loops].map { |l| l.map { |x, y| "#{x},#{y}" }.join(' ') }.join(' | ')
      end
    rescue => e
      puts "debug save failed: #{e.message}"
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

    def self.run
      model = Sketchup.active_model
      sel = model.selection
      found = nil
      sel.each { |e| found = find_image(e); break if found }
      unless found
        UI.messagebox("도면 이미지(또는 이미지가 들어있는 그룹)를 먼저 선택해 주세요.")
        return
      end
      unless Sketchup::Image.method_defined?(:image_rep)
        UI.messagebox("SketchUp 2018 이상에서만 사용할 수 있습니다.")
        return
      end

      prompts  = ['벽 높이 (mm, 0 이면 바닥 면만)', '위아래 방향', '진단 정보 보기']
      defaults = [@settings[:height], @settings[:flip], @settings[:diag]]
      lists    = ['', '자동|그대로|뒤집기', '아니오|예']
      input = UI.inputbox(prompts, defaults, lists, PLUGIN_NAME)
      return unless input
      height = input[0].to_f
      mode   = { '자동' => :auto, '그대로' => :keep, '뒤집기' => :flip }[input[1]] || :auto
      @settings[:height] = height
      @settings[:flip]   = input[1]
      @settings[:diag]   = input[2]

      image, tr = found
      rep, src = best_rep(image)
      return unless rep
      rgb, w, h, info = read_pixels(rep, mode)
      info[:src] = src
      # 스케치업이 넘겨준 픽셀 크기가 원본과 다르면(늘리거나 줄여서 줌) 원본 비율로 되돌림
      ow = image.respond_to?(:pixelwidth) ? image.pixelwidth.to_i : w
      oh = image.respond_to?(:pixelheight) ? image.pixelheight.to_i : h
      if ow > 0 && oh > 0 && (ow != w || oh != h)
        # 원본이 아주 크면 비율만 맞추고 크기는 적당히
        k = [1.0, 2000.0 / [ow, oh].max].min
        nw = (ow * k).round; nh = (oh * k).round
        rgb = Core.resample(rgb, w, h, nw, nh)
        info[:resampled] = "#{w}x#{h} → #{nw}x#{nh}"
        w = nw; h = nh
      end
      res = Core.trace(rgb, w, h)
      to_model, map_kind = pixel_mapper(image, tr, w, h)
      save_debug(rep, info, res, w, h, image)
      if input[2] == '예'
        mirrored = (tr.xaxis * tr.yaxis) % tr.zaxis < 0
        UI.messagebox(
          "[벽라인 진단]\n" \
          "읽은 곳: #{info[:src]}\n" \
          "스케치업이 준 픽셀: #{info[:w]} x #{info[:h]}  (#{info[:bpp]}bit, 줄여백 #{info[:pad]})\n" \
          "원본 픽셀: #{image.respond_to?(:pixelwidth) ? image.pixelwidth : '?'} x #{image.respond_to?(:pixelheight) ? image.pixelheight : '?'}" \
          "#{info[:resampled] ? '  → 비율 복원 ' + info[:resampled] : ''}\n" \
          "이미지 크기: #{image.width.to_mm.round} x #{image.height.to_mm.round} mm, 회전 #{(image.zrotation * 180 / Math::PI).round}°\n" \
          "방향 판별 투표: 위부터 #{info[:votes_top]} / 아래부터 #{info[:votes_bottom]}\n" \
          "→ 데이터 첫 줄 = #{info[:first_row_top] ? '이미지 위쪽' : '이미지 아래쪽'} (선택: #{input[1]})\n" \
          "좌표 변환: #{map_kind}, 그룹 대칭: #{mirrored ? '예' : '아니오'}\n" \
          "벽 색 밝기: #{res[:wall_lum]}, 벽 두께: #{res[:thickness]} px\n" \
          "벽 외곽선: #{res[:loops].size}개, 꼭짓점 #{res[:loops].map(&:size).sum}개"
        )
      end
      loops = res[:loops]
      if loops.empty?
        UI.messagebox("벽을 찾지 못했습니다. 오늘의집 도면(진회색 벽) 이미지인지 확인해 주세요.")
        return
      end

      model.start_operation(PLUGIN_NAME, true)
      begin
        grp = model.active_entities.add_group
        grp.name = '벽'
        ents = grp.entities

        polys = loops.map do |lp|
          pts = lp.map { |x, y| to_model.call(x, y) }
          { pts: pts, area: Core.area(lp).abs, outer: Core.area(lp) > 0, img: lp }
        end
        # 화면좌표에서 '벽이 오른쪽' 진행 → 바깥 테두리는 시계방향(면적>0)
        outers = polys.select { |p| p[:outer] }.sort_by { |p| -p[:area] }
        holes  = polys.reject { |p| p[:outer] }

        faces = []
        outers.each do |o|
          f = (ents.add_face(o[:pts]) rescue nil)
          faces << f if f
        end
        holes.each do |hl|
          f = (ents.add_face(hl[:pts]) rescue nil)
          f.erase! if f && f.valid?
        end

        if height > 0
          ents.grep(Sketchup::Face).each do |f|
            next unless f.valid?
            d = height.mm
            f.reverse! if f.normal.z < 0
            f.pushpull(d)
          end
        else
          ents.grep(Sketchup::Face).each { |f| f.reverse! if f.valid? && f.normal.z < 0 }
        end
        model.commit_operation
        sel.clear
        sel.add(grp)
      rescue => e
        model.abort_operation
        UI.messagebox("오류: #{e.message}")
      end
    end

    unless file_loaded?(__FILE__)
      icon_dir = File.join(File.dirname(__FILE__), 'icons')
      cmd = UI::Command.new(PLUGIN_NAME) { run }
      cmd.small_icon = File.join(icon_dir, 'wall_16.png')
      cmd.large_icon = File.join(icon_dir, 'wall_24.png')
      cmd.tooltip = PLUGIN_NAME
      cmd.status_bar_text = '도면 이미지(그룹)를 선택하고 누르면 벽 테두리를 따라 벽을 만듭니다.'
      cmd.menu_text = PLUGIN_NAME

      tb = UI::Toolbar.new('벽라인')
      tb.add_item(cmd)
      tb.restore  # 처음 설치하면 툴바가 바로 보이게

      UI.menu('Extensions').add_item(cmd)
      UI.add_context_menu_handler do |menu|
        menu.add_item(cmd)
      end
      file_loaded(__FILE__)
    end
  end
end
