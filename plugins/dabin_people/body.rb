# encoding: UTF-8
# 사람 모양과 걷는 자세 (계산만 하는 부분: 스케치업 없이도 그려 볼 수 있다)
# 단위 mm. 사람은 +Y 쪽을 보고 서 있고, 원점은 두 발 사이의 바닥이다. 키 약 1720.
module DabinPeople
  module Body
    N = 14   # 단면 한 바퀴의 점 개수

    # 가로 단면(높이 z에서 x·y로 퍼진 타원)
    def self.ring(cx, cy, z, rx, ry)
      (0...N).map { |i| a = 2 * Math::PI * i / N; [cx + rx * Math.cos(a), cy + ry * Math.sin(a), z] }
    end

    # 세로 단면(앞뒤 위치 y에서 x·z로 퍼진 타원) - 발에 쓴다
    def self.ring_y(cx, y, cz, rx, rz)
      (0...N).map { |i| a = 2 * Math::PI * i / N; [cx + rx * Math.cos(a), y, cz + rz * Math.sin(a)] }
    end

    # 타원체(머리·머리카락·손): 위에서 아래로 단면을 쌓는다. from~to = 위에서부터의 각도(도)
    def self.ball(cx, cy, cz, rx, ry, rz, from = 8.0, to = 172.0, steps = 9)
      (0..steps).map do |i|
        t = (from + (to - from) * i / steps) * Math::PI / 180
        ring(cx, cy, cz + rz * Math.cos(t), rx * Math.sin(t), ry * Math.sin(t))
      end
    end

    # 옷·피부 색 묶음 (윗옷, 바지, 신발, 피부, 머리카락)
    def self.palettes
      [{ shirt: [236, 236, 232], pants: [52, 62, 84], shoes: [40, 40, 42], skin: [233, 196, 166], hair: [46, 36, 30] },
       { shirt: [62, 92, 140], pants: [196, 182, 158], shoes: [70, 52, 40], skin: [226, 186, 152], hair: [30, 28, 28] },
       { shirt: [170, 70, 62], pants: [58, 58, 62], shoes: [235, 235, 235], skin: [240, 206, 178], hair: [92, 62, 40] },
       { shirt: [84, 120, 96], pants: [44, 48, 56], shoes: [40, 40, 42], skin: [214, 170, 136], hair: [24, 22, 22] },
       { shirt: [232, 200, 96], pants: [72, 84, 108], shoes: [245, 245, 245], skin: [236, 200, 170], hair: [60, 44, 34] },
       { shirt: [40, 42, 46], pants: [120, 122, 126], shoes: [28, 28, 30], skin: [230, 192, 160], hair: [140, 104, 66] }]
    end

    # 종류별 체형. sh 어깨, waist 허리, hip 골반, limb 팔다리 굵기, head 머리 크기, long 긴 머리
    KINDS = { 'man' => { name: '남자', sh: 1.0, waist: 1.0, hip: 1.0, limb: 1.0, head: 1.0, long: false, height: 1750.0 },
              'woman' => { name: '여자', sh: 0.85, waist: 0.84, hip: 1.03, limb: 0.87, head: 0.97, long: true, height: 1620.0 },
              'child' => { name: '아이', sh: 0.9, waist: 1.0, hip: 0.98, limb: 1.06, head: 1.4, long: false, height: 1100.0 } }.freeze

    def self.kind(k)
      KINDS[k.to_s] || KINDS['man']
    end

    # 움직이는 마디의 회전 중심
    def self.piv(k)
      sx = 212.0 * kind(k)[:sh]; ex = 228.0 * kind(k)[:sh]
      { hip_l: [-90.0, 0.0, 885.0], hip_r: [90.0, 0.0, 885.0], knee_l: [-90.0, 0.0, 480.0], knee_r: [90.0, 0.0, 480.0],
        sh_l: [-sx, 0.0, 1400.0], sh_r: [sx, 0.0, 1400.0], el_l: [-ex, 0.0, 1130.0], el_r: [ex, 0.0, 1130.0] }
    end

    # 만든 모양 그대로의 키 (머리 꼭대기까지). 실제 키는 이 값에 맞춰 전체를 늘이거나 줄인다
    def self.base_height(k)
      1530.0 + 82.0 * kind(k)[:head] + 6.0 + 118.0 * kind(k)[:head]
    end

    # 몸의 부분들. 각 부분 = { key:, lofts: [{ color: 색 이름, rings: [단면...] }] }
    def self.parts(k = 'man')
      kd = kind(k)
      sh = kd[:sh]; wa = kd[:waist]; hp = kd[:hip]; lf = kd[:limb]; hs = kd[:head]
      hz = 1530.0 + 82.0 * hs          # 머리 중심 높이
      out = []
      torso = [
        { color: :pants, rings: [ring(0, 0, 800, 150 * hp, 96), ring(0, 0, 840, 166 * hp, 106), ring(0, 0, 930, 164 * hp, 106), ring(0, 0, 985, 156 * wa, 102 * wa)] },
        { color: :shirt, rings: [ring(0, 0, 960, 160 * wa, 105 * wa), ring(0, 0, 1080, 142 * wa, 96 * wa), ring(0, 5, 1250, 174 * sh, 112), ring(0, 5, 1370, 188 * sh, 106),
                                 ring(0, 0, 1430, 160 * sh, 88), ring(0, 0, 1462, 70, 60)] },
        { color: :skin, rings: [ring(0, 0, 1445, 50 * lf, 52 * lf), ring(0, 0, 1530, 47 * lf, 50 * lf)] },
        { color: :skin, rings: ball(0, 8, hz, 86 * hs, 98 * hs, 114 * hs) },
        { color: :hair, rings: ball(0, -6, hz + 6, 92 * hs, 102 * hs, 118 * hs, 6.0, 96.0, 6) }
      ]
      # 긴 머리: 뒤통수에서 어깨까지 내려오는 머리채
      torso << { color: :hair, rings: ball(0, -46 * hs, hz - 70, 90 * hs, 58 * hs, 170, 10.0, 170.0, 8) } if kd[:long]
      out << { key: :torso, lofts: torso }
      sx = 212.0 * sh; elx = 228.0 * sh
      [[:l, -1], [:r, 1]].each do |side, sg|
        hx = 90.0 * sg
        out << { key: :"thigh_#{side}", pivot: :"hip_#{side}", lofts: [
          { color: :pants, rings: [ring(hx, 0, 900, 86 * lf, 96 * lf), ring(hx, 0, 720, 80 * lf, 88 * lf), ring(hx, 0, 470, 58 * lf, 62 * lf)] }
        ] }
        out << { key: :"shin_#{side}", pivot: :"knee_#{side}", parent: :"thigh_#{side}", lofts: [
          { color: :pants, rings: [ring(hx, 0, 495, 57 * lf, 61 * lf), ring(hx, -6, 340, 57 * lf, 62 * lf), ring(hx, 0, 140, 41 * lf, 45 * lf), ring(hx, 0, 78, 40 * lf, 44 * lf)] },
          { color: :shoes, rings: [ring_y(hx, -82, 34, 36, 30), ring_y(hx, -40, 46, 46, 44), ring_y(hx, 40, 42, 49, 40),
                                   ring_y(hx, 120, 30, 47, 28), ring_y(hx, 176, 18, 34, 16)] }
        ] }
        ax = sx * sg; ex = elx * sg
        out << { key: :"arm_#{side}", pivot: :"sh_#{side}", lofts: [
          { color: :shirt, rings: [ring(ax, 0, 1428, 52 * lf, 56 * lf), ring(ax + 6 * sg, 0, 1280, 48 * lf, 51 * lf), ring(ex, 0, 1120, 40 * lf, 43 * lf)] }
        ] }
        out << { key: :"fore_#{side}", pivot: :"el_#{side}", parent: :"arm_#{side}", lofts: [
          { color: :shirt, rings: [ring(ex, 0, 1140, 40 * lf, 43 * lf), ring(ex, 0, 1010, 37 * lf, 38 * lf), ring(ex, 0, 890, 29 * lf, 31 * lf)] },
          { color: :skin, rings: [ring(ex, 0, 895, 27 * lf, 24 * lf), ring(ex, 4, 840, 34 * lf, 21 * lf), ring(ex, 6, 780, 30 * lf, 18 * lf), ring(ex, 6, 742, 16, 10)] }
        ] }
      end
      out
    end

    # 걷는 자세: 각 부분을 돌릴 [회전 중심, 각도(라디안)] 목록 (앞의 것이 바깥쪽 = 나중에 적용). amount 0 = 가만히, 1 = 걷는 중
    # 반환: [자세, 몸이 위아래로 들썩이는 높이(mm)]
    def self.pose(phase, amount = 1.0, k = 'man')
      pv = piv(k)
      deg = Math::PI / 180
      sw = 26.0 * deg * amount
      l = Math.sin(phase); r = -l
      kl = 42.0 * deg * amount * [Math.cos(phase), 0.0].max        # 앞으로 내딛는 다리의 무릎이 굽는다
      kr = 42.0 * deg * amount * [-Math.cos(phase), 0.0].max
      el = (10.0 + 14.0 * amount) * deg
      pose = {
        thigh_l: [[pv[:hip_l], sw * l]], thigh_r: [[pv[:hip_r], sw * r]],
        shin_l: [[pv[:hip_l], sw * l], [pv[:knee_l], -kl - 4.0 * deg * amount]],
        shin_r: [[pv[:hip_r], sw * r], [pv[:knee_r], -kr - 4.0 * deg * amount]],
        arm_l: [[pv[:sh_l], sw * 0.8 * r]], arm_r: [[pv[:sh_r], sw * 0.8 * l]],
        fore_l: [[pv[:sh_l], sw * 0.8 * r], [pv[:el_l], el + 8.0 * deg * amount * [r, 0.0].max]],
        fore_r: [[pv[:sh_r], sw * 0.8 * l], [pv[:el_r], el + 8.0 * deg * amount * [l, 0.0].max]]
      }
      [pose, 9.0 * amount * Math.cos(2 * phase)]
    end

    # 점 하나에 자세를 적용한다 (X축 둘레 회전들을 안쪽부터)
    def self.apply(pt, chain)
      x, y, z = pt
      chain.reverse_each do |piv, a|
        c = Math.cos(a); s = Math.sin(a)
        dy = y - piv[1]; dz = z - piv[2]
        y = piv[1] + dy * c - dz * s
        z = piv[2] + dy * s + dz * c
      end
      [x, y, z]
    end
  end
end
