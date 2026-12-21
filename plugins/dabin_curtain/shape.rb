# encoding: UTF-8
# 커튼·블라인드 모양 (계산만 하는 부분: 스케치업 없이도 그려 볼 수 있다)
# 단위 mm. x = 벽을 따라 가로, y = 벽에서 방 쪽으로, z = 위. 원점은 왼쪽 끝의 바닥.
module DabinCurtain
  module Shape
    FOLD = 135.0        # 닫혔을 때 주름 한 굽이의 폭 (천은 폭의 약 2배가 들어간다)
    SEG = 8             # 굽이 하나를 나누는 칸 수
    # 위에서 아래로: [높이 비율, 주름 깊이 비율]. 맨 위(핀 잡은 곳)는 주름이 촘촘하고 얕고, 내려오며 풀려서 깊어진다
    ROWS = [[1.0, 0.62], [0.93, 0.74], [0.7, 0.96], [0.4, 1.06], [0.12, 1.14], [0.0, 1.16]].freeze

    # 굽이마다 조금씩 다른 값 (실제 천처럼 고르지 않게). 같은 번호면 늘 같은 값이 나온다
    def self.vary(i, salt)
      x = Math.sin(i * 12.9898 + salt * 78.233) * 43_758.5453
      x - x.floor
    end

    # 양쪽으로 여는 물결(나비주름) 커튼. open = 0(닫힘) ~ 1(활짝 열림)
    # 반환: [천 두 장, 레일 상자]  천 한 장 = 세로줄들의 배열, 세로줄 = 위에서 아래로 점들
    def self.curtain(width, height, open)
      half = width / 2.0
      folds = [(half / FOLD).round, 3].max
      span = half * (1.0 - 0.8 * open) + 12.0 * (1.0 - open)   # 닫혔을 때 가운데가 살짝 겹친다
      amp = 52.0 + 34.0 * open                                  # 모일수록 주름이 깊어진다
      left = panel(0.0, 1, span, folds, height, amp, 0.0, 1.0)
      right = panel(width, -1, span, folds, height, amp, 1.9, 2.0)
      rail = [[0.0, -11.0, height], [width, 11.0, height + 16.0]]
      [[left, right], rail]
    end

    def self.panel(x0, dir, span, folds, height, amp, shift, salt)
      n = folds * SEG
      pitch = span / folds
      (0..n).map do |j|
        u = j.to_f / n
        fi = (j.to_f / SEG).floor                       # 몇 번째 굽이인가
        ph = 2 * Math::PI * folds * u + shift
        deep = 0.86 + 0.3 * vary(fi, salt)              # 굽이마다 깊이가 조금씩 다르다
        lean = (vary(fi, salt + 5.0) - 0.5) * 0.5       # 아래로 가며 굽이가 조금씩 옆으로 쏠린다
        ROWS.map do |k, da|
          low = 1.0 - k
          a = amp * da * deep
          p2 = ph + lean * low * low * 1.6
          # 둥근 오메가(Ω) 꼴 주름: 봉우리는 둥글고 사이는 좁게 접힌다
          y = a * Math.sin(p2) + 0.1 * a * Math.sin(3.0 * p2)
          x = x0 + dir * (span * u + 0.17 * pitch * Math.sin(2.0 * p2) + 9.0 * low * low * Math.sin(u * 7.0 + salt))
          z = height * k + (k.zero? ? 3.0 * Math.sin(p2 * 0.5 + salt) : 0.0)   # 밑단은 살짝 들쭉날쭉
          [x, y, z]
        end
      end
    end

    # 가로 살 블라인드. open = 0(다 내림) ~ 1(위로 다 걷어 올림)
    # 반환: { head: 상자, bottom: 상자, slats: [살 중심 높이...], slat: [폭, 두께], cords: [x...], cord_bottom: 줄 아래 끝 }
    #   kind 'wood' = 살 50mm / 'alu' = 살 25mm
    def self.blind(width, height, kind, open = 0.0)
      sw, pitch, th = kind == 'alu' ? [25.0, 21.5, 0.8] : [50.0, 44.0, 3.0]
      head_h = 45.0
      bot_h = kind == 'alu' ? 14.0 : 22.0
      top = height - head_h - pitch * 0.6
      count = [((top - bot_h - pitch * 0.5) / pitch).floor + 1, 1].max
      stack = th + 1.2                                  # 걷어 올렸을 때 살이 포개지는 간격
      gap = pitch + (stack - pitch) * open              # 지금 살 사이 간격
      zs = (0...count).map { |i| top - i * gap }
      bz = zs.last - gap * 0.5 - bot_h                   # 하부 바는 맨 아래 살 밑에 달려 따라 올라간다
      bz = 0.0 if open <= 0.001
      inset = [width * 0.14, 150.0].min
      { head: [[0.0, -sw / 2.0 - 3.0, height - head_h], [width, sw / 2.0 + 3.0, height]],
        bottom: [[0.0, -sw / 2.0, bz], [width, sw / 2.0, bz + bot_h]],
        slats: zs, slat: [sw, th], pitch: pitch, cords: [inset, width - inset], cord_bottom: bz + bot_h }
    end

    # 살 한 장의 네 모서리 (가운데 높이 z, 기울기 tilt 라디안). 살은 x 방향으로 길다
    def self.slat_quad(width, z, sw, tilt)
      c = Math.cos(tilt); s = Math.sin(tilt)
      h = sw / 2.0
      [[0.0, -h * c, z + h * s], [width, -h * c, z + h * s], [width, h * c, z - h * s], [0.0, h * c, z - h * s]]
    end
  end
end
