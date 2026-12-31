# encoding: UTF-8
# 다빈 가전 - 식기세척기: 삼성·LG 대표 제품을 바닥에 놓는다 (아무것도 뚫지 않는다). 도형 도우미는 robot.rb 의 것을 같이 쓴다.
require 'sketchup.rb'
require 'json'

module DabinAppliance
  module Dish
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinAppliance' unless defined?(DICT)

    # w·h·d = 제품 가로·높이·깊이 (제조사 표기). door = 문이 다 열렸을 때 앞으로 필요한 자리
    # space = 제조사가 안내한 설치 공간 [폭, 높이, 깊이], 나머지 세부 높이(띠·문·걸레받이부)는 제품 사진 비율로 잡은 값
    LIST = [
      { id: 'lg_bi', brand: 'LG', kind: 'bi', name: '디오스 오브제컬렉션 식기세척기 빌트인 14인용', code: 'DUE6BG', look: 'lg_bi',
        w: 598.0, h: 815.0, d: 567.0, door: 590.0, space: [600.0, 815.0, 600.0],
        guide: ['빌트인 전용 · 일반 걸레받이용 (걸레받이 150mm, 120mm 넘는 싱크대에 권장)', '싱크대 폭 600~605 (598 미만·605 초과는 설치 불가)', '싱크대 높이 815~880 (815 미만 불가, 820 넘으면 다리 조절)',
                '싱크대 깊이 600 이상 권장 (567~600 은 급·배수관 눌림 주의, 532~567 은 앞으로 튀어나옴)', '문 열림 자리 앞으로 590 · 좌우를 나사로 고정할 수 있어야 함', '배수호스 연장 최대 5m · 베란다 설치 불가'] },
      { id: 'lg_de', brand: 'LG', kind: 'bi', name: '디오스 오브제컬렉션 식기세척기 빌트인 14인용 (낮은 걸레받이 100)', code: 'DEE6BG', look: 'lg_bi', toe: 100.0,
        w: 598.0, h: 815.0, d: 567.0, door: 590.0, space: [600.0, 815.0, 600.0],
        guide: ['빌트인 전용 · 낮은 걸레받이용 (걸레받이 100mm, 120mm 이하 싱크대용)', '싱크대 폭 600~605 (598 미만·605 초과는 설치 불가)', '싱크대 높이 815~880 (815 미만 불가, 820 넘으면 다리 조절)',
                '싱크대 깊이 600 이상 권장', '문 열림 자리 앞으로 590 · 좌우를 나사로 고정할 수 있어야 함', '몸통 치수는 일반 걸레받이용(DUE6BG)과 같게 잡았음 (설치 가이드의 600 × 815 기준)'] },
      { id: 'lg_fs', brand: 'LG', kind: 'fs', name: '디오스 오브제컬렉션 식기세척기 프리스탠딩 14인용', code: 'DFE6BG', look: 'lg_fs',
        w: 600.0, h: 845.0, d: 600.0, door: 590.0, space: [600.0, 845.0, 600.0],
        guide: ['프리스탠딩 겸용 (단독으로 놓거나, 걸레받이를 잘라 싱크대에 넣을 수 있음)', '제품 600 × 845 × 600 (상판 포함) · 상판을 떼면 598 × 818 × 567', '싱크대에 넣을 때 높이: 815~850 은 상판 없이, 850~880 은 상판 포함 (다리 조절)',
                '문 열림 자리 앞으로 590', '뒷면이 보이지 않게 놓을 것 · 베란다 설치 불가'] },
      { id: 'ss_bi', brand: '삼성', kind: 'bi', name: '비스포크 AI 식기세척기 빌트인 14인용', code: 'DW80F73', look: 'ss_bi',
        w: 595.0, h: 815.0, d: 572.0, door: 594.0, space: [600.0, 815.0, 575.0],
        guide: ['빌트인 · 문 패널 기본 부착 (손잡이 홈이 있는 일반형, 문 높이 709 · 손잡이부 높이 81)', '최소 설치 공간 600 × 815~900 × 575 (제품 높이 815~895, 다리 조절 최대 80)', '문 열림 자리 앞으로 약 591~594',
                '전원선 1.5m 안에 콘센트 · 급/배수관에서 2.5m 이내 권장', '가스레인지·하이라이트 옆은 30cm 이상 띄울 것 · 키큰장 안, 베란다 설치 불가', '삼성 인덕션 아래·옆은 1.5~2cm 띄움 (모델별 다름)'] },
      { id: 'ss_ao', brand: '삼성', kind: 'bi', name: '비스포크 AI 식기세척기 빌트인 14인용 (오토오픈)', code: 'DW90F79', look: 'ss_ao',
        w: 595.0, h: 815.0, d: 572.0, door: 594.0, space: [600.0, 815.0, 575.0],
        guide: ['빌트인 · 손잡이 없는 오토오픈 문 (문 높이 706)', '최소 설치 공간 600 × 815~900 × 575 (제품 높이 815~895, 다리 조절 최대 80)', '문 열림 자리 앞으로 약 591~594',
                '전원선 1.5m 안에 콘센트 · 급/배수관에서 2.5m 이내 권장', '가스레인지·하이라이트 옆은 30cm 이상 띄울 것 · 키큰장 안, 베란다 설치 불가'] }
    ].freeze

    COL = { lg_beige: [232, 228, 218], lg_black: [34, 35, 38], ss_white: [240, 240, 238], ss_cream: [236, 232, 222], steel: [168, 170, 174], letter: [128, 130, 134], scoop: [198, 200, 204], scoop_d: [150, 152, 156],
            toe: [58, 59, 62], seam: [52, 54, 58], grip: [150, 153, 158], lg_frame: [206, 202, 192], ss_frame: [222, 223, 224], metal: [196, 198, 201], shadow: [22, 23, 25], slot: [52, 53, 56], digit: [250, 250, 250], foot: [28, 29, 31] }.freeze
    NAMES = { lg_beige: 'LG 네이처 베이지', lg_black: 'LG 검은 몸통', ss_white: '삼성 화이트', ss_cream: '삼성 크림 유리', steel: '스테인리스 몸통 Steel', scoop: '손잡이 홈', scoop_d: '손잡이 홈 (그늘)',
              letter: '회사 이름 글씨', toe: '걸레받이부', seam: '패널 틈', grip: '손잡이 홈 안쪽', lg_frame: 'LG 문틀', ss_frame: '삼성 문틀', metal: '아래 철판 Steel', shadow: '틈', slot: '손잡이 틈', digit: '남은 시간 표시', foot: '다리' }.freeze

    def self.find(id)
      LIST.find { |f| f[:id] == id.to_s } || LIST[0]
    end

    def self.pick
      find(Sketchup.read_default(DICT, 'dish_fam', 'lg_bi'))
    end

    def self.rot
      Sketchup.read_default(DICT, 'dish_rot', 0).to_i % 4
    end

    def self.full_name(f)
      "#{f[:brand]} #{f[:name]} #{f[:code]}"
    end

    # 문 앞면에 얹는 숫자 "1:00" (가는 막대 조각). cx·cz = 가운데, y = 앞면
    def self.digits(o, cx, cz, y)
      seg = lambda { |x0, z0, x1, z1| o << [:digit, [[x0, y, z0], [x1, y, z0], [x1, y, z1], [x0, y, z1]]] }
      t = 2.2; hh = 9.0; ww = 9.0
      zero = lambda { |x|
        seg.call(x - ww / 2, cz + hh - t, x + ww / 2, cz + hh); seg.call(x - ww / 2, cz - hh, x + ww / 2, cz - hh + t)
        seg.call(x - ww / 2, cz - hh, x - ww / 2 + t, cz + hh); seg.call(x + ww / 2 - t, cz - hh, x + ww / 2, cz + hh)
      }
      seg.call(cx - 21.0, cz - hh, cx - 21.0 + t, cz + hh)                         # 1
      seg.call(cx - 14.0, cz + 2.5, cx - 14.0 + t, cz + 5.0); seg.call(cx - 14.0, cz - 5.0, cx - 14.0 + t, cz - 2.5)   # :
      zero.call(cx - 2.0); zero.call(cx + 13.0)
    end

    # 회사 이름 글씨 (공식 로고 모양이 아니라 평범한 선 글씨). x = 왼쪽 끝, cz = 글씨 가운데 높이, hh = 글씨 높이
    GLYPH = {
      'S' => [[[1, 0.85], [0.8, 1], [0.2, 1], [0, 0.85], [0, 0.62], [0.2, 0.5], [0.8, 0.5], [1, 0.38], [1, 0.15], [0.8, 0], [0.2, 0], [0, 0.15]]],
      'A' => [[[0, 0], [0.5, 1], [1, 0]], [[0.2, 0.36], [0.8, 0.36]]],
      'M' => [[[0, 0], [0, 1], [0.5, 0.3], [1, 1], [1, 0]]],
      'U' => [[[0, 1], [0, 0.2], [0.2, 0], [0.8, 0], [1, 0.2], [1, 1]]],
      'N' => [[[0, 0], [0, 1], [1, 0], [1, 1]]],
      'G' => [[[1, 0.8], [0.8, 1], [0.2, 1], [0, 0.8], [0, 0.2], [0.2, 0], [0.8, 0], [1, 0.2], [1, 0.5], [0.55, 0.5]]],
      'L' => [[[0, 1], [0, 0], [1, 0]]]
    }.freeze

    def self.letters(o, text, x, cz, y, hh, m = :letter)
      lw = hh * 0.72; gap = hh * 0.34; t = hh * 0.15
      text.each_char do |ch|
        (GLYPH[ch] || []).each do |path|
          path.each_cons(2) do |(u0, v0), (u1, v1)|
            x0 = x + u0 * lw; z0 = cz - hh / 2 + v0 * hh; x1 = x + u1 * lw; z1 = cz - hh / 2 + v1 * hh
            dx = x1 - x0; dz = z1 - z0; l = Math.sqrt(dx * dx + dz * dz)
            next if l < 0.01
            ex = dx / l * t / 2; ez = dz / l * t / 2; nx = -dz / l * t / 2; nz = dx / l * t / 2      # 끝을 조금 늘려 꺾이는 곳이 이어지게
            o << [m, [[x0 - ex + nx, y, z0 - ez + nz], [x1 + ex + nx, y, z1 + ez + nz], [x1 + ex - nx, y, z1 + ez - nz], [x0 - ex - nx, y, z0 - ez - nz]]]
          end
        end
        x += lw + gap
      end
    end

    def self.legs(o, hw, d, z1, inset = 26.0)
      [[-hw + inset, -d + 70.0], [hw - inset, -d + 70.0], [-hw + inset, -60.0], [hw - inset, -60.0]].each do |x, y|
        Robo.lathe(o, :foot, [[13.0, 0.0], [13.0, 8.0], [8.0, 10.0], [8.0, z1]], 12, x, y)
      end
    end

    # 문판 한 장: 냉장고와 같은 방식 (귀퉁이·앞 모서리가 둥근 앞 패널 + 가는 이음 틈 + 뒤 문틀 + 손잡이 홈)
    def self.door(o, x0, x1, z0, z1, yf, yd, grip, pm, fm)
      h = Parts.door_polys(x0, x1, z0, z1, yf, yd, grip)
      h[:panel].each { |q| o << [pm, q] }
      h[:seam].each { |q| o << [:seam, q] }
      h[:frame].each { |q| o << [fm, q] }
      h[:grip].each { |q| o << [:grip, q] }
    end

    # 모형: 원점 = 뒤 가운데 바닥, 앞 = -y. 면 [재질, [[x,y,z],...]]
    def self.shape(f)
      hw = f[:w] / 2.0; h = f[:h]; d = f[:d]
      o = []
      dt = 44.0                                   # 문 두께
      yf = -d; yd = -d + dt
      case f[:look]
      when 'lg_bi', 'lg_fs'
        fs = f[:look] == 'lg_fs'
        top = fs ? h - 28.0 : h - 22.0             # 문(띠) 위 끝
        band0 = top - 60.0                         # 표시 띠 아래 끝
        dz1 = band0 - 10.0                         # 문 위 끝 (띠와 문 사이 10mm 손잡이 틈)
        dz0 = fs ? 86.0 : (f[:toe] || 150.0)                    # 문 아래 끝 (빌트인은 제품 규격의 걸레받이 높이 150)
        bev = 28.0                                 # 문 윗부분의 비스듬한 면 높이
        # 검은 몸통과 윗판
        Robo.box(o, :lg_black, -hw + 3.0, hw - 3.0, yd + 3.0, 0.0, fs ? 14.0 : 100.0, top)
        Robo.box(o, :shadow, -hw + 6.0, hw - 6.0, yd, yd + 3.0, dz0 + 6.0, top - 6.0)                          # 문과 몸통 사이 틈
        if fs then Parts.cap_polys(-hw, hw, -d + 4.0, 0.0, top, h, 6.0).each { |q| o << [:lg_black, q] }      # 상판 (귀퉁이 둥글게)
        else Robo.box(o, :lg_black, -hw + 1.0, hw - 1.0, -d + 14.0, 0.0, top, h)
        end
        # 표시 띠 (아래쪽에 손잡이 홈) + 남은 시간 표시
        door(o, -hw, hw, band0, top, yf, yd, :bottom, :lg_beige, :lg_frame)
        digits(o, 0.0, band0 + 32.0, yf - 0.3)
        letters(o, 'LG', -hw + 30.0, band0 + 32.0, yf - 0.3, 12.0)
        # 문판 + 그 위의 비스듬한 면 (손이 들어가는 자리)
        door(o, -hw, hw, dz0, dz1 - bev, yf, yd, :bottom, :lg_beige, :lg_frame)
        Robo.yzprism(o, :lg_beige, [[yf + 1.0, dz1 - bev], [yd, dz1 - bev], [yd, dz1], [yf + 13.0, dz1]], -hw + 0.6, hw - 0.6)
        o << [:slot, [[-85.0, yd - 0.3, dz1 + 1.0], [85.0, yd - 0.3, dz1 + 1.0], [85.0, yd - 0.3, band0 - 1.0], [-85.0, yd - 0.3, band0 - 1.0]]]
        Robo.box(o, :shadow, -hw + 2.0, hw - 2.0, yd - 6.0, yd, dz1, band0)                                    # 틈 안쪽 그늘
        if fs
          Robo.box(o, :shadow, -hw + 2.0, hw - 2.0, yf + 10.0, yd, 80.0, dz0)                                  # 문 아래 검은 틈
          door(o, -hw, hw, 16.0, 80.0, yf + 2.0, yd, :top, :lg_beige, :lg_frame)                               # 아래 걸레받이판
          legs(o, hw, d, 16.0, 40.0)
        else
          # 아래: 밝은 철판(탭 무늬) + 검은 받침 + 스프링 다리
          Robo.box(o, :metal, -hw + 34.0, hw - 34.0, -d + 82.0, -d + 90.0, 58.0, dz0)
          [-200.0, -150.0, -100.0, 20.0, 200.0].each { |x| o << [:steel, [[x - 4.0, -d + 81.7, 92.0], [x + 4.0, -d + 81.7, 92.0], [x, -d + 81.7, 82.0]]] }
          Robo.box(o, :lg_black, -hw + 20.0, hw - 20.0, -d + 78.0, -40.0, 26.0, 58.0)
          Robo.box(o, :lg_black, -hw + 4.0, -hw + 34.0, -d + 74.0, -d + 110.0, 20.0, dz0 - 4.0)
          Robo.box(o, :lg_black, hw - 34.0, hw - 4.0, -d + 74.0, -d + 110.0, 20.0, dz0 - 4.0)
          legs(o, hw, d, 30.0, 19.0)
        end
      else
        ao = f[:look] == 'ss_ao'
        body = ao ? :ss_cream : :ss_white
        dz0 = ao ? 109.0 : 106.0
        Robo.box(o, :steel, -hw + 1.0, hw - 1.0, yd + 3.0, 0.0, dz0, h - 2.0)                                 # 스테인리스 몸통
        Robo.box(o, :shadow, -hw + 6.0, hw - 6.0, yd, yd + 3.0, dz0 + 6.0, h - 8.0)
        if ao
          door(o, -hw, hw, dz0, h - 3.0, yf, yd, :bottom, body, :ss_frame)                                     # 손잡이 없는 평평한 문
          Robo.box(o, :toe, -hw + 0.6, hw - 0.6, yf + 1.0, yd, h - 3.0, h)                                     # 문 윗끝의 짙은 테
          letters(o, 'SAMSUNG', hw - 92.0, h - 30.0, yf - 0.3, 8.0)
        else
          # 사진 확대로 확인한 모양: 위 띠(37) 아래에 문과 같은 흰색으로 움푹 들어간 손잡이 홈(47). 홈 양 끝은 막혀 있고 비스듬하다
          s1 = h - 37.0; s0 = s1 - 47.0; rd = 22.0; e0 = 3.0; e1 = 26.0
          door(o, -hw, hw, s1, h, yf, yd, :bottom, body, :ss_frame)                                            # 위 띠
          door(o, -hw, hw, dz0, s0, yf, yd, :bottom, body, :ss_frame)                                          # 문판
          prof = (0..10).map { |i| tt = i / 10.0; [yf + 1.0 + (rd - 1.0) * (1.0 - (1.0 - tt)**2.2), s0 + (s1 - s0) * tt] }   # 홈 곡면 (아래 0 → 위 깊이 rd)
          prof.each_cons(2) { |(y0, z0), (y1, z1)| o << [body, [[-hw + 0.6, y0, z0], [hw - 0.6, y0, z0], [hw - 0.6, y1, z1], [-hw + 0.6, y1, z1]]] }
          o << [:shadow, [[-hw + e1, yf + rd - 0.2, s1 - 2.2], [hw - e1, yf + rd - 0.2, s1 - 2.2], [hw - e1, yf + rd - 0.2, s1], [-hw + e1, yf + rd - 0.2, s1]]]   # 띠 바로 밑 그늘선
          letters(o, 'SAMSUNG', hw - 92.0, s1 + 18.0, yf - 0.3, 8.0)
          [-1, 1].each do |sg|                                                                                 # 홈 양 끝 막음 (안쪽 면이 비스듬)
            pts = [[hw - 0.6, yf + 1.0], [hw - 0.6, yf + rd], [hw - e1, yf + rd], [hw - e0, yf + 1.0]].map { |x, y| [sg * x, y] }
            Robo.prism(o, body, pts, s0, s1)
          end
          [-hw + 40.0, -hw + 125.0].each { |x| o << [:shadow, [[x - 1.6, yf + rd - 0.3, s1 - 6.0], [x + 1.6, yf + rd - 0.3, s1 - 6.0], [x + 1.6, yf + rd - 0.3, s1 - 2.8], [x - 1.6, yf + rd - 0.3, s1 - 2.8]]] }
        end
        Robo.box(o, :toe, -hw + 3.0, hw - 3.0, -d + 70.0, -40.0, 26.0, dz0)                                # 짙은 걸레받이부 (안으로 70 들어감)
        Robo.box(o, :shadow, -hw + 4.0, hw - 4.0, -d + 90.0, -40.0, 20.0, 60.0)
        legs(o, hw, d, 26.0, 30.0)
      end
      o
    end

    module Build
      def self.mat(model, key)
        name = "다빈_식기세척기_#{NAMES[key]}"
        m = model.materials[name]
        unless m
          m = model.materials.add(name)
          m.color = Sketchup::Color.new(*COL[key])
        end
        m
      end

      def self.definition(model, f)
        d, fresh = DabinAppliance::Builder.take(model, Dish.full_name(f), 7)
        return d unless fresh
        Dish.shape(f).group_by { |m, _| m }.each do |mk, list|
          mesh = Geom::PolygonMesh.new
          list.each do |_, q|
            pts = []
            q.each do |x, y, z|
              pt = Geom::Point3d.new(x * MM, y * MM, z * MM)
              pts << pt unless pts.last && pts.last.distance(pt) < 0.02 * MM
            end
            pts.pop if pts.size > 1 && pts.first.distance(pts.last) < 0.02 * MM
            mesh.add_polygon(pts) if pts.size >= 3
          end
          m = mat(model, mk)
          d.entities.add_faces_from_mesh(mesh, 0, m, m)
        end
        d.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.5
          ed.soft = true
          ed.smooth = true
        end
        d.set_attribute(DICT, 'item', 'dish')
        d
      end
    end

    # 바닥을 클릭해 놓는 도구
    class Tool
      # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
      def cursor_file; 'cursor.png'; end
      def onSetCursor
        h = self.class.instance_variable_get(:@dabin_cur) || self.class.instance_variable_set(:@dabin_cur, {})
        f = cursor_file
        unless h.key?(f)
          ic = File.join(File.dirname(__FILE__), f)
          h[f] = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
        end
        UI.set_cursor(h[f]) if h[f]
      end
      def activate
        @ip = Sketchup::InputPoint.new
        @hit = nil
        @f = Dish.pick
        help
      end

      def help
        Sketchup.status_text = "#{Dish.full_name(@f)}: 바닥에 마우스를 올리고 클릭하세요. Tab = 90도씩 돌리기 (주황 화살표 = 문이 열리는 앞쪽). 벽 가까이 가면 뒤가 벽에 붙습니다. Esc = 끝내기"
      end

      def resume(view)
        help
        view.invalidate
      end

      def deactivate(view)
        view.invalidate
      end

      def onCancel(_reason, view)
        @hit = nil
        view.invalidate
      end

      def onKeyDown(key, _repeat, _flags, view)
        return unless key == 9
        Sketchup.write_default(DICT, 'dish_rot', (Dish.rot + 1) % 4)
        @hit = find(view)
        view.invalidate
        true
      end

      def find(view)
        fc = @ip.face
        return nil unless fc
        tr = @ip.transformation
        n = fc.normal.transform(tr)
        return nil if n.length.to_f <= 0
        n.normalize!
        return nil if n.z < 0.8
        loopw = fc.outer_loop.vertices.map { |v| v.position.transform(tr) }
        pt = @ip.position.project_to_plane([loopw[0], Z_AXIS])
        best = nil; len = 0.0
        loopw.each_with_index do |a, i|
          v = loopw[(i + 1) % loopw.size] - a
          v.z = 0
          (best = v; len = v.length.to_f) if v.length.to_f > len
        end
        return nil unless best && len > 0
        e0 = best.normalize
        cands = [e0, Z_AXIS * e0, e0.reverse, (Z_AXIS * e0).reverse]
        cam = view.camera.eye - pt
        cam.z = 0
        base = (0..3).max_by { |i| cam.length.to_f > 0 ? cands[i].reverse % cam : 0 }
        ey = cands[(base + Dish.rot) % 4]
        ex = ey * Z_AXIS
        hw = @f[:w] / 2.0
        loop2d = lambda { |o| loopw.map { |q| w = q - o; [(w % ex) / MM, (w % ey) / MM] } }
        back = Cook.ray(loop2d.call(pt), 0.0, 0.0, 0.0, 1.0)
        snapped = false
        if back && back < 300.0
          pt = pt.offset(ey, back * MM) if back > 0.01
          back = 0.0
          snapped = true
        end
        # 좌우: 몸통 가운데 높이에서 벽·옆 장까지 (바닥 면 테두리 기준). 10mm 단위로 붙는다
        l2 = loop2d.call(pt)
        yc = -@f[:d] / 2.0
        l = Cook.ray(l2, -hw, yc, -1.0, 0.0); r = Cook.ray(l2, hw, yc, 1.0, 0.0)
        if l && l < 3000
          du = (l / 10.0).round * 10.0 - l
          pt = pt.offset(ex, du * MM) if du.abs > 0.001
          l2 = loop2d.call(pt)
          l = Cook.ray(l2, -hw, yc, -1.0, 0.0); r = Cook.ray(l2, hw, yc, 1.0, 0.0)
        end
        { tr: Geom::Transformation.axes(pt, ex, ey, Z_AXIS), back: back, snapped: snapped, l: l, r: r }
      rescue StandardError => e
        DabinAppliance.log("식기세척기 자리 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      def onMouseMove(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        view.invalidate
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[-4000, -1500, -100], [4000, 500, 1200]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit[:tr])) } if @hit
        bb
      end

      def text(view, pt, str, col)
        sc = view.screen_coords(pt)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 6, sc.y - 8, 0), str, color: col, size: 12, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x + 6, sc.y - 8, 0), str)
        end
      end

      # 미리보기: 몸통(파란 상자) · 문(밝은 면) · 위 띠/손잡이(짙은 줄) · 문 열림 자리(초록 점선) · 앞 화살표(주황) · 좌우 거리
      def draw(view)
        @ip.draw(view) if @ip && @ip.display?
        return unless @hit
        f = @f
        at = lambda { |px, py, pz = 1.0| Geom::Point3d.new(px * MM, py * MM, pz * MM).transform(@hit[:tr]) }
        hw = f[:w] / 2.0; d = f[:d]; h = f[:h]
        blue = Sketchup::Color.new(30, 90, 200); orange = Sketchup::Color.new(240, 120, 20); green = Sketchup::Color.new(20, 140, 70)
        view.line_stipple = ''
        base = [[-hw, 0.0], [hw, 0.0], [hw, -d], [-hw, -d]]
        view.drawing_color = Sketchup::Color.new(120, 160, 230, 60)
        view.draw(GL_POLYGON, base.map { |x, y| at.call(x, y, h) })
        view.drawing_color = Sketchup::Color.new(*(f[:brand] == 'LG' ? [232, 228, 218] : [240, 240, 238]), 215)
        view.draw(GL_POLYGON, [[-hw, 105.0], [hw, 105.0], [hw, h - 22.0], [-hw, h - 22.0]].map { |x, z| at.call(x, -d - 1.0, z) })
        view.drawing_color = Sketchup::Color.new(50, 52, 58, 220)
        view.draw(GL_POLYGON, [[-hw, 20.0], [hw, 20.0], [hw, 105.0], [-hw, 105.0]].map { |x, z| at.call(x, -d + 40.0, z) })
        view.line_width = 3
        view.drawing_color = Sketchup::Color.new(60, 62, 68)
        view.draw(GL_LINES, [at.call(-hw, -d - 2.0, h - 90.0), at.call(hw, -d - 2.0, h - 90.0)])      # 띠·손잡이 자리 (위쪽 표시)
        view.line_width = 2
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, base.map { |x, y| at.call(x, y, 1.0) })
        view.draw(GL_LINE_LOOP, base.map { |x, y| at.call(x, y, h) })
        base.each { |x, y| view.draw(GL_LINES, [at.call(x, y, 1.0), at.call(x, y, h)]) }
        # 문 열림 자리
        yo = -d - f[:door]
        view.line_stipple = '-'
        view.drawing_color = green
        view.draw(GL_LINE_LOOP, [[-hw, -d], [hw, -d], [hw, yo], [-hw, yo]].map { |x, y| at.call(x, y, 2.0) })
        view.line_stipple = ''
        text(view, at.call(-hw, yo, 2.0), "문 열림 #{f[:door].round}", green)
        view.line_width = 4
        view.drawing_color = orange
        ya = -d - 80.0; yb = -d - 300.0
        view.draw(GL_LINES, [at.call(0.0, ya, 2.0), at.call(0.0, yb, 2.0), at.call(0.0, yb, 2.0), at.call(-60.0, yb + 80.0, 2.0), at.call(0.0, yb, 2.0), at.call(60.0, yb + 80.0, 2.0)])
        text(view, at.call(0.0, yb, 2.0), '앞', orange)
        [[:l, -1.0, '좌'], [:r, 1.0, '우']].each do |k, s, nm|
          v = @hit[k]
          next unless v && v > 0.5 && v < 20000
          view.line_width = 2
          view.drawing_color = green
          view.draw(GL_LINES, [at.call(s * hw, -d / 2.0, 2.0), at.call(s * (hw + v), -d / 2.0, 2.0)])
          text(view, at.call(s * (hw + v / 2.0), -d / 2.0, 2.0), "#{nm} #{v.round}", green)
        end
        text(view, at.call(hw, 0.0, h), @hit[:snapped] ? '뒤가 벽에 붙음' : (@hit[:back] ? "뒤 #{@hit[:back].round}" : ''), blue)
        text(view, at.call(-hw, -d, h), "#{f[:w].round} × #{f[:h].round} × #{f[:d].round}", blue)
      rescue StandardError => e
        DabinAppliance.log("식기세척기 미리보기 오류: #{e.class}: #{e.message}")
      end

      def onLButtonDown(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        return unless @hit
        model = Sketchup.active_model
        model.start_operation('식기세척기 넣기', true)
        begin
          d = Build.definition(model, @f)
          inst = model.active_entities.add_instance(d, model.edit_transform.inverse * @hit[:tr])
          inst.set_attribute(DICT, 'item', 'dish')
          model.commit_operation
          Sketchup.status_text = "#{Dish.full_name(@f)}: 넣었습니다. 계속 클릭하면 더 넣습니다. Esc = 끝내기"
        rescue StandardError => e
          model.abort_operation
          DabinAppliance.log("식기세척기 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          UI.messagebox("식기세척기를 넣지 못했습니다.\n#{e.message}")
        end
        @hit = nil
        view.invalidate
      end
    end

    module Panel
      def self.icon_data
        pth = File.join(File.dirname(__FILE__), 'icon.png')
        return '' unless File.exist?(pth)
        'data:image/png;base64,' + [File.binread(pth)].pack('m0')
      end

      def self.html
        rows = LIST.map { |f| f.merge(full: Dish.full_name(f)) }.to_json
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;display:flex;flex-direction:column}
.head{display:flex;align-items:center;gap:10px;padding:10px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:28px;height:28px}
.head b{font-size:15px;white-space:nowrap}
.kind{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px;margin-left:8px}
.kind button{border:0;background:transparent;border-radius:7px;padding:6px 14px;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.kind button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.wrap{flex:1;display:flex;gap:14px;padding:12px 16px 0;min-height:0}
.left{width:320px;display:flex;flex-direction:column;min-height:0}
.right{flex:1;display:flex;flex-direction:column;min-height:0;overflow-y:auto}
.seg{display:flex;background:#e3e7ee;border-radius:8px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:6px;padding:5px 0;font-size:12px;font-family:inherit;color:#4a5564;cursor:pointer}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.grid{flex:1;overflow-y:auto;display:grid;grid-template-columns:1fr;gap:8px;align-content:start;padding:8px 4px 8px 2px}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:8px 6px 7px;cursor:pointer;text-align:center}
.card:hover{border-color:#1f64d6}
.card.on{border:2px solid #1f64d6;background:#eef4ff}
.card svg{display:block;margin:0 auto}
.card b{display:block;font-size:12.5px;margin-top:4px}
.card span{display:block;font-size:11px;color:#7a8494}
.card i{font-style:normal;display:inline-block;font-size:11px;border-radius:5px;padding:1px 7px;margin-bottom:3px;background:#e8edf5;color:#3c4a60}
.view{background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:7px 0 0}
#guide{font-size:12.5px;color:#4a5564;line-height:1.65;padding:6px 14px 4px;text-align:left}
#guide li{margin-left:16px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 16px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>가전</b>#{DabinAppliance.kind_bar('dish')}</div>
<div class="wrap">
  <div class="left">
    <div class="seg" id="brand"></div>
    <div class="grid" id="grid"></div>
  </div>
  <div class="right">
    <div class="view">
      <div class="cap">앞에서 본 모양 (빨간 점선 = 제조사가 안내한 설치 공간)</div>
      <svg id="front" width="470" height="270" viewBox="0 0 470 270"></svg>
      <div class="cap">위에서 본 모양 (초록 점선 = 문이 다 열렸을 때 자리)</div>
      <svg id="plan" width="470" height="230" viewBox="0 0 470 230"></svg>
      <div id="guide"></div>
    </div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="sketchup.apply(sel)">확인</button></div>
<script>
var ROWS=#{rows},sel='#{Dish.pick[:id]}',brand='';
function el(i){return document.getElementById(i);}
function cur(){for(var i=0;i<ROWS.length;i++)if(ROWS[i].id==sel)return ROWS[i];return ROWS[0];}
function R(x,y,w,h,f,s){return '<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+f+'" stroke="'+(s||'none')+'" stroke-width="1"/>';}
// 앞모습. (cx, by) = 바닥 가운데, k = 배율
function front(a,k,cx,by){var w=a.w*k,h=a.h*k,x=cx-w/2,y=by-h,ln='#4a5564',o='';
  function Z(z0,z1,f,s,ix){ix=ix||0;return R(x+ix*k,by-z1*k,w-ix*2*k,(z1-z0)*k,f,s);}
  if(a.look=='lg_bi'||a.look=='lg_fs'){var fs=a.look=='lg_fs',top=a.h-(fs?28:22),b0=top-60,d1=b0-10,d0=fs?86:(a.toe||150);
    o+=Z(top,a.h,'#222326',ln,fs?0:1);o+=Z(b0,top,'#e8e4da',ln);o+=Z(d1,b0,'#161719');o+=R(cx-85*k,by-b0*k,170*k,10*k,'#343538');o+=Z(d0,d1,'#e8e4da',ln);
    o+='<text x="'+cx+'" y="'+(by-(b0+22)*k)+'" font-size="'+Math.max(18*k,5)+'" fill="#fff" text-anchor="middle" font-weight="bold">1:00</text>';
    if(fs){o+=Z(78,d0,'#161719');o+=Z(14,78,'#e8e4da',ln);o+=R(x+40*k,by-14*k,26*k,14*k,'#1c1d1f')+R(x+w-66*k,by-14*k,26*k,14*k,'#1c1d1f');}
    else{o+=Z(58,d0,'#c4c6c9','none',34);o+=Z(26,58,'#222326','none',20);o+=R(x+4*k,by-(d0-4)*k,30*k,(d0-4)*k,'#222326')+R(x+w-34*k,by-(d0-4)*k,30*k,(d0-4)*k,'#222326');}}
  else{var ao=a.look=='ss_ao',d0=ao?109:106,body=ao?'#ece8de':'#f0f0ee';
    if(ao){o+=Z(d0,a.h,body,ln);}
    else{var s1=a.h-37,s0=s1-47;o+=Z(d0,a.h,body,ln);o+=Z(s0,s1,'#d9dadc','#b4b7bc',3);}
    o+=Z(26,d0,'#3a3b3e',ln);o+=R(x+30*k,by-26*k,26*k,26*k,'#1c1d1f')+R(x+w-56*k,by-26*k,26*k,26*k,'#1c1d1f');}
  return o;}
function dim(x0,y0,x1,y1,t,c,dx,dy){return '<line x1="'+x0+'" y1="'+y0+'" x2="'+x1+'" y2="'+y1+'" stroke="'+c+'" stroke-width="1.2"/><text x="'+((x0+x1)/2+(dx||0))+'" y="'+((y0+y1)/2+(dy||0))+'" font-size="12" font-weight="bold" fill="'+c+'" text-anchor="middle">'+t+'</text>';}
function grid(){var b='';['LG','삼성'].forEach(function(n){b+='<button class="'+(n==brand?'on':'')+'" data-k="'+n+'">'+n+'</button>';});el('brand').innerHTML=b;
  Array.prototype.forEach.call(el('brand').children,function(x){x.onclick=function(){brand=x.getAttribute('data-k');var f=ROWS.filter(function(r){return r.brand==brand;});if(f.length)sel=f[0].id;render();};});
  var h='';ROWS.filter(function(r){return r.brand==brand;}).forEach(function(r){
    h+='<div class="card'+(r.id==sel?' on':'')+'" data-id="'+r.id+'"><i>'+(r.kind=='fs'?'프리스탠딩':'빌트인')+'</i><svg width="290" height="190" viewBox="0 0 290 190">'+front(r,0.21,145,184)+'</svg><b>'+r.brand+' '+r.code+(r.look=='ss_ao'?' (오토오픈)':'')+'</b><span>'+r.w+' × '+r.h+' × '+r.d+'</span></div>';});
  el('grid').innerHTML=h;Array.prototype.forEach.call(el('grid').children,function(c){c.onclick=function(){sel=c.getAttribute('data-id');render();};});}
function render(){var a=cur();brand=a.brand;grid();
  var red='#e0563f',blu='#1f64d6',grn='#17844f',sp=a.space,k=Math.min(300/sp[0],200/Math.max(sp[1],a.h)),cx=215,by=232,o='';
  o+='<rect x="0" y="0" width="470" height="270" fill="#eceef2"/><rect x="0" y="'+by+'" width="470" height="'+(270-by)+'" fill="#d9d2c4"/>';
  o+=front(a,k,cx,by);
  o+='<rect x="'+(cx-sp[0]*k/2)+'" y="'+(by-sp[1]*k)+'" width="'+(sp[0]*k)+'" height="'+(sp[1]*k)+'" fill="none" stroke="'+red+'" stroke-width="1.5" stroke-dasharray="7 4"/>';
  o+='<text x="'+cx+'" y="'+(by-sp[1]*k-7)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">설치 공간 폭 '+sp[0]+' × 높이 '+sp[1]+' × 깊이 '+sp[2]+' 이상</text>';
  o+=dim(cx-a.w*k/2,by+14,cx+a.w*k/2,by+14,'폭 '+a.w,blu,0,16);
  o+=dim(cx+sp[0]*k/2+16,by-a.h*k,cx+sp[0]*k/2+16,by,'높이 '+a.h,blu,40,4);
  el('front').innerHTML=o;
  var k2=Math.min(170/(a.d+a.door),0.2),wy=24,px=235,p='';
  p+='<rect x="0" y="0" width="470" height="230" fill="#f1ece2"/><rect x="0" y="0" width="470" height="'+wy+'" fill="#b9bec7"/><text x="10" y="16" font-size="11" fill="#fff">벽</text>';
  p+=R(px-a.w*k2/2-200*k2-2,wy,200*k2,sp[2]*k2,'#dcd6c8','#b5ad9c')+R(px+a.w*k2/2+2,wy,200*k2,sp[2]*k2,'#dcd6c8','#b5ad9c');
  p+='<text x="'+(px-a.w*k2/2-100*k2)+'" y="'+(wy+sp[2]*k2/2+4)+'" font-size="10" fill="#8a826f" text-anchor="middle">옆 장</text><text x="'+(px+a.w*k2/2+100*k2)+'" y="'+(wy+sp[2]*k2/2+4)+'" font-size="10" fill="#8a826f" text-anchor="middle">옆 장</text>';
  p+=R(px-a.w*k2/2,wy+(sp[2]-a.d)*k2,a.w*k2,(a.d-44)*k2,a.brand=='LG'?'#222326':'#a8aaae','#4a5564')+R(px-a.w*k2/2,wy+(sp[2]-44)*k2,a.w*k2,44*k2,a.brand=='LG'?'#e8e4da':'#f0f0ee','#4a5564');
  p+='<rect x="'+(px-a.w*k2/2)+'" y="'+(wy+sp[2]*k2)+'" width="'+(a.w*k2)+'" height="'+(a.door*k2)+'" fill="rgba(23,132,79,.07)" stroke="'+grn+'" stroke-width="1.4" stroke-dasharray="7 4"/>';
  p+='<text x="'+px+'" y="'+(wy+(sp[2]+a.door/2)*k2+4)+'" font-size="12" font-weight="bold" fill="'+grn+'" text-anchor="middle">문 열림 '+a.door+'</text>';
  p+=dim(px-a.w*k2/2-200*k2-16,wy,px-a.w*k2/2-200*k2-16,wy+sp[2]*k2,'깊이 '+sp[2],blu,-34,4);
  el('plan').innerHTML=p;
  var g='<b style="color:'+blu+'">'+a.full+'</b> · '+a.w+' × '+a.h+' × '+a.d+'<br>';
  a.guide.forEach(function(t){g+='<li>'+t+'</li>';});
  g+='<span style="color:#8a93a1">넣을 때: 바닥을 클릭하면 놓입니다 (아무것도 뚫지 않음). Tab = 90도씩 돌리기. 벽 가까이 가면 뒤가 벽에 붙고, 좌우 거리가 표시됩니다.</span>';
  el('guide').innerHTML=g;}
render();
</script></body></html>
        HTML
      end

      def self.show
        @dlg.close if @dlg && @dlg.visible?
        @dlg = UI::HtmlDialog.new(dialog_title: '가전', preferences_key: 'DabinApplianceDish1',
                                  width: 860, height: 800, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('apply') do |_ctx, fam|
          Sketchup.write_default(DICT, 'dish_fam', Dish.find(fam)[:id])
          Sketchup.focus if Sketchup.respond_to?(:focus)          # 확인을 눌러도 창은 닫지 않는다 (넣을 때마다 다시 열지 않게)
          Sketchup.active_model.select_tool(Tool.new)
        end
        dlg.add_action_callback('kind') { |_ctx, k| dlg.close; DabinAppliance.open_kind(k) }
        dlg.add_action_callback('cancel') { |_ctx| dlg.close }
        dlg.set_html(html)
        dlg.center
        dlg.show
      end
    end

    def self.start
      Panel.show
    rescue StandardError => e
      DabinAppliance.log("식기세척기 설정창 오류: #{e.class}: #{e.message}")
      UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
    end
  end
end
