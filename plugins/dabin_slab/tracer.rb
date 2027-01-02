# encoding: UTF-8
# 방 테두리 따라가기 (계산만 하는 부분: 스케치업 없이도 시험할 수 있다)
# cast.call(ox, oy, dx, dy) -> [거리, 벽면이 바라보는 방향 nx, ny] 또는 nil   (단위 mm, 수평으로 쏜다)
module DabinSlab
  module Tracer
    EPS = 3.0      # 벽에서 이만큼 떨어져서 따라간다 (이보다 작은 턱은 무시된다)
    TOL = 1.5
    STEP = 200.0   # 벽이 끊기는 곳을 찾는 간격 (넓을수록 빠르다. 이보다 좁은 홈은 건너뛸 수 있다)
    FAR = 40_000.0
    GAP_MAX = 3500.0   # 밖으로 뚫린 개구부(현관 등)를 막아 줄 수 있는 가장 넓은 폭
    WING_MAX = 1800.0  # 방 안에서 벽 끝과 맞은편 벽 사이(문·중문 자리)를 막아 줄 수 있는 가장 넓은 폭. 이보다 넓으면 한 공간으로 본다
    WING_END_MAX = 3600.0  # 맞은편도 '벽 끝'일 때(벽 끝과 벽 끝이 마주 보는 넓은 중문 자리 · 현관 입구)는 이 폭까지 막아 준다. 맞은편이 길게 이어지는 벽이면 WING_MAX 까지만
    OUT = 15_000.0     # 개구부 바깥으로 이만큼 아무것도 없으면 그 방향은 트인 것으로 본다
    OPEN_MIN = 5       # 바깥으로 쏜 아홉 방향 가운데 이만큼 이상 트여 있으면 '밖으로 뚫린 곳'으로 본다 (집 외벽이 옆으로 튀어나와 일부가 막혀도 된다)

    def self.rot(nx, ny)   # 벽을 오른쪽에 두고 가는 방향
      [ny, -nx]
    end

    # 방 안의 한 점에서 시작해 벽을 따라 한 바퀴 돌며 꼭짓점을 모은다. [점들, nil] 또는 [nil, 이유]
    # tight = true 면, 방 안으로 튀어나온 날개벽(가벽) 끝과 맞은편 벽 사이의 트인 곳도 막아서 그 안쪽 공간만 방으로 본다 (바닥 내리기용)
    # pockets = true 면, 날개벽 사이로 이어진 곳이 '다른 데로 통하지 않는 작은 막힌 공간'(현관 옆 신발장 자리 같은 곳)일 때 막지 않고 한 공간으로 본다
    # inner = true 면, 밖으로 뚫린 개구부(현관문·샤시 자리)를 벽 바깥면이 아니라 방 안쪽 면 선에서 막는다 (문틀·샤시 턱 자리는 빠진다)
    # 다 돌고 나면 Tracer.last 에 { virt: 막은 선들, opened: 막지 않고 합친 곳이 있었나, ext: 밖으로 뚫린 곳을 막았나 } 가 남는다
    def self.last
      @last
    end

    def self.trace(real, x0, y0, tight = false, pockets = false, inner = false)
      st = { opened: false, ext: false }
      # 밖으로 뚫린 개구부(현관처럼 벽을 비워 둔 곳)는 벽 바깥면 선에 '가상의 벽'을 세워 막는다 → 테두리가 벽 두께만큼 바깥면까지 나간다
      virt = []
      closed = {}
      cast = lambda { |ox, oy, dx, dy| hit_virt(virt, real.call(ox, oy, dx, dy), ox, oy, dx, dy) }
      first = nil
      [[1, 0], [-1, 0], [0, 1], [0, -1]].each do |dx, dy|
        h = cast.call(x0, y0, dx, dy)
        next unless h
        first = [h, dx, dy] if first.nil? || h[0] < first[0][0]
      end
      return [nil, '둘레에 벽이 없습니다'] unless first
      h, dx, dy = first
      nx, ny = h[1], h[2]
      px = x0 + dx * h[0] + nx * EPS
      py = y0 + dy * h[0] + ny * EPS
      pts = []
      1500.times do
        tx, ty = rot(nx, ny)
        fwd = cast.call(px, py, tx, ty)
        d_f = fwd ? fwd[0] : FAR
        if d_f >= FAR && !wall_end(cast, px, py, nx, ny, tx, ty, FAR)
          note(px, py, "여기서 끊김: 가는 방향 (#{tx.round(2)},#{ty.round(2)})")
          return [nil, '벽이 끊겨 방이 닫혀 있지 않습니다']
        end
        s_end = wall_end(cast, px, py, nx, ny, tx, ty, d_f - EPS - 0.5)
        if s_end
          gap = nil
          if inner
            # 안쪽 면에서 막기: 따라가던 벽면 선 그대로 맞은편 벽까지 곧게 막을 수 있으면 그렇게 한다
            key = [(px + tx * s_end).round, (py + ty * s_end).round]
            if !closed[key] && open_gap(cast, px, py, nx, ny, tx, ty, s_end)
              wing = wing_gap(cast, px, py, nx, ny, tx, ty, s_end)
              if wing
                closed[key] = :shut
                st[:ext] = true
                virt.concat(wing[:segs])
                next if wing[:again]
                gap = :done
              end
            end
          end
          unless gap
            gap = open_gap(cast, px, py, nx, ny, tx, ty, s_end)
            if gap
              virt << gap
              st[:ext] = true
            end
          end
          if tight && !gap
            key = [(px + tx * s_end).round, (py + ty * s_end).round]
            unless closed[key]
              wing = wing_gap(cast, px, py, nx, ny, tx, ty, s_end)
              if wing && pockets && pocket?(cast, wing[:segs], nx, ny)
                note(key[0], key[1], '날개벽: 그 너머가 막힌 작은 공간이라 막지 않음')
                closed[key] = :open
                st[:opened] = true
              elsif wing
                closed[key] = :shut
                virt.concat(wing[:segs])
                next if wing[:again]     # 지금 따라가던 벽면 선 위에 가상의 벽이 섰으므로 같은 자리에서 다시 본다
              end
            end
          end
          unless gap
            mouth = mouth_gap(cast, px, py, nx, ny, tx, ty, s_end, inner)
            if mouth
              virt << mouth
              st[:ext] = true
              next          # 이제 벽 끝에 가상의 벽이 서 있으므로 같은 자리에서 다시 본다 (오목 모서리로 이어진다)
            end
          end
          # 볼록 모서리: 벽이 여기서 끝나고 뒤로 돌아간다
          h2 = cast.call(px + tx * (s_end + 1.0), py + ty * (s_end + 1.0), -nx, -ny)
          jog = h2 ? h2[0] - EPS : EPS * 4
          depth = EPS + [[jog / 2.0, EPS].min, 0.7].max
          qx = px + tx * (s_end + EPS) - nx * depth
          qy = py + ty * (s_end + EPS) - ny * depth
          he = cast.call(qx, qy, -tx, -ty)
          n2x, n2y = tx, ty
          cx = px - nx * EPS + tx * s_end
          cy = py - ny * EPS + ty * s_end
          if he && he[0] < EPS * 3
            n2x, n2y = he[1], he[2]
            hx = qx - tx * he[0]; hy = qy - ty * he[0]
            den = tx * n2x + ty * n2y
            if den.abs > 0.05
              s = ((hx - (px - nx * EPS)) * n2x + (hy - (py - ny * EPS)) * n2y) / den
              cx = px - nx * EPS + tx * s
              cy = py - ny * EPS + ty * s
            end
          end
          t2x, t2y = rot(n2x, n2y)
          px = cx + n2x * EPS + t2x * 1.0
          py = cy + n2y * EPS + t2y * 1.0
          nx, ny = n2x, n2y
        else
          unless fwd
            note(px, py, "앞이 뚫림: 가는 방향 (#{tx.round(2)},#{ty.round(2)})")
            return [nil, '벽이 끊겨 방이 닫혀 있지 않습니다']
          end
          # 오목 모서리: 앞을 막은 벽과 만나는 곳
          n2x, n2y = fwd[1], fwd[2]
          hx = px + tx * d_f; hy = py + ty * d_f
          den = tx * n2x + ty * n2y
          return [nil, '모서리를 계산하지 못했습니다'] if den.abs < 0.02
          s = ((hx - (px - nx * EPS)) * n2x + (hy - (py - ny * EPS)) * n2y) / den
          cx = px - nx * EPS + tx * s
          cy = py - ny * EPS + ty * s
          k = 1.0 + nx * n2x + ny * n2y
          return [nil, '모서리가 너무 뾰족합니다'] if k < 0.08
          px = cx + (nx + n2x) * EPS / k
          py = cy + (ny + n2y) * EPS / k
          nx, ny = n2x, n2y
        end
        if pts.size >= 3 && Math.hypot(cx - pts[0][0], cy - pts[0][1]) < 3.0
          res = finish(pts, x0, y0)
          st[:virt] = virt
          @last = st
          return res
        end
        pts << [cx, cy]
      end
      [nil, '테두리가 너무 복잡해서 끝까지 돌지 못했습니다']
    end

    # 벽이 끝난 자리가 '밖으로 뚫린 개구부'의 한쪽 옆이면, 그 개구부를 벽 바깥면 선에서 막을 가상의 벽 [ax, ay, bx, by, nx, ny] 을 돌려준다
    def self.note(x, y, msg)
      $dabin_slab_dbg << "(#{x.round},#{y.round}) #{msg}" if $dabin_slab_dbg.is_a?(Array)
      nil
    end

    def self.open_gap(cast, px, py, nx, ny, tx, ty, s_end)
      ax = px - nx * EPS + tx * s_end          # 벽 안쪽 면이 끝나는 모서리
      ay = py - ny * EPS + ty * s_end
      # 싸게 걸러 내기부터 한다 (집 안의 문 자리가 훨씬 많으므로): 벽 속 40 깊이에서 벽 끝면과 맞은편 벽 끝면을 본다
      qx = ax + tx * EPS - nx * 40.0
      qy = ay + ty * EPS - ny * 40.0
      h0 = cast.call(qx, qy, -tx, -ty)
      return note(ax, ay, "끝면없음 #{h0 ? h0[0].round(1) : '-'}") unless h0 && h0[0] < EPS + TOL
      h = cast.call(qx, qy, tx, ty)
      return note(ax, ay, '맞은편없음') unless h
      wide = h[0] + EPS
      return note(ax, ay, "폭 #{wide.round} 방향 #{(h[1] * tx + h[2] * ty).round(2)}") if wide < 300.0 || wide > GAP_MAX || h[1] * tx + h[2] * ty > -0.9
      # 개구부 바깥이 정말 밖인지: 개구부 안에서 바깥으로 곧게·비스듬히 쏴서 하나라도 가까이에서 벽에 맞으면 그 너머는 방이다 (문 자리 → 막지 않는다)
      free = 0
      [0.5, 0.25, 0.75].each do |k|
        [0.0, 0.7, -0.7].each do |sk|
          dx = -nx + tx * sk; dy = -ny + ty * sk
          l = Math.hypot(dx, dy)
          far = cast.call(qx + tx * (wide * k - EPS), qy + ty * (wide * k - EPS), dx / l, dy / l)
          free += 1 unless far && far[0] < OUT
        end
        return note(ax, ay, "폭 #{wide.round} 너머가 막혀 있음(문 자리)") if k == 0.5 && free.zero?      # 가운데에서 세 방향이 다 막히면 방이다
      end
      return note(ax, ay, "폭 #{wide.round} 트인 방향 #{free}/9 (문 자리)") if free < OPEN_MIN
      # 밖으로 뚫린 곳이 맞다. 이제 벽 끝면을 따라가며 벽 두께를 정확히 잰다
      q2x = ax + tx * EPS - nx * 2.0
      q2y = ay + ty * EPS - ny * 2.0
      d = wall_end(cast, q2x, q2y, tx, ty, -nx, -ny, 800.0)
      return note(ax, ay, '두께 못 잼') unless d
      thick = d + 2.0
      return note(ax, ay, "두께 #{thick.round}") if thick < 45.0
      note(ax, ay, "막음: 폭 #{wide.round} 두께 #{thick.round}")
      [ax - nx * thick, ay - ny * thick, ax - nx * thick + tx * wide, ay - ny * thick + ty * wide, nx, ny]
    rescue StandardError
      nil
    end

    # 날개벽(얇은 벽이 방 안으로 튀어나와 끝나는 곳)의 끝이면, 그 끝에서 맞은편 벽까지를 지금 따라가던 벽면 선에서 막을 가상의 벽을 돌려준다.
    # 벽이 꺾이는 모서리(끝면이 800 넘게 이어지는 곳)는 날개벽이 아니므로 막지 않는다 → ㄱ자 방이 둘로 쪼개지지 않는다
    # 돌려주는 값: { segs: [가상의 벽들], again: 같은 자리에서 다시 볼지 } 또는 nil
    # 맞은편이 긴 벽이면 따라가던 벽면 선 그대로 곧게 막고, 맞은편이 다른 벽의 끝(문 자리 맞은편 벽 끝)이면 그 벽 끝의 가까운 모서리에 닿게 막는다
    def self.wing_gap(cast, px, py, nx, ny, tx, ty, s_end)
      ax = px - nx * EPS + tx * s_end
      ay = py - ny * EPS + ty * s_end
      qx = ax + tx * EPS - nx * 40.0
      qy = ay + ty * EPS - ny * 40.0
      h0 = cast.call(qx, qy, -tx, -ty)
      return note(ax, ay, '날개벽: 끝면 없음') unless h0 && h0[0] < EPS + TOL
      d = wall_end(cast, ax + tx * EPS - nx * 2.0, ay + ty * EPS - ny * 2.0, tx, ty, -nx, -ny, 800.0)
      return note(ax, ay, '날개벽: 끝면이 길게 이어짐 (꺾인 모서리)') unless d
      thick = d + 2.0
      return note(ax, ay, "날개벽: 두께 #{thick.round}") if thick < 45.0
      # 벽면이 조금 들어갔다가 그대로 이어지는 턱(뒤가 벽으로 차 있다)은 날개벽이 아니다 → 막지 않고 턱을 따라간다
      hb = cast.call(ax + tx * 10.0 - nx * (thick + 10.0), ay + ty * 10.0 - ny * (thick + 10.0), nx, ny)
      return note(ax, ay, "날개벽 아님: #{thick.round} 들어간 턱") if hb && hb[0] < 15.0
      # 벽 끝에서 앞으로, 옆으로 조금씩 옮겨 가며 쏘아 본다 (벽 두께 안쪽 ~ 방 쪽 400)
      look = lambda do |off|
        h = cast.call(ax + tx * EPS + nx * off, ay + ty * EPS + ny * off, tx, ty)
        h && h[1] * tx + h[2] * ty < -0.9 && h[0] + EPS >= 300.0 && h[0] + EPS <= WING_END_MAX ? h[0] + EPS : nil
      end
      offs = []
      o = -(((thick - 6.0) / 25.0).floor * 25.0)
      while o <= 400.0
        offs << o
        o += 25.0
      end
      offs << -5.0 unless offs.include?(-5.0)      # 벽면 바로 안쪽 (벽 두께가 얇아도 한 번은 본다)
      offs.sort!
      prof = offs.map { |off| [off, look.call(off)] }
      near = prof.map { |_o, dist| dist }.compact.min
      return note(ax, ay, '날개벽: 맞은편 없음') unless near
      good = prof.map { |_o, dist| !dist.nil? && dist <= near + 5.0 }
      seed = (0...prof.size).select { |i| good[i] }.min_by { |i| prof[i][0].abs }
      i0 = seed; i0 -= 1 while i0 > 0 && good[i0 - 1]
      i1 = seed; i1 += 1 while i1 < prof.size - 1 && good[i1 + 1]
      lo = prof[i0][0]; hi = prof[i1][0]
      # WING_MAX 보다 넓은 자리는, 맞은편 면이 방 쪽으로 이어지지 않고 끝나는 '벽 끝'일 때만 막는다 (긴 벽과 마주 본 넓은 자리는 한 공간이다)
      return note(ax, ay, "날개벽: 맞은편이 멀고(#{near.round}) 길게 이어지는 벽") if near > WING_MAX && (hi >= 375.0 || hi - lo > 800.0)
      edge = lambda do |inside, outside|       # 맞은편 면이 끝나는 자리를 정확히 찾는다
        10.times do
          mid = (inside + outside) / 2.0
          dist = look.call(mid)
          dist && dist <= near + 5.0 ? (inside = mid) : (outside = mid)
        end
        inside
      end
      if lo <= 0.0 && hi >= -5.0
        note(ax, ay, "날개벽 막음: 폭 #{near.round} 두께 #{thick.round}")
        return { segs: [[ax, ay, ax + tx * near, ay + ty * near, nx, ny]], again: true }
      end
      if hi < 0.0
        # 맞은편 벽 끝이 이 벽 두께 안쪽으로 비켜 있다: 그 모서리 선에서 곧게 막는다 (이 벽 끝면을 조금 돌아 들어가서 만난다)
        e = edge.call(hi, [hi + 25.0, -0.5].min)
        note(ax, ay, "날개벽 막음(비켜 있음 #{e.round}): 폭 #{near.round}")
        bx = ax + nx * e; by = ay + ny * e
        return { segs: [[bx - tx * 1.0, by - ty * 1.0, bx + tx * near, by + ty * near, nx, ny]], again: false }
      end
      # 맞은편 벽 끝이 방 쪽으로 비켜 있다: 벽면 선으로 그 끝 높이까지 막고, 거기서 그 모서리까지 이어 막는다
      e = edge.call(lo, lo - 25.0)
      note(ax, ay, "날개벽 막음(방 쪽으로 비켜 있음 #{e.round}): 폭 #{near.round}")
      cx = ax + tx * near; cy = ay + ty * near
      { segs: [[ax, ay, cx, cy, nx, ny], [cx - nx * 1.0, cy - ny * 1.0, cx + nx * (e + 1.0), cy + ny * (e + 1.0), -tx, -ty]], again: true }
    rescue StandardError
      nil
    end

    # 쏜 선이 가상의 벽에 먼저 맞으면 그것을 돌려준다
    def self.hit_virt(virt, h, ox, oy, dx, dy)
      virt.each do |ax, ay, bx, by, vnx, vny|
        den = dx * vnx + dy * vny
        next if den.abs < 1.0e-6
        dist = ((ax - ox) * vnx + (ay - oy) * vny) / den
        next if dist <= 0.01 || (h && h[0] <= dist)
        ex = bx - ax; ey = by - ay
        len = Math.hypot(ex, ey)
        u = ((ox + dx * dist - ax) * ex + (oy + dy * dist - ay) * ey) / len
        next if u < -2.0 || u > len + 2.0
        h = den < 0 ? [dist, vnx, vny] : [dist, -vnx, -vny]
      end
      h
    end

    POCKET_MAX = 6.0e6     # 이보다 작은(6㎡) 막힌 공간만 한 공간으로 합친다
    class Budget < StandardError; end

    # 막으려는 자리 너머가, 다른 데로 통하지 않는 작은 막힌 공간인가 (그 자리를 막아 놓고 너머에서 한 바퀴 돌아 본다)
    def self.pocket?(cast, segs, nx, ny)
      ax, ay, bx, by = segs[0]
      qx = (ax + bx) / 2.0 - nx * 150.0
      qy = (ay + by) / 2.0 - ny * 150.0
      n = 0
      c2 = lambda do |ox, oy, dx, dy|
        n += 1
        raise Budget if n > 2500
        hit_virt(segs, cast.call(ox, oy, dx, dy), ox, oy, dx, dy)
      end
      pts, = trace(c2, qx, qy, false)
      !pts.nil? && area(pts).abs <= POCKET_MAX
    rescue StandardError
      false
    end

    # 마주 보는 두 벽 사이로 밖으로 나가는 통로 입구(현관처럼 양옆 벽이 끝나는 곳)면, 벽이 끝나는 선에서 입구를 막을 가상의 벽을 돌려준다
    def self.mouth_gap(cast, px, py, nx, ny, tx, ty, s_end, inner = false)
      ax = px - nx * EPS + tx * s_end
      ay = py - ny * EPS + ty * s_end
      h = cast.call(ax - tx * 20.0 + nx * EPS, ay - ty * 20.0 + ny * EPS, nx, ny)
      return note(ax, ay, '입구: 맞은편 벽 없음') unless h
      wide = h[0] + EPS
      return note(ax, ay, "입구: 폭 #{wide.round} 방향 #{(h[1] * nx + h[2] * ny).round(2)}") if wide < 300.0 || wide > GAP_MAX || h[1] * nx + h[2] * ny > -0.9
      free = 0
      [0.5, 0.25, 0.75].each do |k|
        [0.0, 0.7, -0.7].each do |sk|
          dx = tx + nx * sk; dy = ty + ny * sk
          l = Math.hypot(dx, dy)
          far = cast.call(ax + nx * wide * k + tx * EPS * 2, ay + ny * wide * k + ty * EPS * 2, dx / l, dy / l)
          free += 1 unless far && far[0] < OUT
        end
        return note(ax, ay, "입구: 폭 #{wide.round} 너머가 막혀 있음") if k == 0.5 && free.zero?
      end
      return note(ax, ay, "입구: 폭 #{wide.round} 트인 방향 #{free}/9") if free < OPEN_MIN
      if inner
        # 맞은편 벽 끝(문틀 자리)이 방 쪽으로 어디서 끝나는지 재서, 그 안쪽 면 선에서 막는다
        jx = ax - tx * 20.0 + nx * (wide - EPS); jy = ay - ty * 20.0 + ny * (wide - EPS)
        d = wall_end(cast, jx, jy, -nx, -ny, -tx, -ty, 800.0)
        back = d ? d + 20.0 : nil
        if back && back < s_end - EPS * 3 && back >= 45.0
          bx = ax - tx * back; by = ay - ty * back
          hb = cast.call(bx + nx * EPS + tx * 1.0, by + ny * EPS + ty * 1.0, nx, ny)     # 그 선 위로 이쪽 벽에서 맞은편까지 비어 있어야 한다
          if hb.nil? || hb[0] + EPS >= wide - 5.0
            note(ax, ay, "입구 막음(안쪽 면, #{back.round} 들어옴): 폭 #{wide.round}")
            return [bx, by, bx + nx * wide, by + ny * wide, -tx, -ty]
          end
        end
      end
      note(ax, ay, "입구 막음: 폭 #{wide.round}")
      [ax, ay, ax + nx * wide, ay + ny * wide, -tx, -ty]
    rescue StandardError
      nil
    end

    # 다 돈 테두리가 정말 그 방인지 확인한다 (벽 바깥을 돌았거나, 시작한 자리가 밖이면 닫힌 방이 아니다)
    def self.finish(pts, x0, y0)
      out = clean(pts)
      if out.size < 3 || area(out) < 50_000.0 || !inside?(out, x0, y0)
        note(x0, y0, "한 바퀴 돌았지만 방이 아님: 꼭짓점 #{out.size} 넓이 #{(area(out) / 1e6).round(1)} 안쪽 #{inside?(out, x0, y0)} | #{out.first(60).map { |q| "#{q[0].round},#{q[1].round}" }.join(' ')}")
        return [nil, '벽이 끊겨 방이 닫혀 있지 않습니다']
      end
      [out, nil]
    end

    # 지금 따라가는 벽이 limit 안에서 끊기면 그 거리를, 끝까지 이어지면 nil
    def self.wall_end(cast, px, py, nx, ny, tx, ty, limit)
      return nil if limit <= 0.5
      has = lambda do |s|
        h = cast.call(px + tx * s, py + ty * s, -nx, -ny)
        !h.nil? && h[0] < EPS + TOL
      end
      lo = 0.0
      s = [STEP, limit].min
      loop do
        if has.call(s)
          lo = s
          return nil if s >= limit
          s = [s + STEP, limit].min
        else
          hi = s
          10.times do
            mid = (lo + hi) / 2.0
            has.call(mid) ? (lo = mid) : (hi = mid)
          end
          return (lo + hi) / 2.0
        end
      end
    end

    # 겹친 점과 일직선 위의 점을 정리한다
    def self.clean(pts)
      out = []
      pts.each { |q| out << q if out.empty? || Math.hypot(q[0] - out[-1][0], q[1] - out[-1][1]) > 1.0 }
      out.pop while out.size > 1 && Math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= 1.0
      changed = true
      while changed && out.size > 3
        changed = false
        out.each_index do |i|
          a = out[i - 1]; b = out[i]; c = out[(i + 1) % out.size]
          cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
          len = Math.hypot(c[0] - a[0], c[1] - a[1])
          next unless len > 0 && (cr / len).abs < 0.5
          out.delete_at(i)
          changed = true
          break
        end
      end
      out
    end

    def self.area(pts)
      a = 0.0
      pts.each_index { |i| q = pts[i]; r = pts[(i + 1) % pts.size]; a += q[0] * r[1] - r[0] * q[1] }
      a / 2.0
    end

    def self.inside?(pts, x, y)
      c = false
      pts.each_index do |i|
        a = pts[i]; b = pts[i - 1]
        next unless (a[1] > y) != (b[1] > y)
        c = !c if x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]
      end
      c
    end
  end
end
